-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
-- Filter airfields and adjust selection and traffic weights.

local U = require("AirTrafficManager.ui")
local A = require("AirTrafficManager.airports")
local filter = "All"

-- List compatible sizes without individual aircraft names.
local function sizes(r)
    local names = {}
    for _, id in ipairs({ "Small", "Medium", "Large" }) do
        if r and r.sizes[id] then
            names[#names + 1] = id
        end
    end

    if r and r.rotor then
        names[#names + 1] = "Helicopters"
    end

    if #names == 0 then
        return (not r or r.unknown) and "Unknown" or "No compatible size"
    end

    return table.concat(names, ", ")
end

return function(p, c, ctx)
    U.title(p, "Airports / " .. c.theatre, 10)
    local choices = {}
    for _, v in ipairs({ "All", "Small", "Medium", "Large", "Helicopter", "Helicopter only", "Unknown" }) do
        choices[#choices + 1] = { id = v, name = v == "Helicopter" and "Helicopters" or v }
    end

    U.combo(p, 12, 48, 144, choices, filter, function(id)
        filter = id
        ctx.refresh()
    end)
    local visible = {}
    for _, a in ipairs(c.airports) do
        local r = A.fields[a.name]
        if
            filter == "All"
            or (
                r
                and (
                    r.sizes[filter]
                    or (filter == "Helicopter only" and r.heli)
                    or (filter == "Unknown" and r.unknown)
                )
            )
        then
            visible[#visible + 1] = a
        end
    end

    -- Change selection for the visible airfields only.
    local function toggle(value)
        for _, a in ipairs(visible) do
            local r = A.fields[a.name]
            a.enabled = value
                and not (r and ((r.heli and not r.rotor) or (not next(r.sizes) and not r.unknown)))
        end

        ctx.refresh()
    end

    U.button(p, "Select all", 162, 46, 94, function()
        toggle(true)
    end)
    U.button(p, "Clear all", 262, 46, 90, function()
        toggle(false)
    end)
    U.label(p, "Compatible sizes and runway length", 12, 80, 340)
    U.label(p, "Airport", 12, 102, 236)
    U.label(p, "Weight", 256, 102, 96)
    local y = 128
    for i, a in ipairs(visible) do
        local r = A.fields[a.name]
        if r and ((r.heli and not r.rotor) or (not next(r.sizes) and not r.unknown)) then
            U.label(p, a.name, 12, y, 340)
        else
            U.check(p, a.name, 12, y, 240, a, "enabled")
            U.number(p, 256, y, 96, a, "weight", { min = 1, max = 1000 })
        end

        local classes = sizes(r)
        local runway = "Runway: " .. (r and r.metres and string.format("%.0f m", r.metres) or "?")
        local wrap = #classes > 26
        U.label(p, classes, 16, y + 22, wrap and 336 or 202)
        U.label(p, runway, wrap and 16 or 220, y + (wrap and 42 or 22), 132)
        y = y + (wrap and 73 or 53)
    end

    if #visible == 0 then
        U.lines(p, "No matching airfields.", 132)
    end
end
