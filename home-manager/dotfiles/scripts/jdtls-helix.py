#!/usr/bin/env python3
"""stdio LSP proxy between Helix and Eclipse JDT LS for JDK source navigation.

JDT LS cannot point at a real file for classes that live in the Java runtime
image (everything from `java.base` and friends): those are `jrt:/` entries, so it
answers go-to-definition with a virtual document URI of the form

    jdt://contents/java.base/java.lang.String.java?=...&range...

and only hands out the text through the non-standard `java/classFileContents`
request, which Helix does not implement (it refuses unknown URI schemes).

This proxy sits in front of jdtls and fixes that one thing:

* it adds `extendedClientCapabilities.classFileContentsSupport` to the client's
  `initialize` request, which is what makes JDT return a location at all;
* on definition/declaration/typeDefinition/implementation/references responses
  it rewrites every `jdt://contents/<module>/<package.Class>.java` location into
  a `file://` URI pointing at the very same source line, extracted into a cache
  directory from the `src.zip` of the very JDK the URI names (its query carries
  the jrt-fs.jar path, and the ranges JDT returns are already in src.zip
  coordinates).

Everything else is forwarded untouched.

Usage: jdtls-helix.py <jdtls command> [jdtls args...]
"""

import json
import os
import re
import subprocess
import sys
import threading
import urllib.parse
import zipfile

LOCATION_METHODS = {
    "textDocument/definition",
    "textDocument/declaration",
    "textDocument/typeDefinition",
    "textDocument/implementation",
    "textDocument/references",
}

JDT_URI = re.compile(r"^jdt://contents/(?P<module>[^/]+)/(?P<path>[^?]+)")

# request id -> method, so responses can be recognised on the way back
pending = {}
pending_lock = threading.Lock()


def read_message(stream):
    headers = {}
    while True:
        line = stream.readline()
        if not line:
            return None
        if line in (b"\r\n", b"\n"):
            break
        key, _, value = line.decode("ascii", "replace").partition(":")
        headers[key.strip().lower()] = value.strip()
    length = int(headers.get("content-length", 0))
    body = b""
    while len(body) < length:
        chunk = stream.read(length - len(body))
        if not chunk:
            return None
        body += chunk
    return json.loads(body)


def write_message(stream, message):
    body = json.dumps(message).encode()
    stream.write(b"Content-Length: %d\r\n\r\n" % len(body) + body)
    stream.flush()


def src_zip_near(jar_dir):
    """src.zip belonging to a JDK, given the directory of its jrt-fs.jar."""
    directory = jar_dir
    for _ in range(4):
        candidate = os.path.join(directory, "src.zip")
        if os.path.exists(candidate):
            return candidate
        directory = os.path.dirname(directory)
    return None


def jdk_src_zip(jdt_uri):
    """Locate the src.zip of the JDK the given jdt:// URI points into."""
    # JDT percent-encodes Windows-style separators even on Linux, and mixes them
    # with forward slashes, so normalise before handing the path to the OS.
    decoded = re.sub(r"/+", "/", urllib.parse.unquote(jdt_uri).replace("\\", "/"))
    candidates = []
    jar = decoded.find("jrt-fs.jar")
    if jar != -1:
        # the URI carries ...?=<scheme>/nix/store/<jdk>/.../jrt-fs.jar`<module>
        start = decoded.rfind("/nix/store/", 0, jar)
        if start != -1:
            candidates.append(src_zip_near(os.path.dirname(decoded[start:jar])))
    java_home = os.environ.get("JAVA_HOME")
    if java_home:
        candidates.append(os.path.join(java_home, "lib", "src.zip"))
        candidates.append(os.path.join(java_home, "lib", "openjdk", "lib", "src.zip"))
    found = next((c for c in candidates if c and os.path.exists(c)), None)
    return found


def cache_dir():
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    return os.path.join(base, "helix-jdk-src")


def cache_key(src_zip):
    """Per-JDK cache directory name, so two JDKs never mix their sources."""
    if "/nix/store/" in src_zip:
        return src_zip.split("/nix/store/")[1].split("/")[0]
    return os.path.basename(os.path.dirname(os.path.dirname(src_zip))) or "jdk"


def materialize(jdt_uri):
    """Turn a jdt:// contents URI into a path to a real .java file, or None."""
    match = JDT_URI.match(jdt_uri)
    if not match:
        return None
    path = match.group("path")
    if not path.endswith(".java"):
        return None
    # nested types arrive as package.Outer$Inner.java; the source file is Outer.java
    path = re.sub(r"\$[^/]*\.java$", ".java", path)
    relpath = path[: -len(".java")].replace(".", "/") + ".java"

    src_zip = jdk_src_zip(jdt_uri)
    if not src_zip:
        return None

    target = os.path.join(cache_dir(), cache_key(src_zip), relpath)
    if os.path.exists(target):
        return target

    try:
        with zipfile.ZipFile(src_zip) as archive:
            data = None
            # JDK 9+ layout: <module>/<package path>; older layout: <package path>
            for entry in (f"{match.group('module')}/{relpath}", relpath):
                try:
                    data = archive.read(entry)
                    break
                except KeyError:
                    continue
            if data is None:
                return None
    except OSError:
        return None

    os.makedirs(os.path.dirname(target), exist_ok=True)
    tmp = target + ".tmp"
    with open(tmp, "wb") as handle:
        handle.write(data)
    os.replace(tmp, target)
    return target


def rewrite_location(location):
    """Rewrite a Location/LocationLink dict; returns the dict (possibly new)."""
    uri = location.get("uri") or location.get("targetUri") or ""
    if not uri.startswith("jdt://"):
        return location
    path = materialize(uri)
    if not path:
        return location
    file_uri = "file://" + path
    if "targetUri" in location:
        location = dict(location)
        location["targetUri"] = file_uri
        location.setdefault("targetRange", location.get("targetSelectionRange"))
        return location
    start = location.get("range", {}).get("start", {"line": 0, "character": 0})
    end = location.get("range", {}).get("end", start)
    return {"uri": file_uri, "range": {"start": start, "end": end}}


def rewrite_response(message):
    result = message.get("result")
    if isinstance(result, list):
        message["result"] = [rewrite_location(loc) for loc in result]
    elif isinstance(result, dict):
        message["result"] = rewrite_location(result)
    return message


def client_to_server(server):
    while True:
        message = read_message(sys.stdin.buffer)
        if message is None:
            break
        method = message.get("method")
        if os.environ.get("JDTLS_HELIX_DEBUG"):
            print(
                f"[jdtls-helix] -> {method or message.get('id')}",
                file=sys.stderr,
                flush=True,
            )
        if method == "initialize":
            params = message.setdefault("params", {})
            options = params.get("initializationOptions")
            if not isinstance(options, dict):
                options = {}
                params["initializationOptions"] = options
            capabilities = options.get("extendedClientCapabilities")
            if not isinstance(capabilities, dict):
                capabilities = {}
                options["extendedClientCapabilities"] = capabilities
            capabilities["classFileContentsSupport"] = True
            if os.environ.get("JDTLS_HELIX_DEBUG"):
                print(
                    f"[jdtls-helix] init options: {json.dumps(options)}",
                    file=sys.stderr,
                    flush=True,
                )
        elif method and "id" in message:
            with pending_lock:
                pending[message["id"]] = method
        write_message(server.stdin, message)
    try:
        server.stdin.close()
    except OSError:
        pass


def server_to_client(server):
    while True:
        message = read_message(server.stdout)
        if message is None:
            break
        if "id" in message and ("result" in message or "error" in message):
            with pending_lock:
                method = pending.pop(message["id"], None)
            if method in LOCATION_METHODS and "result" in message:
                message = rewrite_response(message)
        write_message(sys.stdout.buffer, message)
    os._exit(0)


def main():
    if len(sys.argv) < 2:
        print(__doc__, file=sys.stderr)
        return 2
    server = subprocess.Popen(
        sys.argv[1:],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=sys.stderr.fileno(),
    )
    reader = threading.Thread(target=server_to_client, args=(server,), daemon=True)
    reader.start()
    client_to_server(server)
    server.wait()
    return server.returncode


if __name__ == "__main__":
    sys.exit(main())
