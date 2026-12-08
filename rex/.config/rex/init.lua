-- Rex config. Keys follow the old tmux setup: prefix ctrl+space, then a key.

local HOME = os.getenv("HOME") or error("HOME is not set", 0)
local SHELL = "com.superlogical.terminal.shell"

local function basename(path)
  return (path:gsub("/+$", ""):match("([^/]+)$")) or path
end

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
-- Like tmux display-popup: a scratch shell over the current tab.
rex.bind("ctrl+space>p", "pane.new_floating")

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

-- ── Organize the sidebar (rex-organize; skhd's switcher o runs it too) ───────

rex.action{
  name = "organize_sessions",
  title = "Organize Sessions",
  description = "Sort sessions by what needs you, collapse the quiet ones and name generic tabs.",
  keywords = "organize sort tidy sidebar attention",
  run = function(ctx, args)
    local r, err = rex.exec({ HOME .. "/bin/rex-organize", "--apply" }, { timeout = 60 })
    if r == nil then error(err, 0) end
    if not r.ok then error(r.stdout .. r.stderr, 0) end
    return { output = r.stdout }
  end,
}
rex.bind("ctrl+space>o", "organize_sessions")

-- ── Links clicked in Rex open in a browser pane (Finicky → Rex Link Opener) ───

rex.action{
  name = "open_url_in_pane",
  title = "Open URL in Browser Pane",
  description = "Open a URL in terminal-browser beside the focused pane, or as a tab in the browser already there.",
  keywords = "browser url link web open",
  args = { url = "string" },
  run = function(ctx, args)
    if ctx.block_id == nil then error("no focused pane to open the browser beside", 0) end
    local r, err = rex.exec({ HOME .. "/bin/rex-browser", "--pane", args.url },
      { env = { REX_BLOCK = ctx.block_id }, timeout = 30 })
    if r == nil then error(err, 0) end
    if not r.ok then error(r.stdout .. r.stderr, 0) end
  end,
}

-- ── Claude panes (replaces claude-sessions, prefix C) ────────────────────────

local function focused_cwd(ctx)
  if ctx.session_id == nil or ctx.block_id == nil then return nil end
  local proc = rex.call("block.method", {
    session_id = ctx.session_id, block_id = ctx.block_id, method = "process",
  })
  return proc and ((proc.foreground or {}).cwd or (proc.child or {}).cwd)
end

-- Splits the panes in half recursively, alternating direction, like tmux's tiled layout.
local function tile(leaves, first, last, side_by_side)
  if first == last then return leaves[first] end
  local mid = math.floor((first + last) / 2)
  local split = side_by_side and rex.layout.horizontal or rex.layout.vertical
  return split((mid - first + 1) / (last - first + 1),
    tile(leaves, first, mid, not side_by_side),
    tile(leaves, mid + 1, last, not side_by_side))
end

rex.action{
  name = "claude_sessions",
  title = "Open Claude Panes…",
  description = "Open a tab of Claude Code panes, one per directory, or count panes in the focused pane's directory.",
  keywords = "claude agents panes",
  args = { count = "integer?", dirs = "array?" },
  run = function(ctx, args)
    local dirs = args.dirs
    if dirs == nil or #dirs == 0 then
      local cwd = focused_cwd(ctx) or HOME
      dirs = {}
      for _ = 1, math.max(1, math.min(args.count or 3, 8)) do table.insert(dirs, cwd) end
    end

    local leaves = {}
    for i, dir in ipairs(dirs) do
      leaves[i] = rex.layout.block{
        flavor = SHELL,
        label = basename(dir),
        -- Typed into a shell rather than run as the pane's program, so the
        -- shell survives Claude exiting and it can be started again.
        options = { cwd = dir, initial_input = "claude\r" },
      }
    end

    local window, err = rex.session.new_window{
      window_label = "claude",
      layout = tile(leaves, 1, #leaves, true),
    }
    if window == nil then error(err, 0) end
    return { window_id = window.window_id }
  end,
}
rex.bind("ctrl+space>shift+c", "claude_sessions")

-- ── Nav mode (replaces skhd's herdr mode) ────────────────────────────────────
-- skhd's switcher t enters it from any app (via ~/bin/rex-front); prefix t enters
-- it from inside Rex. Browsing keys keep the mode; acting keys leave it.
-- Pane keys mirror the skhd modes one level down: hjkl point, shift+hjkl move
-- (swap's warp), s sizes (switcher s), w floats (tree w), e balances.

rex.mode("nav", { exclusive = true })
rex.bind("ctrl+space>t", "client.mode.enter", { name = "nav" })

for key, direction in pairs(directions) do
  rex.bind("nav/" .. key, "pane.focus", { direction = direction })
  rex.bind("nav/shift+" .. key, "pane.move", { direction = direction })
end
rex.bind("nav/z", "pane.zoom")
rex.bind("nav/w", "pane.float")
rex.bind("nav/x", "pane.close")
rex.bind("nav/[", "client.tab.previous")
rex.bind("nav/]", "client.tab.next")
rex.bind("nav/n", "session.next")
rex.bind("nav/p", "session.previous")
rex.bind("nav/space", "client.navigate.back")
for i = 1, 9 do
  rex.bind("nav/" .. i, "client.tab.goto", { index = i })
end

-- Entered from nav, so escape drops back to nav rather than out of both.
rex.mode("resize", { exclusive = true })
rex.bind("nav/s", "client.mode.enter", { name = "resize" })
for key, direction in pairs(directions) do
  rex.bind("resize/" .. key, "pane.resize", { direction = direction })
end
rex.bind("resize/e", "pane.balance")

-- A mode binding runs one action, so leaving the mode and acting is one action.
rex.action{
  name = "nav_then",
  title = "Leave Nav Mode and Run",
  description = "Leave nav mode, then run a client action or one of this file's actions.",
  args = { action = "string", args = "object?" },
  run = function(ctx, args)
    rex.client.queue("client.mode.exit")
    if args.action:find(".", 1, true) then
      rex.client.queue(args.action, args.args)
      return
    end
    local result, err = rex.invoke(args.action, args.args)
    if err ~= nil then error(err, 0) end
    return result
  end,
}

local function nav_then(key, action, action_args)
  rex.bind("nav/" .. key, "nav_then", { action = action, args = action_args })
end
nav_then("f", "project_session")
nav_then("c", "client.tab.new")
nav_then("d", "client.tab.close")
nav_then("enter", "pane.split", { direction = "down" })
nav_then("\\", "pane.split", { direction = "right" })
nav_then("r", "session.rename")
nav_then("shift+w", "client.tab.rename")
nav_then("shift+s", "session.new")
nav_then("shift+x", "session.close")
