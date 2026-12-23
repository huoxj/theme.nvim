# Theme.nvim

> ✨ A comprehensive Neovim colorscheme manager: switch colorschemes; browse, preview and install more; auto dark mode; random themes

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
  opts = {},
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
| `:Theme` | Open the installed-theme picker: apply or preview themes you already have. |
| `:Theme github` | Browse GitHub theme repos: install, preview and apply. |
| `:Theme random` | Apply a random theme from the random pool. |
| `:Telescope themes` | Switch between installed themes in a simple list (requires telescope.nvim). |

### The panel

`:Theme` opens the installed view: `[1] Themes` and `[2] Preview`.

| Key | Action |
| --- | --- |
| `j` / `k` | Move the selection; the preview follows. |
| `Enter` | Apply the selected theme. |
| `/` | Search the list by name; empty input clears the search. |
| `f` | Filter: all → light → dark. |
| `Tab` / `S-Tab` | Cycle panes. |
| `1` / `2` | Jump to a pane. |
| `q` / `<Esc>` | Close. |

The Preview shows sample code tinted with the selected theme. The bottom bar
only lists keys that work in the focused pane.

### GitHub browser

`:Theme github` opens three panes: `[1] Repos`, `[2] Colorschemes` and
`[3] Preview`. `Tab` / `S-Tab` cycle panes, `1` / `2` / `3` jump straight to
one, and `q` / `<Esc>` closes. Each Repos row carries an install chip: `✓`
installed by theme.nvim, `≡` provided by your own config, `⚠` both.

Repos list:

| Key | Action |
| --- | --- |
| `j` / `k` | Move the selection; the colorscheme list and the preview follow. |
| `Enter` | Go to the colorscheme list. |
| `/` | Search repos by name. |
| `i` | Install the repo (shallow clone, then `:packadd`). |
| `x` | Uninstall it — only for themes installed by theme.nvim. |
| `u` | Update it — only for themes installed by theme.nvim. |
| `f` | Filter: all → installed. |
| `s` | Sort: stars → name → owner. |

Colorscheme list:

| Key | Action |
| --- | --- |
| `Enter` | Switch to the selected colorscheme if its repo is installed; otherwise it only warns. |
| `/` | Search colorschemes by name. |
| `f` | Filter: all → light → dark. |
| `s` | Sort by name. |

The filter chooses the rows: `all` is the whole catalogue, `installed` keeps the
themes already provided (by theme.nvim or your own config). The sort orders
whatever the filter left — `stars` descending, `name` and `owner` ascending.

On the Repos list the Preview is the repo's README, rendered with markview.nvim
when it is installed; otherwise (and while the README is still loading) it is an
info card with the repo's name, author, stars, description and colorschemes. On
the Colorscheme list it is the sample code tinted with the selected colorscheme.

### Telescope picker

`:Telescope themes` (requires telescope.nvim) opens a single list of installed
themes: colorscheme name, with a dimmer `owner/repo` after it when the catalog
knows it. Type to filter, `Enter` applies the selected colorscheme. It applies
using the current `background`, saves the choice like the panel, and does not
install missing themes or show a preview.

### Installed themes

theme.nvim manages the themes it installs itself, in its own namespace:
`stdpath("data")/site/pack/theme/start/<owner>_<repo>`. A successful install is
`:packadd`-ed right away, so the theme is usable in the current session and
lands in the random pool from the next start on — narrow the pool with
`random.pool.exclude` if you want to.

`x` and `u` only work on theme.nvim's own copy: on a row that is not ours (a
theme your config provides, or nothing at all) they refuse and leave the
filesystem alone. `x` is also how a shadowed theme is resolved — removing our
copy hands it back to your own management.

The panel never installs over a theme your config already provides. Your config
is never touched, moved, or written to.

### Startup theme

`startup` chooses what happens when Neovim starts. The default is `"time"`.

| Value | Effect |
| --- | --- |
| `"noop"` | Do nothing. |
| `"time"` | Apply your light or dark theme according to the time of day. |
| `"light"` | Apply your light theme. |
| `"dark"` | Apply your dark theme. |
| `"random"` | Apply a random theme from the random pool. |

Applying a colorscheme in the panel (or the telescope picker) remembers it as
your current light or dark theme. Manual `:colorscheme` calls are not
remembered. A colorscheme with both light and dark variants is remembered for
both.

If no theme is available for the chosen mode, startup leaves your current
colorscheme alone. Otherwise startup also sets `background` to the selected
`light` or `dark` mode.

#### Fixed light and dark themes

`light_override` and `dark_override` force the theme used for that mode at
startup, without changing which mode `startup` selects.

```lua
opts = {
  startup = "time",
  light_override = "tokyonight-day",
  dark_override = "tokyonight-night",
}
```

If an override names a colorscheme that is not on `runtimepath`, theme.nvim
reports an error and applies nothing.

#### Day/night switching

With `startup = "time"`, give coordinates to follow the sun; without them the
day is a fixed 06:00-18:00 local window.

```lua
opts = {
  startup = "time",
  time = {
    latitude = 39.9042,
    longitude = 116.4074,
  },
}
```

Only startup is decided — theme.nvim never re-applies a theme mid-session
because time passed.

### Random themes

Random startup is disabled by default. Set `startup = "random"` to apply a
random theme at startup, or use `:Theme random`.

> [!WARNING]
> The random feature needs a refactor. It is still usable, but may contain bugs
> and its behavior may change.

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
  startup = "random",
  random = {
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
