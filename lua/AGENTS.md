# AGENTS.md — `lua/`

Conventions and invariants for the Lua runtime modules. See
`docs/architecture.md` for the full module map, data flow, and numbered
invariants; this file is the editing checklist.

## Module conventions

- **One responsibility per file.** Each module is a plain table:
  `local M = {}` … `return M`. No classes, no metatables, no event system.
- **No defensive wrappers.** Call functions directly and let them fail loudly,
  except at the two places that are *meant* to be safe: `colorscheme.apply`
  (pcall + notify) and the JSON load in `data.lua`.
- **Lazy `require` at call time for cross-cutting entries.** `init.lua` and
  `plugin/theme.lua` require `theme.ui` / `theme.pool` inside the function body
  so that loading the plugin does not pull in the UI or the dataset.
- **Type annotations, not runtime checks.** The `---@class` schema for the
  dataset lives at the top of `data.lua`; other modules reuse those aliases
  (`Repo`, `Colorscheme`, `HighlightGroups`, `HighlightGroup`) in `---@param`
  comments. Do not create a separate types file.
- **Keep telescope optional.** Only `theme/picker.lua` and
  `telescope/_extensions/theme.lua` may require `telescope.*`, and only at the
  top of those files. Requiring any other module must work without telescope
  installed.

## Invariants to preserve

- **`theme.pool.random_pool()` is a set, then filtered:** the union of every
  resolved `include` spec, minus `exclude`, minus `colorscheme.current()`,
  deduplicated with a `seen` table, then narrowed by `pool.filter(names,
  opts.random.filter)`. Never merge arrays with `vim.tbl_extend("force", …)` —
  integer keys collide and silently drop themes. `pool.lua` uses
  `vim.list_extend` + dedup deliberately.
- **The telescope picker is list-only.** `theme/picker.lua` lists
  `pool.available_themes()` (non-builtin installed themes), one row per
  colorscheme name with dim `data.repo_of(name)` when known. It has no preview;
  `Enter` applies with the current background and calls `slot.remember` on
  success.
- **`slot.resolve(bg)` is `<bg>_override` > remembered > nil,** and each source
  must name a `colors/<name>.{vim,lua}` file before it is applied — an invalid
  override reports an ERROR and returns nil without trying the remembered
  value; a missing remembered theme reports an ERROR and returns nil. Returning
  nil applies nothing; there is no `default` fallback. Both apply surfaces
  (`ui.apply_cs`, the picker) call `slot.remember` only when `cs.apply` returned
  true, so a failed colorscheme is never persisted.
- **Startup is a single `opts.startup` choice.** `noop` does nothing; `time`
  maps through `time.is_day()` to `light`/`dark`; `light`/`dark` pick that slot
  directly; `random` calls the existing `pick_random()`; unknown values warn and
  stop. Overrides replace the value read from a slot and never change the mode.
  Before applying a resolved light/dark startup theme, set `vim.o.background`
  to that mode.
- **`#all` / `#builtin` resolve in `pool.lua`, not `config.lua`.** `config.lua`
  only stores options; the tag names appear there as a comment.
- **Builtin vs installed** is decided by whether the `colors/*` file path is
  under `$VIMRUNTIME`.
- **`data.query_hl(name, background)`** looks up by colorscheme *name* (via the
  `by_name` index) and falls back to the colorscheme's own `bg_type` when the
  requested background is missing. Returning `nil` means the name is not in the
  dataset.
- **`by_name` is first-repo-wins.** `load()` keeps the first colorscheme seen
  for a name; collisions across repos resolve by `pairs` order (arbitrary but
  stable within a session).
- **Previews never apply a colorscheme.** `preview.tint` writes into the
  `theme_preview` namespace and sets it as the target window's highlight
  namespace. `preview.fill` is the only writer of the *sample* buffer; the
  panel's readme view writes its own lines into the same pane buffer and stops
  the lua treesitter highlighter first.
- **`ui/init.lua` is a singleton:** module-level `active` panel. `M.close(p)`
  requires the panel table — it does not fall back to `active`, so `M.close()`
  with no argument is a no-op. `open(mode)` builds `installed` (themes +
  preview) or `github` (repos + cs + preview); `state.panes` holds that mode's
  panes plus `state.hint` and `state.backdrop`. Close only through the buffer
  keymaps or the `WinClosed` autocmd, which pass `p`.
- **`ui/list.lua` must reset `prev_repo` in `reset()` (called from `open()`)**,
  otherwise reopening the panel with the same first repo selected leaves the
  colorscheme list empty. `sync(repo)` gates the re-render on the repo changing.
- **The focus model is explicit per mode.** `<Tab>`/`<S-Tab>` cycle through
  `state.panes` (forward/reverse, wrapping); number keys jump by index; the
  preview is always the last pane and is read mode — focusing it must not
  change the preview's content or title. `M.follow` only re-evaluates the
  preview when the focused pane is a list.
- **The installer owns exactly one tree.** `lua/theme/install.lua` writes only
  `stdpath("data")/site/pack/theme/start/<owner>_<repo>` (repo's `owner/name`
  with `/` replaced by `_`); installs are atomic (clone to
  `<dir>.tmp-<pid>` → verify `colors/` → `fs_rename`), and every failure path
  removes the temp dir. Updates swap the old dir through `<dir>.old-<pid>` and
  restore it on failure, so a failed update keeps the old copy. It must not
  require the UI or telescope.
- **Status precedence is `shadow > ours > elsewhere > none`**. `ours` is keyed
  by `owner_repo`; "provided elsewhere" is a best-effort check for an external
  runtimepath directory named like the repo basename (ignoring our pack dir and
  `$VIMRUNTIME`). The panel detects conflicts, never adjudicates: `elsewhere`
  blocks `i` and hides `x`/`u`, `shadow` is notified once per open, and `x`
  removes our copy only.
- **`<CR>` applies only already-provided themes.** Installed-view rows apply
  directly; a GitHub colorscheme row applies when its repo is
  `ours`/`shadow`/`elsewhere`, while `none` only warns. Install is explicit
  (`i` on the Repos list). Previews still never apply; `<CR>` on a repo row
  only moves focus to the colorscheme list.
- **`"both"` colorschemes produce two rows** (dark + light) in `ui/list.lua`.
- **`ui/render.lua` extmark columns are byte offsets** while padding uses display
  width; the swatch glyph (`∙`, U+2219) is 3 bytes / 1 cell. Keep the two
  coordinate systems separate, and mint swatch groups per render inside the
  pane's namespace (skipping groups with neither fg nor bg).
- **Panel chrome is derived from the active colorscheme** (`ui/chrome.lua`,
  `ThemeUI*` groups). The tinted preview is the only pane that borrows another
  theme's colors, and its `Normal` stays out of `winhighlight` while tinted.
- **The repos preview never reads `repo.readme`.** `ui/readme.lua` fetches the
  README live and hands it to markview.nvim when that optional plugin (plus the
  bundled markdown parsers) is loadable; the info card (`list.build_info`) is
  the fallback for no renderer, no dataset record, a failed fetch or a failed
  render. Clear the markview render (`readme.clear`) whenever the pane content
  is replaced, or its extmarks and `conceallevel=3` survive onto the new text.

## Verifying changes

Run the module smoke test and the panel cycle from `docs/architecture.md`:

```sh
nvim --headless -u NONE -c 'set rtp+=.' -c 'lua
for _, m in ipairs({"theme","theme.config","theme.pool","theme.data",
  "theme.colorscheme","theme.preview","theme.preview_code","theme.ui",
  "theme.ui.render","theme.ui.chrome","theme.ui.list","theme.ui.readme",
  "theme.install"}) do require(m) end
print("modules ok")' -c 'qa!'
```
