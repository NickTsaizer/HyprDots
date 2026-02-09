return {
    "vodchella/hodur.nvim",
    init = function()
        pcall(vim.api.nvim_del_user_command, "FollowPath")
        vim.api.nvim_create_user_command("FollowPath", function()
            require("lazy").load({ plugins = { "hodur.nvim" } })
            require("hodur").open_under_cursor({ use_mouse = true })
        end, { desc = "Open file or URL under cursor", force = true })

        local menu_path = "PopUp.Follow\\ Path"
        pcall(vim.cmd, "silent! unmenu " .. menu_path)
        vim.cmd("nnoremenu " .. menu_path .. " :FollowPath<CR>")

        local function set_menu_enabled(enabled)
            pcall(vim.cmd, (enabled and "menu enable " or "menu disable ") .. menu_path)
        end

        local function refresh_menu()
            local ok, hodur_mod = pcall(require, "hodur")
            if not ok or not hodur_mod.has_target_under_cursor then
                set_menu_enabled(false)
                return
            end
            local ok_target, has_target = pcall(hodur_mod.has_target_under_cursor)
            set_menu_enabled(ok_target and has_target or false)
        end

        local aug = vim.api.nvim_create_augroup("HodurMenu", { clear = true })
        vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "BufEnter", "WinEnter" }, {
            group = aug,
            callback = refresh_menu,
        })
        set_menu_enabled(false)
    end,
    config = function()
        local hodur = require "hodur"
        local ns_id = vim.api.nvim_create_namespace("hodur_cursor_target")
        local notify_title = "Hodur.nvim"

        local function strip_wrapping_chars(s)
            local pairs = {
                ['"'] = '"',
                ["'"] = "'",
                ["("] = ")",
                ["["] = "]",
                ["{"] = "}",
                ["<"] = ">",
                ["`"] = "`",
            }
            while true do
                local first = s:sub(1, 1)
                local last = s:sub(-1)
                if pairs[first] and pairs[first] == last then
                    s = s:sub(2, -2)
                else
                    break
                end
            end
            return s
        end

        local function is_separator(char)
            return not char or char:match("[%s%[%]{}()<>'\"`]")
        end

        local function should_continue(line)
            local last_char = line:sub(-1)
            return last_char == "." or last_char == ":"
        end

        local function is_url(str)
            if type(str) ~= "string" then return false end
            str = str:lower()
            return str:match("^https?://") or str:match("^ftp://")
        end

        local function highlight_line(bufnr, row, start_col, end_col)
            bufnr = bufnr or vim.api.nvim_get_current_buf()
            vim.api.nvim_buf_clear_namespace(bufnr, ns_id, 0, -1)
            vim.api.nvim_buf_add_highlight(bufnr, ns_id, "Visual", row, start_col or 0, end_col or -1)
            vim.defer_fn(function() vim.api.nvim_buf_clear_namespace(bufnr, ns_id, 0, -1) end, 500)
        end

        local function resolve_path(filepath)
            if not filepath or filepath == "" then return nil end
            local candidates = {}
            local bufname = vim.api.nvim_buf_get_name(0)
            if bufname and bufname ~= "" then
                local bufdir = vim.fn.fnamemodify(bufname, ":p:h")
                candidates[#candidates + 1] = vim.fs.joinpath(bufdir, filepath)
            end
            candidates[#candidates + 1] = vim.fn.fnamemodify(filepath, ":p")
            candidates[#candidates + 1] = filepath
            for _, path in ipairs(candidates) do
                if path and path ~= "" and (vim.uv.fs_stat(path) or vim.fn.filereadable(path) == 1) then
                    return path
                end
            end
            return nil
        end

        local function get_target_at(pos)
            local winid = pos and pos.winid or vim.api.nvim_get_current_win()
            if not vim.api.nvim_win_is_valid(winid) then return nil end
            local buf = vim.api.nvim_win_get_buf(winid)
            if not vim.api.nvim_buf_is_valid(buf) then return nil end

            local total_lines = vim.api.nvim_buf_line_count(buf)
            local row, col
            if pos and pos.row and pos.col then
                row = math.max(pos.row, 0)
                col = math.max(pos.col, 0)
            else
                local cursor = vim.api.nvim_win_get_cursor(winid)
                row = (cursor[1] or 1) - 1
                col = (cursor[2] or 0)
            end

            local result = ""
            local start_row, start_col = row, col
            local end_row, end_col = row, col

            -- walk left
            do
                local cur_row = row
                local cur_col = col
                while cur_row >= 0 do
                    local line = vim.api.nvim_buf_get_lines(buf, cur_row, cur_row + 1, false)[1] or ""
                    while cur_col >= 0 do
                        local c = line:sub(cur_col + 1, cur_col + 1)
                        if is_separator(c) then break end
                        result = c .. result
                        start_row = cur_row
                        start_col = cur_col
                        cur_col = cur_col - 1
                    end
                    if cur_col >= 0 then break end
                    cur_row = cur_row - 1
                    if cur_row >= 0 then
                        local prev_line = vim.api.nvim_buf_get_lines(buf, cur_row, cur_row + 1, false)[1] or ""
                        if prev_line:match("^%s*$") or not should_continue(prev_line) then break end
                        cur_col = #prev_line - 1
                    end
                end
            end

            -- walk right
            do
                local cur_row = row
                local cur_col = col + 1
                while cur_row < total_lines do
                    local line = vim.api.nvim_buf_get_lines(buf, cur_row, cur_row + 1, false)[1] or ""
                    while cur_col < #line do
                        local c = line:sub(cur_col + 1, cur_col + 1)
                        if is_separator(c) then break end
                        result = result .. c
                        end_row = cur_row
                        end_col = cur_col + 1
                        cur_col = cur_col + 1
                    end
                    if cur_col < #line then break end
                    cur_row = cur_row + 1
                    cur_col = 0
                    if cur_row < total_lines then
                        local next_line = vim.api.nvim_buf_get_lines(buf, cur_row, cur_row + 1, false)[1] or ""
                        if next_line:match("^%s*$") or not should_continue(vim.api.nvim_buf_get_lines(buf, cur_row - 1, cur_row, false)[1] or "") then
                            break
                        end
                    end
                end
            end

            result = vim.trim(strip_wrapping_chars(result or ""))
            if result == "" then return nil end

            local filepath, lineno, colno = string.match(result, "([^:]+):(%d+):(%d+)")
            if not filepath then
                filepath, lineno = string.match(result, "([^:]+):(%d+)")
                colno = 1
            end
            if not filepath then
                filepath = result
                lineno = 1
                colno = 1
            end

            local target = {
                raw = result,
                filepath = filepath,
                lineno = tonumber(lineno) or 1,
                colno = tonumber(colno) or 1,
                bufnr = buf,
                start_row = start_row,
                start_col = start_col,
                end_row = end_row,
                end_col = end_col,
            }

            if is_url(filepath) then
                target.type = "url"
                return target
            end

            target.type = "file"
            target.resolved_path = resolve_path(filepath)
            return target
        end

        function hodur.has_target_under_cursor(pos)
            local target = get_target_at(pos)
            if not target then return false end
            if target.type == "url" then return true end
            return target.resolved_path ~= nil
        end

        function hodur.open_under_cursor(opts)
            opts = opts or {}
            local pos
            if opts.position then
                pos = {
                    winid = opts.position.winid or opts.position.win or opts.position.winnr,
                    row = opts.position.row,
                    col = opts.position.col,
                }
            elseif opts.use_mouse and vim.fn.getmousepos then
                local mp = vim.fn.getmousepos()
                if mp and mp.winid and mp.winid ~= 0 and vim.api.nvim_win_is_valid(mp.winid) then
                    pos = { winid = mp.winid, row = math.max((mp.line or 1) - 1, 0), col = math.max((mp.column or 1) - 1, 0) }
                end
            end

            local target = get_target_at(pos)
            if not target then
                vim.notify("No file or URL under cursor", vim.log.levels.WARN, { title = notify_title })
                return
            end

            if target.type == "url" then
                vim.fn.setreg("+", target.filepath)
                vim.notify("URL copied to clipboard: " .. target.filepath, vim.log.levels.INFO, { title = notify_title })
                highlight_line(target.bufnr, target.start_row, target.start_col, target.end_col)
                return
            end

            if not target.resolved_path then
                vim.notify("File not found: " .. target.filepath, vim.log.levels.WARN, { title = notify_title })
                return
            end

            vim.cmd("tab drop " .. vim.fn.fnameescape(target.resolved_path))
            vim.api.nvim_win_set_cursor(0, { target.lineno, target.colno - 1 })
            highlight_line(target.bufnr, target.lineno - 1, 0, -1)
        end
    end,
    keys = {
        {
            "<leader>go",
            function() require("hodur").open_under_cursor() end,
            desc = "Open file or URL under cursor",
        },
        {
            "<M-LeftMouse>",
            function() require("hodur").open_under_cursor() end,
            mode = "n",
            desc = "Open file or URL under cursor (mouse)",
        },
    },
}
