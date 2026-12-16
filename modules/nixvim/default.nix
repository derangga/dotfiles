{ pkgs, ... }:

{
  imports = [
    ./options.nix
    ./keymaps.nix
    ./autocmds.nix
    ./leaf
    ./image
    ./cmdline
    ./plugins
  ];

  programs.nixvim = {
    nixpkgs.useGlobalPackages = true;
    enable = true;
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;

    # lz.n powers per-plugin lazy loading (see plugins/*.nix lazyLoad settings).
    plugins.lz-n.enable = true;

    extraPackages = with pkgs; [
      fd
      nixfmt
      nixd
      ripgrep
      prettier
      stylua
      shfmt
      gofumpt
      gotools
      vscode-js-debug
    ];

    extraConfigLuaPre = ''
      -- ClearRegisters utility command
      vim.api.nvim_create_user_command("ClearRegisters", function()
        local regs = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/-"'
        for i = 1, #regs do
          vim.fn.setreg(regs:sub(i, i), {})
        end
      end, {})
    '';
  };
}
