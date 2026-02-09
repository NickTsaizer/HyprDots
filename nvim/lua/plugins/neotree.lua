return {
    {
        "nvim-neo-tree/neo-tree.nvim",
        enabled = false, -- keep spec for reference but disable loading
        branch = "v3.x",
        lazy = false,
        dependencies = { "nvim-lua/plenary.nvim", "MunifTanjim/nui.nvim", "nvim-tree/nvim-web-devicons" },
        opts = {
            window = {
                position = "left",
            },
            filesystem = {
                bind_to_cwd = false,
                cwd_target = "window",
                follow_current_file = {
                    enabled = true,
                    leave_dirs_open = true,
                },
                use_libuv_file_watcher = true,
                filtered_items = {
                    hide_by_pattern = {
                        "*.meta",
                    },
                },
            },
        },
        config = function(_, opts)
            require("neo-tree").setup(opts)
            local gruvbox_bg = "#282828" -- hard dark background from gruvbox
            local active_tab_fg = vim.api.nvim_get_hl(0, { name = "NeoTreeTabActive" }).fg
            local active_sep_fg = vim.api.nvim_get_hl(0, { name = "NeoTreeTabSeparatorActive" }).fg
            vim.api.nvim_set_hl(0, "NeoTreeTabInactive", { fg = active_tab_fg, bg = gruvbox_bg })
            vim.api.nvim_set_hl(0, "NeoTreeTabSeparatorInactive", { fg = gruvbox_bg, bg = gruvbox_bg })
            vim.api.nvim_set_hl(0, "NeoTreeTabSeparatorActive", { fg = gruvbox_bg, bg = gruvbox_bg })
            -- Blend the split separator and set a custom Neo-tree background
            local neo_bg = "#32302F"
            vim.api.nvim_set_hl(0, "NeoTreeNormal", { bg = neo_bg })
            vim.api.nvim_set_hl(0, "NeoTreeNormalNC", { bg = neo_bg })
            -- Separator blends with Neo-tree background by default
            vim.api.nvim_set_hl(0, "NeoTreeWinSeparator", { fg = neo_bg, bg = "NONE" })
            -- Force slim separator glyphs globally so borders match expectation
            vim.opt.fillchars = ""
            vim.opt.fillchars:append({
                vert = "▏",
                vertleft = "▏",
                vertright = "▏",
                verthoriz = "▏",
                horiz = "▔",
                horizup = "▔",
                horizdown = "▔",
                eob = " ",
            })
            vim.api.nvim_set_hl(0, "WinSeparator", { fg = neo_bg, bg = "NONE" })
            vim.api.nvim_create_autocmd("FileType", {
                pattern = "neo-tree",
                callback = function()
                    local win = vim.api.nvim_get_current_win()
                    vim.api.nvim_set_option_value("winhighlight", "WinSeparator:NeoTreeWinSeparator", { scope = "local", win = win })
                end,
                group = vim.api.nvim_create_augroup("NeoTreeWinSeparator", { clear = true }),
            })
        end,
    },
}
