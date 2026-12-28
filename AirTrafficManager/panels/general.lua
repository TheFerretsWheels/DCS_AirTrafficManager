-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
-- Set traffic levels, spawn frequency and cruise altitude.

local U = require("AirTrafficManager.ui")
local Units = require("AirTrafficManager.units")

return function(p, c, ctx)
    U.title(p, "Traffic population", 10)
    U.check(p, "Enable managed flights", 12, 44, 340, c, "enabled")
    U.field(p, "Maximum live flights", 12, 82, c, "maxLiveFlights", { max = 500 })
    U.field(p, "Minimum live flights", 12, 116, c, "minLiveFlights", { max = 500 })
    U.field(p, "Initial flights", 12, 150, c, "initialFlights", { max = 500 })
    U.label(p, "Initial <= minimum <= maximum live.", 12, 185, 340)
    U.title(p, "Spawn frequency", 224)
    U.field(p, "Minimum interval (seconds)", 12, 258, c, "spawnIntervalMin", { min = 1, max = 86400 })
    U.field(p, "Maximum interval (seconds)", 12, 292, c, "spawnIntervalMax", { min = 1, max = 86400 })
    U.title(p, "Cruise altitude", 338)
    local unit = Units.label("height", ctx.metric)
    local opt = { kind = "height", metric = ctx.metric, max = 60000, step = c.altitudeStepFeet }
    U.field(p, "Minimum transit height (" .. unit .. ")", 12, 372, c, "altitudeMinFeet", opt)
    U.field(p, "Maximum transit height (" .. unit .. ")", 12, 406, c, "altitudeMaxFeet", opt)
    U.label(
        p,
        "Altitude increments: " .. Units.display(c.altitudeStepFeet, "height", ctx.metric) .. " " .. unit,
        12,
        443,
        340
    )
    U.lines(p, "Live totals include ground and airborne aircraft. Display units follow editor settings.", 477)
end
