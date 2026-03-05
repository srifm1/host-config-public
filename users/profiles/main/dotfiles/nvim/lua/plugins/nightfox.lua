return {
  'EdenEast/nightfox.nvim',
  priority = 1000,
  lazy = false,
  config = function()
    require('nightfox').setup {
      options = {
        transparent = false,
        terminal_colors = true,
        styles = {
          comments = 'italic',
          keywords = 'bold',
          functions = 'bold',
        },
      },
      palettes = {
        carbonfox = {
          -- Pure black background
          bg0 = '#000000',
          bg1 = '#000000',
          bg2 = '#0a0a0a',
          bg3 = '#111111',
          bg4 = '#1a1a1a',
          -- NEON ASSAULT
          fg0 = '#ffffff',
          fg1 = '#ffffff',
          fg2 = '#e0e0e0',
          fg3 = '#c0c0c0',
          sel0 = '#333333',
          sel1 = '#444444',
          comment = '#888888',
          -- Eyeburning neon syntax colors
          red = '#ff0055',       -- Hot pink red
          orange = '#ff6600',    -- Radioactive orange
          yellow = '#ffff00',    -- Pure yellow
          green = '#00ff66',     -- Toxic green
          cyan = '#00ffff',      -- Electric cyan
          blue = '#00aaff',      -- Neon blue
          magenta = '#ff00ff',   -- Pure magenta
          pink = '#ff66ff',      -- Hot pink
        },
      },
      specs = {
        carbonfox = {
          syntax = {
            bracket = '#ffffff',
            builtin0 = '#ff00ff',    -- Magenta builtins
            builtin1 = '#00ffff',    -- Cyan
            builtin2 = '#ff6600',    -- Orange
            comment = '#666666',
            conditional = '#ff0055', -- Hot pink
            const = '#ffff00',       -- Pure yellow constants
            dep = '#888888',
            field = '#00ffff',       -- Cyan fields
            func = '#00ff66',        -- Toxic green functions
            ident = '#ffffff',
            keyword = '#ff00ff',     -- Magenta keywords
            number = '#ffff00',      -- Yellow numbers
            operator = '#ffffff',
            preproc = '#ff6600',     -- Orange preprocessor
            regex = '#ff66ff',       -- Pink regex
            statement = '#ff0055',   -- Hot pink
            string = '#00ff66',      -- Green strings
            type = '#00aaff',        -- Neon blue types
            variable = '#00ffff',    -- Cyan variables
          },
        },
      },
      groups = {
        carbonfox = {
          Normal = { bg = '#000000', fg = '#ffffff' },
          NormalFloat = { bg = '#000000' },
          SignColumn = { bg = '#000000' },
          LineNr = { fg = '#555555', bg = '#000000' },
          CursorLine = { bg = '#111111' },
          CursorLineNr = { fg = '#ffff00', bg = '#111111' },
          Visual = { bg = '#333333' },
          Search = { bg = '#ff00ff', fg = '#000000' },
          IncSearch = { bg = '#00ffff', fg = '#000000' },
          -- Treesitter overrides for maximum violence
          ['@keyword'] = { fg = '#ff00ff', style = 'bold' },
          ['@function'] = { fg = '#00ff66', style = 'bold' },
          ['@function.call'] = { fg = '#00ff66' },
          ['@method'] = { fg = '#00ff66', style = 'bold' },
          ['@string'] = { fg = '#00ff66' },
          ['@number'] = { fg = '#ffff00' },
          ['@boolean'] = { fg = '#ff0055', style = 'bold' },
          ['@type'] = { fg = '#00aaff', style = 'bold' },
          ['@type.builtin'] = { fg = '#00aaff', style = 'bold' },
          ['@variable'] = { fg = '#00ffff' },
          ['@variable.builtin'] = { fg = '#ff6600' },
          ['@constant'] = { fg = '#ffff00', style = 'bold' },
          ['@constant.builtin'] = { fg = '#ffff00', style = 'bold' },
          ['@property'] = { fg = '#00ffff' },
          ['@parameter'] = { fg = '#ff6600' },
          ['@operator'] = { fg = '#ffffff' },
          ['@punctuation'] = { fg = '#ffffff' },
          ['@comment'] = { fg = '#666666', style = 'italic' },
        },
      },
    }
    vim.cmd.colorscheme 'carbonfox'
  end,
}
