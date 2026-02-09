return {
    {
        "rluba/jai.vim",
    },
    {
        "nvim-treesitter/nvim-treesitter",
        dependencies = {
            "nvim-treesitter/nvim-treesitter-textobjects",
        },
        init = function()
            local jai_parser_dir = GetConfigPath() .. "/external/tree-sitter-jai"
            local jai_lib = jai_parser_dir .. "/libtree-sitter-jai.so"
            local ts_lang = vim.treesitter.language or {}
            local add_language = ts_lang.add or vim.treesitter.language_add
            local function register_jai_parser()
                local parsers = require("nvim-treesitter.parsers").get_parser_configs()
                parsers.jai = parsers.jai
                    or {
                        install_info = {
                            url = jai_parser_dir,
                            files = { "src/parser.c", "src/scanner.c" },
                            location = jai_parser_dir,
                        },
                        filetype = "jai",
                    }
                if vim.loop.fs_stat(jai_lib) then
                    pcall(add_language, "jai", { path = jai_lib, filetype = "jai" })
                end
            end

            -- Ensure queries are discoverable
            vim.opt.runtimepath:append(jai_parser_dir)

            register_jai_parser()
            vim.api.nvim_create_autocmd("FileType", {
                pattern = "jai",
                callback = function(args)
                    register_jai_parser()
                    pcall(vim.treesitter.start, args.buf, "jai")
                end,
                desc = "Ensure Jai Treesitter parser loaded",
            })
        end,
        opts = function(_, opts)
            opts.ensure_installed = {
                "c",
                "cpp",
                "c_sharp",
                "css",
                "html",
                "jai",
                "javascript",
                "jsonc",
                "latex",
                "lua",
                "markdown",
                "markdown_inline",
                "norg",
                "qmljs",
                "python",
                "regex",
                "scss",
                "svelte",
                "tsx",
                "typst",
                "vim",
                "vimdoc",
                "vue",
            }

            opts.highlight = opts.highlight or {}
            opts.highlight.enable = true

            opts.textobjects = opts.textobjects or {}
            opts.textobjects.move = opts.textobjects.move or {}
            opts.textobjects.move.enable = true
            opts.textobjects.move.set_jumps = opts.textobjects.move.set_jumps ~= false
        end,
        config = function(_, opts)
            require("nvim-treesitter.configs").setup(opts)

            local ts_repeat_move = require("nvim-treesitter.textobjects.repeatable_move")
            local ts_utils = require("nvim-treesitter.ts_utils")

            local function get_named_node()
                local node = ts_utils.get_node_at_cursor()
                while node and not node:named() do
                    node = node:parent()
                end
                return node
            end

            local function notify_move(msg, level)
                pcall(vim.notify, msg, level or vim.log.levels.INFO, { title = "Treesitter selection" })
            end

            local function node_depth(node)
                local depth = 0
                local current = node
                while current do
                    depth = depth + 1
                    current = current:parent()
                end
                return depth
            end

            local function find_sibling(node, direction)
                local target
                local current = node
                while current and not target do
                    if direction == "next" then
                        target = current:next_named_sibling()
                    else
                        target = current:prev_named_sibling()
                    end
                    current = current:parent()
                end
                return target
            end

            local function descend_to_depth(node, desired_depth)
                local current = node
                local depth = node_depth(current)
                while current and depth < desired_depth do
                    local child = current:named_child(0) or current:child(0)
                    if not child then break end
                    current = child
                    depth = depth + 1
                end
                return current
            end

            local function has_parser()
                local ok, parser = pcall(vim.treesitter.get_parser, 0)
                if ok and parser then return true end
                if vim.bo.filetype == "jai" then
                    if vim.loop.fs_stat(jai_lib) then
                        pcall(add_language, "jai", { path = jai_lib, filetype = "jai" })
                    end
                    ok, parser = pcall(vim.treesitter.get_parser, 0)
                    if ok and parser then return true end
                end
                return false
            end

            local function select_node(node)
                if not node then return end
                local sr, sc, er, ec = node:range()
                local end_col = ec
                if end_col == 0 then end_col = 1 end
                vim.fn.setpos("'<", { 0, sr + 1, sc + 1, 0 })
                vim.fn.setpos("'>", { 0, er + 1, end_col, 0 })
                vim.cmd.normal({ args = { "gv" }, bang = true })
                return sr, sc, er, ec
            end

            local function move_by_tree(direction)
                if not has_parser() then
                    notify_move("No Treesitter parser for buffer", vim.log.levels.WARN)
                    return
                end
                local node = get_named_node()
                if not node then
                    notify_move("No Treesitter node under cursor", vim.log.levels.WARN)
                    return
                end
                local mode = vim.fn.mode()
                local desired_depth = vim.b.ts_move_depth

                -- If we're not already selecting, start by selecting the current node
                if not mode:match("[vV\22]") then
                    desired_depth = node_depth(node)
                    vim.b.ts_move_depth = desired_depth
                    select_node(node)
                    return
                end

                if not desired_depth then
                    desired_depth = node_depth(node)
                    vim.b.ts_move_depth = desired_depth
                end

                local target = find_sibling(node, direction)
                if target then
                    target = descend_to_depth(target, desired_depth)
                    select_node(target)
                else
                    notify_move(("No %s sibling to select"):format(direction), vim.log.levels.WARN)
                end
            end

            local next_sibling, prev_sibling = ts_repeat_move.make_repeatable_move_pair(
                function() move_by_tree("next") end,
                function() move_by_tree("prev") end
            )

            local modes = { "n", "x", "o" }
            vim.keymap.set(modes, "L", next_sibling, { desc = "Treesitter next sibling (auto-climb)" })
            vim.keymap.set(modes, "H", prev_sibling, { desc = "Treesitter previous sibling (auto-climb)" })
        end,
    },
}
