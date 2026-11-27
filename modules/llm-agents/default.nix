{
  pkgs,
  lib,
  fff-nvim,
  llm-agents,
  ...
}:
let
  system = pkgs.stdenv.hostPlatform.system;
  fffMcp = fff-nvim.packages.${system}.fff-mcp;
  llmPkgs = llm-agents.packages.${system};
  toml = pkgs.formats.toml { };

  fffMcpBin = "${fffMcp}/bin/fff-mcp";
  leaf = pkgs.callPackage ./leaf.nix { };
in
{
  home.packages = [
    fffMcp
    llmPkgs.agent-browser
    llmPkgs.beads
    llmPkgs.beads-viewer
    llmPkgs.claude-code
    llmPkgs.hunk
    leaf
    llmPkgs.plannotator
    llmPkgs.rtk
  ];

  # llm-agents' claude-code wrapper defaults CLAUDE_CODE_CERT_STORE to "system", whose macOS store
  # fails to verify api.anthropic.com (UNABLE_TO_GET_ISSUER_CERT_LOCALLY); hand it nixpkgs' cacert.
  home.sessionVariables.NODE_EXTRA_CA_CERTS = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";

  home.file.".agents/skills/plan-playbook/SKILL.md".source = ./plan-playbook/SKILL.md;
  home.file.".claude/skills/plan-playbook/SKILL.md".source = ./plan-playbook/SKILL.md;
  home.file.".claude-work/skills/plan-playbook/SKILL.md".source = ./plan-playbook/SKILL.md;

  xdg.configFile."hunk/config.toml".source = toml.generate "hunk-config" {
    theme = "catppuccin-macchiato";
    mode = "auto";
    vcs = "git";
  };

  xdg.configFile."leaf/config.toml".source = toml.generate "leaf-config" {
    reader.max_width = 120;
  };

  # Claude Code mutates ~/.claude.json at runtime, so it can't be a managed
  # symlink; patch the fff MCP entry in place on each activation instead.
  home.activation.configureFffMcp = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    patch_fff() {
      claudeJson="$1"
      [ -f "$claudeJson" ] || [[ -v DRY_RUN ]] || echo '{}' > "$claudeJson"
      tmp=$(mktemp)
      ${pkgs.jq}/bin/jq \
        '.mcpServers.fff = {type: "stdio", command: "${fffMcpBin}", args: []}' \
        "$claudeJson" > "$tmp" && $DRY_RUN_CMD mv "$tmp" "$claudeJson"
    }
    patch_fff "$HOME/.claude.json"
    # Second account (work) lives in its own config dir; patch it only if set up.
    [ -d "$HOME/.claude-work" ] && patch_fff "$HOME/.claude-work/.claude.json"
  '';

  # Append claude-md/CLAUDE.md to each global CLAUDE.md once, preserving the
  # existing content (e.g. the @RTK.md include). Skipped when the first line is already present.
  home.activation.configureClaudeMd = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    src=${./claude-md/CLAUDE.md}
    marker="$(head -n 1 "$src")"
    patch_md() {
      claudeMd="$1/CLAUDE.md"
      $DRY_RUN_CMD mkdir -p "$1"
      $DRY_RUN_CMD touch "$claudeMd"
      ${pkgs.gnugrep}/bin/grep -qxF "$marker" "$claudeMd" 2>/dev/null || [[ -v DRY_RUN ]] || \
        { printf '\n'; cat "$src"; } >> "$claudeMd"
    }
    patch_md "$HOME/.claude"
    [ -d "$HOME/.claude-work" ] && patch_md "$HOME/.claude-work"
  '';
}
