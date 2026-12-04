{
  pkgs,
  lib,
  config,
  flakeDir,
  ...
}:

let
  homeDir = config.home.homeDirectory;
in
{
  home.sessionVariables = {
    EDITOR = "nvim";
    _JAVA_AWT_WM_NONREPARENTING = "1";
    MOZ_ENABLE_WAYLAND = "1";
  };

  home.sessionPath = [
    "$HOME/.config/scripts"
    "$HOME/.local/bin"
  ];
  home.shellAliases = {
    l = "eza";
    ls = "eza";
    cat = "bat --style=plain";
    hs = "fc -rl 1 | fzf";
    ld = "lazydocker";
    psg = "procs";
    bw = "bandwhich";
    jv = "jless";
    ljj = "lazyjj";
    jjf = "jj-fzf";
    sgp = "ast-grep";
    arthas = "jbang arthas@alibaba/arthas";
  };

  programs.direnv = {
    enable = true;
    enableZshIntegration = true;
    nix-direnv.enable = true;
    # uv-installed tools live in ~/.local/bin, which the direnv devshell
    # PATH would otherwise shadow.
    stdlib = ''
      PATH_add "$HOME/.local/bin"
    '';
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
    # Ctrl-R history search: literal matching instead of fuzzy, so `sudo
    # openconnect` does not match `o`, `p`, `e`, `n` scattered across words.
    historyWidget = {
      options = [ "--exact" ];
    };
  };

  programs.gh = {
    enable = true;
    settings.git_protocol = "ssh";
  };

  programs.broot = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.git = {
    enable = true;
    signing.format = null;
    # Contributed ignore rules. `.sediment/` is appended by the pi-pack
    # sediment-memory extension (programs.pi-pack), so keep this file declarative
    # to avoid home-manager clobbering a hand-edited copy.
    ignores = [ "**/.claude/settings.local.json" ];
    settings = {
      merge.conflictStyle = "zdiff3";
      # difftastic behind `git dt`: AST-aware diff for reviewing a branch or a
      # refactor, where line diffs are unreadable. `-p` in the alias sends the
      # output through the pager, because difftastic has none of its own; colour
      # is forced since a pager makes stdout a pipe.
      diff.tool = "difftastic";
      difftool.prompt = false;
      alias.dt = "-p difftool";
      pager.difftool = "less -RFX";
      "difftool.difftastic".cmd = "${pkgs.difftastic}/bin/difft --color always \"$LOCAL\" \"$REMOTE\"";
      # Moves read as moves instead of a delete plus an add; delta picks the
      # colouring up again (its `inspect-raw-lines` is on by default).
      diff.colorMoved = "zebra";
      # hunk behind `git dh`: interactive split-view review of the worktree or a
      # branch, with a file sidebar and scrolling, which `git dt` cannot do.
      alias.dh = "!hunk diff";
    };
  };

  # Take over the pre-existing hand-written ~/.config/git/ignore (its content
  # is now in programs.git.ignores above) so home-manager can manage the file
  # together with the pi-pack contribution.
  xdg.configFile."git/ignore".force = true;

  programs.delta = {
    enable = true;
    enableGitIntegration = true;
    options = {
      navigate = true;
      line-numbers = true;
      side-by-side = true;
      hyperlinks = true;
      syntax-theme = "gruvbox-dark";
      # Put the enclosing function on the hunk header, otherwise a hunk in the
      # middle of a long file says nothing about where it sits.
      hunk-header-style = "file line-number syntax";
      hunk-header-decoration-style = "blue box";
    };
  };

  programs.jujutsu = {
    enable = true;
    settings = {
      ui = {
        default-command = [ "log" ];
        diff-formatter = ":git";
        pager = "delta";
        merge-editor = "mergiraf";
      };

      aliases = {
        l = [ "log" ];
        la = [
          "log"
          "-r"
          "all()"
        ];
        dt = [
          "diff"
          "--tool"
          "difft"
        ];
        tug = [
          "bookmark"
          "advance"
          "--to"
          "@-"
        ];
        push = [
          "git"
          "push"
        ];
        fetch = [
          "git"
          "fetch"
          "--all-remotes"
        ];
      };
    };
  };

  home.activation.jujutsuIdentity = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    jjConfD="${config.xdg.configHome}/jj/conf.d"
    jjIdentity="$jjConfD/00-identity.toml"
    jjName=$(${lib.getExe pkgs.git} config --global --get user.name || true)
    jjEmail=$(${lib.getExe pkgs.git} config --global --get user.email || true)

    if [[ -n $jjName && -n $jjEmail ]]; then
      jjName=''${jjName//\\/\\\\}
      jjName=''${jjName//\"/\\\"}
      jjEmail=''${jjEmail//\\/\\\\}
      jjEmail=''${jjEmail//\"/\\\"}
      run mkdir -p "$jjConfD"
      if [[ ! -v DRY_RUN ]]; then
        printf '[user]\nname = "%s"\nemail = "%s"\n' "$jjName" "$jjEmail" > "$jjIdentity"
      fi
    else
      run rm -f "$jjIdentity"
    fi
  '';

  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
    options = [
      "--cmd j"
    ];
  };

  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    shellAliases = {
      wdapp = "hwatch \"docker ps --format '{{.ID}} {{.Names}}' | grep application\"";
      rebuild = "nh os switch . && nh home switch .";
    };

    oh-my-zsh = {
      enable = true;
      plugins = [
        "git"
        "jj"
        "docker"
        "fzf"
        "kubectl"
        "helm"
        "mvn"
      ];
    };

    history.size = 10000;
    history.ignoreAllDups = true;
    history.path = "$HOME/.zsh_history";
    history.ignorePatterns = [
      "rm *"
      "pkill *"
      "cp *"
    ];

    antidote = {
      enable = true;
      plugins = [
        ''
          zsh-users/zsh-autosuggestions
          ohmyzsh/ohmyzsh path:lib/git.zsh
        ''
      ];
    };

    initContent = ''
      source ${homeDir}/jira.sh;

      bindkey -e

      # Load fzf-tab HERE, not via antidote: it must be sourced after compinit
      # (run by oh-my-zsh above) and after `fzf --zsh` (which binds TAB to its
      # own widget). Sourcing last lets fzf-tab claim TAB on a fully-initialised
      # completion system. Must still precede zsh-syntax-highlighting (loaded
      # after initContent), which is the case.
      source ${pkgs.zsh-fzf-tab}/share/fzf-tab/fzf-tab.plugin.zsh

      # fzf-tab: render the zsh completion menu through fzf.
      # `menu no` hands selection to fzf instead of zsh's builtin menu.
      zstyle ':completion:*' menu no
      # Accept current fzf candidate and keep completing (e.g. cd path segments).
      zstyle ':fzf-tab:*' continuous-trigger '/'
      zstyle ':fzf-tab:*' switch-group ',' '.'
      # Directory listing preview when completing cd.
      zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza -1 --color=always $realpath'

      # Maven module completion via fzf-tab.
      # omz `mvn` plugin uses old-style compctl (fzf-tab can't wrap it) and
      # only offers module *paths*. This compsys wrapper overrides it: reuses
      # omz's goal list, and after -rf/-pl offers `:artifactId` candidates so
      # `mvn ... -rf :<tab>` fuzzy-picks a module to resume from.
      __mvn_artifact_ids() {
        local pom
        for pom in **/pom.xml(N); do
          [[ $pom == *target/* ]] && continue
          # strip <parent>..</parent>, then take this module's own artifactId
          sed -e ':a' -e 'N' -e '$!ba' -e 's#<parent>.*</parent>##' "$pom" \
            | sed -n 's:.*<artifactId>[[:space:]]*\([^<]*\).*:\1:p' | head -1
        done
      }
      _mvn() {
        local prev=$words[CURRENT-1]
        local -a ids dirs reply
        case $prev in
          -rf|--resume-from)
            ids=(''${(f)"$(__mvn_artifact_ids)"})
            compadd -- ''${ids/#/:}
            return ;;
          -pl|--projects)
            ids=(''${(f)"$(__mvn_artifact_ids)"})
            dirs=(''${(f)"$(print -l **/pom.xml(-.N:h))"})
            compadd -- ''${ids/#/:} $dirs
            return ;;
        esac
        listMavenCompletions   # omz: fills $reply with goals/flags/modules
        compadd -a reply
      }
      compdef _mvn mvn mvn4 mvnw mvn-color mvn-or-mvnw

      # terraform-style tools act as their own completer via the bash
      # `complete -C` protocol; bashcompinit bridges them into compsys
      # (so fzf-tab wraps them too).
      autoload -Uz bashcompinit && bashcompinit
      complete -o nospace -C tofu tofu
      complete -o nospace -C terragrunt terragrunt

      eval "$(navi widget zsh)"

      yy() {
        local tmp cwd
        tmp="$(mktemp -t yazi-cwd.XXXXXX)"
        yazi "$@" --cwd-file="$tmp"
        cwd="$(cat "$tmp" 2>/dev/null)"
        if [ -n "$cwd" ] && [ "$cwd" != "$PWD" ]; then
          cd "$cwd"
        fi
        rm -f "$tmp"
      }

      # Restore terminal after an abnormal ssh disconnect. A remote app (vim,
      # tmux, less) puts the terminal into application cursor-key /
      # keypad mode; a clean exit resets it, but a dropped connection leaves it
      # stuck, so local arrow keys / combos then emit garbage until a new pane
      # resets the modes. Reset DECCKM (\e[?1l), numeric keypad (\e>) and
      # bracketed paste (\e[?2004l), then restore sane line settings.
      ssh() {
        command ssh "$@"
        local ret=$?
        printf '\e[?1l\e>\e[?2004l'
        stty sane 2>/dev/null
        return $ret
      }
    '';
  };

  # nix-locate / `, foo` runs any nixpkgs binary without installing.
  # Database comes prebuilt from nix-index-database flake input.
  programs.nix-index.enable = true;
  programs.nix-index-database.comma.enable = true;

  # nh: friendlier `nixos-rebuild` / `home-manager` wrapper with diffs.
  programs.nh = {
    enable = true;
    flake = flakeDir;
    clean = {
      enable = true;
      extraArgs = "--keep-since 7d --keep 5";
    };
  };

  programs.starship = {
    enable = true;
    settings = {
      add_newline = false;

      character = {
        success_symbol = "[❯](bold green)";
        error_symbol = "[❯](bold red)";
      };

      directory = {
        truncation_length = 0;
        truncate_to_repo = false;
      };

      package.disabled = true;

      format = "$username$hostname$localip$shlvl$singularity$kubernetes$directory\${custom.jj}$all";

      custom.jj = {
        description = "jj working-copy change";
        shell = [
          "${pkgs.bash}/bin/bash"
          "--noprofile"
          "--norc"
        ];
        when = ''d=$PWD; while [ -n "$d" ]; do [ -d "$d/.jj" ] && exit 0; d=''${d%/*}; done; exit 1'';
        command = ''jj --ignore-working-copy log --no-graph --color never -r @ -T 'separate(" ", change_id.shortest(4), bookmarks, if(conflict, "conflict"), if(divergent, "divergent"), if(empty, "(empty)"), description.first_line())' '';
        format = "on [$output]($style) ";
        style = "bold purple";
      };
    };
  };
}
