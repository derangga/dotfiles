{ ... }:

{
  programs.nixvim = {
    extraFiles."lua/cmdline-popup.lua".source = ./cmdline.lua;
    extraConfigLua = ''
      require("cmdline-popup").setup()
    '';
  };
}
