local kind_icon_highlights = {}

return {
    "saghen/blink.cmp",
    ---@module 'blink.cmp'
    ---@type blink.cmp.Config
    opts = {
        keymap = {
            ["<LeftMouse>"] = { "fallback" },
            ["<RightMouse>"] = { "fallback" },
        },
        completion = {
            ghost_text = {
                enabled = true,
                show_with_menu = true,
            },
            documentation = {
                auto_show = true,
                auto_show_delay_ms = 100,
                window = {
                    border = "padded",
                    desired_min_width = 0,
                    desired_min_height = 6,
                    max_height = 15,
                    winhighlight = "Normal:BlinkCmpDoc,FloatBorder:BlinkCmpDocBorder,EndOfBuffer:BlinkCmpDoc",
                },
                draw = function(draw_opts)
                    local doc_value = draw_opts.item and draw_opts.item.documentation
                        and draw_opts.item.documentation.value

                    if type(doc_value) == "string" and doc_value:match("%S") then
                        local out = require("pretty_hover.parser").parse(doc_value)
                        local rendered = out:string():gsub("\\_", "_") -- unescape underscores so params like __a stay readable
                        draw_opts.item.documentation.value = rendered
                    end

                    draw_opts.default_implementation(draw_opts)

                    vim.schedule(function()
                        local window = draw_opts.window
                        if not window or not window.is_open or not window:is_open() then
                            return
                        end

                        local bufnr = window:get_buf()
                        if not bufnr or not vim.api.nvim_buf_is_valid(bufnr) then
                            return
                        end

                        local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
                        local has_content = false
                        for _, line in ipairs(lines) do
                            if line:match("%S") then
                                has_content = true
                                break
                            end
                        end

                        if not has_content then
                            window:close()
                        end
                    end)
                end,
            },
            menu = {
                max_height = 8,
                border = "none",
                scrollbar = true,
                winhighlight = "Normal:BlinkCmpMenuNormal,FloatBorder:BlinkCmpMenuBorder,CursorLine:BlinkCmpMenuSelectionGray,Search:None",
                draw = {
                    padding = 0,
                    gap = 0,
                    columns = { { "kind_icon" }, { "label", "label_description", gap = 1 } },
                    components = {
                        kind_icon = {
                            ellipsis = false,
                            text = function(ctx)
                                local icon = ctx.kind_icon
                                return ("▐%s▌"):format(icon)
                            end,
                            highlight = function(ctx)
                                local cache = kind_icon_highlights
                                local kind_group = ctx.kind_hl or "BlinkCmpKind"
                                if not cache[kind_group] then
                                    local kind_hl = vim.api.nvim_get_hl(0, { name = kind_group, link = false }) or {}
                                    local menu_hl = vim.api.nvim_get_hl(0, { name = "BlinkCmpMenu", link = false })
                                        or vim.api.nvim_get_hl(0, { name = "Pmenu", link = false })
                                        or vim.api.nvim_get_hl(0, { name = "Normal", link = false })
                                        or {}
                                    local bg = kind_hl.fg or menu_hl.fg
                                    local icon_group = kind_group .. "IconBg"
                                    local bar_group = kind_group .. "IconBar"
                                    local icon_fg = "#2d2d2d"
                                    vim.api.nvim_set_hl(0, icon_group, {
                                        fg = icon_fg,
                                        bg = bg,
                                        bold = true,
                                        default = false,
                                    })
                                    vim.api.nvim_set_hl(0, bar_group, {
                                        fg = bg,
                                        default = false,
                                    })
                                    cache[kind_group] = {
                                        icon = icon_group,
                                        bar = bar_group,
                                    }
                                end
                                local icon = ctx.kind_icon
                                local left_len = 3 -- width of "▐"
                                local right_len = 3 -- width of "▌"
                                local icon_len = #icon
                                -- left bar + icon + right bar
                                return {
                                    { 0, left_len, group = cache[kind_group].bar, priority = 20000 },
                                    { left_len, left_len + icon_len, group = cache[kind_group].icon, priority = 20000 },
                                    {
                                        left_len + icon_len,
                                        left_len + icon_len + right_len,
                                        group = cache[kind_group].bar,
                                        priority = 20000,
                                    },
                                }
                            end,
                        },
                        label = {
                            width = { fill = true, max = 40 },
                            text = function(ctx)
                                return ctx.label .. ctx.label_detail
                            end,
                            highlight = function(ctx)
                                local label = ctx.label
                                local highlights = {
                                    {
                                        0,
                                        #label,
                                        group = ctx.deprecated and "BlinkCmpLabelDeprecated" or "BlinkCmpLabel",
                                    },
                                }
                                if ctx.label_detail then
                                    table.insert(
                                        highlights,
                                        { #label, #label + #ctx.label_detail, group = "BlinkCmpLabelDetail" }
                                    )
                                end
                                if vim.list_contains(ctx.self.treesitter, ctx.source_id) and not ctx.deprecated then
                                    vim.list_extend(
                                        highlights,
                                        require("blink.cmp.completion.windows.render.treesitter").highlight(ctx)
                                    )
                                end
                                for _, idx in ipairs(ctx.label_matched_indices) do
                                    table.insert(highlights, { idx, idx + 1, group = "BlinkCmpLabelMatch" })
                                end
                                return highlights
                            end,
                        },
                        label_description = {
                            width = { max = 18 },
                            text = function(ctx)
                                return ctx.label_description
                            end,
                            highlight = "BlinkCmpLabelDescription",
                        },
                    },
                },
            },
        },
        signature = {
            enabled = true,
            window = {
                border = "none",
                max_width = 104,
                max_height = 10,
                scrollbar = true,
                winhighlight = "Normal:BlinkCmpSignatureHelp,FloatBorder:BlinkCmpSignatureHelpBorder,Search:None",
                show_documentation = true,
            },
        },
    },
    config = function(_, opts)
        local menu_bg = "#282828"
        local signature_bg = "#3c3836"
        local documentation_bg = "#3c3836"
        local selection_bg = "#3c3836"
        local active_signature_bg = "#504945"
        local active_parameter_bg = "#d3be98"
        local active_parameter_fg = "#292929"

        local function get_menu_foreground()
            local menu_hl = vim.api.nvim_get_hl(0, { name = "BlinkCmpMenu", link = false })
                or vim.api.nvim_get_hl(0, { name = "Pmenu", link = false })
                or {}
            local normal_hl = vim.api.nvim_get_hl(0, { name = "Normal", link = false }) or {}
            return menu_hl.fg or normal_hl.fg
        end

        local function get_accent_foreground()
            for _, group in ipairs({ "Type", "@type", "Function", "@function" }) do
                local hl = vim.api.nvim_get_hl(0, { name = group, link = false })
                return hl.fg
            end
        end

        local function set_selection_highlight()
            vim.api.nvim_set_hl(0, "BlinkCmpMenuSelectionGray", {
                bg = selection_bg,
                default = false,
            })
        end

        local function set_documentation_highlights()
            local fg = get_menu_foreground()
            vim.api.nvim_set_hl(0, "BlinkCmpDoc", {
                fg = fg,
                bg = documentation_bg,
                default = false,
            })
            vim.api.nvim_set_hl(0, "BlinkCmpDocBorder", {
                fg = fg,
                bg = documentation_bg,
                default = false,
            })
            vim.api.nvim_set_hl(0, "BlinkCmpDocSeparator", {
                fg = fg,
                bg = documentation_bg,
                default = false,
            })
            vim.api.nvim_set_hl(0, "BlinkCmpDocPercent", {
                fg = get_accent_foreground() or "#d3869b",
                bg = documentation_bg,
                bold = true,
                default = false,
            })
        end

        local function set_menu_background()
            local fg = get_menu_foreground()
            vim.api.nvim_set_hl(0, "BlinkCmpMenuNormal", {
                fg = fg,
                bg = menu_bg,
                default = false,
            })
        end

        local function set_signature_highlights()
            local fg = get_menu_foreground()
            vim.api.nvim_set_hl(0, "BlinkCmpSignatureHelp", {
                fg = fg,
                bg = signature_bg,
                default = false,
            })
            vim.api.nvim_set_hl(0, "BlinkCmpSignatureHelpBorder", {
                fg = fg,
                bg = signature_bg,
                default = false,
            })
            vim.api.nvim_set_hl(0, "BlinkCmpSignatureHelpActiveSignature", {
                fg = fg,
                bg = active_signature_bg,
                default = false,
            })
            vim.api.nvim_set_hl(0, "BlinkCmpSignatureHelpActiveParameter", {
                fg = active_parameter_fg,
                bg = active_parameter_bg,
                bold = true,
                default = false,
            })
        end

        require("blink.cmp").setup(opts)

        local group = vim.api.nvim_create_augroup("BlinkCmpSelectionHighlight", { clear = true })
        vim.api.nvim_create_autocmd("ColorScheme", {
            group = group,
            callback = function()
                set_menu_background()
                set_selection_highlight()
                set_signature_highlights()
                set_documentation_highlights()
            end,
            desc = "Keep blink.cmp menu and signature highlights consistent",
        })
        set_menu_background()
        set_selection_highlight()
        set_signature_highlights()
        set_documentation_highlights()
    end,
}
