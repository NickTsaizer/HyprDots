return {
    "numToStr/Comment.nvim",
    enabled = true, -- override AstroNvim disabling on Neovim 0.11+
    lazy = false, -- load early so mappings work immediately
    keys = {
        {
            "<C-/>",
            function()
                require("Comment.api").toggle.linewise.current()
            end,
            mode = {
                "n",
                "i",
            },
            desc = "Comment/uncomment line",
        },
        {
            "<C-_>",
            function()
                require("Comment.api").toggle.linewise.current()
            end,
            mode = {
                "n",
                "i",
            },
            desc = "Comment/uncomment line",
        },
        {
            "<C-/>",
            "<Esc><Cmd>lua require('Comment.api').locked('toggle.linewise')(vim.fn.visualmode())<CR>gv",
            mode = "x",
            desc = "Comment/uncomment selection",
            silent = true,
            remap = false,
        },
        {
            "<C-_>",
            "<Esc><Cmd>lua require('Comment.api').locked('toggle.linewise')(vim.fn.visualmode())<CR>gv",
            mode = "x",
            desc = "Comment/uncomment selection",
            silent = true,
            remap = false,
        },
    },
    opts = {},
    config = function(_, opts)
        require("Comment").setup(opts)
    end,
}
