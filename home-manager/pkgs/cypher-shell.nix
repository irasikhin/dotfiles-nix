# Cypher Shell (the `cypher-shell` CLI for Neo4j) has no standalone package in
# nixpkgs: upstream ships it inside the Neo4j server tarball, and nixpkgs'
# `neo4j` only exposes it as part of the full ~1.3 GB server closure.
#
# So reuse nixpkgs' `neo4j` source (the version follows nixpkgs automatically)
# but install only the launcher and the jars it puts on the classpath, and run
# it on a jlink'd JRE instead of the full openjdk (962 MB closure).
{
  lib,
  stdenv,
  makeWrapper,
  jre25_minimal,
  neo4j,
}:

let
  # Modules the Bolt driver / cypher-shell actually touch, plus the crypto
  # providers TLS needs. jre25_minimal defaults to java.base only.
  jre = jre25_minimal.override {
    modules = [
      "java.base"
      "java.logging"
      "java.management"
      "java.naming"
      "java.security.jgss"
      "java.security.sasl"
      "java.sql"
      "java.xml"
      "jdk.crypto.cryptoki"
      "jdk.crypto.ec"
      "jdk.management"
      "jdk.unsupported"
      "jdk.zipfs"
    ];
  };
in
stdenv.mkDerivation {
  pname = "cypher-shell";
  inherit (neo4j) version src;

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall

    # The launcher derives its home from its own location and runs java with
    # -classpath "$SCRIPT_DIR/../lib/*", so keep it one level below $out and
    # drop the jars into $out/lib.
    install -Dm555 bin/cypher-shell $out/libexec/cypher-shell
    mkdir -p $out/lib
    cp lib/*.jar $out/lib/

    runHook postInstall
  '';

  postFixup = ''
    makeWrapper $out/libexec/cypher-shell $out/bin/cypher-shell \
      --prefix PATH : ${jre}/bin \
      --set JAVA_HOME ${jre}
  '';

  meta = {
    description = "CLI for connecting to and querying Neo4j over Bolt (Cypher REPL)";
    homepage = "https://neo4j.com/docs/cypher-shell/";
    license = lib.licenses.gpl3;
    mainProgram = "cypher-shell";
    platforms = lib.platforms.unix;
  };
}
