-- Real pictures in leaf views, in terminals with Kitty graphics and Unicode placeholders (kitty, Ghostty, Rex).
-- Neovim's terminal cannot draw images, so leaf runs on a pty of its own and this relays its output: text goes to a
-- Neovim terminal buffer, image uploads go straight to the host terminal, and each placement becomes placeholder
-- cells (U+10EEEE) in the buffer, which the host terminal draws the image into.
local M = {}

M.send = vim.api.nvim_ui_send -- the host terminal; tests replace it

-- Row and column numbers of placeholder cells, from the Kitty graphics protocol spec (rowcolumn-diacritics.txt).
local diacritic = {}
for hex in (
  "0305 030D 030E 0310 0312 033D 033E 033F 0346 034A 034B 034C 0350 0351 0352 0357 035B 0363 0364 0365 0366 "
  .. "0367 0368 0369 036A 036B 036C 036D 036E 036F 0483 0484 0485 0486 0487 0592 0593 0594 0595 0597 0598 0599 "
  .. "059C 059D 059E 059F 05A0 05A1 05A8 05A9 05AB 05AC 05AF 05C4 0610 0611 0612 0613 0614 0615 0616 0617 0657 "
  .. "0658 0659 065A 065B 065D 065E 06D6 06D7 06D8 06D9 06DA 06DB 06DC 06DF 06E0 06E1 06E2 06E4 06E7 06E8 06EB "
  .. "06EC 0730 0732 0733 0735 0736 073A 073D 073F 0740 0741 0743 0745 0747 0749 074A 07EB 07EC 07ED 07EE 07EF "
  .. "07F0 07F1 07F3 0816 0817 0818 0819 081B 081C 081D 081E 081F 0820 0821 0822 0823 0825 0826 0827 0829 082A "
  .. "082B 082C 082D 0951 0953 0954 0F82 0F83 0F86 0F87 135D 135E 135F 17DD 193A 1A17 1A75 1A76 1A77 1A78 1A79 "
  .. "1A7A 1A7B 1A7C 1B6B 1B6D 1B6E 1B6F 1B70 1B71 1B72 1B73 1CD0 1CD1 1CD2 1CDA 1CDB 1CE0 1DC0 1DC1 1DC3 1DC4 "
  .. "1DC5 1DC6 1DC7 1DC8 1DC9 1DCB 1DCC 1DD1 1DD2 1DD3 1DD4 1DD5 1DD6 1DD7 1DD8 1DD9 1DDA 1DDB 1DDC 1DDD 1DDE "
  .. "1DDF 1DE0 1DE1 1DE2 1DE3 1DE4 1DE5 1DE6 1DFE 20D0 20D1 20D4 20D5 20D6 20D7 20DB 20DC 20E1 20E7 20E9 20F0 "
  .. "2CEF 2CF0 2CF1 2DE0 2DE1 2DE2 2DE3 2DE4 2DE5 2DE6 2DE7 2DE8 2DE9 2DEA 2DEB 2DEC 2DED 2DEE 2DEF 2DF0 2DF1 "
  .. "2DF2 2DF3 2DF4 2DF5 2DF6 2DF7 2DF8 2DF9 2DFA 2DFB 2DFC 2DFD 2DFE 2DFF A66F A67C A67D A6F0 A6F1 A8E0 A8E1 "
  .. "A8E2 A8E3 A8E4 A8E5 A8E6 A8E7 A8E8 A8E9 A8EA A8EB A8EC A8ED A8EE A8EF A8F0 A8F1 AAB0 AAB2 AAB3 AAB7 AAB8 "
  .. "AABE AABF AAC1 FE20 FE21 FE22 FE23 FE24 FE25 FE26 10A0F 10A38 1D185 1D186 1D187 1D188 1D189 1D1AA 1D1AB "
  .. "1D1AC 1D1AD 1D242 1D243 1D244"
):gmatch("%x+") do
  diacritic[#diacritic + 1] = vim.fn.nr2char(tonumber(hex, 16))
end
M.placeholder = vim.fn.nr2char(0x10EEEE)
M.diacritic = diacritic

-- There is no query for placeholder support, so this goes by terminal name. Multiplexers set their own name or pass
-- the graphics on badly, so they keep the block characters. vim.g.leaf_images = true or false overrides this.
local terminals = { ghostty = true, kitty = true, rex = true }
function M.enabled()
  local forced = vim.g.leaf_images
  if forced ~= nil then
    return forced ~= false and forced ~= 0 -- also `let g:leaf_images = 1`
  end
  local env = vim.env
  if env.TMUX or env.ZELLIJ or env.STY or env.HERDR_ENV then
    return false
  end
  local named = terminals[(env.TERM_PROGRAM or ""):lower()] or env.TERM == "xterm-kitty" or env.KITTY_WINDOW_ID ~= nil
  return named and vim.o.termguicolors and #vim.api.nvim_list_uis() > 0
end

-- Pixel size of one cell, read from the tty of the Neovim UI, which is the parent of this process. nil when that
-- fails, for example with a remote UI; leaf then gets a plain terminal view.
function M.cell_size()
  local ok, w, h = pcall(function()
    local ffi = require("ffi")
    pcall(ffi.cdef, "typedef struct { unsigned short row, col, xpixel, ypixel; } leaf_winsize;")
    pcall(ffi.cdef, "int ioctl(int, unsigned long, ...);")
    local tty = vim.trim(vim.fn.system({ "ps", "-o", "tty=", "-p", tostring(vim.uv.os_getppid()) }))
    local fd = assert(vim.uv.fs_open("/dev/" .. tty, "r", 0))
    local size = ffi.new("leaf_winsize")
    local rc = ffi.C.ioctl(fd, jit.os == "OSX" and 0x40087468 or 0x5413, size) -- TIOCGWINSZ
    vim.uv.fs_close(fd)
    assert(rc == 0 and size.col > 0 and size.row > 0 and size.xpixel > 0)
    return math.floor(size.xpixel / size.col), math.floor(size.ypixel / size.row)
  end)
  return ok and { width = w, height = h } or nil
end

local next_base = os.time() % 200 + 20

-- Runs cmd for buf like jobstart(cmd, { term = true }) and returns the job. cell is { width, height } in pixels.
function M.start(buf, cmd, cell, opts)
  -- leaf numbers its images from 1, so each view gets its own block of host ids. The id also has to fit in a
  -- 24-bit colour, which is how a placeholder cell names its image.
  next_base = next_base % 230 + 21
  local base = next_base * 65536

  local job, term
  local live = {} -- leaf image id -> placement { row, col, c, r, over }
  local virtual = {} -- leaf image id -> "cxr" placement already declared to the host
  local retired = {} -- host ids no longer shown, deleted only after Neovim has drawn what replaced them
  local upload, frame, pending = {}, {}, {}
  local row, col, saved = 1, 1, { 1, 1 } -- leaf's cursor, kept across frames

  local function draw(data)
    pending[#pending + 1] = data
  end

  local function delete(host)
    M.send(("\27_Ga=d,d=I,i=%d,q=2\27\\"):format(host))
  end

  local function retire(host)
    retired[#retired + 1] = host
    while #retired > 3 do
      delete(table.remove(retired, 1))
    end
  end

  local function paint(id, p)
    local host = base + id
    local red, green, blue = math.floor(host / 65536) % 256, math.floor(host / 256) % 256, host % 256
    local out = { ("\27[38;2;%d;%d;%dm"):format(red, green, blue) }
    for y = 1, math.min(p.r, #diacritic) do
      out[#out + 1] = ("\27[%d;%dH"):format(p.row + y - 1, p.col)
      for x = 1, math.min(p.c, #diacritic) do
        out[#out + 1] = M.placeholder .. diacritic[y] .. diacritic[x]
      end
    end
    draw(table.concat(out))
  end

  -- Blanks only the image cells leaf has not written over since the image was placed. leaf redraws changed cells
  -- only, so it would never repaint text blanked by mistake.
  local function wipe(p)
    if p.cleared then
      return
    end
    local out = { "\27[0m" }
    for y = 0, p.r - 1 do
      for x = 0, p.c - 1 do
        if not p.over[y * p.c + x] then
          out[#out + 1] = ("\27[%d;%dH "):format(p.row + y, p.col + x)
        end
      end
    end
    draw(table.concat(out))
  end

  local function written(width)
    for _, p in pairs(live) do
      local y = row - p.row
      if y >= 0 and y < p.r then
        for x = math.max(col, p.col), math.min(col + width, p.col + p.c) - 1 do
          p.over[y * p.c + x - p.col] = true
        end
      end
    end
    col = col + width
  end

  local function claim(new)
    for _, p in pairs(live) do
      for y = math.max(p.row, new.row), math.min(p.row + p.r, new.row + new.r) - 1 do
        for x = math.max(p.col, new.col), math.min(p.col + p.c, new.col + new.c) - 1 do
          p.over[(y - p.row) * p.c + x - p.col] = true
        end
      end
    end
  end

  -- After drawing placeholders, puts leaf's cursor and colours back where its next bytes expect them. Not with
  -- DECSC, as leaf may be using its one saved-cursor slot.
  local function restore()
    draw(("\27[0m\27[%d;%dH"):format(row, col))
  end

  local function show_image(id, place)
    if live[id] then
      wipe(live[id])
      live[id] = nil
    end
    local shape = place.c .. "x" .. place.r
    if virtual[id] ~= shape then
      M.send(("\27_Ga=p,U=1,i=%d,c=%d,r=%d,q=2\27\\"):format(base + id, place.c, place.r))
      virtual[id] = shape
    end
    claim(place)
    live[id] = place
    paint(id, place)
    restore()
  end

  local function hide_image(id)
    if live[id] then
      wipe(live[id])
      live[id] = nil
      restore()
    end
    if virtual[id] then
      retire(base + id)
      virtual[id] = nil
    end
  end

  -- Follows leaf's cursor through text and escape sequences, marking image cells that text lands on.
  local function track(plain)
    local at = 1
    while at <= #plain do
      local s, e, params, final = plain:find("^\27%[([%d;:?<>=]*)[ -/]*([@-~])", at)
      if s then
        if final == "H" then
          local r, c = params:match("^(%d*);?(%d*)")
          row, col = tonumber(r) or 1, tonumber(c) or 1
        elseif final == "J" and params == "2" then
          for _, p in pairs(live) do
            p.cleared = true
          end
        end
      elseif plain:find("^\27%]", at) then
        s, e = plain:find("^\27%].-\7", at)
        if not s then
          s, e = plain:find("^\27%].-\27\\", at)
        end
        e = e or #plain
      elseif plain:find("^\27", at) then
        local kind = plain:sub(at + 1, at + 1)
        if kind == "7" then
          saved = { row, col }
        elseif kind == "8" then
          row, col = saved[1], saved[2]
        end
        e = at + 1
      else
        s, e = plain:find("^[^%z\1-\31]+", at)
        if s then
          written(vim.api.nvim_strwidth(plain:sub(s, e)))
        else
          e = at
        end
      end
      at = e + 1
    end
  end

  -- Handles everything leaf wrote since the last render, in leaf's byte order, as one write to the terminal buffer.
  local function render()
    local data = table.concat(frame)
    frame = {}
    local tail = data:match("\27%[[%d;:?<>=]*$") or data:match("\27$") -- an escape cut in half
    if tail then
      data = data:sub(1, -#tail - 1)
      frame[1] = tail
    end
    local dropped = {} -- images deleted later in this same batch are never sent to the host
    for id in data:gmatch("\27_Ga=d[^;\27]-,i=(%d+)") do
      dropped[tonumber(id)] = true
    end
    local at = 1
    while true do
      local s = data:find("\27_G", at, true)
      local plain = data:sub(at, s and s - 1 or -1)
      track(plain)
      draw(plain)
      if not s then
        break
      end
      local e = data:find("\27\\", s, true)
      if not e then -- half a command: keep it for the next frame
        table.insert(frame, 1, data:sub(s))
        break
      end
      local seq = data:sub(s, e + 1)
      local control = seq:sub(4):match("^([^;\27]*)")
      local function key(name)
        return tonumber(("," .. control):match("," .. name .. "=(%d+)"))
      end
      local action = control:match("a=(%a)")
      if action == "t" or (not action and control:match("^m=%d")) then
        if action == "t" then
          upload.id = key("i")
          seq = seq:gsub("([,G])i=%d+", "%1i=" .. (base + key("i")), 1)
        end
        upload[#upload + 1] = seq
        if key("m") ~= 1 then
          if not dropped[upload.id] then
            M.send(table.concat(upload))
          end
          upload = {}
        end
      elseif action == "p" and key("i") and not dropped[key("i")] then
        show_image(key("i"), { row = row, col = col, c = key("c") or 1, r = key("r") or 1, over = {} })
      elseif action == "d" and key("i") then
        hide_image(key("i"))
      end
      at = e + 2
    end
    pcall(vim.api.nvim_chan_send, term, table.concat(pending))
    pending = {}
  end

  -- leaf writes text first and images last with no end-of-frame marker, so output is gathered until it pauses.
  local quiet = assert(vim.uv.new_timer())
  local uploading, waiting = false, nil
  local function flush()
    if quiet:is_closing() then
      return
    end
    quiet:stop()
    waiting = nil
    render()
  end
  local function on_output(_, lines)
    local data = table.concat(lines, "\n")
    if data == "" then
      return
    end
    -- leaf's probes are answered here, at once: Neovim's terminal would answer its later status query first.
    for id in data:gmatch("\27_Gi=(%d+),[^;\27]*a=q") do
      pcall(vim.fn.chansend, job, "\27_Gi=" .. id .. ";OK\27\\")
    end
    data = data:gsub("\27_Gi=%d+,[^;\27]*a=q.-\27\\", "")
    if data:find("\27[16t", 1, true) then
      pcall(vim.fn.chansend, job, ("\27[6;%d;%dt"):format(cell.height, cell.width))
      data = data:gsub("\27%[16t", "")
    end
    frame[#frame + 1] = data
    local sent_at, placed_at = data:find("a=t,", 1, true), data:find("\27_Ga=p", 1, true)
    if sent_at or placed_at then
      uploading = sent_at ~= nil and (placed_at == nil or sent_at > placed_at)
    end
    waiting = waiting or vim.uv.now()
    if not uploading and vim.uv.now() - waiting > 60 then
      flush()
    else
      quiet:start(uploading and 80 or 8, 0, vim.schedule_wrap(flush))
    end
  end

  local function size()
    local width, height
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
      local info = vim.fn.getwininfo(win)[1]
      width = math.min(width or math.huge, info.width - info.textoff)
      height = math.min(height or math.huge, info.height)
    end
    return width, height
  end

  term = vim.api.nvim_open_term(buf, {
    force_crlf = false,
    on_input = function(_, _, _, data)
      pcall(vim.fn.chansend, job, data)
    end,
  })
  local width, height = size()
  local group = vim.api.nvim_create_augroup("leaf_graphics_" .. buf, { clear = true })
  job = vim.fn.jobstart(cmd, {
    pty = true,
    width = width or vim.o.columns,
    height = height or vim.o.lines,
    env = vim.tbl_extend("force", { TERM = "xterm-256color", COLORTERM = "truecolor" }, opts.env or {}),
    on_stdout = on_output,
    on_exit = function(...)
      flush() -- leaf's last output, an error message if it failed
      quiet:close()
      pcall(vim.api.nvim_del_augroup_by_id, group)
      for id in pairs(virtual) do
        retired[#retired + 1] = base + id
      end
      for _, host in ipairs(retired) do
        delete(host)
      end
      retired = {}
      if opts.on_exit then
        opts.on_exit(...)
      end
    end,
  })

  vim.b[buf].terminal_job_id = job -- as Neovim sets it for its own terminal jobs

  -- A pty does not follow its windows the way a term = true job does.
  vim.api.nvim_create_autocmd({ "WinResized", "VimResized", "BufWinEnter" }, {
    group = group,
    callback = function()
      local w, h = size()
      if w and (w ~= width or h ~= height) then
        width, height = w, h
        pcall(vim.fn.jobresize, job, w, h)
      end
    end,
  })
  vim.api.nvim_create_autocmd("BufUnload", {
    group = group,
    buffer = buf,
    callback = function()
      pcall(vim.fn.jobstop, job)
    end,
  })
  return job
end

return M
