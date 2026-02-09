local function parse_prompt(prompt)
    local find_text, replace_text = (prompt or ""):match("^(.-)%s*%-%>%s*(.*)$")

    find_text = vim.trim(find_text or "")
    replace_text = replace_text or ""

    if find_text == "" then
        return nil, nil
    end

    return find_text, replace_text
end

local function is_word_char(char)
    return char ~= nil and char:match("[%w_]")
end

local function is_whole_word(line, start_idx, end_idx)
    local before = start_idx > 1 and line:sub(start_idx - 1, start_idx - 1) or nil
    local after = line:sub(end_idx + 1, end_idx + 1)

    if is_word_char(before) or is_word_char(after) then
        return false
    end

    return true
end

local function resolve_match_col(entry, find_text, line_text)
    if not find_text or find_text == "" then
        return nil
    end

    local col = math.max((entry.col or 1) - 1, 0)
    local match_at_col = line_text:sub(col + 1, col + #find_text)

    if match_at_col ~= find_text then
        local fallback = line_text:find(find_text, 1, true)
        if not fallback then
            return nil
        end
        return fallback - 1
    end

    return col
end

local function build_buffer_finder(bufnr)
    local finders = require("telescope.finders")

    return finders.new_dynamic({
        fn = function(prompt)
            local find_text = parse_prompt(prompt)
            if not find_text then
                return {}
            end

            local filename = vim.api.nvim_buf_get_name(bufnr)
            local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
            local results = {}

            for lnum, line in ipairs(lines) do
                local start_col = 1

                while true do
                    local s, e = line:find(find_text, start_col, true)
                    if not s then
                        break
                    end

                    results[#results + 1] = {
                        filename = filename,
                        bufnr = bufnr,
                        lnum = lnum,
                        col = s,
                        text = line
                    }

                    start_col = e + 1
                end
            end

            return results
        end,
        entry_maker = function(item)
            if not item then
                return nil
            end

            local display_path = item.filename ~= "" and vim.fn.fnamemodify(item.filename, ":.") or "[No Name]"

            return {
                value = item,
                ordinal = display_path .. " " .. item.text,
                display = string.format("%s:%d:%d %s", display_path, item.lnum, item.col, item.text),
                filename = item.filename,
                bufnr = item.bufnr,
                lnum = item.lnum,
                col = item.col,
                text = item.text
            }
        end
    })
end

local function build_project_finder(cwd)
    local finders = require("telescope.finders")

    return finders.new_job(function(prompt)
        local find_text = parse_prompt(prompt)
        if not find_text then
            return nil
        end

        return {
            "rg",
            "--no-heading",
            "--color=never",
            "--with-filename",
            "--line-number",
            "--column",
            "--fixed-strings",
            "--case-sensitive",
            "--no-follow",
            find_text,
            ".",
        }
    end, function(line)
        local filename, lnum, col, text = line:match("^(.-):(%d+):(%d+):(.*)$")
        if not filename then
            return nil
        end

        local display_path = filename ~= "" and vim.fn.fnamemodify(filename, ":.") or filename

        return {
            value = line,
            ordinal = display_path .. " " .. text,
            display = string.format("%s:%s:%s %s", display_path, lnum, col, text),
            filename = filename,
            lnum = tonumber(lnum),
            col = tonumber(col),
            text = text
        }
    end, nil, cwd)
end

local preview_ns = vim.api.nvim_create_namespace("find_replace_preview")

local function get_entry_lines(entry, start_line, end_line)
    start_line = math.max(start_line, 1)
    end_line = math.max(end_line, start_line)

    local lstart = start_line - 1
    local lend = end_line
    local bufnr = entry.bufnr
    local total_lines = nil

    if bufnr and vim.api.nvim_buf_is_loaded(bufnr) then
        total_lines = vim.api.nvim_buf_line_count(bufnr)
        lstart = math.max(lstart, 0)
        lend = math.min(lend, total_lines)
        return vim.api.nvim_buf_get_lines(bufnr, lstart, lend, false), start_line, end_line, total_lines
    end

    if entry.filename and entry.filename ~= "" then
        local ok, lines = pcall(vim.fn.readfile, entry.filename)
        if ok then
            total_lines = #lines
            start_line = math.max(start_line, 1)
            end_line = math.min(end_line, total_lines)
            local slice = {}
            for i = start_line, end_line do
                if lines[i] then
                    slice[#slice + 1] = lines[i]
                end
            end
            return slice, start_line, end_line, total_lines
        end
    end

    return {}, start_line, end_line, total_lines
end

local function replacement_preview()
    local previewers = require("telescope.previewers")
    local action_state = require("telescope.actions.state")
    local preview_utils = require("telescope.previewers.utils")

    local function add_hl(bufnr, line, start_col, end_col, group)
        if not end_col or not start_col or end_col <= start_col then
            return
        end
        pcall(vim.api.nvim_buf_set_extmark, bufnr, preview_ns, line, start_col, {
            end_col = end_col,
            hl_group = group,
            priority = 200
        })
    end

    return previewers.new_buffer_previewer({
        title = "Replace Preview",
        define_preview = function(self, entry, _)
            if not entry then
                return
            end

            local prompt = action_state.get_current_line()
            local find_text, replace_text = parse_prompt(prompt)
            local lnum = math.max(entry.lnum or 1, 1)
            local win_height = (self.state.winid and vim.api.nvim_win_is_valid(self.state.winid))
                and vim.api.nvim_win_get_height(self.state.winid) or 10
            local desired = math.max(win_height, 4)
            local context_before = math.floor((desired - 1) / 2)
            local context_after = desired - context_before - 1

            local start_line = lnum - context_before
            local end_line = lnum + context_after
            local lines, actual_start, actual_end, total_lines = get_entry_lines(entry, start_line, end_line)

            start_line = actual_start or start_line
            end_line = actual_end or end_line

            if total_lines and (end_line - start_line + 1) < desired then
                local missing = desired - (end_line - start_line + 1)
                local extend_after = math.floor(missing / 2)
                local extend_before = missing - extend_after

                start_line = math.max(1, start_line - extend_before)
                end_line = math.min(total_lines, end_line + extend_after)
                lines, actual_start, actual_end = get_entry_lines(entry, start_line, end_line)
                start_line = actual_start or start_line
                end_line = actual_end or end_line
            end

            if #lines == 0 and entry.text then
                lines = { entry.text }
                start_line = lnum
                end_line = lnum
            end

            local line_idx = (lnum - start_line) + 1
            local original = lines[line_idx] or entry.text or ""
            local match_col = resolve_match_col(entry, find_text, original)

            local replaced = original
            local replace_val = replace_text or ""
            if find_text and find_text ~= "" and match_col then
                local prefix = original:sub(1, match_col)
                local suffix = original:sub(match_col + #find_text + 1)
                replaced = prefix .. replace_val .. suffix
            end

            local preview_lines = {}
            for i = 1, line_idx - 1 do
                preview_lines[#preview_lines + 1] = lines[i]
            end

            local orig_line_no = #preview_lines + 1
            preview_lines[orig_line_no] = original
            local replaced_line_no = orig_line_no + 1
            preview_lines[replaced_line_no] = replaced

            for i = line_idx + 1, #lines do
                preview_lines[#preview_lines + 1] = lines[i]
            end

            vim.api.nvim_buf_set_option(self.state.bufnr, "modifiable", true)
            vim.api.nvim_buf_set_lines(self.state.bufnr, 0, -1, false, preview_lines)
            vim.api.nvim_buf_set_option(self.state.bufnr, "modifiable", false)

            vim.api.nvim_buf_clear_namespace(self.state.bufnr, preview_ns, 0, -1)

            local filetype = vim.filetype.match({ filename = entry.filename }) or vim.bo[self.state.bufnr].filetype
            if filetype and filetype ~= "" then
                preview_utils.highlighter(self.state.bufnr, filetype)
            end

            -- Dim the original line
            add_hl(self.state.bufnr, orig_line_no - 1, 0, #original, "Comment")

            if find_text and find_text ~= "" and match_col then
                add_hl(self.state.bufnr, orig_line_no - 1, match_col, match_col + #find_text, "DiffDelete")
                add_hl(self.state.bufnr, replaced_line_no - 1, match_col, match_col + #replace_val, "DiffAdd")
            end
        end
    })
end

local function find_replace_sorter()
    local sorters = require("telescope.sorters")

    return sorters.Sorter:new({
        scoring_function = function() return 0 end,
        highlighter = function() return {} end,
    })
end

local function replace_at_entry(entry, find_text, replace_text)
    if not entry or not find_text then
        return
    end

    local bufnr = entry.bufnr

    if not bufnr or bufnr < 1 then
        if not entry.filename or entry.filename == "" then
            return
        end

        bufnr = vim.fn.bufadd(entry.filename)
    end

    if not vim.api.nvim_buf_is_loaded(bufnr) then
        vim.fn.bufload(bufnr)
    end

    local line = math.max((entry.lnum or 1) - 1, 0)
    local col = math.max((entry.col or 1) - 1, 0)
    local line_text = vim.api.nvim_buf_get_lines(bufnr, line, line + 1, false)[1] or ""
    local match_col = resolve_match_col(entry, find_text, line_text)

    if match_col == nil then
        vim.notify("Original text not found at target location", vim.log.levels.WARN)
        return
    end

    vim.api.nvim_buf_set_text(bufnr, line, match_col, line, match_col + #find_text, { replace_text })
end

local function find_and_replace(scope)
    local pickers = require("telescope.pickers")
    local conf = require("telescope.config").values
    local actions = require("telescope.actions")
    local action_state = require("telescope.actions.state")

    local finder = scope == "buffer" and build_buffer_finder(vim.api.nvim_get_current_buf()) or build_project_finder(vim.loop.cwd())
    local prompt_title = scope == "buffer" and "Buffer Find → Replace" or "Project Find → Replace"
    local default_prompt = " -> "

    pickers.new({}, {
        prompt_title = prompt_title,
        finder = finder,
        previewer = replacement_preview(),
        sorter = find_replace_sorter(),
        default_text = default_prompt,
        attach_mappings = function(prompt_bufnr, _)
            vim.schedule(function()
                local picker = action_state.get_current_picker(prompt_bufnr)
                if picker and picker.prompt_win then
                    pcall(vim.api.nvim_win_set_cursor, picker.prompt_win, { 1, 0 })
                end
            end)

            local function on_replace()
                local entry = action_state.get_selected_entry()
                local prompt = action_state.get_current_line()
                local find_text, replace_text = parse_prompt(prompt)

                if not entry then
                    vim.notify("Select a match to replace", vim.log.levels.WARN)
                    return
                end

                if not find_text then
                    vim.notify("Use '<find> -> <replace>' in the prompt", vim.log.levels.WARN)
                    return
                end

                replace_at_entry(entry, find_text, replace_text or "")

                local picker = action_state.get_current_picker(prompt_bufnr)
                if picker and picker.refresh then
                    picker:refresh(finder, { reset_prompt = false })
                end
            end

            actions.select_default:replace(on_replace)
            return true
        end
    }):find()
end

local telescope_palette = {
    prompt_bg = "#1d2021",
    results_bg = "#282828",
    preview_bg = "#32302f",
    prompt_title = "#d65d0e",
    results_title = "#a89984",
    preview_title = "#83a598",
    prompt_border = "#1d2021",
    results_border = "#282828",
    preview_border = "#32302f",
    selection_bg = "#3c3836"
}

local telescope_highlight_group = vim.api.nvim_create_augroup("TelescopeCustomHighlights", { clear = true })

local function telescope_path_tail(_, path)
    local tail_len = 48
    if not path or #path <= tail_len then
        return path
    end
    return "..." .. path:sub(#path - (tail_len - 3) + 1)
end

local function vimgrep_no_text_entry_maker(opts)
    local make_entry = require("telescope.make_entry")
    local entry_display = require("telescope.pickers.entry_display")
    local utils = require("telescope.utils")
    local gen = make_entry.gen_from_vimgrep(opts or {})
    local displayer = entry_display.create({
        separator = " ",
        items = {
            { remaining = true },
            { remaining = true },
        },
    })

    return function(line)
        local entry = gen(line)
        if not entry then
            return nil
        end

        local path = utils.transform_path(opts, entry.path or entry.filename or "")
        local lnum = entry.lnum or entry.line or ""
        local col = entry.col or ""
        local dir, file = path:match("^(.*)/([^/]+)$")
        dir = dir and dir ~= "" and (dir .. "/") or ""
        file = file or path
        local loc = lnum ~= "" and string.format("%s:%s", file, lnum) or file
        if col ~= "" then
            loc = string.format("%s:%s", loc, col)
        end

        entry.display = function(e)
            return displayer({
                { dir, dir ~= "" and "Comment" or "TelescopeResultsNormal" },
                { loc, "TelescopeResultsNormal" },
                { e.text or "", "Comment" },
            })
        end
        entry.ordinal = string.format("%s %s", loc, entry.text or "")
        return entry
    end
end

local function apply_telescope_highlights()
    local set_hl = vim.api.nvim_set_hl

    set_hl(0, "TelescopeNormal", { bg = telescope_palette.results_bg })
    set_hl(0, "TelescopeBorder", { fg = telescope_palette.results_bg, bg = telescope_palette.results_bg })

    set_hl(0, "TelescopePromptNormal", { bg = telescope_palette.prompt_bg })
    set_hl(0, "TelescopePromptBorder", { fg = telescope_palette.prompt_border, bg = telescope_palette.prompt_bg })
    set_hl(0, "TelescopePromptTitle", {
        fg = telescope_palette.prompt_bg,
        bg = telescope_palette.prompt_title,
        bold = true
    })
    set_hl(0, "TelescopePromptPrefix", { fg = telescope_palette.prompt_title, bg = telescope_palette.prompt_bg })

    set_hl(0, "TelescopeResultsNormal", { bg = telescope_palette.results_bg })
    set_hl(0, "TelescopeResultsBorder", { fg = telescope_palette.results_border, bg = telescope_palette.results_bg })
    set_hl(0, "TelescopeResultsTitle", { fg = telescope_palette.results_bg, bg = telescope_palette.results_title, bold = true })
    set_hl(0, "TelescopeSelection", { bg = telescope_palette.selection_bg })

    set_hl(0, "TelescopePreviewNormal", { bg = telescope_palette.preview_bg })
    set_hl(0, "TelescopePreviewBorder", { fg = telescope_palette.preview_border, bg = telescope_palette.preview_bg })
    set_hl(0, "TelescopePreviewTitle", { fg = telescope_palette.preview_bg, bg = telescope_palette.preview_title, bold = true })
end

local function remove_telescope_gaps()
    local layout_strategies = require("telescope.pickers.layout_strategies")
    if layout_strategies._no_border_gap then
        return
    end

    local original_horizontal = layout_strategies.horizontal
    local function prompt_position(picker)
        local cfg = picker.layout_config or {}
        local strategy_cfg = cfg[picker.layout_strategy] or {}
        local defaults = require("telescope.config").values
        local default_cfg = defaults.layout_config or {}
        return strategy_cfg.prompt_position or cfg.prompt_position or default_cfg.prompt_position or "bottom"
    end

    layout_strategies.horizontal = function(self, max_columns, max_lines, layout_config)
        local layout = original_horizontal(self, max_columns, max_lines, layout_config)
        if not layout or self.window.border ~= false then
            return layout
        end

        local prompt = layout.prompt
        local results = layout.results
        local preview = layout.preview
        local prompt_pos = prompt_position(self)

        if results and preview then
            results.width = results.width + 1
            if prompt then
                prompt.width = results.width
            end
            preview.col = results.col + results.width
        elseif results and prompt then
            prompt.width = results.width
        end

        if results then
            results.height = results.height + 1
            if prompt_pos == "top" then
                results.line = math.max(results.line - 1, 1)
            end
        end

        if preview and preview.width then
            preview.width = preview.width + 1
        end

        return layout
    end

    layout_strategies._no_border_gap = true
end

return {
    "nvim-telescope/telescope.nvim",
    tag = "0.1.8",
    dependencies = { "nvim-lua/plenary.nvim" },
    opts = function(_, opts)
        local actions = require("telescope.actions")
        opts = opts or {}
        opts.defaults = opts.defaults or {}
        opts.defaults.layout_config = opts.defaults.layout_config or {}
        opts.defaults.layout_config.prompt_position = "top"
        opts.defaults.path_display = opts.defaults.path_display or telescope_path_tail
        opts.pickers = opts.pickers or {}
        local lg_picker = opts.pickers.live_grep or {}
        lg_picker.entry_maker = lg_picker.entry_maker or vimgrep_no_text_entry_maker(opts.defaults)
        opts.pickers.live_grep = lg_picker
        opts.defaults.vimgrep_arguments = {
            "rg",
            "--no-heading",
            "--with-filename",
            "--line-number",
            "--column",
            "--smart-case",
            "--follow"
        }
        opts.defaults.border = true
        opts.defaults.prompt_prefix = "  "
        opts.defaults.mappings = opts.defaults.mappings or {}
        for _, mode in ipairs({ "i", "n" }) do
            opts.defaults.mappings[mode] = opts.defaults.mappings[mode] or {}
            opts.defaults.mappings[mode]["<LeftMouse>"] = actions.select_default
        end

        return opts
    end,
    config = function(_, opts)
        require("telescope").setup(opts)
        remove_telescope_gaps()
        apply_telescope_highlights()
        vim.api.nvim_create_autocmd("User", {
            pattern = "TelescopePreviewerLoaded",
            callback = function()
                vim.opt_local.foldcolumn = "1"
            end
        })
        vim.api.nvim_create_autocmd("ColorScheme", {
            group = telescope_highlight_group,
            callback = apply_telescope_highlights
        })
    end,
    keys = {
        {
            "<C-g>",
            function()
                find_and_replace("buffer")
            end,
            desc = "Find and replace in buffer"
        },
        {
            "<S-g>",
            function()
                find_and_replace("project")
            end,
            desc = "Find and replace in project (no links)"
        }
    }
}
