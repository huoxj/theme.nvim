# Changelog

All notable changes to theme.nvim are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/), and versions follow
[Semantic Versioning](https://semver.org/). While on 0.x, minor releases may
contain breaking changes.

## [0.1.0] - 2026-12-13

First public release.

### Added

- `:Theme` installed-theme picker with search (`/`), light/dark filter (`f`),
  tinted sample preview, and `Enter` to apply.
- `:Theme github` browser: filter/sort/search repos, live README preview with
  info-card fallback, browse colorschemes, and install/update/remove themes.
- `:Theme random` and `startup = "random"` with include/exclude pool rules and
  background filters.
- `:Telescope themes` picker over installed themes: colorscheme name plus dim
  `owner/repo`; `Enter` applies.
- Persisted light/dark slots (`stdpath("state")/theme.json`); plugin applies
  are remembered, `both` themes fill both slots, manual `:colorscheme` is not
  remembered.
- Explicit `startup` modes: `noop`, `time`, `light`, `dark`, `random`;
  `light_override` / `dark_override` replace the slot read at startup.
- Optional solar time window via `time.latitude` / `time.longitude`; fixed
  06:00-18:00 local window otherwise.
- `:help theme` (`doc/theme.txt`) and `:checkhealth theme`.
- Headless self-checks (`nvim --headless -u NONE -l tests/run.lua`).

### Changed

- Installed themes are stored under `stdpath("data")/site/pack/theme/start/<owner>_<repo>`.
- Startup no longer falls back to `default`: empty or invalid slots apply
  nothing and keep the current colorscheme.
- GitHub browser applies a colorscheme only when its repo is already installed;
  installation is explicit via `i`.
- A failed update keeps the previous theme copy instead of deleting it first.
- README tagline and GitHub social preview updated.

### Removed

- `random.enable` (use `startup = "random"`).
- `time.enable` (use `startup = "time"`).
- `opts.light` / `opts.dark` (renamed to `light_override` / `dark_override`).
- Telescope picker preview pane and live preview.
