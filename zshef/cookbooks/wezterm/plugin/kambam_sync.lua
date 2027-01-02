local wezterm = require 'wezterm'

local M = {}

local function default_script_path()
    local base = wezterm.config_dir or ((os.getenv('HOME') or '') .. '/.config/wezterm')
    return base .. '/plugin/kambam-sync.sh'
end

local function collect_live_panes()
    local ok, windows = pcall(function()
        return wezterm.mux.all_windows()
    end)
    if not ok or type(windows) ~= 'table' then
        return {}, {}
    end

    local live_set = {}
    local live_ids = {}
    for _, mux_win in ipairs(windows) do
        local tabs_ok, tabs = pcall(function()
            return mux_win:tabs()
        end)
        if tabs_ok and type(tabs) == 'table' then
            for _, tab in ipairs(tabs) do
                local panes_ok, panes = pcall(function()
                    return tab:panes()
                end)
                if panes_ok and type(panes) == 'table' then
                    for _, pane in ipairs(panes) do
                        local id_ok, pane_id = pcall(function()
                            return pane:pane_id()
                        end)
                        if id_ok and pane_id ~= nil then
                            local key = tostring(pane_id)
                            if not live_set[key] then
                                live_set[key] = true
                                table.insert(live_ids, tonumber(pane_id) or key)
                            end
                        end
                    end
                end
            end
        end
    end

    table.sort(live_ids, function(a, b)
        if type(a) == 'number' and type(b) == 'number' then
            return a < b
        end
        return tostring(a) < tostring(b)
    end)

    local str_ids = {}
    for i, id in ipairs(live_ids) do
        str_ids[i] = tostring(id)
    end

    return live_set, str_ids
end

local function has_closed_pane(prev_panes, live_set)
    for pane_id in pairs(prev_panes) do
        if not live_set[pane_id] then
            return true
        end
    end
    return false
end

function M.setup(opts)
    opts = opts or {}
    local script_path = opts.script_path or default_script_path()
    local socket = opts.socket
    if socket == nil then
        socket = os.getenv('WEZTERM_UNIX_SOCKET') or ''
    end
    local interval_sec = opts.interval_sec or 30
    local close_debounce_sec = opts.close_debounce_sec or 1
    local now_fn = opts.now_fn or os.time

    local initialized = false
    local prev_panes = {}
    local last_reap_at = 0

    wezterm.on('update-status', function()
        local live_set, live_ids = collect_live_panes()
        if #live_ids == 0 then
            return
        end

        local now = now_fn()
        local pane_closed = initialized and has_closed_pane(prev_panes, live_set)
        local should_reap = (not initialized)
            or (pane_closed and (now - last_reap_at >= close_debounce_sec))
            or (now - last_reap_at >= interval_sec)

        if not should_reap then
            return
        end

        initialized = true
        prev_panes = live_set
        last_reap_at = now

        local live_csv = table.concat(live_ids, ',')
        pcall(wezterm.background_child_process, { 'sh', script_path, 'reap', live_csv, socket })
    end)
end

function M.apply_to_config(_, opts)
    M.setup(opts)
end

return M
