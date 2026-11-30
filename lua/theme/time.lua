-- Day or night, from the sun's position (NOAA fractional-year approximation).
--
-- With `time.latitude`/`time.longitude` configured, sunrise/sunset come from the
-- sun's declination and hour angle; without coordinates we cannot know when the
-- sun sets, so a fixed 06:00-18:00 local day is used instead.
local M = {}

local cfg = require("theme.config")

--- Sunrise and sunset of `u`'s date, in minutes past midnight UTC.
--- Solar noon is `720 - 4 * longitude - eqtime`; sunrise/sunset straddle it by
--- the hour angle. `nil` at polar day/night.
---@param u osdate
---@return number? sunrise, number? sunset
local function sun(u)
  local g = 2 * math.pi / 365 * (u.yday - 1 + (u.hour - 12) / 24)
  local eqtime = 229.18 * (0.000075 + 0.001868 * math.cos(g)
    - 0.032077 * math.sin(g) - 0.014615 * math.cos(2 * g)
    - 0.040849 * math.sin(2 * g))
  local decl = 0.006918 - 0.399912 * math.cos(g) + 0.070257 * math.sin(g)
    - 0.006758 * math.cos(2 * g) + 0.000907 * math.sin(2 * g)
    - 0.002697 * math.cos(3 * g) + 0.00148 * math.sin(3 * g)

  local lat = math.rad(cfg.opts.time.latitude)
  local cos_ha = math.cos(math.rad(90.833)) / (math.cos(lat) * math.cos(decl))
    - math.tan(lat) * math.tan(decl)
  if cos_ha > 1 or cos_ha < -1 then return nil end -- polar day or night
  local ha = math.deg(math.acos(cos_ha))

  local noon = 720 - 4 * cfg.opts.time.longitude - eqtime
  return (noon - 4 * ha) % 1440, (noon + 4 * ha) % 1440
end

--- Whether it is daytime at `u` (default: now).
---
--- `sun()` answers in minutes past midnight UTC, so east of Greenwich the
--- sunrise wraps to the previous UTC day and `rise > set`. That window crosses
--- midnight and the comparison has to mirror it, or every morning reads as
--- night.
---@param u? osdate
---@return boolean
function M.is_day(u)
  local t = cfg.opts.time
  if t.latitude and t.longitude then
    u = u or os.date("!*t")
    local rise, set = sun(u)
    if rise then
      local now = u.hour * 60 + u.min
      if rise <= set then return now >= rise and now < set end
      return now >= rise or now < set
    end
  end
  local local_now = os.date("*t")
  return local_now.hour >= 6 and local_now.hour < 18
end

return M
