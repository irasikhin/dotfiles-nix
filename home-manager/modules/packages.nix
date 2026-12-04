{
  pkgs,
  inputs,
  system,
  ...
}:

let
  pkgsHelm3 = import inputs.nixpkgs-helm3 { inherit system; };
  myHelm = pkgsHelm3.wrapHelm pkgsHelm3.kubernetes-helm {
    plugins = with pkgsHelm3.kubernetes-helmPlugins; [
      helm-diff
      helm-secrets
      helm-s3
    ];
  };
  myHelmfile = pkgs.helmfile.override {
    inherit (myHelm.passthru) pluginsDir;
  };
  taskwarriorAsTw = pkgs.runCommand "taskwarrior-tw" { } ''
    mkdir -p $out/bin
    ln -s ${pkgs.taskwarrior3}/bin/task $out/bin/tw
  '';
  postgresqlClient = pkgs.runCommand "postgresql-client-${pkgs.postgresql.version}" { } ''
    mkdir -p $out/bin
    for b in psql pg_dump pg_dumpall pg_restore pg_isready \
             createdb dropdb createuser dropuser \
             clusterdb reindexdb vacuumdb pgbench; do
      ln -s ${pkgs.postgresql}/bin/$b $out/bin/$b
    done
  '';
  maven4AsMvn4 =
    pkgs.runCommand "maven4-mvn4-${pkgs.maven_4.version}"
      {
        nativeBuildInputs = [ pkgs.makeWrapper ];
      }
      ''
        mkdir -p $out/bin
        ln -s ${pkgs.maven_4}/bin/mvn $out/bin/mvn4
        ln -s ${pkgs.maven_4}/bin/mvnDebug $out/bin/mvnDebug4
        makeWrapper ${pkgs.maven_4}/bin/mvn $out/bin/mvnup --add-flags --up
        makeWrapper ${pkgs.maven_4}/bin/mvn $out/bin/mvnenc --add-flags --enc
        makeWrapper ${pkgs.maven_4}/bin/mvn $out/bin/mvnsh --add-flags --shell
      '';
  express = pkgs.callPackage ../pkgs/express.nix {
    src = inputs.express-appimage;
  };
  yaamp = pkgs.callPackage ../pkgs/yaamp.nix { };
  cypher-shell = pkgs.callPackage ../pkgs/cypher-shell.nix { };
  kubecfg = pkgs.callPackage ../pkgs/kubecfg.nix { };
  # obsidian.md times out from this network, so the logo SVG nixpkgs'
  # obsidian fetches is vendored (byte-identical, hash verified below). This
  # fixed-output derivation lands on the exact store path nixpkgs' fetchurl
  # expects, so the build uses the local copy instead of the dead URL.
  obsidianIcon = pkgs.runCommand "obsidian-logo-gradient.svg" {
    outputHash = "sha256-EZsBuWyZ9zYJh0LDKfRAMTtnY70q6iLK/ggXlplDEoA=";
    outputHashMode = "flat";
    outputHashAlgo = "sha256";
  } "cp ${../pkgs/obsidian-logo-gradient.svg} $out";
  # download.jetbrains.com is geo-blocked here (HTTP 451), so fetch the IDEs
  # from the JetBrains mirrors instead (byte-identical archives, same hash).
  # The mirrors started answering 404 for the 2026.2.3 archive, so it was
  # downloaded through the yggdrasil SOCKS5 peer and pre-seeded into the store
  # with `nix-store --add-fixed sha256`; repeat that for version bumps.
  jetbrainsMirrors = [
    "download-cdn.jetbrains.com"
    "download-cf.jetbrains.com"
  ];
  withJetbrainsMirrors =
    drv:
    drv.overrideAttrs (old: {
      src = pkgs.fetchurl {
        urls = builtins.concatMap (
          url: map (host: builtins.replaceStrings [ "download.jetbrains.com" ] [ host ] url) jetbrainsMirrors
        ) old.src.urls;
        inherit (old.src) hash;
      };
    });
  ideaPlugins = inputs.nix-jetbrains-plugins.plugins.${system}.idea."${pkgs.jetbrains.idea.version}";
  ideaWithPlugins = pkgs.jetbrains.plugins.addPlugins (withJetbrainsMirrors pkgs.jetbrains.idea) (
    map (id: ideaPlugins.${id}) [
      "IdeaVIM"
      "org.jetbrains.IdeaVim-EasyMotion"
      "com.joshestein.ideavim-quickscope"
      "IdeaVimExtension"
      "AceJump"
      "eu.theblob42.idea.whichkey"
      "org.yelog.ideavim.flash"
      "com.github.dankinsoid.multicursor"
      "com.github.eig114.darkburn"
      "ru.adelf.idea.dotenv"
      "com.github.lonre.gruvbox-intellij-theme"
      "indent-rainbow.indent-rainbow"
      "izhangzhihao.rainbow.brackets.lite"
      "Lombook Plugin"
      "org.mapstruct.intellij"
      "nix-idea"
      "com.andrey4623.rainbowcsv"
      "com.github.smashedtoatoms.zenburn"
    ]
  );
in
{
  home.packages = with pkgs; [
    htop
    unzip
    zip
    (pkgs.python3.withPackages (python-pkgs: [
      python-pkgs.pandas
      python-pkgs.requests
      python-pkgs.click
      python-pkgs.pyyaml
      python-pkgs.jinja2
      python-pkgs.distlib
      python-pkgs.pykeepass
      ansible
    ]))
    nodejs
    clang
    zig
    gnumake
    git
    git-fame
    git-quick-stats
    lua
    just
    lazygit
    tig # keyboard-only repo browser: log, diff, blame, refs
    hunk # TUI diff reviewer: split view, file sidebar, git/jj aware
    lazydocker
    bat
    fzf
    ripgrep
    jq
    pkl
    tree
    eza
    foot
    ghostty
    curl
    kitty
    chafa
    screen
    fd
    antigen
    docker
    zsh-autosuggestions
    pango
    fira-code
    nerd-fonts.fira-code
    pass
    passExtensions.pass-import
    bc
    wl-clipboard
    networkmanagerapplet
    maven
    maven4AsMvn4
    telegram-desktop
    express
    yaamp
    font-awesome
    ideaWithPlugins
    acpi
    brightnessctl
    lshw
    pamixer
    brillo
    gparted
    parted
    bash
    swaybg
    swayidle
    swaylock-effects
    imagemagick
    openconnect
    networkmanager-openconnect
    spotify
    ansible
    go-task
    dig
    inetutils
    (pkgs.lib.hiPrio pkgs.traceroute)
    libreoffice
    # Outlook-compatible mail client for work mail: Evolution speaks Exchange Web
    # Services (EWS) via evolution-ews, which covers Exchange Server, Exchange
    # Online / Microsoft 365 (incl. OAuth2) -- mail, calendar, GAL. Thunderbird
    # is not an option here: it has no EWS/OWA support without the paid Owl addon.
    #
    # NOTE for a fresh install: the EDS D-Bus service files
    # (org.gnome.evolution.dataserver.Sources5 etc.) land in ~/.nix-profile/share,
    # but the running session bus (dbus-broker) only scans service dirs at start,
    # so Evolution dies with "Another Evolution instance may be unresponsive.
    # ... no owner found". Fix once per session:
    #   systemctl --user reload dbus-broker.service    (or just re-login)
    evolution
    evolution-ews
    cloc
    delta
    vscode
    zoom-us
    sshpass
    oath-toolkit
    yamllint
    postgresqlClient
    obsidian
    ticktick
    yq-go
    pnpm
    insomnia
    kubectl
    kustomize
    cointop
    quarkus
    qrencode
    httpie
    httpie-desktop
    bruno
    skopeo
    nmap
    kind
    k3d
    devspace
    sops
    age
    myHelm
    myHelmfile
    cargo
    aria2
    proxychains
    speedtest-cli
    # nh managed declaratively via programs.nh in shell.nix
    p7zip
    xarchiver
    watchexec
    yandex-disk
    jira-cli-go
    opentofu
    terranix
    terragrunt
    tflint
    nixfmt
    npins
    treefmt
    jdt-language-server
    mergiraf
    nil
    ytt
    redocly
    clang-tools
    boost
    meson
    inkscape
    openapi-generator-cli
    gimp
    jmeter
    k6
    librechat
    allure
    aichat
    google-chrome
    jbang
    swappy # wayland screenshot annotator: grim|slurp -> swappy, bound to Print in sway
    grim
    slurp
    fuzzel
    cliphist
    swaynotificationcenter
    libnotify
    appimage-run
    python312Packages.psycopg2
    woeusb-ng
    k9s
    deluge
    python312Packages.click
    dbeaver-bin
    cypher-shell # Neo4j CLI, slim build from nixpkgs' neo4j source
    vhs
    hurl
    clojure
    difftastic
    ncdu
    dust
    bottom
    glow
    hwatch
    hyperfine
    lnav
    mktoc
    mkdocs
    keepassxc
    nextcloud-client
    yazi
    ast-grep
    procs
    bandwhich
    jless
    stern
    kubectx
    uv
    ruff
    pre-commit
    gitleaks
    trufflehog
    xh
    sd
    gum
    mods
    duckdb
    visidata
    miller
    websocat
    grpcurl
    posting
    trivy
    infracost
    terraform-docs
    # checkov  # broken: pins aiohttp<3.14.0, nixpkgs ships 3.14.1
    kubeshark
    ktop
    jujutsu
    jjui
    jj-fzf
    gammastep
    clipse
    awww
    wlogout
    presenterm
    lazysql
    devenv
    navi
    trippy
    gping
    doggo
    popeye
    kubectl-tree
    kubectl-neat
    kubectl-view-secret
    kubectl-images # list images per pod/container
    kubectl-klock # live-updating `get` (better watch)
    kubectl-df-pv # disk usage per PersistentVolume
    kubectl-node-shell # root shell on a node
    kubectl-explore # fuzzy API-schema explorer
    kubectl-doctor # cluster health/diagnostics scan
    kubecolor # colorized kubectl output
    kubecm # kubeconfig manager (merge/switch contexts)
    kubecfg # kubeconfig manager (TUI, groups, health checks)
    pgcli
    onefetch
    tokei
    dua
    lazyjj
    frogmouth
    typst
    tinymist
    systemctl-tui
    lazyjournal
    ouch
    fclones
    erdtree
    so
    tealdeer
    glances
    mosh
    asciinema
    asciinema-agg
    earthly
    wtfutil
    restic
    rclone
    croc
    taskwarriorAsTw
    timewarrior
    fabric-ai
    llm
    samply
    sccache
    buildah
    ko
    gpg-tui
    entr
    eww
    yt-dlp
    sniffnet
    fastfetch
    gitui
    git-cliff
    pixi
    aerc
    bluetuith
    cava
    hexyl
    code2prompt
    jnv
    gron
    fx
    ledger
    ledger-live-desktop
    ledger-udev-rules
    feishin
    outline
    inputs.kpass.packages.${system}.default
    inputs.llm-agents-wrappers.packages.${system}.default
    browsers # link/app chooser: default browser + per-URL rules + override picker
    tigervnc
    remmina
    virt-viewer
    vlc
    kooha
    lmstudio
    silverbullet-cli # SilverBullet space client (Lua eval, screenshots, logs)
  ];

  # Realise the vendored Obsidian logo (see `obsidianIcon`) so nixpkgs' icon
  # fetchurl keeps resolving to the local copy, and install it into the
  # hicolor theme along the way.
  home.file.".local/share/icons/hicolor/scalable/apps/obsidian.svg".source = obsidianIcon;
}
