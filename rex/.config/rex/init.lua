-- Rex configuration migrated from tmux (and Ghostty).
--
-- Prefix: ctrl+t, matching the tmux prefix.
-- Source: omerxx/dotfiles rex/init.lua tmux migration, plus the local
-- tmux-only extras (floax, SessionX, lazygit popup, close-others, resize).
--
-- Rex has no display-popup or tmux plugin system. The replacements here are
-- native floating layers (session.new_layer) and fzf running inside one.

-- ─────────────────────────────────────────────────────────────────────────────
-- Helpers
-- ─────────────────────────────────────────────────────────────────────────────

local function current_window(ctx)
  local view, err = rex.session.view{ session_id = ctx.session_id }
  if not view then error(err or "could not read the session view") end
  for _, window in ipairs(view.windows or {}) do
    if not ctx.block_id and window.window_id == view.active_window_id then
      return window
    end
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.block_id == ctx.block_id then return window end
      end
    end
  end
  error("the source pane is no longer in a tab")
end

local function layer_has_block(layer, block_id)
  for _, block in ipairs(layer.blocks or {}) do
    if block.block_id == block_id then return true end
  end
  return false
end

local function find_float(window, label)
  for _, layer in ipairs(window.layers or {}) do
    if layer.kind == "floating" then
      for _, block in ipairs(layer.blocks or {}) do
        if block.label == label then return layer end
      end
    end
  end
end

local function current_pwd()
  local ok, result = pcall(function()
    return rex.block.call("com.superlogical.terminal", "pwd", {})
  end)
  if not ok or not result or not result.pwd or result.pwd == "" then return nil end
  local p = result.pwd
  if p:sub(1, 7) == "file://" then
    -- Rex reports file URLs with the server's hostname, e.g.
    -- file://mac.local/Users/me/project, so strip the authority too.
    p = p:gsub("^file://[^/]*", "", 1)
    p = p:gsub("%%(%x%x)", function(hex)
      return string.char(tonumber(hex, 16))
    end)
  end
  if p:sub(1, 1) ~= "/" then return nil end
  return p
end

local function open_layer(ctx, label, command, bounds, cwd)
  local window = current_window(ctx)
  local options = {}
  if command then
    options.command = command
    options.exit = { on_completion = true }
  end
  if cwd then options.cwd = cwd end
  return assert(rex.session.new_layer{
    session_id = ctx.session_id,
    window_id = window.window_id,
    bounds = bounds,
    focus = true,
    layout = rex.layout.block{
      flavor = "com.superlogical.terminal.shell",
      label = label,
      options = options,
    },
  })
end

local function focus_or_restore(ctx, layer)
  return assert(rex.call("session.set_layer_state", {
    session_id = ctx.session_id,
    layer_id = layer.layer_id,
    state = "normal",
    focus = true,
  }))
end

-- ─────────────────────────────────────────────────────────────────────────────
-- FloaX: a persistent scratch floating shell, toggled with ctrl+t p
-- ─────────────────────────────────────────────────────────────────────────────

local FLOAX_LABEL = "floax"
local FLOAX_BOUNDS = { 0.1, 0.1, 0.8, 0.8 }

rex.action{
  name = "floax_toggle",
  title = "FloaX: Toggle Scratch Pane",
  description = "Show, hide or create the floating scratch shell for this tab.",
  run = function(ctx)
    local window = current_window(ctx)
    local layer = find_float(window, FLOAX_LABEL)
    if layer then
      if layer.state == "minimized" then
        return focus_or_restore(ctx, layer)
      end
      if window.focused_block_id and layer_has_block(layer, window.focused_block_id) then
        return assert(rex.call("session.set_layer_state", {
          session_id = ctx.session_id,
          layer_id = layer.layer_id,
          state = "minimized",
        }))
      end
      return focus_or_restore(ctx, layer)
    end
    return open_layer(ctx, FLOAX_LABEL, nil, FLOAX_BOUNDS, current_pwd())
  end,
}

rex.action{
  name = "floax_menu",
  title = "FloaX: Menu",
  description = "Resize, minimize or close the scratch floating pane.",
  run = function(ctx)
    local window = current_window(ctx)
    local layer = find_float(window, FLOAX_LABEL)
    if not layer then return end
    local choice = rex.ui.pick{
      title = "FloaX",
      placeholder = "Resize, minimize or close",
      items = {
        { id = "full", title = "Fullscreen", icon = "terminal" },
        { id = "80", title = "Size 80%", icon = "terminal" },
        { id = "60", title = "Size 60%", icon = "terminal" },
        { id = "minimize", title = "Minimize", icon = "terminal" },
        { id = "close", title = "Close", icon = "terminal" },
      },
    }
    if not choice then return end
    if choice == "minimize" then
      return assert(rex.call("session.set_layer_state", {
        session_id = ctx.session_id,
        layer_id = layer.layer_id,
        state = "minimized",
      }))
    end
    if choice == "close" then
      return assert(rex.call("session.close_layer", {
        session_id = ctx.session_id,
        layer_id = layer.layer_id,
      }))
    end
    local bounds = FLOAX_BOUNDS
    if choice == "full" then bounds = { 0, 0, 1, 1 } end
    if choice == "60" then bounds = { 0.2, 0.2, 0.6, 0.6 } end
    assert(rex.call("session.resize_layer", {
      session_id = ctx.session_id,
      layer_id = layer.layer_id,
      bounds = bounds,
    }))
    return focus_or_restore(ctx, layer)
  end,
}

-- ─────────────────────────────────────────────────────────────────────────────
-- LazyGit: floating pane in the current directory, ctrl+t g
-- ─────────────────────────────────────────────────────────────────────────────

rex.action{
  name = "lazygit_float",
  title = "LazyGit: Floating Pane",
  description = "Open lazygit in a floating pane in the current directory.",
  run = function(ctx)
    local window = current_window(ctx)
    local layer = find_float(window, "lazygit")
    if layer then
      if layer.state == "minimized" then return focus_or_restore(ctx, layer) end
      return focus_or_restore(ctx, layer)
    end
    return open_layer(ctx, "lazygit", { "lazygit" }, FLOAX_BOUNDS, current_pwd())
  end,
}

-- ─────────────────────────────────────────────────────────────────────────────
-- SessionX: fzf session picker with previews, ctrl+t O
-- ─────────────────────────────────────────────────────────────────────────────

local SESSIONX_SCRIPT = [=[
set -u
current_session=$1
cwd=${2:-$HOME}

pause() {
  printf '\n%s\n' "$1" >&2
  printf 'Press Enter to return to SessionX...'
  IFS= read -r _ || true
}

list_rows() {
  rex session list --json 2>/dev/null |
    jq -r '.sessions[] | [.session_id, (.label // "")] | @tsv' 2>/dev/null
}

app_client() {
  local app
  app=$(rex client list --json 2>/dev/null |
    jq -r '[.clients[] | select(.info.kind == "app")][0].client_id // empty' 2>/dev/null)
  if [ -n "$app" ]; then
    printf '%s\n' "$app"
    return
  fi
  printf '%s\n' "${REX_CLIENT:-}"
}

switch_session() {
  local id=$1 app out
  app=$(app_client)
  if [ -z "$app" ]; then
    pause "SessionX: no Rex app client is connected."
    return 1
  fi
  if ! out=$(rex -C "$app" do session.select session_id="$id" 2>&1); then
    pause "SessionX: could not switch session: $out"
    return 1
  fi
}

create_session() {
  local name=$1 out id
  if ! out=$(rex session new "$name" --cwd "$cwd" --json 2>&1); then
    pause "SessionX: could not create session: $out"
    return 1
  fi
  id=$(printf '%s\n' "$out" | jq -r '.session_id // empty' 2>/dev/null)
  if [ -z "$id" ]; then
    pause "SessionX: session created, but Rex did not return its ID."
    return 1
  fi
  switch_session "$id"
}

rename_session() {
  local id=$1 old=$2 name out
  printf '\nNew name for "%s": ' "$old"
  IFS= read -r name || return 1
  if [ -z "$name" ]; then return 0; fi
  if ! out=$(rex session rename "$id" "$name" 2>&1); then
    pause "SessionX: could not rename session: $out"
    return 1
  fi
}

kill_session() {
  local id=$1 label=$2 answer out
  if [ "$id" = "$current_session" ]; then
    pause "SessionX: the current session cannot be killed here."
    return 1
  fi
  printf '\nKill session "%s"? [y/N] ' "$label"
  IFS= read -r answer || return 1
  case "$answer" in
    y|Y|yes|YES|Yes) ;;
    *) return 0 ;;
  esac
  if ! out=$(rex session kill "$id" 2>&1); then
    pause "SessionX: could not kill session: $out"
    return 1
  fi
}

while true; do
  rows=$(list_rows)
  if [ -z "$rows" ]; then
    pause "SessionX: could not list sessions."
    exit 1
  fi

  out=$(
    printf '%s\n' "$rows" |
      FZF_DEFAULT_OPTS= FZF_DEFAULT_OPTS_FILE=/dev/null \
        fzf --delimiter=$'\t' --with-nth=2 \
          --layout=reverse \
          --prompt='  SessionX > ' \
          --header='enter switch/new | ctrl-n new | ctrl-r rename | ctrl-x kill' \
          --expect=ctrl-n,ctrl-r,ctrl-x \
          --print-query \
          --preview 'rex session inspect {1} --json | jq -r "\"Session: \" + (.label // \"\") + \"\n\n\" + ([.windows[].label // empty] | join(\"\n\"))"' \
          --preview-window='right,55%'
  )
  status=$?
  if [ "$status" -eq 130 ] || [ "$status" -eq 2 ]; then exit 0; fi
  if [ "$status" -ne 0 ] && [ "$status" -ne 1 ]; then exit "$status"; fi

  query=$(printf '%s\n' "$out" | sed -n '1p')
  key=$(printf '%s\n' "$out" | sed -n '2p')
  selection=$(printf '%s\n' "$out" | sed -n '3p')
  id=${selection%%$'\t'*}
  label=${selection#*$'\t'}
  if [ "$selection" = "$id" ]; then label=""; fi

  case "$key" in
    ctrl-n)
      name=$query
      if [ -z "$name" ]; then
        printf '\nNew session name: '
        IFS= read -r name || exit 0
      fi
      if [ -z "$name" ]; then continue; fi
      if create_session "$name"; then exit 0; fi
      ;;
    ctrl-r)
      if [ -n "$id" ]; then rename_session "$id" "$label"; fi
      ;;
    ctrl-x)
      if [ -n "$id" ]; then kill_session "$id" "$label"; fi
      ;;
    *)
      if [ -n "$id" ]; then
        if switch_session "$id"; then exit 0; fi
      elif [ -n "$query" ]; then
        if create_session "$query"; then exit 0; fi
      else
        exit 0
      fi
      ;;
  esac
done
]=]

rex.action{
  name = "sessionx",
  title = "SessionX: Session Picker",
  description = "fzf picker over Rex sessions with tab previews.",
  run = function(ctx)
    local window = current_window(ctx)
    local existing = find_float(window, "sessionx")
    if existing then return focus_or_restore(ctx, existing) end

    local cwd = current_pwd() or ""
    return open_layer(ctx, "sessionx", {
      "/bin/bash", "-c", SESSIONX_SCRIPT, "rex-sessionx",
      ctx.session_id, cwd,
    }, { 0.1, 0.1, 0.8, 0.75 }, cwd ~= "" and cwd or nil)
  end,
}

rex.action{
  name = "sessionx_switch",
  title = "SessionX: Switch Session",
  args = { session_id = "string" },
  run = function(ctx, args)
    rex.client.queue("session.select", { session_id = args.session_id })
  end,
}

rex.action{
  name = "sessionx_new",
  title = "SessionX: New Session",
  args = { label = "string?", cwd = "string?" },
  run = function(ctx, args)
    local options = {}
    if args.cwd and args.cwd ~= "" then options.cwd = args.cwd end
    local created, err = rex.call("session.create", {
      label = args.label,
      initial_windows = {
        {
          layout = rex.layout.block{
            flavor = "com.superlogical.terminal.shell",
            options = options,
          },
        },
      },
    })
    if not created then
      rex.log("warn", "sessionx_new: " .. (err or "could not create session"))
      return
    end
    rex.client.queue("session.select", { session_id = created.session_id })
  end,
}

rex.action{
  name = "sessionx_rename_current",
  title = "SessionX: Rename Current Session",
  run = function(ctx)
    local view, err = rex.session.view{}
    if not view then error(err or "could not read the session") end
    local name = rex.ui.input{
      title = "Rename session",
      value = view.label,
      confirm = "Rename",
    }
    if name == nil then return end
    local result, rename_err = rex.call("session.set_label", {
      session_id = ctx.session_id,
      label = name,
    })
    if not result then
      rex.log("warn", "sessionx_rename_current: " .. (rename_err or "rename failed"))
    end
  end,
}

-- ─────────────────────────────────────────────────────────────────────────────
-- Generic floating minimize / restore (omerxx's tmux_minimize_restore)
-- ─────────────────────────────────────────────────────────────────────────────

local RESTORE_SCRIPT = [=[
set -u
session_id=$1
rows=$2
if selected=$(printf '%s\n' "$rows" | FZF_DEFAULT_OPTS= FZF_DEFAULT_OPTS_FILE=/dev/null \
  fzf --no-multi --delimiter=$'\t' --with-nth=2.. --layout=reverse \
    --prompt='Restore pane > ' --header='Enter: restore | Esc: cancel'); then
  rex do -s "$session_id" float_restore layer_id="${selected%%$'\t'*}"
else
  status=$?
  if [ "$status" -ne 1 ] && [ "$status" -ne 130 ]; then exit "$status"; fi
fi
]=]

rex.action{
  name = "float_restore",
  title = "Restore Floating Pane",
  args = { layer_id = "string" },
  run = function(ctx, args)
    return assert(rex.call("session.set_layer_state", {
      session_id = ctx.session_id,
      layer_id = args.layer_id,
      state = "normal",
      focus = true,
    }))
  end,
}

rex.action{
  name = "float_minimize_restore",
  title = "Minimize or Restore Floating Pane",
  run = function(ctx)
    local window = current_window(ctx)
    local focused = ctx.block_id or window.focused_block_id
    local hidden = {}

    for _, layer in ipairs(window.layers or {}) do
      if layer.kind == "floating" then
        if layer.state == "minimized" then
          hidden[#hidden + 1] = layer
        else
          for _, block in ipairs(layer.blocks or {}) do
            if block.block_id == focused then
              return assert(rex.call("session.set_layer_state", {
                session_id = ctx.session_id,
                layer_id = layer.layer_id,
                state = "minimized",
              }))
            end
          end
        end
      end
    end

    if #hidden == 0 then return end
    if #hidden == 1 then
      return assert(rex.invoke("float_restore", { layer_id = hidden[1].layer_id }))
    end

    local rows = {}
    for index, layer in ipairs(hidden) do
      local labels = {}
      for _, block in ipairs(layer.blocks or {}) do
        labels[#labels + 1] = (block.label or block.block_id):gsub("[%c]", " ")
      end
      rows[#rows + 1] = layer.layer_id .. "\t" .. index .. ": " .. table.concat(labels, " | ")
    end

    return open_layer(ctx, "restore-floats", {
      "/bin/bash", "-c", RESTORE_SCRIPT, "rex-restore",
      ctx.session_id, table.concat(rows, "\n"),
    }, { 0.1, 0.1, 0.8, 0.8 })
  end,
}

-- ─────────────────────────────────────────────────────────────────────────────
-- Local tmux extras
-- ─────────────────────────────────────────────────────────────────────────────

rex.action{
  name = "open_cwd",
  title = "Open Current Directory",
  description = "Open the focused pane's directory in Finder.",
  run = function(ctx)
    local cwd = current_pwd()
    if not cwd then return end
    local result, err = rex.exec{ "open", cwd }
    if not result then rex.log("warn", "open_cwd: " .. (err or "open failed")) end
  end,
}

-- ─────────────────────────────────────────────────────────────────────────────
-- Tabs
-- ─────────────────────────────────────────────────────────────────────────────

rex.bind("ctrl+t>c", "client.tab.new")
rex.bind("ctrl+t>ctrl+c", "client.tab.new")
rex.bind("ctrl+t>ctrl+t", "client.tab.next")
rex.bind("ctrl+t>shift+h", "client.tab.previous")
rex.bind("ctrl+t>shift+l", "client.tab.next")
rex.bind("ctrl+t>r", "client.tab.rename")
rex.bind("ctrl+t>shift+r", "client.config.reload")
rex.bind("ctrl+shift+left", "client.tab.previous")
rex.bind("ctrl+shift+right", "client.tab.next")

for index = 1, 9 do
  rex.bind("ctrl+t>" .. index, "client.tab.goto", { index = index })
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Panes
-- ─────────────────────────────────────────────────────────────────────────────

rex.bind("ctrl+t>h", "pane.focus", { direction = "left" })
rex.bind("ctrl+t>j", "pane.focus", { direction = "down" })
rex.bind("ctrl+t>k", "pane.focus", { direction = "up" })
rex.bind("ctrl+t>l", "pane.focus", { direction = "right" })

rex.bind("ctrl+t>v", "pane.split", { direction = "right" })
rex.bind("ctrl+t>s", "pane.split", { direction = "down" })
rex.bind("ctrl+t>shift+\\", "pane.split", { direction = "down" })

rex.bind("ctrl+t>z", "pane.zoom")
rex.bind("ctrl+t>x", "pane.move", { direction = "down" })
rex.bind("ctrl+t>e", "pane.close_others")
rex.bind("ctrl+t>[", "pane.copy_mode.enter")
rex.bind("ctrl+t>t", "client.toolbar.reveal")

-- Resize, omerxx's tmux bindings: , . - = by 20/7.
rex.bind("ctrl+t>,", "pane.resize", { amount = 20, direction = "left" })
rex.bind("ctrl+t>.", "pane.resize", { amount = 20, direction = "right" })
rex.bind("ctrl+t>-", "pane.resize", { amount = 7, direction = "down" })
rex.bind("ctrl+t>=", "pane.resize", { amount = 7, direction = "up" })

-- Local tmux bindings: C-h/j/k/l by 5.
rex.bind("ctrl+t>ctrl+h", "pane.resize", { amount = 5, direction = "left" })
rex.bind("ctrl+t>ctrl+j", "pane.resize", { amount = 5, direction = "down" })
rex.bind("ctrl+t>ctrl+k", "pane.resize", { amount = 5, direction = "up" })
rex.bind("ctrl+t>ctrl+l", "pane.resize", { amount = 5, direction = "right" })

-- ─────────────────────────────────────────────────────────────────────────────
-- Sessions and floating panes
-- ─────────────────────────────────────────────────────────────────────────────

rex.bind("ctrl+t>shift+s", "session.switch")
rex.bind("ctrl+t>shift+'", "session.switch")
-- Ctrl+T O is Rex's native session switcher and works without Remote Control.
rex.bind("ctrl+t>o", "session.switch")
-- Ctrl+T Shift+O is the fzf SessionX picker. It needs Rex Remote Control
-- (Settings -> General) so it can ask the app to select the chosen session.
rex.bind("ctrl+t>shift+o", "sessionx")
rex.bind("ctrl+t>p", "floax_toggle")
rex.bind("ctrl+t>shift+p", "floax_menu")
rex.bind("ctrl+t>m", "float_minimize_restore")
rex.bind("ctrl+t>g", "lazygit_float")
rex.bind("ctrl+t>ctrl+o", "open_cwd")

-- ─────────────────────────────────────────────────────────────────────────────
-- Repeat mode: prefix Ctrl+R, then resize/focus without the prefix
-- ─────────────────────────────────────────────────────────────────────────────

rex.mode("repeat", { exclusive = true })
rex.bind("ctrl+t>ctrl+r", "client.mode.enter", { name = "repeat" })
rex.bind("repeat/enter", "client.mode.exit")
rex.bind("repeat/escape", "client.mode.exit")
rex.bind("repeat/e", "pane.close_others")

rex.bind("repeat/h", "pane.focus", { direction = "left" })
rex.bind("repeat/j", "pane.focus", { direction = "down" })
rex.bind("repeat/k", "pane.focus", { direction = "up" })
rex.bind("repeat/l", "pane.focus", { direction = "right" })

rex.bind("repeat/,", "pane.resize", { amount = 20, direction = "left" })
rex.bind("repeat/.", "pane.resize", { amount = 20, direction = "right" })
rex.bind("repeat/-", "pane.resize", { amount = 7, direction = "down" })
rex.bind("repeat/=", "pane.resize", { amount = 7, direction = "up" })

rex.bind("repeat/ctrl+h", "pane.resize", { amount = 5, direction = "left" })
rex.bind("repeat/ctrl+j", "pane.resize", { amount = 5, direction = "down" })
rex.bind("repeat/ctrl+k", "pane.resize", { amount = 5, direction = "up" })
rex.bind("repeat/ctrl+l", "pane.resize", { amount = 5, direction = "right" })

-- ─────────────────────────────────────────────────────────────────────────────
-- URL picker (rex-fzf-url): ctrl+t u
-- ─────────────────────────────────────────────────────────────────────────────

require("plugins.rex-fzf-url").setup({ key = "ctrl+t>u" })
