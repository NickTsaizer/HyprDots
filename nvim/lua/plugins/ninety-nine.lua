---@type LazySpec
return {
    "ThePrimeagen/99",
    config = function()
        local _99 = require("99")
        local Providers = require("99.providers")
        local skill_dir = vim.fn.expand("~") .. "/ai/skills/"

        -- Wrap provider to delete tmp files after request completes
        local function wrap_provider_with_cleanup(provider)
            local wrapped = setmetatable({}, { __index = provider })
            function wrapped:make_request(query, request, observer)
                local tmp_file = request.context.tmp_file
                local prompt_file = tmp_file .. "-prompt"
                local original_observer = observer or {}
                local wrapped_observer = {
                    on_stdout = original_observer.on_stdout or function() end,
                    on_stderr = original_observer.on_stderr or function() end,
                    on_complete = function(status, res)
                        -- Delete tmp files
                        vim.schedule(function()
                            os.remove(tmp_file)
                            os.remove(prompt_file)
                        end)
                        if original_observer.on_complete then
                            original_observer.on_complete(status, res)
                        end
                    end,
                }
                return provider.make_request(provider, query, request, wrapped_observer)
            end
            return wrapped
        end

        -- For logging that is to a file if you wish to trace through requests
        -- for reporting bugs, i would not rely on this, but instead the provided
        -- logging mechanisms within 99.  This is for more debugging purposes
        local cwd = vim.uv.cwd()
        local basename = vim.fs.basename(cwd)
        local tmp_dir = os.getenv("TMPDIR") or os.getenv("TMP") or os.getenv("TEMP") or "/tmp"
        _99.setup({
            provider = wrap_provider_with_cleanup(Providers.OpenCodeProvider),
            model = "anthropic/claude-sonnet-4-5",
            logger = {
                level = _99.DEBUG,
                path = tmp_dir .. "/" .. basename .. ".99.debug",
                print_on_error = true,
            },

            --- A new feature that is centered around tags
            completion = {
                --- Defaults to .cursor/rules
                -- I am going to disable these until i understand the
                -- problem better.  Inside of cursor rules there is also
                -- application rules, which means i need to apply these
                -- differently
                -- cursor_rules = "<custom path to cursor rules>"

                --- A list of folders where you have your own SKILL.md
                --- Expected format:
                --- /path/to/dir/<skill_name>/SKILL.md
                ---
                --- Example:
                --- Input Path:
                --- "scratch/custom_rules/"
                ---
                --- Output Rules:
                --- {path = "scratch/custom_rules/vim/SKILL.md", name = "vim"},
                --- ... the other rules in that dir ...
                ---
                custom_rules = {
                    skill_dir,
                },

                --- What autocomplete do you use.  We currently only
                --- support cmp right now
                source = "cmp",
            },

            --- WARNING: if you change cwd then this is likely broken
            --- ill likely fix this in a later change
            ---
            --- md_files is a list of files to look for and auto add based on the location
            --- of the originating request.  That means if you are at /foo/bar/baz.lua
            --- the system will automagically look for:
            --- /foo/bar/AGENT.md
            --- /foo/AGENT.md
            --- assuming that /foo is project root (based on cwd)
            md_files = {
                "AGENT.md",
            },
        })

        -- Create your own short cuts for the different types of actions
        -- take extra note that i have visual selection only in v mode
        -- technically whatever your last visual selection is, will be used
        -- so i have this set to visual mode so i dont screw up and use an
        -- old visual selection
        --
        -- likely ill add a mode check and assert on required visual mode
        -- so just prepare for it now
        vim.keymap.set("v", "<A-f>", function()
            _99.visual()
        end)
        vim.keymap.set("v", "<A-a>", function()
            _99.visual_prompt()
        end)

        --- if you have a request you dont want to make any changes, just cancel it
        vim.keymap.set({ "n", "v" }, "<A-s>", function()
            _99.stop_all_requests()
        end)

        --- Example: Using rules + actions for custom behaviors
        --- Create a rule file like ~/.rules/debug.md that defines custom behavior.
        --- For instance, a "debug" rule could automatically add printf statements
        --- throughout a function to help debug its execution flow.
        vim.keymap.set("n", "<leader>9fd", function()
            _99.fill_in_function()
        end)
    end,
}
