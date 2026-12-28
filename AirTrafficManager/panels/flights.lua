-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
-- Set permitted distances and weights for each flight category.

local U = require("AirTrafficManager.ui")
local Units = require("AirTrafficManager.units")

return function(p, c, ctx)
    U.title(p, "Flight types and route distances", 10)
    local unit = Units.label("distance", ctx.metric)
    local rows = {
        { "inbound", "Inbound international" },
        { "outbound", "Outbound international" },
        { "domestic", "Domestic" },
        { "flyover", "Fly-over" },
    }
    local y = 44
    for _, row in ipairs(rows) do
        local t = c.flightTypes[row[1]]
        U.check(p, row[2], 12, y, 200, t, "enabled")
        U.label(p, "Weight", 216, y, 64)
        U.number(p, 280, y, 72, t, "weight", { min = 1, max = 1000 })
        local opt = { kind = "distance", metric = ctx.metric, max = 3000, step = 10 }
        U.label(p, "Min (" .. unit .. ")", 12, y + 32, 76)
        U.number(p, 88, y + 32, 90, t, "minDistanceNm", opt)
        U.label(p, "Max (" .. unit .. ")", 190, y + 32, 76)
        U.number(p, 266, y + 32, 86, t, "maxDistanceNm", opt)
        y = y + 76
    end

    y = U.title(p, "Ground departures", y)
    U.check(p, "Cold", 12, y, 100, c.startOptions, "cold")
    U.check(p, "Hot", 122, y, 100, c.startOptions, "hot")
    U.check(p, "Runway", 232, y, 120, c.startOptions, "runway")
    U.lines(p, "Weights are relative. Fly-overs use the entry and exit zones.", y + 38)
end
