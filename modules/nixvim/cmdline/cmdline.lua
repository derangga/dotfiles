-- noice's command line on top of ui2: ":" opens in a box near the top, "/" and "?" stay on the bottom row, both with
-- an icon in place of the first character.
-- shortcut: wraps functions of the private, experimental vim._core.ui2.cmdline. If a Neovim update breaks it, drop
-- this module (ui2 then looks stock) or go back to noice.
local M = {}
local api = vim.api

local TOP, WIDTH = 2, 60 -- the box: screen row of its top border, and its width until a longer line needs more

-- Matched against what follows ":", first match wins. The matched text is hidden behind the icon.
local commands = {
  { "^%s*lua%s*=%s*", "\u{e620}", "Lua" },
  { "^%s*lua%s+", "\u{e620}", "Lua" },
  { "^%s*=%s*", "\u{e620}", "Lua" },
  { "^%s*he?l?p?%s+", "\u{f128}", "Help" },
  { "^%s*!", "$", "Filter" },
  { "^", "\u{f054}", "Cmdline" },
}
local searches = { ["/"] = "\u{f002} \u{f103}", ["?"] = "\u{f002} \u{f102}" }

-- The icon, how many bytes of the line it replaces (firstc included) and, for a command, the box title.
-- pos is the cursor's byte position in text: a cursor inside a hidden word shows the word again.
function M.prefix(firstc, text, pos)
  if searches[firstc] then
    return searches[firstc], 1
  end
  if firstc == "=" then -- <C-r>=
    return "\u{f1ec}", 1, "Expression"
  end
  if firstc ~= ":" then
    return
  end
  for _, command in ipairs(commands) do
    local _, last = text:find(command[1])
    if last and pos >= last then
      return command[2], last + 1, command[3]
    end
  end
end

function M.setup()
  local ui = require("vim._core.ui2")
  local cmdline = require("vim._core.ui2.cmdline")
  local show, set_pos, hide = cmdline.cmdline_show, cmdline.cmdline_pos, cmdline.cmdline_hide
  local namespace = api.nvim_create_namespace("cmdline_popup")
  local shift, icon_width = 0, 0 -- bytes the icon added to the line, and the icon's own length
  local highlight -- the window's own winhighlight while the box is open
  local drawn -- what the decorated line was drawn from, to draw it again when the cursor enters a hidden word

  local function close()
    drawn, shift = nil, 0
    vim.g.ui_cmdline_pos = nil
    if highlight then
      local win = ui.wins.cmd
      local config = { relative = "laststatus", row = 1, col = 0, width = 10000, height = 1, border = "none" }
      api.nvim_win_set_config(win, config)
      api.nvim_set_option_value("winhighlight", highlight, { win = win, scope = "local" })
      highlight = nil
    end
  end

  -- Returns the screen column of the box's left border.
  local function open(title)
    local win = ui.wins.cmd
    highlight = highlight or api.nvim_get_option_value("winhighlight", { win = win })
    local line = api.nvim_buf_get_lines(ui.bufs.cmd, 0, 1, false)[1]
    local width = math.min(math.max(WIDTH, vim.fn.strdisplaywidth(line) + 1), vim.o.columns - 4)
    local left = math.floor((vim.o.columns - width - 2) / 2)
    api.nvim_win_set_config(win, {
      relative = "editor",
      row = TOP,
      col = left,
      width = width,
      border = "rounded",
      title = " " .. title .. " ",
      title_pos = "center",
    })
    local groups = "Normal:NormalFloat,FloatBorder:DiagnosticInfo,FloatTitle:DiagnosticInfo,Search:,CurSearch:,IncSearch:"
    api.nvim_set_option_value("winhighlight", groups, { win = win, scope = "local" })
    api.nvim_win_set_config(win, { height = api.nvim_win_text_height(win, {}).all })
    return left
  end

  -- Moves the cursor to where it belongs on the decorated line. col is where ui2 put it on its own line.
  local function place(pos, col)
    local win = ui.wins.cmd
    local row = api.nvim_win_get_cursor(win)[1]
    col = math.max(icon_width, col + shift)
    vim.fn.clearmatches(win) -- ui2 matched brackets at the columns of its own line
    if pos > 0 and vim.g.loaded_matchparen == 1 and vim.fn.exists(":DoMatchParen") > 0 then
      api.nvim_win_set_cursor(win, { row, col - 1 })
      require("nvim.matchparen").highlight_matching_pair(win)
    end
    api.nvim_win_set_cursor(win, { row, col })
  end

  local function decorate(content, pos, firstc, prompt, ...)
    local text = table.concat(vim.tbl_map(function(chunk)
      return chunk[2]
    end, content))
    local icon, hidden, title = M.prefix(firstc, text, pos)
    -- prompts such as input() and the lines of a multi-line command keep ui2's own look
    if not icon or (prompt and prompt ~= "") or cmdline.srow > 0 then
      return close()
    end
    if not title then
      close()
    end

    local buf = ui.bufs.cmd
    local col = api.nvim_win_get_cursor(ui.wins.cmd)[2]
    icon = icon .. " "
    api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
    api.nvim_buf_set_text(buf, 0, 0, 0, hidden, { icon })
    api.nvim_buf_set_extmark(buf, namespace, 0, 0, {
      end_col = #icon,
      hl_group = title and "DiagnosticInfo" or "DiagnosticWarn",
    })
    shift, icon_width = #icon - hidden, #icon

    -- Where blink.cmp should put its menu: under the box, or above the bottom row. { 1-based row, 0-based column }
    local cells = vim.fn.strdisplaywidth(icon) - hidden
    if title then
      local left = open(title)
      vim.g.ui_cmdline_pos = { TOP + 2 + api.nvim_win_get_height(ui.wins.cmd), left + 1 + cells }
    else
      vim.g.ui_cmdline_pos = { vim.o.lines, cells }
    end
    place(pos, col)
    drawn = { args = { content, pos, firstc, prompt, ... }, text = text, hidden = hidden }
  end

  cmdline.cmdline_show = function(...)
    drawn, shift = nil, 0
    show(...)
    -- if an update renames ui2's internals, fall back to its own look instead of failing on every key
    if not pcall(decorate, ...) then
      pcall(close)
    end
  end

  cmdline.cmdline_pos = function(pos)
    if drawn then
      local args = drawn.args
      if select(2, M.prefix(args[3], drawn.text, pos)) ~= drawn.hidden then
        args[2] = pos
        return cmdline.cmdline_show(unpack(args))
      end
    end
    set_pos(pos)
    if drawn then
      place(pos, api.nvim_win_get_cursor(ui.wins.cmd)[2])
    end
  end

  cmdline.cmdline_hide = function(level, abort)
    if level <= 1 then -- before ui2 places its message windows around the command line
      close()
    end
    hide(level, abort)
  end
end

return M
