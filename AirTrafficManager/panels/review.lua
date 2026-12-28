-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
-- Summarise configuration and readiness before saving.

local U = require("AirTrafficManager.ui")
local V = require("AirTrafficManager.validation")
local A = require("AirTrafficManager.aircraft")
local Z = require("AirTrafficManager.zones")

return function(p, c, ctx)
    c.zones = Z.references()
    local errors, warnings = V.check(c, A)
    U.title(p, "Configuration review", 10)
    local y = U.lines(
        p,
        c.enabled and "Air Traffic Manager enabled" or "Air Traffic Manager disabled (settings retained)",
        44
    )
    y = U.lines(
        p,
        "Live flights: "
            .. c.minLiveFlights
            .. " - "
            .. c.maxLiveFlights
            .. " | Initial airborne: "
            .. c.initialFlights,
        y
    )
    y = U.lines(p, #c.fleet .. " aircraft types | " .. #c.zones .. " recognised zones", y)
    y = U.title(p, #errors == 0 and "Validation passed" or #errors .. " errors", y + 8)
    for _, e in ipairs(errors) do
        y = U.lines(p, "Error: " .. e, y)
    end

    for _, w in ipairs(warnings) do
        y = U.lines(p, "Note: " .. w, y)
    end

    local runtime = require("AirTrafficManager.runtime")
    local ready, detail = runtime.status(require("me_mission").mission)
    y = U.title(p, "Mission runtime " .. runtime.version, y + 8)
    y = U.lines(p, c.enabled and detail or "Disabled. Saved settings are retained.", y)
    y = U.title(p, "Mission storage", y + 8)
    y = U.lines(
        p,
        "Save the mission in DCS with this panel open. If validation fails, DCS keeps the previous traffic settings.",
        y
    )
    U.lines(
        p,
        "DCS Save includes both scripts and one startup trigger. No manual trigger setup is needed.",
        y
    )
end
