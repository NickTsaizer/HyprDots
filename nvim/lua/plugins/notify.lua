---@type LazySpec
return {
    "rcarriga/nvim-notify",
    lazy = false,
    init = function()
        vim.api.nvim_set_hl(0, "NotifyTreeNormal", { link = "Normal" })
        vim.api.nvim_set_hl(0, "NotifyTreeBackground", { link = "Normal" })
    end,
    opts = {
        stages = "slide",
        timeout = 3000,
        render = "minimal",
        padding = 2,
        top_down = false,
        background_colour = "#32302F",
    },
    config = function(_, opts)
        local bg_namespace = vim.api.nvim_create_namespace("NotifySolidBackground")
        local background_group = "NotifyTreeBackground"
        local function hex_or_fallback(value, fallback)
            return value and ("#" .. string.format("%06x", value)) or fallback
        end

        local function lighten_hex(hex, delta)
            if not hex or not hex:match("^#%x%x%x%x%x%x$") then
                return hex
            end
            local r = math.min(255, tonumber(hex:sub(2, 3), 16) + delta)
            local g = math.min(255, tonumber(hex:sub(4, 5), 16) + delta)
            local b = math.min(255, tonumber(hex:sub(6, 7), 16) + delta)
            return string.format("#%02x%02x%02x", r, g, b)
        end

        local function padded_render(bufnr, notif, highlights)
            local message = notif.message
            if notif.duplicates then
                message = {
                    string.format("x%d %s", #notif.duplicates, notif.message[1]),
                    unpack(notif.message, 2),
                }
            end

            local pad = opts.padding or 0
            local max_len = 0
            for _, line in ipairs(message) do
                max_len = math.max(max_len, #line)
            end
            local total_width = max_len + (pad * 2)
            local padded_lines = {}
            if pad > 0 then
                padded_lines[#padded_lines + 1] = string.rep(" ", total_width)
            end
            for _, line in ipairs(message) do
                local trailing = total_width - pad - #line
                padded_lines[#padded_lines + 1] = string.rep(" ", pad) .. line .. string.rep(" ", trailing)
            end
            if pad > 0 then
                padded_lines[#padded_lines + 1] = string.rep(" ", total_width)
            end

            vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, padded_lines)
            vim.api.nvim_buf_clear_namespace(bufnr, bg_namespace, 0, -1)
            for i = 0, #padded_lines - 1 do
                vim.api.nvim_buf_add_highlight(bufnr, bg_namespace, background_group, i, 0, -1)
            end

            local start_line = pad > 0 and 1 or 0
            local end_line = start_line + (#message - 1)
            local end_col = #padded_lines[#padded_lines]

            local namespace = require("notify.render.base").namespace()
            vim.api.nvim_buf_set_extmark(bufnr, namespace, start_line, 0, {
                hl_group = highlights.icon,
                end_line = end_line,
                end_col = end_col,
                priority = 50,
            })
        end

        local function apply_highlights()
            local tree_bg = hex_or_fallback(vim.api.nvim_get_hl(0, { name = "NvimTreeNormal", link = false, create = false }).bg, opts.background_colour)
            local bright_bg = lighten_hex(tree_bg, 18) or tree_bg
            local fg = hex_or_fallback(vim.api.nvim_get_hl(0, { name = "Normal", link = false, create = false }).fg, "#ebdbb2")
            vim.api.nvim_set_hl(0, "NotifyTreeNormal", { bg = bright_bg, fg = fg, blend = 0 })
            vim.api.nvim_set_hl(0, background_group, { bg = bright_bg, fg = "NONE", default = false, blend = 0 })

            local levels = { "ERROR", "WARN", "INFO", "DEBUG", "TRACE" }
            for _, level in ipairs(levels) do
                local body = vim.api.nvim_get_hl(0, { name = "Notify" .. level .. "Body", link = false, create = false })
                local icon = vim.api.nvim_get_hl(0, { name = "Notify" .. level .. "Icon", link = false, create = false })
                local title = vim.api.nvim_get_hl(0, { name = "Notify" .. level .. "Title", link = false, create = false })
                local border = vim.api.nvim_get_hl(0, { name = "Notify" .. level .. "Border", link = false, create = false })
                vim.api.nvim_set_hl(0, "Notify" .. level .. "Body", vim.tbl_extend("force", body or {}, { bg = bright_bg, fg = (body and body.fg) or fg, blend = 0 }))
                vim.api.nvim_set_hl(0, "Notify" .. level .. "Icon", vim.tbl_extend("force", icon or {}, { bg = bright_bg, fg = (icon and icon.fg) or fg, blend = 0 }))
                vim.api.nvim_set_hl(0, "Notify" .. level .. "Title", vim.tbl_extend("force", title or {}, { bg = bright_bg, fg = (title and title.fg) or fg, blend = 0 }))
                vim.api.nvim_set_hl(0, "Notify" .. level .. "Border", vim.tbl_extend("force", border or {}, { bg = bright_bg, fg = (border and border.fg) or fg, blend = 0 }))
            end

            return bright_bg
        end

        local bright_bg = apply_highlights()
        vim.api.nvim_create_autocmd("ColorScheme", {
            callback = apply_highlights,
            group = vim.api.nvim_create_augroup("NotifyTreeHighlights", { clear = true }),
        })

        opts.background_colour = bright_bg
        opts.render = padded_render
        opts.on_open = function(win)
            apply_highlights()
            local config = vim.api.nvim_win_get_config(win)
            vim.api.nvim_win_set_config(win, vim.tbl_extend("force", config, { border = "none" }))
            pcall(vim.api.nvim_win_set_option, win, "winblend", 0)
        end

        local notify = require("notify")
        notify.setup(opts)
        vim.notify = notify
    end,
}
