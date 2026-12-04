{
  pkgs,
  ...
}:

# Helix shares the Neovim toolchain: LSP servers, formatters and linters all come
# from home-manager/modules/neovim.nix and are found on PATH, so languages.toml
# (home-manager/dotfiles/helix) only says which one to run per language. The two
# wrappers below exist because those two tools need absolute store paths as
# arguments, which a static TOML file cannot carry.
let
  lldbRoot = "${pkgs.vscode-extensions.vadimcn.vscode-lldb}/share/vscode/extensions/vadimcn.vscode-lldb";

  # CodeLLDB as a plain DAP command: the adapter and the liblldb it must load.
  codelldb = pkgs.writeShellScriptBin "codelldb" ''
    exec ${lldbRoot}/adapter/codelldb --liblldb ${lldbRoot}/lldb/lib/liblldb.so "$@"
  '';

  # Two JDT problems are fixed by a small stdio proxy
  # (dotfiles/scripts/jdtls-helix.py) rather than by configuration, because
  # languages.toml cannot express either of them:
  #   * jdtls needs Lombok as a javaagent and a heap cap, and Helix has no hook
  #     for JVM arguments (the cap beats the 1/4-of-RAM default on a big
  #     workspace);
  #   * JDK classes live in the runtime image, so JDT answers go-to-definition
  #     with jdt:// virtual documents that Helix refuses to open. The proxy turns
  #     them into file:// locations by extracting the source from the JDK's own
  #     src.zip, which is what makes `gd` work on java.lang.String & co.
  jdtls-helix = pkgs.writeShellScriptBin "jdtls-helix" ''
    exec ${pkgs.python3}/bin/python3 ${../dotfiles/scripts/jdtls-helix.py} \
      ${pkgs.jdt-language-server}/bin/jdtls \
      --jvm-arg=-javaagent:${pkgs.lombok}/share/java/lombok.jar \
      --jvm-arg=-Xmx3G "$@"
  '';
in
{
  home.packages = [
    pkgs.helix
    codelldb
    jdtls-helix
  ];
}
