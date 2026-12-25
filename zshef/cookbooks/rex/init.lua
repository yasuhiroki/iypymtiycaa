local function config_dir()
    local source = debug and debug.getinfo and debug.getinfo(1, "S").source or ""
    local path = source:match("^@?(.*)/[^/]+$")
    if path and path ~= "" then
        return path
    end
    local xdg = os.getenv("XDG_CONFIG_HOME")
    if xdg and xdg ~= "" then
        return xdg .. "/rex"
    end
    return (os.getenv("HOME") or "") .. "/.config/rex"
end

local dir = config_dir()
local search = dir .. "/?.lua;" .. dir .. "/?/init.lua"
if not package.path:find(search, 1, true) then
    package.path = package.path ~= "" and (search .. ";" .. package.path) or search
end

local select_pane = require("plugin.select_pane")
local git_session = require("plugin.git_session")

local function collect_layout_block_ids(node, out)
    if not node then
        return
    end
    if node.block_id then
        table.insert(out, node.block_id)
        return
    end
    if node.split then
        collect_layout_block_ids(node.split.before, out)
        collect_layout_block_ids(node.split.after, out)
    end
end

local function find_active_tiled_block_ids(view)
    if not view or not view.windows or not view.active_window_id then
        return {}
    end
    for _, win in ipairs(view.windows) do
        if win.window_id == view.active_window_id then
            for _, layer in ipairs(win.layers or {}) do
                if layer.kind == "tiled" then
                    local ids = {}
                    collect_layout_block_ids(layer.layout, ids)
                    return ids
                end
            end
        end
    end
    return {}
end

-- Custom action names in init.lua must not contain dots.
rex.action({
    name = "rotate_panes",
    title = "Rotate Panes",
    args = {
        type = "object",
        properties = {
            direction = {
                type = "string",
                enum = { "clockwise", "counter_clockwise" },
            },
        },
        required = { "direction" },
    },
    run = function(_, args)
        local view = rex.session.view()
        local ids = find_active_tiled_block_ids(view)
        if #ids < 2 then
            return
        end

        if args.direction == "clockwise" then
            local pivot = ids[#ids]
            for i = #ids - 1, 1, -1 do
                rex.session.swap_blocks({ block_id = pivot, other_block_id = ids[i] })
            end
            return
        end

        local pivot = ids[1]
        for i = 2, #ids do
            rex.session.swap_blocks({ block_id = pivot, other_block_id = ids[i] })
        end
    end,
})

select_pane.register()
git_session.register()

rex.bind("cmd+shift+a", "client.palette.toggle")
rex.bind("ctrl+q>ctrl+q", "pane.send_key", { key = "ctrl+q" })

rex.bind("ctrl+q>c", "client.tab.new")
rex.bind("ctrl+q>n", "client.tab.next")
rex.bind("ctrl+q>p", "client.tab.previous")
for i = 1, 9 do
    rex.bind("ctrl+q>" .. i, "client.tab.goto", { index = i })
end

rex.bind("ctrl+q>s", "pane.split", { direction = "down" })
rex.bind("ctrl+q>v", "pane.split", { direction = "right" })
rex.bind("ctrl+q>x", "pane.close")
-- Rex matches unshifted base keys, so shift+[ and shift+] correspond to { and }.
rex.bind("ctrl+q>shift+[", "rotate_panes", { direction = "clockwise" })
rex.bind("ctrl+q>shift+]", "rotate_panes", { direction = "counter_clockwise" })
rex.bind("ctrl+q>h", "pane.focus", { direction = "left" })
rex.bind("ctrl+q>j", "pane.focus", { direction = "down" })
rex.bind("ctrl+q>k", "pane.focus", { direction = "up" })
rex.bind("ctrl+q>l", "pane.focus", { direction = "right" })
rex.bind("ctrl+q>r", "client.mode.enter", { name = "resize" })
rex.bind("resize/h", "pane.resize", { direction = "left" })
rex.bind("resize/j", "pane.resize", { direction = "down" })
rex.bind("resize/k", "pane.resize", { direction = "up" })
rex.bind("resize/l", "pane.resize", { direction = "right" })
rex.bind("resize/=", "pane.balance")
rex.bind("resize/enter", "client.mode.exit")
rex.bind("resize/ctrl+[", "client.mode.exit")
rex.bind("ctrl+q>=", "pane.balance")
rex.bind("ctrl+q>i", "select_pane")

rex.bind("ctrl+q>/", "client.find.open")
rex.bind("ctrl+q>[", "pane.copy_mode.enter")

-- pane.copy_mode.* actions only apply while copy mode is active and pass through otherwise.
rex.bind("copy/ctrl+c", "pane.copy_mode.exit")
rex.bind("copy/ctrl+g", "pane.copy_mode.exit")
rex.bind("copy/ctrl+[", "pane.copy_mode.exit")

rex.unbind("cmd+w")
