-- Headless self-checks: nvim --headless -u NONE -l tests/run.lua
local script = debug.getinfo(1, "S").source:sub(2)
local root = vim.fs.dirname(vim.fs.dirname(vim.fn.fnamemodify(script, ":p")))
vim.opt.rtp:prepend(root)

local tmp = vim.fn.tempname()
local rt = vim.fs.joinpath(tmp, "rt")
local colors = vim.fs.joinpath(rt, "colors")
vim.fn.mkdir(colors, "p")
vim.env.XDG_STATE_HOME = vim.fs.joinpath(tmp, "state")
vim.env.XDG_DATA_HOME = vim.fs.joinpath(tmp, "data")
vim.env.XDG_CONFIG_HOME = vim.fs.joinpath(tmp, "config")
vim.fn.mkdir(vim.fn.stdpath("state"), "p")
vim.opt.rtp:append(rt)

local function write_color(name)
  local file = vim.fs.joinpath(colors, name .. ".vim")
  vim.fn.writefile({ "hi clear", "let g:colors_name = \"" .. name .. "\"" }, file)
end
write_color("test-idle")
write_color("test-light")
write_color("test-dark")

local cfg = require("theme.config")
local pool = require("theme.pool")
local slot = require("theme.slot")
local time = require("theme.time")
local data = require("theme.data")
local cs = require("theme.colorscheme")
local install = require("theme.install")
local ui = require("theme.ui")
local health = require("theme.health")

local function set_theme(name, bg)
  vim.o.background = bg or "dark"
  vim.cmd.colorscheme(name)
end

local function assert_eq(actual, expected, label)
  assert(actual == expected,
    ("%s: expected %s, got %s"):format(label, vim.inspect(expected), vim.inspect(actual)))
end

local function run_async(fn)
  local done, ok, err = false, nil, nil
  fn(function(o, e)
    done, ok, err = true, o, e
  end)
  assert(vim.wait(5000, function() return done end, 10), "async timeout")
  return ok, err
end

local function main()
  -- healthcheck module is present and runs without raising.
  assert(type(health.check) == "function")
  assert(pcall(health.check), "health.check raised")

  -- Startup: empty slot does nothing; remembered slot applies with its mode.
  set_theme("test-idle", "dark")
  cfg.setup({ startup = "time" })
  time.is_day = function() return true end
  pool.startup()
  assert_eq(vim.g.colors_name, "test-idle", "empty slot applies nothing")
  assert_eq(vim.o.background, "dark", "empty slot keeps background")

  slot.remember("test-light", "light")
  slot.remember("test-dark", "dark")

  set_theme("test-idle", "dark")
  cfg.setup({ startup = "time" })
  time.is_day = function() return true end
  pool.startup()
  assert_eq(vim.g.colors_name, "test-light", "time/day picks light slot")
  assert_eq(vim.o.background, "light", "time/day sets background")

  set_theme("test-idle", "light")
  time.is_day = function() return false end
  pool.startup()
  assert_eq(vim.g.colors_name, "test-dark", "time/night picks dark slot")
  assert_eq(vim.o.background, "dark", "time/night sets background")

  set_theme("test-idle", "dark")
  time.is_day = function() return false end
  cfg.setup({ startup = "light" })
  pool.startup()
  assert_eq(vim.g.colors_name, "test-light", "light mode ignores clock")

  set_theme("test-idle", "light")
  time.is_day = function() return true end
  cfg.setup({ startup = "dark" })
  pool.startup()
  assert_eq(vim.g.colors_name, "test-dark", "dark mode ignores clock")

  set_theme("test-idle", "dark")
  time.is_day = function() return false end
  cfg.setup({ startup = "time", light_override = "test-light" })
  pool.startup()
  assert_eq(vim.g.colors_name, "test-dark", "override does not change mode")

  set_theme("test-idle", "light")
  time.is_day = function() return true end
  pool.startup()
  assert_eq(vim.g.colors_name, "test-light", "light_override applies in light mode")
  assert_eq(vim.o.background, "light", "override keeps selected mode")

  set_theme("test-idle", "dark")
  cfg.setup({ startup = "light", light_override = "does-not-exist" })
  pool.startup()
  assert_eq(vim.g.colors_name, "test-idle", "bad override does not fall back")
  assert_eq(vim.o.background, "dark", "bad override does not change background")

  slot.read().dark = nil
  set_theme("test-idle", "light")
  cfg.setup({ startup = "dark" })
  pool.startup()
  assert_eq(vim.g.colors_name, "test-idle", "missing slot does not fall back")

  slot.remember("highlite", "dark")
  assert_eq(slot.read().light, "highlite", "both fills light slot")
  assert_eq(slot.read().dark, "highlite", "both fills dark slot")

  local s = slot.read()
  s.light, s.dark = nil, nil
  vim.cmd.colorscheme("test-idle")
  assert_eq(slot.read().light, nil, "manual colorscheme not remembered")
  assert_eq(slot.read().dark, nil, "manual colorscheme not remembered (dark)")

  -- Random pool is a set and applies exclude.
  cfg.setup({
    random = {
      pool = { include = { "blue", "blue", "morning" }, exclude = { "blue" } },
      filter = "none",
    },
  })
  local names = pool.random_pool()
  assert_eq(#names, 1, "random pool dedupes and excludes")
  assert_eq(names[1], "morning", "random pool entry")

  -- Installed theme names exclude builtins and include temp rtp themes.
  local available = pool.available_themes()
  local seen = {}
  for _, name in ipairs(available) do seen[name] = true end
  assert(seen["test-light"] and seen["test-dark"], "available themes include installed")
  assert(not seen["blue"] and not seen["morning"], "available themes exclude builtins")
  assert_eq(data.repo_of("tokyonight-night"), "folke/tokyonight.nvim", "repo_of known")
  assert_eq(data.repo_of("test-light"), nil, "repo_of unknown")

  -- Panel modes.
  local st = ui.open()
  assert_eq(st.mode, "installed", "default panel mode")
  assert_eq(#st.panes, 2, "installed panes")
  ui.close(st)
  local gh = ui.open("github")
  assert_eq(gh.mode, "github", "github panel mode")
  assert_eq(#gh.panes, 3, "github panes")
  ui.close(gh)

  -- Update keeps the old copy when cloning fails, and replaces it on success.
  local repoa = vim.fs.joinpath(tmp, "repoa")
  local repob = vim.fs.joinpath(tmp, "repob")
  vim.fn.mkdir(vim.fs.joinpath(repoa, "colors"), "p")
  vim.fn.mkdir(vim.fs.joinpath(repob, "colors"), "p")
  vim.fn.writefile({ "hi clear", "let g:colors_name = \"old\"" },
    vim.fs.joinpath(repoa, "colors", "old.vim"))
  vim.fn.writefile({ "hi clear", "let g:colors_name = \"new\"" },
    vim.fs.joinpath(repob, "colors", "new.vim"))
  for _, dir in ipairs({ repoa, repob }) do
    vim.fn.system({ "git", "-C", dir, "init", "-q" })
    assert(vim.v.shell_error == 0, "git init failed")
    vim.fn.system({ "git", "-C", dir, "add", "." })
    assert(vim.v.shell_error == 0, "git add failed")
    vim.fn.system({ "git", "-C", dir, "-c", "user.email=t@t",
      "-c", "user.name=t", "commit", "-qm", "init" })
    assert(vim.v.shell_error == 0, "git commit failed")
  end
  local dir = install.dir("owner/name")
  assert_eq(vim.fs.basename(dir), "owner_name", "owner_repo dir")
  local ok, err = run_async(function(cb)
    install.install("owner/name", cb, { url = function() return "file://" .. repoa end })
  end)
  assert(ok, "install failed: " .. tostring(err))
  assert(vim.uv.fs_stat(vim.fs.joinpath(dir, "colors", "old.vim")), "installed old")

  local ok2 = run_async(function(cb)
    install.update("owner/name", cb,
      { url = function() return "file://" .. vim.fs.joinpath(tmp, "missing") end })
  end)
  assert(not ok2, "bad update should fail")
  assert(vim.uv.fs_stat(vim.fs.joinpath(dir, "colors", "old.vim")),
    "failed update keeps old theme")

  local ok3, err3 = run_async(function(cb)
    install.update("owner/name", cb, { url = function() return "file://" .. repob end })
  end)
  assert(ok3, "update failed: " .. tostring(err3))
  assert(vim.uv.fs_stat(vim.fs.joinpath(dir, "colors", "new.vim")), "updated new theme")
  assert(not vim.uv.fs_stat(vim.fs.joinpath(dir, "colors", "old.vim")),
    "updated removes old theme")
  local installed = install.installed()
  assert_eq(#installed, 1, "installed skips temp/backup dirs")
  assert_eq(installed[1].name, "owner_name", "installed name")
end

local ok, err = pcall(main)
vim.fs.rm(tmp, { recursive = true, force = true })
if not ok then
  io.stderr:write("theme.nvim tests failed: " .. tostring(err) .. "\n")
  vim.cmd("cquit 1")
end
print("theme.nvim tests ok")
