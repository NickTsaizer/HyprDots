-- Synthetic headless test to ensure buffers close when their files are removed.
-- Run from repo root:
--   XDG_CACHE_HOME=$PWD/.cache nvim --headless -u init.lua -c "lua dofile('scripts/test_deleted_buffer.lua')"

local uv = vim.uv or vim.loop

local function ensure_dir(path)
    vim.fn.mkdir(path, "p")
    return path
end

local tmp_root = ensure_dir(vim.fn.stdpath("data") .. "/deleted-buffer-test")
local swap_dir = ensure_dir(tmp_root .. "/swap")

vim.opt.directory = swap_dir

local file = tmp_root .. "/sample.txt"
local fh = assert(io.open(file, "w"))
fh:write("hello\n")
fh:close()

vim.cmd("edit " .. file)
local buf = vim.api.nvim_get_current_buf()

assert(uv.fs_stat(file), "file should exist after write")

-- Delete the file outside the buffer, then re-enter it.
assert(vim.fn.delete(file) == 0, "failed to delete file on disk")
vim.cmd.enew()
vim.cmd("buffer " .. buf)

vim.wait(300, function()
    return not vim.api.nvim_buf_is_valid(buf)
end)

assert(not vim.api.nvim_buf_is_valid(buf), "buffer stayed open after file deletion")

print("Synthetic deletion test: OK")
vim.cmd("qa!")
