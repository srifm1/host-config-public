-- persistent_breakpoints.lua
return {
  "Weissle/persistent-breakpoints.nvim",
  config = function()
    require('persistent-breakpoints').setup{
      load_breakpoints_event = { "BufReadPost" }
    }
    -- Keymaps
    vim.keymap.set("n", "<leader>bt", "<cmd>lua require('persistent-breakpoints.api').toggle_breakpoint()<cr>", { noremap = true, silent = true, desc = "Toggle Breakpoint" })
    vim.keymap.set("n", "<leader>bc", "<cmd>lua require('persistent-breakpoints.api').clear_all_breakpoints()<cr>", { noremap = true, silent = true, desc = "Clear All Breakpoints" })
  end
}

