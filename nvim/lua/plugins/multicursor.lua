return {
    "brenton-leighton/multiple-cursors.nvim",
    version = "*",
    opts = {},
    keys = {
        {
            "<C-S-c>",
            "<Cmd>MultipleCursorsAddVisualArea<CR>",
            mode = "v",
            desc = "Add cursors to visual area"
        },
        {
            "<C-S-j>",
            "<Cmd>MultipleCursorsAddDown<CR>",
            mode = { "n", "i" },
            desc = "Add cursor below"
        },
        {
            "<C-S-k>",
            "<Cmd>MultipleCursorsAddUp<CR>",
            mode = { "n", "i" },
            desc = "Add cursor above"
        },
        {
            "<C-LeftMouse>",
            "<Cmd>MultipleCursorsMouseAddDelete<CR>",
            mode = { "n", "i" },
            desc = "Add or remove cursor"
        }
    }
}
