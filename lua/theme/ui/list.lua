-- Panel content: installed-theme rows, dataset-backed repo and colorscheme
-- rows, the preview bodies, and the hint bar. Row builders return render.Line
-- objects.
local M = {}

local data = require("theme.data")
local render = require("theme.ui.render")
local install = require("theme.install")

-- Highlight groups whose colour is shown as a swatch on each colorscheme row.
local SWATCH_GROUPS = { "Search", "PmenuSel", "Visual", "StatusLine", "Pmenu" }
local LABEL_W = 5 -- widest variant label ("light")

-- Glyphs on the info card, matching the panel's existing icon style.
local REPO_ICON = "\u{f09b}"
local USER_ICON = "\u{f007}"
local STAR = "\u{2605}"
local SECTION = "\u{25B8}"

-- Install-state chip on a repo row: ours (installed by the panel), elsewhere
-- (provided by the user's own config), shadow (both). "none" renders blank.
local CHIP = { ours = "\u{2713}", elsewhere = "\u{2261}", shadow = "\u{26A0}" }
local CHIP_HL = { ours = "ThemeUIOurs", elsewhere = "ThemeUIElsewhere",
  shadow = "ThemeUIWarn" }
local CHIP_W = 2 -- glyph + separator space; reserved even when there is no chip

---@type Repo[]?
local repos
--- The repo the colorscheme pane describes.
---@type Repo?
local prev_repo
--- Set when the lists were rebuilt under the panel, forcing the next `sync`
--- to re-render even though the selected item did not change.
local forced = false
--- repo name -> install status, probed once per panel open (and after a job).
---@type table<string, string>?
local statuses

--- Every harvested repo, most-starred first.
---@return Repo[]
function M.repos()
  if not repos then
    repos = vim.tbl_values(data.repos())
    table.sort(repos, function(a, b) return a.stars > b.stars end)
  end
  return repos
end

--- Install status of every repo, keyed by repo name. Probed once and cached:
--- the filesystem is only re-read after a job or on the next panel open.
---@return table<string, string>
function M.statuses()
  if not statuses then
    statuses = {}
    for _, repo in ipairs(M.repos()) do
      statuses[repo.name] = install.status(repo.name)
    end
  end
  return statuses
end

--- Forget install statuses so the next render re-probes. Called after a job
--- and on open.
function M.refresh()
  statuses = nil
end

--- Colorscheme names currently available outside $VIMRUNTIME, deduplicated
--- and sorted. Scanned fresh so installs made in this session show up.
---@return string[]
local function available_theme_names()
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

--- Rows for the Installed view: one row per available non-builtin theme,
--- split into dark/light variants when the dataset knows a "both" theme.
--- Themes the dataset does not carry have no preview highlights.
---@return { name: string, bg: string, hlgs: HighlightGroups? }[]
function M.installed_rows()
  local rows = {}
  for _, name in ipairs(available_theme_names()) do
    local bg = data.bg_type(name)
    if bg == "both" then
      rows[#rows + 1] = { name = name, bg = "dark", hlgs = data.query_hl(name, "dark") }
      rows[#rows + 1] = { name = name, bg = "light", hlgs = data.query_hl(name, "light") }
    elseif bg == "light" or bg == "dark" then
      rows[#rows + 1] = { name = name, bg = bg, hlgs = data.query_hl(name, bg) }
    else
      rows[#rows + 1] = { name = name, bg = "", hlgs = nil }
    end
  end
  return rows
end

--- One selectable row per variant; a "both" colorscheme yields two rows (dark
--- then light), so a repo's row count can exceed its colorscheme count.
---@param repo Repo
---@return { name: string, bg: "light"|"dark", hlgs: HighlightGroups? }[]
function M.cs_rows(repo)
  local colorschemes = vim.tbl_values(repo.colorschemes)
  table.sort(colorschemes, function(a, b) return a.name < b.name end)

  ---@param name string
  ---@param bg "light"|"dark"
  local function row(name, bg)
    -- Look the variant up by name: query_hl also covers the "both" case, where
    -- the row's background picks which stored variant is previewed.
    return { name = name, bg = bg, hlgs = data.query_hl(name, bg) }
  end

  local rows = {}
  for _, colorscheme in ipairs(colorschemes) do
    if colorscheme.bg_type == "both" then
      rows[#rows + 1] = row(colorscheme.name, "dark")
      rows[#rows + 1] = row(colorscheme.name, "light")
    else
      rows[#rows + 1] = row(colorscheme.name, colorscheme.bg_type)
    end
  end
  return rows
end

--- Fresh panel: forget the last rendered item so the colorscheme list is built
--- again. Without this, reopening with the same first repo selected would keep
--- the previous panel's (empty) colorscheme pane.
function M.reset()
  prev_repo = nil
  forced = false
  M.refresh()
end

--- Force the next `sync` to re-render: the lists were rebuilt (a view toggle,
--- a finished job), so the item the colorscheme pane holds is stale even when
--- the selection reads the same.
function M.forget()
  forced = true
end

--- Re-render the colorscheme list only when the selected item changed.
---@param item Repo?
---@return boolean changed
function M.sync(item)
  if not forced and item == prev_repo then return false end
  forced = false
  prev_repo = item
  return true
end

--- Content width the left column needs to show its widest row without clipping.
---@return integer
function M.min_left_width()
  local width = 20
  for _, repo in ipairs(M.repos()) do
    width = math.max(width, 2 + vim.api.nvim_strwidth(repo.name) + 1
      + CHIP_W + 2 + #tostring(repo.stars) + 2)
    for name in pairs(repo.colorschemes) do
      width = math.max(width,
        2 + vim.api.nvim_strwidth(name) + 1 + LABEL_W + 2 + #SWATCH_GROUPS + 1)
    end
  end
  return width
end

--------------------------------------------------------------------- builders
--- "  folke/tokyonight.nvim  ✓   ★ 8213" -- chip and stars right-aligned on
--- the pane edge.
--- Layout: gutter(2) name gap(>=1) chip(2) star(2) digits margin(2).
---@param item Repo
---@param width integer
---@param selected boolean
---@return table[]
function M.build_repo(item, width, selected)
  local stars = tostring(item.stars)
  local right = CHIP_W + 2 + #stars + 2
  local status = M.statuses()[item.name]
  local ln = render.line()
  ln:text(selected and "\u{258C}" or " ", selected and "ThemeUIAccent" or nil)
  ln:text(" ")
  ln:text(render.fit(item.name, width - 2 - right - 1), "ThemeUIName")
  ln:pad(width - right)
  ln:text(CHIP[status] or " ", status and CHIP_HL[status] or nil)
  ln:text(" ")
  ln:text("\u{2605} ", "ThemeUIStar")
  ln:text(stars, "ThemeUIDim")
  ln:text("  ")
  return { ln }
end

--- Empty state of a list, worded for the filter that produced it.
---@param width integer
---@param filter string?
---@return table[]
function M.build_empty(width, filter)
  local text = filter == "installed" and "nothing installed"
    or "nothing to show"
  local ln = render.line()
  ln:text("  " .. text, "ThemeUIDim")
  ln:pad(width)
  return { ln }
end

--- "  tokyonight-moon   dark    ∙∙∙∙∙"
--- Row layout: gutter(2) name gap(>=1) label(5) gap(2) swatches(5) margin(1).
---@param item { name: string, bg: "light"|"dark", hlgs: HighlightGroups? }
---@param width integer
---@param selected boolean
---@return table[]
function M.build_cs(item, width, selected)
  local right = LABEL_W + 2 + #SWATCH_GROUPS + 1
  local ln = render.line()
  ln:text(selected and "\u{258C}" or " ", selected and "ThemeUIAccent" or nil)
  ln:text(" ")
  ln:text(render.fit(item.name, width - 2 - right - 1), "ThemeUIName")
  ln:pad(width - right)
  ln:text(string.format("%-" .. LABEL_W .. "s", item.bg), "ThemeUITag")
  ln:text("  ")
  for i = 1, #SWATCH_GROUPS do
    local attrs = item.hlgs and item.hlgs[SWATCH_GROUPS[i]]
    ln:swatch(attrs and (attrs.fg or attrs.bg) and attrs or nil)
  end
  ln:text(" ")
  return { ln }
end

--- The info card: what the preview shows when no live markdown render is
--- available (no markview, or a render failure). Unlike a README, prose is
--- wrapped here and the pane does not wrap.
--- Layout: icon + name, author/stars, description, then the colorschemes.
---@param item Repo
---@param width integer
---@param height integer
---@return table[]
function M.build_info(item, width, height)
  local out = {}
  ---@param ln table
  local function emit(ln)
    out[#out + 1] = ln:pad(width)
  end

  emit(render.line():text("  ")
    :text(render.fit(REPO_ICON .. "  " .. item.name, width - 2), "ThemeUIBold"))

  local owner = item.name:match("^([^/]+)/") or item.name
  local stars = tostring(item.stars)
  local meta = render.line():text("  ")
  meta:text(USER_ICON .. " ", "ThemeUIDim")
  meta:text(render.fit(owner, math.max(1, width - meta.width - 5 - #stars)),
    "ThemeUIName")
  meta:text("   ")
  meta:text(STAR .. " ", "ThemeUIStar")
  meta:text(stars, "ThemeUIDim")
  emit(meta)
  for _, text in ipairs(render.wrap(item.description or "",
    math.max(1, width - 2))) do
    emit(render.line():text("  "):text(text, "ThemeUIDim"))
  end

  emit(render.line())
  emit(render.line():text("  " .. SECTION .. " colorschemes", "ThemeUIAccent"))

  local colors = vim.tbl_values(item.colorschemes)
  table.sort(colors, function(a, b) return a.name < b.name end)
  for _, color in ipairs(colors) do
    local ln = render.line():text("  ")
    local label = color.bg_type
    if label and label ~= "" then
      ln:text(render.fit(color.name, math.max(1, width - ln.width - 2 - #label)),
        "ThemeUIName")
      ln:text("  ")
      ln:text(label, "ThemeUITag")
    else
      ln:text(render.fit(color.name, math.max(1, width - ln.width)),
        "ThemeUIName")
    end
    emit(ln)
  end
  return out
end

--- The bottom bar, padded to `width`. `ctx.kind` is the focused pane
--- ("repos", "cs" or "preview"); `ctx.status` is the selected repo's install
--- status and `ctx.installed` says whether the colorscheme list's repo is
--- available. On a narrow panel the bar is truncated with an ellipsis rather
--- than clipped mid-word.
---@param width integer
---@param ctx { kind: string, status?: string, installed?: boolean }
---@return table[]
function M.build_hint(width, ctx)
  local segs
  if ctx.kind == "themes" then
    segs = { "/: search", "f: filter", "Enter: apply" }
  elseif ctx.kind == "repos" then
    segs = { "/: search", "f: filter", "s: sort" }
    if ctx.status == "none" then
      segs[#segs + 1] = "i: install"
    elseif ctx.status == "ours" or ctx.status == "shadow" then
      segs[#segs + 1] = "x: remove"
      segs[#segs + 1] = "u: update"
    end
    segs[#segs + 1] = "Enter: view"
  elseif ctx.kind == "cs" then
    segs = { "/: search", "f: filter", "s: sort" }
    if ctx.installed then segs[#segs + 1] = "Enter: switch" end
  else
    segs = {}
  end
  segs[#segs + 1] = "q: quit"

  local text = " " .. table.concat(segs, "  ")
  local ln = render.line()
  ln:text(render.fit(text, width))
  ln:pad(width)
  return { ln }
end

return M
