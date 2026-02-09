---@type LazySpec
return {
    "MeanderingProgrammer/render-markdown.nvim",
    ft = { "markdown", "blink-cmp-documentation" },
    dependencies = {
        "nvim-treesitter/nvim-treesitter",
        "nvim-tree/nvim-web-devicons",
    },
    opts = {
        file_types = { "markdown", "blink-cmp-documentation" },
        render_modes = { "n", "i", "c", "t" },
        heading = {
            -- Use abstract glyphs instead of numbers for heading markers.
            icons = { "◆ ", "◇ ", "✦ ", "✧ ", "✩ ", "✪ " },
            backgrounds = false,
            foregrounds = {
                "RenderMarkdownH1",
                "RenderMarkdownH2",
                "RenderMarkdownH3",
                "RenderMarkdownH4",
                "RenderMarkdownH5",
                "RenderMarkdownH6",
            },
            signs = { "◆ " },
            border = true,
            border_virtual = true,
            above = "─",
            below = "─",
        },
    },
    init = function()
        -- Blink documentation buffers use a custom filetype; map it to markdown so treesitter/rendering work.
        pcall(vim.treesitter.language.register, "markdown", "blink-cmp-documentation")
    end,
}
