-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
-- AirTrafficManager | R1.0 | scheduled traffic
-- DO SCRIPT FILE after AirTrafficData.Lua. One-shot trigger.
local prefix = "(AirTrafficManager) [RUNTIME] "

-- Write a runtime status line.
local function info(s)
    env.info(prefix .. s)
end

-- Report a recoverable traffic issue.
local function warn(s)
    env.warning(prefix .. s)
end

-- Record an error in the DCS log.
local function fail(s)
    env.error(prefix .. s)
end

-- Display a short message to players.
local function notify(text)
    if trigger and trigger.action and trigger.action.outText then
        pcall(trigger.action.outText, "AirTrafficManager R1.0: " .. text, 20)
    end
end

-- Explain why route generation paused.
local function withheld(reason)
    local text = "Routes withheld: " .. tostring(reason)
    warn(text)
    notify(text)
end

-- SETTINGS AND MISSION VALIDATION ---------------------------------------

-- Abort startup when a required setting is invalid.
local function check(ok, message)
    if not ok then
        error(message, 0)
    end

    return ok
end

-- Check numeric bounds and optional integer precision.
local function number(v, low, high, integer)
    return type(v) == "number" and v >= low and v <= high and (not integer or v % 1 == 0)
end

-- Validate a dense list and its entries.
local function array(a, name)
    check(type(a) == "table", "Missing list: " .. name)
    local count = 0
    for k in pairs(a) do
        check(number(k, 1, #a, true), "Bad index: " .. name)
        count = count + 1
    end

    check(count == #a, "Sparse list: " .. name)
    return a
end

-- Require a Boolean setting.
local function flag(t, k)
    check(type(t) == "table" and type(t[k]) == "boolean", "Expected boolean: " .. k)
    return t[k]
end

-- Validate a selection weight.
local function weight(row)
    check(number(row.weight, 1, 1000, true), "Invalid weight")
end

-- Validate a numeric configuration field.
local function field(c, k, lo, hi, integer)
    check(number(c[k], lo, hi, integer), "Invalid " .. k)
end

-- Check mission settings before any aircraft spawn.
local function validate(c, terrain, data)
    check(
        c.protection == nil
            or c.protection == "Realistic"
            or c.protection == "Protected"
            or c.protection == "Invulnerable",
        "Unknown protection mode"
    )
    for _, k in ipairs({
        "debug",
        "allowRadioChatter",
        "showF10",
        "avoidNearbyPlayers",
        "dayNightEnabled",
        "scheduledFlightsEnabled",
    }) do
        flag(c, k)
    end

    field(c, "maxLiveFlights", 1, 500, true)
    field(c, "minLiveFlights", 0, c.maxLiveFlights, true)
    field(c, "initialFlights", 0, c.minLiveFlights, true)
    field(c, "spawnIntervalMin", 1, 86400, true)
    field(c, "spawnIntervalMax", c.spawnIntervalMin, 86400, true)
    field(c, "altitudeStepFeet", 1, 60000, true)

    -- Validate altitude limits and usable increments.
    local function altitude(lo, hi, name)
        check(
            number(lo, 0, 60000, true)
                and number(hi, lo, 60000, true)
                and math.ceil(lo / c.altitudeStepFeet) <= math.floor(hi / c.altitudeStepFeet),
            "Invalid altitude range: " .. name
        )
    end

    altitude(c.altitudeMinFeet, c.altitudeMaxFeet, "global")
    field(c, "airportMaxActive", 1, 500, true)
    for _, k in ipairs({ "airportDepartureInterval", "parkedRemovalDelay", "stuckTimeout" }) do
        field(c, k, 0, 86400, true)
    end

    for _, k in ipairs({ "minSpawnSeparationNm", "minPlayerDistanceNm", "avoidClearanceNm" }) do
        field(c, k, 0, 1000)
    end

    field(c, "nightTrafficPercent", 0, 100, true)
    field(c, "radioFrequencyMHz", 118, 136.975)

    -- Older missions have only the primary AM channel.
    local used = { [string.format("%.3f", c.radioFrequencyMHz)] = true }
    if c.additionalRadioMHz ~= nil then
        for _, mhz in ipairs(array(c.additionalRadioMHz, "additionalRadioMHz")) do
            check(number(mhz, 118, 136.975), "Invalid AM frequency")
            local key = string.format("%.3f", mhz)
            check(not used[key], "Duplicate AM frequency " .. key)
            used[key] = true
        end
    end

    check(
        type(c.flightPrefix) == "string" and #c.flightPrefix <= 12 and c.flightPrefix:match("^[%w_-]+$"),
        "Invalid flight prefix"
    )
    local known, seen, active, n = {}, {}, {}, 0
    for _, a in ipairs(terrain.airports) do
        if a.category == "international" then
            known[a.dcsName] = true
        end
    end

    for _, a in ipairs(array(c.airports, "airports")) do
        check(type(a) == "table" and known[a.name] and not seen[a.name], "Unknown or duplicate airport")
        seen[a.name] = true
        if flag(a, "enabled") then
            weight(a)
            active[a.name] = true
            n = n + 1
        end
    end

    local roles = { inbound = 0, outbound = 0, avoid = 0 }
    local names = { inbound = "Inbound_Spawn_", outbound = "Outbound_Despawn_", avoid = "Avoid_" }
    local used = {}
    for _, z in ipairs(array(c.zones, "zones")) do
        check(
            type(z) == "table"
                and names[z.role]
                and type(z.name) == "string"
                and z.name:sub(1, #names[z.role]) == names[z.role]
                and not used[z.name],
            "Invalid or duplicate zone reference"
        )
        used[z.name] = true
        roles[z.role] = roles[z.role] + 1
    end

    local t = c.flightTypes
    check(type(t) == "table", "Missing flight types")
    local enabled = 0
    for _, k in ipairs({ "inbound", "outbound", "domestic", "flyover" }) do
        local f = t[k]
        if flag(f, "enabled") or (k == "domestic" and c.scheduledFlightsEnabled) then
            weight(f)
            field(f, "minDistanceNm", 0, 3000)
            field(f, "maxDistanceNm", f.minDistanceNm, 3000)
            enabled = enabled + 1
        end
    end

    check(enabled > 0, "No enabled flight types")
    if t.inbound.enabled or t.outbound.enabled then
        check(n > 0, "No enabled airports")
    end

    if t.domestic.enabled then
        check(n >= 2, "Domestic flights require two airports")
    end

    if t.inbound.enabled or t.flyover.enabled then
        check(roles.inbound > 0, "Missing inbound reference")
    end

    if t.outbound.enabled or t.flyover.enabled then
        check(roles.outbound > 0, "Missing outbound reference")
    end

    local starts = c.startOptions
    for _, k in ipairs({ "hot", "cold", "runway" }) do
        flag(starts, k)
    end

    if t.outbound.enabled or t.domestic.enabled or c.scheduledFlightsEnabled then
        check(starts.hot or starts.cold or starts.runway, "Missing departure mode")
    end

    local schedule = array(c.scheduledFlights, "scheduledFlights")
    if c.scheduledFlightsEnabled then
        check(#schedule > 0, "Missing schedule")
        for _, f in ipairs(schedule) do
            check(
                type(f) == "table"
                    and active[f.origin]
                    and active[f.destination]
                    and f.origin ~= f.destination,
                "Invalid scheduled airports"
            )
            local h, m = tostring(f.time):match("^(%d%d):(%d%d)$")
            check(h and tonumber(h) < 24 and tonumber(m) < 60, "Invalid scheduled time")
        end
    end

    local fleet = array(c.fleet, "fleet")
    check(#fleet > 0, "Empty fleet")
    local types = {}
    for _, f in ipairs(fleet) do
        check(
            type(f) == "table" and type(f.type) == "string" and not types[f.type],
            "Invalid or duplicate aircraft"
        )
        types[f.type] = true
        local entry = check(data.aircraft[f.type], "Unknown aircraft: " .. f.type)
        weight(f)
        field(f, "cruiseSpeedKnots", 1, 800)
        if not flag(f, "useGlobalAltitude") then
            altitude(f.minAltitudeFeet, f.maxAltitudeFeet, f.type)
        else
            check(entry.kind ~= "general aviation", "Missing altitude override: " .. f.type)
        end

        local allowed = {}
        for _, id in ipairs(entry.liveries) do
            allowed[id] = true
        end

        check(#array(f.liveries, "liveries") > 0, "Missing liveries: " .. f.type)
        for _, id in ipairs(f.liveries) do
            check(allowed[id], "Unknown or duplicate livery: " .. f.type .. " / " .. tostring(id))
            allowed[id] = nil
        end
    end
end

-- Native linked zones store offsets from the unit, not absolute map positions.
local function linkedUnit(m, id)
    for _, side in pairs(m.coalition or {}) do
        for _, country in pairs(side.country or {}) do
            for _, kind in ipairs({ "ship", "vehicle", "plane", "helicopter", "static" }) do
                for _, group in pairs((country[kind] or {}).group or {}) do
                    for _, unit in pairs(group.units or {}) do
                        if unit.unitId == id then
                            return unit.name, kind
                        end
                    end
                end
            end
        end
    end
end

-- Resolve fixed and moving trigger zones into map coordinates.
local function resolveZone(m, z)
    local live = trigger.misc.getZone(z.name)
    if z.type == 2 then
        check(type(z.verticies) == "table" and #z.verticies >= 3, "Invalid polygon: " .. z.name)
    else
        check((z.type or 0) == 0 and number(z.radius, 0.01, 1e8), "Invalid zone shape/radius")
    end

    local x, y, link = z.x, z.y, ""
    local object
    if z.linkUnit then
        local name, kind = linkedUnit(m, z.linkUnit)
        check(name, "Unknown linked unit ID " .. tostring(z.linkUnit))
        object = kind == "static" and StaticObject.getByName(name) or Unit.getByName(name)
        if not object or not object:isExist() then
            error("Linked object unavailable: " .. name, 0)
        end

        local p = object:getPoint()
        x, y = p.x + z.x, p.z + z.y
        link = " linked=" .. name
    elseif live and live.point and z.type ~= 2 then
        x, y = live.point.x, live.point.z
    end

    check(number(x, -1e8, 1e8) and number(y, -1e8, 1e8), "Invalid zone position")
    return string.format(
        "%s x=%.1f z=%.1f%s liveLookup=%s",
        z.type == 2 and "polygon" or ("radiusMetres=" .. z.radius),
        x,
        y,
        link,
        tostring(live ~= nil)
    ),
        live ~= nil,
        x,
        y,
        object
end

-- Horizontal route planning and diagnostics.
local NM = 1852

-- Create a named map point.
local function point(name, x, y)
    check(number(x, -1e8, 1e8) and number(y, -1e8, 1e8), "Invalid coordinates: " .. name)
    return { name = name, x = x, y = y }
end

-- Project onto a finite segment, including both endpoints. A tangent is blocked.
local function margin(a, dx, dy, length2, zone)
    if zone.vertices then
        return AirTrafficData.geometry.margin(a, { x = a.x + dx, y = a.y + dy }, zone.vertices, zone.pad)
    end

    local x, y = zone.x - a.x, zone.y - a.y
    local t = length2 > 0 and math.max(0, math.min(1, (x * dx + y * dy) / length2)) or 0
    x, y = x - t * dx, y - t * dy
    return math.sqrt(x * x + y * y) - zone.buffer
end

-- Test an entire leg against avoidance zones.
local function clear(a, b, zones)
    local dx, dy = b.x - a.x, b.y - a.y
    for _, z in ipairs(zones) do
        -- Bounding circle is a cheap rejection only. Close legs use exact edge distances.
        if
            not z.vertices
            or not (
                math.max(a.x, b.x) < z.x - z.buffer
                or math.min(a.x, b.x) > z.x + z.buffer
                or math.max(a.y, b.y) < z.y - z.buffer
                or math.min(a.y, b.y) > z.y + z.buffer
            )
        then
            if margin(a, dx, dy, dx * dx + dy * dy, z) <= 0 then
                return false
            end
        end
    end

    return true
end

-- Shortest visible path through sampled rings. Every chord must clear every
-- buffered circle, including overlapping zones. Keep extra room for AI turns.
local function metres(a, b)
    return math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
end

-- Find a clear route through available turning points.
local function path(a, b, zones)
    if clear(a, b, zones) then
        return {}, metres(a, b)
    end

    if not clear(a, a, zones) or not clear(b, b, zones) then
        return
    end

    -- Share visibility checks between airport pairs within one geometry scan.
    if not zones.turns then
        zones.turns, zones.edges = {}, {}
        for _, z in ipairs(zones) do
            local steps = z.vertices and 8 or 16
            local radius = ((z.pad or z.buffer) + 2 * NM) / math.cos(math.pi / steps)
            for _, centre in ipairs(z.vertices or { z }) do
                for i = 1, steps do
                    local t = 2 * i * math.pi / steps
                    local q = { x = centre.x + radius * math.cos(t), y = centre.y + radius * math.sin(t) }
                    if clear(q, q, zones) then
                        zones.turns[#zones.turns + 1] = q
                        zones.edges[q] = {}
                    end
                end
            end
        end
    end

    local nodes = { a, b }
    for _, q in ipairs(zones.turns) do
        nodes[#nodes + 1] = q
    end

    -- Check whether two candidate nodes can connect.
    local function visible(u, v)
        local row = zones.edges[u]
        if not row or not zones.edges[v] then
            return clear(u, v, zones)
        end

        if row[v] == nil then
            row[v] = clear(u, v, zones)
            zones.edges[v][u] = row[v]
        end

        return row[v]
    end

    local cost, prev, done, h = { 0 }, {}, {}, {}
    for i, q in ipairs(nodes) do
        h[i] = metres(q, b)
    end

    while true do
        local k
        for i = 1, #nodes do
            if cost[i] and not done[i] and (not k or cost[i] + h[i] < cost[k] + h[k]) then
                k = i
            end
        end

        if not k then
            return
        end

        if k == 2 then
            local via = {}
            while prev[k] ~= 1 do
                k = prev[k]
                table.insert(via, 1, nodes[k])
            end

            return via, cost[2]
        end

        done[k] = true
        for i, q in ipairs(nodes) do
            if not done[i] then
                local d = cost[k] + metres(nodes[k], q)
                if (not cost[i] or d < cost[i]) and visible(nodes[k], q) then
                    cost[i], prev[i] = d, k
                end
            end
        end
    end
end

-- Build route pools for the enabled flight categories.
local function routes(c, pools, verbose)
    local plans = { inbound = {}, outbound = {}, domestic = {}, flyover = {} }
    local summary = {}
    local total, eligible = 0, 0

    -- Check endpoint pairs against distance and clearance rules.
    local function evaluate(kind, origins, destinations)
        local rules = c.flightTypes[kind]
        if not rules.enabled and not (kind == "domestic" and c.scheduledFlightsEnabled) then
            if verbose then
                info("Routes " .. kind .. " disabled")
            end

            return
        end

        local tested, short, long, blocked, valid = 0, 0, 0, 0, 0
        for _, a in ipairs(origins) do
            for _, b in ipairs(destinations) do
                if a ~= b then
                    tested = tested + 1
                    local dx, dy = b.x - a.x, b.y - a.y
                    local length2 = dx * dx + dy * dy
                    local distance = math.sqrt(length2) / NM
                    local nearest, gap = nil, math.huge
                    local hits = {}
                    for _, zone in ipairs(pools.avoid) do
                        local d = margin(a, dx, dy, length2, zone)
                        if d < gap then
                            nearest, gap = zone.name, d
                        end

                        if d <= 0 then
                            hits[#hits + 1] = zone.name
                            zone.intersections = zone.intersections + 1
                        end
                    end

                    local result
                    if length2 == 0 or distance < rules.minDistanceNm then
                        short = short + 1
                        result = "short"
                    elseif distance > rules.maxDistanceNm then
                        long = long + 1
                        result = "long"
                    else
                        local via, length = path(a, b, pools.avoid)
                        if via then
                            plans[kind][#plans[kind] + 1] =
                                { a = a, b = b, d = length / NM, kind = kind, via = via }
                            valid = valid + 1
                            result = #via == 0 and "clear"
                                or string.format("detour turns=%d flownNm=%.3f", #via, length / NM)
                        else
                            blocked = blocked + 1
                            result = "blocked"
                        end
                    end

                    if verbose and c.debug then
                        local near = nearest and string.format(" nearest=%s marginNm=%.3f", nearest, gap / NM)
                            or ""
                        local conflicts = #hits > 0 and (" intersects=" .. table.concat(hits, ",")) or ""
                        info(
                            string.format(
                                "Route %s %s -> %s distanceNm=%.3f %s%s%s",
                                kind,
                                a.name,
                                b.name,
                                distance,
                                result,
                                near,
                                conflicts
                            )
                        )
                    end
                end
            end
        end

        total, eligible = total + tested, eligible + valid
        summary[#summary + 1] = string.format(
            "Routes %s tested=%d short=%d long=%d blocked=%d clear=%d",
            kind,
            tested,
            short,
            long,
            blocked,
            valid
        )
        if verbose and valid == 0 then
            warn("No safe route for " .. kind)
        end
    end

    evaluate("inbound", pools.inbound, pools.airports)
    evaluate("outbound", pools.airports, pools.outbound)
    evaluate("domestic", pools.airports, pools.airports)
    evaluate("flyover", pools.inbound, pools.outbound)
    if not verbose then
        if not coalition then
            info(string.format("Route scan complete: tested=%d clear=%d", total, eligible))
        end

        return plans
    end

    for _, msg in ipairs(summary) do
        info(msg)
    end

    for _, zone in ipairs(pools.avoid) do
        info(
            string.format(
                "Avoidance %s x=%.1f z=%.1f "
                    .. (zone.vertices and "boundingRadiusNm" or "effectiveRadiusNm")
                    .. "=%.3f intersectionsAllDistances=%d",
                zone.name,
                zone.x,
                zone.y,
                zone.buffer / NM,
                zone.intersections
            )
        )
    end

    info(string.format("Route scan complete: tested=%d clear=%d", total, eligible))
    return plans
end

-- Neutral flights may depart from and land at any uncontested airfield.
local function canUseField(side, owner)
    return (owner == 0 or owner == 1 or owner == 2)
        and (owner == 0 or owner == side or side == 0)
end

-- Find a country assigned to the neutral coalition.
local function neutralProxy()
    for _, key in ipairs({ "UN_PEACEKEEPERS", "CJTF_NEUTRAL" }) do
        local n = country.id[key]
        if n then
            local ok, side = pcall(coalition.getCountryCoalition, n)
            if ok and side == 0 then
                return key
            end
        end
    end
end

-- Resolve fleet liveries into spawnable country and coalition choices.
local function identities(c)
    local result = {}
    for _, f in ipairs(c.fleet) do
        for _, id in ipairs(f.liveries) do
            local nation = AirTrafficData.liveryCountry(f.type, id, country.id, neutralProxy)
            local n = nation and country.id[nation]
            local ok, side
            if n then
                ok, side = pcall(coalition.getCountryCoalition, n)
            end

            local label = f.type .. " / " .. id .. " country=" .. tostring(nation)
            if n and ok and number(side, 0, 2, true) then
                result[#result + 1] = { f = f, id = id, n = n, nation = nation, side = side }
                info("Livery " .. label .. " side=" .. side)
            else
                warn("Skipped unresolved livery " .. label)
            end
        end
    end

    return result
end

-- Routes have already passed the distance and avoidance tests.
local function access(plans, airports, choices, state)
    local owners, bySide = {}, {}
    for _, a in ipairs(airports) do
        local ok, s = pcall(function()
            return Airbase.getByName(a.name):getCoalition()
        end)
        owners[a] = ok and number(s, 0, 2, true) and s or -1
    end

    local ownersChanged = not state.owners
    local changed = state.previous ~= plans
    for a, s in pairs(owners) do
        if not state.owners or state.owners[a] ~= s then
            changed = true
            ownersChanged = true
        end
    end

    if not changed then
        return state.routes
    end

    state.previous, state.owners = plans, owners
    for _, choice in ipairs(choices) do
        local side = choice.side
        if not bySide[side] then
            -- Check access for this flight coalition.
            local function allowed(a)
                return canUseField(side, owners[a])
            end

            local accepted, seen = {}, {}
            bySide[side] = accepted
            for _, a in ipairs(airports) do
                if ownersChanged then
                    info(
                        "Airfield "
                            .. a.name
                            .. " owner="
                            .. owners[a]
                            .. " side="
                            .. side
                            .. " departure="
                            .. (allowed(a) and "allow" or "block")
                            .. " arrival="
                            .. (allowed(a) and "allow" or "block")
                    )
                end
            end

            for _, kind in ipairs({ "outbound", "domestic", "inbound" }) do
                local list = plans[kind]
                for _, route in ipairs(list) do
                    local selected = route
                    if kind ~= "inbound" and not allowed(route.a) then
                        selected = nil
                    elseif kind ~= "outbound" and not allowed(route.b) then
                        selected = nil
                        for _, other in ipairs(list) do
                            if
                                other.a == route.a
                                and allowed(other.b)
                                and (not selected or other.d < selected.d)
                            then
                                selected = other
                            end
                        end

                        if ownersChanged then
                            info(
                                "Diversion side="
                                    .. side
                                    .. " "
                                    .. route.a.name
                                    .. " -> "
                                    .. route.b.name
                                    .. " alternate="
                                    .. (selected and selected.b.name or "none")
                            )
                        end
                    end

                    if selected and not seen[selected] then
                        seen[selected] = true
                        accepted[#accepted + 1] = selected
                    end
                end
            end

            if ownersChanged then
                info("Airfield routes side=" .. side .. " eligible=" .. #accepted)
            end
        end
    end

    return bySide
end

-- Check the spawn area for nearby aircraft.
local function separated(c, p)
    local clear = true
    local radius = math.max(c.minSpawnSeparationNm, c.avoidNearbyPlayers and c.minPlayerDistanceNm or 0) * NM
    if radius == 0 then
        return true
    end

    local box = {
        min = { x = p.x - radius, y = -1000, z = p.y - radius },
        max = {
            x = p.x + radius,
            y = 100000,
            z = p.y + radius,
        },
    }
    world.searchObjects(Object.Category.UNIT, { id = world.VolumeType.BOX, params = box }, function(u)
        local player = c.avoidNearbyPlayers and u:getPlayerName()
        if player or u:inAir() then
            local q = u:getPoint()
            local limit = math.max(c.minSpawnSeparationNm, player and c.minPlayerDistanceNm or 0) * NM
            if (p.x - q.x) ^ 2 + (p.y - q.z) ^ 2 < limit ^ 2 then
                clear = false
                return false
            end
        end

        return true
    end)
    return clear
end

-- Draw one entry using its relative weight.
local function pick(list, weight)
    local total = 0
    for _, v in ipairs(list) do
        total = total + weight(v)
    end

    local roll = math.random() * total
    for _, v in ipairs(list) do
        roll = roll - weight(v)
        if roll <= 0 then
            return v
        end
    end
end

-- Read the current airfield coalition.
local function owner(a)
    local base = Airbase.getByName(a.name)
    return base and base:getCoalition()
end

-- Check whether this coalition may use the field.
local function friendly(a, side)
    return canUseField(side, owner(a))
end

-- Build a cruise waypoint using metres and metres per second.
local function waypoint(p, alt, speed)
    return {
        x = p.x,
        y = p.y,
        alt = alt,
        alt_type = "BARO",
        speed = speed,
        speed_locked = true,
        action = "Turning Point",
        type = "Turning Point",
        task = { id = "ComboTask", params = { tasks = {} } },
    }
end

-- Convert the last waypoint to a landing when an airfield is present.
local function destination(b, alt, speed)
    local wp = waypoint(b, alt, speed)
    if b.base then
        wp.action, wp.type, wp.airdromeId, wp.alt = "Landing", "Land", b.base:getID(), b.elevation
    end

    return wp
end

-- Installed CAM 2.5.6 wing_span and length in metres, not real-world specifications.
local dimensions = {
    A_320 = { 35.8, 37.57 },
    A_330 = { 60.3, 63.67 },
    A_380 = { 56.4, 54.1 },
    B_727 = { 28.88, 35.5 },
    B_737 = { 28.88, 35.5 },
    B_747 = { 56.4, 54.1 },
    B_757 = { 38, 47.3 },
    DC_10 = { 50.39, 55.35 },
    Cessna_210N = { 11.2, 8.59 },
}
-- 150 nautical miles. All route geometry below is in metres.
local rotorLimit = 150 * NM

-- Read rotorcraft classification from the embedded catalogue.
local function helicopter(f)
    local a = AirTrafficData.aircraft[f.type]
    return a and a.kind == "helicopter"
end

-- Include distance already flown when checking a helicopter reroute.
local function withinLimit(f, length)
    return not f.rotor or (f.travelled or 0) + length <= rotorLimit
end

-- Sum all legs through the planned turns.
local function legLength(start, via, goal)
    local total = 0
    for _, q in ipairs(via) do
        total = total + metres(start, q)
        start = q
    end

    return total + metres(start, goal)
end

-- AIRFIELDS AND PARKING -------------------------------------------------

-- Check runway and parking constraints for the selected aircraft.
local function compatible(a, f, runway)
    local size = dimensions[f.type]
    if not size then
        return false
    end

    if helicopter(f) then
        return a.scan and a.scan.rotor == true and not a.scan.blocked[f.type] or false
    end

    -- Enforce the same Large cutoff on arrivals, diversions and runway starts.
    local scan = AirTrafficData.airportScan
    local extent = (scan and scan.sizes and scan.sizes[f.type]) or size
    if math.max(extent[1], extent[2]) > 50 and (not a.scan or (a.scan.runwayM or 0) <= 3000) then
        return false
    end

    if a.scan then
        -- A runway start can bypass parking constraints only.
        if a.scan.heli or (a.scan.short and a.scan.short[f.type]) then
            return false
        end

        if not runway and a.scan.blocked[f.type] then
            return false
        end
    end

    -- Herat has no guaranteed widebody parking for arrivals or taxi starts.
    if
        (a.name == "Herat" or a.name == "Mosul International Airport")
        and not runway
        and (size[1] > 40 or size[2] > 40)
    then
        return false
    end

    -- Syria runway 29: multiple failed taxi path searches for 56.4 m aircraft.
    if a.name == "Paphos" and (size[1] > 38 or size[2] > 47.3) then
        return false
    end

    return true
end

-- Apply arrival restrictions even when runway starts are allowed.
local function arrivalOK(a, f)
    -- Short-runway rollout failures. Keep Medium departure rules unchanged.
    if
        (f.type == "B_727" or f.type == "B_737" or f.type == "B_757")
        and (not a.scan or (a.scan.runwayM or 0) < 3000)
    then
        return false
    end

    if helicopter(f) then
        return compatible(a, f)
    end

    -- Two A330 arrivals were removed by DCS on taxi-in with no parking.
    if a.name == "Kandahar" and f.type == "A_330" then
        return false
    end

    local size = dimensions[f.type]
    if a.name == "Sharm El Sheikh International Airport" and size and size[1] > 40 then
        return false
    end

    return a.name ~= "Tbilisi-Lochini" and a.name ~= "Kirkuk International Airport" and compatible(a, f)
end

-- Check the stand footprint for nearby objects.
local function vacant(a, p, f)
    local size = dimensions[f.type]
    local radius = 0.5 * math.sqrt(size[1] ^ 2 + size[2] ^ 2) + 4
    local range = radius + 60
    local box = {
        min = { x = p.x - range, y = a.elevation - 100, z = p.y - range },
        max = { x = p.x + range, y = a.elevation + 100, z = p.y + range },
    }
    local ok = true

    -- Test each nearby object against the parking clearance radius.
    local function inspect(o)
        if o.inAir and o:inAir() then
            return true
        end

        local q = o:getPoint()
        local other = dimensions[o:getTypeName()]
        local limit = radius + (other and 0.5 * math.sqrt(other[1] ^ 2 + other[2] ^ 2) or 15)
        if (p.x - q.x) ^ 2 + (p.y - q.z) ^ 2 < limit ^ 2 then
            ok = false
            return false
        end

        return true
    end

    for _, category in ipairs({ Object.Category.UNIT, Object.Category.STATIC }) do
        world.searchObjects(category, { id = world.VolumeType.BOX, params = box }, inspect)
        if not ok then
            return false
        end
    end

    return true
end

-- Match by road index, checking coordinates where the map provides them.
local function standData(a, slot)
    local data = a.scan and a.scan.stands
    if not data then
        return
    end

    local function near(d)
        return d.x and d.y and (d.x - slot.x) ^ 2 + (d.y - slot.y) ^ 2 <= 25
    end

    local d = data[slot.index]
    if d and (not d.x or not d.y or near(d)) then
        return d
    end

    local match
    for _, candidate in pairs(data) do
        if near(candidate) then
            if match then
                return
            end

            match = candidate
        end
    end

    return match
end

-- Return nil for incomplete maps. Reject any known dimension or role conflict.
local function standFit(d, f)
    if not d then
        return nil
    end

    local role = d.plane
    if helicopter(f) then
        role = d.rotor
    end

    local scan = AirTrafficData.airportScan
    local size = (scan and scan.sizes and scan.sizes[f.type]) or dimensions[f.type]
    local known = role == 1
    for i, key in ipairs({ "w", "l", "h" }) do
        local limit = d[key]
        if not limit or limit <= 0 or not size or not size[i] then
            known = false
        elseif size[i] >= limit then
            return false
        end
    end

    if role == 0 then
        return false
    end

    return known or nil
end

-- Prefer verified stands. Use legacy parking only when none can be measured.
local function eligible(raw, f, airport)
    local fits, unknown, rejected = {}, {}, 0
    for _, slot in ipairs(raw or {}) do
        local fit = standFit(slot.data, f)
        if fit then
            fits[#fits + 1] = slot
        elseif fit == nil then
            unknown[#unknown + 1] = slot
        else
            rejected = rejected + 1
        end
    end

    -- Occupying the last known stand must not unlock unverified spaces.
    local measured = airport and airport.measured and airport.measured[f.type]
    if not measured and #fits + rejected == 0 then
        return unknown, #unknown, rejected
    end

    return fits, #unknown, rejected
end

-- Read eligible DCS stands or helicopter pads.
local function slots(a, free, rotor)
    local list = {}
    for _, s in ipairs(a.base:getParking(free) or {}) do
        local usable = s.Term_Type == 104 or (rotor and (s.Term_Type == 40 or s.Term_Type == 72))
        if usable and (not free or not s.TO_AC) and s.vTerminalPos and s.Term_Index then
            local slot = { index = s.Term_Index, x = s.vTerminalPos.x, y = s.vTerminalPos.z }
            a.standData = a.standData or {}
            if a.standData[slot.index] == nil then
                a.standData[slot.index] = standData(a, slot) or false
            end

            slot.data = a.standData[slot.index]
            list[#list + 1] = slot
        end
    end

    return list
end

-- DCS Term_Index, not the painted apron number.
local restrictedStands = {
    ["Erbil International Airport"] = 79,
    ["Tabuk"] = 181, -- stand 153. Stand 138 (index 186) also lacks a widebody path.
    ["Borg El Arab International Airport"] = 89,
}

-- Select a permitted start mode and unoccupied stand.
local function stand(a, c, f, available, reserved)
    local options = {}
    if c.startOptions.runway and not helicopter(f) then
        options[1] = { mode = "runway", x = a.x, y = a.y }
    end

    -- A physical fit alone cannot guarantee a usable taxi route.
    local restricted = not compatible(a, f)
    if not restricted and #available > reserved and (c.startOptions.hot or c.startOptions.cold) then
        for _, p in ipairs(available) do
            if
                not (
                    (p.index == restrictedStands[a.name] or (a.name == "Tabuk" and p.index == 186))
                    and dimensions[f.type][1] > 40
                ) and vacant(a, p, f)
            then
                for _, mode in ipairs({ "hot", "cold" }) do
                    if c.startOptions[mode] then
                        options[#options + 1] = { mode = mode, index = p.index, x = p.x, y = p.y }
                    end
                end

                break
            end
        end
    end

    if #options > 0 then
        return options[math.random(#options)]
    end
end

-- Use route speeds in m/s. DCS retains control of flare and touchdown.
local function arrivalSpeed(cruise, range)
    local nm = range / NM
    local limit = nm <= 4 and 165
        or nm <= 8 and 185
        or nm <= 15 and 210
        or nm <= 25 and 240
        or nm <= 35 and 275
        or nm <= 70 and 320
    return limit and math.min(cruise, limit * NM / 3600) or cruise
end

-- Match the runway centreline at touchdown, then keep that direction until taxi.
local function rolloutSample(f, name, now, vel, speed)
    local pos = f.pos
    if not f.roll then
        local best, score
        for _, r in ipairs(f.b.scan and f.b.scan.runways or {}) do
            local dx, dy = r[3] - r[1], r[4] - r[2]
            local length = math.sqrt(dx * dx + dy * dy)
            if length > 0 and speed > 1 then
                local ux, uy = dx / length, dy / length
                local alignment = (vel.x * ux + vel.z * uy) / speed
                local x, y = pos.x - r[1], pos.y - r[2]
                local across = math.abs(x * uy - y * ux)
                local along = x * ux + y * uy
                local cost = across + 500 * (1 - math.abs(alignment))
                if
                    across < 100
                    and along >= -100
                    and along <= length + 100
                    and math.abs(alignment) > 0.9
                    and (not score or cost < score)
                then
                    score = cost
                    local sign = alignment > 0 and 1 or -1
                    best = {
                        x = sign > 0 and r[3] or r[1],
                        y = sign > 0 and r[4] or r[2],
                        ux = sign * ux,
                        uy = sign * uy,
                        length = length,
                    }
                end
            end
        end

        f.roll = best or {}
        f.roll.start = pos
        f.roll.initial = speed
    end

    local r = f.roll
    local distance = metres(r.start, pos)
    local left = r.ux and ((r.x - pos.x) * r.ux + (r.y - pos.y) * r.uy)
    local decel = distance > 10 and (r.initial ^ 2 - speed ^ 2) / (2 * distance)
    local stop = decel and decel > 0.1 and speed ^ 2 / (2 * decel)
    local function number(n)
        return n and string.format("%.1f", n) or "unknown"
    end
    f.rollDetail = string.format(
        "runwayM=%s travelledM=%.0f remainingM=%s avgDecelMps2=%s estimatedStopM=%s estimatedRequiredM=%s",
        number(r.length),
        distance,
        number(left),
        number(decel),
        number(stop),
        number(left and stop and r.length - left + stop)
    )
    if
        not r.nextLog
        or now >= r.nextLog
        or speed <= 30 * NM / 3600
        or (left and left <= 0 and not r.over)
    then
        info(
            string.format(
                "Runway rollout %s airport=%s groundKt=%.1f %s",
                name,
                f.b.name,
                speed * 3600 / NM,
                f.rollDetail
            )
        )
        r.nextLog = now + 3
        r.over = left and left <= 0
    end
end

-- Append detours followed by the destination.
local function finishRoute(points, via, b, alt, speed, name, rotor)
    for i, q in ipairs(via) do
        points[#points + 1] = waypoint(q, alt, speed)
        info(string.format("Detour %s turn=%d x=%.1f z=%.1f", name, i, q.x, q.y))
    end

    -- Keep the last cruise fix on the cleared leg. Allow roughly three degrees
    -- of descent plus ten miles for approach setup, even at high cruise levels.
    if b.base and not rotor then
        local last = points[#points]
        local length = metres(last, b)
        local height = math.max(0, alt - (b.elevation or 0))
        local remaining = math.max(20 * NM, height / 0.052 + 10 * NM)
        if length > remaining + 5 * NM then
            local fraction = remaining / length
            local fix = { x = b.x + (last.x - b.x) * fraction, y = b.y + (last.y - b.y) * fraction }
            points[#points + 1] = waypoint(fix, alt, speed)
            info(string.format("Cruise fix %s remainingNm=%.1f altitudeM=%.0f", name, remaining / NM, alt))
        end

        -- Build the descent backwards so each earlier fix clears the next
        -- segment's terrain. Only insert points on the already cleared final leg.
        local stages = {}
        local field = b.elevation or 0
        local floor = field
        local previous = 5
        for _, stage in ipairs({ { 9, 185 }, { 15, 210 }, { 25, 240 }, { 40, 275 }, { 60, 320 } }) do
            local mile = stage[1]
            local range = mile * NM
            if range + 3 * NM < math.min(length, remaining) and height > 900 then
                local fraction = range / length
                local fix = { x = b.x + (last.x - b.x) * fraction, y = b.y + (last.y - b.y) * fraction }
                floor = math.max(floor, field + range * 0.048)
                if land and land.getHeight then
                    for sample = previous, mile, 0.5 do
                        local t = sample * NM / length
                        local ground = land.getHeight({
                            x = b.x + (last.x - b.x) * t,
                            y = b.y + (last.y - b.y) * t,
                        })
                        floor = math.max(floor, ground + 450)
                    end
                end

                local target = math.min(alt, floor)
                local limit = math.min(speed, stage[2] * NM / 3600)
                stages[#stages + 1] = waypoint(fix, target, limit)
                info(
                    string.format(
                        "Approach fix %s rangeNm=%d altitudeM=%.0f targetKt=%.0f",
                        name,
                        mile,
                        target,
                        limit * 3600 / NM
                    )
                )
                previous = mile
            end
        end

        for i = #stages, 1, -1 do
            points[#points + 1] = stages[i]
        end
    end

    points[#points + 1] = destination(b, alt, b.base and not rotor and arrivalSpeed(speed, 0) or speed)
end

-- Allocate by numeric tuple and retain the internal group ID separately.
local families = { "Enfield", "Springfield", "Uzi", "Colt", "Dodge", "Ford", "Chevy", "Pontiac" }

-- Reserve existing radio callsigns before allocating new ones.
local function callsignPool(m)
    local used, cursor = {}, 0
    local capacity = #families * 81
    for _, side in pairs(m.coalition or {}) do
        for _, nation in pairs(side.country or {}) do
            for _, category in ipairs({ "plane", "helicopter" }) do
                for _, group in pairs((nation[category] or {}).group or {}) do
                    for _, u in pairs(group.units or {}) do
                        local cs = u.callsign
                        if type(cs) == "table" then
                            if cs.name then
                                used[cs.name] = true
                            end

                            if families[cs[1]] and cs[2] and cs[3] then
                                used[families[cs[1]] .. cs[2] .. cs[3]] = true
                            end
                        end
                    end
                end
            end
        end
    end

    -- Find the next unused callsign tuple.
    local function nextFree()
        for i = 1, capacity do
            local n = cursor
            cursor = (cursor + 1) % capacity
            local family = n % #families + 1
            local flight = math.floor(n / #families) % 9 + 1
            local member = math.floor(n / (#families * 9)) + 1
            local label = families[family] .. flight .. member
            if not used[label] then
                return { family, flight, member, name = label }
            end
        end
    end

    return used, nextFree
end

-- TRAFFIC SCHEDULER -----------------------------------------------------

-- Each flight keeps its channel. Only its transmitting airfield changes.
local hubRadius = 75 * NM
local reuseDistance = 125 * NM

local function makeHubs(airports, frequencies)
    local hubs, channels = {}, {}
    for i, mhz in ipairs(frequencies) do
        channels[i] = { id = i, mhz = mhz, stations = {}, active = {} }
    end
    for _, a in ipairs(airports) do
        hubs[#hubs + 1] = {
            field = a,
            stations = {},
            source = { x = a.x, y = (a.elevation or 0) + 120, z = a.y },
        }
    end
    table.sort(hubs, function(a, b) return a.field.name < b.field.name end)
    return hubs, channels
end

-- Allocate a timer only when a channel is used at this airfield.
local function stationFor(hub, channel)
    local station = hub.stations[channel.id]
    if not station then
        station = { mhz = channel.mhz, field = hub.field, source = hub.source, count = 0, farthestNm = 0 }
        station.name = "ATM_Custom_" .. channel.id .. "_" .. (#channel.stations + 1)
        hub.stations[channel.id] = station
        table.insert(channel.stations, station)
    end
    return station
end

-- A ten-mile advantage prevents rapid handovers near a sector boundary.
local function servingHub(hubs, pos, current)
    local best, range = nil, hubRadius
    for _, hub in ipairs(hubs) do
        local d = metres(pos, hub.field)
        if d <= range and (not best or d < range) then
            best, range = hub, d
        end
    end

    if current then
        local old = metres(pos, current.field)
        if old <= hubRadius and old <= range + 10 * NM then
            return current
        end
    end

    return best
end

-- Count each live, non-parked flight once. Never change the player's radios.
local function updateHubs(hubs, live, now)
    for _, hub in ipairs(hubs) do
        for _, station in pairs(hub.stations) do
            station.count, station.farthestNm = 0, 0
        end
    end
    for name, f in pairs(live) do
        local hub
        if f.pos and f.phase ~= "parked" and not f.removing then
            hub = servingHub(hubs, f.pos, f.hub)
        end

        if f.hub ~= hub then
            local previous = f.hub
            f.hub = hub
            info(
                string.format(
                    "Radio handover %s from=%s to=%s oldNm=%.2f newNm=%.2f targetMHz=%.3f",
                    name,
                    previous and previous.field.name or "none",
                    hub and hub.field.name or (f.phase == "parked" and "parked" or "outside coverage"),
                    previous and f.pos and metres(f.pos, previous.field) / NM or -1,
                    hub and metres(f.pos, hub.field) / NM or -1,
                    f.frequency
                )
            )
        end

        if hub then
            local station = stationFor(hub, f.channel)
            station.count = station.count + 1
            station.farthestNm = math.max(station.farthestNm, metres(f.pos, hub.field) / NM)
        end
    end
end

-- Share one shuffled deck across all channels. A clip stays reserved until it ends.
local function startRadio(c, channels)
    if not c.playCustomRadioAudio then
        return
    end
    local clips = AirTrafficData.radioClips or {}
    if #clips == 0 or not trigger.action or not trigger.action.radioTransmission then
        warn("Custom radio unavailable. Save the mission with Air Traffic Manager open.")
        return
    end

    local bands = AirTrafficData.radioBands
    for _, band in ipairs(bands) do
        local lo, hi = c[band.key .. "Min"] or band.low, c[band.key .. "Max"] or band.high
        if not number(lo, 1, 3600, true) or not number(hi, lo, 3600, true) then
            warn("Invalid custom radio intervals for " .. band.label)
            return
        end
    end

    local deck, busy = {}, {}
    local previous
    local function draw(now)
        if #deck == 0 then
            for i = 1, #clips do
                local j = math.random(i)
                deck[i] = deck[j]
                deck[j] = i
            end
        end

        for j = #deck, 1, -1 do
            local i = deck[j]
            if now >= (busy[i] or 0) and (i ~= previous or #clips == 1 or #deck == 1) then
                previous = table.remove(deck, j)
                return i
            end
        end

        return nil
    end

    local function gap(band)
        local low = c[band.key .. "Min"] or band.low
        local high = c[band.key .. "Max"] or band.high
        return low + math.random() * (high - low)
    end

    -- Recalculate from the last clip end when traffic crosses a band boundary.
    local function updateTimer(ch, station, now)
        local count = station.count
        if station.lastCount ~= count then
            info(string.format("Radio hub %s frequencyMHz=%.3f flights=%d", station.field.name, ch.mhz, count))
            station.lastCount = count
        end
        if count == 0 then
            station.band, station.due = nil, nil
            return
        end
        for _, band in ipairs(bands) do
            if count <= band.limit then
                if station.band ~= band then
                    station.since = station.band and station.since or math.max(now, station.endsAt or 0)
                    station.band = band
                    station.due = station.since + gap(band)
                end
                return
            end
        end
    end

    info(string.format("Custom radio started clips=%d channels=%d", #clips, #channels))
    -- A playing clip still occupies its area if the last aircraft moves away.
    local function clearToTransmit(ch, candidate)
        for _, other in ipairs(ch.active) do
            if metres(candidate.field, other.field) < reuseDistance then
                return false
            end
        end
        return true
    end

    -- Stagger starts while allowing distant stations to share airtime.
    local nextStart = 0
    return function(now)
        local selected, station
        for _, ch in ipairs(channels) do
            for i = #ch.active, 1, -1 do
                if ch.active[i].endsAt <= now then
                    table.remove(ch.active, i)
                end
            end
            for _, candidate in ipairs(ch.stations) do
                updateTimer(ch, candidate, now)
                if candidate.due and candidate.due <= now and clearToTransmit(ch, candidate)
                    and (not station or candidate.due < station.due) then
                    selected, station = ch, candidate
                end
            end
        end

        if not selected or now < nextStart then
            return
        end
        local id = draw(now)
        if not id then
            return
        end

        local clip = clips[id]
        local duration = clip.ms / 1000
        local delay = gap(station.band)
        busy[id] = now + duration
        station.endsAt, station.since = busy[id], busy[id]
        station.due = busy[id] + delay
        nextStart = now + 1
        local ok, err = pcall(
            trigger.action.radioTransmission,
            clip.file,
            station.source,
            0,
            false,
            math.floor(selected.mhz * 1000000 + 0.5),
            100,
            station.name
        )
        if ok then
            -- Measure before adding this transmitter. Expired clips were removed above.
            local nearest
            for _, other in ipairs(selected.active) do
                local distance = metres(station.field, other.field) / NM
                if not nearest or distance < nearest then
                    nearest = distance
                end
            end
            table.insert(selected.active, station)
            info(
                string.format(
                    "Custom radio channel=%d frequencyMHz=%.3f hub=%s flights=%d clip=%s durationSec=%.2f gapSec=%.2f farthestNm=%.2f concurrent=%d txAltitudeM=%.1f missionTimeSec=%.3f minSeparationNm=%s",
                    selected.id,
                    selected.mhz,
                    station.field.name,
                    station.count,
                    clip.file,
                    duration,
                    delay,
                    station.farthestNm or 0,
                    #selected.active,
                    station.source.y,
                    now,
                    nearest and string.format("%.3f", nearest) or "none"
                )
            )
        else
            warn("Custom radio failed: " .. tostring(err))
        end
    end
end

-- F10 commands identify a group, not the member who opened the menu.
-- Choose the first occupied slot in flight order, including after a respawn.
local function referencePilot(side, id)
    local best, number
    for _, unit in ipairs(coalition.getPlayers(side) or {}) do
        local ok, slot = pcall(function()
            if unit:getGroup():getID() == id then
                return unit:getNumber()
            end
        end)
        if ok and slot and (not number or slot < number) then
            best, number = unit, slot
        end
    end

    if best then
        local p = best:getPoint()
        return { x = p.x, y = p.z }, best:getCallsign() or best:getName()
    end
end

-- DCS map X is grid north. Compare against a point directly north in latitude.
local function northOffset(p)
    -- The mission sandbox uses Vec3 and numeric latitude/longitude returns.
    local toGeo, toMap = coord.LOtoLL, coord.LLtoLO
    ---@cast toGeo fun(point:Vec3):number,number
    ---@cast toMap fun(lat:number,lon:number):Vec3
    local lat, lon = toGeo({ x = p.x, y = 0, z = p.y })
    local north = toMap(lat + 0.01, lon)
    return math.atan2(north.z - p.y, north.x - p.x)
end

local function degrees(angle)
    return math.floor(math.deg(angle) + 0.5) % 360
end

-- Re-read positions on request. Aircraft removed between scheduler ticks are skipped.
local function trafficContact(name, f, origin)
    local unit = f.group:getUnit(1)
    if not unit or not unit:isExist() then
        return
    end
    local pose = unit:getPosition()
    local position = { x = pose.p.x, y = pose.p.z }
    local distance = metres(origin, position)
    if distance > hubRadius then
        return
    end

    return {
        key = name,
        distance = distance,
        position = position,
        altitude = pose.p.y,
        heading = math.atan2(pose.x.z, pose.x.x),
        type = f.v.f.type:gsub("_", ""),
        phase = f.phase or "starting",
    }
end

local function nearestFirst(a, b)
    if a.distance == b.distance then
        if a.key == b.key and a.mhz and b.mhz then return a.mhz < b.mhz end
        return a.key < b.key
    end
    return a.distance < b.distance
end

-- Horizontal range is always nautical miles. Altitude uses the saved editor units.
local function nearbyFlights(live, origin, reference)
    local contacts = {}
    for name, f in pairs(live) do
        if f.phase ~= "parked" and not f.removing then
            local ok, contact = pcall(trafficContact, name, f, origin)
            if ok and contact then
                contacts[#contacts + 1] = contact
            end
        end
    end

    table.sort(contacts, nearestFirst)
    local count = math.min(20, #contacts)
    if count == 0 then
        return { "No civilian traffic within 75 NM of " .. reference }, 0, 0
    end

    local metric = AirTrafficData.airportScan and AirTrafficData.airportScan.metric
    local trueNorth, offset = pcall(northOffset, origin)
    for i = 1, count do
        if trueNorth then
            local ok, north = pcall(northOffset, contacts[i].position)
            trueNorth = ok
            contacts[i].north = north
        end
    end

    local lines = {
        string.format(
            "Traffic within 75 NM of %s | %d of %d | %s",
            reference,
            count,
            #contacts,
            trueNorth and "True" or "Grid"
        ),
        "TYPE   BRG   NM   ALT (" .. (metric and "m" or "ft") .. " MSL)   HDG   PHASE",
    }
    for i = 1, count do
        local item = contacts[i]
        local p = item.position
        local bearing = math.atan2(p.y - origin.y, p.x - origin.x) - (trueNorth and offset or 0)
        local heading = item.heading - (trueNorth and item.north or 0)
        lines[#lines + 1] = string.format(
            "%-8s  %03d   %4.1f   %5.0f   %03d   %s",
            item.type,
            degrees(bearing),
            item.distance / NM,
            item.altitude / (metric and 1 or 0.3048),
            degrees(heading),
            item.phase
        )
    end

    return lines, count, #contacts, contacts
end

-- Each configured frequency appears once, at its closest active transmitter.
local function localFrequencies(hubs, origin, reference)
    local closest, rows = {}, {}
    for _, hub in ipairs(hubs) do
        for _, station in pairs(hub.stations) do
            if station.count > 0 then
                local mhz = station.mhz
                local candidate = {
                    key = hub.field.name, distance = metres(origin, hub.field), mhz = mhz, count = station.count,
                }
                if not closest[mhz] or nearestFirst(candidate, closest[mhz]) then
                    closest[mhz] = candidate
                end
            end
        end
    end

    for _, row in pairs(closest) do
        rows[#rows + 1] = row
    end
    table.sort(rows, nearestFirst)
    local lines = { "Civilian radio | " .. reference .. " | AM MHz / Hub / Distance / Traffic" }
    for _, row in ipairs(rows) do
        lines[#lines + 1] =
            string.format("%.3f  %s  %.1f NM  %d aircraft", row.mhz, row.key, row.distance / NM, row.count)
    end
    if #rows == 0 then
        lines[#lines + 1] = "No active civilian radio hubs"
    end
    return lines, #rows, #rows, rows
end

-- No paging or automatic refresh. Each request replaces the previous report.
local function addReports(side, id, live, hubs, debugRows)
    local menu = missionCommands.addSubMenuForGroup(id, "Air Traffic Manager", nil)
    local function display(radio)
        local origin, reference = referencePilot(side, id)
        if not origin then
            return
        end

        local lines, count, total, details
        if radio then
            lines, count, total, details = localFrequencies(hubs, origin, reference)
        else
            lines, count, total, details = nearbyFlights(live, origin, reference)
        end

        trigger.action.outTextForGroup(id, table.concat(lines, "\n"), 15, true)
        info(
            string.format(
                "F10 report group=%d reference=%s list=%s rows=%d total=%d durationSec=15",
                id,
                reference,
                radio and "frequencies" or "nearby",
                count,
                total
            )
        )

        -- Log exactly the displayed rows, excluding headings and hidden contacts.
        if debugRows then
            for i = 1, count do
                info(
                    string.format(
                        "F10 %s group=%d reference=%s row=%02d %s=%s text=%s",
                        radio and "frequencies" or "nearby",
                        id,
                        reference,
                        i,
                        radio and "hub" or "flight",
                        details[i].key,
                        lines[#lines - count + i]
                    )
                )
            end
        end
    end

    local function show(radio)
        local ok, err = pcall(display, radio)
        if not ok then
            warn("F10 report failed: " .. tostring(err))
        end
    end
    missionCommands.addCommandForGroup(id, "Show Nearby Civilian Traffic", menu, function()
        show(false)
    end)
    missionCommands.addCommandForGroup(id, "Show Local Radio Frequencies", menu, function()
        show(true)
    end)
    return menu
end

-- Discover late joiners and retire menus when the last player leaves a group.
local function flightMenus(live, hubs, debugRows)
    local groups, nextScan = {}, 0
    return function(now)
        if now < nextScan then
            return
        end
        nextScan = now + 5
        local occupied = {}
        for _, side in ipairs({ 1, 2 }) do
            for _, unit in ipairs(coalition.getPlayers(side) or {}) do
                local ok, id = pcall(function()
                    return unit:getGroup():getID()
                end)
                if ok and id then
                    occupied[id] = true
                    if not groups[id] then
                        groups[id] = addReports(side, id, live, hubs, debugRows)
                        info("F10 Air Traffic Manager registered group=" .. id)
                    end
                end
            end
        end
        for id, menu in pairs(groups) do
            if not occupied[id] then
                missionCommands.removeItemForGroup(id, menu)
                groups[id] = nil
            end
        end
    end
end

-- Manage live groups, scheduled bookings and replacement traffic.
local function scheduleTraffic(c, choices, state, airports)
    if _G.AirTrafficManagerR5 then
        return
    end

    -- Use the configured AM pool for hubs and flights outside coverage.
    local channels = { c.radioFrequencyMHz }
    for _, mhz in ipairs(c.additionalRadioMHz or {}) do
        channels[#channels + 1] = mhz
    end

    local live, departures, serial = {}, {}, 0
    local hubs, radioChannels = makeHubs(airports, channels)
    local broadcast = startRadio(c, radioChannels)
    local menus = c.showF10 and missionCommands and trigger.action and flightMenus(live, hubs, c.debug)
    local assigned, nextCall = callsignPool(env.mission)
    local stats = {
        spawned = 0,
        rejected = 0,
        takeoffs = 0,
        landings = 0,
        exits = 0,
        parked = 0,
        failed = 0,
        diverted = 0,
        missed = 0,
    }

    -- Count departures and arrivals competing for parking.
    local function queues(a)
        local out, approach, taxi = 0, 0, 0
        for _, f in pairs(live) do
            if f.a == a and not f.airborne then
                out = out + 1
            end

            if f.b == a then
                if f.landed then
                    taxi = taxi + 1
                else
                    approach = approach + 1
                end
            end
        end

        return out, approach, taxi
    end

    for _, a in ipairs(airports) do
        a.stands = slots(a, false)
        if a.scan and a.scan.rotor then
            a.pads = slots(a, false, true)
        end

        for _, f in ipairs(c.fleet) do
            local raw = helicopter(f) and (a.pads or {}) or a.stands
            local _, unknown, rejected = eligible(raw, f)
            a.measured = a.measured or {}
            a.measured[f.type] = #raw > unknown
            info(
                "Parking policy "
                    .. a.name
                    .. " "
                    .. f.type
                    .. " largeStands="
                    .. #a.stands
                    .. " verified="
                    .. (#raw - unknown - rejected)
                    .. " rejected="
                    .. rejected
                    .. " unknown="
                    .. unknown
                    .. " compatible="
                    .. tostring(compatible(a, f))
                    .. " arrival="
                    .. tostring(arrivalOK(a, f))
            )
        end
    end

    local fleet = {}
    for _, v in ipairs(choices) do
        local ok, d = pcall(Unit.getDescByName, v.f.type)
        if ok and d and d.fuelMassMax and d.fuelMassMax > 0 then
            v.fuel = d.fuelMassMax * 0.6
            fleet[#fleet + 1] = v
        end
    end

    local mode = c.protection or "Realistic"
    info("Protection " .. mode)
    local events = {}
    if world and world.addEventHandler and world.event then
        local handler = {}
        for _, key in ipairs({
            "HIT",
            "KILL",
            "CRASH",
            "DEAD",
            "UNIT_LOST",
            "PILOT_DEAD",
            "REMOVE_UNIT",
            "AI_ABORT_MISSION",
            "ENGINE_STARTUP",
            "ENGINE_SHUTDOWN",
        }) do
            local id = world.event["S_EVENT_" .. key]
            if id then
                events[id] = key
            end
        end

        -- Read a DCS event property safely.
        local function label(obj, method)
            if not obj then
                return
            end

            local ok, value = pcall(function()
                return obj[method](obj)
            end)
            if ok then
                return value
            end
        end

        -- Associate engine and loss events with managed flights.
        local function handle(e)
            if type(e) ~= "table" then
                return
            end

            local kind = events[e.id]
            if not kind then
                return
            end

            local combat = kind == "HIT" or kind == "KILL"
            local victim = e.initiator
            if combat then
                victim = e.target
            end

            local id = label(victim, "getName")
            if type(id) ~= "string" then
                return
            end

            local name = id:match("^(.*)%-1$")
            local f = live[name]
            if not f or f.removing then
                return
            end

            if kind == "ENGINE_STARTUP" or kind == "ENGINE_SHUTDOWN" then
                f.engineEvent = kind
                info(
                    "Engine event "
                        .. name
                        .. " "
                        .. kind
                        .. " airport="
                        .. tostring(f.a.name)
                        .. " elapsedSec="
                        .. math.floor(timer.getTime() - f.start)
                )
                return
            end

            local source = combat and label(e.initiator, "getTypeName") or nil
            if kind == "AI_ABORT_MISSION" then
                f.abort = timer.getTime()
                warn(
                    "AI abort "
                        .. name
                        .. " phase="
                        .. tostring(f.phase)
                        .. " destination="
                        .. f.b.name
                        .. " "
                        .. (f.parkingDetail or "no ground sample")
                )
            end

            f.event = kind
            if combat then
                f.hit = kind .. " by " .. tostring(source or "unknown")
            end

            info(
                "Event "
                    .. name
                    .. " "
                    .. kind
                    .. " phase="
                    .. tostring(f.phase)
                    .. " attacker="
                    .. tostring(source)
                    .. " weapon="
                    .. tostring(label(e.weapon, "getTypeName") or "unknown")
            )
        end

        -- Never propagate a world event or logging failure into DCS.
        local nextWarning, suppressed = 0, 0

        -- Rate-limit event errors and count suppressed messages.
        local function report(err)
            local now = timer.getTime()
            if now < nextWarning then
                suppressed = suppressed + 1
                return
            end

            nextWarning = now + 60
            warn("Event ignored suppressed=" .. suppressed .. " error=" .. tostring(err))
            suppressed = 0
        end

        -- Isolate traffic errors from the simulator event loop.
        function handler:onEvent(e)
            local ok, err = pcall(handle, e)
            if not ok then
                pcall(report, err)
            end
        end

        local ok, err = pcall(world.addEventHandler, handler)
        if not ok then
            warn("Event logging unavailable " .. tostring(err))
        end
    end

    -- Enforce the airfield traffic cap.
    local function busy(a)
        local count = 0
        for _, f in pairs(live) do
            if f.b == a or (f.a == a and not f.airborne) then
                count = count + 1
            end
        end

        return count >= (a.name == "Batumi" and 1 or c.airportMaxActive)
    end

    local a330Shown = false

    -- Choose a feasible route and create one DCS group.
    local function spawn(now, preferred, booking)
        local pools, available, starts = {}, {}, {}
        local parking = {}
        local pads = {}

        -- Cache available parking during this spawn attempt.
        local function free(a, f)
            local rotor = helicopter(f)
            local pool = rotor and pads or parking
            if not pool[a] then
                pool[a] = slots(a, true, rotor)
            end

            return eligible(pool[a], f, a)
        end

        -- Resolve the actual starting position and check separation.
        local function origin(a, f)
            starts[f] = starts[f] or {}
            local starts = starts[f]
            if starts[a] == nil then
                local p = a
                if a.base then
                    if busy(a) or now < (departures[a] or 0) then
                        p = nil
                    else
                        local _, reserved = queues(a)
                        p = stand(a, c, f, free(a, f), reserved)
                    end
                end

                if p then
                    for _, flight in pairs(live) do
                        local q = flight.pos
                        if (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 < (c.minSpawnSeparationNm * NM) ^ 2 then
                            p = nil
                            break
                        end
                    end
                end

                starts[a] = p and separated(c, p) and p or false
            end

            return starts[a]
        end

        -- Build routes for one aircraft and coalition.
        local function candidates(side, f)
            local result = {}
            local rotor = helicopter(f)

            -- Filter one candidate route for the requested flight.
            local function add(r)
                if
                    rotor and (r.kind ~= "domestic" or not r.a.base or not r.b.base or r.d * NM > rotorLimit)
                then
                    return
                end

                if
                    booking
                    and (
                        r.kind ~= "domestic"
                        or r.a.name ~= booking.origin
                        or r.b.name ~= booking.destination
                    )
                then
                    return
                end

                if not booking and not c.flightTypes[r.kind].enabled then
                    return
                end

                if r.a.base and not friendly(r.a, side) then
                    return
                end

                if r.b.base and (not friendly(r.b, side) or busy(r.b)) then
                    return
                end

                if r.a.base and not compatible(r.a, f, c.startOptions.runway) then
                    return
                end

                if r.b.base then
                    local _, reserved = queues(r.b)
                    if not arrivalOK(r.b, f) or #free(r.b, f) <= reserved then
                        return
                    end
                end

                local p = origin(r.a, f)
                if p then
                    local via, length = r.via, r.d * NM
                    if p ~= r.a and not clear(p, via[1] or r.b, state.avoid) then
                        via, length = path(p, r.b, state.avoid)
                    end

                    if not via then
                        return
                    end

                    if rotor then
                        length = legLength(p, via, r.b)
                        if length > rotorLimit then
                            return
                        end
                    end

                    result[r.kind] = result[r.kind] or {}
                    table.insert(result[r.kind], { a = r.a, b = r.b, via = via, d = length / NM })
                end
            end

            if not booking then
                for _, r in ipairs(state.plans.flyover) do
                    add(r)
                end
            end

            for _, r in ipairs(state.routes[side] or {}) do
                add(r)
            end

            return result
        end

        for _, v in ipairs(fleet) do
            v.key = v.f.type .. ":" .. v.side
            if not pools[v.key] then
                pools[v.key] = candidates(v.side, v.f)
            end

            for k in pairs(pools[v.key]) do
                available[k] = available[k] or {}
                table.insert(available[k], v)
            end
        end

        -- Give rotorcraft their fleet share before selecting a flight category.
        -- Each aircraft contributes its weight once, independent of paint count.
        local function selectRoute()
            local rotorcraft, planes, seen = {}, {}, {}
            local rotorWeight, planeWeight = 0, 0
            for _, k in ipairs({ "flyover", "inbound", "outbound", "domestic" }) do
                for _, v in ipairs(available[k] or {}) do
                    if pools[v.key][k] then
                        local rotor = helicopter(v.f)
                        if rotor then
                            rotorcraft[#rotorcraft + 1] = v
                        else
                            planes[k] = planes[k] or {}
                            table.insert(planes[k], v)
                        end

                        if not seen[v.f] then
                            seen[v.f] = true
                            if rotor then
                                rotorWeight = rotorWeight + v.f.weight
                            else
                                planeWeight = planeWeight + v.f.weight
                            end
                        end
                    end
                end
            end

            local kind, choices
            if
                rotorWeight > 0
                and (planeWeight == 0 or math.random() * (rotorWeight + planeWeight) < rotorWeight)
            then
                kind, choices = "domestic", rotorcraft
            else
                local kinds = {}
                for _, k in ipairs({ "flyover", "inbound", "outbound", "domestic" }) do
                    if planes[k] then
                        kinds[#kinds + 1] = k
                    end
                end

                if #kinds == 0 then
                    return
                end

                kind = planes[preferred] and preferred
                    or pick(kinds, function(k)
                        return booking and 1 or c.flightTypes[k].weight
                    end)
                choices = planes[kind]
            end

            local counts = {}
            for _, v in ipairs(choices) do
                counts[v.f] = (counts[v.f] or 0) + 1
            end

            local v = pick(choices, function(x)
                return x.f.weight / counts[x.f]
            end)
            if kind == "flyover" and not a330Shown then
                local large = {}
                for _, choice in ipairs(choices) do
                    if
                        choice.f.type == "A_330"
                        and choice.f.weight > 0
                        and not pools[choice.key].domestic
                        and not pools[choice.key].inbound
                        and not pools[choice.key].outbound
                    then
                        large[#large + 1] = choice
                    end
                end

                if #large > 0 then
                    v = large[math.random(#large)]
                end
            end

            return kind, v
        end

        -- Sample terrain along every leg and add cruise clearance.
        local function terrainFloor(a, b, p, r)
            local floor = math.max(a.elevation or 0, b.elevation or 0) + 300
            local prev = p
            for i = 1, #r.via + 1 do
                local goal = r.via[i] or b
                local steps = math.max(1, math.ceil(metres(prev, goal) / 1000))
                if land and land.getHeight then
                    for k = 0, steps do
                        local t = k / steps
                        floor = math.max(floor, land.getHeight({
                            x = prev.x + (goal.x - prev.x) * t,
                            y = prev.y + (goal.y - prev.y) * t,
                        }) + 300)
                    end
                end

                prev = goal
            end

            return floor
        end

        local kind, v, r, a, b, f, p, rotor, cessna, lo, hi, ceiling, floor
        local failed = 0
        -- Bounded work even if every remaining mountain crossing is too high.
        for attempt = 1, 16 do
            -- Retry the same aircraft and category first, then give others a turn.
            if not v or not pools[v.key][kind] or (attempt - 1) % 4 == 0 then
                kind, v = selectRoute()
            end

            if not v or not kind then
                break
            end

            local routes = pools[v.key][kind]
            local candidate = pick(routes, function(x)
                return (x.a.weight or 1) * (x.b.weight or 1)
            end)
            a, b, f, p = candidate.a, candidate.b, v.f, starts[v.f][candidate.a]
            lo, hi = c.altitudeMinFeet, c.altitudeMaxFeet
            if not f.useGlobalAltitude then
                lo, hi = f.minAltitudeFeet, f.maxAltitudeFeet
            end

            rotor, cessna = helicopter(f), f.type == "Cessna_210N"
            ceiling = cessna and math.min(hi * 0.3048, 8229) or hi * 0.3048
            floor = terrainFloor(a, b, p, candidate)
            if floor <= ceiling and lo * 0.3048 <= ceiling then
                r = candidate
                break
            end

            failed = failed + 1
            if failed == 1 then
                info(
                    string.format(
                        "%s route exceeds configured ceiling %s -> %s requiredM=%.0f ceilingM=%.0f, retrying",
                        f.type,
                        a.name,
                        b.name,
                        floor,
                        ceiling
                    )
                )
            end

            for i, x in ipairs(routes) do
                if x == candidate then
                    table.remove(routes, i)
                    break
                end
            end

            if #routes == 0 then
                pools[v.key][kind] = nil
            end
        end

        if not r then
            if failed > 0 then
                info("Terrain deferred attempts=" .. failed)
            end

            return false
        end

        if failed > 0 then
            info(
                "Terrain retry skipped="
                    .. failed
                    .. " selected="
                    .. f.type
                    .. " "
                    .. a.name
                    .. " -> "
                    .. b.name
            )
        end

        local name
        repeat
            serial = serial + 1
            name = string.format("%s-R5-%03d", c.flightPrefix, serial)
        until not Group.getByName(name) and not Unit.getByName(name .. "-1")
        local speed = f.cruiseSpeedKnots * NM / 3600
        local step = c.altitudeStepFeet
        local alt = math.random(math.ceil(lo / step), math.floor(hi / step)) * step * 0.3048
        alt = math.max(floor, math.min(alt, ceiling))
        if rotor then
            info(string.format("Domestic helicopter %s routeNm=%.2f altitudeM=%.0f", name, r.d, alt))
        elseif c.debug then
            info(string.format("Terrain plan %s floorM=%.0f cruiseM=%.0f", name, floor, alt))
        end

        local aim = r.via[1] or b
        local h = math.atan2(aim.y - p.y, aim.x - p.x)
        local first = waypoint(p, alt, speed)
        first.task.params.tasks[1] = {
            id = "WrappedAction",
            enabled = true,
            auto = false,
            number = 1,
            params = { action = { id = "SetUnlimitedFuel", params = { value = true } } },
        }
        local points = { first }
        if a.base then
            first.alt, first.speed, first.airdromeId = a.elevation, 0, a.base:getID()
            first.action, first.type = "From Parking Area Hot", "TakeOffParkingHot"
            if p.mode == "cold" then
                first.action, first.type = "From Parking Area", "TakeOffParking"
            end

            if p.mode == "runway" then
                first.action, first.type = "From Runway", "TakeOff"
            end

            if b.base and #r.via == 0 then
                points[2] = waypoint({ x = (p.x + b.x) / 2, y = (p.y + b.y) / 2 }, alt, speed)
            end
        end

        finishRoute(points, r.via, b, alt, speed, name, rotor)
        local callsign = nextCall()
        if not callsign then
            warn("Radio callsign pool exhausted. Departure deferred.")
            return false
        end

        local radio = callsign.name
        local hub = servingHub(hubs, p)
        local channel = stats.spawned % #channels + 1
        local frequency = channels[channel]
        local unit = {
            name = name .. "-1",
            type = f.type,
            livery_id = v.id,
            skill = "Excellent",
            x = p.x,
            y = p.y,
            speed = first.speed,
            alt = first.alt,
            alt_type = "BARO",
            heading = h,
            psi = -h,
            parking = p.index,
            onboard_num = string.format("%03d", serial % 1000),
            callsign = callsign,
            payload = { fuel = v.fuel, pylons = {}, chaff = 0, flare = 0, gun = 0 },
        }
        if v.id == "__DCS_DEFAULT__" then
            unit.livery_id = nil
        end

        local data = {
            name = name,
            task = "Transport",
            x = p.x,
            y = p.y,
            units = { unit },
            communication = c.allowRadioChatter,
            frequency = frequency,
            modulation = 0,
            route = { points = points },
        }
        info(
            "Request "
                .. name
                .. " "
                .. kind
                .. " "
                .. f.type
                .. " livery="
                .. v.id
                .. " country="
                .. v.nation
                .. " "
                .. a.name
                .. " -> "
                .. b.name
                .. " start="
                .. (p.mode or "air")
                .. " callsign="
                .. radio
        )
        local group =
            coalition.addGroup(v.n, rotor and Group.Category.HELICOPTER or Group.Category.AIRPLANE, data)
        if not group then
            stats.rejected = stats.rejected + 1
            warn("Spawn rejected " .. name)
            return false
        end

        local fuelOK, fuelErr = pcall(function()
            group:getController():setCommand({ id = "SetUnlimitedFuel", params = { value = true } })
        end)
        if fuelOK then
            info("Unlimited fuel " .. name)
        else
            warn("Unlimited fuel command failed " .. name .. " " .. tostring(fuelErr))
        end

        if mode ~= "Realistic" then
            local ok, err = pcall(function()
                group:getController():setCommand({
                    id = mode == "Protected" and "SetInvisible" or "SetImmortal",
                    params = { value = true },
                })
            end)
            if not ok then
                group:destroy()
                stats.rejected = stats.rejected + 1
                warn("Protection failed " .. name .. " " .. tostring(err))
                return false
            end
        end

        info(
            "Protection "
                .. name
                .. " mode="
                .. mode
                .. " command="
                .. (
                    mode == "Realistic" and "none"
                    or (mode == "Protected" and "SetInvisible" or "SetImmortal")
                )
        )
        if kind == "flyover" and f.type == "A_330" then
            a330Shown = true
        end

        stats.spawned = stats.spawned + 1
        info(
            string.format(
                "Radio %s channel=%d frequencyMHz=%.3f AM chatter=%s",
                name,
                channel,
                frequency,
                tostring(c.allowRadioChatter)
            )
        )
        if a.base then
            info(
                "Departure "
                    .. name
                    .. " airport="
                    .. a.name
                    .. " stand="
                    .. tostring(p.index or "runway")
                    .. " type="
                    .. f.type
            )
        end

        assigned[radio] = true
        live[name] = {
            startMode = p.mode or "air",
            ceiling = ceiling,
            rotor = rotor,
            plannedNm = r.d,
            travelled = 0,
            airDistance = 0,
            departureStand = p.index or p.mode or "air",
            radio = radio,
            hub = hub,
            channel = radioChannels[channel],
            frequency = frequency,
            group = group,
            a = a,
            b = b,
            v = v,
            pos = p,
            kind = kind,
            airborne = not a.base,
            via = r.via,
            leg = 1,
            alt = alt,
            speed = speed,
            start = now,
            log = now,
            last = p,
            moved = now,
            deadline = now + r.d * NM / speed * 3 + 1800,
        }
        if a.base then
            departures[a] = now + c.airportDepartureInterval
        end

        return true
    end

    -- Airborne recovery only. A moving circle can overtake the aircraft.
    -- Permit an outward first leg, never entry into another protected circle.
    local function escape(pos)
        if clear(pos, pos, state.avoid) then
            return pos
        end

        local best, shortest
        for i = 0, 35 do
            local angle = i * math.pi / 18
            local x, y = math.cos(angle), math.sin(angle)
            local distance, ok = 0, true
            for _, z in ipairs(state.avoid) do
                local dx, dy = pos.x - z.x, pos.y - z.y
                if margin(pos, 0, 0, 0, z) <= 0 then
                    local dot = dx * x + dy * y
                    if not z.vertices and dot < 0 then
                        ok = false
                        break
                    end

                    local r = z.buffer + 4 * NM
                    distance = math.max(distance, math.sqrt(dot ^ 2 + r * r - dx * dx - dy * dy) - dot)
                end
            end

            if ok and (not shortest or distance < shortest) then
                for _, z in ipairs(state.avoid) do
                    if margin(pos, 0, 0, 0, z) > 0 then
                        if margin(pos, x * distance, y * distance, distance ^ 2, z) <= 0 then
                            ok = false
                            break
                        end
                    elseif z.vertices then
                        local q = { x = pos.x + x * distance, y = pos.y + y * distance }
                        if margin(q, 0, 0, 0, z) <= 0 then
                            ok = false
                            break
                        end

                        -- Do not escape across another lobe of a concave zone.
                        local previous = margin(pos, 0, 0, 0, z)
                        for step = 1, 32 do
                            local test = {
                                x = pos.x + x * distance * step / 32,
                                y = pos.y + y * distance * step / 32,
                            }
                            local gap = margin(test, 0, 0, 0, z)
                            if gap < previous - 0.01 and gap <= 0 then
                                ok = false
                                break
                            end

                            previous = gap
                        end
                    end
                end

                if ok then
                    best, shortest = { x = pos.x + x * distance, y = pos.y + y * distance }, distance
                end
            end
        end

        return best
    end

    -- Plan a recovery path to the destination.
    local function recoverPath(pos, goal)
        local out = escape(pos)
        if not out then
            return
        end

        local via, length
        if #state.moving > 0 then
            via, length = path(out, goal, state.wide)
        end

        if not via then
            via, length = path(out, goal, state.avoid)
        end

        if via and out ~= pos then
            table.insert(via, 1, out)
            length = length + metres(pos, out)
        end

        return via, length
    end

    -- AIRBORNE RECOVERY -----------------------------------------------------

    -- A replacement task is only a request. Measure the response without
    -- continually restarting DCS's flight plan.
    local function monitorRecovery(f, name, now, p, speed, air)
        local sample = f.response
        if sample and now >= sample.at then
            f.response = nil
            info(
                string.format(
                    "Recovery response %s task=%s elapsedSec=%.0f altM=%.0f deltaAltM=%.0f targetM=%.0f groundKt=%.0f targetKt=%.0f",
                    name,
                    sample.kind,
                    now - sample.start,
                    p.y,
                    p.y - sample.alt,
                    sample.target,
                    speed * 3600 / NM,
                    sample.speed * 3600 / NM
                )
            )
        end

        local watch = f.watch
        if not watch or not air then
            return
        end
        local goal = f.via[f.leg] or f.b
        local distance = metres(f.pos, goal)
        if watch.goal ~= goal or distance < watch.best - NM then
            if watch.goal == goal and not watch.confirmed then
                info(
                    string.format(
                        "Recovery progress %s task=%s gainNm=%.1f deltaAltM=%.0f",
                        name,
                        watch.kind,
                        (watch.best - distance) / NM,
                        p.y - watch.alt
                    )
                )
                watch.confirmed = true
            end
            watch.goal, watch.best, watch.last, watch.warned = goal, distance, now, false
        end

        if watch.kind == "go-around" and (f.via ~= f.circuit or f.leg > #f.via) then
            info("Circuit ended " .. name .. " remainingNm=" .. string.format("%.1f", distance / NM))
            f.watch = nil
            return
        end

        local stalled = now - watch.last
        if stalled >= 120 and not watch.warned then
            warn(
                string.format(
                    "Recovery stalled %s task=%s leg=%d remainingNm=%.1f noProgressSec=%.0f",
                    name,
                    watch.kind,
                    f.leg,
                    distance / NM,
                    stalled
                )
            )
            watch.warned = true
        end

        -- Do not remove a landing aircraft or interrupt a normal approach hold.
        if
            stalled >= 300
            and not f.b.base
            and not f.waitUntil
            and not f.escapeUntil
            and (
                not f.previousField
                or metres(f.pos, f.previousField) > 6 * NM
                or p.y > (f.previousField.elevation or 0) + 600
            )
        then
            return "stalled exit diversion"
        end
    end

    -- A low aircraft may finish its original landing after a diversion order.
    -- Require proximity to a measured runway, not just the airport reference.
    local function originalRunway(f, velocity)
        local field = f.previousField
        if not field or not friendly(field, f.v.side) then
            return
        end
        for _, r in ipairs(field.scan and field.scan.runways or {}) do
            local dx, dy = r[3] - r[1], r[4] - r[2]
            local x, y = f.pos.x - r[1], f.pos.y - r[2]
            local length = math.sqrt(dx * dx + dy * dy)
            if length > 0 then
                local along = (x * dx + y * dy) / length
                local onStrip = along >= -100
                    and along <= length + 100
                    and math.abs(x * dy - y * dx) < 100 * length
                if velocity then
                    local forward = (velocity.x * dx + velocity.z * dy) / length
                    local cross = math.abs(velocity.x * dy - velocity.z * dx) / length
                    local toward = (along < 0 and forward > 0) or (along > length and forward < 0)
                    if
                        (onStrip or toward)
                        and math.abs(x * dy - y * dx) < 250 * length
                        and cross < math.abs(forward) * 0.12
                        and velocity.y <= 1
                    then
                        return field
                    end
                elseif onStrip then
                    return field
                end
            end
        end
    end

    -- Select a suitable alternate or hold until a route opens.
    local function divert(f, u, name, now)
        local best, dist, turns
        for _, a in ipairs(f.b.base and airports or {}) do
            local d = math.sqrt((a.x - f.pos.x) ^ 2 + (a.y - f.pos.y) ^ 2)
            local _, reserved = queues(a)
            if
                a ~= f.b
                and not (f.failedFields and f.failedFields[a.name])
                and arrivalOK(a, f.v.f)
                and #eligible(slots(a, true, f.rotor), f.v.f, a) > reserved
                and friendly(a, f.v.side)
                and not busy(a)
                and (not dist or d < dist)
            then
                local via, length = recoverPath(f.pos, a)
                if via and withinLimit(f, length) and (not dist or length < dist) then
                    best, dist, turns = a, length, via
                end
            end
        end

        if not best and not f.rotor then
            for _, exit in ipairs(state.exits or {}) do
                local via, length = recoverPath(f.pos, exit)
                if via and (not dist or length < dist) then
                    best, dist, turns = exit, length, via
                end
            end
        end

        if not best then
            if f.rotor then
                return "no domestic recovery within 150 NM"
            end

            -- Retain the group and retry after the next zone refresh.
            local out = escape(f.pos)
            if out and out ~= f.pos then
                f.group:getController():setTask({
                    id = "Mission",
                    params = {
                        route = {
                            points = {
                                waypoint(f.pos, f.alt, f.speed),
                                waypoint(out, f.alt, f.speed),
                            },
                        },
                    },
                })
            else
                f.group:getController():setTask({
                    id = "Orbit",
                    params = { pattern = "Circle", point = f.pos, altitude = f.alt, speed = f.speed },
                })
            end

            f.waitUntil = now + 15
            warn("Recovery pending " .. name .. " retry=15s")
            return
        end

        local alt = u:getPoint().y
        local previous = f.b
        local leaving = not f.rotor and previous.base and metres(f.pos, previous) < 35 * NM
        -- Carry the departure speed through subsequent terrain tasks, including exits.
        if leaving then
            f.previousField = previous
            f.speed = math.min(f.speed, 240 * NM / 3600)
        end

        local points = { waypoint(f.pos, alt, f.speed) }
        local recoveryAlt =
            math.max(alt, math.min(f.ceiling, math.max(previous.elevation or 0, best.elevation or 0) + 1500))
        if f.rotor then
            recoveryAlt = math.max(alt, math.min(f.alt, recoveryAlt))
        elseif leaving then
            -- Establish a climb on the verified leg before the long exit segment.
            local goal = turns[1] or best
            local length = metres(f.pos, goal)
            if length > 6 * NM then
                local t = 4 * NM / length
                local climb = { x = f.pos.x + (goal.x - f.pos.x) * t, y = f.pos.y + (goal.y - f.pos.y) * t }
                points[2] = waypoint(climb, math.min(recoveryAlt, alt + 450), f.speed)
            end
        end
        finishRoute(points, turns, best, recoveryAlt, f.speed, name, f.rotor)
        f.via, f.leg = turns, 1
        f.waitUntil = nil
        if not clear(f.pos, f.pos, state.avoid) then
            f.escapeUntil, f.escapePos = now + 15, f.pos
        end

        f.group:getController():setTask({ id = "Mission", params = { route = { points = points } } })
        if not f.rotor then
            f.alt = recoveryAlt
            f.watch = { kind = "diversion", last = now, alt = alt }
            f.response =
                { kind = "diversion", start = now, at = now + 20, alt = alt, target = recoveryAlt, speed = f.speed }
        end
        stats.diverted = stats.diverted + 1
        f.low, f.retry, f.landed, f.parked, f.rearm = nil, nil, nil, nil, nil
        f.unstable, f.circuit, f.lastLimit = nil, nil, nil
        f.misses, f.nextPlan, f.lifted = 0, now + 90, nil
        info("Divert " .. name .. " " .. f.b.name .. " -> " .. best.name)
        f.b, f.deadline = best, now + dist / f.speed * 3 + 1800
    end

    -- Recheck remaining legs against moving hazards.
    local function safeLegs(f, air, name, now, final)
        local retry = f.waitUntil or f.escapeUntil
        if retry and now < retry then
            return true
        end

        local force = f.waitUntil
        -- Continue an outward command while gaining clearance from every
        -- overlapping buffer. Re-evaluate a stalled escape after 15 seconds.
        if air and f.escapePos and not force and f.via[f.leg] then
            local inside, progress = false, true
            local target = f.via[f.leg]
            for _, zone in ipairs(state.avoid) do
                local gap = margin(f.pos, 0, 0, 0, zone)
                if gap <= 0 then
                    inside = true
                    -- Allow a turning aircraft time to align with its outward leg.
                    local turning = f.escapeStart
                        and now - f.escapeStart <= 30
                        and metres(f.pos, target) + 100 < metres(f.escapePos, target)
                        and gap > margin(f.escapePos, 0, 0, 0, zone) - 0.25 * NM
                    if
                        (not turning and gap <= margin(f.escapePos, 0, 0, 0, zone) + 1)
                        or margin(target, 0, 0, 0, zone) <= 0
                    then
                        progress = false
                    end
                elseif not clear(f.pos, target, { zone }) then
                    progress = false
                end
            end

            if inside and progress then
                f.escapeUntil, f.escapePos = now + 15, f.pos
                return true
            end
        end

        f.waitUntil, f.escapeUntil, f.escapePos, f.escapeStart = nil, nil, nil, nil
        if not air then
            return true
        end

        if f.failedFields and f.failedFields[f.b.name] then
            return false
        end

        -- Advance only when the next leg is visible. DCS rounds turns.
        while
            f.via[f.leg]
            and clear(f.pos, f.via[f.leg + 1] or f.b, state.avoid)
            and (
                f.circuit == f.via and metres(f.pos, f.via[f.leg]) < 2 * NM
                or f.circuit ~= f.via
                    and metres(f.pos, f.via[f.leg + 1] or f.b) < metres(f.via[f.leg], f.via[f.leg + 1] or f.b)
            )
        do
            f.leg = f.leg + 1
        end

        local start = f.pos
        local remaining = math.max(300 * f.speed, 10 * NM)
        for i = f.leg, #f.via + 1 do
            local goal = f.via[i] or f.b
            -- A moving obstacle far downroute may have left before arrival.
            -- Check fixed shapes and abrupt jumps over the entire route.
            local distance = metres(start, goal)
            local near = goal
            if remaining > 0 and distance > remaining then
                local t = remaining / distance
                near = { x = start.x + (goal.x - start.x) * t, y = start.y + (goal.y - start.y) * t }
            end

            -- Seek a wider route before the mandatory sweep is threatened.
            -- A blocked optional detour never forces diversion or an escape.
            local precaution = not force
                and not final
                and #state.moving > 0
                and remaining > 0
                and now >= (f.nextPlan or 0)
                and now >= (f.nextProbe or 0)
                and clear(start, near, state.moving)
                and not clear(start, near, state.extra)
            if
                force
                or not clear(start, goal, state.fixed)
                or (remaining > 0 and not clear(start, near, state.moving))
            then
                -- Deferral never covers the next 60 seconds of travel or
                -- a zone already over the aircraft. Never send a low final
                -- back to cruise just to chase a moving detour waypoint.
                local goalNow = f.via[f.leg] or f.b
                local t = math.min(1, math.max(f.speed * 60, 5 * NM) / math.max(1, metres(f.pos, goalNow)))
                local ahead = {
                    x = f.pos.x + (goalNow.x - f.pos.x) * t,
                    y = f.pos.y + (goalNow.y - f.pos.y) * t,
                }
                local urgent = not clear(f.pos, ahead, state.avoid)
                if final and not force then
                    if not clear(f.pos, f.b, state.avoid) then
                        info("Final approach conflict " .. name .. " at " .. f.b.name)
                        return false
                    end

                    return true
                end

                if not force and not urgent and f.nextPlan and now < f.nextPlan then
                    return true
                end

                local via, length = recoverPath(f.pos, f.b)
                if not via or not withinLimit(f, length) then
                    return false
                end

                if not clear(f.pos, f.pos, state.avoid) then
                    f.escapeUntil, f.escapePos = now + 15, f.pos
                    f.escapeStart = now
                    info("Escape " .. name .. " outward leg before destination " .. f.b.name)
                end

                local planned = f.b.base and not f.rotor and arrivalSpeed(f.speed, metres(f.pos, f.b))
                    or f.speed
                local points = { waypoint(f.pos, f.alt, planned) }
                finishRoute(points, via, f.b, f.alt, planned, name, f.rotor)
                f.group:getController():setTask({ id = "Mission", params = { route = { points = points } } })
                f.via, f.leg, f.nextPlan = via, 1, now + 90
                f.deadline = math.max(f.deadline, now + length / f.speed * 3 + 1800)
                info("Replanned " .. name .. " turns=" .. #via)
                return true
            end

            if precaution then
                f.nextProbe = now + 45
                local via, length = path(f.pos, f.b, state.wide)
                if via and withinLimit(f, length) then
                    local planned = f.b.base and not f.rotor and arrivalSpeed(f.speed, metres(f.pos, f.b))
                        or f.speed
                    local points = { waypoint(f.pos, f.alt, planned) }
                    finishRoute(points, via, f.b, f.alt, planned, name, f.rotor)
                    f.group
                        :getController()
                        :setTask({ id = "Mission", params = { route = { points = points } } })
                    f.via, f.leg, f.nextPlan = via, 1, now + 90
                    f.deadline = math.max(f.deadline, now + length / f.speed * 3 + 1800)
                    info("Replanned " .. name .. " turns=" .. #via .. " preventive=true")
                    return true
                end
            end

            remaining = remaining - distance
            start = goal
        end

        return true
    end

    -- Log the closest approach to an avoidance boundary.
    local function reportGap(name, f, event)
        if f.closest then
            info(
                string.format(
                    "Clearance %s %s zone=%s minBoundaryNm=%.3f marginNm=%.3f atSec=%.0f",
                    name,
                    event,
                    f.closest,
                    f.minGap / NM,
                    f.minGap / NM - c.avoidClearanceNm,
                    f.closestAt
                )
            )
        end
    end

    -- Update the minimum observed clearance for this flight.
    local function sampleGap(name, f, now)
        local gap, closest = math.huge, nil
        for _, zone in ipairs(state.avoid) do
            local raw = zone.raw
            if raw.sample and raw.time ~= now then
                raw.time = now
                raw.valid = pcall(raw.sample)
                if not raw.valid and not raw.warned then
                    warn("Clearance unavailable " .. raw.name)
                end

                raw.warned = not raw.valid
            end

            if raw.valid ~= false then
                local d = margin(f.pos, 0, 0, 0, raw)
                if d < gap then
                    gap, closest = d, raw.name
                end
            end
        end

        if not closest then
            return
        end

        if not f.minGap or gap < f.minGap then
            f.minGap, f.closest, f.closestAt = gap, closest, now
        end

        local status = gap <= 0 and "inside" or gap <= c.avoidClearanceNm * NM and "buffer" or "clear"
        if status ~= f.gapStatus or now >= f.nextGap then
            reportGap(name, f, string.format("%s currentZone=%s currentNm=%.3f", status, closest, gap / NM))
            f.gapStatus, f.nextGap = status, now + 120
        end
    end

    -- FLIGHT MONITORING -----------------------------------------------------

    -- Build a climbing circuit on either side of the inbound track. Reject
    -- legs through exclusion zones or terrain instead of issuing a blind turn.
    local function missedRoute(f, p, vel, speed)
        if not land or not land.getHeight then
            return
        end
        local ux, uy = vel.x / speed, vel.z / speed
        local function fix(forward, lateral)
            return {
                x = f.pos.x + NM * (ux * forward - uy * lateral),
                y = f.pos.y + NM * (uy * forward + ux * lateral),
            }
        end

        for _, side in ipairs({ 1, -1 }) do
            local via = { fix(5, 0), fix(6, 5 * side), fix(-9, 5 * side), fix(-10, 0) }
            local target = math.max(p.y + 300, (f.b.elevation or 0) + 900)
            local prev, length, valid = f.pos, 0, true
            for i = 1, #via + 1 do
                local goal = via[i] or f.b
                if not clear(prev, goal, state.avoid) then
                    valid = false
                    break
                end
                local leg = metres(prev, goal)
                local steps = math.ceil(leg / 500)
                for j = 1, steps do
                    local t = j / steps
                    local ground = land.getHeight({
                        x = prev.x + t * (goal.x - prev.x),
                        y = prev.y + t * (goal.y - prev.y),
                    })
                    local height = ground + 300
                    if i == 1 then
                        local climb = leg * t * 0.055
                        if ground + math.min(150, climb) > p.y + climb then
                            valid = false
                            break
                        end
                    elseif i > #via then
                        if ground > (f.b.elevation or 0) + 60 + (1 - t) * leg * 0.04 then
                            valid = false
                            break
                        end
                    end
                    target = math.max(target, height)
                end
                if not valid or target > f.ceiling then
                    valid = false
                    break
                end
                length, prev = length + leg, goal
            end

            if valid then
                return via, target, length
            end
        end
    end

    -- Slow only closing fixed-wing traffic on its last leg. Require consecutive
    -- unstable samples before replacing DCS's landing task.
    local function manageFinal(f, u, name, now, p, vel, speed, d, height)
        local closing = ((f.b.x - f.pos.x) * vel.x + (f.b.y - f.pos.y) * vel.z) / math.max(1, d)
        if
            f.rotor
            or speed < 1
            or not f.b.base
            or f.landed
            or f.rearm
            or f.waitUntil
            or f.escapeUntil
            or f.leg <= #f.via
            or d > 35 * NM
            or closing < speed * 0.65
            or (f.a.base and metres(f.pos, f.a) < 5 * NM)
        then
            f.unstable = nil
            return
        end

        local knots = speed * 3600 / NM
        local target = arrivalSpeed(f.speed, d)
        -- One advisory per decreasing speed band, then leave final to DCS.
        if d > 8 * NM and speed > target + 5 and target < (f.lastLimit or f.speed) then
            local ctrl = f.group:getController()
            if ctrl.setSpeed then
                local ok, err = pcall(ctrl.setSpeed, ctrl, target, false)
                if c.debug or not ok then
                    info(
                        string.format(
                            "Approach speed %s rangeNm=%.1f groundKt=%.0f targetKt=%.0f command=%s",
                            name,
                            d / NM,
                            knots,
                            target * 3600 / NM,
                            ok and "sent" or tostring(err)
                        )
                    )
                end
            end
            f.lastLimit = target
        end

        local fast = knots > (d < 4 * NM and 220 or 260)
        local steep = height < 450 and (vel.y or 0) < -15
        if
            (f.retry and now < f.retry)
            or d > 7 * NM
            or height > 1100
            or height < 35
            or (vel.y or 0) > 2
            or not (fast or steep)
        then
            f.unstable = nil
            return
        end
        if not f.unstable or now - f.unstable > 10 then
            f.unstable = now
            return
        end
        if now - f.unstable < 2 then
            return
        end

        f.unstable = nil
        f.misses = (f.misses or 0) + 1
        stats.missed = stats.missed + 1
        local via, targetAlt, length
        if f.misses == 1 then
            via, targetAlt, length = missedRoute(f, p, vel, speed)
        end
        warn(
            string.format(
                "Unstable approach %s airport=%s groundKt=%.0f verticalMps=%.1f rangeNm=%.2f attempt=%d action=%s",
                name,
                f.b.name,
                knots,
                vel.y or 0,
                d / NM,
                f.misses,
                via and "go-around" or "divert"
            )
        )
        if not via then
            f.failedFields = f.failedFields or {}
            f.failedFields[f.b.name] = true
            return true, divert(f, u, name, now)
        end

        local climbSpeed = math.min(f.speed, 115)
        local points = { waypoint(f.pos, p.y, climbSpeed) }
        finishRoute(points, via, f.b, targetAlt, climbSpeed, name, false)
        f.group:getController():setTask({ id = "Mission", params = { route = { points = points } } })
        f.via, f.leg, f.alt = via, 1, targetAlt
        f.retry, f.rearm, f.low, f.circuit = now + 60, true, nil, via
        f.nextPlan, f.lastLimit = now + 60, nil
        f.watch = { kind = "go-around", last = now, alt = p.y }
        f.response =
            { kind = "go-around", start = now, at = now + 20, alt = p.y, target = targetAlt, speed = climbSpeed }
        f.deadline = math.max(f.deadline, now + length / climbSpeed * 3 + 600)
        return true
    end

    -- Track departure, terrain, approach and landing for one group.
    local function track(name, f, now)
        if not f.group:isExist() then
            return "lost"
        end

        -- During a failed refresh keep existing groups on their last verified routes.
        local u = f.group:getUnit(1)
        if not u or (u.isExist and not u:isExist()) then
            return "unit missing"
        end

        local actual, side, model = u:getCountry(), u:getCoalition(), u:getTypeName()
        if actual ~= f.v.n or side ~= f.v.side or model ~= f.v.f.type then
            return string.format(
                "identity mismatch expected=%s/%s/%s actual=%s/%s/%s",
                f.v.n,
                f.v.side,
                f.v.f.type,
                tostring(actual),
                tostring(side),
                tostring(model)
            )
        end

        local p = u:getPoint()
        local air = u:inAir()
        local pos = { x = p.x, y = p.z }
        if f.rotor then
            local step = metres(f.pos, pos)
            f.travelled = f.travelled + step
            -- Integrate horizontal track between samples, excluding taxi for airborne distance.
            if air or f.lastAir then
                f.airDistance = f.airDistance + step
            end

            f.lastAir = air
            if f.travelled > rotorLimit and not f.landed then
                warn(
                    string.format(
                        "Helicopter range %s plannedNm=%.3f travelledNm=%.3f airborneNm=%.3f limitNm=%.0f",
                        name,
                        f.plannedNm,
                        f.travelled / NM,
                        f.airDistance / NM,
                        rotorLimit / NM
                    )
                )
                return "helicopter 150 NM limit"
            end
        end

        f.pos = pos
        if air then
            sampleGap(name, f, now)
        end

        local vel = u:getVelocity()
        local speed = math.sqrt(vel.x ^ 2 + vel.z ^ 2)
        local d = math.sqrt((p.x - f.b.x) ^ 2 + (p.z - f.b.y) ^ 2)
        if not air and f.airborne and not f.landed and f.previousField then
            local original = originalRunway(f)
            if original then
                info(
                    "Original runway landing "
                        .. name
                        .. " airport="
                        .. original.name
                        .. " assigned="
                        .. f.b.name
                )
                f.b, f.previousField, f.watch, f.response = original, nil, nil, nil
                f.failedFields, f.via, f.leg = nil, {}, 1
                d = metres(f.pos, original)
            end
        end

        if f.previousField and metres(f.pos, f.previousField) > 35 * NM then
            f.previousField = nil
        end
        local recoveryEnd = monitorRecovery(f, name, now, p, speed, air)
        if recoveryEnd then
            return recoveryEnd
        end
        if
            f.watch
            and f.watch.kind == "go-around"
            and now - f.watch.last >= 180
            and air
            and d > 6 * NM
            and not f.waitUntil
            and not f.escapeUntil
        then
            f.watch = nil
            f.failedFields = f.failedFields or {}
            f.failedFields[f.b.name] = true
            return divert(f, u, name, now)
        end
        local height = p.y - (f.b.elevation or 0)

        -- Report a flight phase transition once.
        local function phase(label)
            if f.phase ~= label then
                info(
                    string.format(
                        "Phase %s %s elapsed=%.0fs groundKt=%.1f",
                        name,
                        label,
                        now - f.start,
                        speed * 3600 / NM
                    )
                )
                f.phase = label
            end
        end

        if air or speed > 0.5 then
            f.stopped = nil
        else
            f.stopped = f.stopped or now
        end

        local stationary = f.stopped and now - f.stopped or 0
        if f.a.base and not f.airborne and (air or now >= (f.nextDepartureLog or 0)) then
            local elapsed = now - f.start
            local state = air and "lifted" or speed > 0.5 and "moving" or "stationary"
            info(
                string.format(
                    "Departure check %s type=%s airport=%s stand=%s start=%s elapsedSec=%.0f state=%s groundKt=%.1f stationarySec=%.0f engineEvent=%s",
                    name,
                    model,
                    f.a.name,
                    tostring(f.departureStand),
                    f.startMode,
                    elapsed,
                    state,
                    speed * 3600 / NM,
                    stationary,
                    f.engineEvent or "unobserved"
                )
            )
            if stationary >= 180 and not f.slowDeparture then
                warn("Extended departure hold " .. name .. " at " .. f.a.name .. " start=" .. f.startMode)
                f.slowDeparture = true
            end

            f.nextDepartureLog = now + 60
        end

        if air and not f.airborne then
            f.airborne = true
            f.departedAt = now
            stats.takeoffs = stats.takeoffs + 1
            info("Takeoff " .. name .. " " .. f.a.name)
            phase("takeoff")
        end

        local from = f.a.base and metres(f.pos, f.a) or nil
        if
            f.departedAt and (now - f.departedAt >= 600 or (from and from >= 30 * NM) or f.landed or f.misses)
        then
            f.departureComplete = true
        end

        local departing = f.departedAt and not f.departureComplete
        if not air and f.airborne then
            if not f.b.base or d > 6 * NM then
                warn(
                    string.format(
                        "Ground contact %s type=%s x=%.0f z=%.0f altM=%.0f fromOriginNm=%.2f toDestinationNm=%.2f groundKt=%.1f misses=%d",
                        name,
                        model,
                        p.x,
                        p.z,
                        p.y,
                        from and from / NM or -1,
                        d / NM,
                        speed * 3600 / NM,
                        f.misses or 0
                    )
                )
                return "unexpected ground contact"
            end

            if f.lifted then
                info("Bounce " .. name .. " airport=" .. f.b.name .. " airborneSec=" .. (now - f.lifted))
                f.lifted = nil
            end

            if not f.landed then
                info("Touchdown " .. name .. " near " .. f.b.name)
                stats.landings = stats.landings + 1
                f.landed = true
                if f.rotor then
                    info(
                        string.format(
                            "Helicopter landing %s type=%s origin=%s destination=%s plannedNm=%.3f travelledNm=%.3f airborneNm=%.3f remainingNm=%.3f limitNm=%.0f",
                            name,
                            model,
                            f.a.name,
                            f.b.name,
                            f.plannedNm,
                            f.travelled / NM,
                            f.airDistance / NM,
                            (rotorLimit - f.travelled) / NM,
                            rotorLimit / NM
                        )
                    )
                end

                f.watch, f.response, f.previousField = nil, nil, nil
                f.roll, f.rollDetail, f.unstable = nil, nil, nil
                f.rollout = not f.rotor
                f.touchdown = now
                f.nextParking = now
                f.lastStand = nil
                phase("touchdown")
            end

            -- DCS provides no runway-exit event here. Latch taxi speed once.
            local knots = speed * 3600 / NM
            if f.rollout and c.debug then
                rolloutSample(f, name, now, vel, speed)
            end

            if f.rollout and knots <= 30 then
                f.rollout = false
            end

            -- Track the closest physical stand even when it cannot fit this aircraft.
            local nearest, range = nil, math.huge
            for _, slot in ipairs((f.rotor and f.b.pads) or f.b.stands or {}) do
                local dist = (slot.x - p.x) ^ 2 + (slot.y - p.z) ^ 2
                if dist < range then
                    nearest, range = slot, dist
                end
            end

            local fit = nearest and standFit(nearest.data, f.v.f)
            local index = nearest and nearest.index or "none"
            local atStand = f.stopped and range <= 30 ^ 2 and fit ~= false
            local state = f.rollout and "rollout"
                or atStand and "parked"
                or f.stopped and "arrival-hold"
                or "taxi-in"
            phase(state)
            f.parkingDetail = string.format(
                "groundKt=%.1f x=%.1f z=%.1f sinceTouchdownSec=%.0f nearestStand=%s distanceM=%.1f fit=%s stoppedSec=%.0f",
                knots,
                p.x,
                p.z,
                now - f.touchdown,
                tostring(index),
                nearest and math.sqrt(range) or -1,
                fit == nil and "unknown" or tostring(fit),
                stationary
            )
            if f.rollout and f.rollDetail then
                f.parkingDetail = f.parkingDetail .. " " .. f.rollDetail
            end

            if now >= f.nextParking or index ~= f.lastStand or state ~= f.lastGroundState then
                local ok, raw = pcall(slots, f.b, true, f.rotor)
                local counts = "parking unavailable"
                if ok then
                    local matches, unknown, rejected = eligible(raw, f.v.f, f.b)
                    local closest, best = "none", math.huge
                    for _, slot in ipairs(matches) do
                        local distance = (slot.x - p.x) ^ 2 + (slot.y - p.z) ^ 2
                        if distance < best and standFit(slot.data, f.v.f) then
                            closest, best = tostring(slot.index), distance
                        end
                    end

                    counts = string.format(
                        "freeFit=%d freeUnknown=%d freeRejected=%d nearestFreeFit=%s freeDistanceM=%.1f",
                        #raw - unknown - rejected,
                        unknown,
                        rejected,
                        closest,
                        closest ~= "none" and math.sqrt(best) or -1
                    )
                end

                info(
                    "Arrival "
                        .. name
                        .. " airport="
                        .. f.b.name
                        .. " type="
                        .. model
                        .. " phase="
                        .. state
                        .. " "
                        .. f.parkingDetail
                        .. " "
                        .. counts
                )
                f.lastStand, f.lastGroundState = index, state
                f.nextParking = now + (atStand and 30 or 5)
            end

            if atStand then
                f.parked = f.parked or now
                if now - f.parked >= c.parkedRemovalDelay then
                    return "parked"
                end
            else
                f.parked = nil
            end
        elseif not f.airborne and not friendly(f.a, f.v.side) then
            return "departure ownership changed"
        elseif
            (f.b.base and not friendly(f.b, f.v.side))
            or not safeLegs(f, air, name, now, f.b.base and d <= 10 * NM and height < 1000 and f.leg > #f.via)
        then
            if air then
                if now > f.deadline then
                    return "recovery timeout"
                end

                if not f.waitUntil or now >= f.waitUntil then
                    return divert(f, u, name, now)
                end
            else
                return "destination ownership changed"
            end
        elseif not air then
            phase(f.stopped and "departure-hold" or (speed > 28 and "takeoff-roll" or "taxi-out"))
        else
            -- Require a low approach followed by a sustained climb, not just increasing range.
            if f.rearm and d > 6 * NM then
                f.rearm = nil
            end

            if f.b.base and not f.rearm and d < 5 * NM and height < 300 then
                f.low = math.min(f.low or height, height)
            end

            if f.landed then
                f.parked = nil
                f.lifted = f.lifted or now
            end

            local climb = f.low and height - f.low > 120 and vel.y and vel.y > 1
            if (f.landed and (height > 120 or now - f.lifted >= 10)) or (not f.landed and climb) then
                stats.missed = stats.missed + 1
                f.misses = (f.misses or 0) + 1
                info("Possible go-around " .. name .. " " .. f.b.name .. " attempt=" .. f.misses)
                f.landed, f.parked, f.low, f.lifted = nil, nil, nil, nil
                f.parkingDetail = nil
                f.retry, f.rearm = now + 60, true
                if f.misses >= 2 then
                    f.failedFields = f.failedFields or {}
                    f.failedFields[f.b.name] = true
                    info("Repeated approach failure " .. name .. " at " .. f.b.name)
                    return divert(f, u, name, now)
                end
            end

            local acted, reason = manageFinal(f, u, name, now, p, vel, speed, d, height)
            if acted then
                if f.rearm then
                    phase("go-around")
                end
                return reason
            end

            if (f.retry and now < f.retry) or (f.circuit == f.via and f.leg <= #f.via) then
                phase("go-around")
            elseif f.b.base and d < 30 * NM then
                phase("approach")
            elseif departing and p.y - f.a.elevation < 600 then
                phase("climb")
            else
                phase("enroute")
            end
        end

        if not f.b.base and d <= f.b.radius then
            return "exit " .. f.b.name
        end

        if (p.x - f.last.x) ^ 2 + (p.z - f.last.y) ^ 2 > 100 then
            f.last, f.moved = f.pos, now
        elseif not f.parked and c.stuckTimeout > 0 and now - f.moved >= c.stuckTimeout then
            return "stuck " .. tostring(f.phase)
        end

        if f.phase == "approach" and d < 10 * NM and air then
            if not f.holdStart or math.abs(f.holdAlt - p.y) > 100 then
                f.holdStart, f.holdAlt = now, p.y
            elseif now - f.holdStart >= 600 and not f.holdReported then
                f.holdReported = true
                warn(
                    string.format(
                        "Extended level approach %s at %s altM=%.0f rangeNm=%.1f",
                        name,
                        f.b.name,
                        p.y,
                        d / NM
                    )
                )
            end
        else
            f.holdStart = nil
        end

        local approach = c.debug and f.phase == "approach" and now >= (f.nextApproach or 0)
        local protect = not f.rotor and now >= (f.nextTerrain or 0)
        -- Observe fixed-wing departures without taking control from the AI.
        local departure = departing and not f.rotor and now >= (f.nextDepartureTerrain or 0)
        if air and (approach or protect or departure) then
            local agl, margin
            local vy = vel.y or 0
            if land and land.getHeight then
                agl = p.y - land.getHeight(f.pos)
                margin = agl
                for t = 5, 30, 5 do
                    margin = math.min(
                        margin,
                        p.y + vy * t - land.getHeight({ x = p.x + vel.x * t, y = p.z + vel.z * t })
                    )
                end
            end

            if departure then
                f.nextDepartureTerrain = now + 3
                local elapsed = now - f.departedAt
                -- Current AGL is naturally low at liftoff. Warn for a projected
                -- intersection or persistent low clearance beyond the runway.
                local danger = margin and (margin < 0 or (from > 2 * NM and elapsed >= 30 and margin < 120))
                local alert = danger and now >= (f.nextDepartureAlert or 0)
                if alert or (c.debug and now >= (f.nextDepartureSample or 0)) then
                    local report = alert and warn or info
                    report(
                        string.format(
                            "Departure terrain %s type=%s airport=%s elapsedSec=%.0f rangeNm=%.2f altM=%.0f aglM=%s projectedMin30sM=%s verticalMps=%.1f groundKt=%.1f risk=%s",
                            name,
                            model,
                            f.a.name,
                            elapsed,
                            from / NM,
                            p.y,
                            agl and math.floor(agl) or "?",
                            margin and math.floor(margin) or "?",
                            vy,
                            speed * 3600 / NM,
                            margin and (danger and "low-clearance" or "clear") or "unknown"
                        )
                    )
                    f.nextDepartureSample = now + 15
                    if alert then
                        f.nextDepartureAlert = now + 15
                    end
                end
            end

            if approach then
                info(
                    string.format(
                        "Approach %s %s airport=%s rangeNm=%.2f fieldDeltaM=%.0f groundKt=%.0f verticalMps=%.1f aglM=%s projectedMin30sM=%s",
                        name,
                        model,
                        f.b.name,
                        d / NM,
                        height,
                        speed * 3600 / NM,
                        vy,
                        agl and math.floor(agl) or "?",
                        margin and math.floor(margin) or "?"
                    )
                )
                f.nextApproach = now + (d < 10 * NM and 5 or 20)
            end

            if protect then
                f.nextTerrain = now + 3
                -- Do not reset a normal takeoff or final approach. Detect sustained
                -- early descent even over water, before the next ridge comes into view.
                local light = model == "Cessna_210N"
                local outsideFinal = not f.b.base or d > (light and 5 or 12) * NM
                -- Avoid repeatedly retasking an AI that remains committed to the runway.
                if
                    f.previousField
                    and metres(f.pos, f.previousField) < 6 * NM
                    and p.y < (f.previousField.elevation or 0) + 600
                    and agl
                    and agl > 0
                    and originalRunway(f, vel)
                then
                    outsideFinal = false
                end
                local clearDeparture = not f.a.base or metres(f.pos, f.a) > (light and 2 or 5) * NM
                local descentRange = math.max(30 * NM, (f.alt - (f.b.elevation or 0)) / 0.052 + 15 * NM)
                local early = not light
                    and f.b.base
                    and d > descentRange
                    and p.y < f.alt * 0.75
                    and vy < 1
                    and not departing
                if
                    margin
                    and (margin < (light and 120 or 300) or early)
                    and now >= (f.nextClimb or 0)
                    and not f.waitUntil
                    and not f.escapeUntil
                    and (f.phase == "enroute" or f.phase == "approach" or f.phase == "climb")
                    and outsideFinal
                    and clearDeparture
                then
                    f.nextClimb = now + 30
                    local goal = f.via[f.leg] or f.b
                    local t = math.min(0.8, 2 * NM / math.max(1, metres(f.pos, goal)))
                    local climb = { x = p.x + t * (goal.x - p.x), y = p.z + t * (goal.y - p.z) }
                    local buffer = light and 300 or 600
                    local desired = f.alt
                    if not light and f.b.base and d < descentRange then
                        desired = math.min(desired, (f.b.elevation or 0) + d * 0.052)
                    end
                    local target = math.min(f.ceiling, math.max(desired, p.y + buffer - margin))
                    warn(
                        string.format(
                            "Terrain guard %s rangeNm=%.1f altM=%.0f aglM=%.0f early=%s projectedMin30sM=%.0f targetM=%.0f",
                            name,
                            d / NM,
                            p.y,
                            agl,
                            tostring(early),
                            margin,
                            target
                        )
                    )
                    if target > p.y then
                        -- Rebuilding a low approach must not restore cruise speed.
                        local recoverySpeed = f.b.base and arrivalSpeed(f.speed, d) or f.speed
                        if not light and f.b.base and d < descentRange then
                            -- Avoid commanding cruise after DCS has already started slowing.
                            recoverySpeed = math.min(recoverySpeed, math.max(speed, 110))
                        end
                        local points =
                            { waypoint(f.pos, p.y, recoverySpeed), waypoint(climb, target, recoverySpeed) }
                        if c.debug then
                            info(
                                string.format(
                                    "Terrain recovery %s targetKt=%.0f",
                                    name,
                                    recoverySpeed * 3600 / NM
                                )
                            )
                        end
                        local rest = {}
                        for k = f.leg, #f.via do
                            rest[#rest + 1] = f.via[k]
                        end

                        finishRoute(points, rest, f.b, target, recoverySpeed, name, f.rotor)
                        f.group
                            :getController()
                            :setTask({ id = "Mission", params = { route = { points = points } } })
                        f.response = {
                            kind = "terrain",
                            start = now,
                            at = now + 20,
                            alt = p.y,
                            target = target,
                            speed = recoverySpeed,
                        }
                        f.alt = target
                    end
                end
            end
        end

        if now > f.deadline then
            return "timeout " .. tostring(f.phase)
        end

        if now >= f.log then
            if u.getFuel then
                local ok, fuel = pcall(u.getFuel, u)
                if ok and type(fuel) == "number" then
                    f.firstFuel = f.firstFuel or fuel
                    if not f.fuelAt or now >= f.fuelAt or math.abs(fuel - f.lastFuel) > 0.001 then
                        info(
                            string.format(
                                "Fuel %s fraction=%.6f change=%+.6f mode=%s",
                                name,
                                fuel,
                                fuel - f.firstFuel,
                                mode
                            )
                        )
                        f.lastFuel, f.fuelAt = fuel, now + 300
                    end
                end
            end

            info(
                string.format(
                    "Tracking %s %s countryId=%d side=%d air=%s altitudeM=%.0f remainingNm=%.3f phase=%s groundKt=%.1f stationarySec=%.0f",
                    name,
                    f.kind,
                    f.v.n,
                    f.v.side,
                    tostring(air),
                    p.y,
                    d / NM,
                    f.phase,
                    speed * 3600 / NM,
                    stationary
                )
            )
            f.log = now
                + (
                    c.debug
                        and (model == "Cessna_210N" and (d < 10 * NM or f.phase == "climb") and 5 or 60)
                    or 180
                )
        end
    end

    local nextReport = 0
    local nextSpawn, lastMinute, initial = nil, nil, true
    local pending = {}

    -- Process bookings, fill traffic slots and retire completed groups.
    local function update(now)
        local count = 0
        for name, f in pairs(live) do
            local ok, reason = pcall(track, name, f, now)
            if not ok or reason then
                reportGap(name, f, "end")
                f.removing = true
                if f.group:isExist() then
                    f.group:destroy()
                end

                if reason == "parked" then
                    stats.parked = stats.parked + 1
                elseif ok and type(reason) == "string" and reason:match("^exit ") then
                    stats.exits = stats.exits + 1
                else
                    stats.failed = stats.failed + 1
                    warn(
                        "Airport detail "
                            .. name
                            .. " type="
                            .. f.v.f.type
                            .. " departureStand="
                            .. tostring(f.departureStand)
                            .. " nearestArrivalStand="
                            .. tostring(f.lastStand)
                            .. " stationarySec="
                            .. math.floor(now - (f.stopped or now))
                    )
                    warn(
                        "Abnormal end "
                            .. name
                            .. " phase="
                            .. tostring(f.phase)
                            .. " reason="
                            .. tostring(reason)
                            .. " route="
                            .. f.a.name
                            .. " -> "
                            .. f.b.name
                            .. " event="
                            .. tostring(f.event)
                            .. " aiAbort="
                            .. tostring(f.abort ~= nil)
                            .. " "
                            .. (f.parkingDetail or "")
                            .. " combat="
                            .. tostring(f.hit)
                    )
                end

                assigned[f.radio] = nil
                live[name] = nil
                info("Flight ended " .. name .. " " .. tostring(reason))
            else
                count = count + 1
            end
        end

        if not state.plans then
            return
        end

        local minute = math.floor(timer.getAbsTime() / 60)
        local hour = math.floor(minute / 60) % 24
        local scale = c.dayNightEnabled and (hour < 6 or hour >= 18) and c.nightTrafficPercent / 100 or 1
        local cap = math.floor(c.maxLiveFlights * scale + 0.5)
        local minimum = math.floor(c.minLiveFlights * scale + 0.5)
        if c.scheduledFlightsEnabled and lastMinute ~= minute then
            for _, row in ipairs(c.scheduledFlights) do
                if row.time == string.format("%02d:%02d", hour, minute % 60) then
                    pending[#pending + 1] = { row = row, expires = now + 300 }
                end
            end

            lastMinute = minute
        end

        for i = #pending, 1, -1 do
            local job = pending[i]
            if now >= job.expires then
                warn("Schedule expired " .. job.row.time)
                table.remove(pending, i)
            elseif count < cap and spawn(now, nil, job.row) then
                count = count + 1
                table.remove(pending, i)
            end
        end

        if not nextSpawn or now >= nextSpawn then
            local target = initial and math.floor(c.initialFlights * scale + 0.5)
                or math.max(minimum, count + 1)
            local mix = { "flyover", "outbound", "inbound", "flyover", "domestic" }
            for i = count + 1, math.min(cap, target) do
                if not spawn(now, initial and mix[i] or nil) then
                    break
                end

                count = count + 1
            end

            local delay = math.random(c.spawnIntervalMin, c.spawnIntervalMax)
            if initial and count == 0 and target > 0 and not nextSpawn then
                notify("No eligible starts. Check routes, airports, liveries and separation. Retrying.")
            end

            if initial and count < target then
                -- Entry centres can be temporarily occupied by the preceding wave.
                -- Retry without relaxing spacing, parking reservations or cooldowns.
                delay = math.min(delay, 5)
                if not nextSpawn or now >= nextReport then
                    info(
                        string.format(
                            "Initial population pending active=%d target=%d retry=%ds",
                            count,
                            target,
                            delay
                        )
                    )
                end
            else
                initial = false
            end

            nextSpawn = now + delay
            if count ~= state.previousCount or not initial or now >= nextReport then
                info(string.format("Scheduler active=%d min=%d cap=%d next=%ds", count, minimum, cap, delay))
                state.previousCount = count
            end
        end

        if now >= nextReport then
            info(
                string.format(
                    "Summary active=%d spawned=%d rejected=%d takeoffs=%d touchdowns=%d exits=%d parked=%d abnormal=%d diverted=%d possibleGoArounds=%d pending=%d",
                    count,
                    stats.spawned,
                    stats.rejected,
                    stats.takeoffs,
                    stats.landings,
                    stats.exits,
                    stats.parked,
                    stats.failed,
                    stats.diverted,
                    stats.missed,
                    #pending
                )
            )
            for _, a in ipairs(airports) do
                local out, arr, taxi = queues(a)
                if out + arr + taxi > 0 then
                    info(
                        string.format(
                            "Queue %s departures=%d inbound=%d landed=%d freeLarge=%d cooldownSec=%.0f",
                            a.name,
                            out,
                            arr,
                            taxi,
                            #slots(a, true),
                            math.max(0, (departures[a] or 0) - now)
                        )
                    )
                end
            end

            nextReport = now + 120
        end
    end

    -- Isolate optional radio and F10 failures from flight scheduling.
    local function services(now)
        updateHubs(hubs, live, now)
        if broadcast then
            broadcast(now)
        end
        if menus then
            menus(now)
        end
    end

    local schedulerError, serviceError

    -- Run the scheduler and return its next simulation time.
    local function run(_, now)
        local ok, err = pcall(update, now)
        if not ok and schedulerError ~= err then
            fail("Scheduler: " .. tostring(err))
            notify("Scheduler failed: " .. tostring(err))
        end

        schedulerError = not ok and err or nil
        local ready, why = pcall(services, now)
        if not ready and why ~= serviceError then
            warn("Radio/F10: " .. tostring(why))
        end
        serviceError = not ready and why or nil
        return now + 1
    end

    _G.AirTrafficManagerR5 = true
    run(nil, timer.getTime())
    timer.scheduleFunction(run, nil, timer.getTime() + 1)
end

-- Initialise route planning and periodic ownership checks.
local function startRoutes(m, c, native, airports)
    local state, choices, plans = {}, nil, nil
    local linked = false
    local seen = {}
    for _, ref in ipairs(c.zones) do
        seen[ref.name] = true
        if native[ref.name] and native[ref.name].linkUnit then
            linked = true
        end
    end

    -- A zone may have been added after the last configuration apply.
    for name in pairs(native) do
        if name:match("^Avoid_") and not seen[name] then
            withheld("unreferenced native avoidance zone " .. name)
            return
        end
    end

    local last, problem, confirmed = nil, nil, false
    local samples = {}
    local reported = {}

    -- Resolve current airfields and zone positions.
    local function scan()
        local pools = { airports = airports, inbound = {}, outbound = {}, avoid = {} }
        local moved = not last
        for _, ref in ipairs(c.zones) do
            local z = check(native[ref.name], "Missing or ambiguous zone " .. ref.name)
            check(z.type ~= 2 or ref.role == "avoid", "Use a circular entry or exit zone: " .. ref.name)
            local _, _, x, y, object = resolveZone(m, z)
            local p = point(ref.name, x, y)
            p.radius = z.radius
            local list = pools[ref.role]
            if ref.role == "avoid" then
                local pad = c.avoidClearanceNm * NM
                if z.type == 2 then
                    -- TriggerZoneData.calcLocalCoords stores linked vertices
                    -- relative to the unit, not relative to the polygon centre.
                    local vertices, why = AirTrafficData.geometry.polygon(z.verticies, x - z.x, y - z.y)
                    p.buffer = 0
                    if vertices then
                        p.vertices, p.pad = vertices, pad
                        for _, v in ipairs(vertices) do
                            p.buffer = math.max(p.buffer, metres(p, v) + pad)
                        end

                        if not last then
                            info(
                                "Polygon "
                                    .. ref.name
                                    .. " vertices="
                                    .. #vertices
                                    .. " clearanceNm="
                                    .. c.avoidClearanceNm
                            )
                        end
                    else
                        -- Legacy malformed boundaries with trustworthy coordinates
                        -- can still be enclosed safely. Never ignore an unknown zone.
                        for _, v in pairs(z.verticies) do
                            check(
                                type(v) == "table" and number(v.x, -1e8, 1e8) and number(v.y, -1e8, 1e8),
                                ref.name .. ": " .. tostring(why)
                            )
                            p.buffer = math.max(p.buffer, metres(z, v))
                        end

                        check(p.buffer > 0, ref.name .. ": " .. tostring(why))
                        p.buffer = p.buffer + pad
                        if not reported[ref.name] then
                            local message = ref.name .. ": " .. why .. ". Using enclosing avoidance circle."
                            warn(message)
                            notify(message)
                            reported[ref.name] = true
                        end
                    end
                else
                    p.buffer = z.radius + pad
                end

                -- Preserve native boundaries separately from planning buffers.
                local raw = { name = ref.name, x = x, y = y, buffer = p.buffer - pad, pad = 0 }
                if p.vertices then
                    raw.vertices = {}
                    for i, v in ipairs(p.vertices) do
                        raw.vertices[i] = { x = v.x, y = v.y }
                    end
                end

                if object then
                    raw.sample = function()
                        local pos = object:getPoint()
                        local nx, ny = pos.x + z.x, pos.z + z.y
                        for _, v in ipairs(raw.vertices or {}) do
                            v.x, v.y = v.x + nx - raw.x, v.y + ny - raw.y
                        end

                        raw.x, raw.y = nx, ny
                    end
                end

                p.raw = raw
                -- Enclose the current and projected shape in a single swept
                -- buffer. Reject position jumps as velocity samples.
                if z.linkUnit then
                    local prev = samples[ref.name]
                    local now = timer.getTime()
                    local dt = prev and now - prev.time or 0
                    if dt > 0 and dt <= 30 then
                        local vx, vy = (x - prev.x) / dt, (y - prev.y) / dt
                        local speed = math.sqrt(vx * vx + vy * vy)
                        if speed >= 0.1 and speed <= 100 then
                            p.motion = speed
                            local dx, dy = vx * 60, vy * 60
                            p.x, p.y = x + dx, y + dy
                            p.buffer = p.buffer + speed * 60
                            if p.vertices then
                                p.pad = p.pad + speed * 60
                                for _, v in ipairs(p.vertices) do
                                    v.x, v.y = v.x + dx, v.y + dy
                                end
                            end

                            if not prev.logged or now - prev.logged >= 300 then
                                info(
                                    string.format(
                                        "Motion %s x=%.1f z=%.1f speedMps=%.1f lookaheadSec=120",
                                        ref.name,
                                        x,
                                        y,
                                        speed
                                    )
                                )
                                prev.logged = now
                            end
                        end
                    end

                    samples[ref.name] = { x = x, y = y, time = now, logged = prev and prev.logged }
                end

                p.intersections = 0
            end

            list[#list + 1] = p
            if last then
                local old = last[ref.role][#list]
                if
                    (old.x - p.x) ^ 2 + (old.y - p.y) ^ 2 >= 1
                    or math.abs((old.buffer or 0) - (p.buffer or 0)) >= 1
                then
                    moved = true
                end
            end
        end

        if moved or problem then
            if not last then
                info("Centre routes with detours; clearanceNm=" .. c.avoidClearanceNm)
            end

            plans = routes(c, pools, not last)
            last = pools
        elseif not confirmed then
            info("Linked zone recheck complete: unchanged within 1 metre")
            confirmed = true
        end

        if problem then
            notify("Route planning recovered.")
        end

        problem = nil
        state.fixed, state.moving, state.wide, state.extra = {}, {}, {}, {}
        for _, zone in ipairs(pools.avoid) do
            local list = zone.motion and state.moving or state.fixed
            list[#list + 1] = zone
            local wide = zone
            if zone.motion then
                -- Additional manoeuvre room for 240 seconds of motion in any direction.
                local extra = zone.motion * 240
                wide = {
                    x = zone.x,
                    y = zone.y,
                    vertices = zone.vertices,
                    buffer = zone.buffer + extra,
                    pad = zone.pad and zone.pad + extra,
                }
                -- Trigger at a smaller margin than the planned bypass so
                -- minor changes in ship position do not churn the task.
                local lead = zone.motion * 90
                table.insert(state.extra, {
                    x = zone.x,
                    y = zone.y,
                    vertices = zone.vertices,
                    buffer = zone.buffer + lead,
                    pad = zone.pad and zone.pad + lead,
                })
            end

            state.wide[#state.wide + 1] = wide
        end

        state.plans, state.avoid, state.exits = plans, pools.avoid, pools.outbound
        if coalition and country then
            choices = choices or identities(c)
            state.routes = access(plans, airports, choices, state)
            if not state.started then
                scheduleTraffic(c, choices, state, airports)
                state.started = true
            end
        end
    end

    -- Refresh routes after airfield ownership or zone changes.
    local function refresh()
        local ok, err = pcall(scan)
        if not ok and problem ~= err then
            problem = err
            state.plans = nil
            withheld(err)
        end
    end

    refresh()
    if linked or (coalition and #airports > 0) then
        info("Route and ownership diagnostics: recheck every 15 simulation seconds")
        timer.scheduleFunction(function(_, now)
            refresh()
            return now + 15
        end, nil, timer.getTime() + 15)
    end
end

-- MISSION DISCOVERY -----------------------------------------------------

-- Resolve mission resources and report unavailable entries.
local function discover(m, c)
    local issues = 0

    -- Count and log a discovery problem.
    local function issue(s)
        issues = issues + 1
        warn(s)
    end

    -- Write optional discovery diagnostics.
    local function detail(s)
        if c.debug then
            info(s)
        end
    end

    local airports = {}
    local enabled, resolved = 0, 0
    for _, a in ipairs(c.airports) do
        if a.enabled then
            enabled = enabled + 1
            local ok, base = pcall(Airbase.getByName, a.name)
            if ok and base then
                resolved = resolved + 1
                local valid, pos = pcall(function()
                    local p = base:getPoint()
                    return point(a.name, p.x, p.z)
                end)
                if valid then
                    pos.base, pos.weight, pos.elevation = base, a.weight, base:getPoint().y or 0
                    local scan = AirTrafficData.airportScan
                    if scan and scan.theatre == c.theatre then
                        pos.scan = scan.fields[a.name]
                    end

                    airports[#airports + 1] = pos
                    detail(string.format("Airport position %s x=%.3f z=%.3f", a.name, pos.x, pos.y))
                else
                    issue("Airport position unavailable: " .. a.name)
                end

                local good, slots = pcall(function()
                    return base:getParking(true)
                end)
                detail(
                    "Airport "
                        .. a.name
                        .. " weight="
                        .. a.weight
                        .. " freeParking="
                        .. (good and type(slots) == "table" and #slots or "unknown")
                )
            else
                issue("Airport unavailable: " .. a.name)
            end
        end
    end

    info("Airports enabled=" .. enabled .. " resolved=" .. resolved)
    local aircraft, liveries = 0, 0
    for _, f in ipairs(c.fleet) do
        local ok, desc = pcall(Unit.getDescByName, f.type)
        if ok and type(desc) == "table" and next(desc) then
            aircraft = aircraft + 1
        else
            issue("No live aircraft descriptor: " .. f.type)
        end

        liveries = liveries + #f.liveries
        detail(
            "Aircraft "
                .. f.type
                .. " weight="
                .. f.weight
                .. " speedKt="
                .. f.cruiseSpeedKnots
                .. " catalogue liveries="
                .. table.concat(f.liveries, ", ")
        )
    end

    info(
        "Aircraft configured="
            .. #c.fleet
            .. " descriptors="
            .. aircraft
            .. " catalogueLiveries="
            .. liveries
            .. ""
    )
    local native, count, linked = {}, { inbound = 0, outbound = 0, avoid = 0 }, 0
    for _, z in pairs((m.triggers or {}).zones or {}) do
        if z.name then
            if native[z.name] ~= nil then
                native[z.name] = false
            else
                native[z.name] = z
            end
        end
    end

    for _, ref in ipairs(c.zones) do
        local z = native[ref.name]
        if not z then
            issue("Missing or ambiguous native zone: " .. ref.name)
        else
            local ok, summary, live = pcall(resolveZone, m, z)
            if ok then
                count[ref.role] = count[ref.role] + 1
                if z.linkUnit then
                    linked = linked + 1
                end

                detail("Zone " .. ref.name .. " " .. summary)
                if not live then
                    issue("Zone resolved from mission data only: " .. ref.name)
                end
            else
                issue("Zone " .. ref.name .. ": " .. tostring(summary))
            end
        end
    end

    info(
        string.format(
            "Zones inbound=%d outbound=%d avoid=%d linked=%d",
            count.inbound,
            count.outbound,
            count.avoid,
            linked
        )
    )
    info("Discovery complete; issues=" .. issues .. "")
    startRoutes(m, c, native, airports)
end

-- Load mission data and start traffic after validation.
local function initialise()
    info("Diagnostic start")
    info("Runtime R1.0")
    local m = check(env.mission, "Missing env.mission")
    local c = m.generatorParams and m.generatorParams.AirTrafficManager
    check(type(c) == "table", "Missing env.mission.generatorParams.AirTrafficManager")
    check(c.schemaVersion == 1, "Unsupported schema: " .. tostring(c.schemaVersion))
    check(c.theatre == m.theatre, "Mission/config terrain mismatch")
    if not flag(c, "enabled") then
        info("Traffic disabled in configuration")
        return
    end

    local data = check(AirTrafficData, "Load AirTrafficData.Lua first")
    for id, a in pairs(data.aircraft) do
        if a.dimensions and not dimensions[id] then
            dimensions[id] = a.dimensions
        end
    end

    local scan = data.airportScan
    local terrain = data.terrains[m.theatre]
    if scan and scan.theatre == m.theatre and next(scan.fields) then
        terrain = { airports = {} }
        for name in pairs(scan.fields) do
            terrain.airports[#terrain.airports + 1] = { dcsName = name, category = "international" }
        end
    end

    check(terrain, "Unsupported terrain: " .. tostring(m.theatre))
    -- Filter obsolete catalogue rows in a private copy. Keep schema and
    -- duplicate checks for retained airports and never mutate env.mission.
    if m.theatre == "PersianGulf" then
        local known, removed, copy = {}, {}, {}
        for _, a in ipairs(terrain.airports) do
            known[a.dcsName] = true
        end

        for k, v in pairs(c) do
            copy[k] = v
        end

        copy.airports = {}
        for _, a in ipairs(array(c.airports, "airports")) do
            if type(a) == "table" and type(a.name) == "string" and not known[a.name] then
                removed[a.name] = true
                warn("Skipping unavailable airport " .. a.name)
            else
                table.insert(copy.airports, a)
            end
        end

        if next(removed) then
            copy.scheduledFlights = {}
            for _, row in ipairs(array(c.scheduledFlights, "scheduledFlights")) do
                if type(row) == "table" and (removed[row.origin] or removed[row.destination]) then
                    warn("Skipping schedule for unavailable airport")
                else
                    table.insert(copy.scheduledFlights, row)
                end
            end

            if #copy.scheduledFlights == 0 then
                copy.scheduledFlightsEnabled = false
            end

            c = copy
        end
    end

    validate(c, terrain, data)
    info(
        string.format(
            "Configuration valid: schema=1 theatre=%s initial=%d min=%d max=%d",
            m.theatre,
            c.initialFlights,
            c.minLiveFlights,
            c.maxLiveFlights
        )
    )
    discover(m, c)
end

local ok, err = pcall(initialise)
if not ok then
    fail("Stopped: " .. tostring(err))
    notify("Startup failed: " .. tostring(err))
end
