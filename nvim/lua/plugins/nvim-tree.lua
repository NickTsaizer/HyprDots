return {
    {
        "nvim-tree/nvim-tree.lua",
        lazy = false,
        dependencies = { "nvim-tree/nvim-web-devicons" },
        opts = {
            disable_netrw = true,
            hijack_netrw = true,
            sync_root_with_cwd = false,
            respect_buf_cwd = true,
            git = {
                ignore = false,
            },
            view = {
                side = "left",
                width = 36,
                preserve_window_proportions = true,
            },
            renderer = {
                root_folder_label = false,
                highlight_opened_files = "all",
                highlight_git = true,
                symlink_destination = false,
                icons = {
                    git_placement = "after",
                    glyphs = {
                        git = {
                            unstaged = "",
                            staged = "",
                            unmerged = "",
                            renamed = "",
                            deleted = "",
                            untracked = "",
                            ignored = "",
                        },
                    },
                },
            },
            update_focused_file = {
                enable = true,
                update_root = false,
            },
            filesystem_watchers = {
                enable = true,
                debounce_delay = 50,
            },
            filters = {
                git_ignored = false,
                custom = { "%.meta$" },
            },
            actions = {
                open_file = {
                    resize_window = true,
                },
            },
        },
        config = function(_, opts)
            local ok, nvim_tree = pcall(require, "nvim-tree")
            if not ok then
                return
            end

            nvim_tree.setup(opts)

            local api = require("nvim-tree.api")
            local neo_bg = "#32302F"
            vim.api.nvim_set_hl(0, "NvimTreeNormal", { bg = neo_bg })
            vim.api.nvim_set_hl(0, "NvimTreeNormalNC", { bg = neo_bg })
            vim.api.nvim_set_hl(0, "NvimTreeWinSeparator", { fg = neo_bg, bg = "NONE" })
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
                pattern = "NvimTree",
                callback = function()
                    local win = vim.api.nvim_get_current_win()
                    vim.api.nvim_set_option_value("winhighlight", "WinSeparator:NvimTreeWinSeparator", { scope = "local", win = win })
                end,
                group = vim.api.nvim_create_augroup("NvimTreeWinSeparator", { clear = true }),
            })

            local gruvbox_bg = "#282828"
            local inactive_fg = vim.api.nvim_get_hl(0, { name = "NvimTreeNormal" }).fg or gruvbox_bg
            vim.api.nvim_set_hl(0, "NvimTreeTabInactive", { fg = inactive_fg, bg = gruvbox_bg })
            vim.api.nvim_set_hl(0, "NvimTreeTabSeparatorInactive", { fg = gruvbox_bg, bg = gruvbox_bg })

            local folder_fg = vim.api.nvim_get_hl(0, { name = "Directory" }).fg or "#83A598"
            vim.api.nvim_set_hl(0, "NvimTreeFolderName", { fg = folder_fg })
            vim.api.nvim_set_hl(0, "NvimTreeOpenedFolderName", { fg = folder_fg })
            vim.api.nvim_set_hl(0, "NvimTreeEmptyFolderName", { fg = folder_fg })
            vim.api.nvim_set_hl(0, "NvimTreeFolderIcon", { fg = folder_fg })
            vim.api.nvim_set_hl(0, "NvimTreeRootFolder", { fg = folder_fg })
            vim.api.nvim_set_hl(0, "NvimTreeSymlink", { link = "NvimTreeFolderName" })
            vim.api.nvim_set_hl(0, "NvimTreeSymlinkIcon", { link = "NvimTreeFolderIcon" })

            local add_fg = vim.api.nvim_get_hl(0, { name = "GitSignsAdd" }).fg or "#b8bb26"
            local change_fg = vim.api.nvim_get_hl(0, { name = "GitSignsChange" }).fg or "#fe8019"
            vim.api.nvim_set_hl(0, "NvimTreeGitNew", { fg = add_fg })
            vim.api.nvim_set_hl(0, "NvimTreeGitDirty", { fg = change_fg })
        end,
    },
}
