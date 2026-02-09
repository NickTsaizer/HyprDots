local M = {}

local is_list = vim.islist or vim.tbl_islist

local NAVIGATION_ACTIONS = {
    {
        title = "Go to Definition",
        command = "nav.goto_definition",
        method = "textDocument/definition",
        run = function() vim.lsp.buf.definition() end
    },
    {
        title = "Go to Type Definition",
        command = "nav.goto_type_definition",
        method = "textDocument/typeDefinition",
        run = function() vim.lsp.buf.type_definition() end
    },
    {
        title = "Go to Implementation",
        command = "nav.goto_implementation",
        method = "textDocument/implementation",
        run = function() vim.lsp.buf.implementation() end
    },
    {
        title = "Go to Declaration",
        command = "nav.goto_declaration",
        method = "textDocument/declaration",
        run = function() vim.lsp.buf.declaration() end
    },
    {
        title = "Find References",
        command = "nav.find_references",
        method = "textDocument/references",
        run = function() vim.lsp.buf.references({ includeDeclaration = false }) end
    }
}

local nav_handlers = {}

local nav_client = {
    name = "Navigation",
    dynamic_capabilities = { get = function() return {} end },
    supports_method = function() return false end,
    exec_cmd = function(_, cmd)
        local handler = cmd and cmd.command and nav_handlers[cmd.command]
        if handler then
            handler()
        end
    end
}

local function client_supports(bufnr, method)
    for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
        if client.supports_method and client:supports_method(method) then
            return true
        end
    end
    return false
end

local function has_definition_at_cursor(bufnr)
    local params = vim.lsp.util.make_position_params()
    local responses = vim.lsp.buf_request_sync(bufnr, "textDocument/definition", params, 150)
    if not responses then
        return false
    end
    for _, res in pairs(responses) do
        local result = res and res.result
        if result then
            if is_list(result) then
                if #result > 0 then
                    return true
                end
            else
                return true
            end
        end
    end
    return false
end

local function build_navigation_actions(bufnr)
    nav_handlers = {}
    local actions = {}

    local clients = vim.lsp.get_clients({ bufnr = bufnr })
    if not clients or vim.tbl_isempty(clients) then
        return actions
    end

    for _, action in ipairs(NAVIGATION_ACTIONS) do
        if action.command == "nav.goto_definition" and not has_definition_at_cursor(bufnr) then
            goto continue
        end
        nav_handlers[action.command] = function()
            if not client_supports(bufnr, action.method) then
                vim.notify(action.title .. " not supported by attached LSPs", vim.log.levels.INFO)
                return
            end
            action.run()
        end
        table.insert(actions, {
            action = {
                title = action.title,
                kind = "source.navigation",
                command = { command = action.command },
                group = "Navigation"
            },
            client = nav_client,
            context = {}
        })
        ::continue::
    end

    return actions
end

local function supported_source_kinds(bufnr, existing_actions)
    local supported = {}
    local existing = {}
    for _, res in ipairs(existing_actions or {}) do
        local kind = res.action and res.action.kind
        if kind then
            existing[kind] = true
        end
    end

    for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr, method = "textDocument/codeAction" })) do
        local provider = client.server_capabilities and client.server_capabilities.codeActionProvider
        if provider == true then
            supported["source.fixAll"] = true
            supported["source.organizeImports"] = true
            supported["source.removeUnusedImports"] = true
            supported["source.addMissingImports"] = true
        elseif type(provider) == "table" and provider.codeActionKinds then
            for _, kind in ipairs(provider.codeActionKinds) do
                supported[kind] = true
            end
        end
    end

    local wanted = {}
    for _, kind in ipairs({
        "source.fixAll",
        "source.organizeImports",
        "source.removeUnusedImports",
        "source.addMissingImports",
    }) do
        if supported[kind] and not existing[kind] then
            table.insert(wanted, kind)
        end
    end
    return wanted
end

local function merge_results(target, new_results, seen)
    new_results = new_results or {}
    seen = seen or {}
    for _, res in ipairs(new_results) do
        local action = res.action or {}
        local key = ("%s|%s|%s"):format(action.title or "", action.kind or "", res.client and res.client.id or 0)
        if not seen[key] then
            seen[key] = true
            table.insert(target, res)
        end
    end
    return target, seen
end

function M.show(opts)
    opts = opts or {}
    local ok, tiny = pcall(require, "tiny-code-action")
    if not ok then
        return
    end

    local finder = require("tiny-code-action.finder")
    local filters = require("tiny-code-action.filters")
    local picker_util = require("tiny-code-action.picker")
    local lsp_actions = require("tiny-code-action.action")

    local bufnr = vim.api.nvim_get_current_buf()
    local nav_actions = build_navigation_actions(bufnr)

    local function render(results)
        results = results or {}

        if opts.context and opts.context.only then
            results = filters.filter_code_actions(results, { only = opts.context.only })
        end

        if opts.filters then
            results = filters.filter_code_actions(results, opts.filters)
        end

        if opts.filter and type(opts.filter) == "function" then
            local filtered = {}
            for _, result in ipairs(results) do
                if opts.filter(result.action, result.client) then
                    table.insert(filtered, result)
                end
            end
            results = filtered
        end

        if nav_actions and #nav_actions > 0 then
            vim.list_extend(results, nav_actions)
        end

        results = finder.sort_by_preferred(results)

        if opts.sort and type(opts.sort) == "function" then
            table.sort(results, opts.sort)
        elseif tiny.config.sort and type(tiny.config.sort) == "function" then
            table.sort(results, tiny.config.sort)
        end

        if not results or #results == 0 then
            if tiny.config.notify and tiny.config.notify.enabled and tiny.config.notify.on_empty then
                vim.notify("No code actions found.", vim.log.levels.INFO)
            end
            return
        end

        if opts.apply and #results == 1 then
            local result = results[1]
            lsp_actions.apply_with_resolve(result.action, result.client, result.context, bufnr)
            return
        end

        local picker_name

        if type(tiny.config.picker) == "table" then
            picker_name = tiny.config.picker[1]
        else
            picker_name = tiny.config.picker or picker_util.autodetect_picker()
        end

        local picker_module = picker_util.get_picker_module(picker_name)

        if not picker_module then
            vim.notify(
                "No picker module could be loaded. Aborting code action display.",
                vim.log.levels.ERROR
            )
            return
        end

        picker_module.match_hl_kind = tiny.match_hl_kind
        picker_module.backend = tiny.backend
        picker_module.create(tiny.config, results, bufnr)
    end

    local clients = vim.lsp.get_clients({ bufnr = bufnr, method = "textDocument/codeAction" })
    if not clients or #clients == 0 then
        render({})
        return
    end

    finder.code_action_finder({
        bufnr = bufnr,
        context = opts.context,
        range = opts.range
    }, tiny.config, function(results)
        local combined, seen = merge_results({}, results or {})
        local extra_kinds = supported_source_kinds(bufnr, combined)
        if vim.tbl_isempty(extra_kinds) then
            render(combined)
            return
        end

        local pending = #extra_kinds
        for _, kind in ipairs(extra_kinds) do
            local ctx = opts.context and vim.tbl_deep_extend("force", {}, opts.context) or {}
            ctx.only = { kind }
            finder.code_action_finder({
                bufnr = bufnr,
                context = ctx,
                range = opts.range
            }, tiny.config, function(kind_results)
                combined, seen = merge_results(combined, kind_results, seen)
                pending = pending - 1
                if pending == 0 then
                    render(combined)
                end
            end)
        end
    end)
end

return M
