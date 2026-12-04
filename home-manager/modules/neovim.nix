{
  pkgs,
  config,
  lib,
  ...
}:

# Neovim: LazyVim config lives in home-manager/dotfiles/nvim. lazy.nvim fetches
# the plugins at runtime, so everything declared here is a binary Neovim shells
# out to: LSP servers, formatters, linters, tree-sitter CLI, debug adapters.
# Helix (home-manager/modules/helix.nix) reuses the same binaries from PATH.
# Mason is disabled in the Neovim config, since its runtime downloads do not run
# on NixOS.
let
  # CodeLLDB ships as a VSCode extension; Neovim needs the adapter script and
  # liblldb as plain paths.
  lldbRoot = "${pkgs.vscode-extensions.vadimcn.vscode-lldb}/share/vscode/extensions/vadimcn.vscode-lldb";

  # vscode-java-test's jacoco 0.8.14 imports org.objectweb.asm.* from
  # [9.9.0,9.10.0) while jdtls 1.62 ships asm 9.10.1, so without these the
  # java-test bundle stays unresolved and test running is dead.
  asmForJavaTest = pkgs.fetchurl {
    url = "https://repo1.maven.org/maven2/org/ow2/asm/asm/9.9.1/asm-9.9.1.jar";
    hash = "sha256-bzgoohXJIAWaXvovtVwjPWxU7FytypnOGxvdEAd8fd0=";
  };
  asmCommonsForJavaTest = pkgs.fetchurl {
    url = "https://repo1.maven.org/maven2/org/ow2/asm/asm-commons/9.9.1/asm-commons-9.9.1.jar";
    hash = "sha256-wjGeAUznGZ8rf31W1ruZGGMWjD9LbNbJ9UKkk37374g=";
  };
  asmTreeForJavaTest = pkgs.fetchurl {
    url = "https://repo1.maven.org/maven2/org/ow2/asm/asm-tree/9.9.1/asm-tree-9.9.1.jar";
    hash = "sha256-DzVVCWtyC4ILusqwtRVYm+4CAL7gmb2hTFYXOK6De6E=";
  };
  asmAnalysisForJavaTest = pkgs.fetchurl {
    url = "https://repo1.maven.org/maven2/org/ow2/asm/asm-analysis/9.9.1/asm-analysis-9.9.1.jar";
    hash = "sha256-YmC//I7ACN0bcTcCx5lOLJTRiKPaW++ehyeKFt9qdSI=";
  };
  asmUtilForJavaTest = pkgs.fetchurl {
    url = "https://repo1.maven.org/maven2/org/ow2/asm/asm-util/9.9.1/asm-util-9.9.1.jar";
    hash = "sha256-xeu76vaBJq8JS0L6SAD1m8RBOr0C2Vua761yLNJX4gc=";
  };

  # hadolint 2.15.1 depends on spdx-1.1.x, which only configures against
  # Cabal-syntax >= 3.16 (GHC 9.14), while the default haskellPackages here are
  # GHC 9.12, so `pkgs.hadolint` cannot build. Take it from the GHC 9.10 set
  # (Cabal-syntax 3.10 is inside spdx's allowed range) and skip its test suite,
  # which fails upstream on the newer rule set.
  hadolintGhc910 = pkgs.haskell.lib.dontCheck pkgs.haskell.packages.ghc910.hadolint;

  # jdtls bundles for Java debugging, which Mason would otherwise install into
  # ~/.local/share/nvim. The java-test plugin needs its whole server directory as
  # OSGi bundles (JUnit 4/5/6 runtimes, jacoco, junit-platform), which is what
  # vscode-java-test hands to jdtls as `server/*.jar` too.
  javaBundles = pkgs.runCommandLocal "jdtls-java-bundles" { } ''
    mkdir -p $out
    cp ${pkgs.vscode-extensions.vscjava.vscode-java-debug}/share/vscode/extensions/vscjava.vscode-java-debug/server/*.jar $out/
    cp ${pkgs.vscode-extensions.vscjava.vscode-java-test}/share/vscode/extensions/vscjava.vscode-java-test/server/*.jar $out/
    cp ${asmForJavaTest} $out/org.objectweb.asm_9.9.1.jar
    cp ${asmCommonsForJavaTest} $out/org.objectweb.asm.commons_9.9.1.jar
    cp ${asmTreeForJavaTest} $out/org.objectweb.asm.tree_9.9.1.jar
    cp ${asmAnalysisForJavaTest} $out/org.objectweb.asm.tree.analysis_9.9.1.jar
    cp ${asmUtilForJavaTest} $out/org.objectweb.asm.util_9.9.1.jar
  '';
in
{
  home.packages = with pkgs; [
    neovim
    tree-sitter # nvim-treesitter compiles parsers on demand
    gnutar # nvim-treesitter unpacks parser sources

    # lua
    lua-language-server
    stylua

    # nix
    statix

    # typescript / javascript / json / css / html
    vtsls
    typescript
    vscode-langservers-extracted
    prettier

    # python
    pyright

    # rust
    rust-analyzer
    rustc
    clippy
    rustfmt
    cargo-nextest # neotest-rust

    # java
    google-java-format
    lombok # javaagent for jdtls, so generated getters/setters/log resolve

    # clojure
    clojure-lsp
    clj-kondo

    # xml
    lemminx
    xmlformat
    libxml2 # xmllint

    # yaml / markdown
    yaml-language-server
    marksman
    markdownlint-cli2

    # sql
    sqls
    sqlfluff
    sqlite # dadbod connections

    # shell
    bash-language-server
    shfmt
    shellcheck

    # toml
    taplo

    # docker
    dockerfile-language-server
    docker-compose-language-service
    hadolintGhc910

    # ansible / helm
    ansible-language-server
    helm-ls

    # debug adapters
    vscode-js-debug # `js-debug`: node/js/ts DAP server

    # octo.nvim (GitHub PR review) shells out to gh
    gh
  ];

  # home-manager symlinks the config out of the store, and every store file has
  # the same mtime (a second past the epoch). vim.loader keys its bytecode cache
  # on path + mtime + size, so after a switch it happily keeps serving the
  # previous version of a Lua file whose size did not change. Drop the cache.
  home.activation.nvimLoaderCache = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run rm -rf "${config.xdg.cacheHome}/nvim/luac"
  '';

  # Paths the Lua config cannot know about; Neovim requires this module from
  # lua/plugins/dap.lua.
  xdg.configFile."nvim/lua/config/nix-paths.lua".text = ''
    -- Generated by home-manager (home-manager/modules/neovim.nix). Do not edit.
    return {
      codelldb = "${lldbRoot}/adapter/codelldb",
      codelldb_lib = "${lldbRoot}/lldb/lib/liblldb.so",
      java_debug_bundles = "${javaBundles}",
      lombok_jar = "${pkgs.lombok}/share/java/lombok.jar",
    }
  '';
}
