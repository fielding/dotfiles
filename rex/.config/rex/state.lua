-- Prints every Rex terminal pane as JSON for tools outside Rex (yabai-organize, rex-organize).
-- Run with: rex do ~/.config/rex/state.lua
local terminal = "com.superlogical.terminal"
local list, err = rex.call("session.list")
if list == nil then error(err, 0) end

local panes = {}
for _, s in ipairs(list.sessions or {}) do
  -- list_blocks only answers for a session this connection is attached to.
  rex.call("session.attach", { session_id = s.session_id })
  local view = rex.call("session.view", { session_id = s.session_id }) or {}
  local tab_label = {}
  for _, w in ipairs(view.windows or {}) do tab_label[w.window_id] = w.label end

  local blocks = rex.call("session.list_blocks", { session_id = s.session_id })
  for _, b in ipairs((blocks or {}).blocks or {}) do
    if b.creator_name == terminal and b.placement ~= "detached" then
      local function call(method)
        return rex.call("block.method", { session_id = s.session_id, block_id = b.block_id, method = method })
      end
      local proc = call("process") or {}
      local title = call("title") or {}
      local status = call("program_status") or {}
      panes[#panes + 1] = {
        session_id = s.session_id,
        session = s.label,
        block_id = b.block_id,
        window_id = b.window_id,
        window_label = tab_label[b.window_id],
        foreground = proc.foreground,
        process = proc,
        title = title.title,
        status = (status.records or {})[1],
      }
    end
  end
end
return { sessions = list.sessions, panes = panes }
