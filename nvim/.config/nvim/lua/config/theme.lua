local M = {}

local themes = { "oscura", "solarized-osaka" }
local default_theme = "oscura"
local state_file = vim.fn.stdpath("state") .. "/theme"

local function is_supported(name)
  return vim.tbl_contains(themes, name)
end

local function read_saved()
  local ok, lines = pcall(vim.fn.readfile, state_file)
  if not ok or not lines[1] then
    return nil
  end
  local name = vim.trim(lines[1])
  if is_supported(name) then
    return name
  end
end

local function save(name)
  vim.fn.mkdir(vim.fn.fnamemodify(state_file, ":h"), "p")
  vim.fn.writefile({ name }, state_file)
end

local function apply(name)
  if not is_supported(name) then
    vim.notify("Unknown theme: " .. tostring(name), vim.log.levels.ERROR)
    return false
  end

  local ok, err = pcall(vim.cmd.colorscheme, name)
  if not ok then
    vim.notify("Could not load theme " .. name .. ": " .. tostring(err), vim.log.levels.ERROR)
    return false
  end
  return true
end

--- Switch to a supported theme and remember it for the next start.
---@param name "oscura"|"solarized-osaka"
function M.set(name)
  if apply(name) then
    save(name)
    vim.notify("Theme: " .. name, vim.log.levels.INFO)
  end
end

--- Toggle between Oscura and Solarized Osaka.
function M.toggle()
  local current = vim.g.colors_name
  local next_theme = current == "oscura" and "solarized-osaka" or "oscura"
  M.set(next_theme)
end

--- Pick a theme interactively.
function M.pick()
  vim.ui.select(themes, {
    prompt = "Select theme",
    format_item = function(name)
      return name == "solarized-osaka" and "Solarized Osaka" or "Oscura"
    end,
  }, function(choice)
    if choice then
      M.set(choice)
    end
  end)
end

local function setup_commands()
  vim.api.nvim_create_user_command("Theme", function(cmd)
    local name = vim.trim(cmd.args or "")
    if name == "" then
      M.pick()
    else
      M.set(name)
    end
  end, {
    nargs = "?",
    complete = function(arg_lead)
      return vim.tbl_filter(function(name)
        return name:find(arg_lead, 1, true) == 1
      end, themes)
    end,
    desc = "Switch theme: oscura or solarized-osaka",
  })

  vim.api.nvim_create_user_command("ThemeToggle", M.toggle, {
    desc = "Toggle between Oscura and Solarized Osaka",
  })

  vim.keymap.set("n", "<leader>uy", M.toggle, {
    desc = "Toggle theme (Oscura / Solarized Osaka)",
  })
end

--- Called by LazyVim at startup: restore the last explicitly chosen theme.
function M.restore()
  setup_commands()
  apply(read_saved() or default_theme)
end

return M
