-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
-- Select unused aircraft and edit their liveries and flight settings.

local U = require("AirTrafficManager.ui")
local A = require("AirTrafficManager.aircraft")
local C = require("AirTrafficManager.configuration")
local Units = require("AirTrafficManager.units")
local trace = require("AirTrafficManager.persistence").trace

return function(p, c, ctx)
    trace("Aircraft: build started, rows=" .. #c.fleet)
    U.title(p, "Aircraft and liveries", 10)
    local types = A.types()
    local used, available = {}, {}
    for _, f in ipairs(c.fleet) do
        used[f.type] = true
    end

    for _, item in ipairs(types) do
        if not used[item.id] then
            available[#available + 1] = item
        end
    end

    -- Create an aircraft row with suitable starting defaults.
    local function make(id)
        local row = C.newAircraft(c, id)
        if A.isGeneralAviation(id) or A.isHelicopter(id) then
            row.useGlobalAltitude = false
            row.minAltitudeFeet = A.isHelicopter(id) and 2500 or 3000
            row.maxAltitudeFeet = 12000
            row.cruiseSpeedKnots = A.isHelicopter(id) and 100 or 140
        elseif id == "C-47" or id == "An-26B" or id == "An-30M" or id == "C-130" then
            row.useGlobalAltitude = false
            row.minAltitudeFeet = 8000
            row.maxAltitudeFeet = id == "C-47" and 15000 or 22000
            row.cruiseSpeedKnots = id == "C-47" and 150 or id == "C-130" and 280 or 230
        end

        local choices = A.liveries(id)
        if #choices == 1 then
            row.liveries = { choices[1].id }
        end

        return row
    end

    if #available > 0 then
        local selected = available[1].id
        U.combo(p, 12, 48, 204, available, selected, function(id)
            selected = id
        end)
        U.button(p, "+ Add aircraft", 222, 46, 130, function()
            for _, v in ipairs(c.fleet) do
                if v.type == selected then
                    return
                end
            end

            c.fleet[#c.fleet + 1] = make(selected)
            ctx.refresh()
        end)
    else
        U.label(p, "All available aircraft added", 12, 48, 340)
    end

    if #types == 0 then
        U.lines(p, "No supported aircraft. Check installed aircraft mods and restart DCS.", 86)
    end

    local unit = Units.label("height", ctx.metric)
    for i, f in ipairs(c.fleet) do
        local row = i
        local y = (#types == 0 and 144 or 88) + (i - 1) * 410
        local tag = "Aircraft: row " .. i .. " " .. f.type
        trace(tag .. " creating controls")
        U.title(p, "Aircraft " .. i .. (A.isHelicopter(f.type) and " - Domestic only, max 150 NM" or ""), y)
        local replacements = {}
        for _, item in ipairs(types) do
            if item.id == f.type or not used[item.id] then
                replacements[#replacements + 1] = item
            end
        end

        U.combo(p, 12, y + 31, 224, replacements, f.type, function(id)
            if id == f.type then
                return
            end

            for j, other in ipairs(c.fleet) do
                if j ~= row and other.type == id then
                    ctx.status("Aircraft type already exists.")
                    ctx.refresh()
                    return
                end
            end

            c.fleet[row] = make(id)
            ctx.refresh()
        end)
        U.button(p, "Remove", 242, y + 31, 110, function()
            table.remove(c.fleet, row)
            ctx.refresh()
        end)
        local liveries, verified, reason = A.liveries(f.type)
        U.label(p, "Liveries (" .. #liveries .. ")", 12, y + 62, 340)
        trace(tag .. " native checklist begin, offered=" .. #liveries .. " selected=" .. #f.liveries)
        U.list(p, 12, y + 87, 340, 115, liveries, f.liveries, function(v)
            f.liveries = v
            trace(tag .. " selection changed, selected=" .. #v)
        end)
        trace(tag .. " native checklist populated")
        U.label(
            p,
            verified
                    and (#liveries == 0 and "No matching editor liveries" or "Verified against editor database")
                or (reason or "Check installed liveries"),
            12,
            y + 204,
            340
        )
        U.check(p, "Use global altitude range", 12, y + 232, 340, f, "useGlobalAltitude", ctx.refresh)
        local h = f.useGlobalAltitude
                and { minAltitudeFeet = c.altitudeMinFeet, maxAltitudeFeet = c.altitudeMaxFeet }
            or f
        local opt = { kind = "height", metric = ctx.metric, max = 60000, step = c.altitudeStepFeet }
        U.label(p, "Min (" .. unit .. ")", 12, y + 264, 220)
        local lo = U.number(p, 240, y + 264, 112, h, "minAltitudeFeet", opt)
        U.label(p, "Max (" .. unit .. ")", 12, y + 296, 220)
        local hi = U.number(p, 240, y + 296, 112, h, "maxAltitudeFeet", opt)
        if f.useGlobalAltitude then
            lo:setEnabled(false)
            hi:setEnabled(false)
        end

        U.label(p, "Speed (" .. Units.label("speed", ctx.metric) .. ")", 12, y + 328, 220)
        U.number(
            p,
            240,
            y + 328,
            112,
            f,
            "cruiseSpeedKnots",
            { kind = "speed", metric = ctx.metric, min = 1, max = 800, step = 5 }
        )
        U.label(p, "Weight", 12, y + 360, 220)
        U.number(p, 240, y + 360, 112, f, "weight", { min = 1, max = 1000 })
    end
end
