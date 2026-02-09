local uv = vim.uv or vim.loop

local M = {}

local file_exists_cache = {}

local function file_exists(path)
    if file_exists_cache[path] ~= nil then
        return file_exists_cache[path]
    end
    local stat = uv.fs_stat(path) ~= nil
    file_exists_cache[path] = stat
    return stat
end

local function buffer_root(bufnr)
    local name = vim.api.nvim_buf_get_name(bufnr)
    if name ~= "" then
        local dir = vim.fs.dirname(name)
        if dir then return dir end
    end

    return vim.fn.getcwd()
end

local function normalize_path(path, cwd)
    if path:sub(1, 1) == "/" or path:match("^%a:[/\\]") then
        return vim.fs.normalize(path)
    end

    return vim.fs.normalize(vim.fs.joinpath(cwd, path))
end

local function parse_line(line, cwd)
    local file, row, col, message = line:match("([%w%._%-%+/%\\ ]+):(%d+)[,:](%d+):%s*(.+)")

    if not file then
        local fallback_file, fallback_row, fallback_message = line:match("([%w%._%-%+/%\\ ]+):(%d+):%s*(.+)")
        if fallback_file then
            file, row, col, message = fallback_file, fallback_row, 1, fallback_message
        end
    end

    if not file then return nil end

    local normalized = normalize_path(file, cwd)

    if not file_exists(normalized) then return nil end

    return {
        filename = normalized,
        lnum = tonumber(row),
        col = tonumber(col),
        text = message,
    }
end

function M.to_quickfix(bufnr)
    bufnr = bufnr or vim.api.nvim_get_current_buf()
    local cwd = buffer_root(bufnr)
    local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    local entries = {}
    local skipped = 0

    for _, line in ipairs(lines) do
        local entry = parse_line(line, cwd)
        if entry then
            table.insert(entries, entry)
        elseif line:find(":%d+,%d+:") or line:find(":%d+:") then
            skipped = skipped + 1
        end
    end

    if #entries == 0 then
        vim.notify("No file references found in this buffer", vim.log.levels.WARN)
        return
    end

    vim.fn.setqflist({}, "r", { items = entries, title = "Log references" })
    vim.cmd.copen()

    if skipped > 0 then
        vim.notify("Skipped " .. skipped .. " entries with missing files", vim.log.levels.INFO)
    end
end

function M.jump()
    local cwd = buffer_root(vim.api.nvim_get_current_buf())
    local entry = parse_line(vim.api.nvim_get_current_line(), cwd)

    if not entry then
        vim.notify("No file reference found on this line", vim.log.levels.WARN)
        return
    end

    vim.cmd.edit(entry.filename)
    pcall(vim.api.nvim_win_set_cursor, 0, { entry.lnum, math.max(entry.col - 1, 0) })
end

return M
