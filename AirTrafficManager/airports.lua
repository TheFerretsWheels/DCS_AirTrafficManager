-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
local Theatre = require("Mission.TheatreOfWarData")
local Controller = require("Mission.AirdromeController")
local Data = require("AirTrafficManager.Scripts.AirTrafficData")
local Aircraft = require("AirTrafficManager.aircraft")
local log = require("log")

-- Simulation routing thresholds, metres of longest usable runway.
local minimum = { Small = 600, Medium = 1800, Large = 3000 }
local cache = {}
local M = { fields = {} }

-- Search for heliports and heli only airbases.
local function heliName(name)
    local lower = name:lower()
    return lower:find("%f[%a]heliport%f[%A]")
        or lower:find("%f[%a]helipad%f[%A]")
        or lower:find("%f[%a]helicopter only%f[%A]")
end

local fallback = (function()
    return {
        ["B206-L3"] = { span = 10.53, length = 10.56, height = 3.04 },
        ["Yak-40"] = { span = 25, length = 20.36, height = 6.5 },
        A_330 = { size = "Large", span = 60.3, length = 63.67, height = 16.79 },
        A_380 = { size = "Large", span = 56.4, length = 54.1, height = 16.79 },
        B_747 = { size = "Large", span = 56.4, length = 54.1, height = 16.79 },
        DC_10 = { size = "Large", span = 50.39, length = 55.35, height = 17.55 },
        A_320 = { size = "Medium", span = 35.80, length = 37.57, height = 11.76 },
        B_727 = { size = "Medium", span = 28.88, length = 35.5, height = 10.65 },
        B_737 = { size = "Medium", span = 28.88, length = 35.5, height = 11.13 },
        B_757 = { size = "Medium", span = 38.0, length = 47.3, height = 13.20 },
        Cessna_210N = { size = "Small", span = 11.20, length = 8.59, height = 2.87 },
    }
end)()

-- Read optional terrain information safely.
local function query(fn, road, params)
    if not road or not fn then
        return
    end

    local ok, result
    if params then
        ok, result = pcall(fn, road, params)
    else
        ok, result = pcall(fn, road)
    end

    if ok and type(result) == "table" then
        return result
    end
end

-- Compare runway lengths and parking dimensions with the fleet.
local function classify(field, terrain, fleet, name)
    local road = field:getRoadnet()
    local stands = query(
        terrain.getStandList,
        road,
        { "FOR_AIRPLANES", "FOR_HELICOPTERS", "WIDTH", "LENGTH", "HEIGHT", "SHELTER" }
    )
    local row = { sizes = {}, blocked = {}, short = {}, runways = {} }

    for _, r in pairs(query(terrain.getRunwayList, road) or {}) do
        local x, y, u, v = tonumber(r.edge1x), tonumber(r.edge1y), tonumber(r.edge2x), tonumber(r.edge2y)

        if x and y and u and v then
            local length = math.sqrt((x - u) ^ 2 + (y - v) ^ 2)
            if length > 0 then
                -- Keep both ends so rollout can be measured in either direction.
                row.runways[#row.runways + 1] = string.format("{%.2f,%.2f,%.2f,%.2f}", x, y, u, v)
                row.metres = math.max(row.metres or 0, length)
            end
        end
    end

    row.models = {}
    row.incomplete = not stands or not next(stands) or not row.metres or not next(fleet)

    if not stands or not next(stands) then
        row.unknown = true
    end

    stands = stands or {}

    row.stands = {}
    local onlyHeli = next(stands) ~= nil

    for _, s in pairs(stands) do
        local p = s.params or {}
        -- Keep the road network ID and coordinates for runtime parking checks.
        local index = tonumber(s.crossroad_index)
        if index then
            row.stands[#row.stands + 1] = string.format(
                "[%d]={x=%s,y=%s,w=%s,l=%s,h=%s,plane=%s,rotor=%s}",
                index,
                tostring(tonumber(s.x)),
                tostring(tonumber(s.y)),
                tostring(tonumber(p.WIDTH)),
                tostring(tonumber(p.LENGTH)),
                tostring(tonumber(p.HEIGHT or 1000)),
                tostring(tonumber(p.FOR_AIRPLANES)),
                tostring(tonumber(p.FOR_HELICOPTERS))
            )
        end

        if tonumber(p.FOR_AIRPLANES) ~= 0 or tonumber(p.FOR_HELICOPTERS) ~= 1 then
            onlyHeli = false
        end
    end

    row.heli = onlyHeli or heliName(name) ~= nil

    if row.heli and next(stands) then
        row.incomplete = false
        row.unknown = nil
    end

    for id, plane in pairs(fleet) do
        local fits, missing = false, not next(stands)
        for _, s in pairs(stands) do
            local p = s.params or {}

            if
                (plane.rotor and tonumber(p.FOR_HELICOPTERS) ~= 0)
                or (not plane.rotor and not row.heli and tonumber(p.FOR_AIRPLANES) ~= 0)
            then
                local w, l, h = tonumber(p.WIDTH), tonumber(p.LENGTH), tonumber(p.HEIGHT or 1000)

                if id == "A_330" and w and l and w > 0 and l > 0 then
                    local ratio =
                        math.min(w / plane.span, l / plane.length, (h or 1000) / (plane.height or 16.79))

                    if not row.ratio or ratio > row.ratio then
                        row.ratio = ratio
                        row.closest = string.format("%.1fx%.1fx%s", w, l, tostring(p.HEIGHT or "open"))
                    end
                end

                if not w or not l or not h or w <= 0 or l <= 0 or h <= 0 or not plane.height then
                    missing = true
                elseif plane.span < w and plane.length < l and plane.height < h then
                    fits = true
                    break
                end
            end
        end

        if plane.rotor then
            if fits or (missing and row.heli and next(stands)) then
                row.rotor = true
                row.sizes.Helicopter = true
                row.models[id] = true
            else
                row.blocked[id] = true
            end
        elseif row.heli then
            row.blocked[id] = true
        -- Large fixed-wing traffic requires a measured runway strictly over 3 km.
        elseif plane.size == "Large" and (not row.metres or row.metres <= minimum.Large) then
            row.short[id] = true
            if not row.metres then
                row.unknown = true
            end
        elseif row.metres and row.metres < minimum[plane.size] then
            row.short[id] = true
        elseif not row.metres then
            row.unknown = true
        elseif fits then
            row.sizes[plane.size] = true
            row.models[id] = true
        elseif missing then
            row.unknown = true
        else
            row.blocked[id] = true
        end
    end

    return row
end

-- Summarise the available airframe sizes.
function M.describe(row)
    if not row then
        return "Unknown"
    end

    if row.heli then
        return "Helicopter only"
    end

    local names = {}
    for _, size in ipairs({ "Small", "Medium", "Large" }) do
        if row.sizes[size] then
            names[#names + 1] = size
        end
    end

    if row.rotor and #names == 0 then
        names[#names + 1] = "Helicopter"
    end

    if row.unknown then
        names[#names + 1] = "Unknown"
    end

    if #names == 0 and row.short and next(row.short) then
        return "No runway / stand fit"
    end

    return #names == 0 and "No matching stands" or table.concat(names, " / ")
end

-- Scan only airfields belonging to the loaded terrain.
function M.GetAvailable()
    local theatre = Theatre.getName()
    local terrain = Data.terrains[theatre]
    local defaults, rows = {}, {}
    for _, a in ipairs(terrain and terrain.airports or {}) do
        if a.category == "international" then
            defaults[a.dcsName] = true
        end
    end

    local ok, api = pcall(require, "terrain")
    local fleet = {}
    local dbOK, db = pcall(require, "me_db_api")
    for _, item in ipairs(Aircraft.types()) do
        local id = item.id
        local unit = dbOK and db.unit_by_type and db.unit_by_type[id] or {}
        local dim = Data.aircraft[id].dimensions
        local base = fallback[id]
        local rotor = item.kind == "helicopter" or id == "B206-L3"
        local w = tonumber(rotor and unit.rotor_diameter or unit.wing_span)
        if not w or w <= 0 then
            w = (base and base.span) or (dim and dim[1])
        end

        local l = tonumber(unit.length) or (base and base.length) or (dim and dim[2])
        if w and l then
            local extent = math.max(w, l)
            fleet[id] = {
                rotor = rotor,
                span = w,
                length = l,
                height = tonumber(unit.height) or (base and base.height),
                size = extent <= 20 and "Small" or extent <= 50 and "Medium" or "Large",
            }
        end
    end

    -- Cache only within the same theatre and fleet. Build a fresh snapshot
    -- before publishing so a transition cannot expose a half-filled list.
    local signature = {}
    for id, v in pairs(fleet) do
        signature[#signature + 1] = id .. ":" .. v.span .. ":" .. v.length .. ":" .. tostring(v.height)
    end

    table.sort(signature)
    local key = table.concat(signature, "|")
    local prior = cache[theatre]
    local same = prior and (prior.key == key or not next(fleet))
    local fields = {}
    local got, list = pcall(Controller.getAirdromes)
    if not got or type(list) ~= "table" then
        list = {}
    end

    -- The controller may still contain the previous map during a theatre switch.
    -- DCS constructs each airdrome with its terrain index and reference point.
    local index
    if ok and type(api.GetTerrainConfig) == "function" then
        local valid, records = pcall(api.GetTerrainConfig, "Airdromes")
        local gotID, id = pcall(api.GetTerrainConfig, "id")
        if valid and type(records) == "table" and (not gotID or not id or id == theatre) then
            index = records
        else
            index = {}
        end
    end

    -- Match an airfield ID and position against the active terrain.
    local function matches(field)
        local entry = index[field:getAirdromeNumber()]
        local ref = entry and not entry.abandoned and entry.reference_point
        if not ref then
            return false
        end

        local x, y = field:getPosition()
        return math.abs(x - ref.x) < 1 and math.abs(y - ref.y) < 1
    end

    local retained, ignored, overlap, partial = 0, 0, 0, false

    for _, field in pairs(list) do
        local named, name = pcall(function()
            return field:getName()
        end)

        if index then
            local valid, match = pcall(matches, field)
            if not valid or not match then
                named = false
                ignored = ignored + 1
            end
        end

        if named and type(name) == "string" and name ~= "" and not fields[name] then
            local success, row = pcall(classify, field, ok and api or {}, fleet, name)
            if not success then
                row = { unknown = true, incomplete = true, sizes = {}, blocked = {}, short = {} }
                if heliName(name) then
                    row.heli = true
                    row.unknown = nil
                end
            end

            local old = same and prior.fields[name]
            if old then
                overlap = overlap + 1
            end

            if row.unknown then
                partial = true
            end

            if
                old
                and (
                    (row.incomplete and not old.incomplete)
                    or (row.unknown and not old.unknown)
                    or (not row.metres and old.metres)
                )
            then
                row = old
                retained = retained + 1
            end

            row.dcsName = name
            row.defaultEnabled = defaults[name] == true and not row.heli
            fields[name] = row
        end
    end

    -- Only recover a partial read, never union disjoint snapshots.
    if same and partial and overlap > 0 and not index then
        for name, old in pairs(prior.fields) do
            if not fields[name] then
                fields[name] = old
                retained = retained + 1
            end
        end
    end

    if index and not next(fields) then
        M.fields, M.theatre = {}, nil
        log.write(
            "AirTrafficManager",
            log.INFO,
            "Airport scan deferred during terrain change: " .. tostring(theatre) .. " ignored=" .. ignored
        )
        return theatre, {}, true
    end

    if theatre and next(fleet) and next(fields) then
        cache[theatre] = { key = key, fields = fields }
    end

    if next(fleet) then
        M.fleet = fleet
    end

    M.fields, M.theatre = fields, theatre
    for _, row in pairs(fields) do
        rows[#rows + 1] = row
    end

    table.sort(rows, function(a, b)
        return a.dcsName < b.dcsName
    end)

    for _, row in ipairs(rows) do
        log.write(
            "AirTrafficManager",
            log.INFO,
            "(AirTrafficManager) [EDITOR] "
                .. row.dcsName
                .. " fit="
                .. M.describe(row)
                .. " runwayM="
                .. tostring(row.metres)
                .. " A330 stand WxLxH="
                .. tostring(row.closest)
                .. " requires >60.3x63.67x16.79"
        )
    end

    log.write(
        "AirTrafficManager",
        log.INFO,
        "(AirTrafficManager) [EDITOR] Scan "
            .. tostring(theatre)
            .. " fields="
            .. #rows
            .. " retained="
            .. retained
            .. " ignored="
            .. ignored
    )

    return theatre, rows
end

-- Embed runway and parking restrictions for this map.
function M.embed(bytes)
    if not M.theatre or M.theatre ~= Theatre.getName() or not next(M.fields) then
        return bytes
    end

    local lines = {}

    -- Only include aircraft dimensions when a stand can use them.
    local sizes, fleet = {}, {}
    for _, row in pairs(M.fields) do
        if row.stands and next(row.stands) then
            fleet = M.fleet or {}
            break
        end
    end

    for id, v in pairs(fleet) do
        sizes[#sizes + 1] = string.format("[%q]={%s,%s,%s}", id, v.span, v.length, tostring(v.height))
    end

    table.sort(sizes)
    for name, row in pairs(M.fields) do
        local denied, short = {}, {}

        for id in pairs(row.blocked) do
            denied[#denied + 1] = string.format("[%q]=true", id)
        end

        for id in pairs(row.short) do
            short[#short + 1] = string.format("[%q]=true", id)
        end

        table.sort(row.runways or {})
        table.sort(row.stands or {})
        table.sort(short)
        table.sort(denied)
        lines[#lines + 1] = string.format(
            "[%q]={runwayM=%s,heli=%s,rotor=%s,blocked={%s},short={%s},stands={%s},runways={%s}},",
            name,
            tostring(row.metres),
            tostring(row.heli == true),
            tostring(row.rotor == true),
            table.concat(denied, ","),
            table.concat(short, ","),
            table.concat(row.stands or {}, ","),
            table.concat(row.runways or {}, ",")
        )
    end

    table.sort(lines)
    local at = assert(bytes:find("return AirTrafficData%s*$"))
    return bytes:sub(1, at - 1)
        .. "AirTrafficData.airportScan={theatre="
        .. string.format("%q", M.theatre)
        .. ",metric="
        .. tostring(require("AirTrafficManager.units").isMetric())
        .. ",sizes={"
        .. table.concat(sizes, ",")
        .. "},fields={\n"
        .. table.concat(lines, "\n")
        .. "\n}}\n"
        .. bytes:sub(at)
end

return M
