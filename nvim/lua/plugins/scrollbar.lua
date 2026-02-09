---@type LazySpec
return {
    "petertriho/nvim-scrollbar",
    event = { "BufReadPost", "BufNewFile" },
    opts = function()
        local colors = {
            handle = "#A89884",
            cursor = "#EBDBB2",
            search = "#82672a",
            error = "#f94834",
            warn = "#fe8019",
            info = "#83a598",
            hint = "#8ec07c",
            misc = "#b8bb26",
            git_add = "#6c6d15",
            git_change = "#725211",
            git_delete = "#7f241a",
        }

        return {
            colors = colors,
            show_in_active_only = true,
            set_highlights = false, -- we'll define custom highlights below
            handle = {
                color = colors.handle,
            },
            marks = {
                Cursor = { highlight = "ScrollbarCursor" },
                Search = { color = colors.search },
                Error = { color = colors.error },
                Warn = { color = colors.warn },
                Info = { color = colors.info },
                Hint = { color = colors.hint },
                Misc = { color = colors.misc },
                GitAdd = {
                    text = "│",
                    highlight = "ScrollbarGitAdd",
                },
                GitChange = {
                    text = "│",
                    highlight = "ScrollbarGitChange",
                },
                GitDelete = {
                    text = "│",
                    highlight = "ScrollbarGitDelete",
                },
            },
            excluded_buftypes = { "terminal", "nofile", "prompt" },
            excluded_filetypes = {
                "TelescopePrompt",
                "neo-tree",
                "lazy",
                "mason",
                "dapui_scopes",
                "dapui_breakpoints",
                "dapui_stacks",
                "dapui_watches",
                "dap-repl",
                "dapui_console",
                "DressingInput",
                "yazi",
            },
            handlers = {
                cursor = true,
                diagnostic = true,
                gitsigns = true,
                search = false, -- disable hlslens integration
            },
        }
    end,
    config = function(_, opts)
        local scrollbar = require("scrollbar")
        scrollbar.setup(opts)

        local colors = opts.colors or {}
        local git_blend = 50

        local function apply_highlights()
            local hl = vim.api.nvim_set_hl

            hl(0, "ScrollbarHandle", { fg = "NONE", bg = colors.handle, blend = 30 })

            local mark_groups = {
                Cursor = { color = colors.cursor },
                Search = { color = colors.search },
                Error = { color = colors.error },
                Warn = { color = colors.warn },
                Info = { color = colors.info },
                Hint = { color = colors.hint },
                Misc = { color = colors.misc },
                GitAdd = { color = colors.git_add },
                GitChange = { color = colors.git_change },
                GitDelete = { color = colors.git_delete },
            }

            for name, spec in pairs(mark_groups) do
                hl(0, "Scrollbar" .. name, { fg = spec.color, bg = "NONE", blend = spec.blend })
                hl(
                    0,
                    "Scrollbar" .. name .. "Handle",
                    { fg = spec.color, bg = colors.handle, blend = spec.blend or 30 }
                )
            end
        end

        apply_highlights()
        vim.api.nvim_create_autocmd("ColorScheme", {
            group = vim.api.nvim_create_augroup("ScrollbarCustomHighlights", { clear = true }),
            callback = apply_highlights,
        })

        local function setup_handler(name, enabled)
            if enabled == false then
                return
            end
            local ok, handler = pcall(require, name)
            if ok and handler and handler.setup then
                handler.setup()
            end
        end

        setup_handler("scrollbar.handlers.search", opts.handlers and opts.handlers.search)
        setup_handler("scrollbar.handlers.diagnostic", opts.handlers and opts.handlers.diagnostic)
        setup_handler("scrollbar.handlers.gitsigns", opts.handlers and opts.handlers.gitsigns)
    end,
}
