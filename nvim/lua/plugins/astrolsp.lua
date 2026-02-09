return {
    {
        "AstroNvim/astrolsp",
        ---@param opts AstroLSPOpts
        opts = function(_, opts)
            local astrocore = require("astrocore")
            local lspconfig = require("lspconfig")
            local util = require("lspconfig.util")
            local configs = require("lspconfig.configs")
            local function utf8_caps(caps)
                caps = caps or {}
                caps.offsetEncoding = { "utf-8" }
                caps.general = caps.general or {}
                caps.general.positionEncodings = { "utf-8" }
                return caps
            end
            local function restart_jails_on_exit(code, _, client_id)
                -- Relaunch Jails if it crashes so Jai buffers keep LSP features.
                if code ~= 1 then
                    return
                end
                local client = vim.lsp.get_client_by_id(client_id)
                if not client or client.name ~= "jails" then
                    return
                end

                local manager = lspconfig[client.name] and lspconfig[client.name].manager
                local root = client.config and client.config.root_dir
                if not manager or not root then
                    return
                end

                local attached = vim.tbl_keys(client.attached_buffers or {})
                if vim.tbl_isempty(attached) then
                    return
                end

                vim.schedule(function()
                    local buffers = {}
                    for _, bufnr in ipairs(attached) do
                        if vim.api.nvim_buf_is_valid(bufnr) then
                            buffers[#buffers + 1] = bufnr
                        end
                    end
                    if vim.tbl_isempty(buffers) then
                        return
                    end
                    vim.defer_fn(function()
                        for _, bufnr in ipairs(buffers) do
                            manager:try_add_wrapper(bufnr, root)
                        end
                    end, 300)
                end)
            end

            if not configs.jails then
                configs.jails = {
                    default_config = {
                        cmd = { GetConfigPath() .. "/external/Jails/bin/jails" },
                        root_dir = lspconfig.util.root_pattern("jails.json", "build.jai", "main.jai"),
                        filetypes = { "jai" },
                        name = "Jails",
                    },
                }
            end

            vim.filetype.add({ extension = { jai = "jai" } })

            opts.capabilities = utf8_caps(opts.capabilities)
            util.default_config.capabilities = utf8_caps(util.default_config.capabilities)
            util.default_config.offset_encoding = "utf-8"
            opts.capabilities.workspace = opts.capabilities.workspace or {}
            opts.capabilities.workspace.didChangeWatchedFiles = { dynamicRegistration = true }

            opts.formatting = opts.formatting or {}
            local format_on_save = opts.formatting.format_on_save
            if format_on_save == false then
                opts.formatting.format_on_save = { enabled = false }
            else
                format_on_save = format_on_save or { enabled = true }
                format_on_save.ignore_filetypes = astrocore.list_insert_unique(
                    format_on_save.ignore_filetypes or {},
                    { "c", "cpp" }
                )
                opts.formatting.format_on_save = format_on_save
            end

            opts.servers =
                astrocore.list_insert_unique(opts.servers, { "clangd", "jails", "jsonls", "lua_ls", "qmlls" })
            opts.config = opts.config or {}
            opts.config.jails = { on_exit = restart_jails_on_exit }
            opts.handlers = opts.handlers or {}
            opts.handlers.clangd = function(server, server_opts)
                server_opts = server_opts or {}
                server_opts.cmd = { "/usr/bin/clangd", "--background-index" }
                server_opts.capabilities = utf8_caps(server_opts.capabilities)
                local prior_on_new_config = server_opts.on_new_config
                server_opts.on_new_config = function(new_config, root_dir)
                    new_config.capabilities = utf8_caps(new_config.capabilities)
                    if prior_on_new_config then
                        prior_on_new_config(new_config, root_dir)
                    end
                end
                require("lspconfig")[server].setup(server_opts)
            end
            opts.handlers.qmlls = function(server, server_opts)
                server_opts = server_opts or {}
                local env = vim.tbl_extend("force", {}, vim.fn.environ())

                local function split_paths(value)
                    if not value or value == "" then
                        return {}
                    end
                    local items = {}
                    for path in value:gmatch("([^:]+)") do
                        items[#items + 1] = path
                    end
                    return items
                end

                local import_paths = split_paths(env.QML_IMPORT_PATH)
                for _, path in ipairs(split_paths(env.QML2_IMPORT_PATH)) do
                    import_paths[#import_paths + 1] = path
                end
                import_paths[#import_paths + 1] = "/usr/lib/qt6/qml"

                local extra_paths = vim.g.qmlls_import_paths
                if type(extra_paths) == "string" then
                    extra_paths = { extra_paths }
                end
                if type(extra_paths) == "table" then
                    for _, path in ipairs(extra_paths) do
                        import_paths[#import_paths + 1] = path
                    end
                end

                import_paths = astrocore.list_insert_unique({}, import_paths)
                import_paths = astrocore.list_insert_unique(import_paths, {
                    "/usr/lib/qt6/qml",
                    "/usr/lib/qt6/qml/Quickshell",
                })
                local joined = table.concat(import_paths, ":")
                env.QML_IMPORT_PATH = joined
                env.QML2_IMPORT_PATH = joined
                env.QT_PLUGIN_PATH = env.QT_PLUGIN_PATH or "/usr/lib/qt6/plugins"

                local qmlls_cmd = vim.fn.executable("qmlls6") == 1 and "qmlls6"
                    or (vim.fn.executable("/usr/lib/qt6/bin/qmlls") == 1 and "/usr/lib/qt6/bin/qmlls")
                    or "qmlls"
                server_opts.cmd = server_opts.cmd or { qmlls_cmd }
                server_opts.cmd_env = env
                local prior_on_new_config = server_opts.on_new_config
                server_opts.on_new_config = function(new_config, root_dir)
                    new_config.cmd_env = env
                    if prior_on_new_config then
                        prior_on_new_config(new_config, root_dir)
                    end
                end
                require("lspconfig")[server].setup(server_opts)
            end
            opts.config.clangd = {
                cmd = {
                    "/usr/bin/clangd",
                    "--background-index",
                },
                capabilities = utf8_caps(),
            }
        end,
    },
}
