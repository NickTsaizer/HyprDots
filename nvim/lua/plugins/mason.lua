-- Customize Mason tooling installs

---@type LazySpec
return {
    {
        "WhoIsSethDaniel/mason-tool-installer.nvim",
        opts = {
            -- Make sure to use the names found in `:Mason`
            ensure_installed = {
                -- language servers
                "clangd",
                "cmake-language-server",
                "json-lsp",
                "lua-language-server",
                "qmlls",

                -- formatters and linters
                "stylua",

                -- debuggers
                "codelldb",
                "cpptools",
                "debugpy",

                -- other tools
                "tree-sitter-cli",
            },
        },
    },
}
