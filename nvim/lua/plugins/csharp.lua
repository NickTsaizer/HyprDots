return {
    {
        "OmniSharp/omnisharp-vim",
        ft = { "cs", "csx" },
        init = function()
            vim.g.OmniSharp_server_stdio = 1
            vim.g.OmniSharp_start_without_solution = 1
            local omnisharp_bin = vim.fn.exepath("omnisharp")
            if omnisharp_bin ~= "" then
                vim.g.OmniSharp_server_path = omnisharp_bin
            end
            vim.api.nvim_create_autocmd("FileType", {
                pattern = { "cs", "csx" },
                callback = function()
                    if vim.fn.exists(":OmniSharpStart") == 2 then
                        vim.cmd("silent! OmniSharpStart")
                    end
                end,
            })
        end,
    },
}
