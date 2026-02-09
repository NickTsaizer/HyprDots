return {
    "ellisonleao/gruvbox.nvim",
    name = "gruvbox",
    opts = function(_, opts)
        local palette_overrides = {
            dark0 = "#282828",
            light1 = "#ebdbb2",
            light4 = "#d5c4a1",
            gray = "#a89984",
            neutral_red = "#ea6962",
            neutral_green = "#a9b665",
            neutral_yellow = "#e78a4e",
            neutral_blue = "#7daea3",
            neutral_purple = "#d3869b",
            neutral_aqua = "#89b482",
            bright_red = "#ea6962",
            bright_green = "#a9b665",
            bright_yellow = "#d8a657",
            bright_blue = "#7daea3",
            bright_purple = "#d3869b",
            bright_aqua = "#89b482",
        }

        opts = opts or {}
        opts.terminal_colors = true
        opts.undercurl = true
        opts.underline = true
        opts.bold = true
        opts.italic = {
            strings = true,
            emphasis = true,
            comments = true,
            operators = false,
            folds = true,
        }
        opts.strikethrough = true
        opts.invert_selection = false
        opts.invert_signs = false
        opts.invert_tabline = false
        opts.inverse = true
        opts.contrast = "soft"
        opts.dim_inactive = false
        opts.transparent_mode = true
        opts.palette_overrides = vim.tbl_deep_extend("force", opts.palette_overrides or {}, palette_overrides)
        opts.overrides = opts.overrides or {}

        return opts
    end,
}
