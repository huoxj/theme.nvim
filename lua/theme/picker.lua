-- Telescope picker over installed (non-builtin) colorschemes.
local M = {}

local pickers = require("telescope.pickers")
local finders = require("telescope.finders")
local actions = require("telescope.actions")
local action_state = require("telescope.actions.state")
local conf = require("telescope.config")

local pool = require("theme.pool")
local data = require("theme.data")
local cs = require("theme.colorscheme")
local slot = require("theme.slot")

local function entry_maker(name)
  local repo = data.repo_of(name)
  local display = repo and (name .. "  " .. repo) or name
  return {
    value = name,
    ordinal = repo and (name .. " " .. repo) or name,
    display = function()
      if not repo then return display end
      return display, { { { #name + 2, #display }, "TelescopeResultsComment" } }
    end,
  }
end

---@param opts? table
function M.pick(opts)
  local names = pool.available_themes()
  if #names == 0 then
    return vim.notify("theme: no themes found", vim.log.levels.WARN)
  end

  pickers.new(opts or {}, {
    prompt_title = "Themes (" .. #names .. ")",
    finder = finders.new_table({ results = names, entry_maker = entry_maker }),
    sorter = conf.values.generic_sorter({}),
    attach_mappings = function(prompt_bufnr)
      actions.select_default:replace(function()
        local entry = action_state.get_selected_entry()
        actions.close(prompt_bufnr)
        if entry and cs.apply(entry.value) then slot.remember(entry.value) end
      end)
      return true
    end,
  }):find()
end

return M
