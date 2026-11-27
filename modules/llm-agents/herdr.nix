{
  pkgs,
  lib,
  llm-agents,
  ...
}:
let
  llmPkgs = llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
  toml = pkgs.formats.toml { };
  herdrReview = pkgs.callPackage ./herdr-review.nix { };
  # Only the binary goes on PATH, not the plugin tree with its README.md and manifest.
  herdrReviewBin = pkgs.runCommandLocal "herdr-review-bin" { } ''
    mkdir -p $out/bin
    ln -s ${herdrReview}/bin/herdr-review $out/bin/herdr-review
  '';

  herdrNav = pkgs.writeShellApplication {
    name = "herdr-nav";
    runtimeInputs = [ pkgs.jq ];
    text = builtins.readFile ./herdr-nav.sh;
  };

  navKey = dir: key: {
    inherit key;
    type = "shell";
    command = "${herdrNav}/bin/herdr-nav ${dir}";
    description = "navigate ${dir} (vim/herdr)";
  };

  pluginKey = plugin: key: command: description: {
    inherit key description;
    type = "plugin_action";
    command = "${plugin}.${command}";
  };
in
{
  home.packages = [
    llmPkgs.herdr
    herdrReviewBin
  ];

  home.file.".agents/skills/herdr-review/SKILL.md".source =
    "${herdrReview}/skills/herdr-review/SKILL.md";

  home.activation.linkHerdrReview = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    $DRY_RUN_CMD ${llmPkgs.herdr}/bin/herdr plugin link ${herdrReview}
  '';

  xdg.configFile."herdr/config.toml".source = toml.generate "herdr-config" {
    onboarding = false;
    theme.name = "catppuccin";
    ui = {
      toast.delivery = "terminal";
      sidebar = {
        agents.rows = [
          [
            "state_icon"
            "workspace"
          ]
          [
            "state_text"
            "agent"
          ]
        ];
      };
      sidebar_min_width = 32;
      sidebar_start_collapsed = true;
      sidebar_collapsed_mode = "hidden";
    };
    keys = {
      rename_tab = "prefix+,";
      indexed = {
        workspaces = "ctrl+shift";
        tabs = "ctrl";
        agents = "alt";
      };
      command = [
        (navKey "left" "ctrl+h")
        (navKey "down" "ctrl+j")
        (navKey "up" "ctrl+k")
        (navKey "right" "ctrl+l")
        (pluginKey "review" "prefix+i" "open" "review the diff")
        (pluginKey "review" "prefix+shift+i" "send" "send review comments to the agent")
        (pluginKey "review" "prefix+o" "message" "review the agent's last message")
      ];
    };
  };
}
