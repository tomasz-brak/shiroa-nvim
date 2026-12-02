if vim.g.loaded_shiroa_nvim then
  return
end
vim.g.loaded_shiroa_nvim = 1

vim.api.nvim_create_user_command("ShiroaAttach", function()
  require("shiroa").attach()
end, { desc = "Attach current buffer to shiroa live-edit preview" })

vim.api.nvim_create_user_command("ShiroaConnect", function()
  require("shiroa").attach()
end, { desc = "Attach current buffer to shiroa live-edit preview" })

vim.api.nvim_create_user_command("ShiroaDetach", function()
  require("shiroa").detach()
end, { desc = "Detach current buffer from shiroa live-edit preview" })

vim.api.nvim_create_user_command("ShiroaDisconnect", function()
  require("shiroa").detach()
end, { desc = "Detach current buffer from shiroa live-edit preview" })

vim.api.nvim_create_user_command("ShiroaSync", function()
  require("shiroa").sync()
end, { desc = "Sync current buffer to shiroa live-edit preview immediately" })

vim.api.nvim_create_user_command("ShiroaServe", function(opts)
  require("shiroa").serve(opts.fargs)
end, { nargs = "*", desc = "Start shiroa serve and attach current buffer" })

vim.api.nvim_create_user_command("ShiroaStop", function()
  require("shiroa").stop()
end, { desc = "Stop shiroa serve started by Neovim" })

vim.schedule(function()
  require("shiroa")._ensure_default_setup()
end)
