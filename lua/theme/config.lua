local M = {}

local DEFAULTS = {
  --- Persisted colorscheme for each background. Overrides what the panel
  --- remembered; must name a colorscheme on the runtimepath.
  light = nil,
  dark = nil,
  --- Startup random pick. `enable` short-circuits the light/dark slots.
  random = {
    enable = false,
    -- '#all': every theme on runtimepath; '#builtin': Neovim's own themes
    pool = {
      include = { "#all" },
      exclude = {},
    },
    -- "time": the pool for the time of day; "lightonly"/"darkonly": that half
    -- only; "none": no filter.
    filter = "time",
  },
  --- Day/night switching of the persisted slots. Without coordinates this is a
  --- fixed 06:00-18:00 local day.
  time = {
    enable = true,
    latitude = nil,
    longitude = nil,
  },
}

M.opts = vim.deepcopy(DEFAULTS)

---@param opts? { light?: string, dark?: string, random?: { enable?: boolean, pool?: { include?: string[], exclude?: string[] }, filter?: string }, time?: { enable?: boolean, latitude?: number, longitude?: number } }
function M.setup(opts)
  M.opts = vim.tbl_deep_extend("force", vim.deepcopy(DEFAULTS), opts or {})
end

return M
