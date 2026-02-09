return {
    {
        "folke/snacks.nvim",
        event = "VeryLazy",
        opts = {
            -- keep other modules off to avoid behavior drift
            picker = { enabled = false },
            notifier = { enabled = false },
            quickfile = { enabled = false },
            statuscolumn = { enabled = false },
            words = { enabled = false },
            indent = { enabled = false },
            input = {
                enabled = true,
                win = {
                    border = "rounded",
                    relative = "cursor",
                    style = "minimal",
                    wo = {
                        winblend = 0,
                    },
                },
            },
        },
    },
}
