return {
    "mfussenegger/nvim-dap",
    event = "VeryLazy",
    dependencies = {
        "rcarriga/nvim-dap-ui",
        "nvim-neotest/nvim-nio",
        "jay-babu/mason-nvim-dap.nvim",
        "theHamsta/nvim-dap-virtual-text",
    },
    config = function()
        local dap = require("dap")

        dap.listeners.after.event_initialized["dap_gdb_pretty_print"] = function()
            local session = dap.session()
            if not session then return end

            local config = session.config or {}
            if config.type ~= "gdb" then return end

            session:request("evaluate", { expression = "-enable-pretty-printing", context = "repl" })
        end
    end,
}
