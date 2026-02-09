local colorizer_enabled = vim.g.enable_colorizer_plugin == true

if not colorizer_enabled then
    return {}
end

---@type LazySpec
return {
    "catgoose/nvim-colorizer.lua",
    event = "BufReadPre",
    opts = {
        filetypes = { "*" },
        user_default_options = {
            names = false,
        },
    },
}
