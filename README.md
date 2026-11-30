# Theme.nvim

> ✨ A powerful and comprehensive theme manager for Neovim

<img src="./docs/images/screenshots.png" width="100%" />

## Features

- 🗃️ Browse, preview, install, switch between themes from GitHub, without leaving neovim
- 📄 Repo READMEs rendered inside the panel
- 🎲 Random theme with customizable options
- 🌗 Remembers the last light and dark theme, switches by time of day

## Installation

### Lazy.nvim

```lua
return {
  "huoxj/theme.nvim",
  lazy = false,
  dependencies = {
    "OXY2DEV/markview.nvim", -- optional README renderer
  },
}
```

## Requirements

- Neovim >= 0.11
- git
- curl
- markview.nvim (optional, for README rendering)
- telescope.nvim (optional, for theme picker)

Markview.nvim is used to render the README of the theme repo in the preview pane. If it is not installed, a simple info card will be shown instead.

## Usage

### Commands

| Command | Description |
| --- | --- |
| `:Theme` | Open the theme panel: browse repos and preview colorschemes live. |
| `:Theme random` | Apply a random theme from the random pool. |
| `:Telescope themes` | Pick from every theme on `runtimepath` (requires telescope.nvim). |

### The panel

`:Theme` opens three panes: `[1] Repos`, `[2] Colorschemes` and `[3] Preview`.

`Tab` / `S-Tab` cycle through them, `1` / `2` / `3` jump straight to one, and
`q` (or `<Esc>`) closes the panel. The bottom bar only lists the keys that work in the pane you are in.

Each Repos row carries an install chip: `✓` installed by theme.nvim, `≡`
provided by your own config, `⚠` both.

Repos list:

| Key | Action |
| --- | --- |
| `j` / `k` | Move the selection; the colorscheme list and the preview follow. |
| `Enter` | Go to the colorscheme list. |
| `i` | Install the repo (shallow clone, then `:packadd`). |
| `x` | Uninstall it — removes theme.nvim's own copy only. |
| `u` | Update it (re-clone from scratch). |
| `f` | Filter: all → installed → managed. |
| `s` | Sort: stars → name → owner. |

Colorscheme list:

| Key | Action |
| --- | --- |
| `Enter` | Switch to the selected colorscheme; if its repo is not installed yet, install it first. |
| `f` | Filter: all → light → dark. |
| `s` | Sort by name. |

The filter chooses the rows: `all` is the whole catalogue, `installed` keeps the
themes already provided (by theme.nvim or your own config), and `managed` shows
only what theme.nvim's own pack dir holds. The sort orders whatever the filter
left — `stars` descending, `name` and `owner` ascending. The two are
independent.

The Preview follows the focused list. On the Repos list it is the repo's
README, rendered with markview.nvim when it is installed; otherwise (and while
the README is still loading) it is an info card with the repo's name, author,
stars, description and colorschemes. On the Colorscheme list it is the sample
code tinted with the selected colorscheme.

### Installed themes

theme.nvim manages the themes it installs itself, in its own namespace:
`stdpath("data")/site/pack/theme/start`. A successful install is `:packadd`-ed
right away, so the theme is usable in the current session and lands in the
random pool from the next start on — narrow the pool with `random.pool.exclude`
if you want to.

`x` only ever deletes theme.nvim's own copy: on a row that is not ours (a theme
your config provides, or nothing at all) it refuses and leaves the filesystem
alone. That is also how a shadowed theme is resolved — removing our copy hands
it back to your own management.

The panel never installs over a theme your config already provides. Your config
is never touched, moved, or written to.

### Startup theme

On startup theme.nvim applies one colorscheme, in this order of precedence:

1. **Random** — `random.enable = true` applies a random theme from the pool
   (below). It wins over everything else.
2. **The light/dark slot for the time of day** — when `time.enable` is on (the
   default), a daytime start applies the last light theme and a night start the
   last dark one. With `time.enable = false` the light slot is always used.
3. **`default`** — the fallback when a slot resolves to nothing.

#### The persisted slots

Applying a colorscheme in the panel (or the telescope picker) remembers it in
the slot its background belongs to, on disk in `stdpath("state")/theme.json`.
A `both` colorscheme fills both slots. A theme the dataset does not carry is
classified by measuring the `Normal` background of the applied colorscheme.

`opts.light` / `opts.dark` override the remembered value unconditionally. The
field is a bare colorscheme name; if it does not name a colorscheme on the
runtimepath, theme.nvim reports an error and falls through to the next source.

```lua
opts = {
  light = "tokyonight-day",   -- overrides the remembered light theme
  dark = "tokyonight-night",  -- same for dark
}
```

Resolution order per slot: `opts.<slot>` → the remembered theme → `default`.

#### Day/night switching

`time.enable` (default `true`) switches which slot startup uses. Give
coordinates to follow the sun; without them the day is a fixed 06:00-18:00
local window.

```lua
opts = {
  time = {
    enable = true,
    latitude = 39.9042,    -- omit both to use the fixed window
    longitude = 116.4074,
  },
}
```

Only startup is decided — theme.nvim never re-applies a theme mid-session
because time passed.

### Random themes

Disabled by default. `random.enable` outranks the persisted slots entirely.

Random pool = `include` - `exclude` - the current theme, deduplicated. Both
sides take theme names or predefined tags starting with `#`. The defaults are
`include = { "#all" }` and `exclude = {}`.

`random.filter` narrows the pool down to one background:

| Filter | Pool |
| --- | --- |
| `"time"` (default) | The half matching the time of day, so a daytime start picks a light theme |
| `"lightonly"` | Light themes only |
| `"darkonly"` | Dark themes only |
| `"none"` | No filter at all |

```lua
opts = {
  random = {
    enable = true,
    filter = "darkonly",
    pool = {
      include = { "#all" },
      exclude = { "default", "blue" },
    },
  }
}
```

`"time"` follows the sun, so it filters against whatever the pool rules already
picked. A theme the dataset does not know has no detectable background and is
kept by `"none"` only; a filter that empties the pool warns and applies
nothing.

Available tags:

| Tag | Description |
| --- | --- |
| `#all` | Every colorscheme on `runtimepath` (built-in and installed) |
| `#builtin` | Neovim built-in themes |

> More tags and customizable tags are on the way

## Roadmap (open questions)

- Editing colorscheme options inside the panel (the manager would own
  `require` + `setup`) — a strong responsibility claim; under discussion.
- Trying a theme without installing it — clone a candidate and really apply it
  for the session, without registering it as installed. A session-preview layer,
  distinct both from the offline dataset preview (no side effects, dataset
  colors) and from installing (a real, persistent copy). Not implemented.

## WIP

This project is still under development. Many breaking changes may be introduced in the future.

Any suggestions and contributions are welcome. Feel free to open an issue or submit a pull request.

- [x] Startup random theme
- [ ] Like/dislike theme
- [x] Theme switching panel
- [x] Github theme browser & previewer
- [x] Install / update / remove themes from the panel
- [x] Filter and sort the repo and colorscheme lists
- [x] Live README in the repo preview
- [x] Persisted light/dark slots, options override
- [x] Day/night switching of the startup slot
- [x] Random theme filter by background
