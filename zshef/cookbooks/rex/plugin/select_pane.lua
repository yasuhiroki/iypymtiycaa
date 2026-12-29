local M = {}

local IGNORED_TITLES = {
    [""] = true,
    ["Thanks for flying Vim"] = true,
}

local AI_AGENT_PATTERNS = { "copilot$", "agy$", "claude$", "codex$", "gemini$" }

local AI_APPS = {
    antigravity = true,
    claude = true,
    codex = true,
    copilot = true,
    gemini = true,
}

local AI_STATUS_BADGES = {
    working = "[AI: running]",
    blocked = "[AI: ask]",
    done = "[AI: complete]",
    error = "[AI: error]",
    idle = "[AI: idle]",
}

local AI_STATUS_PRIORITY = {
    blocked = 5,
    error = 4,
    working = 3,
    done = 2,
    idle = 1,
}

local function basename(path)
    if not path or path == "" then
        return ""
    end
    return path:match("([^/]+)$") or path
end

local function call_terminal(session_id, block_id, method)
    local ok, res = pcall(rex.call, "com.superlogical.terminal." .. method, {
        session_id = session_id,
        block_id = block_id,
        args = {},
    })
    if not ok then
        return nil
    end
    return res
end

local function format_cwd(raw_cwd, home_dir)
    if not raw_cwd or raw_cwd == "" then
        return ""
    end

    local pwd = raw_cwd
    if pwd:sub(1, 7) == "file://" then
        pwd = pwd:gsub("^file://[^/]*", "")
        pwd = pwd:gsub("%%(%x%x)", function(hex)
            return string.char(tonumber(hex, 16))
        end)
    end

    if #pwd > 1 then
        pwd = pwd:gsub("/+$", "")
    end

    local home = home_dir or ""
    if #home > 1 then
        home = home:gsub("/+$", "")
    end

    if home ~= "" and home ~= "/" then
        if pwd == home then
            pwd = "~"
        elseif pwd:sub(1, #home + 1) == home .. "/" then
            pwd = "~" .. pwd:sub(#home + 1)
        end
    end

    return pwd
end

local function resolve_display_title(title_res, proc_res, fallback_label)
    local title = (title_res and title_res.title) or ""
    if not IGNORED_TITLES[title] then
        return title
    end

    local fg = proc_res and proc_res.foreground
    if fg then
        local candidates = {
            basename(fg.script),
            fg.name,
            basename(fg.invoked_path),
            basename(fg.path),
            fg.argv0 and basename(fg.argv0:gsub("^%-", "")) or "",
        }
        for _, candidate in ipairs(candidates) do
            if candidate and candidate ~= "" then
                return candidate
            end
        end
    end

    return fallback_label or ""
end

local function matches_ai_pattern(value)
    if not value or value == "" then
        return false
    end
    local base = basename(value)
    for _, pattern in ipairs(AI_AGENT_PATTERNS) do
        if value:match(pattern) or base:match(pattern) then
            return true
        end
    end
    return false
end

local function resolve_ai_badge(proc_res, status_res)
    local procs = {}
    if proc_res then
        if proc_res.foreground then
            table.insert(procs, proc_res.foreground)
        end
        for _, p in ipairs(proc_res.ancestors or {}) do
            table.insert(procs, p)
        end
    end

    local live_pids = {}
    local has_ai_agent = false
    for _, p in ipairs(procs) do
        if p.pid then
            live_pids[p.pid] = true
        end
        if not has_ai_agent then
            if matches_ai_pattern(p.name)
                or matches_ai_pattern(p.argv0)
                or matches_ai_pattern(p.script)
                or matches_ai_pattern(p.invoked_path)
                or matches_ai_pattern(p.path) then
                has_ai_agent = true
            end
        end
    end

    local best_state = nil
    local best_priority = 0
    local records = (status_res and status_res.records) or {}
    for _, rec in ipairs(records) do
        -- Ignore stale OSC 7501 records left behind by exited processes.
        local owner_ok = (rec.owner and rec.owner.pid and live_pids[rec.owner.pid])
            or (not rec.owner and has_ai_agent)
        local is_ai_rec = has_ai_agent
            or (rec.effective_app and AI_APPS[rec.effective_app:lower()])
            or (rec.app and AI_APPS[rec.app:lower()])
        if owner_ok and is_ai_rec then
            local state = rec.state or "idle"
            local priority = AI_STATUS_PRIORITY[state] or 1
            if priority > best_priority then
                best_priority = priority
                best_state = state
            end
        end
    end

    if best_state then
        return AI_STATUS_BADGES[best_state] or AI_STATUS_BADGES.idle
    end
    if has_ai_agent then
        return AI_STATUS_BADGES.idle
    end
    return nil
end

local function resolve_session_label(view, fallback_label)
    if view and view.label and view.label ~= "" then
        return view.label
    end
    if fallback_label and fallback_label ~= "" then
        return fallback_label
    end
    return (view and view.session_id) or ""
end

local function collect_session_views()
    local cur_ok, current_view = pcall(rex.session.view)
    if not cur_ok then
        current_view = nil
    end

    local list_ok, list_res, list_err = pcall(rex.call, "session.list")
    local list_labels = {}
    if list_ok and list_res then
        for _, s in ipairs(list_res.sessions or {}) do
            if s.session_id then
                list_labels[s.session_id] = s.label
            end
        end
    end

    local entries = {}
    local seen_ids = {}

    if current_view and current_view.session_id then
        local matched_label = list_labels[current_view.session_id]
        table.insert(entries, {
            view = current_view,
            label = resolve_session_label(current_view, matched_label),
        })
        seen_ids[current_view.session_id] = true
    end

    if not list_ok or not list_res then
        rex.log("warn", "select_pane: session.list failed: " .. tostring(list_err or list_res))
        return entries, current_view
    end

    for _, s in ipairs(list_res.sessions or {}) do
        local sid = s.session_id
        if sid and not seen_ids[sid] then
            seen_ids[sid] = true
            local view_ok, view, view_err = pcall(rex.call, "session.view", { session_id = sid })
            if view_ok and view then
                table.insert(entries, {
                    view = view,
                    label = resolve_session_label(view, s.label),
                })
            else
                rex.log("warn", "select_pane: session.view failed for " .. tostring(sid) .. ": " .. tostring(view_err or view))
            end
        end
    end

    return entries, current_view
end

local function format_pane_title(session_label, tab_idx, pane_idx, display_title)
    if session_label ~= "" then
        return string.format("[%s] %d:%d %s", session_label, tab_idx, pane_idx, display_title)
    end
    return string.format("%d:%d %s", tab_idx, pane_idx, display_title)
end

local function collect_session_pane_items(view, session_label, items, block_targets, default_home)
    if not view or not view.windows then
        return
    end

    for tab_idx, win in ipairs(view.windows) do
        local pane_idx = 0
        for _, layer in ipairs(win.layers or {}) do
            for _, blk in ipairs(layer.blocks or {}) do
                pane_idx = pane_idx + 1
                block_targets[blk.block_id] = {
                    session_id = view.session_id,
                    window_id = win.window_id,
                    tab_idx = tab_idx,
                }
                if blk.creator_name == "com.superlogical.terminal" then
                    local proc = call_terminal(view.session_id, blk.block_id, "process")
                    local pwd_res = call_terminal(view.session_id, blk.block_id, "pwd")
                    local title_res = call_terminal(view.session_id, blk.block_id, "title")
                    local status_res = call_terminal(view.session_id, blk.block_id, "program_status")

                    local raw_cwd = (proc and proc.foreground and proc.foreground.cwd)
                        or (pwd_res and pwd_res.pwd)
                        or ""
                    local home_dir = (proc and proc.home) or default_home
                    local pwd = format_cwd(raw_cwd, home_dir)
                    local display_title = resolve_display_title(title_res, proc, blk.label)
                    local badge = resolve_ai_badge(proc, status_res)

                    table.insert(items, {
                        id = blk.block_id,
                        title = format_pane_title(session_label, tab_idx, pane_idx, display_title),
                        subtitle = pwd ~= "" and pwd or nil,
                        detail = badge,
                        icon = "terminal",
                    })
                else
                    table.insert(items, {
                        id = blk.block_id,
                        title = format_pane_title(session_label, tab_idx, pane_idx, blk.label or blk.block_id),
                    })
                end
            end
        end
    end
end

local function collect_pane_items(session_entries)
    local items = {}
    local block_targets = {}
    local default_home = os.getenv("HOME") or ""

    for _, entry in ipairs(session_entries or {}) do
        collect_session_pane_items(entry.view, entry.label or "", items, block_targets, default_home)
    end

    return items, block_targets
end

local DELAYED_FOCUS_SCRIPT = table.concat({
    'rex_bin=$(command -v rex 2>/dev/null || true)',
    'if [ -z "$rex_bin" ]; then',
    '  rex_bin="${3:-$HOME}/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"',
    'fi',
    'sleep 0.2',
    'exec "$rex_bin" focus -s "$1" "$2"',
}, "\n")

local function focus_block_delayed(session_id, block_id)
    if not session_id or not block_id then
        return false
    end
    local ok, handle, start_err = pcall(rex.exec.start, {
        "sh",
        "-c",
        DELAYED_FOCUS_SCRIPT,
        "sh",
        session_id,
        block_id,
        os.getenv("HOME") or "",
    }, { detach = true })
    if not ok then
        rex.log("warn", "select_pane: rex.exec.start error: " .. tostring(handle))
        return false
    end
    if not handle then
        rex.log("warn", "select_pane: rex.exec.start failed: " .. tostring(start_err))
        return false
    end
    return true
end

function M.run(ctx)
    local session_entries, current_view = collect_session_views()
    local items, block_targets = collect_pane_items(session_entries)
    if #items == 0 then
        return
    end

    local selected_id = rex.ui.pick({
        title = "Select Pane",
        placeholder = "Filter panes...",
        items = items,
    })
    if not selected_id then
        return
    end

    local target = block_targets[selected_id]
    if not target then
        return
    end

    local current_session_id = current_view and current_view.session_id or nil
    local current_target = ctx and ctx.block_id and block_targets[ctx.block_id]
    local current_window_id = (current_target and current_target.session_id == current_session_id and current_target.window_id)
        or (current_view and current_view.active_window_id)
    local is_same_session = (target.session_id == current_session_id)
    local is_same_window = is_same_session and (target.window_id == current_window_id)

    if not is_same_session then
        pcall(rex.client.queue, "session.select", {
            session_id = target.session_id,
            window_id = target.window_id,
        })
    elseif not is_same_window then
        pcall(rex.client.queue, "client.tab.goto", { index = target.tab_idx })
    end

    -- Defer focus until after rex.ui.pick dismisses (and session.select / client.tab.goto mounts any target tab),
    -- otherwise closing the palette restores focus back to the pane that opened it.
    if not focus_block_delayed(target.session_id, selected_id) then
        pcall(rex.call, "session.focus_block", {
            session_id = target.session_id,
            block_id = selected_id,
        })
    end
end

function M.register(opts)
    opts = opts or {}
    rex.action({
        name = opts.name or "select_pane",
        title = opts.title or "Select Pane",
        run = M.run,
    })
end

return M
