# theme.nvim architecture

Maintenance reference for the current architecture. It describes the module
boundaries, the data flow from the offline harvester to the on-screen previews,
the invariants that keep the modules consistent, and how to exercise everything
headlessly.

Read this together with the `AGENTS.md` files in `lua/` and `scripts/`, which
distill the conventions and the pipeline contract for day-to-day editing.

## What the plugin does

theme.nvim applies a colorscheme at startup and lets you browse and preview
themes without leaving your current colorscheme:

- **Startup theme** — `setup()` registers a one-shot `VimEnter` autocmd that
  applies a theme according to `opts.startup` (`noop` / `time` / `light` /
  `dark` / `random`).
- **`:Theme`** — opens the installed-theme picker: a searchable list of themes
  already on `runtimepath`, with a tinted sample preview; `Enter` applies.
- **`:Theme github`** — opens the three-pane GitHub browser: harvested repos
  (by stars), their colorschemes, and a context-following preview.
- **`:Theme random`** — applies a random theme on demand.
- **`:Telescope themes`** — single-list telescope picker over installed (non-builtin) themes; `Enter` applies.

The only hard dependency is Neovim 0.11+. `telescope.nvim` is optional and only
needed for the picker; the panel and startup paths do not touch it.

## Module map

One responsibility per file. Every module is a plain table (`local M = {}` …
`return M`) with no hidden state beyond the caches noted below.

| File | Responsibility |
| --- | --- |
| `lua/theme/init.lua` | Public entry: `setup(opts)` (delegates to config, registers the `VimEnter` startup apply) and `command(args)` (dispatches `:Theme`). |
| `lua/theme/config.lua` | Options only: the `DEFAULTS` tree (`startup`, overrides, `random`, `time`) and the deep-merged `M.opts`. |
| `lua/theme/pool.lua` | Scans `runtimepath` for themes, resolves pool specs (`#all`, `#builtin`, plain names), computes the random pool, filters it by background, and runs the startup decision. |
| `lua/theme/slot.lua` | The persisted light/dark slots: read/write `stdpath("state")/theme.json`, remember an applied theme, resolve a slot (`override` > remembered > nil). |
| `lua/theme/time.lua` | Day or night, from NOAA's solar position (`time.latitude`/`time.longitude`) or a fixed 06:00-18:00 local window. |
| `lua/theme/data.lua` | Lazy-loads `lua/theme/hl.json`, carries the dataset's `---@class` schema annotations, and answers highlight-group queries by colorscheme name. |
| `lua/theme/colorscheme.lua` | `apply(name)` (pcall + notify, never raises) and `current()` (`vim.g.colors_name`). |
| `lua/theme/install.lua` | Install/update/uninstall for theme.nvim's own pack dir: `dir`, `installed`, `status`, and the async clone jobs. |
| `lua/theme/preview.lua` | Shared preview plumbing: `fill(buf)` writes the sample source, `tint(win, hlgs)` paints a window without applying a colorscheme. |
| `lua/theme/preview_code.lua` | Pure data: the sample Lua source shown in every preview. |
| `lua/theme/health.lua` | `:checkhealth theme` checks (version, git/curl, dataset, startup/overrides, state, optional plugins). |
| `lua/theme/picker.lua` | telescope picker over installed non-builtin themes (`pool.available_themes()`): name + dim `owner/repo`, no preview, Enter applies and remembers. |
| `lua/theme/ui/init.lua` | Panel lifecycle: installed/github modes, layout, open/close, search, focus model, keymaps, and preview wiring. |
| `lua/theme/ui/render.lua` | Generic float-pane plumbing: the `Line` builder, painting, hand-drawn selection/segment extmarks, and the per-render swatch groups. |
| `lua/theme/ui/chrome.lua` | Panel chrome: highlight groups (palette mined from the active colorscheme) and the `winhighlight` mapping per pane/focus. |
| `lua/theme/ui/list.lua` | Panel content: installed-theme rows, repo rows, colorscheme rows (one per variant), the info card, and the hint bar. |
| `lua/theme/ui/readme.lua` | Live README preview for the repos pane: optional markview render, 500ms debounce, spinner, `curl` fetch from GitHub raw, stale-response drop, no cache, info-card fallback. |
| `lua/telescope/_extensions/theme.lua` | Registers the `themes` telescope extension. |
| `plugin/theme.lua` | Defines the `:Theme` user command and its completion. |
| `doc/theme.txt` | Hand-written Vim help (`:help theme`); `doc/tags` is generated with `helptags doc`. |
| `tests/run.lua` | Headless assert-based self-checks (`nvim --headless -u NONE -l tests/run.lua`). |
| `scripts/build_hljson.py` | Offline harvester: GitHub search → tarball → headless sampling → `hl.json`. |
| `scripts/sample.lua` | The script run *inside* headless Neovim by the harvester to dump one colorscheme's highlight groups. |

## Data flow

The dataset is built offline and shipped in the repo, so browsing and previewing
colorschemes never touches the network. The one runtime exception is the repos
pane's live README (`ui/readme.lua`), which `curl`s the raw GitHub URL of the
selected repo.

```
scripts/build_hljson.py
  │  GitHub search API (5 keyword queries, stars >= 50, 100/page)
  │  → codeload tarball per repo → temp dir
  │  → for each colors/*.{vim,lua}:
  │       run `nvim --headless -u NONE -c 'set background=<bg>' -l scripts/sample.lua`
  │       (env: CS_DIR, CS_NAME, HLG_KEYS)  ×2, once per forced background
  │       sample.lua: `highlight clear`, apply colorscheme, grab 39 KEY_NAMES,
  │                  follow :hi links, emit JSON on stderr between markers
  │  → strip cterm/ctermfg/ctermbg → classify light/dark by median luma
  ▼
lua/theme/hl.json                         (generated, ~1.2 MB, committed)
  ▼
lua/theme/data.lua  load()  ── lazy, once per session
  │   repos     = decoded document
  │   by_name   = { colorscheme name → Colorscheme }   (first repo wins)
  ▼
┌───────────────────────────────┬────────────────────────────────────┐
│ lua/theme/ui/                 │ lua/theme/picker.lua               │
│  list.lua  repo rows (stars   │ flat list of installed theme names,│
│    desc) + colorscheme rows   │ name + dim owner/repo, Enter applies│
│  render.lua  paint + swatches │                                    │
└───────────────┬───────────────┴────────────────────────────────────┘
                │ row.hlgs
                ▼
          lua/theme/preview.lua  fill(buf) + tint(win, hlgs)
          (window-local highlight namespace; the active
           colorscheme is never changed by a preview)
```

The panel resolves a colorscheme's highlights through `data.query_hl(name,
background)` and the by-name index; it builds its rows with the lookup already
applied, so `row.hlgs` is the resolved table.

## Runtime flows

### Startup decision

```
require("theme").setup(opts)
  config.setup(opts)                     -- deep-merge over defaults
  nvim_create_autocmd("VimEnter", once)
    → pool.startup()
        startup == "noop" → stop
        startup == "random" → pick_random()
            randomseed(...)              -- reseeded per call
            pool = pool.random_pool()    -- include − exclude − current, then filter
            pool == {} → notify WARN and stop
            else cs.apply(pool[math.random(#pool)])
        startup == "time" → mode = time.is_day() and "light" or "dark"
        startup == "light"|"dark" → mode = startup
        unknown startup → notify WARN and stop
        name = slot.resolve(mode)
            <mode>_override (must exist) > remembered slot (must exist) > nil
        name == nil → apply nothing (no `default` fallback)
        else background = mode; cs.apply(name)
```

`:Theme random` reaches the same `pick_random()` without the slot branch, so it
never consults the persisted theme.

### `:Theme` dispatch

`plugin/theme.lua` defines `:Theme` with `nargs="*"` and completion for
`github`/`random`. `init.command(args)`:

| `args` | Action |
| --- | --- |
| `nil` (no argument) | `require("theme.ui").open()` (installed view) |
| `{ "github" }` | `require("theme.ui").open("github")` |
| `{ "random" }` | `require("theme.pool").pick_random()` |
| anything else | `vim.notify(... WARN)` |

### Persisted light/dark slots (`slot.lua`)

Two slots on disk: `stdpath("state")/theme.json` holding
`{ light?: name, dark?: name }`. Both writers pass through `apply`, so a failed
colorscheme is never remembered.

| Writer | When | Slot |
| --- | --- | --- |
| `slot.remember(name, bg)` from `ui.apply_cs` | `<CR>` on a colorscheme row | `row.bg`, i.e. the row's own variant |
| `slot.remember(name)` from the picker | telescope select | the dataset's `bg_type` |
| `slot.remember(name)` with neither | a theme the dataset does not carry | measured: WCAG luminance of the applied `Normal.bg`, `> 0.5` is light |

`"both"` halves both slots. `M.read()` caches the document in memory for the
session after the first load; `M.write` keeps that cache in sync.

`slot.resolve(bg)` is the read side: `opts.<bg>_override` (when it names a
colorscheme on the runtimepath) → the remembered slot (same check) → nil.
`light_override` / `dark_override` replace the slot value without changing the
mode selected by `startup`. An invalid override reports an ERROR and returns
nil without trying the remembered value; a missing remembered theme reports an
ERROR and returns nil. A nil resolve applies nothing — there is no `default`
fallback. The existence check is a `colors/<name>.{vim,lua}` runtime-file glob,
so it sees lazy.nvim's loaded plugins but not `both`-style variants the dataset
invented.

### Managing installed themes (`install.lua`)

theme.nvim owns exactly one tree, its own pack dir
`stdpath("data")/site/pack/theme/start`, and installs there as
`<owner>_<repo>` (the repo's `owner/name` with `/` replaced by `_`). An
install is atomic: `git clone --depth 1` into a sibling
`<dir>.tmp-<pid>`, verify the clone ships a `colors/` directory, `fs_rename`
it into place, then `:packadd` it, which puts the clone on `runtimepath` for the
running editor. Any failure removes the temp dir, so a failed install leaves
nothing behind. Persistence is free — `pack/*/start` is on `runtimepath` at
every start, so no `:packadd` is needed after a restart. Update re-clones the
same way (a shallow pull would miss a deleted or renamed colors file) and swaps
the new clone in only after it verifies: the old dir is renamed to
`<dir>.old-<pid>`, the temp clone takes its place, and the backup is removed;
if either rename fails the old dir is restored and kept. Uninstall removes only
our own directory. `installed()` is the read side: it lists what our pack dir
holds, as `{ name, dir }`, skipping clone temp and update-backup dirs.

`status(repo)` reports how a repo is currently provided, in the precedence
`shadow` > `ours` > `elsewhere` > `none`: `ours` (our `owner_repo` dir exists),
`shadow` (ours *and* an external runtimepath entry provides the repo),
`elsewhere` (only the user's config provides it), `none`. External detection is
best-effort: it looks for a non-manager runtimepath entry whose basename equals
the repo basename and that ships `colors/`; external themes are the user's own
responsibility, so custom plugin-manager directory names may not be detected.
The check ignores paths under our pack dir and under `$VIMRUNTIME`. This is
**detection, not adjudication**: a `shadow` theme is surfaced once per panel
open and otherwise left alone; the panel refuses to install over `elsewhere`,
and uninstalling our copy never touches the user's own.

### Floating panel (`ui/`)

`open(mode)` builds one of two layouts over a full-screen backdrop (winblend 60)
and a bottom hint bar, both inside an 80% x 80% centered panel:

- `installed` (default): `[1] Themes` and `[2] Preview`.
- `github`: `[1] Repos`, `[2] Colorschemes`, `[3] Preview`.

Geometry comes from `init.layout(min_left_w, mode)`. The left column is 40% of
the panel (it may shrink up to 10 columns below its widest row, truncating names
with an ellipsis); the preview is a bordered pane on the right. Each bordered
title carries its pane number.

Focus model:

- `<Tab>`/`<S-Tab>` cycle through the current mode's panes (wrapping); `1`/`2`
  (installed) or `1`/`2`/`3` (github) jump straight to a pane. Focusing the
  preview is **read mode**: it leaves the preview content untouched; `j`/`k`
  scroll it.
- `j`/`k` (and arrows) move the focused list's hand-drawn selection, or scroll
  the preview when focused.
- `f` cycles the focused list's background filter; `s` sorts the GitHub lists.
- `/` on any list opens `vim.ui.input` and filters that list by a
  case-insensitive name substring; empty input clears it; cancelling leaves the
  current query unchanged.
- `<Esc>`/`q` close. A `WinEnter` autocmd keeps focus/preview in sync when focus
  arrives from elsewhere; a `WinClosed` autocmd tears the panel down if any of
  its windows is closed.
- The focused pane's border and title use the accent groups; the others use the
  dim pair.

Installed view:

- Rows come from `list.installed_rows()`: non-builtin colorschemes currently
  under `runtimepath` (`colors/*.vim|lua` outside `$VIMRUNTIME`), deduplicated
  and sorted. A dataset `both` theme splits into dark/light rows; a theme the
  dataset does not carry is one row without swatches.
- `f` filters `all` / `light` / `dark`. `Enter` applies the selected row: sets
  `vim.o.background` when the row has a variant, applies, and remembers it in
  the slot. Previews tint the sample code with the row's `hlgs`.
- There is no current-theme marker and no remembered/saved toast.

GitHub browser:

- Repos list: harvested GitHub repos (stars descending by default). `f` cycles
  `all` / `installed` (status not `none`); `s` cycles `stars` / `name` /
  `owner`; `/` filters by repo name. `<CR>` moves focus to the Colorschemes
  list; it installs and applies nothing. `i` installs the repo; `x`/`u` remove
  or update only `ours`/`shadow` rows.
- Colorschemes list: the selected repo's colorschemes, one row per variant
  (`both` yields dark + light); `f` filters `all` / `light` / `dark`; `s` sorts
  by name; `/` filters by colorscheme name. `<CR>` applies only when the repo
  status is `ours`/`shadow`/`elsewhere`; a `none` repo only warns and requires
  an explicit `i` on the Repos list.
- Each job runs async; further `i`/`x`/`u` for the same repo are ignored until
  it finishes, and rows re-render with fresh status chips when it does. `u`
  needs the repo URL from the dataset; an unplaceable theme says so. A repos
  filter change and every finished job call `list.forget()` to
  force the colorscheme pane to rebuild, and a finished job also calls
  `list.refresh()` (fresh statuses) and drops the preview cache key.
- Repo rows carry install chips before the stars: `✓` (ours, accent), `≡`
  (elsewhere, dim), `⚠` (shadow, warn), blank for `none`. `x`/`u` are only
  offered for `ours`/`shadow`; `elsewhere` hides them. Statuses are probed once
  per open (`list.statuses()`) and after each job.
- Selecting a Repos row previews its live README: dataset `description` +
  spinner immediately, 500ms debounce, then parallel requests for `README.md` /
  `README.rst` / `README` / `readme.md` from raw GitHub (first success wins,
  rest killed); markview renders it when available, otherwise (and while
  loading) the pane shows the info card. Nothing is cached; leaving the row or
  closing bumps a generation counter and kills outstanding requests. A failed
  fetch/render shows the info card (`list.build_info`). The dataset `readme`
  field is never displayed.
- Selecting a Colorschemes row shows the sample source tinted with the row's
  `hlgs` through `preview.tint` (window-local namespace; `normal` unmapped while
  tinted). Moving in the repo list re-renders the colorscheme list through
  `list.sync()` (the `prev_repo` guard; `list.reset()` on open).

Chrome groups (`ThemeUI*`) are (re)defined on each open from the user's active
colorscheme (`Normal`, `Title`, `LineNr`, `CursorLine`, `StatusLine`, `Pmenu`,
`NonText`), so the panel blends into the current editor; the preview is the only
surface that borrows another theme's colors. `ThemeUIBold` (pane foreground +
bold) is used by the info card's title line.

## Invariants and gotchas

These are the rules that are easy to violate when editing. Break one and the
plugin usually still runs but silently misbehaves.

1. **`lua/theme/hl.json` is generated — never hand-edit it.** Rebuild with
   `python3 scripts/build_hljson.py` (writes `lua/theme/hl.json` by default; an
   optional path argument overrides the destination). The header comment in
   `scripts/build_hljson.py` and the `---@class` block in `lua/theme/data.lua`
   are the authoritative schema documentation; keep both in sync with any
   schema change.
2. **The random pool is a set, then filtered.** `pool.random_pool()` is the
   union of every resolved include spec, minus `exclude`, minus the *current*
   colorscheme, deduplicated with a `seen` table, and finally narrowed by
   `pool.filter(pool, opts.random.filter)`. Duplicate specs must not inflate a
   theme's probability of being picked. (The old implementation used
   `vim.tbl_extend("force", …)`, which collided on integer keys and silently
   dropped themes; `pool.lua` uses `vim.list_extend` + dedup instead.)
3. **`data.lua`'s by-name index is first-writer-wins.** `load()` does
   `by_name[name] = by_name[name] or colorscheme` while iterating
   `pairs(repos)`. When two repos ship a colorscheme with the same name, the
   winner depends on Lua's hash iteration order — arbitrary but stable for the
   duration of a session. Every colorscheme surface (panel rows and previews,
   picker labels) is name-keyed through the by-name index, so a collision picks
   one repo's colors and ignores the other.
4. **The panel's apply paths are `<CR>` on an Installed-view row and `<CR>` on
   a Colorschemes row when its repo is already provided.** Previews never apply
   anything (invariant 8). In the GitHub browser, status `none` only warns:
   installing requires an explicit `i` on the Repos list. `<CR>` on a repo row
   only moves focus to the colorscheme list.
5. **`"both"` colorschemes render as two rows** in the panel (dark + light), so
   a repo's row count can exceed its colorscheme count.
6. **Dataset `hlgs` are vim highlight attrs with the cterm fields stripped**
   (`cterm`, `ctermfg`, `ctermbg`). They were sampled by a headless Neovim, and
   each sample's light/dark classification comes from a median-luma heuristic
   over its `bg` values (falling back to `fg`, then to dark). A colorscheme is
   sampled twice — once per forced `background` — and each sample is stored
   under *its own* detected background, so a scheme that reads dark under both
   runs ends up with only `hlgs.dark`; `bg_type` is derived from which keys
   exist (`"both"` iff both do).
7. **`query_hl(name, background)` falls back to the colorscheme's own
   background.** If the requested `background` key is absent it returns
   `colorscheme.hlgs[colorscheme.bg_type]`, and `nil` only when the name is not
   in the dataset.
8. **Previews never apply a colorscheme.** `preview.tint` writes into the
   dedicated `theme_preview` namespace and calls `nvim_win_set_hl_ns` on the
   target window only. Nothing in the preview path touches `vim.cmd.colorscheme`.
   `preview.fill` is the only writer of the *sample* buffer; the panel's readme
   view writes its own lines into the same pane buffer (stopping the lua
   treesitter highlighter and clearing any markview render first, or the old
   extmarks and `conceallevel=3` would survive onto the new content).
9. **The telescope picker is a single list, not a panel clone.** It lists
   `pool.available_themes()` (non-builtin names, fresh scan), one row per
   colorscheme name; the dim trailing `owner/repo` comes from `data.repo_of()`
   and is omitted when unknown. It has no previewer; `Enter` applies the
   selected name with the current `background` and remembers it.
10. **`pool.lua` splits builtin from installed by path prefix**, comparing each
    `colors/*` file against `$VIMRUNTIME`: files under that directory are
    builtin, everything else is installed. `#builtin` and `#all` depend on this.
11. **`ui/list.lua` resets `prev_repo` in `reset()`, called from `open()`.** The
    `sync(repo)` guard re-renders the colorscheme list only when the selected
    repo changed; without the reset, reopening the panel with the same first
    repo selected made `sync()` return early and left the colorscheme list
    empty.
12. **The panel is a singleton.** `ui/init.lua` keeps a module-level `active`
    panel; `open()` focuses the existing panel if one is valid. `M.close(p)`
    takes the panel table and returns immediately for a `nil` argument — it does
    **not** fall back to `active`, so `require("theme.ui").close()` with no
    argument is a no-op. The close paths that work are the buffer keymaps and
    the `WinClosed` autocmd, both of which capture the panel object. The panel
    state holds the current mode's panes in `state.panes` (2 installed, 3
    github), plus `state.hint` and `state.backdrop`; `open()` closes a panel of
    the other mode first. The only timer (besides the title flash) is the
    README loader's debounce/spinner, owned and cancelled by `ui/readme.lua`.
13. **Swatch columns in `ui/render.lua` are byte offsets**, and the glyph
    (`∙`, U+2219) is 3 bytes wide but 1 cell wide. Extmark columns must stay
    byte-based while padding stays display-width-based; mixing the two misaligns
    the swatches.
14. **The focus model is explicit and follows the current mode's panes.**
    `<Tab>`/`<S-Tab>` cycle through `state.panes`, wrapping; number keys
    `1..N` jump to that pane (installed has 2 panes, github has 3). Focusing
    the preview (always the last pane) is *read mode*: `M.follow` only
    re-evaluates the preview when the focused pane is a list, so focusing the
    preview must not change its content or title.
15. **Swatch groups are minted per render, inside the pane's namespace**, with
    the dataset's stored fg/bg; a group with neither is skipped. The window is
    pointed at that namespace (`nvim_win_set_hl_ns`) after the render, so the
    chips resolve to the dataset's colors and never to a stale global group.
16. **The chrome palette comes from the active colorscheme.** `ui/chrome.lua`
    mines `Normal`/`Title`/`LineNr`/`CursorLine`/`StatusLine`/`Pmenu`/`NonText`
    on every open and defines the `ThemeUI*` groups globally. The preview pane
    is the only surface that borrows another theme's colors (through
    `preview.tint`), and its `Normal` is deliberately left out of its
    `winhighlight` while tinted so the previewed theme's `Normal` shows.
17. **The repos preview never shows `repo.readme`; the field stays in the
    schema.** The harvester still stores a repo's README text (capped at 8000
    chars) in `repo.readme`, and datasets built before the field existed omit
    it, but no UI path reads it any more. A live README is rendered by
    markview when available; every other case (no markview, no dataset record,
    fetch failure, render failure) shows the info card built from the dataset
    record or the local clone.
18. **The installer writes to its own pack dir and nothing else.**
    `install.dir(repo)` is `stdpath("data")/site/pack/theme/start/<owner>_<repo>`;
    `install.uninstall` removes only that directory, and no code path ever
    writes to a path the user's own config owns.
19. **Installs and updates are atomic and self-cleaning.** Clone into
    `<dir>.tmp-<pid>`, verify `colors/`, then `fs_rename` into place; an update
    swaps an existing dir through `<dir>.old-<pid>` and restores it if the swap
    fails, so a failed update keeps the old copy. Every failure path removes
    the temp dir. The clone is async (`vim.system`); the callback runs in a
    fast event context and does its `vim.*` work after `vim.schedule`.
20. **`status` precedence is `shadow` > `ours` > `elsewhere` > `none`**, and
    "provided elsewhere" is a best-effort check for a runtimepath directory
    whose basename equals the repo basename (ignoring our pack dir and
    `$VIMRUNTIME`). External themes are the user's responsibility; custom
    plugin-manager directory names may not be detected. The panel only ever
    detects a conflict: `elsewhere` blocks `i` and hides `x`/`u`, `shadow` is
    notified once per open, and `x` removes our copy only.
21. **`<CR>` on a colorscheme row applies only an already-provided theme**
    (`ours`/`shadow`/`elsewhere`); a `none` repo warns and installs nothing.
    `<CR>` on a repo row only focuses the colorscheme list. The Installed view
    applies its selected row directly.
22. **The lists are filter + sort + search views.** Installed view uses
    `state.filter_cs` (`"all"`/`"light"`/`"dark"`, by `row.bg`) and
    `state.queries.themes`. The GitHub repos pane uses `state.filter`
    (`"all"`/`"installed"`), `state.sort_repo` (`"stars"`/`"name"`/`"owner"`),
    and `state.queries.repos`. The colorscheme pane uses the same
    `state.filter_cs`, name sort, and `state.queries.cs`. `/` edits the focused
    pane's query through `vim.ui.input` (empty clears; cancel leaves it). Any
    trigger that changes the rows drops the preview's cache key.
23. **The Installed view lists colorscheme names, not repos.**
    `list.installed_rows()` scans `colors/*.vim|lua` outside `$VIMRUNTIME`
    fresh (deduped, sorted), splits dataset `both` themes into dark/light rows,
    and leaves unknown themes as one row without swatches. It is independent
    of the GitHub catalog and its install statuses.
24. **`list.forget()` is how the colorscheme pane is forced to re-render.**
    `sync()` normally skips when the selected item is unchanged (the
    `prev_repo` guard); `forget()` sets a one-shot `forced` flag that makes the
    next `sync()` rebuild anyway. A repos filter change and every finished job
    call it, and `refresh()` (cached statuses) must be cleared by anything that
    changes the filesystem.
25. **Startup is a single `opts.startup` decision.** `noop` does nothing;
    `time` maps to `light`/`dark` via `time.is_day()`; `light`/`dark` select
    that slot directly; `random` runs the existing random pick; unknown values
    warn and stop. `slot.resolve(bg)` is `override > remembered > nil` and an
    empty or invalid slot applies nothing — never `default` or the other slot.
    `light_override`/`dark_override` change only the value read from a slot, not
    the mode `startup` selects. Before applying a resolved startup theme,
    `vim.o.background` is set to that mode so `both`-variant themes render the
    slot's half.

## Headless testing

The plugin targets Neovim 0.11+ (it uses `vim.uv`, `vim.fs`,
`vim.api.nvim_get_hl`, `nvim_win_set_hl_ns`, and `-l`). Everything below was run
against `NVIM v0.11.3`.

Two invocation shapes:

```sh
# Run Lua with the plugin on the runtimepath. -u NONE skips user config,
# so plugins are not sourced automatically; add the repo root to rtp.
nvim --headless -u NONE -c 'set rtp+=.' -c 'lua <code>' -c 'qa!'

# Source plugin/theme.lua too when you need the :Theme command.
nvim --headless -u NONE -c 'set rtp+=.' -c 'runtime plugin/theme.lua' \
     -c 'Theme random' -c 'lua print(vim.g.colors_name)' -c 'qa!'

# Run the repository self-checks (isolated temp state/data).
nvim --headless -u NONE -l tests/run.lua

# Run a standalone Lua test file (this is how the build pipeline runs sample.lua).
nvim --headless -u NONE -l path/to/script.lua
```

Useful checks (run from the repo root, so `set rtp+=.` resolves). The canonical
suite is `tests/run.lua`; the manual checks below remain useful while iterating:

```sh
# Load every runtime module except the telescope picker (telescope is optional).
nvim --headless -u NONE -c 'set rtp+=.' -c 'lua
for _, m in ipairs({
  "theme","theme.config","theme.pool","theme.data","theme.colorscheme",
  "theme.preview","theme.preview_code","theme.ui","theme.ui.render",
  "theme.ui.chrome","theme.ui.list","theme.ui.readme","theme.install",
  "theme.slot","theme.time","theme.health",
}) do require(m) end
print("modules ok")' -c 'qa!'

# Theme discovery and the default pool.
nvim --headless -u NONE -c 'set rtp+=.' -c 'lua
local p = require("theme.pool")
print("builtin", #p.builtin_themes())
print("pool #all", #p.random_pool())' -c 'qa!'

# Background filter ("time" follows the sun; run it with filter "none" for the
# unfiltered pool).
nvim --headless -u NONE -c 'set rtp+=.' -c 'lua
local p = require("theme.pool")
local names = { "PaperColor", "carbonfox", "tokyonight-day" }
for _, f in ipairs({ "none", "lightonly", "darkonly", "time" }) do
  print(f, table.concat(p.filter(names, f), ","))
end' -c 'qa!'

# Slot resolution: override > remembered > nil, with state kept off the real one.
XDG_STATE_HOME=$PWD/.cache nvim --headless -u NONE -c 'set rtp+=.' -c 'lua
local s = require("theme.slot")
print("empty", s.resolve("light"))                -- nil
vim.cmd.colorscheme("morning"); s.remember("morning")
print("remembered", s.resolve("light"))           -- morning
require("theme.config").setup({ light_override = "blue" })
print("override wins", s.resolve("light"))        -- blue
require("theme.config").setup({ light_override = "missing" })
print("bad override", s.resolve("light"))         -- nil' -c 'qa!'

# Startup modes: noop leaves the current theme alone; light applies the light slot.
XDG_STATE_HOME=$PWD/.cache nvim --headless -u NONE -c 'set rtp+=.' -c 'lua
local p = require("theme.pool")
local s = require("theme.slot")
local cfg = require("theme.config")
vim.cmd.colorscheme("blue")
cfg.setup({ startup = "noop" }); p.startup()
print("noop", vim.g.colors_name)                 -- blue
s.remember("morning", "light")
vim.o.background = "dark"
cfg.setup({ startup = "light" }); p.startup()
print("light", vim.g.colors_name, vim.o.background) -- morning light' -c 'qa!'

# Day/night from the sun: Beijing 2026-03-20 07:00 CST is day, 19:00 is night.
nvim --headless -u NONE -c 'set rtp+=.' -c 'lua
local cfg = require("theme.config")
local t = require("theme.time")
cfg.setup({ time = { latitude = 39.9042, longitude = 116.4074 } })
local function at(h) return { year=2026, month=3, day=20, hour=(h-8)%24, min=0, yday=79 } end
print("07:00 CST", t.is_day(at(7)), "19:00 CST", t.is_day(at(19)))' -c 'qa!'

# Dataset loads and is queryable by colorscheme name.
nvim --headless -u NONE -c 'set rtp+=.' -c 'lua
local d = require("theme.data")
local n = 0; for _ in pairs(d.repos()) do n = n + 1 end
print("repos", n)
print("deeper-night/dark", d.query_hl("deeper-night", "dark") and "ok" or "nil")' -c 'qa!'

# Safe apply and the panel open/close cycle for both modes.
nvim --headless -u NONE -c 'set rtp+=.' -c 'lua
print("apply blue", require("theme.colorscheme").apply("blue"))
local ui = require("theme.ui")
local st = ui.open(); print("installed panes", #st.panes, "windows", #vim.api.nvim_list_wins())
ui.close(st)
local gh = ui.open("github"); print("github panes", #gh.panes, "windows", #vim.api.nvim_list_wins())
vim.api.nvim_win_close(vim.api.nvim_get_current_win(), true)       -- WinClosed -> close
print("windows after close", #vim.api.nvim_list_wins())' -c 'qa!'
```

Expected results on a clean machine: `builtin` is 27, `repos` is 169,
`deeper-night` queries return `ok`, installed opens 2 panes (5 windows
including base/backdrop/hint), github 3 panes (6 windows), closing returns to 1.
`picker.lua`
requires `telescope.nvim` at the top of the file, so it can only be loaded when
telescope is on the runtimepath. It lists `pool.available_themes()` (excluding
builtins) and shows `data.repo_of(name)` dimmed when known; no previewer.

To validate the dataset independently of Neovim:

```sh
python3 -c "import json; d=json.load(open('lua/theme/hl.json')); \
print('repos', len(d)); \
r=next(iter(d.values())); print('repo fields', sorted(r)); \
print('cs fields', sorted(next(iter(r['colorschemes'].values()))))"
```
