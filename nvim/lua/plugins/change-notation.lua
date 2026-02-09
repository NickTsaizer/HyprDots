return {
    "change-notation",
    dir = vim.fn.stdpath("config"),
    lazy = false,
    config = function()
        require("change_notation").setup()
    end,
}
