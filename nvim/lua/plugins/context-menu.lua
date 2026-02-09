return {
    {
        "anthoeknee/context-menu.nvim",
        event = "VeryLazy",
        config = function()
            local ok, context_menu = pcall(require, "context-menu")
            if not ok then
                return
            end

            local is_list = vim.islist or vim.tbl_islist
            local normal_fg = vim.api.nvim_get_hl(0, { name = "Normal" }).fg or "#ebdbb2"
            local menu_bg = "#312E2C"
            local request_timeout = 1500
            vim.api.nvim_set_hl(0, "ContextMenuNormal", { fg = normal_fg, bg = menu_bg })

            local function active_clients(bufnr, method)
                return vim.lsp.get_clients({ bufnr = bufnr, method = method })
            end

            local function request_all_clients(method, make_params, bufnr)
                local results = {}

                local clients = active_clients(bufnr, method)
                if not clients or #clients == 0 then
                    return results
                end

                local remaining = #clients
                local done = false

                for _, client in ipairs(clients) do
                    local ok_param, params = pcall(make_params, client.offset_encoding)
                    if not ok_param then
                        remaining = remaining - 1
                        if remaining == 0 then done = true end
                    else
                        client:request(method, params, function(err, res)
                            if not err and res then
                                table.insert(results, { client = client, result = res })
                            end
                            remaining = remaining - 1
                            if remaining == 0 then
                                done = true
                            end
                        end, bufnr)
                    end
                end

                if not done then
                    vim.wait(request_timeout, function() return done end, 10, false)
                end

                return results
            end

            context_menu.setup({
                enable_keymaps = false,
                ui = {
                    border = "none",
                    width = 48,
                    icons = {
                        enabled = true,
                        separator = "─",
                        submenu = "▸",
                    },
                    highlights = {
                        normal = "ContextMenuNormal",
                        selected = "PmenuSel",
                        border = "ContextMenuNormal",
                    },
                },
                modules = {
                    text_edit = { enabled = false },
                    lsp = { enabled = false },
                    nvim_tree = { enabled = false },
                },
            })

            local ui_ok, ui = pcall(require, "context-menu.ui")
            local config_mod = require("context-menu.config")
            if ui_ok and ui and ui.create_menu then
                local original_create = ui.create_menu
                ui.create_menu = function(items, ctx, on_select)
                    local icons_enabled = (config_mod.get("ui") or {}).icons and config_mod.get("ui").icons.enabled
                    local function display_width(str)
                        return vim.fn.strdisplaywidth(str or "")
                    end
                    local max_width = 0
                    for _, item in ipairs(items or {}) do
                        if not item.separator then
                            local w = display_width(item.name or "") + 6 -- base padding
                            if icons_enabled then
                                w = w + 4
                            end
                            if item.shortcut then
                                w = w + display_width(item.shortcut) + 2
                            end
                            if item.submenu then
                                w = w + 2
                            end
                            if w > max_width then
                                max_width = w
                            end
                        end
                    end
                    local ui_opts = config_mod.options.ui or {}
                    ui_opts.width = math.max(32, math.min(max_width, 96))
                    config_mod.options.ui = ui_opts

                    local menu = original_create(items, ctx, on_select)
                    if menu and menu.win and vim.api.nvim_win_is_valid(menu.win) then
                        pcall(vim.api.nvim_set_option_value, "winhighlight", "Normal:ContextMenuNormal,NormalFloat:ContextMenuNormal,FloatBorder:ContextMenuNormal", { scope = "local", win = menu.win })
                        pcall(vim.api.nvim_set_option_value, "cursorline", true, { scope = "local", win = menu.win })
                    end
                    return menu
                end
            end

            local function has_definition(ctx)
                local responses = request_all_clients("textDocument/definition", function(encoding)
                    return vim.lsp.util.make_position_params(nil, encoding)
                end, ctx.bufnr)
                for _, entry in ipairs(responses) do
                    local result = entry.result
                    if result and (not is_list(result) or #result > 0) then
                        return true
                    end
                end
                return false
            end

            local function has_references(ctx)
                local responses = request_all_clients("textDocument/references", function(encoding)
                    return vim.lsp.util.make_position_params(nil, encoding)
                end, ctx.bufnr)
                for _, entry in ipairs(responses) do
                    local result = entry.result
                    if result and is_list(result) and #result > 0 then
                        return true
                    end
                end
                return false
            end

            local function apply_code_action(entry)
                local action = entry.action
                local client = entry.client
                if action.edit then
                    vim.lsp.util.apply_workspace_edit(action.edit, client.offset_encoding)
                end
                local command = action.command or action
                if command and command.command then
                    client:request("workspace/executeCommand", command, function(err)
                        if err then
                            vim.notify(("Code action error: %s"):format(err.message or err), vim.log.levels.ERROR)
                        end
                    end, entry.bufnr)
                end
            end

            local function gather_code_actions(ctx)
                local out = {}
                local lnum = (ctx.cursor and ctx.cursor[1]) and (ctx.cursor[1] - 1) or nil
                local responses = request_all_clients("textDocument/codeAction", function(encoding)
                    local params = vim.lsp.util.make_range_params(nil, encoding)
                    params.context = {
                        diagnostics = lnum and vim.diagnostic.get(ctx.bufnr, { lnum = lnum }) or vim.diagnostic.get(ctx.bufnr),
                        only = nil,
                        triggerKind = 1,
                    }
                    return params
                end, ctx.bufnr)
                for _, entry in ipairs(responses) do
                    local actions = entry.result
                    if actions and not vim.tbl_isempty(actions) then
                        for _, action in ipairs(actions) do
                            table.insert(out, {
                                action = action,
                                client = entry.client,
                                bufnr = ctx.bufnr,
                            })
                        end
                    end
                end
                return out
            end

            local function open_builtin_code_actions()
                local ok_extended, actions = pcall(require, "code_actions")
                if ok_extended then
                    actions.show()
                    return
                end
                if vim.lsp.buf.code_action then
                    vim.lsp.buf.code_action()
                end
            end

            local function hodur_position_from_ctx(ctx)
                if not ctx or not ctx.cursor then
                    return nil
                end
                return {
                    winid = ctx.winnr,
                    row = math.max((ctx.cursor[1] or 1) - 1, 0),
                    col = math.max(ctx.cursor[2] or 0, 0),
                }
            end

            local function add_hodur_item(ctx)
                local ok_hodur, hodur = pcall(require, "hodur")
                if not ok_hodur or not hodur or not hodur.has_target_under_cursor then
                    return
                end
                local pos = hodur_position_from_ctx(ctx)
                local ok_target, has_target = pcall(hodur.has_target_under_cursor, pos)
                if not ok_target or not has_target then
                    return
                end
                context_menu.add_item({
                    name = "Open Path Under Cursor",
                    icon = "󰷊",
                    action = function()
                        hodur.open_under_cursor({ position = pos })
                    end,
                    order = 5,
                }, "custom-nav")
            end

            local function add_ninety_nine_item(ctx)
                local ok_99, ninety_nine = pcall(require, "99")
                if not ok_99 or not ninety_nine or not ninety_nine.visual_prompt then
                    return
                end
                context_menu.add_item({
                    name = "99 on Line",
                    icon = "󰧮",
                    action = function()
                        local win = ctx and ctx.winnr or vim.api.nvim_get_current_win()
                        if not win or not vim.api.nvim_win_is_valid(win) then
                            return
                        end
                        vim.api.nvim_set_current_win(win)
                        local cursor = ctx and ctx.cursor or vim.api.nvim_win_get_cursor(win)
                        local line = (cursor and cursor[1]) or vim.api.nvim_win_get_cursor(win)[1]
                        vim.api.nvim_win_set_cursor(win, { line, 0 })
                        vim.cmd("normal! V")
                        ninety_nine.visual_prompt()
                    end,
                    order = 15,
                }, "custom-actions")
            end

            local function refresh_items()
                context_menu.remove_module("custom-nav")
                context_menu.remove_module("custom-actions")
                context_menu.remove_module("custom-inspect")
                context_menu.remove_module("custom-git")

                local ctx = require("context-menu.context").get_context()

                add_hodur_item(ctx)
                add_ninety_nine_item(ctx)

                if has_definition(ctx) then
                    context_menu.add_item({
                        name = "Go to Definition",
                        icon = "󰁆",
                        action = function()
                            vim.lsp.buf.definition()
                        end,
                        order = 10,
                    }, "custom-nav")
                end

                if has_references(ctx) then
                    context_menu.add_item({
                        name = "Find Usages",
                        icon = "󰈙",
                        action = function()
                            local ok_t, telescope = pcall(require, "telescope.builtin")
                            if ok_t then
                                telescope.lsp_references({ include_declaration = false, show_line = false })
                            else
                                vim.lsp.buf.references({ includeDeclaration = false })
                            end
                        end,
                        order = 11,
                    }, "custom-nav")
                end

                local ok_actions, actions = pcall(gather_code_actions, ctx)
                if ok_actions and actions and #actions > 0 then
                    for idx, entry in ipairs(actions) do
                        local title = entry.action.title or ("Code Action " .. idx)
                        context_menu.add_item({
                            name = title,
                            icon = "",
                            action = function()
                                apply_code_action(entry)
                            end,
                            order = 20 + idx,
                        }, "custom-actions")
                    end
                end

                local function add_git_items()
                    local ok_gs, gitsigns = pcall(require, "gitsigns")
                    if not ok_gs or not ctx.git or not ctx.git.is_repo then
                        return
                    end
                    local bufnr = ctx.bufnr
                    local lnum = (ctx.cursor and ctx.cursor[1]) or vim.api.nvim_win_get_cursor(0)[1]

                    local function has_hunk_here()
                        local placed = vim.fn.sign_getplaced(bufnr, { group = "gitsigns_vimfn_signs", lnum = lnum })
                        if placed and placed[1] and placed[1].signs and #placed[1].signs > 0 then
                            return true
                        end
                        placed = vim.fn.sign_getplaced(bufnr, { group = "gitsigns_signs_", lnum = lnum })
                        if placed and placed[1] and placed[1].signs and #placed[1].signs > 0 then
                            return true
                        end
                        local ok_hunks, hunks = pcall(gitsigns.get_hunks, bufnr)
                        if ok_hunks and hunks then
                            for _, h in ipairs(hunks) do
                                local start = h.start or (h.added and h.added.start) or h.lnum
                                local count = h.count or (h.added and h.added.count) or h.lines and #h.lines or 0
                                if start and count and lnum >= start and lnum <= start + count then
                                    return true
                                end
                            end
                        end
                        return false
                    end

                    local function reset_hunk()
                        if gitsigns.reset_hunk then
                            gitsigns.reset_hunk()
                        end
                    end
                    local function preview_hunk()
                        if gitsigns.preview_hunk_inline then
                            gitsigns.preview_hunk_inline()
                        elseif gitsigns.preview_hunk then
                            gitsigns.preview_hunk()
                        end
                    end
                    local function blame_line()
                        if gitsigns.blame_line then
                            gitsigns.blame_line({ full = true })
                        end
                    end
                    if has_hunk_here() then
                        context_menu.add_item({
                            name = "Revert Hunk",
                            icon = "",
                            action = reset_hunk,
                            order = 50,
                        }, "custom-git")
                    end
                    if has_hunk_here() then
                        context_menu.add_item({
                            name = "Show Hunk",
                            icon = "",
                            action = preview_hunk,
                            order = 51,
                        }, "custom-git")
                    end
                    local function has_blame()
                        local filename = vim.api.nvim_buf_get_name(bufnr)
                        if filename == "" then
                            return false
                        end
                        local stat = vim.loop.fs_stat(filename)
                        if not stat then
                            return false
                        end
                        local root = vim.fn.systemlist("git -C " .. vim.fn.fnamemodify(filename, ":h") .. " rev-parse --show-toplevel")[1]
                        if not root or root == "" then
                            return false
                        end
                        local rel = vim.fn.fnamemodify(filename, ":."):gsub("^%./", "")
                        local blame = vim.fn.systemlist("git -C " .. vim.fn.shellescape(root) .. " blame -L " .. lnum .. "," .. lnum .. " --porcelain -- " .. vim.fn.shellescape(rel))
                        if vim.v.shell_error ~= 0 then
                            return false
                        end
                        for _, line in ipairs(blame) do
                            if line:match("^%d") or line:match("^%w") then
                                return not line:match("^0000000000000000000000000000000000000000")
                            end
                        end
                        return false
                    end

                    if has_blame() then
                        context_menu.add_item({
                            name = "Git Blame",
                            icon = "",
                            action = blame_line,
                            order = 52,
                        }, "custom-git")
                    end
                end

                pcall(add_git_items)

                context_menu.add_item({
                    name = "Inspect",
                    icon = "",
                    action = function()
                        vim.cmd("Inspect")
                    end,
                    order = 1000,
                }, "custom-inspect")
            end

            local orig_show = context_menu.show_menu
            context_menu.show_menu = function(opts)
                local ok_refresh, err = pcall(refresh_items)
                if not ok_refresh then
                    vim.notify_once(("Context menu refresh failed: %s"):format(err), vim.log.levels.WARN)
                end
                pcall(orig_show, opts)
            end

            local aug = vim.api.nvim_create_augroup("ContextMenuCustomItems", { clear = true })
            vim.api.nvim_create_autocmd("MenuPopup", {
                group = aug,
                callback = function()
                    pcall(refresh_items)
                end,
            })

            local hl_group = vim.api.nvim_create_augroup("ContextMenuWindowHighlights", { clear = true })
            vim.api.nvim_create_autocmd({ "FileType", "BufWinEnter" }, {
                group = hl_group,
                pattern = "contextmenu",
                callback = function(args)
                    if not args or not args.buf or not args.win then
                        return
                    end
                    pcall(vim.api.nvim_set_option_value, "winhighlight", "Normal:ContextMenuNormal,NormalFloat:ContextMenuNormal,FloatBorder:ContextMenuNormal", { scope = "local", win = args.win })
                end,
            })
        end,
    },
}
