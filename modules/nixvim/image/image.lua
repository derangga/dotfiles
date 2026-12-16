-- Opening a PNG shows the picture. vim.ui.img draws at a screen cell, not inside the buffer, so the picture is placed
-- again when the layout changes and removed when its buffer leaves the screen or a float covers it. ui2 opens and
-- hides its message windows without autocommands, so a timer looks too while a window shows a picture.
local M = {}
local graphics = require("leaf-view.graphics")

local pictures = {} -- buf -> { data, width, height, cell }, sizes in pixels
local shown = {} -- win -> { id, buf, opts }
local timer = assert(vim.uv.new_timer())

-- The largest box of cells within cols x rows that keeps the picture's shape, never larger than the picture.
function M.fit(width, height, cell, cols, rows)
  local scale = math.min(1, cols * cell.width / width, rows * cell.height / height)
  local function cells(pixels, size)
    return math.max(1, math.floor(pixels * scale / size))
  end
  return cells(width, cell.width), cells(height, cell.height)
end

local function covered(win, row, col, width, height)
  for _, other in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local config = vim.api.nvim_win_get_config(other)
    if other ~= win and config.relative ~= "" and not config.hide then
      local at = vim.api.nvim_win_get_position(other)
      local top, left = at[1] + 1, at[2] + 1
      -- + 2 for a border
      if
        top < row + height
        and row < top + vim.api.nvim_win_get_height(other) + 2
        and left < col + width
        and col < left + vim.api.nvim_win_get_width(other) + 2
      then
        return true
      end
    end
  end
  return false
end

local sync
function sync()
  local want = {}
  local watching = false -- a window shows a picture buffer, drawn or covered
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    local picture = pictures[buf]
    watching = watching or picture ~= nil
    local at = picture and vim.fn.screenpos(win, 1, 1)
    if at and at.row > 0 then
      local info = vim.fn.getwininfo(win)[1]
      local width, height =
        M.fit(picture.width, picture.height, picture.cell, info.width - info.textoff, info.height)
      if not covered(win, at.row, at.col, width, height) then
        want[win] = { buf = buf, opts = { row = at.row, col = at.col, width = width, height = height } }
      end
    end
  end
  for win, image in pairs(shown) do
    if not want[win] or want[win].buf ~= image.buf then
      vim.ui.img.del(image.id)
      shown[win] = nil
    end
  end
  for win, wanted in pairs(want) do
    if not shown[win] then
      local id = vim.ui.img.set(pictures[wanted.buf].data, wanted.opts)
      shown[win] = { id = id, buf = wanted.buf, opts = wanted.opts }
    elseif not vim.deep_equal(shown[win].opts, wanted.opts) then
      vim.ui.img.set(shown[win].id, wanted.opts)
      shown[win].opts = wanted.opts
    end
  end
  if not watching then
    timer:stop()
  elseif not timer:is_active() then
    timer:start(200, 200, vim.schedule_wrap(sync))
  end
end

local pending = false
local function schedule()
  if pending then
    return
  end
  pending = true
  vim.schedule(function()
    pending = false
    sync()
  end)
end

local function read(args)
  if args.match:match("^%a[%w+.-]*://") then
    return -- another plugin's buffer, such as a git revision
  end
  local buf = args.buf
  -- nowrite: the buffer holds no bytes, so :w must not overwrite the picture with it
  vim.bo[buf].buftype = "nowrite"
  vim.bo[buf].swapfile = false
  vim.b[buf].image_view = true -- leaf-view still opens this buffer's file
  for win, image in pairs(shown) do -- :e! reads the file again
    if image.buf == buf then
      vim.ui.img.del(image.id)
      shown[win] = nil
    end
  end
  pictures[buf] = nil

  local file = io.open(args.match, "rb")
  local data = file and file:read("*a")
  if file then
    file:close()
  end

  local lines = {}
  if not data or #data < 24 or data:sub(1, 8) ~= "\137PNG\r\n\26\n" then
    lines = { "Not a readable PNG." }
  elseif not graphics.enabled() then
    lines = { "This terminal cannot show pictures." }
  else
    local function number(from)
      local a, b, c, d = data:byte(from, from + 3)
      return ((a * 256 + b) * 256 + c) * 256 + d
    end
    pictures[buf] = {
      data = data,
      width = math.max(number(17), 1),
      height = math.max(number(21), 1),
      cell = graphics.cell_size() or { width = 8, height = 16 },
    }
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
  -- nowrite alone still lets :w! and :saveas! empty another file. Buffer-local, so every target is caught.
  vim.api.nvim_clear_autocmds({ group = "image_view", buffer = buf })
  vim.api.nvim_create_autocmd({ "BufWriteCmd", "FileWriteCmd", "FileAppendCmd" }, {
    group = "image_view",
    buffer = buf,
    callback = function()
      vim.notify("A picture view cannot be written", vim.log.levels.ERROR)
    end,
  })
  schedule()
end

function M.setup()
  local group = vim.api.nvim_create_augroup("image_view", { clear = true })
  vim.api.nvim_create_autocmd("BufReadCmd", { group = group, pattern = { "*.png", "*.PNG" }, callback = read })
  vim.api.nvim_create_autocmd(
    { "BufWinEnter", "BufEnter", "WinNew", "WinEnter", "WinClosed", "WinResized", "TabEnter", "VimResized", "UIEnter" },
    { group = group, callback = schedule }
  )
  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(args)
      pictures[args.buf] = nil
      schedule()
    end,
  })
end

return M
