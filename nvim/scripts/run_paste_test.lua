-- Minimal headless paste test using yanky and our paste mapping semantics.
-- Uses only yanky/plenary runtime to avoid full config autocommands.

vim.o.swapfile = false
vim.opt.clipboard = ""

local function add_rtp(path)
    vim.opt.rtp:append(path)
    package.path = table.concat({
        path .. "/lua/?.lua",
        path .. "/lua/?/init.lua",
        package.path,
    }, ";")
end

local function setup_runtime()
    local lazy_root = vim.fn.stdpath("data") .. "/lazy"
    add_rtp(lazy_root .. "/plenary.nvim")
    add_rtp(lazy_root .. "/yanky.nvim")
    vim.cmd.runtime({ args = { "plugin/plenary.vim" } })
    vim.cmd.runtime({ args = { "plugin/init.lua" } })

    -- No-op clipboard to avoid Wayland errors in headless runs.
    vim.g.clipboard = {
        name = "noop",
        copy = { ["+"] = { "cat" }, ["*"] = { "cat" } },
        paste = { ["+"] = { "cat" }, ["*"] = { "cat" } },
    }

    local spec = dofile("lua/plugins/paste.lua")
    spec.config()
end

local function write_cases()
    local lines = {
        "alpha beta",
        "INSERT alpha beta",
        "",
        "gamma",
        "gammaTAIL",
        "",
        "left right",
        "left MID right",
        "",
        "anchor line",
        "multi line 1",
        "",
    }
    vim.fn.writefile(lines, "tests/paste_cases.txt")
    vim.fn.writefile(lines, "tests/paste_results.txt")
end

local function set_reg(text, regtype)
    local type_arg = regtype or "v"
    vim.fn.setreg("+", text, type_arg)
    vim.fn.setreg('"', text, type_arg)
end

local function paste_case(pattern, col_func, reg, regtype, debug_logs)
    vim.cmd.normal({ args = { "gg" } })
    local line = vim.fn.search(pattern, "nw")
    if line == 0 then
        error("Pattern not found: " .. pattern)
    end

    set_reg(reg, regtype or "v")
    local line_text = vim.fn.getline(line)
    local target_col = col_func(line_text, line) or 0
    local line_len = #line_text
    local at_line_end = target_col >= line_len
    local set_col = math.min(target_col, line_len)
    vim.api.nvim_win_set_cursor(0, { line, set_col })
    local before = not at_line_end

    local cmd
    if regtype == "V" or reg:find("\n") then
        cmd = before and "[p" or "]p"
    else
        cmd = before and "P" or "p"
    end
    vim.cmd.normal({ args = { cmd }, bang = true })

    local after = vim.fn.getline(line)
    table.insert(debug_logs, string.format("Case '%s' -> %s", pattern, after))
end

local function run_cases(debug_logs)
    vim.cmd.edit("tests/paste_results.txt")

    paste_case("^alpha beta$", function()
        return 0
    end, "INSERT ", "v", debug_logs)

    paste_case("^gamma$", function(text)
        return #text
    end, "TAIL", "v", debug_logs)

    paste_case("^left right$", function()
        return #"left "
    end, "MID ", "v", debug_logs)

    paste_case("^anchor line$", function()
        return 0
    end, "multi line 1\nmulti line 2\n", "V", debug_logs)

    vim.cmd.write()
end

local function expected_lines()
    return {
        "INSERT alpha beta",
        "INSERT alpha beta",
        "",
        "gammaTAIL",
        "gammaTAIL",
        "",
        "left MID right",
        "left MID right",
        "",
        "multi line 1",
        "multi line 2",
        "anchor line",
        "multi line 1",
        "",
    }
end

local function verify()
    local expected = expected_lines()
    local actual = vim.fn.readfile("tests/paste_results.txt")

    if #expected ~= #actual then
        error("Line count mismatch: expected " .. #expected .. " got " .. #actual)
    end
    for i, exp in ipairs(expected) do
        if actual[i] ~= exp then
            error(string.format("Mismatch at line %d: expected '%s' got '%s'", i, exp, actual[i]))
        end
    end
end

local function main()
    setup_runtime()
    write_cases()
    local debug_logs = {}
    run_cases(debug_logs)
    vim.fn.writefile(debug_logs, "tests/paste_debug.log")
    verify()
    vim.cmd.qall()
end

local ok, err = xpcall(main, function(e)
    return debug.traceback(e, 2)
end)

if not ok then
    local actual = vim.fn.filereadable("tests/paste_results.txt") == 1 and vim.fn.readfile("tests/paste_results.txt") or {}
    local lines = { tostring(err), "", "Actual file content:" }
    vim.list_extend(lines, actual)
    vim.fn.writefile(lines, "tests/paste_error.log")
    vim.cmd({ cmd = "cquit", count = 1 })
end
