-- Run: nvim --clean -l modules/nixvim/leaf/leaf_test.lua   (needs leaf on PATH)
local here = debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "./"
local graphics = dofile(here .. "graphics.lua")
package.loaded["leaf-view.graphics"] = graphics
local leaf = dofile(here .. "leaf.lua")

for _, name in ipairs({ "a.md", "b.mdx", "A.PDF", "b.docx", "c.csv", "d.jpeg", "https://example.com/x.py" }) do
  assert(leaf.supported(name), "should accept " .. name)
end
for _, name in ipairs({ "flake.nix", "init.lua", "a.txt", "a.json", "a.yaml", "Makefile", "md" }) do
  assert(not leaf.supported(name), "should reject " .. name)
end

local dir = vim.fn.tempname()
vim.fn.mkdir(dir .. "/sub", "p")
vim.env.HOME = dir -- keeps the test files out of the real leaf history
vim.env.XDG_CONFIG_HOME = dir .. "/config"
vim.fn.writefile({ "# Heading", "", "body" }, dir .. "/my note.md")
vim.fn.writefile({ "a,b", "1,2" }, dir .. "/data.csv")
vim.fn.writefile({ "print(1)" }, dir .. "/code.lua")
vim.cmd.cd(dir)
vim.o.columns, vim.o.lines = 100, 30

local messages = {}
vim.notify = function(message)
  messages[#messages + 1] = message
end
leaf.setup()

local start = vim.api.nvim_get_current_buf()
local function screen()
  return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
end
local function wait_for(what, check)
  assert(vim.wait(10000, check, 50), "timed out waiting for " .. what .. "\n" .. screen())
end
local function wait_for_text(text)
  wait_for(text, function()
    return screen():find(text, 1, true)
  end)
end
-- Keys for leaf as if typed. A view keeps returning itself to the top until it sees the user type, and keys sent to
-- the job alone are not seen as typing.
local function press(keys, gap)
  vim.api.nvim_feedkeys(vim.keycode("<C-\\><C-n>"), "xt", false)
  for key in keys:gmatch(".") do
    vim.fn.chansend(vim.b.terminal_job_id, key)
    vim.wait(gap)
  end
end
local function quit()
  vim.fn.chansend(vim.b.terminal_job_id, "q")
  wait_for("return to the previous buffer", function()
    return vim.api.nvim_get_current_buf() == start
  end)
end

vim.cmd("Leaf code.lua")
assert(vim.api.nvim_get_current_buf() == start and messages[#messages]:find("does not support code.lua"))
vim.cmd("Leaf missing.md")
assert(vim.api.nvim_get_current_buf() == start and messages[#messages]:find("No such file"))

vim.cmd("Leaf my note.md")
local view = vim.api.nvim_get_current_buf()
assert(view ~= start and vim.bo.buftype == "terminal")
wait_for_text("body")
vim.api.nvim_set_current_buf(start)
vim.cmd("Leaf my\\ note.md")
assert(vim.api.nvim_get_current_buf() == view, "the same file should reuse its buffer")
assert(vim.api.nvim_buf_get_name(view):match("[^/]+$") == "my note.md", "the buffer should be named after the file")
quit()
assert(not vim.api.nvim_buf_is_valid(view), "q should delete the leaf buffer")

vim.cmd("Leaf my note.md")
wait_for_text("body")
local first = start
vim.cmd("enew")
start = vim.api.nvim_get_current_buf()
vim.cmd("Leaf my note.md")
quit() -- back to the buffer that reopened the view, not the one that created it
vim.api.nvim_set_current_buf(first)
start = first

vim.fn.writefile({ "import X from './x'", "", "# MDX title", "", "mdx body" }, dir .. "/page.mdx")
vim.cmd("Leaf page.mdx")
assert(vim.bo.buftype == "terminal", "an mdx file should open: " .. tostring(messages[#messages]))
wait_for_text("mdx body")
quit()

local function wait_for_grid()
  wait_for("spreadsheet grid", function()
    return screen():find("? keys", 1, true)
  end)
end
vim.cmd("Leaf data.csv")
wait_for_grid()
quit()

if vim.fn.executable("textutil") == 1 then -- macOS, makes the Word sample
  vim.fn.system({ "textutil", "-convert", "docx", dir .. "/my note.md", "-output", dir .. "/word.docx" })
  vim.o.columns = 60 -- leaf cuts its hint short, but keeps the part the plugin looks for
  vim.cmd("Leaf word.docx")
  wait_for_text("body")
  quit()
  vim.o.columns = 100
end

-- CSV views are read-only: leaf's edit and save keys do nothing
vim.cmd("Leaf data.csv")
wait_for_grid()
for _, key in ipairs({ "e", "ZZZ", "\r", "x", "o", "D", "\19", "w" }) do
  vim.fn.chansend(vim.b.terminal_job_id, key)
  vim.wait(150)
end
assert(not screen():find("ZZZ") and not screen():find("unsaved"), "the grid should not accept edits\n" .. screen())
assert(vim.deep_equal(vim.fn.readfile(dir .. "/data.csv"), { "a,b", "1,2" }), "the file should be unchanged")
quit()

-- names that look like something to expand, and symlinks
for _, name in ipairs({ "price$HOME.md", "#notes.md" }) do
  vim.fn.writefile({ "body" }, dir .. "/" .. name)
  vim.cmd("Leaf " .. vim.fn.getcompletion(name:sub(1, 3), "file")[1])
  assert(vim.bo.buftype == "terminal", name .. " should open: " .. tostring(messages[#messages]))
  wait_for_text("body")
  quit()
end
vim.uv.fs_symlink(dir .. "/my note.md", dir .. "/link.md")
vim.cmd("Leaf my note.md")
local original = vim.api.nvim_get_current_buf()
wait_for_text("body")
vim.api.nvim_set_current_buf(start)
vim.cmd("Leaf link.md")
assert(vim.api.nvim_get_current_buf() == original, "a symlink should reuse the view")
quit()

vim.fn.writefile({ "Title", "=====" }, dir .. "/page.rst")
local pick
vim.ui.select = function(items, opts, choose)
  pick = { items = items, opts = opts, choose = choose }
end
local function find(title)
  for _, item in ipairs(pick.items) do
    if item.title == title then
      return item
    end
  end
  error(title .. " is not listed")
end
vim.cmd("Leaf")
for _, item in ipairs(pick.items) do
  assert(item.title == ".." or item.id:find(vim.fn.fnamemodify(dir, ":t"), 1, true), "not in this folder: " .. item.id)
  assert(item.icon ~= "clock", "recent documents should not be listed: " .. item.id)
end
find("my note.md")
find("page.rst")
pick.choose(find("sub"))
assert(pick.opts.format_item(find("..")):find("^%.%./"), "folders should end with a slash")
pick.choose(find(".."))
pick.choose(find("data.csv"))
assert(vim.bo.buftype == "terminal", "picking a document should open it")
wait_for_grid()
quit()

vim.cmd("edit code.lua")
vim.cmd("Leaf %")
assert(messages[#messages]:find("does not support code.lua"), "% should expand to the current file")

local read_current = vim.fn.maparg("<leader>fL", "n", false, true).callback
vim.cmd("edit my\\ note.md")
start = vim.api.nvim_get_current_buf()
read_current()
assert(vim.bo.buftype == "terminal", "<leader>fL should open the current file")
wait_for_text("body")
quit()
vim.cmd("enew")
local before = #messages
read_current()
assert(vim.bo.buftype == "" and messages[before + 1]:find("not a file"))

local long = {}
for i = 1, 80 do
  vim.list_extend(long, { "line " .. i, "" })
end
vim.fn.writefile(long, dir .. "/long.md")
start = vim.api.nvim_get_current_buf()
vim.cmd("Leaf long.md")
wait_for("long document", function()
  return screen():find("line 2%f[%D]")
end)
vim.wait(500) -- for the view's own first `g`; keys typed before it do not stop the return to the top
press(string.rep("j", 12), 80)
wait_for("scrolled away", function()
  return not screen():find("line 2%f[%D]")
end)
quit()
vim.cmd("Leaf long.md")
vim.api.nvim_feedkeys(vim.keycode("<C-\\><C-n>"), "xt", false) -- typed before leaf drew anything
wait_for("top of the document", function()
  return screen():find("line 2%f[%D]") and screen():find("%f[%d]0%%")
end)
vim.wait(1500)
assert(screen():find("line 2%f[%D]"), "a reopened document should stay at the top\n" .. screen())
quit()

vim.fn.writefile({ "not a pdf" }, dir .. "/bad.pdf")
vim.cmd("Leaf bad.pdf")
local failed = vim.api.nvim_get_current_buf()
wait_for("leaf's error", function()
  return screen():find("Could not open")
end)
vim.wait(500)
assert(vim.api.nvim_buf_is_valid(failed), "a failed view should keep its buffer")
vim.api.nvim_set_current_buf(start)
vim.cmd("Leaf bad.pdf")
assert(vim.api.nvim_get_current_buf() ~= failed, "a failed view should not be reused")
vim.api.nvim_set_current_buf(start)

-- Real images, forced on, with a fixed cell size and the host terminal replaced by a list
if vim.fn.executable("sips") == 1 and vim.fn.executable("python3") == 1 then -- macOS; python3 serves a slow image
  local icon = "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/GenericDocumentIcon.icns"
  vim.fn.system({ "sips", "-s", "format", "png", "-Z", "256", icon, "--out", dir .. "/pic.png" })
  local doc = { "# Pictures", "", "![icon](pic.png)", "" }
  for i = 1, 60 do
    vim.list_extend(doc, { "after " .. i, "" })
  end
  vim.fn.writefile(doc, dir .. "/pics.md")

  -- An image from a slow server makes leaf lay the page out again after the view has gone to the top
  local server = [[
import http.server, os, sys, time
os.chdir(sys.argv[1])
class Slow(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        time.sleep(1.5)
        super().do_GET()
    def log_message(self, *args):
        pass
s = http.server.HTTPServer(("127.0.0.1", 0), Slow)
print(s.server_port, flush=True)
s.serve_forever()
]]
  local port
  local http = vim.fn.jobstart({ "python3", "-I", "-c", server, dir }, {
    on_stdout = function(_, data)
      port = port or tonumber(data[1])
    end,
  })
  wait_for("the image server", function()
    return port ~= nil
  end)
  local late = { "# Late", "", ("![badge](http://127.0.0.1:%d/pic.png)"):format(port), "" }
  for i = 1, 60 do
    vim.list_extend(late, { "after " .. i, "" })
  end
  vim.fn.writefile(late, dir .. "/late.md")
  vim.cmd("Leaf late.md")
  vim.wait(4000)
  assert(screen():find("\n%s*0%%%s*\n"), "a late image should not leave the view away from the top\n" .. screen())
  quit()
  vim.fn.jobstop(http)

  vim.g.leaf_images = 1
  assert(graphics.enabled(), "g:leaf_images = 1 should turn images on")
  graphics.cell_size = function()
    return { width = 10, height = 20 }
  end
  local sent = {}
  graphics.send = function(data)
    sent[#sent + 1] = data
  end

  vim.cmd("Leaf bad.pdf")
  wait_for("leaf's error in an image view", function()
    return screen():find("Could not open")
  end)
  vim.api.nvim_set_current_buf(start)
  local function host_got(pattern)
    for _, data in ipairs(sent) do
      if data:find(pattern) then
        return true
      end
    end
  end
  local function send(keys, gap)
    press(keys, gap)
    vim.wait(1000)
  end
  -- Placeholder rows must be one block whose row numbers count up from 1, or a stale strip was left behind.
  local function image_rows()
    local rows, first = 0, nil
    for i, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
      if line:find(graphics.placeholder, 1, true) then
        first = first or i
        rows = rows + 1
        local start_of_row = graphics.placeholder .. graphics.diacritic[rows] .. graphics.diacritic[1]
        assert(i == first + rows - 1 and line:find(start_of_row, 1, true), "stray image cells on line " .. i)
      end
    end
    return rows
  end

  vim.cmd("Leaf pics.md")
  wait_for("image placeholders", function()
    return image_rows() > 0
  end)
  vim.wait(1000)
  assert(host_got("a=t,") and host_got("U=1"), "the image should be uploaded and placed on the host terminal")
  local shown = image_rows()
  -- 8 ms apart, so leaf's moves arrive batched; image_rows checks for stray cells after each burst
  for _, keys in ipairs({ "jjj", "jjjjjjjjj", "kkkkk", "jjjjjjjjjjjjjjj" }) do
    send(keys, 8)
    image_rows()
  end
  send(string.rep("j", 30), 8)
  assert(image_rows() == 0, "the image should scroll away completely")
  send(string.rep("k", 60), 8)
  assert(image_rows() == shown, "the whole image should come back")
  vim.cmd("vsplit")
  vim.cmd("doautocmd WinResized") -- headless Neovim does not fire it
  wait_for("leaf to redraw at the new width", function()
    for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
      if (line:find("%d+%%%s*$") or 99) < 25 then -- leaf centres its footer, so it moves left
        return true
      end
    end
  end)
  vim.cmd("only")
  quit()
  assert(host_got("a=d,d=I"), "closing should delete the images on the host terminal")
  vim.g.leaf_images = nil
end

print("leaf: ok")
