-- nvim --clean --headless -c 'luafile modules/nixvim/image/image_test.lua'
local here = vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2)))
package.loaded["leaf-view.graphics"] = {
  enabled = function()
    return true
  end,
  cell_size = function()
    return { width = 10, height = 20 }
  end,
}
local live, next_id, updates = {}, 0, 0
vim.ui.img = {
  set = function(data_or_id, opts)
    if type(data_or_id) == "number" then
      assert(live[data_or_id], "updated a deleted image")
      updates = updates + 1
      live[data_or_id] = opts
      return data_or_id
    end
    next_id = next_id + 1
    live[next_id] = opts
    return next_id
  end,
  del = function(id)
    live[id] = nil
  end,
}

local function check()
  local view = dofile(here .. "/image.lua")
  view.setup()
  local cell = { width = 10, height = 20 }
  assert(vim.deep_equal({ view.fit(100, 100, cell, 80, 40) }, { 10, 5 }), "a small picture keeps its size")
  assert(vim.deep_equal({ view.fit(2000, 1000, cell, 80, 40) }, { 80, 20 }), "a wide picture fits the width")

  -- only the header is read, so a signature and a 100x100 IHDR are enough
  local path = vim.fn.tempname() .. ".png"
  local file = assert(io.open(path, "wb"))
  file:write("\137PNG\r\n\26\n\0\0\0\13IHDR\0\0\0\100\0\0\0\100")
  file:close()

  local function settle(count, why)
    vim.wait(500, function()
      return false
    end)
    assert(vim.tbl_count(live) == count, why .. ": " .. vim.inspect(live))
  end
  vim.cmd.edit(path)
  settle(1, "opening shows the picture")
  local sent = updates
  settle(1, "still there")
  assert(updates == sent, "an unchanged picture must not be sent again on every tick")
  local other = vim.fn.tempname() .. ".png"
  vim.fn.writefile({ "keep" }, other, "b")
  vim.cmd("silent! write")
  vim.cmd("silent! write! " .. other)
  vim.cmd("silent! 1write! " .. other)
  vim.cmd("silent! saveas! " .. other)
  assert(vim.uv.fs_stat(path).size == 24, ":w must leave the file alone")
  assert(vim.uv.fs_stat(other).size == 4, "writing elsewhere must not empty that file")
  vim.cmd.edit({ path, bang = true })
  vim.cmd("edit!")
  settle(1, "reloading keeps one picture")
  vim.cmd.vsplit()
  settle(2, "each window has its own")
  vim.cmd.close()
  settle(1, "closing a window removes its picture")
  local float = vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), true, {
    relative = "editor",
    row = 0,
    col = 0,
    width = 20,
    height = 5,
  })
  settle(0, "a float on top hides it")
  vim.api.nvim_win_close(float, true)
  settle(1, "and it comes back")
  -- as ui2's message window does: no autocommands when it appears or hides
  local quiet = vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), false, {
    relative = "editor",
    row = 0,
    col = 0,
    width = 20,
    height = 5,
    noautocmd = true,
  })
  settle(0, "a float opened without autocommands hides it")
  vim.api.nvim_win_set_config(quiet, { hide = true })
  settle(1, "and hiding that float brings it back")
  vim.cmd.enew()
  settle(0, "leaving the buffer removes it")
end

local ok, err = pcall(check)
print(ok and "image_test: ok" or err)
vim.cmd(ok and "qa!" or "cq")
