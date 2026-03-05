return {
    "mfussenegger/nvim-dap",
    dependencies = {
      "nvim-neotest/nvim-nio",
      "rcarriga/nvim-dap-ui",
    },
    config = function()
      local dap = require("dap")
      local dapui = require("dapui")

      -- .NET adapter setup
      dap.adapters.coreclr = {
        type = 'executable',
        command = 'netcoredbg',
        args = {'--interpreter=vscode'}
      }

      -- Function to check if BRT is in the path
      local function is_brt_project()
        local current_file = vim.fn.expand("%:p")
        return string.find(current_file, "BRT") ~= nil
      end

      -- Function to find the .dll file for non-BRT projects
      local function find_dll()
        local cwd = vim.fn.getcwd()
        local dll_path = vim.fn.globpath(cwd .. "/bin/Debug", "net*/" .. vim.fn.fnamemodify(cwd, ':t') .. ".dll", false, 1)
        if #dll_path > 0 then
          return dll_path[1]
        else
          return vim.fn.input('Path to dll', cwd .. '/bin/Debug/net6.0/' .. vim.fn.fnamemodify(cwd, ':t') .. '.dll', 'file')
        end
      end

      -- Function to run dotnet build
      local function run_dotnet_build(project_path)
        local cmd = "cd " .. project_path .. " && dotnet build"
        vim.fn.system(cmd)
        print("Build completed")
      end

      -- .NET configuration
      dap.configurations.cs = {
        {
          type = "coreclr",
          name = "launch - netcoredbg",
          request = "launch",
          program = function()
            local dll_path
            local build_path
            if is_brt_project() then
              build_path = "/mnt/fs/newbrt/backend/src/BRT.Presentation"
              dll_path = build_path .. "/bin/Debug/net6.0/BRT.Presentation.dll"
            else
              build_path = vim.fn.getcwd()
              dll_path = find_dll()
            end
            run_dotnet_build(build_path)
            return dll_path
          end,
          args = {
            "--urls=http://localhost:5062",
            "--environment=Development"
          },
          env = {
            ASPNETCORE_ENVIRONMENT = "Development"
          },
          cwd = function()
            if is_brt_project() then
              return "/mnt/fs/newbrt/backend/src/BRT.Presentation"
            else
              return vim.fn.getcwd()
            end
          end,
          console = "integratedTerminal",
        },
      }

      -- DAP UI setup
      dapui.setup({
        force_buffers = false,
        use_external = true,
        external = {
          command = "nvr -cc split --remote-wait +'set bufhidden=wipe'",
        },
      })

      -- Automatically open UI when debugging starts
      dap.listeners.after.event_initialized["dapui_config"] = function()
        dapui.open()
      end
      dap.listeners.before.event_terminated["dapui_config"] = function()
        dapui.close()
      end
      dap.listeners.before.event_exited["dapui_config"] = function()
        dapui.close()
      end

      -- Python adapter (debugpy)
      dap.adapters.python = function(cb, config)
        if config.request == 'attach' then
          local port = (config.connect or config).port
          local host = (config.connect or config).host or '127.0.0.1'
          cb {
            type = 'server',
            port = assert(port, '`connect.port` is required for attach configuration'),
            host = host,
            options = { source_filetype = 'python' },
          }
        else
          cb {
            type = 'executable',
            command = 'debugpy-adapter',
            options = { source_filetype = 'python' },
          }
        end
      end

      -- Python configurations
      dap.configurations.python = {
        {
          type = 'python',
          request = 'launch',
          name = 'Launch file',
          program = '${file}',
          pythonPath = function()
            local venv = os.getenv 'VIRTUAL_ENV'
            if venv then
              return venv .. '/bin/python'
            end
            return 'python3'
          end,
        },
        {
          type = 'python',
          request = 'launch',
          name = 'Launch with arguments',
          program = '${file}',
          args = function()
            local args_string = vim.fn.input 'Arguments: '
            return vim.split(args_string, ' ')
          end,
          pythonPath = function()
            local venv = os.getenv 'VIRTUAL_ENV'
            if venv then
              return venv .. '/bin/python'
            end
            return 'python3'
          end,
        },
        {
          type = 'python',
          request = 'launch',
          name = 'Launch pytest',
          module = 'pytest',
          args = { '${file}', '-v' },
          pythonPath = function()
            local venv = os.getenv 'VIRTUAL_ENV'
            if venv then
              return venv .. '/bin/python'
            end
            return 'python3'
          end,
        },
      }

      -- Keybindings
      vim.keymap.set('n', '<F5>', dap.continue, { desc = "Start/Continue Debugging" })
      vim.keymap.set('n', '<C-A-b>', dap.toggle_breakpoint, { desc = "Toggle Breakpoint" })
      vim.keymap.set('n', '<C-A-d>', dap.continue, { desc = "Continue" })
      vim.keymap.set('n', '<C-A-n>', dap.step_over, { desc = "Step Over" })
      vim.keymap.set('n', '<C-A-s>', dap.step_into, { desc = "Step Into" })
      vim.keymap.set('n', '<C-A-o>', dap.step_out, { desc = "Step Out" })
      vim.keymap.set('n', '<C-A-r>', dap.repl.open, { desc = "Open REPL" })
      vim.keymap.set('n', '<C-A-l>', dap.run_last, { desc = "Run Last" })
      vim.keymap.set('n', '<C-A-u>', dapui.toggle, { desc = "Toggle UI" })
    end,
}
