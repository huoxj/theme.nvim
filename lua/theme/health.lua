local M = {}

local cfg = require("theme.config")
local data = require("theme.data")
local slot = require("theme.slot")

local STARTUP_MODES = {
  noop = true, time = true, light = true, dark = true, random = true,
}

---@param tool string
---@return boolean
local function executable(tool)
  return vim.fn.executable(tool) == 1
end

function M.check()
  vim.health.start("theme.nvim")

  if vim.fn.has("nvim-0.11") == 1 then
    vim.health.ok("Neovim >= 0.11")
  else
    vim.health.error("Neovim >= 0.11 is required")
  end

  if executable("git") then
    vim.health.ok("git found")
  else
    vim.health.error("git not found", {
      "git is required to install and update themes",
    })
  end

  if executable("curl") then
    vim.health.ok("curl found")
  else
    vim.health.warn("curl not found", {
      "live README preview uses curl; the info card is shown instead",
    })
  end

  if not vim.api.nvim_get_runtime_file("lua/theme/hl.json", false)[1] then
    vim.health.error("theme dataset lua/theme/hl.json not found")
  else
    local count = 0
    for _ in pairs(data.repos()) do count = count + 1 end
    if count > 0 then
      vim.health.ok(("theme dataset loaded (%d repos)"):format(count))
    else
      vim.health.error("theme dataset loaded no repos")
    end
  end

  local startup = cfg.opts.startup or "time"
  if STARTUP_MODES[startup] then
    vim.health.ok(("startup = %q"):format(startup))
  else
    vim.health.error(("unknown startup mode: %s"):format(vim.inspect(startup)))
  end

  for _, key in ipairs({ "light_override", "dark_override" }) do
    local name = cfg.opts[key]
    if name ~= nil then
      if type(name) == "string" and slot.exists(name) then
        vim.health.ok(("%s = %s"):format(key, name))
      else
        vim.health.error(("%s = %s is not a colorscheme on runtimepath")
          :format(key, vim.inspect(name)))
      end
    end
  end

  local state_path = vim.fs.joinpath(vim.fn.stdpath("state"), "theme.json")
  if not vim.uv.fs_stat(state_path) then
    vim.health.info("no saved theme state at " .. state_path)
  elseif vim.fn.filereadable(state_path) == 1 then
    vim.health.ok("theme state readable: " .. state_path)
  else
    vim.health.warn("theme state not readable: " .. state_path)
  end

  local slots = slot.read()
  for _, bg in ipairs({ "light", "dark" }) do
    local name = slots[bg]
    if name and not slot.exists(name) then
      vim.health.warn(("remembered %s theme %q is not on runtimepath")
        :format(bg, name))
    end
  end

  if pcall(require, "markview") then
    vim.health.ok("markview.nvim found (README preview enabled)")
  else
    vim.health.info("markview.nvim not installed (README preview shows the info card)")
  end

  if pcall(require, "telescope") then
    vim.health.ok("telescope.nvim found (:Telescope themes available)")
  else
    vim.health.info("telescope.nvim not installed (:Telescope themes unavailable)")
  end
end

return M
