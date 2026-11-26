-- Rex config. Keys follow the old tmux setup: prefix ctrl+space, then a key.

local HOME = os.getenv("HOME") or error("HOME is not set", 0)
local SHELL = "com.superlogical.terminal.shell"

-- ── Prefix keys (from ~/.tmux.conf) ──────────────────────────────────────────

rex.bind("ctrl+space>ctrl+space", "pane.send_key", { key = "ctrl+space" })
rex.bind("ctrl+space>shift+r", "client.config.reload")
rex.bind("ctrl+space>enter", "pane.split", { direction = "down" })
rex.bind("ctrl+space>\\", "pane.split", { direction = "right" })
rex.bind("ctrl+space>c", "client.tab.new")
rex.bind("ctrl+space>ctrl+p", "client.tab.previous")
rex.bind("ctrl+space>ctrl+n", "client.tab.next")
rex.bind("ctrl+space>1", "client.tab.goto", { index = 1 })
rex.bind("ctrl+space>2", "client.tab.goto", { index = 2 })
rex.bind("ctrl+space>3", "client.tab.goto", { index = 3 })
rex.bind("ctrl+space>4", "client.tab.goto", { index = 4 })
rex.bind("ctrl+space>5", "client.tab.goto", { index = 5 })
rex.bind("ctrl+space>6", "client.tab.goto", { index = 6 })
rex.bind("ctrl+space>7", "client.tab.goto", { index = 7 })
rex.bind("ctrl+space>8", "client.tab.goto", { index = 8 })
rex.bind("ctrl+space>9", "client.tab.goto", { index = 9 })
rex.bind("ctrl+space>s", "session.switch")
rex.bind("ctrl+space>r", "session.rename")
rex.bind("ctrl+space>w", "client.tab.rename")

-- tmux defaults that muscle memory still reaches for.
rex.bind("ctrl+space>z", "pane.zoom")
rex.bind("ctrl+space>x", "pane.close")
rex.bind("ctrl+space>[", "pane.copy_mode.enter")

-- ── Panes (what tmux-pain-control provided) ──────────────────────────────────

local directions = { h = "left", j = "down", k = "up", l = "right" }
for key, direction in pairs(directions) do
  rex.bind("ctrl+space>" .. key, "pane.focus", { direction = direction })
  rex.bind("ctrl+space>ctrl+" .. key, "pane.focus", { direction = direction })
  rex.bind("ctrl+space>shift+" .. key, "pane.resize", { direction = direction })
end
rex.bind("ctrl+space>shift+\\", "pane.split", { direction = "right" })
rex.bind("ctrl+space>-", "pane.split", { direction = "down" })
rex.bind("ctrl+space>shift+,", "client.tab.move.backward")
rex.bind("ctrl+space>shift+.", "client.tab.move.forward")

-- ── Project sessions (replaces tmux-sessionizer, prefix f) ───────────────────

local function session_by_label()
  local list, err = rex.call("session.list")
  if list == nil then error(err, 0) end
  local by_label = {}
  for _, s in ipairs(list.sessions or {}) do
    by_label[s.label] = s.session_id
  end
  return by_label
end

local function age(epoch)
  local seconds = os.time() - epoch
  if seconds < 3600 then return math.max(1, math.floor(seconds / 60)) .. "m" end
  if seconds < 86400 then return math.floor(seconds / 3600) .. "h" end
  return math.floor(seconds / 86400) .. "d"
end

local function show_session(session_id)
  -- From the CLI this needs the app's Remote Control setting; when it's off, rex do
  -- reports the failed select, but the session already exists.
  rex.client.queue("session.select", { session_id = session_id })
end

local function open_project(label, dir)
  local session_id = session_by_label()[label]
  if session_id == nil then
    local created, err = rex.call("session.create", {
      label = label,
      initial_windows = { {
        window_label = label,
        layout = { block = { flavor = SHELL, options = { cwd = dir } } },
      } },
    })
    if created == nil then error(err, 0) end
    session_id = created.session_id
  end
  show_session(session_id)
  return { session_id = session_id, label = label }
end

rex.action{
  name = "project_session",
  title = "Open Project Session…",
  description = "Pick a project under ~/src or ~/etc and switch to its session, creating it if needed.",
  keywords = "sessionizer project repo switch",
  args = { dir = "string?" },
  run = function(ctx, args)
    local projects_bin = HOME .. "/bin/rex-projects"
    if args.dir then
      local r, err = rex.exec({ projects_bin, "--label", args.dir }, { timeout = 5 })
      if r == nil then error(err, 0) end
      if not r.ok then error(r.stderr, 0) end
      return open_project((r.stdout:gsub("%s+$", "")), args.dir)
    end

    local r, err = rex.exec({ projects_bin }, { timeout = 25 })
    if r == nil then error(err, 0) end
    if not r.ok then error(r.stderr, 0) end

    local open = session_by_label()
    local active, recent, label_of = {}, {}, {}
    for line in r.stdout:gmatch("[^\n]+") do
      local epoch, git, label, dir = line:match("^(%d+)\t([01])\t([^\t]*)\t(.+)$")
      if dir then
        label_of[dir] = label
        local item = {
          id = dir, title = label, subtitle = dir:gsub("^" .. HOME:gsub("%p", "%%%0"), "~"),
          icon = git == "1" and "branch" or "folder",
          detail = tonumber(epoch) > 0 and age(tonumber(epoch)) or nil,
        }
        if open[label] then
          item.detail = "open"
          table.insert(active, item)
        elseif git == "1" then
          table.insert(recent, item)
        end
      end
    end
    for _, item in ipairs(recent) do table.insert(active, item) end

    local dir = rex.ui.pick{
      title = "Open project",
      placeholder = "Filter projects",
      confirm = "Open session",
      items = active,
    }
    if dir == nil then return end
    return open_project(label_of[dir], dir)
  end,
}
rex.bind("ctrl+space>f", "project_session")
