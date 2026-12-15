-- The persisted light/dark colorscheme slots.
--
-- Two writers: the panel (and the picker) remember whatever they apply, keyed by
-- that colorscheme's background; `opts.light_override`/`opts.dark_override`
-- replace the value read from the matching slot. Resolution is override >
-- remembered > nil.
local M = {}

local cfg = require("theme.config")
local data = require("theme.data")

local function path()
  return vim.fs.joinpath(vim.fn.stdpath("state"), "theme.json")
end

local stored

--- The remembered slots, read once and kept in memory.
---@return { light?: string, dark?: string }
function M.read()
  if stored then return stored end
  stored = {}
  local file = io.open(path(), "rb")
  if not file then return stored end
  local ok, doc = pcall(vim.json.decode, file:read("*a"))
  file:close()
  if ok and type(doc) == "table" then stored = doc end
  return stored
end

local function write(slots)
  stored = slots
  local file = io.open(path(), "wb")
  if not file then return end
  file:write(vim.json.encode(slots))
  file:close()
end

--- Whether `name` resolves to a colorscheme file on the runtimepath.
---@param name string
---@return boolean
function M.exists(name)
  return #vim.api.nvim_get_runtime_file(("colors/%s.{vim,lua}"):format(name), false) > 0
end

--- Light or dark, from the colorscheme that is actually applied.
---
--- WCAG relative luminance of `Normal.bg`; a theme with no `Normal.bg` has
--- nothing to judge and is treated as dark. Measured spread is wide (light
--- themes ~0.76+ / dark ~0.02-), so 0.5 is not a close call.
---@return "light"|"dark"
function M.current_bg()
  local hl = vim.api.nvim_get_hl(0, { name = "Normal" })
  if not hl.bg then return "dark" end
  local function channel(c)
    c = c / 255
    return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
  end
  local r, g, b = math.floor(hl.bg / 65536) % 256, math.floor(hl.bg / 256) % 256, hl.bg % 256
  local luma = 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
  return luma > 0.5 and "light" or "dark"
end

--- Remember an applied colorscheme in the slot(s) its background belongs to.
---
--- The dataset's `bg_type` is authoritative; a theme it does not carry (a
--- builtin, a non-dataset clone) falls back to the row's variant, then to
--- measuring the applied colorscheme.
---@param name string
---@param bg? "light"|"dark"|""
function M.remember(name, bg)
  bg = data.bg_type(name) or bg
  if not bg or bg == "" then bg = M.current_bg() end
  local slots = M.read()
  if bg == "light" or bg == "both" then slots.light = name end
  if bg == "dark" or bg == "both" then slots.dark = name end
  write(slots)
end

--- The colorscheme to apply for `bg`, or nil when the slot is empty or invalid.
--- An invalid override reports an error and stops instead of falling through.
---@param bg "light"|"dark"
---@return string?
function M.resolve(bg)
  local override = cfg.opts[bg .. "_override"]
  if override then
    if M.exists(override) then return override end
    vim.notify(("theme: %s_override = '%s' is not a colorscheme"):format(bg, override),
      vim.log.levels.ERROR)
    return nil
  end

  local remembered = M.read()[bg]
  if remembered then
    if M.exists(remembered) then return remembered end
    vim.notify(("theme: remembered %s theme '%s' is gone"):format(bg, remembered),
      vim.log.levels.ERROR)
  end

  return nil
end

return M
