return {
  -- Better bullet point handling
  {
    'bullets-vim/bullets.vim',
    ft = { 'markdown', 'text', 'gitcommit' },
    init = function()
      vim.g.bullets_enabled_file_types = { 'markdown', 'text', 'gitcommit' }
    end,
  },

  -- Markdown table formatting
  {
    'dhruvasagar/vim-table-mode',
    ft = { 'markdown' },
    cmd = { 'TableModeToggle', 'TableModeEnable' },
    keys = {
      { '<leader>mt', '<cmd>TableModeToggle<cr>', desc = 'Toggle Table Mode' },
    },
    init = function()
      vim.g.table_mode_corner = '|'
    end,
  },
}
