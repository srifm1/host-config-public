local function open_dap_widget_in_new_window(widget_name)
  local widgets = require('dap.ui.widgets')
  local widget = widgets[widget_name]
  if not widget then
    print("Invalid widget name")
    return
  end

  -- Create a temporary file to store the widget content
  local tmp_file = os.tmpname()
  
  -- Write the Lua code to open the widget to the temporary file
  local f = io.open(tmp_file, "w")
  f:write(string.format([[
    local widgets = require('dap.ui.widgets')
    widgets.centered_float(widgets.%s)
  ]], widget_name))
  f:close()

  -- Use neovim-remote to open a new Neovim instance and execute the code
  vim.fn.system(string.format("nvr -cc 'luafile %s' --remote-wait +'set bufhidden=wipe'", tmp_file))

  -- Clean up the temporary file
  os.remove(tmp_file)
end

-- Create commands for different widgets
vim.api.nvim_create_user_command('DapOpenScopes', function() open_dap_widget_in_new_window('scopes') end, {})
vim.api.nvim_create_user_command('DapOpenFrames', function() open_dap_widget_in_new_window('frames') end, {})
vim.api.nvim_create_user_command('DapOpenThreads', function() open_dap_widget_in_new_window('threads') end, {})
