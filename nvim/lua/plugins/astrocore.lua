local function goto_pair_edge(direction)
    local orig = vim.api.nvim_win_get_cursor(0)
    local view = vim.fn.winsaveview()

    local pairs = {
        { "{", "}" },
        { "(", ")" },
        { "[", "]" },
        { "<", ">" },
        { '"', '"' },
        { "'", "'" },
    }

    local function within(start_pos, end_pos)
        local s_line, s_col = start_pos[1], start_pos[2] - 1
        local e_line, e_col = end_pos[1], end_pos[2] - 1
        local line, col = orig[1], orig[2]

        if line < s_line or line > e_line then
            return false
        end
        if line == s_line and col < s_col then
            return false
        end
        if line == e_line and col > e_col then
            return false
        end
        return true
    end

    local best = nil

    for _, pair in ipairs(pairs) do
        vim.fn.winrestview(view)

        local start_pat = vim.pesc(pair[1])
        local end_pat = vim.pesc(pair[2])

        local start_pos = vim.fn.searchpairpos(start_pat, "", end_pat, "bnW")
        if start_pos[1] > 0 then
            vim.fn.cursor(start_pos)
            local end_pos = vim.fn.searchpairpos(start_pat, "", end_pat, "nW")

            if end_pos[1] > 0 and within(start_pos, end_pos) then
                local span = end_pos[1] - start_pos[1]
                if not best or span < best.span then
                    best = {
                        start_pos = start_pos,
                        end_pos = end_pos,
                        span = span,
                    }
                end
            end
        end
    end

    vim.fn.winrestview(view)

    if not best then
        return
    end

    local target = direction == "up" and best.start_pos or best.end_pos
    vim.api.nvim_win_set_cursor(0, { target[1], math.max(target[2] - 1, 0) })
end

local function sanitize_search_text(text)
    text = text or ""
    text = text:gsub("\n", " "):gsub("%s+", " ")
    return vim.trim(text)
end
local function path_segments(path)
    local normalized = vim.fn.fnamemodify(path or "", ":p")
    local segments = {}
    for part in normalized:gmatch("[^/]+") do
        segments[#segments + 1] = part
    end
    return segments
end

local function path_distance(from_path, to_path)
    if not from_path or from_path == "" or not to_path or to_path == "" then
        return math.huge
    end

    local from_segments = path_segments(from_path)
    local to_segments = path_segments(to_path)

    local i = 1
    while i <= #from_segments and i <= #to_segments and from_segments[i] == to_segments[i] do
        i = i + 1
    end

    local remaining_from = #from_segments - (i - 1)
    local remaining_to = #to_segments - (i - 1)
    return remaining_from + remaining_to
end

local function make_path_proximity_sorter()
    local sorters = require("telescope.sorters")
    local base_sorter = sorters.get_generic_fuzzy_sorter({})
    local current_path = vim.fn.expand("%:p")

    return sorters.Sorter:new({
        scoring_function = function(_, prompt, entry)
            local base_score = base_sorter:score(prompt, entry)
            if base_score == -1 then
                return -1
            end
            local path = entry.path or entry.filename or entry.value or entry.text or entry[1]
            local distance = path_distance(current_path, path)
            if distance == math.huge then
                return base_score
            end
            -- Push farther paths down the list; keep fuzzy relevance intact.
            return base_score + (distance * 1000)
        end,
        highlighter = base_sorter.highlighter,
    })
end

--- Read extra search source dirs from {root}/.nvim/search.json.
--- Returns a flat list of absolute paths that exist on disk.
local function load_extra_search_sources(root)
    local path = root .. "/.nvim/search.json"
    local f = io.open(path, "r")
    if not f then
        return {}
    end
    local raw = f:read("*a")
    f:close()
    local ok, data = pcall(vim.json.decode, raw)
    if not ok or type(data) ~= "table" or type(data.sources) ~= "table" then
        return {}
    end
    local paths = {}
    for _, src in ipairs(data.sources) do
        if type(src) == "string" then
            local expanded = vim.fn.expand(src)
            if vim.fn.isdirectory(expanded) == 1 or vim.fn.filereadable(expanded) == 1 then
                paths[#paths + 1] = expanded
            end
        end
    end
    return paths
end

local function live_grep_with_defaults(text)
    local opts = {}
    local cleaned = sanitize_search_text(text)
    if cleaned ~= "" then
        opts.default_text = cleaned
    end

    opts.vimgrep_arguments = {
        "rg",
        "--color=never",
        "--no-heading",
        "--with-filename",
        "--line-number",
        "--column",
        "--fixed-strings",
        "--ignore-case",
        "--follow",
        "--hidden",
        "--no-ignore-vcs", -- include gitignored symlinked modules like default_modules
        "--glob",
        "!{.git,node_modules,target,build,dist}",
    }

    -- Use project root if available, otherwise current directory
    local project_root = vim.fn.finddir(".git/..", vim.fn.expand("%:p:h") .. ";")
    if project_root == "" then
        project_root = "."
    end
    opts.search_dirs = { project_root }
    vim.list_extend(opts.search_dirs, load_extra_search_sources(project_root))
    opts.sorter = make_path_proximity_sorter()

    require("telescope.builtin").live_grep(opts)
end

local lazygit_term

local function open_lazygit()
    if vim.fn.executable("lazygit") ~= 1 then
        vim.notify("lazygit not found in PATH", vim.log.levels.WARN)
        return
    end

    local ok, toggleterm = pcall(require, "toggleterm.terminal")
    if ok then
        local Terminal = toggleterm.Terminal
        if not lazygit_term then
            lazygit_term = Terminal:new({ cmd = "lazygit", hidden = true, direction = "float" })
        end
        lazygit_term:toggle()
        return
    end

    vim.cmd("botright split term://lazygit")
    vim.cmd.startinsert()
end

local function is_dap_active()
    local ok, dap = pcall(require, "dap")
    if not ok then
        return false
    end
    return dap.session() ~= nil
end

local overlay_filetypes = {
    dapui_scopes = true,
    dapui_stacks = true,
    dapui_breakpoints = true,
    dapui_watches = true,
    ["dap-repl"] = true,
    dapui_console = true,
    ["dap-float"] = true,
    TelescopePrompt = true,
    lazy = true,
    mason = true,
    DressingInput = true,
}

local function is_overlay_buffer(bufnr)
    local ft = vim.bo[bufnr].filetype
    if overlay_filetypes[ft] or ft:match("^dapui_") then
        return true
    end

    local bt = vim.bo[bufnr].buftype
    if bt == "nofile" or bt == "prompt" then
        return true
    end

    return false
end

local function pick_alt_buffer(exclude)
    local alt = vim.fn.bufnr("#")
    if alt > 0 and alt ~= exclude and vim.api.nvim_buf_is_valid(alt) then
        local ft = vim.bo[alt].filetype
        if ft ~= "NvimTree" and not is_overlay_buffer(alt) then
            return alt
        end
    end

    for _, info in ipairs(vim.fn.getbufinfo({ buflisted = 1 })) do
        local buf = info.bufnr
        if buf ~= exclude and vim.api.nvim_buf_is_valid(buf) then
            local ft = vim.bo[buf].filetype
            if ft ~= "NvimTree" and not is_overlay_buffer(buf) then
                return buf
            end
        end
    end
end

local function close_file_switch_buffer()
    local cur = vim.api.nvim_get_current_buf()
    local target = pick_alt_buffer(cur)
    if not target then
        pcall(vim.cmd, "qa")
        return
    end

    local ok_switch = pcall(vim.cmd, ("buffer %d"):format(target))
    if not ok_switch then
        pcall(vim.cmd, "qa")
        return
    end

    local ok_del, err = pcall(vim.api.nvim_buf_delete, cur, { force = false })
    if not ok_del and err and not err:lower():find("existing swap") then
        -- If normal delete failed (e.g., unsaved), fall back to a forced delete.
        pcall(vim.api.nvim_buf_delete, cur, { force = true })
    end
end

local neotree_disabled = true
local function keep_nvim_tree_open(bufnr)
    if not vim.api.nvim_buf_is_valid(bufnr) then
        return
    end
    if vim.v.exiting ~= vim.NIL and vim.v.exiting ~= 0 then
        return
    end
    local ft = vim.bo[bufnr].filetype
    if ft == "NvimTree" then
        return
    end
    if is_overlay_buffer(bufnr) or is_dap_active() then
        return
    end
    local cfg = vim.api.nvim_win_get_config(0)
    if cfg.relative and cfg.relative ~= "" then
        return
    end

    local ok, api = pcall(require, "nvim-tree.api")
    if not ok then
        return
    end

    if api.tree.is_visible() then
        api.tree.find_file({ buf = bufnr, open = false, focus = false })
        return
    end

    api.tree.open({ focus = false })
    api.tree.find_file({ buf = bufnr, open = false, focus = false })
end

local function goto_bracket(direction)
    local pattern = "[(){}\\[\\]<>]"
    local flags = direction == "next" and "Wn" or "bWn"
    local pos = vim.fn.searchpos(pattern, flags)
    if pos[1] > 0 and pos[2] > 0 then
        vim.api.nvim_win_set_cursor(0, { pos[1], pos[2] - 1 })
    end
end

local function open_context_menu()
    local ok_menu, context_menu = pcall(require, "context-menu")
    if ok_menu and context_menu and context_menu.show_menu then
        context_menu.show_menu()
        return
    end

    local ok_extended, actions = pcall(require, "code_actions")
    if ok_extended then
        actions.show()
        return
    end

    if vim.lsp.buf.code_action then
        vim.lsp.buf.code_action()
    end
end

local function last_message()
    local ok, res
    if vim.api.nvim_exec2 then
        ok, res = pcall(vim.api.nvim_exec2, "messages", { output = true })
    else
        ok, res = pcall(vim.api.nvim_exec, "messages", true)
    end
    if not ok then
        return nil
    end

    local output = res.output or res
    if not output then
        return nil
    end

    local lines = vim.split(output, "\n")
    for i = #lines, 1, -1 do
        local line = vim.trim(lines[i])
        if line ~= "" then
            return line
        end
    end
end

local function history_action(action, opts)
    opts = opts or {}
    local use_messages = opts.use_last_message ~= false

    local prev_msg = use_messages and last_message() or nil
    local before_seq = vim.fn.undotree().seq_cur or 0
    local ok, err = pcall(action)
    local after_seq = vim.fn.undotree().seq_cur or 0

    local no_change = after_seq == before_seq
    if ok and no_change and opts.skip_notify_if_noop then
        return
    end

    if not ok or no_change then
        local msg
        if not ok then
            msg = err
        elseif use_messages then
            msg = last_message()
            if not msg or msg == prev_msg then
                msg = opts.fallback
            end
        else
            msg = opts.fallback
        end
        local level = ok and vim.log.levels.INFO or vim.log.levels.WARN
        vim.notify(msg, level, { title = opts.title })
    end
end

local function insert_history_action(key, opts)
    opts = opts or {}
    local before_seq = vim.fn.undotree().seq_cur or 0
    local keys = vim.api.nvim_replace_termcodes("<C-o>" .. key, true, false, true)
    vim.api.nvim_feedkeys(keys, "n", true)
    vim.schedule(function()
        local after_seq = vim.fn.undotree().seq_cur or 0
        if after_seq == before_seq then
            vim.notify(opts.fallback, vim.log.levels.INFO, { title = opts.title })
        end
    end)
end

local function undo_with_notify(opts)
    if opts and opts.reenter_insert then
        insert_history_action("u", {
            fallback = "Already at oldest change",
            title = "Undo",
        })
        return
    end

    history_action(vim.cmd.undo, {
        fallback = "Already at oldest change",
        title = "Undo",
        use_last_message = false,
        skip_notify_if_noop = true,
    })
end

local function redo_with_notify(opts)
    if opts and opts.reenter_insert then
        insert_history_action("<C-r>", {
            fallback = "Already at newest change",
            title = "Redo",
        })
        return
    end

    history_action(vim.cmd.redo, {
        fallback = "Already at newest change",
        title = "Redo",
        use_last_message = false,
        skip_notify_if_noop = true,
    })
end

return {
    "AstroNvim/astrocore",
    opts = {
        mappings = {
            x = {
                ["<BS>"] = {
                    [["_d]],
                    desc = "Delete selection",
                    silent = true,
                    remap = false,
                },
                ["<A-j>"] = {
                    function()
                        goto_pair_edge("down")
                    end,
                    desc = "Go to end of surrounding pair",
                    silent = true,
                    remap = false,
                },
                ["<A-k>"] = {
                    function()
                        goto_pair_edge("up")
                    end,
                    desc = "Go to start of surrounding pair",
                    silent = true,
                    remap = false,
                },
                ["<C-j>"] = {
                    ":<C-u>silent! keepjumps keepmarks '<,'>m '>+1 | silent! normal! gv=gv<CR>",
                    desc = "Move selection down",
                    silent = true,
                },
                ["<C-k>"] = {
                    ":<C-u>silent! keepjumps keepmarks '<,'>m '<-2 | silent! normal! gv=gv<CR>",
                    desc = "Move selection up",
                    silent = true,
                },
                ["<C-u>"] = {
                    ":<C-u>ChangeNotation<CR>",
                    desc = "Change float notation",
                    silent = true,
                },
                ["<Tab>"] = {
                    ">gv",
                    desc = "Indent selection",
                    silent = true,
                },
                ["<S-Tab>"] = {
                    "<gv",
                    desc = "Outdent selection",
                    silent = true,
                },
                ["<C-.>"] = {
                    function()
                        open_context_menu()
                    end,
                    desc = "Context menu / code actions",
                    silent = true,
                    remap = false,
                },
                ["<C-x>"] = {
                    '<cmd>silent! normal! "+d<CR><Esc>',
                    desc = "Cut selection",
                    silent = true,
                    remap = false,
                },
                ["<C-z>"] = {
                    function()
                        undo_with_notify()
                    end,
                    desc = "Undo",
                    silent = true,
                    remap = false,
                },
                ["<C-n>"] = {
                    "gc",
                    desc = "Comment/uncomment selection",
                },
                ["<C-_>"] = {
                    "<Plug>(comment_toggle_linewise_visual)",
                    desc = "Comment/uncomment selection",
                },
                ["<C-/>"] = {
                    "<Plug>(comment_toggle_linewise_visual)",
                    desc = "Comment/uncomment selection",
                },
                ["<C-f>"] = {
                    function()
                        vim.cmd('noau normal! "vy')
                        local text = sanitize_search_text(vim.fn.getreg("v"))
                        require("telescope.builtin").current_buffer_fuzzy_find({
                            default_text = text,
                            case_mode = "ignore_case",
                        })
                    end,
                    desc = "Fuzzy search in buffer",
                },
                ["<S-f>"] = {
                    function()
                        vim.cmd('noau normal! "vy')
                        live_grep_with_defaults(vim.fn.getreg("v"))
                    end,
                    desc = "Search project",
                },
            },
            n = {
                ["<C-u>"] = {
                    "<cmd>ChangeNotation<CR>",
                    desc = "Change float notation",
                    silent = true,
                },
                ["<C-j>"] = {
                    ":m .+1<CR>==",
                    desc = "Move line down",
                    silent = true,
                },
                ["<C-k>"] = {
                    ":m .-2<CR>==",
                    desc = "Move line up",
                    silent = true,
                },
                ["H"] = {
                    function()
                        goto_bracket("prev")
                    end,
                    desc = "Jump to previous bracket on line",
                    silent = true,
                },
                ["L"] = {
                    function()
                        goto_bracket("next")
                    end,
                    desc = "Jump to next bracket on line",
                    silent = true,
                },
                ["<C-S-l>"] = {
                    function()
                        open_lazygit()
                    end,
                    desc = "Open lazygit",
                    silent = true,
                    remap = false,
                },
                ["<C-.>"] = {
                    function()
                        open_context_menu()
                    end,
                    desc = "Context menu / code actions",
                    silent = true,
                    remap = false,
                },
                ["<C-a>"] = {
                    "<cmd>silent! normal! ggVG<CR>",
                    desc = "Select entire buffer",
                    silent = true,
                    remap = false,
                },
                ["<A-j>"] = {
                    function()
                        goto_pair_edge("down")
                    end,
                    desc = "Go to end of surrounding pair",
                    silent = true,
                    remap = false,
                },
                ["<A-k>"] = {
                    function()
                        goto_pair_edge("up")
                    end,
                    desc = "Go to start of surrounding pair",
                    silent = true,
                    remap = false,
                },
                ["<C-f>"] = {
                    function()
                        require("telescope.builtin").current_buffer_fuzzy_find()
                    end,
                    desc = "Fuzzy search in buffer",
                },
                ["<S-f>"] = {
                    function()
                        live_grep_with_defaults()
                    end,
                    desc = "Search project",
                },
                ["<Tab>"] = {
                    ">>",
                    desc = "Indent line",
                    silent = true,
                },
                ["<S-Tab>"] = {
                    "<<",
                    desc = "Outdent line",
                    silent = true,
                },
                ["<C-y>"] = {
                    function()
                        redo_with_notify()
                    end,
                    desc = "Redo",
                    silent = true,
                    remap = false,
                },
                ["<C-v>"] = nil,
                ["<C-z>"] = {
                    function()
                        undo_with_notify()
                    end,
                    desc = "Undo",
                    silent = true,
                    remap = false,
                },
                ["<C-b>"] = {
                    function()
                        require("dap").toggle_breakpoint()
                    end,
                    desc = "Toggle breakpoint",
                    silent = true,
                    remap = false,
                },
                ["<C-d>"] = {
                    function()
                        require("dap").continue()
                    end,
                    desc = "Start/continue debug session",
                    silent = true,
                    remap = false,
                },
                ["<C-q>"] = {
                    function()
                        close_file_switch_buffer()
                    end,
                    desc = "Close file and jump to last buffer",
                    silent = true,
                    remap = false,
                },
                ["<C-_>"] = nil,
                ["<C-/>"] = nil,
            },
            i = {
                ["<C-a>"] = {
                    "<Esc><cmd>silent! normal! ggVG<CR>",
                    desc = "Select entire buffer",
                    silent = true,
                    remap = false,
                },
                ["<C-j>"] = {
                    "<Esc>:m .+1<CR>==gi",
                    desc = "Move line down",
                    silent = true,
                },
                ["<C-k>"] = {
                    "<Esc>:m .-2<CR>==gi",
                    desc = "Move line up",
                    silent = true,
                },
                ["<C-x>"] = {
                    '<C-o>"+diw',
                    desc = "Cut word to clipboard",
                    silent = true,
                    remap = false,
                },
                ["<C-/>"] = nil,
                ["<C-_>"] = nil,
                ["<C-z>"] = {
                    function()
                        undo_with_notify({ reenter_insert = true })
                    end,
                    desc = "Undo",
                    silent = true,
                    remap = false,
                },
                ["<C-y>"] = {
                    function()
                        redo_with_notify({ reenter_insert = true })
                    end,
                    desc = "Redo",
                    silent = true,
                    remap = false,
                },
            },
        },
        rooter = {
            detector = {
                "lsp",
                {
                    ".git",
                    "_darcs",
                    ".hg",
                    ".bzr",
                    ".svn",
                },
                {
                    "lua",
                    "MakeFile",
                    "package.json",
                },
            },
            ignore = {
                servers = {},
                dirs = {},
            },
            autochdir = false,
            scope = "global",
            notify = false,
        },
        autocmds = {
            fixcarriagereturns = {
                {
                    event = "BufReadPost",
                    pattern = "*",
                    desc = "Convert stray carriage returns (^M) into newline characters",
                    callback = function(args)
                        local buf = args.buf
                        if not vim.api.nvim_buf_is_valid(buf) then
                            return
                        end
                        if vim.bo[buf].buftype ~= "" or not vim.bo[buf].modifiable then
                            return
                        end

                        local has_cr = vim.api.nvim_buf_call(buf, function()
                            return vim.fn.search([[\r]], "nw") ~= 0
                        end)
                        if not has_cr then
                            return
                        end

                        vim.api.nvim_buf_call(buf, function()
                            local view = vim.fn.winsaveview()
                            vim.cmd([[silent keeppatterns %s/\r//ge]])
                            vim.fn.winrestview(view)
                        end)

                        if vim.bo[buf].fileformat ~= vim.o.fileformat then
                            vim.bo[buf].fileformat = vim.o.fileformat
                        end
                    end,
                },
            },
            closemissingfilebuffers = {
                {
                    event = { "BufReadPost", "BufNewFile" },
                    pattern = "*",
                    desc = "Track whether a file existed when the buffer was opened",
                    callback = function(args)
                        local name = vim.api.nvim_buf_get_name(args.buf)
                        if name == "" then
                            return
                        end
                        vim.b[args.buf]._file_existed_on_load = vim.uv.fs_stat(name) ~= nil
                    end,
                },
                {
                    event = { "BufEnter", "FocusGained", "FileChangedShellPost" },
                    pattern = "*",
                    desc = "Close buffers for files that were deleted on disk",
                    callback = function(args)
                        local buf = args.buf
                        if not vim.api.nvim_buf_is_valid(buf) then
                            return
                        end
                        if vim.bo[buf].buftype ~= "" then
                            return
                        end
                        if vim.bo[buf].modified then
                            return
                        end
                        if not vim.b[buf]._file_existed_on_load then
                            return
                        end

                        local name = vim.api.nvim_buf_get_name(buf)
                        if name == "" or vim.uv.fs_stat(name) then
                            return
                        end

                        vim.schedule(function()
                            if vim.api.nvim_buf_is_valid(buf) then
                                vim.api.nvim_buf_delete(buf, { force = true })
                            end
                        end)
                    end,
                },
            },
            autoshowneotree = {
                {
                    event = "BufEnter",
                    pattern = "*",
                    desc = "Keep neo-tree visible when entering a file buffer",
                    group = "autoshowneotree",
                    callback = function(args)
                        local ft = vim.bo[args.buf].filetype
                        if ft == "neo-tree" then
                            return
                        end
                        if is_overlay_buffer(args.buf) or is_dap_active() then
                            return
                        end
                        local cfg = vim.api.nvim_win_get_config(0)
                        if cfg.relative and cfg.relative ~= "" then
                            return
                        end
                        pcall(vim.cmd, "Neotree show left")
                    end,
                },
            },
            autoshownvimtree = {
                {
                    event = "BufEnter",
                    pattern = "*",
                    desc = "Keep nvim-tree visible when entering a file buffer",
                    group = "autoshownvimtree",
                    callback = function(args)
                        keep_nvim_tree_open(args.buf)
                    end,
                },
            },
        },
    },
}
