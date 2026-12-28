-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
-- Create and review map entry, exit and avoidance zones.

local U = require("AirTrafficManager.ui")
local Z = require("AirTrafficManager.zones")
local Units = require("AirTrafficManager.units")

return function(p, c, ctx)
    U.title(p, "Native mission trigger zones", 10)
    U.button(p, "+ Inbound spawn", 12, 48, 164, function()
        ctx.place("inbound")
    end)
    U.button(p, "+ Outbound despawn", 182, 48, 170, function()
        ctx.place("outbound")
    end)
    U.button(p, "+ Avoid zone", 12, 82, 164, function()
        ctx.place("avoid")
    end)
    U.button(p, "Refresh list", 182, 82, 170, ctx.refresh)
    local y = U.lines(
        p,
        "Left-click the map to place a zone. Right-click to cancel. New Avoid zones have a 20 NM radius. Entry and exit zones use 3,048 m. Use DCS to draw polygons named Avoid_1, Avoid_2, etc.",
        122
    )
    y = U.title(p, "Mission zones", y + 8)
    local zones = Z.list()
    for _, z in ipairs(zones) do
        y = U.lines(p, z.name, y)
        local description = z.shape == 0
                and (tostring(math.floor((z.radiusMetres or 0) / (ctx.metric and 1 or 0.3048) + 0.5)) .. " " .. Units.label(
                    "height",
                    ctx.metric
                ))
            or (z.shape == 2 and z.role == "avoid" and "Polygon" or "Check geometry in Review")
        U.label(p, z.role .. "  /  " .. description, 24, y, 328)
        y = y + 32
    end

    if #zones == 0 then
        U.lines(p, "No recognised zones in this mission.", y)
    end
end
