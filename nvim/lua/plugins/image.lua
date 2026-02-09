local function choose_backend()
    local term = (vim.env.TERM or ""):lower()
    if term:find("kitty", 1, true) or vim.env.KITTY_WINDOW_ID then
        return "kitty"
    end
    if vim.fn.executable("ueberzug") == 1 or vim.fn.executable("ueberzugpp") == 1 then
        return "ueberzug"
    end
    if vim.fn.has("mac") == 1 and vim.env.TERM_PROGRAM == "WezTerm" then
        return "wezterm"
    end
    return nil
end

local backend = choose_backend()

---@type LazySpec
return {
    {
        "3rd/image.nvim",
        enabled = backend ~= nil,
        ft = {
            "image",
            "png",
            "jpg",
            "jpeg",
            "gif",
            "bmp",
            "svg",
            "webp",
            "markdown",
            "norg",
            "quarto",
            "typst",
            "man",
            "help",
        },
        dependencies = { "nvim-lua/plenary.nvim" },
        opts = {
            backend = backend or "kitty",
            integrations = {
                markdown = {
                    enabled = true,
                    clear_in_insert_mode = true,
                    download_remote_images = true,
                    only_render_image_at_cursor = true,
                },
                neorg = { enabled = true },
                typst = { enabled = true },
                man = { enabled = true },
            },
            max_width_window_percentage = 80,
            max_height_window_percentage = 80,
            kitty_method = "normal",
        },
    },
}
