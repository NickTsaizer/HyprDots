---@type LazySpec
return {
    "stevearc/conform.nvim",
    event = "BufWritePre",
    cmd = { "ConformInfo", "Conform" },
    keys = {
        {
            "<leader>cf",
            function()
                require("conform").format({ async = true, lsp_fallback = true })
            end,
            desc = "Format buffer",
        },
        {
            "<C-S-f>",
            function()
                vim.notify("Formatting buffer...", vim.log.levels.INFO, { title = "Conform" })
                require("conform").format({ async = true, lsp_fallback = true })
            end,
            desc = "Format buffer",
        },
    },
    opts = function()
        local formatters_by_ft = {
            lua = { "stylua" },
            c = { "clang-format" },
            cpp = { "clang-format" },
            objc = { "clang-format" },
            objcpp = { "clang-format" },
        }

        local formatters = {}

        return {
            formatters_by_ft = formatters_by_ft,
            formatters = formatters,
            format_after_save = function(bufnr)
                if vim.bo[bufnr].filetype == "jai" then
                    return { lsp_fallback = true }
                end
            end,
            log_level = vim.log.levels.ERROR,
            notify_on_error = true,
            notify_no_formatters = false,
        }
    end,
    init = function()
        -- Setup integration with AstroNvim
        vim.o.formatexpr = "v:lua.require'conform'.formatexpr()"
    end,
}
