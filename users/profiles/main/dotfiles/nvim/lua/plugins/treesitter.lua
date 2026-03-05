return {
    'nvim-treesitter/nvim-treesitter',
    lazy = false,
    build = ':TSUpdate',
    -- [[ Configure Treesitter ]] See `:help nvim-treesitter`
    config = function()
      local parsers = {
        -- Core
        'bash',
        'c',
        'diff',
        'html',
        'lua',
        'luadoc',
        'markdown',
        'markdown_inline',
        'query',
        'vim',
        'vimdoc',
        -- Target languages
        'python',
        'typescript',
        'tsx',
        'javascript',
        'c_sharp',
        'latex',
        'bibtex',
        -- Additional
        'json',
        'yaml',
        'toml',
        'css',
        'scss',
        'nix',
        'gitcommit',
        'git_rebase',
        'regex',
        'dockerfile',
        'sql',
      }

      local ts = require('nvim-treesitter')
      ts.setup()
      ts.install(parsers)

      -- Enable highlighting and indentation for installed parsers
      vim.api.nvim_create_autocmd('FileType', {
        pattern = '*',
        callback = function()
          if vim.treesitter.language.get_lang(vim.bo.filetype) then
            pcall(vim.treesitter.start)
            vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
          end
        end,
      })
    end,
    -- There are additional nvim-treesitter modules that you can use to interact
    -- with nvim-treesitter. You should go explore a few and see what interests you:
    --
    --    - Incremental selection: Included, see `:help nvim-treesitter-incremental-selection-mod`
    --    - Show your current context: https://github.com/nvim-treesitter/nvim-treesitter-context
    --    - Treesitter + textobjects: https://github.com/nvim-treesitter/nvim-treesitter-textobjects
}
