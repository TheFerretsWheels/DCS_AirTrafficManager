-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
-- Configure spacing, safety limits and diagnostics.

local U = require("AirTrafficManager.ui")
local Units = require("AirTrafficManager.units")

return function(p, c, ctx)
    U.title(p, "Airport operations and cleanup", 10)
    for i, row in ipairs({
        { "Max active flights per airport", "airportMaxActive" },
        { "Minimum departure gap (s)", "airportDepartureInterval" },
        { "Parked removal delay (s)", "parkedRemovalDelay" },
        { "Stuck aircraft timeout (s)", "stuckTimeout" },
    }) do
        U.field(
            p,
            row[1],
            12,
            48 + (i - 1) * 34,
            c,
            row[2],
            { min = i == 1 and 1 or 0, max = i == 1 and 500 or 86400 }
        )
    end

    U.title(p, "Separation and avoidance", 198)
    local unit = Units.label("distance", ctx.metric)
    local opt = { kind = "distance", metric = ctx.metric, max = 1000 }
    U.field(p, "Spawn separation (" .. unit .. ")", 12, 232, c, "minSpawnSeparationNm", opt)
    U.check(p, "Avoid spawning near players", 12, 266, 340, c, "avoidNearbyPlayers")
    U.field(p, "Minimum player distance (" .. unit .. ")", 12, 300, c, "minPlayerDistanceNm", opt)
    U.field(p, "Avoid-zone clearance (" .. unit .. ")", 12, 334, c, "avoidClearanceNm", opt)
    U.title(p, "Traffic variation", 380)
    U.check(p, "Enable day/night traffic scaling", 12, 414, 340, c, "dayNightEnabled")
    U.field(p, "Night traffic (%)", 12, 448, c, "nightTrafficPercent", { max = 100 })
    U.check(p, "Enable scheduled domestic departures", 12, 489, 340, c, "scheduledFlightsEnabled")
    U.button(p, "+ Add schedule", 12, 525, 155, function()
        local active = {}
        for _, a in ipairs(c.airports) do
            if a.enabled then
                active[#active + 1] = a.name
            end
        end

        if #active < 2 then
            ctx.status("Select two active airports first.")
            return
        end

        c.scheduledFlights[#c.scheduledFlights + 1] =
            { time = "12:00", origin = active[1], destination = active[2] }
        ctx.refresh()
    end)
    local options = {}
    for _, a in ipairs(c.airports) do
        if a.enabled then
            options[#options + 1] = { id = a.name, name = a.name }
        end
    end

    local y = 565
    for i, s in ipairs(c.scheduledFlights) do
        local index = i
        y = U.title(p, "Departure " .. i, y)
        U.label(p, "Local time", 12, y, 96)
        U.edit(p, 110, y, 105, s, "time")
        U.button(p, "Remove", 235, y, 117, function()
            table.remove(c.scheduledFlights, index)
            ctx.refresh()
        end)
        U.label(p, "Origin", 12, y + 34, 96)
        U.combo(p, 110, y + 34, 242, options, s.origin, function(v)
            s.origin = v
        end)
        U.label(p, "Destination", 12, y + 68, 96)
        U.combo(p, 110, y + 68, 242, options, s.destination, function(v)
            s.destination = v
        end)
        y = y + 108
    end

    U.check(p, "Enable diagnostic logging", 12, y, 340, c, "debug")
end
