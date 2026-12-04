# kubecfg (kadirbelkuyu/kubecfg) is a kubeconfig manager with a TUI, context
# groups, health checks, and guarded sessions. Unrelated to nixpkgs' `kubecfg`,
# which is the Bitnami jsonnet-based tool, so it is packaged here under a name
# of its own. Upstream ships no flake, only a Go module and goreleaser config.
{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:

buildGoModule rec {
  pname = "kubecfg-kadirbelkuyu";
  version = "0.2.3";

  src = fetchFromGitHub {
    owner = "kadirbelkuyu";
    repo = "kubecfg";
    tag = "v${version}";
    hash = "sha256-uQgKIWvynIiqoCm5jAiSvvQMbFC2kVHo7TdqRaVzF34=";
  };

  vendorHash = "sha256-haPkcshEZkEmVbqj9SdmPqJyRBG7CdLFo/PumE8EBPQ=";

  # goreleaser also injects commit and build date. Both are left empty here:
  # the date breaks reproducibility, and `kubecfg version` reporting "none"
  # for the commit is better than a made-up value.
  ldflags = [
    "-s"
    "-w"
    "-X github.com/kadirbelkuyu/kubecfg/cmd.version=${version}"
  ];

  meta = {
    description = "Kubeconfig manager with context switching, groups, health checks and guarded sessions";
    homepage = "https://github.com/kadirbelkuyu/kubecfg";
    license = lib.licenses.mit;
    mainProgram = "kubecfg";
    platforms = lib.platforms.unix;
  };
}
