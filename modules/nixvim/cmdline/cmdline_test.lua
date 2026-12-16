-- nvim --clean --headless -c 'luafile modules/nixvim/cmdline/cmdline_test.lua'
-- Runs ui2's real command-line code against one window, with the rest of ui2 stubbed. It catches changes to that
-- code, not renames in ui2's main module such as wins.cmd or bufs.cmd.
local here = vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2)))
local api = vim.api

local function check()
  local view = dofile(here .. "/cmdline.lua")
  local function is(firstc, text, pos, hidden, title)
    local _, got_hidden, got_title = view.prefix(firstc, text, pos)
    assert(got_hidden == hidden and got_title == title, vim.inspect({ firstc, text, pos, got_hidden, got_title }))
  end
  is(":", "write", 5, 1, "Cmdline")
  is(":", "", 0, 1, "Cmdline")
  is(":", "lua vim", 7, 5, "Lua")
  is(":", "lua =x", 6, 6, "Lua")
  is(":", "lua=x", 5, 5, "Lua")
  is(":", "lua vim", 2, 1, "Cmdline") -- the cursor is inside "lua", so it shows
  is(":", "help api", 8, 6, "Help")
  is(":", "!ls", 3, 2, "Filter")
  is(":", "helpclose", 9, 1, "Cmdline")
  is("/", "word", 4, 1, nil)
  is("=", "1+1", 3, 1, "Expression")
  is("@", "x", 1, nil, nil)

  local buf = api.nvim_create_buf(false, true)
  local window = { relative = "laststatus", row = 1, col = 0, width = 10000, height = 1, style = "minimal" }
  local win = api.nvim_open_win(buf, false, window)
  local nothing = function() end
  package.loaded["vim._core.ui2"] = {
    bufs = { cmd = buf },
    wins = { cmd = win },
    ns = api.nvim_create_namespace("ui2_stub"),
    cmdheight = 0,
    msg = { virt = {}, cmd = { ids = {}, msg_row = -1, clear = nothing }, set_pos = nothing },
  }
  view.setup()
  local cmdline = require("vim._core.ui2.cmdline")

  local function type_line(text, pos, firstc)
    cmdline.cmdline_show({ { 0, text } }, pos or #text, firstc or ":", "", 0, 1, -1)
  end
  local function before_cursor()
    return api.nvim_buf_get_lines(buf, 0, 1, false)[1]:sub(1, api.nvim_win_get_cursor(win)[2])
  end
  local function is_box()
    return api.nvim_win_get_config(win).relative == "editor"
  end

  type_line("lua x")
  assert(is_box() and before_cursor() == "\u{e620} x", before_cursor())
  cmdline.cmdline_pos(0)
  assert(before_cursor() == "\u{f054} ", before_cursor())
  assert(api.nvim_buf_get_lines(buf, 0, 1, false)[1]:find("lua x", 1, true), "the hidden word comes back")
  cmdline.cmdline_pos(5)
  assert(before_cursor() == "\u{e620} x", "and hides again: " .. before_cursor())

  type_line("echo (1)", 8)
  cmdline.cmdline_pos(8)
  local line = api.nvim_buf_get_lines(buf, 0, 1, false)[1]
  local matched = {}
  for _, match in ipairs(vim.fn.getmatches(win)) do
    for i = 1, 8 do
      local at = match["pos" .. i]
      if at then
        matched[#matched + 1] = line:sub(at[2], at[2])
      end
    end
  end
  table.sort(matched)
  assert(vim.deep_equal(matched, { "(", ")" }), "bracket matches: " .. vim.inspect(matched))

  local marks = api.nvim_buf_get_extmarks(buf, api.nvim_get_namespaces().cmdline_popup, 0, -1, {})
  assert(#marks == 1, "one icon mark, got " .. #marks)

  type_line(("a"):rep(65))
  assert(api.nvim_win_get_width(win) > 60, "the box grows with the line")

  cmdline.cmdline_show({ { 0, "1+1" } }, 3, "=", "", 0, 2, -1)
  assert(is_box(), "<C-r>= keeps the box")
  cmdline.cmdline_hide(2, false)
  type_line("x")
  cmdline.cmdline_hide(1, true)
  assert(not is_box() and vim.g.ui_cmdline_pos == nil, "closing puts the window back")
end

local ok, err = pcall(check)
print(ok and "cmdline_test: ok" or err)
vim.cmd(ok and "qa!" or "cq")
