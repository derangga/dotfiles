{ ... }:

{
  programs.nixvim = {
    extraConfigLua = ''
      -- Explorer keymaps (Snacks explorer)
      vim.keymap.set("n", "<leader>fe", function() Snacks.explorer() end, { desc = "Explorer Snacks" })
      vim.keymap.set("n", "<leader>e", "<leader>fe", { desc = "Explorer Snacks", remap = true })

      -- Git / buffer explorers (Snacks pickers)
      vim.keymap.set("n", "<leader>ge", function() Snacks.picker.git_status() end, { desc = "Git Explorer" })
      vim.keymap.set("n", "<leader>be", function() Snacks.picker.buffers() end, { desc = "Buffer Explorer" })
    '';
  };
}
