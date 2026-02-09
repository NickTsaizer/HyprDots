---@type LazySpec
return {
    "folke/noice.nvim",
    event = "VeryLazy",
    dependencies = {
        "MunifTanjim/nui.nvim",
        "rcarriga/nvim-notify",
    },
    opts = {
        lsp = {
            hover = { enabled = false },
            progress = { enabled = false },
            signature = { enabled = false },
        },
        presets = {
            inc_rename = true,
            lsp_doc_border = true,
        },
    },
}
