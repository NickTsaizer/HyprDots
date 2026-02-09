return {
    "Wansmer/symbol-usage.nvim",
    event = "LspAttach",
    config = function()
        local function h(name)
            return vim.api.nvim_buf_create_user_command(0, name, function(opts)
                require("symbol-usage").toggle(opts.args == "enable")
            end, {
                nargs = "?",
                complete = function()
                    return { "enable", "disable" }
                end,
            })
        end

        require("symbol-usage").setup({
            -- Default configurations
            text_format = function(symbol)
                local fragments = {}
                if symbol.references ~= nil then
                    local usage = symbol.references
                    local ref_icon = "🔍"
                    if usage > 0 then
                        table.insert(fragments, ref_icon .. usage)
                    end
                end
                if symbol.definition ~= nil then
                    table.insert(fragments, "🐍")
                end
                if symbol.implementation ~= nil then
                    table.insert(fragments, "📦")
                end
                return table.concat(fragments, ", ")
            end,
            -- Virtual text position
            virtual_text = {
                position = "eol", -- 'eol' (end of line) or 'above'
                hl = "Comment",
            },
            -- Filetypes to enable
            ft = { "jai", "c", "cpp", "lua", "typescript", "javascript", "python" },
            -- Auto-highlight references
            references = { enable = true, include_declaration = true },
            -- Show symbol definition/implementation
            definition = { enable = false },
            implementation = { enable = false },
            -- Inlay hints kind
            kinds = {
                "Function",
                "Method",
                "Variable",
                "Class",
                "Interface",
                "Struct",
                "Enum",
                "Constant",
            },
        })

        -- Add highlight for symbol usage
        vim.api.nvim_set_hl(0, "SymbolUsageText", { link = "Comment" })

        -- Add commands
        h("SymbolUsage")
    end,
}