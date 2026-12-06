{
  config,
  pkgs,
  lib,
  ...
}:
{
  programs.omniwm = {
    enable = true;
    # ponytail: nixpkgs lags the releases and this host runs a newer macOS than
    # 0.6.8 was built for. Drop the override once nixpkgs ships 0.9.0 or later.
    package = pkgs.omniwm.overrideAttrs rec {
      version = "0.9.0";
      src = pkgs.fetchurl {
        url = "https://github.com/OmniNull/OmniWM/releases/download/v${version}/OmniWM-v${version}.zip";
        hash = "sha256-yASw8mAXBvRs58Ue3xcy1Kjh4R0INDnNnsOZqyqCkVc=";
      };
    };
  };

  # Since 0.8.0 OmniWM writes through symlinks instead of replacing them, so a
  # link into the store blocks every save. Install writable copies instead; each
  # switch still overwrites them, so Settings window changes last until then.
  # settings.luau is the file OmniWM wrote when it converted the old TOML. To keep
  # a Settings window change, copy the file back over the one in this module.
  # The home-manager settings option only writes TOML, which 0.9.0 no longer reads.
  home.activation.omniwmSettings =
    let
      dir = "${config.xdg.configHome}/omniwm";
    in
    lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      run rm -f "${dir}/settings.toml" "${dir}/shell/shell.toml" "${dir}/settings.luau" "${dir}/shell/shell.luau"
      run install -D -m 644 ${./settings.luau} "${dir}/settings.luau"
      run install -D -m 644 ${./shell.luau} "${dir}/shell/shell.luau"
      run rm -rf "${dir}/shell/wayline"
    '';
}
