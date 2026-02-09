local community_enabled = vim.g.enable_community_modules == true

if not community_enabled then
    return {}
end

-- AstroCommunity: import any community modules here
-- We import this file in `lazy_setup.lua` before the `plugins/` folder.
-- This guarantees that the specs are processed before any user plugins.

---@type LazySpec
return {
    "AstroNvim/astrocommunity",
    { import = "astrocommunity.recipes.heirline-mode-text-statusline" },
    -- { import = "astrocommunity.colorscheme.gruvbox-baby" },
    -- import/override with your plugins folder
}
