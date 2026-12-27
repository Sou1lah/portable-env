-- Portable polish: autosave on InsertLeave
vim.api.nvim_create_autocmd("InsertLeave", {
  group = vim.api.nvim_create_augroup("autosave_on_insert_leave", { clear = true }),
  callback = function(args)
    local buf = args.buf
    if vim.bo[buf].buftype ~= "" or not vim.bo[buf].modifiable or not vim.bo[buf].modified then return end
    vim.api.nvim_buf_call(buf, function() vim.cmd "update" end)
  end,
})
