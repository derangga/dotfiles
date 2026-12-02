{ terminal, lib, ... }:
{
  catppuccin = {
    enable = true;
    autoEnable = false;
    flavor = "macchiato"; # latte, frappe, macchiato, mocha

    atuin = {
      enable = true;
      accent = "blue";
    };
    bat.enable = true;
    btop.enable = true;
    fish.enable = true;
    fzf.enable = true;
    ghostty.enable = lib.mkIf (terminal == "ghostty") true;
    lazygit = {
      enable = true;
      accent = "blue";
    };
    yazi = {
      enable = true;
      accent = "blue";
    };
  };
}
