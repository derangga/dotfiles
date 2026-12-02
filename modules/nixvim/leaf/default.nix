{ ... }:

{
  programs.nixvim = {
    extraFiles."lua/leaf-view.lua".source = ./leaf.lua;
    extraFiles."lua/leaf-view/graphics.lua".source = ./graphics.lua;
    extraConfigLua = ''
      require("leaf-view").setup()
    '';
  };
}
