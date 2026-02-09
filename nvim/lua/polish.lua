-- if true then return end -- WARN: REMOVE THIS LINE TO ACTIVATE THIS FILE

-- This will run last in the setup process.
-- This is just pure lua so anything that doesn't
-- fit in the normal config locations above can go here
-- vim.g.gruvbox_baby_transparent_mode = 1

-- Ensure Node can find user-level global modules (for :checkhealth providers)
local node_path = "/home/nick/.local/lib/node_modules"
if vim.env.NODE_PATH then
  if not vim.env.NODE_PATH:find(node_path, 1, true) then
    vim.env.NODE_PATH = node_path .. ":" .. vim.env.NODE_PATH
  end
else
  vim.env.NODE_PATH = node_path
end

-- Quiet Neovim 0.11 LSP deprecation notices until plugins migrate.
do
    local lsp = vim.lsp
    if lsp and lsp.get_clients and lsp.get_active_clients and not lsp._active_clients_shimmed then
        lsp._active_clients_shimmed = true
        lsp.get_active_clients = function(opts)
            return lsp.get_clients(opts)
        end
    end
end

vim.opt.scrolloff = 8
vim.opt.mouse = "a" -- allow clicking in floating menus/pickers
vim.opt.swapfile = false
vim.g.mapleader = " "

local log_parser = require("log_parser")
local dap = require("dap")

local function find_workspace_binary()
    local cwd = vim.fn.getcwd()
    local project = vim.fn.fnamemodify(cwd, ":t")
    local project_l = project:lower()
    local found = vim.fs.find(function(name, path)
        if name:lower() ~= project_l then return false end
        local full = path .. "/" .. name
        return vim.fn.executable(full) == 1 or vim.fn.filereadable(full) == 1
    end, {
        path = cwd,
        type = "file",
        limit = 1,
        upward = false,
    })

    if #found > 0 then return found[1] end

    return project
end

local function pick_project_process()
    return require("dap.utils").pick_process({ filter = vim.fn.fnamemodify(vim.fn.getcwd(), ":t") })
end

dap.adapters.gdb = {
    type = "executable",
    command = "gdb",
    args = { "--interpreter=dap", "--eval-command", "set print pretty on" },
}

local gdb_setup_commands = {
    {
        text = "-enable-pretty-printing",
        description = "enable pretty printing",
        ignoreFailures = false,
    },
}

dap.configurations.jai = {
    {
        name = "Launch",
        type = "gdb",
        request = "launch",
        program = find_workspace_binary,
        args = {}, -- provide arguments if needed
        cwd = "${workspaceFolder}",
        stopAtBeginningOfMainSubprogram = false,
        stopAtEntry = true,
        setupCommands = gdb_setup_commands,
    },
    {
        name = "Attach",
        type = "gdb",
        request = "attach",
        processId = pick_project_process,
        cwd = "${workspaceFolder}",
        program = find_workspace_binary,
        setupCommands = gdb_setup_commands,
    },
}

local c_cpp_configurations = {
    {
        name = "Launch (C/C++)",
        type = "gdb",
        request = "launch",
        program = find_workspace_binary,
        args = {},
        cwd = "${workspaceFolder}",
        stopAtBeginningOfMainSubprogram = false,
        stopAtEntry = false,
        setupCommands = gdb_setup_commands,
    },
    {
        name = "Attach (C/C++)",
        type = "gdb",
        request = "attach",
        processId = pick_project_process,
        cwd = "${workspaceFolder}",
        program = find_workspace_binary,
        setupCommands = gdb_setup_commands,
    },
}

dap.configurations.c = vim.deepcopy(c_cpp_configurations)
dap.configurations.cpp = vim.deepcopy(c_cpp_configurations)

vim.opt.tabstop = 4
vim.opt.shiftwidth = 4
vim.opt.softtabstop = 4
vim.opt.expandtab = true
vim.opt.smartindent = true
vim.opt.autoindent = true

vim.api.nvim_create_autocmd({"BufRead","BufNewFile","FileType"}, {
  pattern = "*",
  callback = function()
    vim.bo.tabstop = 4
    vim.bo.shiftwidth = 4
    vim.bo.softtabstop = 4
    vim.bo.expandtab = true
  end,
})

vim.api.nvim_create_autocmd("FileType", {
  pattern = "make",
  callback = function()
    vim.bo.expandtab = false
    vim.bo.tabstop = 8
    vim.bo.shiftwidth = 8
  end,
})

--vim.opt.whichwrap:append({ "<", ">", "[", "]", "h", "l" })

vim.api.nvim_create_user_command("LogQuickfix", function()
    log_parser.to_quickfix()
end, { desc = "Parse file references in current buffer into the quickfix list" })

vim.api.nvim_create_user_command("LogJump", function()
    log_parser.jump()
end, { desc = "Jump to the file reference on the current line" })

vim.keymap.set("n", "<leader>lq", log_parser.to_quickfix, { desc = "Parse log buffer into quickfix" })
vim.keymap.set("n", "<leader>lj", log_parser.jump, { desc = "Jump to log file reference" })

-- Disable problematic providers to avoid warnings
vim.g.loaded_perl_provider = 0

vim.opt.cursorline = true
vim.opt.cursorlineopt = "both"
vim.api.nvim_set_hl(0, "CursorLineSign", { link = "CursorLine" }) -- keep git signs aligned with active line highlight

-- Avoid errors when LSP clients exit while pending requests are canceled (e.g., crashy servers).
do
    local orig_buf_request = vim.lsp.buf_request
    if not vim.g._lsp_safe_cancel then
        vim.g._lsp_safe_cancel = true
        vim.lsp.buf_request = function(bufnr, method, params, handler, on_unsupported)
            local client_request_ids, _ = orig_buf_request(bufnr, method, params, handler, on_unsupported)
            local function safe_cancel()
                for client_id, request_id in pairs(client_request_ids or {}) do
                    local client = vim.lsp.get_client_by_id(client_id)
                    if client and client.requests[request_id] then
                        client:cancel_request(request_id)
                    end
                end
            end
            return client_request_ids, safe_cancel
        end
    end
end

-- Enable LSP inlay hints when supported.
vim.api.nvim_create_augroup("InlayHintsAuto", { clear = true })
vim.api.nvim_create_autocmd("LspAttach", {
    group = "InlayHintsAuto",
    callback = function(args)
        local client = vim.lsp.get_client_by_id(args.data.client_id)
        if not client or not client.server_capabilities.inlayHintProvider then
            return
        end

        local bufnr = args.buf
        local ih = vim.lsp.inlay_hint
        if not ih then return end

        local function safe_disable(buf)
            local ok = pcall(ih.enable, buf, false)
            if not ok then
                pcall(ih.enable, false, { bufnr = buf })
            end
        end

        safe_disable(bufnr)
    end,
})
