{ ... }:

{
  programs.nixvim = {
    extraFiles."lua/image-view.lua".source = ./image.lua;
    extraConfigLua = ''
      require("image-view").setup()
    '';
  };
}
