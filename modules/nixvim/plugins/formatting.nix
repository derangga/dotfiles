{ ... }:

let
  # The project's own formatter if it has a config (see formatters.* below), else prettier.
  jsFormatters = {
    __unkeyed-1 = "biome";
    __unkeyed-2 = "oxfmt";
    __unkeyed-3 = "prettier";
    stop_after_first = true;
  };
  biomeOrPrettier = {
    __unkeyed-1 = "biome";
    __unkeyed-2 = "prettier";
    stop_after_first = true;
  };
in
{
  programs.nixvim = {
    plugins.conform-nvim = {
      enable = true;
      settings = {
        formatters_by_ft = {
          lua = [ "stylua" ];
          css = biomeOrPrettier;
          go = [
            "goimports"
            "gofumpt"
          ];
          html = [ "prettier" ];
          javascript = jsFormatters;
          javascriptreact = jsFormatters;
          json = biomeOrPrettier;
          nix = [ "nixfmt" ];
          rust = [ "rustfmt" ];
          typescript = jsFormatters;
          typescriptreact = jsFormatters;
          vue = jsFormatters;
          sh = [ "shfmt" ];
        };
        formatters.biome.require_cwd = true;
        formatters.oxfmt.require_cwd = true;
        default_format_opts = {
          timeout_ms = 3000;
          lsp_format = "fallback";
        };
        # Format on save, respecting the <leader>uf / <leader>uF autoformat toggles.
        format_on_save = {
          __raw = ''
            function(bufnr)
              if vim.g.autoformat == false or vim.b[bufnr].autoformat == false then
                return
              end
              return { timeout_ms = 3000, lsp_format = "fallback" }
            end
          '';
        };
      };
    };

    keymaps = [
      {
        mode = [
          "n"
          "x"
        ];
        key = "<leader>cF";
        action.__raw = ''
          function()
            require("conform").format({ formatters = { "injected" }, timeout_ms = 3000 })
          end
        '';
        options.desc = "Format Injected Langs";
      }
    ];
  };
}
