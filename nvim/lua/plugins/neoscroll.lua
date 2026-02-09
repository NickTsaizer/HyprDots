---@type LazySpec
return {
    "karb94/neoscroll.nvim",
    event = "VeryLazy",
    opts = {
        mappings = {}, -- Disable defaults; keep only custom J/K below
        hide_cursor = false, -- Hide cursor while scrolling
        stop_eof = true, -- Stop at <EOF> when scrolling downwards
        respect_scrolloff = true, -- Stop scrolling when the cursor reaches the scrolloff margin of the file
        cursor_scrolls_alone = false, -- The cursor will keep on scrolling even if the window cannot scroll further
        duration_multiplier = 1.0, -- Global duration multiplier
        easing = "linear", -- Default easing function
        pre_hook = nil, -- Function to run before the scrolling animation starts
        post_hook = nil, -- Function to run after the scrolling animation ends
        performance_mode = false, -- Disable "Performance Mode" on all buffers.
        ignored_events = { "CursorMoved" }, -- Keep WinScrolled so scrollbar updates during animation
    },
    config = function(_, opts)
        local neoscroll = require "neoscroll"
        local scroll_state = require "neoscroll.scroll"
        local uv = vim.uv or vim.loop
        neoscroll.setup(opts)

        local stop_timer = uv.new_timer()
        local release_timeout = 300
        local scroll_timer = uv.new_timer()
        local inertia_timer = uv.new_timer()
        local scrolling = false
        local active_dir = 0
        local inertia_velocity = 0
        local inertia_active = false
        local inertia_tick = 12
        local inertia_decay = 0.9
        local inertia_cap = 120
        local inertia_floor = 0.35
        local wheel_last = 0
        local wheel_burst = 0
        local wheel_reset = 140

        local function stop_inertia()
            inertia_timer:stop()
            inertia_active = false
            inertia_velocity = 0
        end

        local function stop_active_scroll()
            stop_timer:stop()
            scroll_timer:stop()
            stop_inertia()
            scrolling = false
            active_dir = 0
            if scroll_state.scrolling then
                scroll_state:tear_down()
            end
        end

        -- Fire a small scroll loop immediately, then cancel shortly after input stops.
        local function hold_scroll(dir_provider)
            return function()
                local dir = dir_provider()
                if dir == 0 then
                    return
                end
                if active_dir ~= dir then
                    scroll_timer:stop()
                    scrolling = false
                    active_dir = dir
                end
                if not scrolling then
                    scrolling = true
                    scroll_timer:start(
                        0,
                        30,
                        vim.schedule_wrap(function()
                            local step = math.max(1, math.floor(vim.wo.scroll / 2))
                            neoscroll.scroll(dir * step, { move_cursor = true, duration = 110 })
                        end)
                    )
                end
                stop_timer:stop()
                stop_timer:start(release_timeout, 0, vim.schedule_wrap(stop_active_scroll))
            end
        end

        local keymap = {
            ["J"] = hold_scroll(function() return 1 end),
            ["K"] = hold_scroll(function() return -1 end),
        }

        local modes = { "n", "v", "x" }
        for key, func in pairs(keymap) do
            vim.keymap.set(modes, key, func, { silent = true })
        end

        local function inertial_step()
            local speed = math.abs(inertia_velocity)
            if speed < inertia_floor then
                stop_inertia()
                return
            end
            local dir = inertia_velocity > 0 and 1 or -1
            local step = math.max(1, math.floor(speed))
            local max_step = math.max(5, math.floor(vim.api.nvim_win_get_height(0) * 0.6))
            step = math.min(step, max_step)
            neoscroll.scroll(dir * step, { move_cursor = true, duration = 80 })
            if speed < 8 then
                -- Snap out faster near the end to avoid choppy slow ticks.
                inertia_velocity = inertia_velocity * 0.55
            else
                inertia_velocity = inertia_velocity * inertia_decay
            end
        end

        local function start_inertia()
            if inertia_active then
                return
            end
            inertia_active = true
            inertia_timer:start(0, inertia_tick, vim.schedule_wrap(inertial_step))
        end

        local function kick_inertia(delta)
            local gain = inertia_active and 1.35 or 1.0
            inertia_velocity = inertia_velocity + (delta * gain)
            inertia_velocity = math.max(-inertia_cap, math.min(inertia_cap, inertia_velocity))
            start_inertia()
        end

        local function base_scroll_amount()
            local win_height = vim.api.nvim_win_get_height(0)
            local configured = vim.wo.scroll
            if configured and configured > 0 then
                return configured
            end
            return math.max(2, math.floor(win_height * 0.15))
        end

        local function wheel_scroll_amount()
            local now = uv.now()
            if wheel_last == 0 or (now - wheel_last) > wheel_reset then
                wheel_burst = 1
            else
                wheel_burst = math.min(wheel_burst + 1, 6)
            end
            wheel_last = now

            local base = base_scroll_amount()
            local gentle = math.max(1, math.floor(base * 0.3))
            local burst_factor = (wheel_burst - 1) / 5
            local blended = gentle + (base - gentle) * burst_factor
            return math.max(1, math.floor(blended + 0.5)), wheel_burst
        end

        local function wheel_scroll(dir)
            local amount, burst = wheel_scroll_amount()
            if burst <= 2 then
                stop_inertia()
                neoscroll.scroll(dir * amount, { move_cursor = true, duration = 70 })
                return
            end
            kick_inertia(dir * amount)
        end

        local wheel_modes = { "n", "v", "x", "i" }
        vim.keymap.set(wheel_modes, "<ScrollWheelDown>", function()
            wheel_scroll(1)
        end, { silent = true })
        vim.keymap.set(wheel_modes, "<ScrollWheelUp>", function()
            wheel_scroll(-1)
        end, { silent = true })

        vim.api.nvim_create_autocmd("VimLeavePre", {
            callback = stop_active_scroll,
        })
    end,
}
