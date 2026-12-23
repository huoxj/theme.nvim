-- Theme discovery on runtimepath + the random-pool include/exclude rules.
local M = {}

local cfg = require("theme.config")
local cs = require("theme.colorscheme")
local data = require("theme.data")
local slot = require("theme.slot")
local time = require("theme.time")

local scanned = false
local builtin, installed = {}, {}

local function scan()
  if scanned then return end
  scanned = true

  local runtime = vim.fs.normalize(vim.env.VIMRUNTIME or "")
  for _, file in ipairs(vim.api.nvim_get_runtime_file("colors/*", true)) do
    local ext = vim.fn.fnamemodify(file, ":e")
    if ext == "vim" or ext == "lua" then
      local name = vim.fn.fnamemodify(file, ":t:r")
      if vim.fs.normalize(file):sub(1, #runtime + 1) == runtime .. "/" then
        builtin[#builtin + 1] = name
      else
        installed[#installed + 1] = name
      end
    end
  end
end

---@return string[]
function M.builtin_themes()
  scan()
  return builtin
end

---@return string[]
function M.installed_themes()
  scan()
  return installed
end

---@return string[]
function M.all_themes()
  scan()
  local all = vim.list_slice(builtin)
  vim.list_extend(all, installed)
  return all
end

--- Non-builtin colorscheme names currently on runtimepath, deduplicated and
--- sorted. Scanned fresh (not the cached random-pool scan), so themes installed
--- during this session show up.
---@return string[]
function M.available_themes()
  local runtime = vim.fs.normalize(vim.env.VIMRUNTIME or "")
  local names, seen = {}, {}
  for _, file in ipairs(vim.api.nvim_get_runtime_file("colors/*", true)) do
    local ext = vim.fn.fnamemodify(file, ":e")
    if ext == "vim" or ext == "lua" then
      local norm = vim.fs.normalize(file)
      if norm:sub(1, #runtime + 1) ~= runtime .. "/" then
        local name = vim.fn.fnamemodify(file, ":t:r")
        if not seen[name] then
          seen[name] = true
          names[#names + 1] = name
        end
      end
    end
  end
  table.sort(names)
  return names
end

--- Resolve one pool entry: a tag (#all/#builtin) or a plain theme name.
---@param spec string
---@return string[]
local function resolve(spec)
  if spec == "#all" then return M.all_themes() end
  if spec == "#builtin" then return M.builtin_themes() end
  if spec:sub(1, 1) == "#" then
    vim.notify("theme: unknown theme spec: " .. spec, vim.log.levels.WARN)
    return {}
  end
  return { spec }
end

--- Append (never overwrite) the names resolved from every spec.
---@param specs string[]
---@return string[]
local function resolve_all(specs)
  local names = {}
  for _, spec in ipairs(specs) do
    vim.list_extend(names, resolve(spec))
  end
  return names
end

--- The names a random theme is picked from: include - exclude - current.
---@return string[]
function M.random_pool()
  local excluded = {}
  for _, name in ipairs(resolve_all(cfg.opts.random.pool.exclude)) do
    excluded[name] = true
  end
  excluded[cs.current()] = true

  local pool, seen = {}, {}
  for _, name in ipairs(resolve_all(cfg.opts.random.pool.include)) do
    if not excluded[name] and not seen[name] then
      seen[name] = true
      pool[#pool + 1] = name
    end
  end
  -- TODO(R6): drop disliked themes here
  return M.filter(pool, cfg.opts.random.filter)
end

--- Keep only the themes whose background matches `filter`.
---
--- "time" asks the sun (a symmetric filter), so it halves whatever the pool
--- rules already picked; "lightonly"/"darkonly" are the fixed halves and
--- "none" filters nothing. A theme the dataset does not carry has no known
--- background and is kept by "none" only.
---@param names string[]
---@param filter string "time"|"lightonly"|"darkonly"|"none"
---@return string[]
function M.filter(names, filter)
  if filter == "none" then return names end
  local want = filter == "lightonly" and "light"
    or filter == "darkonly" and "dark"
    or time.is_day() and "light" or "dark"

  local kept = {}
  for _, name in ipairs(names) do
    local bg = data.bg_type(name)
    if bg == want or bg == "both" then kept[#kept + 1] = name end
  end
  return kept
end

--- Pick a startup theme according to `opts.startup` and apply it.
---
--- `time` picks the light/dark slot for the time of day; `light`/`dark` pick
--- that slot directly; `random` uses the random pool; `noop` applies nothing.
--- An empty or invalid slot applies nothing.
function M.startup()
  local mode = cfg.opts.startup
  if mode == nil then mode = "time" end
  if mode == "noop" then return end
  if mode == "random" then return M.pick_random() end
  if mode == "time" then
    mode = time.is_day() and "light" or "dark"
  end
  if mode ~= "light" and mode ~= "dark" then
    vim.notify(("theme: unknown startup mode: %s"):format(tostring(mode)),
      vim.log.levels.WARN)
    return
  end
  local name = slot.resolve(mode)
  if name then
    if vim.o.background ~= mode then vim.o.background = mode end
    cs.apply(name)
  end
end

--- Apply a random theme from the pool, narrowed by `random.filter`.
function M.pick_random()
  math.randomseed(math.floor(vim.uv.hrtime() * vim.fn.getpid()) % 2147483647)
  local pool = M.random_pool()
  if #pool == 0 then
    vim.notify(("theme: no themes in the random pool (filter: %s)")
      :format(cfg.opts.random.filter), vim.log.levels.WARN)
    return
  end
  return cs.apply(pool[math.random(#pool)])
end

return M
