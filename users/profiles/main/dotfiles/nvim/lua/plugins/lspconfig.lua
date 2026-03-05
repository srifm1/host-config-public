return {
  'neovim/nvim-lspconfig',
  dependencies = {
    { 'williamboman/mason.nvim', config = true },
    'williamboman/mason-lspconfig.nvim',
    'WhoIsSethDaniel/mason-tool-installer.nvim',
    { 'j-hui/fidget.nvim', opts = {} },
    'hrsh7th/cmp-nvim-lsp',
  },
  config = function()
    -- Helper function: open definition in new Sway window (preserved from lspsaga)
    local function open_in_new_window(lsp_method)
      return function()
        local params = vim.lsp.util.make_position_params()
        vim.lsp.buf_request(0, lsp_method, params, function(_, result)
          if not result or vim.tbl_isempty(result) then
            vim.notify('No ' .. lsp_method .. ' found', vim.log.levels.INFO)
            return
          end
          local target = result[1] or result
          local uri = target.uri or target.targetUri
          local range = target.range or target.targetSelectionRange
          if not uri or not range then
            return
          end
          local filepath = vim.uri_to_fname(uri)
          local line = range.start.line + 1
          local col = range.start.character + 1

          local project_dir = vim.fn.getcwd()
          local handle = io.popen("swaymsg -t get_tree | jq '.. | select(.focused?) | .id'")
          if handle then
            local container_id = handle:read('*a'):gsub('%s+', '')
            handle:close()
            local cmd = string.format(
              'PROJECT_DIR="%s" python3 ~/bin/new_nvim_window.py %s %s %s %s &',
              project_dir,
              container_id,
              filepath,
              line,
              col
            )
            os.execute(cmd)
          end
        end)
      end
    end

    vim.api.nvim_create_autocmd('LspAttach', {
      group = vim.api.nvim_create_augroup('kickstart-lsp-attach', { clear = true }),
      callback = function(event)
        local map = function(keys, func, desc, mode)
          mode = mode or 'n'
          vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = 'LSP: ' .. desc })
        end

        -- Goto definition in new Sway window
        map('gd', open_in_new_window 'textDocument/definition', '[G]oto [D]efinition (new window)')
        map('gI', open_in_new_window 'textDocument/implementation', '[G]oto [I]mplementation (new window)')

        -- Standard LSP keybindings using Telescope
        map('gr', require('telescope.builtin').lsp_references, '[G]oto [R]eferences')
        map('<leader>D', require('telescope.builtin').lsp_type_definitions, 'Type [D]efinition')
        map('<leader>ds', require('telescope.builtin').lsp_document_symbols, '[D]ocument [S]ymbols')
        map('<leader>ws', require('telescope.builtin').lsp_dynamic_workspace_symbols, '[W]orkspace [S]ymbols')

        -- LSP actions
        map('<leader>rn', vim.lsp.buf.rename, '[R]e[n]ame')
        map('<leader>ca', vim.lsp.buf.code_action, '[C]ode [A]ction', { 'n', 'x' })
        map('gD', vim.lsp.buf.declaration, '[G]oto [D]eclaration')
        map('K', vim.lsp.buf.hover, 'Hover Documentation')
        map('<C-k>', vim.lsp.buf.signature_help, 'Signature Help')

        -- Diagnostics navigation
        map('[d', vim.diagnostic.goto_prev, 'Go to previous [D]iagnostic')
        map(']d', vim.diagnostic.goto_next, 'Go to next [D]iagnostic')
        map('<leader>e', vim.diagnostic.open_float, 'Show diagnostic [E]rror messages')
        map('<leader>q', vim.diagnostic.setloclist, 'Open diagnostic [Q]uickfix list')

        -- Highlight references on CursorHold
        local client = vim.lsp.get_client_by_id(event.data.client_id)
        if client and client.supports_method(vim.lsp.protocol.Methods.textDocument_documentHighlight) then
          local highlight_augroup = vim.api.nvim_create_augroup('kickstart-lsp-highlight', { clear = false })
          vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
            buffer = event.buf,
            group = highlight_augroup,
            callback = vim.lsp.buf.document_highlight,
          })
          vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI' }, {
            buffer = event.buf,
            group = highlight_augroup,
            callback = vim.lsp.buf.clear_references,
          })
          vim.api.nvim_create_autocmd('LspDetach', {
            group = vim.api.nvim_create_augroup('kickstart-lsp-detach', { clear = true }),
            callback = function(event2)
              vim.lsp.buf.clear_references()
              vim.api.nvim_clear_autocmds { group = 'kickstart-lsp-highlight', buffer = event2.buf }
            end,
          })
        end

        -- Toggle inlay hints
        if client and client.supports_method(vim.lsp.protocol.Methods.textDocument_inlayHint) then
          map('<leader>th', function()
            vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled { bufnr = event.buf })
          end, '[T]oggle Inlay [H]ints')
        end
      end,
    })

    -- Capabilities with nvim-cmp
    local capabilities = vim.lsp.protocol.make_client_capabilities()
    capabilities = vim.tbl_deep_extend('force', capabilities, require('cmp_nvim_lsp').default_capabilities())

    -- Language servers configuration
    local servers = {
      -- Lua
      lua_ls = {
        settings = {
          Lua = {
            completion = { callSnippet = 'Replace' },
          },
        },
      },

      -- Python
      pyright = {
        settings = {
          python = {
            analysis = {
              typeCheckingMode = 'basic',
              autoImportCompletions = true,
            },
          },
        },
      },

      -- TypeScript/JavaScript
      vtsls = {
        settings = {
          typescript = {
            inlayHints = {
              parameterNames = { enabled = 'all' },
              parameterTypes = { enabled = true },
              variableTypes = { enabled = true },
              propertyDeclarationTypes = { enabled = true },
              functionLikeReturnTypes = { enabled = true },
            },
          },
          javascript = {
            inlayHints = {
              parameterNames = { enabled = 'all' },
              parameterTypes = { enabled = true },
              variableTypes = { enabled = true },
              functionLikeReturnTypes = { enabled = true },
            },
          },
        },
      },

      -- C#/.NET
      omnisharp = {
        enable_roslyn_analyzers = true,
        organize_imports_on_format = true,
        enable_import_completion = true,
      },

      -- LaTeX
      texlab = {
        settings = {
          texlab = {
            build = {
              executable = 'latexmk',
              args = { '-pdf', '-interaction=nonstopmode', '-synctex=1', '%f' },
              onSave = true,
            },
            forwardSearch = {
              executable = 'zathura',
              args = { '--synctex-forward', '%l:1:%f', '%p' },
            },
          },
        },
      },

      -- Markdown
      marksman = {},
    }

    -- nixd is configured separately (installed via Nix, not Mason)
    local lspconfig = require 'lspconfig'
    lspconfig.nixd.setup {
      capabilities = capabilities,
      cmd = { 'nixd' },
      settings = {
        nixd = {
          nixpkgs = {
            expr = 'import <nixpkgs> { }',
          },
          formatting = {
            command = { 'nixpkgs-fmt' },
          },
        },
      },
    }

    -- Mason setup
    require('mason').setup()

    -- Tools to install via Mason (Python tools installed via Nix)
    local ensure_installed = vim.tbl_keys(servers or {})
    vim.list_extend(ensure_installed, {
      -- Formatters
      'stylua',
      'prettier',
      'latexindent',
      -- Linters
      'eslint_d',
      'markdownlint',
    })
    require('mason-tool-installer').setup { ensure_installed = ensure_installed }

    require('mason-lspconfig').setup {
      ensure_installed = vim.tbl_keys(servers),
      automatic_installation = false,
      handlers = {
        function(server_name)
          local server = servers[server_name] or {}
          server.capabilities = vim.tbl_deep_extend('force', {}, capabilities, server.capabilities or {})
          lspconfig[server_name].setup(server)
        end,
      },
    }
  end,
}
