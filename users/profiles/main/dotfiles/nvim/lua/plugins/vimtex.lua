return {
  'lervag/vimtex',
  ft = { 'tex', 'latex', 'bib' },
  init = function()
    vim.g.vimtex_view_method = 'zathura'
    vim.g.vimtex_compiler_method = 'latexmk'
    vim.g.vimtex_quickfix_mode = 0 -- Don't open quickfix automatically
    vim.g.vimtex_syntax_enabled = 0 -- Use treesitter for syntax
    vim.g.vimtex_mappings_prefix = '<localleader>l'

    -- vimtex provides keybindings under <localleader>l:
    -- <localleader>ll - Compile
    -- <localleader>lv - View PDF
    -- <localleader>lc - Clean auxiliary files
    -- <localleader>lt - Table of contents
  end,
}
