local M = {}

local MAX_LABEL_BYTES = 128

local function trim(s)
    if not s then
        return ""
    end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function sanitize_label(s)
    if not s then
        return ""
    end
    local cleaned = trim(s:gsub("%c", ""))
    if #cleaned > MAX_LABEL_BYTES then
        cleaned = cleaned:sub(1, MAX_LABEL_BYTES)
    end
    return cleaned
end

local function basename(path)
    if not path or path == "" then
        return ""
    end
    return path:match("([^/]+)$") or path
end

local function dirname(path)
    if not path or path == "" then
        return ""
    end
    if path == "/" then
        return "/"
    end
    local parent = path:match("^(.*)/[^/]+$")
    if not parent or parent == "" then
        return "/"
    end
    return parent
end

local function normalize_path(path)
    if not path or path == "" then
        return ""
    end
    local is_abs = (path:sub(1, 1) == "/")
    local parts = {}
    for seg in path:gmatch("[^/]+") do
        if seg == "." then
            -- skip
        elseif seg == ".." then
            if #parts > 0 and parts[#parts] ~= ".." then
                table.remove(parts)
            elseif not is_abs then
                table.insert(parts, seg)
            end
        else
            table.insert(parts, seg)
        end
    end
    local joined = table.concat(parts, "/")
    if is_abs then
        return "/" .. joined
    end
    return joined ~= "" and joined or "."
end

local function decode_cwd(raw_cwd)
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
    return pwd
end

local function parse_remote_owner_repo(url)
    local normalized = trim(url)
    if normalized == "" then
        return nil
    end

    normalized = normalized:gsub("/+$", "")
    normalized = normalized:gsub("%.git$", "")

    if not normalized:find("://", 1, true) and normalized:find(":", 1, true) then
        normalized = normalized:gsub(":", "/", 1)
    end

    normalized = normalized:gsub("^%w[%w%+%-%._]*://", "")
    local path_part = normalized:gsub("^[^/]+/", "")
    if path_part == normalized or not path_part:find("/", 1, true) then
        return nil
    end

    return path_part:match("([^/]+/[^/]+)$")
end

local function run_git(cwd, args)
    local argv = { "git" }
    for _, arg in ipairs(args) do
        table.insert(argv, arg)
    end
    local ok, res = pcall(rex.exec, argv, { cwd = cwd, timeout = 3 })
    if not ok or not res or not res.ok then
        return nil
    end
    return res.stdout or ""
end

local function resolve_remote_url(cwd)
    local origin = run_git(cwd, { "remote", "get-url", "origin" })
    if origin then
        local trimmed = trim(origin)
        if trimmed ~= "" then
            return trimmed
        end
    end

    local remotes = run_git(cwd, { "remote" })
    if not remotes then
        return nil
    end
    local first_remote = trim(remotes:match("([^\r\n]+)") or "")
    if first_remote == "" then
        return nil
    end
    local url = run_git(cwd, { "remote", "get-url", first_remote })
    if not url then
        return nil
    end
    local trimmed = trim(url)
    return trimmed ~= "" and trimmed or nil
end

local function resolve_fallback_repo_name(common_dir)
    if not common_dir or common_dir == "" then
        return nil
    end
    local normalized = normalize_path(common_dir)
    local tail = basename(normalized)
    local repo_dir = (tail == ".git" or tail == ".bare") and dirname(normalized) or normalized
    local repo_name = basename(repo_dir):gsub("%.git$", "")
    if repo_name == "" then
        return nil
    end
    local parent_dir = dirname(repo_dir)
    local home = os.getenv("HOME") or ""
    if #home > 1 then
        home = home:gsub("/+$", "")
    end
    if parent_dir == "" or parent_dir == "/" or (home ~= "" and parent_dir == home) then
        return repo_name
    end
    local parent_name = basename(parent_dir)
    if parent_name == "" then
        return repo_name
    end
    return parent_name .. "/" .. repo_name
end

local function resolve_git_info(cwd)
    if not cwd or cwd == "" then
        return nil, nil
    end
    local out = run_git(cwd, { "rev-parse", "--is-inside-work-tree", "--is-bare-repository", "--git-common-dir" })
    if not out then
        return nil, nil
    end

    local lines = {}
    for line in out:gmatch("[^\r\n]+") do
        table.insert(lines, line)
    end
    local in_work_tree = (lines[1] == "true")
    local is_bare = (lines[2] == "true")
    if not in_work_tree and not is_bare then
        return nil, nil
    end

    local common_dir = lines[3] or ""
    if common_dir ~= "" and common_dir:sub(1, 1) ~= "/" then
        common_dir = cwd .. "/" .. common_dir
    end
    common_dir = normalize_path(common_dir)

    local repo = nil
    local remote_url = resolve_remote_url(cwd)
    if remote_url then
        repo = parse_remote_owner_repo(remote_url)
    end
    if not repo then
        repo = resolve_fallback_repo_name(common_dir)
    end

    local branch = nil
    if in_work_tree then
        local branch_out = run_git(cwd, { "symbolic-ref", "--short", "HEAD" })
            or run_git(cwd, { "rev-parse", "--short", "HEAD" })
        branch = branch_out and trim(branch_out) or nil
        if branch == "" then
            branch = nil
        end
    end

    return repo, branch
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

local function resolve_block_cwd(session_id, block_id)
    if not session_id or not block_id then
        return ""
    end
    local proc = call_terminal(session_id, block_id, "process")
    local raw_cwd = proc and proc.foreground and proc.foreground.cwd
    if not raw_cwd or raw_cwd == "" then
        local pwd_res = call_terminal(session_id, block_id, "pwd")
        raw_cwd = pwd_res and pwd_res.pwd
    end
    return decode_cwd(raw_cwd)
end

local function find_block_in_window(win, block_id)
    for _, layer in ipairs(win.layers or {}) do
        for _, blk in ipairs(layer.blocks or {}) do
            if blk.block_id == block_id then
                return blk
            end
        end
    end
    return nil
end

local function find_target_window(view, block_id)
    local windows = view.windows or {}
    if block_id then
        for _, win in ipairs(windows) do
            local blk = find_block_in_window(win, block_id)
            if blk then
                return win, blk
            end
        end
    end

    if view.active_window_id then
        for _, win in ipairs(windows) do
            if win.window_id == view.active_window_id then
                local blk = win.focused_block_id and find_block_in_window(win, win.focused_block_id) or nil
                return win, blk
            end
        end
    end

    return nil, nil
end

local function find_app_client_id(view, blk)
    local ok, res, err = pcall(rex.call, "client.list")
    if not ok or not res then
        if not ok or err then
            rex.log("warn", "git_session: client.list failed: " .. tostring(not ok and res or err))
        end
        return nil
    end

    local app_clients = {}
    local session_app_client_id = nil
    for _, c in ipairs(res.clients or {}) do
        if c.info and c.info.kind == "app" and c.connection_state == "connected" then
            app_clients[c.client_id] = true
            if not session_app_client_id and view.session_id then
                for _, sid in ipairs(c.session_ids or {}) do
                    if sid == view.session_id then
                        session_app_client_id = c.client_id
                        break
                    end
                end
            end
        end
    end

    if blk and blk.owner and app_clients[blk.owner] then
        return blk.owner
    end

    if session_app_client_id then
        return session_app_client_id
    end

    if not view.session_id then
        return nil
    end

    local lc_ok, lc_res, lc_err = pcall(rex.call, "session.list_clients", { session_id = view.session_id })
    if not lc_ok or not lc_res then
        if not lc_ok or lc_err then
            rex.log("warn", "git_session: session.list_clients failed: " .. tostring(not lc_ok and lc_res or lc_err))
        end
        return nil
    end

    for _, c in ipairs(lc_res.clients or {}) do
        if c.client_id and app_clients[c.client_id] then
            return c.client_id
        end
    end

    return nil
end

local function select_session_on_client(ctx, app_client_id, session_id, window_id)
    if not app_client_id then
        return
    end
    local select_args = {
        session_id = session_id,
        window_id = window_id,
    }
    -- Avoid re-entrant client.perform deadlock when invoked directly by the target client.
    if ctx and ctx.client_id == app_client_id then
        pcall(rex.client.queue, "session.select", select_args)
        return
    end
    local ok, res, err = pcall(rex.call, "client.perform", {
        client_id = app_client_id,
        action = "session.select",
        args = select_args,
        origin = "api",
    })
    if not ok then
        rex.log("warn", "git_session: session.select failed: " .. tostring(res))
    elseif err then
        rex.log("warn", "git_session: session.select failed: " .. tostring(err))
    end
end

local function focus_transferred_window(ctx, app_client_id, session_id, window_id, block_id)
    select_session_on_client(ctx, app_client_id, session_id, window_id)
    if not block_id then
        return
    end
    local ok, res, err = pcall(rex.call, "session.focus_block", {
        session_id = session_id,
        block_id = block_id,
    })
    if not ok then
        rex.log("warn", "git_session: session.focus_block failed: " .. tostring(res))
    elseif err then
        rex.log("warn", "git_session: session.focus_block failed: " .. tostring(err))
    end
end

local function find_session_by_label(label)
    local res, err = rex.call("session.list")
    if not res then
        if err then
            rex.log("warn", "git_session: session.list failed: " .. tostring(err))
        end
        return nil
    end
    for _, s in ipairs(res.sessions or {}) do
        if s.label == label then
            return s.session_id
        end
    end
    return nil
end

function M.run(ctx, args)
    args = args or {}

    local view, view_err = rex.session.view({})
    if not view then
        rex.log("warn", "git_session: session.view failed: " .. tostring(view_err))
        return
    end

    local win, blk = find_target_window(view, ctx and ctx.block_id)
    if not win then
        return
    end

    local target_session = args.session
    local target_branch = args.branch
    local need_session = (args.session == nil or args.session == "")
    local need_branch = (args.branch == nil)
    if need_session or need_branch then
        local cwd = (args.cwd and args.cwd ~= "") and args.cwd
            or resolve_block_cwd(view.session_id, blk and blk.block_id)
        local git_repo, git_branch = resolve_git_info(cwd)
        if need_session then
            target_session = git_repo
        end
        if need_branch then
            target_branch = git_branch
        end
    end

    target_session = sanitize_label(target_session)
    target_branch = sanitize_label(target_branch)
    if target_session == "" and target_branch == "" then
        return
    end

    -- Set window label before transfer so it carries over without flashing in the destination session.
    if target_branch ~= "" and win.label ~= target_branch then
        local _, label_err = rex.session.set_window_label({
            window_id = win.window_id,
            label = target_branch,
        })
        if label_err then
            rex.log("warn", "git_session: set_window_label failed: " .. tostring(label_err))
        end
    end

    if target_session == "" or view.label == target_session then
        return
    end

    local source_session_id = view.session_id
    local window_count = #(view.windows or {})
    local app_client_id = (win.window_id == view.active_window_id) and find_app_client_id(view, blk) or nil
    local existing_session_id = find_session_by_label(target_session)

    if existing_session_id and existing_session_id ~= source_session_id then
        local _, transfer_err = rex.call("session.transfer_window", {
            session_id = source_session_id,
            window_id = win.window_id,
            to_session_id = existing_session_id,
            focus = true,
        })
        if transfer_err then
            rex.log("warn", "git_session: transfer_window failed: " .. tostring(transfer_err))
            return
        end
        focus_transferred_window(ctx, app_client_id, existing_session_id, win.window_id, blk and blk.block_id)

        local after_view = rex.call("session.view", { session_id = source_session_id })
        if after_view and #(after_view.windows or {}) == 0 then
            local _, destroy_err = rex.call("session.destroy", { session_id = source_session_id })
            if destroy_err then
                rex.log("warn", "git_session: session.destroy failed: " .. tostring(destroy_err))
            end
        end
        return
    end

    if window_count == 1 then
        local _, rename_err = rex.call("session.set_label", {
            session_id = source_session_id,
            label = target_session,
        })
        if rename_err then
            rex.log("warn", "git_session: set_label failed: " .. tostring(rename_err))
        end
        return
    end

    local created, create_err = rex.call("session.create", { label = target_session })
    if not created then
        rex.log("warn", "git_session: session.create failed: " .. tostring(create_err))
        return
    end

    local _, transfer_err = rex.call("session.transfer_window", {
        session_id = source_session_id,
        window_id = win.window_id,
        to_session_id = created.session_id,
        focus = true,
    })
    if transfer_err then
        rex.log("warn", "git_session: transfer_window failed: " .. tostring(transfer_err))
        return
    end
    focus_transferred_window(ctx, app_client_id, created.session_id, win.window_id, blk and blk.block_id)
end

function M.register(opts)
    opts = opts or {}
    rex.action({
        name = opts.name or "git_session",
        title = opts.title or "Sync Git Session",
        description = "Move the current tab to the owner/repo session and set the tab title to the branch name.",
        args = {
            type = "object",
            properties = {
                session = { type = "string" },
                branch = { type = "string" },
                cwd = { type = "string" },
            },
        },
        run = M.run,
    })
end

M._parse_remote_owner_repo = parse_remote_owner_repo
M._sanitize_label = sanitize_label

return M
