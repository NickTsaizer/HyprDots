return {
    "https://git.sr.ht/~whynothugo/lsp_lines.nvim",
    config = function()
        require("lsp_lines").setup()
        vim.diagnostic.config({
            virtual_lines = true,
            virtual_text = false,
        })

        local function soften_virtual_diagnostics()
            local function as_rgb(num)
                if not num then return nil end
                return {
                    r = bit.rshift(num, 16),
                    g = bit.band(bit.rshift(num, 8), 0xFF),
                    b = bit.band(num, 0xFF),
                }
            end

            local function mix_colors(fg, bg, alpha)
                local orig = fg
                fg, bg = as_rgb(fg), as_rgb(bg)
                if not fg then return nil end
                if not bg then return orig end
                local r = math.floor(fg.r * alpha + bg.r * (1 - alpha) + 0.5)
                local g = math.floor(fg.g * alpha + bg.g * (1 - alpha) + 0.5)
                local b = math.floor(fg.b * alpha + bg.b * (1 - alpha) + 0.5)
                return tonumber(string.format("0x%02x%02x%02x", r, g, b))
            end

            local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false }) or {}
            local normal_nc = vim.api.nvim_get_hl(0, { name = "NormalNC", link = false }) or {}
            local bg_fallback = normal.bg or normal_nc.bg or 0x282828 -- default to a dark gruvbox-ish background when transparent

            local groups = {
                -- Built-in virtual text highlights (also used by lsp_lines rendering)
                "DiagnosticVirtualTextError",
                "DiagnosticVirtualTextWarn",
                "DiagnosticVirtualTextInfo",
                "DiagnosticVirtualTextHint",
                -- Extra groups to cover potential virtual line-specific highlights
                "DiagnosticVirtualLineError",
                "DiagnosticVirtualLineWarn",
                "DiagnosticVirtualLineInfo",
                "DiagnosticVirtualLineHint",
            }

            for _, group in ipairs(groups) do
                local hl = vim.api.nvim_get_hl(0, { name = group, link = false })
                if next(hl) == nil then
                    -- Fallback: clone the VirtualText version if the Line variant is missing
                    local base = group:gsub("Line", "Text")
                    hl = vim.api.nvim_get_hl(0, { name = base, link = true }) or {}
                end

                local fg = hl.fg
                if type(fg) == "number" then
                    fg = mix_colors(fg, bg_fallback, 0.6) or fg -- ~60% opacity toward buffer background
                elseif type(fg) ~= "string" then
                    fg = nil
                end

                vim.api.nvim_set_hl(0, group, {
                    fg = fg,
                    bg = "NONE",
                    blend = 40, -- ~40% transparency for floating/GUI contexts to align with ~60% opacity
                })
            end
        end

        soften_virtual_diagnostics()
        vim.api.nvim_create_autocmd("ColorScheme", {
            callback = soften_virtual_diagnostics,
        })
    end,
}
