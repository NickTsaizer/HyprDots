local M = {}

local ffi_ok, ffi = pcall(require, "ffi")

if ffi_ok then
    ffi.cdef([[
        typedef unsigned char uint8_t;
        typedef unsigned int uint32_t;
        typedef unsigned long long uint64_t;
        typedef union { float f; uint32_t u; } flt_union;
        typedef union { double d; uint64_t u; } dbl_union;
        float strtof(const char *nptr, char **endptr);
        double strtod(const char *nptr, char **endptr);
        long double strtold(const char *nptr, char **endptr);
    ]])
end

local function trim_text(text)
    return vim.trim(text or "")
end

local function detect_format(text)
    local s = trim_text(text)
    if s:match("^0[hH][0-9A-Fa-f_]+$") then
        return "hex"
    end
    if s:match("^[+-]?%d*%.?%d+[eE][+-]?%d+$") then
        return "scientific"
    end
    if s:match("^[+-]?%d*%.?%d+$") then
        return "normal"
    end
    return nil
end

local function format_scientific(num, precision)
    if precision == "float" then
        return string.format("%.9e", num)
    end
    return string.format("%.17e", num)
end

local function format_normal(num, precision)
    if precision == "float" then
        local s = string.format("%.9f", num)
        s = s:gsub("(%..-)0+$", "%1")
        s = s:gsub("%.$", "")
        if s == "-0" then s = "0" end
        return s
    end

    local s = string.format("%.17f", num)
    if s == "-0.00000000000000000" then
        s = "0.00000000000000000"
    end
    return s
end

local function format_hex(num, precision)
    if not ffi_ok then return nil end
    if precision == "float" then
        local u = ffi.new("flt_union")
        u.f = num
        local bytes = ffi.new("uint8_t[4]")
        ffi.copy(bytes, u, 4)
        local parts = {}
        for i = 3, 0, -1 do
            parts[#parts + 1] = string.format("%02X", bytes[i])
        end
        local raw = table.concat(parts)
        local grouped = table.concat({
            raw:sub(1, 4),
            raw:sub(5, 8),
        }, "_")
        return "0h" .. grouped
    end

    local u = ffi.new("dbl_union")
    u.d = num
    local bytes = ffi.new("uint8_t[8]")
    ffi.copy(bytes, u, 8)
    local parts = {}
    for i = 7, 0, -1 do
        parts[#parts + 1] = string.format("%02X", bytes[i])
    end
    local raw = table.concat(parts)
    local grouped = table.concat({
        raw:sub(1, 4),
        raw:sub(5, 8),
        raw:sub(9, 12),
        raw:sub(13, 16),
    }, "_")
    return "0h" .. grouped
end

local function parse_hex_to_number(text)
    if not ffi_ok then return nil end
    local cleaned = trim_text(text):gsub("^0[hH]", ""):gsub("_", "")
    cleaned = cleaned:upper()
    if cleaned == "" or #cleaned > 16 or cleaned:match("[^0-9A-F]") then
        return nil
    end
    if #cleaned <= 8 then
        cleaned = string.rep("0", 8 - #cleaned) .. cleaned
        local bytes = ffi.new("uint8_t[4]")
        for i = 0, 3 do
            local idx = i * 2 + 1
            local hex = cleaned:sub(idx, idx + 1)
            local value = tonumber(hex, 16)
            if not value then return nil end
            bytes[3 - i] = value
        end
        local u = ffi.new("flt_union")
        ffi.copy(u, bytes, 4)
        return u.f, "float"
    end

    cleaned = string.rep("0", 16 - #cleaned) .. cleaned
    local bytes = ffi.new("uint8_t[8]")
    for i = 0, 7 do
        local idx = i * 2 + 1
        local hex = cleaned:sub(idx, idx + 1)
        local value = tonumber(hex, 16)
        if not value then return nil end
        bytes[7 - i] = value
    end
    local u = ffi.new("dbl_union")
    ffi.copy(u, bytes, 8)
    return u.d, "double"
end

local function cast_float32(num)
    if not ffi_ok then return num end
    local u = ffi.new("flt_union")
    u.f = num
    return u.f
end

local function parse_decimal(text, precision)
    local s = trim_text(text)
    if not ffi_ok then
        return tonumber(s)
    end

    if precision == "float" and ffi.C.strtof then
        return tonumber(ffi.C.strtof(s, nil))
    end

    if ffi.C.strtold then
        local ok, ld = pcall(ffi.C.strtold, s, nil)
        if ok then
            local d = ffi.cast("double", ld)
            return tonumber(d)
        end
    end

    return tonumber(ffi.C.strtod(s, nil))
end

local function significant_digits(text)
    local s = trim_text(text):gsub("^[+-]", "")
    s = s:gsub("[eE][+-]?%d+$", "")
    s = s:gsub("%.", "")
    s = s:gsub("^0+", "")
    if s == "" then return 1 end
    return #s
end

local function detect_precision(text)
    local s = trim_text(text)
    if s:match("^0[hH][0-9A-Fa-f_]+$") then
        local cleaned = s:gsub("^0[hH]", ""):gsub("_", "")
        if #cleaned <= 8 then return "float" end
        return "double"
    end
    if significant_digits(s) <= 10 then
        return "float"
    end
    return "double"
end

local function convert_text(text, precision_override)
    local fmt = detect_format(text)
    if not fmt then
        return nil, "Unrecognized float format"
    end

    if fmt == "hex" then
        local num, precision = parse_hex_to_number(text)
        if not num then return nil, "Invalid hex float" end
        return format_normal(num, precision)
    end

    local precision = precision_override or detect_precision(text)
    local num = parse_decimal(text, precision)
    if not num then return nil, "Invalid numeric value" end

    if fmt == "normal" then
        if precision == "float" then
            num = cast_float32(num)
        end
        return format_scientific(num, precision)
    end

    if precision == "float" then
        num = cast_float32(num)
    end
    local hex = format_hex(num, precision)
    if not hex then return nil, "Hex conversion requires LuaJIT ffi" end
    return hex
end

local function get_visual_selection()
    local start_pos = vim.fn.getpos("'<")
    local end_pos = vim.fn.getpos("'>")
    if start_pos[2] == 0 or end_pos[2] == 0 then
        return nil
    end

    local srow, scol = start_pos[2] - 1, start_pos[3] - 1
    local erow, ecol = end_pos[2] - 1, end_pos[3] - 1
    if srow > erow or (srow == erow and scol > ecol) then
        srow, erow = erow, srow
        scol, ecol = ecol, scol
    end

    local lines = vim.api.nvim_buf_get_text(0, srow, scol, erow, ecol + 1, {})
    return {
        text = table.concat(lines, "\n"),
        srow = srow,
        scol = scol,
        erow = erow,
        ecol = ecol,
    }
end

local function replace_selection(selection, replacement)
    vim.api.nvim_buf_set_text(
        0,
        selection.srow,
        selection.scol,
        selection.erow,
        selection.ecol + 1,
        { replacement }
    )
end

local function find_float_at_cursor()
    local row, col = unpack(vim.api.nvim_win_get_cursor(0))
    local line = vim.api.nvim_buf_get_lines(0, row - 1, row, true)[1] or ""
    local patterns = {
        "0[hH][0-9A-Fa-f_]+",
        "[+-]?%d*%.?%d+[eE][+-]?%d+",
        "[+-]?%d*%.?%d+",
    }

    for _, pat in ipairs(patterns) do
        local idx = 1
        while true do
            local s, e = line:find(pat, idx)
            if not s then break end
            local s0, e0 = s - 1, e - 1
            if col >= s0 and col <= e0 then
                return {
                    text = line:sub(s, e),
                    srow = row - 1,
                    scol = s0,
                    erow = row - 1,
                    ecol = e0,
                }
            end
            idx = e + 1
        end
    end
    return nil
end

local function hover_text_from_contents(contents)
    if type(contents) == "string" then return contents end
    if type(contents) == "table" then
        if contents.value then return contents.value end
        if contents.kind and contents.value then return contents.value end
        local parts = {}
        for _, item in ipairs(contents) do
            if type(item) == "string" then
                parts[#parts + 1] = item
            elseif type(item) == "table" and item.value then
                parts[#parts + 1] = item.value
            end
        end
        return table.concat(parts, "\n")
    end
    return ""
end

local function lsp_precision_at_pos(row, col)
    local clients = vim.lsp.get_clients({ bufnr = 0 })
    local hover_client = nil
    for _, client in ipairs(clients) do
        if client.supports_method and client:supports_method("textDocument/hover") then
            hover_client = client
            break
        end
    end
    if not hover_client then return nil end

    local encoding = hover_client.offset_encoding or "utf-16"
    local params = vim.lsp.util.make_position_params(0, encoding)
    params.position.line = row
    params.position.character = col
    local responses = vim.lsp.buf_request_sync(0, "textDocument/hover", params, 200)
    if not responses then return nil end

    local text = ""
    for _, res in pairs(responses) do
        if res and res.result and res.result.contents then
            local chunk = hover_text_from_contents(res.result.contents)
            if chunk ~= "" then
                text = text .. "\n" .. chunk
            end
        end
    end

    text = text:lower()
    if text:find("float64", 1, true) or text:find("f64", 1, true) then
        return "double"
    end
    if text:find("float32", 1, true) or text:find("f32", 1, true) then
        return "float"
    end
    if text:find("double", 1, true) then
        return "double"
    end
    if text:find("float", 1, true) then
        return "float"
    end
    return nil
end

local function precision_from_lsp(selection)
    local row, col
    if selection then
        row, col = selection.srow, selection.scol
    else
        local cur = vim.api.nvim_win_get_cursor(0)
        row, col = cur[1] - 1, cur[2]
    end
    return lsp_precision_at_pos(row, col)
end

function M.change_notation(opts)
    local text = opts.args or ""
    local selection = nil

    if text == "" then
        selection = get_visual_selection()
        if not selection then
            selection = find_float_at_cursor()
            if not selection then
                vim.notify("Select a float, place cursor on it, or pass one as an argument", vim.log.levels.WARN)
                return
            end
        end
        if selection.text:find("\n", 1, true) then
            vim.notify("Selection must be a single float", vim.log.levels.WARN)
            return
        end
        text = selection.text
    end

    local precision_override = precision_from_lsp(selection)
    local converted, err = convert_text(text, precision_override)
    if not converted then
        vim.notify(err or "Conversion failed", vim.log.levels.WARN)
        return
    end

    if selection then
        replace_selection(selection, converted)
    else
        vim.notify(converted, vim.log.levels.INFO)
    end
end

function M.setup()
    vim.api.nvim_create_user_command("ChangeNotation", function(opts)
        M.change_notation(opts)
    end, {
        nargs = "?",
        range = true,
        desc = "Cycle float notation: normal -> scientific -> hex -> normal",
    })
end

return M
