local M = {}

local DEFAULTS = {
  --- Startup mode: "noop" | "time" | "light" | "dark" | "random".
  startup = "time",
  --- Replace the remembered colorscheme read from the light/dark slot at
  --- startup; must name a colorscheme on the runtimepath.
  light_override = nil,
  dark_override = nil,
  --- Random pick settings, used by `startup = "random"` and `:Theme random`.
  random = {
    -- '#all': every theme on runtimepath; '#builtin': Neovim's own themes
    pool = {
      include = { "#all" },
      exclude = {},
    },
    -- "time": the pool for the time of day; "lightonly"/"darkonly": that half
    -- only; "none": no filter.
    filter = "time",
  },
  --- Day/night window for `startup = "time"`. Without coordinates this is a
  --- fixed 06:00-18:00 local day.
  time = {
    latitude = nil,
    longitude = nil,
  },
}

M.opts = vim.deepcopy(DEFAULTS)

---@param opts? { startup?: "noop"|"time"|"light"|"dark"|"random", light_override?: string, dark_override?: string, random?: { pool?: { include?: string[], exclude?: string[] }, filter?: string }, time?: { latitude?: number, longitude?: number } }
function M.setup(opts)
  M.opts = vim.tbl_deep_extend("force", vim.deepcopy(DEFAULTS), opts or {})
end

return M
