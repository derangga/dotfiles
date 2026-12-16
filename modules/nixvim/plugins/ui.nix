{ ... }:

{
  programs.nixvim = {
    plugins.web-devicons.enable = false;

    plugins.bufferline = {
      enable = true;
      settings.options = {
        close_command.__raw = "function(n) Snacks.bufdelete(n) end";
        right_mouse_command.__raw = "function(n) Snacks.bufdelete(n) end";
        diagnostics = "nvim_lsp";
        always_show_bufferline = false;
        diagnostics_indicator.__raw = ''
          function(_, _, diag)
            local icons = { Error = " ", Warn = " ", Info = " ", Hint = " " }
            local ret = (diag.error and icons.Error .. diag.error .. " " or "")
              .. (diag.warning and icons.Warn .. diag.warning or "")
            return vim.trim(ret)
          end
        '';
        offsets = [
          {
            filetype = "snacks_layout_box";
          }
        ];
        get_element_icon.__raw = ''
          function(opts)
            local ft_icons = {
              octo = " ",
              gh = " ",
              ["markdown.gh"] = " ",
            }
            return ft_icons[opts.filetype]
          end
        '';
        style_preset.__raw = "require('bufferline').style_preset.default";
        themable = true;
        show_buffer_close_icons = true;
        show_close_icon = false;
        separator_style = "thin";
        indicator = {
          style = "icon";
          icon = "▎";
        };
        modified_icon = "● ";
        left_trunc_marker = "";
        right_trunc_marker = "";
      };
      settings.highlights.__raw = ''
        (function()
          local ok, bufferline = pcall(require, "catppuccin.special.bufferline")
          if ok then
            return bufferline.get_theme()
          end
          return {}
        end)()
      '';
    };

    keymaps = [
      {
        mode = "n";
        key = "<leader>bp";
        action = "<Cmd>BufferLineTogglePin<CR>";
        options.desc = "Toggle Pin";
      }
      {
        mode = "n";
        key = "<leader>bP";
        action = "<Cmd>BufferLineGroupClose ungrouped<CR>";
        options.desc = "Delete Non-Pinned Buffers";
      }
      {
        mode = "n";
        key = "<leader>br";
        action = "<Cmd>BufferLineCloseRight<CR>";
        options.desc = "Delete Buffers to the Right";
      }
      {
        mode = "n";
        key = "<leader>bl";
        action = "<Cmd>BufferLineCloseLeft<CR>";
        options.desc = "Delete Buffers to the Left";
      }
      {
        mode = "n";
        key = "<leader>bj";
        action = "<Cmd>BufferLinePick<CR>";
        options.desc = "Pick Buffer";
      }
      {
        mode = "n";
        key = "<S-h>";
        action = "<cmd>BufferLineCyclePrev<cr>";
        options.desc = "Prev Buffer";
      }
      {
        mode = "n";
        key = "<S-l>";
        action = "<cmd>BufferLineCycleNext<cr>";
        options.desc = "Next Buffer";
      }
      {
        mode = "n";
        key = "[b";
        action = "<cmd>BufferLineCyclePrev<cr>";
        options.desc = "Prev Buffer";
      }
      {
        mode = "n";
        key = "]b";
        action = "<cmd>BufferLineCycleNext<cr>";
        options.desc = "Next Buffer";
      }
      {
        mode = "n";
        key = "[B";
        action = "<cmd>BufferLineMovePrev<cr>";
        options.desc = "Move buffer prev";
      }
      {
        mode = "n";
        key = "]B";
        action = "<cmd>BufferLineMoveNext<cr>";
        options.desc = "Move buffer next";
      }
      # snacks notification keymaps
      {
        mode = "n";
        key = "<leader>n";
        action.__raw = ''
          function()
            if Snacks.config.picker and Snacks.config.picker.enabled then
              Snacks.picker.notifications()
            else
              Snacks.notifier.show_history()
            end
          end
        '';
        options.desc = "Notification History";
      }
      {
        mode = "n";
        key = "<leader>un";
        action.__raw = "function() Snacks.notifier.hide() end";
        options.desc = "Dismiss All Notifications";
      }
    ];

    plugins.lualine = {
      enable = true;
      luaConfig.pre = ''
        vim.g.lualine_laststatus = vim.o.laststatus
        if vim.fn.argc(-1) > 0 then
          vim.o.statusline = " "
        else
          vim.o.laststatus = 0
        end

        _G.LualineUtil = {}

        -- Cache the project root per buffer: with globalstatus the statusline
        -- redraws on nearly every cursor move, and vim.fs.root walks the fs.
        local root_cache = {}
        local function get_root()
          local buf = vim.api.nvim_get_current_buf()
          local cached = root_cache[buf]
          if cached == nil then
            local root = vim.fs.root(buf, { ".git", "package.json", "Cargo.toml", "go.mod", "pyproject.toml", "flake.nix" })
            cached = vim.fs.normalize(root or vim.uv.cwd())
            root_cache[buf] = cached
          end
          return cached
        end

        local root_cache_group = vim.api.nvim_create_augroup("lualine_root_cache", { clear = true })
        vim.api.nvim_create_autocmd({ "DirChanged", "BufFilePost" }, {
          group = root_cache_group,
          callback = function() root_cache = {} end,
        })
        vim.api.nvim_create_autocmd("BufDelete", {
          group = root_cache_group,
          callback = function(ev) root_cache[ev.buf] = nil end,
        })

        local function get_cwd()
          return vim.fs.normalize(vim.uv.cwd())
        end

        local function format_hl(self, text, hl_group)
          text = text:gsub("%%", "%%%%")
          if not hl_group or hl_group == "" then
            return text
          end
          self.hl_cache = self.hl_cache or {}
          local lualine_hl_group = self.hl_cache[hl_group]
          if not lualine_hl_group then
            local utils = require("lualine.utils.utils")
            local gui = vim.tbl_filter(function(x) return x end, {
              utils.extract_highlight_colors(hl_group, "bold") and "bold",
              utils.extract_highlight_colors(hl_group, "italic") and "italic",
            })
            lualine_hl_group = self:create_hl({
              fg = utils.extract_highlight_colors(hl_group, "fg"),
              gui = #gui > 0 and table.concat(gui, ",") or nil,
            }, "LV_" .. hl_group)
            self.hl_cache[hl_group] = lualine_hl_group
          end
          return self:format_hl(lualine_hl_group) .. text .. self:get_default_hl()
        end

        function LualineUtil.pretty_path(opts)
          opts = vim.tbl_extend("force", {
            relative = "cwd",
            modified_hl = "MatchParen",
            directory_hl = "",
            filename_hl = "Bold",
            modified_sign = "",
            readonly_icon = " 󰌾 ",
            length = 3,
          }, opts or {})

          return function(self)
            local path = vim.fn.expand("%:p")
            if path == "" then return "" end

            path = vim.fs.normalize(path)
            local root = get_root()
            local cwd = get_cwd()

            if opts.relative == "cwd" and path:find(cwd, 1, true) == 1 then
              path = path:sub(#cwd + 2)
            elseif path:find(root, 1, true) == 1 then
              path = path:sub(#root + 2)
            end

            local parts = vim.split(path, "[\\/]")
            if opts.length ~= 0 and #parts > opts.length then
              parts = { parts[1], "…", unpack(parts, #parts - opts.length + 2, #parts) }
            end

            if opts.modified_hl and vim.bo.modified then
              parts[#parts] = parts[#parts] .. opts.modified_sign
              parts[#parts] = format_hl(self, parts[#parts], opts.modified_hl)
            else
              parts[#parts] = format_hl(self, parts[#parts], opts.filename_hl)
            end

            local dir = ""
            if #parts > 1 then
              dir = table.concat({ unpack(parts, 1, #parts - 1) }, "/")
              dir = format_hl(self, dir .. "/", opts.directory_hl)
            end

            local readonly = ""
            if vim.bo.readonly then
              readonly = format_hl(self, opts.readonly_icon, opts.modified_hl)
            end
            return dir .. parts[#parts] .. readonly
          end
        end

        function LualineUtil.root_dir(opts)
          opts = vim.tbl_extend("force", {
            cwd = false,
            subdirectory = true,
            parent = true,
            other = true,
            icon = "󱉭 ",
            color = function()
              return { fg = Snacks.util.color("Special") }
            end,
          }, opts or {})

          local function get()
            local cwd = get_cwd()
            local root = get_root()
            local name = vim.fs.basename(root)
            if root == cwd then
              return opts.cwd and name
            elseif root:find(cwd, 1, true) == 1 then
              return opts.subdirectory and name
            elseif cwd:find(root, 1, true) == 1 then
              return opts.parent and name
            else
              return opts.other and name
            end
          end

          return {
            function() return (opts.icon and opts.icon .. " ") .. get() end,
            cond = function() return type(get()) == "string" end,
            color = opts.color,
          }
        end

        vim.g.trouble_lualine = true
        function LualineUtil.trouble_symbols()
          local ok, trouble = pcall(require, "trouble")
          if not ok then return { function() return "" end, cond = function() return false end } end
          local symbols = trouble.statusline({
            mode = "symbols",
            groups = {},
            title = false,
            filter = { range = true },
            format = "{kind_icon}{symbol.name:Normal}",
            hl_group = "lualine_c_normal",
          })
          return {
            symbols.get,
            cond = function()
              return vim.b.trouble_lualine ~= false and symbols.has()
            end,
          }
        end
      '';
      luaConfig.post = ''
        vim.o.laststatus = vim.g.lualine_laststatus
      '';
      settings = {
        options = {
          theme = "auto";
          globalstatus = true;
          section_separators = {
            left = "";
            right = "";
          };
          disabled_filetypes.statusline = [
            "dashboard"
            "alpha"
            "ministarter"
            "snacks_dashboard"
          ];
        };
        sections = {
          lualine_a = [ "mode" ];
          lualine_b = [ "branch" ];
          lualine_c = [
            { __raw = "LualineUtil.root_dir()"; }
            {
              __unkeyed-1 = "diagnostics";
              symbols = {
                error = " ";
                warn = " ";
                info = " ";
                hint = " ";
              };
            }
            {
              __unkeyed-1 = "filetype";
              icon_only = true;
              separator = "";
              padding = {
                left = 1;
                right = 0;
              };
            }
            { __raw = "LualineUtil.pretty_path()"; }
            { __raw = "LualineUtil.trouble_symbols()"; }
          ];
          lualine_x = [
            { __raw = "Snacks.profiler.status()"; }
            "searchcount"
            "%S" # keys typed so far, see showcmdloc
            {
              __unkeyed-1.__raw = ''function() return "recording @" .. vim.fn.reg_recording() end'';
              cond.__raw = ''function() return vim.fn.reg_recording() ~= "" end'';
              color.__raw = ''function() return { fg = Snacks.util.color("Constant") } end'';
            }
            {
              __unkeyed-1.__raw = ''function() return "  " .. require("dap").status() end'';
              cond.__raw = ''function() return package.loaded["dap"] and require("dap").status() ~= "" end'';
              color.__raw = ''function() return { fg = Snacks.util.color("Debug") } end'';
            }
            {
              __unkeyed-1 = "diff";
              symbols = {
                added = " ";
                modified = " ";
                removed = " ";
              };
              source.__raw = ''
                function()
                  local gitsigns = vim.b.gitsigns_status_dict
                  if gitsigns then
                    return {
                      added = gitsigns.added,
                      modified = gitsigns.changed,
                      removed = gitsigns.removed,
                    }
                  end
                end
              '';
            }
          ];
          lualine_y = [
            {
              __unkeyed-1 = "progress";
              separator = " ";
              padding = {
                left = 1;
                right = 0;
              };
            }
            {
              __unkeyed-1 = "location";
              padding = {
                left = 0;
                right = 1;
              };
            }
          ];
          lualine_z = [
            { __unkeyed-1.__raw = ''function() return " " .. os.date("%R") end''; }
          ];
        };
        extensions = [
          "lazy"
          "fzf"
        ];
      };
    };

    plugins.which-key = {
      enable = true;
      settings = {
        preset = "helix";
        spec = [
          {
            __unkeyed-1 = "<leader><tab>";
            group = "tabs";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "<leader>b";
            group = "buffer";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "<leader>c";
            group = "code";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "<leader>d";
            group = "debug";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "<leader>dp";
            group = "profiler";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "<leader>f";
            group = "file/find";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "<leader>g";
            group = "git";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "<leader>gh";
            group = "hunks";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "<leader>q";
            group = "quit/session";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "<leader>s";
            group = "search";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "<leader>t";
            group = "toggle";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "<leader>u";
            group = "ui";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "<leader>w";
            group = "windows";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "<leader>x";
            group = "diagnostics/quickfix";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "[";
            group = "prev";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "]";
            group = "next";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "g";
            group = "goto";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "gs";
            group = "surround";
            mode = [
              "n"
              "x"
            ];
          }
          {
            __unkeyed-1 = "z";
            group = "fold";
            mode = [
              "n"
              "x"
            ];
          }
        ];
      };
    };

    extraConfigLua = ''
      -- bufferline: fix when restoring a session
      vim.api.nvim_create_autocmd({ "BufAdd", "BufDelete" }, {
        callback = function()
          vim.schedule(function()
            pcall(nvim_bufferline)
          end)
        end,
      })

      -- which-key keymaps
      vim.keymap.set("n", "<leader>?", function()
        require("which-key").show({ global = false })
      end, { desc = "Buffer Keymaps (which-key)" })
      vim.keymap.set("n", "<c-w><space>", function()
        require("which-key").show({ keys = "<c-w>", loop = true })
      end, { desc = "Window Hydra Mode (which-key)" })

      -- Neovim's own message and command-line UI (experimental in 0.13), in place of noice.
      vim.o.cmdheight = 0
      vim.o.showcmdloc = "statusline"
      require("vim._core.ui2").enable({
        -- With no command line on screen, messages go to the corner window; long listings open the pager.
        msg = { targets = { default = "msg", list_cmd = "pager", shell_out = "pager" } },
      })
      vim.keymap.set("n", "<leader>sn", "<cmd>messages<cr>", { desc = "Message History" })

      -- Only the first report of a task carries its title.
      local progress_titles = {}
      vim.api.nvim_create_autocmd("LspProgress", {
        group = vim.api.nvim_create_augroup("lsp_progress", { clear = true }),
        callback = function(event)
          local value = event.data.params.value
          local done = value.kind == "end"
          local id = ("lsp.%d.%s"):format(event.data.client_id, event.data.params.token)
          local title = value.title or progress_titles[id]
          progress_titles[id] = not done and title or nil
          vim.api.nvim_echo({ { value.message or (done and "done" or "") } }, false, {
            id = id,
            kind = "progress",
            source = "vim.lsp",
            title = title,
            status = done and "success" or "running",
            percent = value.percentage,
          })
        end,
      })
    '';

    plugins.mini = {
      enable = true;
      modules = {
        icons = {
          file = {
            ".keep" = {
              glyph = "󰊢";
              hl = "MiniIconsGrey";
            };
            "devcontainer.json" = {
              glyph = "";
              hl = "MiniIconsAzure";
            };
          };
          filetype = {
            dotenv = {
              glyph = "";
              hl = "MiniIconsYellow";
            };
          };
        };
      };
    };

    extraConfigLuaPre = ''
      -- mini.icons: mock nvim-web-devicons so plugins that depend on it still work
      package.preload["nvim-web-devicons"] = function()
        require("mini.icons").mock_nvim_web_devicons()
        return package.loaded["nvim-web-devicons"]
      end
    '';
  };
}
