return {
  "rebelot/heirline.nvim",
  config = function()
    local astrocore = require "astrocore"
    local status = require "astroui.status"
    local conditions = require "astroui.status.condition"
    local ui_config = require("astroui").config
    local hl = require "astroui.status.hl"
    local unpack = table.unpack or unpack
    local git_origin_cache = {}
    local git_branch_cache = {}

    local function cached_func(func, ...)
      local cached
      local args = { ... }
      return function(self)
        if cached == nil then cached = func(unpack(args)) end
        if type(cached) == "function" then return cached(self) end
        return cached
      end
    end

    local function get_git_root(bufnr)
      local name = vim.api.nvim_buf_get_name(bufnr or 0)
      if name == "" then return nil end
      local dir = vim.fs.dirname(name)
      local ok, result = pcall(vim.fn.systemlist, { "git", "-C", dir, "rev-parse", "--show-toplevel" })
      if not ok or vim.v.shell_error ~= 0 or not result[1] or result[1] == "" then return nil end
      return result[1]
    end

    local function parse_origin(url)
      if not url or url == "" then return nil end
      url = url:gsub("%.git$", "")
      local owner, repo = url:match("[/:]([^/]+)/([^/]+)$")
      if owner and repo then return owner .. "/" .. repo end
      return url
    end

    local function get_git_branch(root)
      if not root then return nil end
      if git_branch_cache[root] ~= nil then return git_branch_cache[root] or nil end
      local ok, result = pcall(vim.fn.systemlist, { "git", "-C", root, "rev-parse", "--abbrev-ref", "HEAD" })
      if not ok or vim.v.shell_error ~= 0 or not result[1] or result[1] == "" then
        git_branch_cache[root] = false
        return nil
      end
      git_branch_cache[root] = result[1]
      return result[1]
    end

    local function get_git_origin(root)
      if not root then return nil end
      if git_origin_cache[root] ~= nil then return git_origin_cache[root] or nil end
      local ok, result = pcall(vim.fn.systemlist, { "git", "-C", root, "remote", "get-url", "origin" })
      if not ok or vim.v.shell_error ~= 0 or not result[1] then
        git_origin_cache[root] = false
        return nil
      end
      local origin = parse_origin(result[1])
      git_origin_cache[root] = origin or false
      return origin
    end

    local function file_component()
      return {
        condition = conditions.is_file,
        {
          provider = status.provider.file_icon { padding = { left = 1, right = 1 } },
          hl = hl.file_icon "statusline",
        },
        {
          provider = function()
            local name = vim.api.nvim_buf_get_name(0)
            name = name == "" and "[No Name]" or vim.fn.fnamemodify(name, ":t")
            local pos = vim.api.nvim_win_get_cursor(0)
            return ("%s:%d:%d "):format(name, pos[1], pos[2] + 1)
          end,
        },
      }
    end

    local function git_component()
      return {
        condition = function(self)
          self.bufnr = vim.api.nvim_get_current_buf()
          self.git_root = get_git_root(self.bufnr)
          return self.git_root ~= nil
        end,
        init = function(self)
          self.status_dict = vim.b.gitsigns_status_dict or {}
          local s = self.status_dict
          self.has_changes = (s.added or 0) ~= 0 or (s.removed or 0) ~= 0 or (s.changed or 0) ~= 0
          self.git_root = self.git_root or get_git_root(self.bufnr)
          self.origin = get_git_origin(self.git_root)
          self.branch = self.status_dict.head or get_git_branch(self.git_root) or ""
          if self.has_changes then
            if (s.changed or 0) > 0 then
              self.branch_hl = { fg = "git_changed" }
            elseif (s.removed or 0) > 0 then
              self.branch_hl = { fg = "git_removed" }
            elseif (s.added or 0) > 0 then
              self.branch_hl = { fg = "git_added" }
            end
          else
            self.branch_hl = { fg = "buffer_fg" }
          end
        end,
        {
          provider = function(self) return " " .. self.branch end,
          hl = function(self) return self.branch_hl end,
        },
        {
          provider = function(self)
            local count = self.status_dict.added or 0
            return count > 0 and ("   " .. count) or ""
          end,
          hl = { fg = "git_added" },
        },
        {
          provider = function(self)
            local count = self.status_dict.removed or 0
            return count > 0 and ("   " .. count) or ""
          end,
          hl = { fg = "git_removed" },
        },
        {
          provider = function(self)
            local count = self.status_dict.changed or 0
            return count > 0 and ("   " .. count) or ""
          end,
          hl = { fg = "git_changed" },
        },
        {
          provider = function(self) return self.origin and ("  " .. self.origin) or "" end,
          hl = { fg = "buffer_fg" },
        },
      }
    end

    local heir_opts = astrocore.extend_tbl({}, {
      opts = {
        colors = require("astroui").config.status.setup_colors(),
        disable_winbar_cb = function(args)
          local enabled = vim.tbl_get(ui_config, "status", "winbar", "enabled")
          if enabled and status.condition.buffer_matches(enabled, args.buf) then return false end
          local disabled = vim.tbl_get(ui_config, "status", "winbar", "disabled")
          return not require("astrocore.buffer").is_valid(args.buf)
            or (disabled and status.condition.buffer_matches(disabled, args.buf))
        end,
      },
      statusline = {
        hl = { fg = "fg", bg = "bg" },
        status.component.mode(),
        file_component(),
        status.component.diagnostics(),
        status.component.fill(),
        status.component.cmd_info(),
        status.component.fill(),
        git_component(),
        status.component.lsp(),
        status.component.virtual_env(),
        status.component.treesitter(),
        { provider = status.provider.str { str = "  " }, hl = { fg = "fg", bg = "bg" } },
      },
      winbar = nil, -- disable winbar/breadcrumbs line
      tabline = {
        {
          condition = function(self)
            self.winid = vim.api.nvim_tabpage_list_wins(0)[1]
            self.winwidth = vim.api.nvim_win_get_width(self.winid)
            return self.winwidth ~= vim.o.columns
              and not require("astrocore.buffer").is_valid(vim.api.nvim_win_get_buf(self.winid))
          end,
          provider = function(self) return (" "):rep(self.winwidth + 1) end,
          hl = { bg = "tabline_bg" },
        },
        status.heirline.make_buflist(status.component.tabline_file_info()),
        status.component.fill { hl = { bg = "tabline_bg" } },
        {
          condition = function() return #vim.api.nvim_list_tabpages() >= 2 end,
          status.heirline.make_tablist {
            provider = status.provider.tabnr(),
            hl = function(self) return status.hl.get_attributes(status.heirline.tab_type(self, "tab"), true) end,
          },
          {
            provider = status.provider.close_button { kind = "TabClose", padding = { left = 1, right = 1 } },
            hl = cached_func(status.hl.get_attributes, "tab_close", true),
            on_click = {
              callback = function() require("astrocore.buffer").close_tab() end,
              name = "heirline_tabline_close_tab_callback",
            },
          },
        },
      },
      statuscolumn = {
        init = function(self) self.bufnr = vim.api.nvim_get_current_buf() end,
        status.component.foldcolumn(),
        status.component.numbercolumn(),
        status.component.signcolumn(),
      },
    })

    require("heirline").setup(heir_opts)
  end,
}
