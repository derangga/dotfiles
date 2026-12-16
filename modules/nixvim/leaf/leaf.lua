-- leaf (https://github.com/DeepanshuMishraa/leaf) document views inside Neovim.
local M = {}
local graphics = require("leaf-view.graphics")

local function set(words)
  local result = {}
  for word in words:gmatch("%S+") do
    result[word] = true
  end
  return result
end

-- An allowlist because leaf also opens any other text file, source code included.
local documents = set("pdf epub md mdx rst html htm docx pptx xlsx xls ods csv tsv png jpg jpeg gif webp svg heic")
-- leaf paints these as page images. Without real images they are block characters, so they get the terminal font.
local painted = set("docx pptx")
-- leaf's grid edits and saves these. It has no read-only flag, so their views run with the editing keys unbound.
local editable = set("csv tsv")

local views = {} -- target -> buffer running leaf
local return_to = {} -- leaf buffer -> buffer to return to when it closes

local function extension(path)
  return vim.fn.fnamemodify(path, ":e"):lower()
end

local function is_url(target)
  return target:match("^https?://") ~= nil
end

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.WARN, { title = "leaf" })
end

function M.supported(target)
  return is_url(target) or documents[extension(target)] == true
end

-- Calls check with leaf's screen lines every 100 ms until it returns true, the buffer is gone, or time runs out.
local function watch(buf, seconds, check)
  local function poll(tries)
    if tries == 0 or not vim.api.nvim_buf_is_valid(buf) then
      return
    end
    if not check(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) then
      vim.defer_fn(function()
        poll(tries - 1)
      end, 100)
    end
  end
  poll(seconds * 10)
end

-- Waits for leaf's own hint instead of a fixed delay: an early `o` is lost, and one sent to a view that is
-- already in the terminal font would switch it back. Only the start of each hint, as narrow windows cut it off.
local function use_terminal_font(buf, job, seconds)
  watch(buf, seconds, function(lines)
    local screen = table.concat(lines, "\n")
    if screen:find("· o te", 1, true) then
      pcall(vim.fn.chansend, job, "o")
      return true
    end
    return screen:find("· o or", 1, true) ~= nil -- leaf remembers the look per file
  end)
end

local function position_footer(lines)
  for i = #lines, 1, -1 do
    if lines[i]:match("%S") then
      local footer = lines[i]:match("^%s*%d+%%%s*$") or lines[i]:match("%d+ / %d+ · %d+%%")
      return footer and vim.trim(footer)
    end
  end
end

-- leaf reopens a document where it was last left and has no setting for that, so once its position footer
-- ("14%", or "1 / 3 · 25%" for pages) is drawn, `g` goes back to the top. Images that arrive late, such as remote
-- badges, make leaf lay the page out again and jump away, so until the user types in the view, a footer that changes
-- from the one seen after `g` gets another `g`. Spreadsheet grids have no such footer.
local function start_at_top(buf, job, seconds)
  local pressed = false -- `g` sent at least once; keys typed before that do not count
  local reading = false -- `g` just sent, so the next footer is the one at the top
  local top -- the footer at the top
  local typed = false
  local on_key = vim.on_key(function()
    typed = typed or (pressed and vim.api.nvim_get_current_buf() == buf)
  end)
  local function stop()
    vim.on_key(nil, on_key)
    return true
  end
  vim.defer_fn(stop, seconds * 1000) -- also covers a view closed early
  watch(buf, seconds, function(lines)
    if typed then
      return stop()
    end
    local footer = position_footer(lines)
    if reading and footer then
      top, reading = footer, false
    elseif footer and footer ~= top then
      pcall(vim.fn.chansend, job, "g")
      pressed, reading = true, true
    end
    return false
  end)
end

-- shortcut: a config of its own, so the user's leaf config does not apply to CSV and TSV views.
local readonly_home
local function readonly_env()
  if not readonly_home then
    readonly_home = vim.fn.tempname()
    vim.fn.mkdir(readonly_home .. "/leaf", "p")
    local config = { "[keys.sheet]" }
    local actions = "edit clear insert_row_below insert_row_above delete_rows insert_column delete_columns save"
    for action in pairs(set(actions)) do
      config[#config + 1] = action .. " = []"
    end
    vim.fn.writefile(config, readonly_home .. "/leaf/config.toml")
  end
  return { XDG_CONFIG_HOME = readonly_home }
end

local function show(target)
  local current = vim.api.nvim_get_current_buf()
  local key = not is_url(target) and vim.uv.fs_realpath(target) or target -- symlinks share a view
  local running = views[key]
  if running and vim.api.nvim_buf_is_valid(running) then
    if current ~= running then
      return_to[running] = current
    end
    vim.api.nvim_set_current_buf(running)
    vim.cmd.startinsert()
    return
  end

  local buf = vim.api.nvim_create_buf(true, false)
  return_to[buf] = current
  vim.api.nvim_set_current_buf(buf)
  local enter_autocmd -- returns to terminal mode while leaf runs
  local cell = graphics.enabled() and graphics.cell_size()
  local start = cell and function(cmd, opts)
    return graphics.start(buf, cmd, cell, opts)
  end or function(cmd, opts)
    return vim.fn.jobstart(cmd, vim.tbl_extend("force", opts, { term = true }))
  end
  local job = start({ "leaf", "open", target }, {
    env = editable[extension(target)] and readonly_env() or nil,
    on_exit = function(_, code)
      if views[key] == buf then
        views[key] = nil
      end
      vim.schedule(function()
        local previous = return_to[buf]
        return_to[buf] = nil
        if not vim.api.nvim_buf_is_valid(buf) then
          return
        end
        pcall(vim.api.nvim_del_autocmd, enter_autocmd)
        if vim.api.nvim_get_current_buf() == buf then
          vim.cmd.stopinsert()
        end
        -- A failed leaf keeps its buffer, out of terminal mode, where any key would close it.
        if code ~= 0 then
          return
        end
        if vim.api.nvim_buf_is_valid(previous) then
          for _, win in ipairs(vim.fn.win_findbuf(buf)) do
            vim.api.nvim_win_set_buf(win, previous)
          end
        end
        vim.api.nvim_buf_delete(buf, { force = true })
      end)
    end,
  })
  views[key] = buf
  -- Neovim names the buffer after "leaf" alone, so every view would look the same in the bufferline.
  pcall(vim.api.nvim_buf_set_name, buf, "leaf://" .. target)
  enter_autocmd = vim.api.nvim_create_autocmd("BufEnter", {
    buffer = buf,
    callback = function()
      vim.cmd.startinsert()
    end,
  })
  vim.cmd.startinsert()
  local seconds = is_url(target) and 60 or 10 -- web pages can take long to arrive
  start_at_top(buf, job, seconds)
  if painted[extension(target)] and not cell then
    use_terminal_font(buf, job, seconds)
  end
end

-- target is an absolute path or a URL.
function M.open(target)
  if not is_url(target) then
    local stat = vim.uv.fs_stat(target)
    if not stat then
      return notify("No such file: " .. target, vim.log.levels.ERROR)
    end
    if stat.type == "directory" then
      return M.pick(target)
    end
  end
  if not M.supported(target) then
    return notify("leaf view does not support " .. vim.fn.fnamemodify(target, ":t"))
  end
  show(target)
end

function M.pick(dir)
  local result = vim.system({ "leaf", "open", "--list", dir }, { text = true }):wait(5000)
  local ok, listing = pcall(vim.json.decode, result.stdout)
  if result.code ~= 0 or not ok or type(listing) ~= "table" or not listing.items then
    return notify("Could not list " .. dir .. "\n" .. vim.trim(result.stderr or ""), vim.log.levels.ERROR)
  end

  -- leaf's listing leaves out some types it can open, .rst among them
  local listed = {}
  for _, item in ipairs(listing.items) do
    listed[item.id] = true
  end
  for name, kind in vim.fs.dir(listing.dir) do
    local path = vim.fs.joinpath(listing.dir, name)
    if kind ~= "directory" and not name:match("^%.") and M.supported(path) and not listed["open:" .. path] then
      table.insert(listing.items, { id = "open:" .. path, title = name })
    end
  end

  vim.ui.select(listing.items, {
    prompt = listing.title,
    format_item = function(item)
      local label = item.id:match("^dir:") and item.title .. "/" or item.title
      return item.subtitle and label .. "  " .. item.subtitle or label
    end,
  }, function(item)
    if not item then
      return
    end
    local kind, target = item.id:match("^(%a+):(.*)$")
    if kind == "dir" then
      M.pick(target)
    elseif kind == "open" then
      M.open(target)
    end
  end)
end

function M.command(arg)
  if vim.fn.executable("leaf") == 0 then
    return notify("leaf is not on PATH", vim.log.levels.ERROR)
  end
  if arg == "" then
    return M.pick(vim.fn.getcwd())
  end
  if is_url(arg) then
    return M.open(arg)
  end
  -- a file that exists under the typed name wins over reading $, % or # in it as something to expand
  local path = arg:gsub("\\([ $#%%])", "%1")
  if not vim.uv.fs_stat(path) then
    path = arg:match("^[%%#<]") and vim.fn.expand(arg) or vim.fs.normalize(path)
  end
  M.open(vim.fn.fnamemodify(path, ":p"))
end

function M.current()
  if (vim.bo.buftype ~= "" and not vim.b.image_view) or vim.api.nvim_buf_get_name(0) == "" then
    return notify("This buffer is not a file")
  end
  if vim.bo.modified and M.supported(vim.api.nvim_buf_get_name(0)) then
    notify("Unsaved changes are not shown, leaf reads the saved file", vim.log.levels.INFO)
  end
  M.command("%")
end

function M.setup()
  vim.api.nvim_create_user_command("Leaf", function(opts)
    M.command(opts.args)
  end, {
    nargs = "?",
    -- A function, because complete = "file" would also expand % and # inside URLs.
    complete = function(lead)
      return vim.fn.getcompletion(lead, "file")
    end,
    desc = "Read a document with leaf",
  })
  vim.keymap.set("n", "<leader>fl", function()
    M.command("")
  end, { desc = "Find Documents (leaf)" })
  vim.keymap.set("n", "<leader>fL", M.current, { desc = "Read Current File (leaf)" })
end

return M
