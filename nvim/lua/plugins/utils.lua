return {
    {
        "winston0410/range-highlight.nvim",
        event = { "CmdlineEnter" },
        opts = {},
    },
    {
        "folke/twilight.nvim",
        opts = {
            dimming = {
                alpha = 0.75, -- amount of dimming
                -- we try to get the foreground from the highlight groups or fallback color
                color = {"Normal", "#ffffff"},
                term_bg = "#000000", -- if guibg=NONE, this will be used to calculate text color
                inactive = false -- when true, other windows will be fully dimmed (unless they contain the same buffer)
            },
            context = 10, -- amount of lines we will try to show around the current line
            treesitter = true, -- use treesitter when available for the filetype
            -- treesitter is used to automatically expand the visible text,
            -- but you can further control the types of nodes that should always be fully expanded
            expand = { -- for treesitter, we we always try to expand to the top-most ancestor with these types
            "function", "method", "table", "if_statement"},
            exclude = {}, -- exclude these filetypes
        },
    },
    {
        "smjonas/inc-rename.nvim",
        opts = function()
            if pcall(require, "noice") then
                return {}
            end
            local has_snacks, snacks = pcall(require, "snacks")
            if has_snacks and snacks.input then
                return { input_buffer_type = "snacks" }
            end
            return {}
        end,
        keys = {
            {
                "<C-r>",
                function()
                    return ":IncRename " .. vim.fn.expand("<cword>")
                end,
                mode = "n",
                expr = true,
                desc = "Incremental rename",
            },
            {
                "<C-r>",
                function()
                    return "<C-o>:IncRename " .. vim.fn.expand("<cword>")
                end,
                mode = "i",
                expr = true,
                desc = "Incremental rename",
            },
        },
    },
}
