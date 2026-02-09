return {
    "qwavies/smart-backspace.nvim",
    event = "InsertEnter",
    opts = {
        enabled = true,
        silent = true,
    },
    config = function(_, opts)
        require("smart-backspace").setup(opts)
    end,
}
