{
  pkgs,
  inputs,
  ...
}:

let
  system = pkgs.stdenv.hostPlatform.system;
  llm-agents = inputs.llm-agents.packages.${system};
  pi-pack = inputs.pi-pack.lib;
in
{
  # pi (AI coding agent) and dsh (deepseek-harness), both packaged upstream in
  # llm-agents.nix so they share a single versioned source. pi is also pulled
  # transitively by pi-pack, but keeping it explicit here documents the intent.
  home.packages = [
    llm-agents.pi
    llm-agents.dsh
  ];

  # Declarative DeepSeek model list. pi's baked catalog only advertises
  # `deepseek-flash` and `deepseek-v4-pro`, while api.deepseek.com also
  # accepts the legacy `deepseek-chat`/`deepseek-reasoner` names and the
  # experimental `deepseek-v4-flash-vision-exp` id (all verified against the
  # /chat/completions endpoint). Listing them here keeps the whole DeepSeek
  # lineup visible in `/model` across pi updates.
  home.file.".pi/agent/models.json".source = ../pi/models.json;

  # Third-party skill that pi-pack does not ship. unslop edits prose for AI
  # tells (surface vocabulary plus narrative structure) and keeps relative
  # references/presets working, so the whole repo goes in.
  home.file.".pi/agent/skills/unslop".source = pkgs.fetchFromGitHub {
    owner = "theclaymethod";
    repo = "unslop";
    rev = "0f4a07f5ca8bb400b4d4450b00d67c6e4a30b85a";
    hash = "sha256-z1JxV2ufLNWDG7WpqPGRvRIfWf1CkieZv8GiA2C2XvE=";
  };

  # Hunk ships an agent skill for steering a live review session
  # (`hunk session list/get/review/navigate/comment/highlight`), which is how
  # the TUI gets driven from here without spawning a second viewer. Linked from
  # the installed package so it tracks the hunk version.
  home.file.".pi/agent/skills/hunk-review".source = "${pkgs.hunk}/skills/hunk-review";

  # pi-pack resources (extensions/skills/prompts/themes) into ~/.pi/agent/.
  programs.pi-pack = {
    enable = true;
    # All resources by default; trim here to opt out of a specific extension or
    # skill (dependency packages follow via the module's resourcePackages map).
    inherit (pi-pack)
      extensions
      skills
      prompts
      themes
      ;
  };
}
