-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
local bands = require("AirTrafficManager.Scripts.AirTrafficData").radioBands
local M = {}

-- Reject invalid or infinite numbers.
local function finite(v)
    return type(v) == "number" and v == v and math.abs(v) < math.huge
end

-- Require a whole number.
local function int(v)
    return finite(v) and v == math.floor(v)
end

-- Collect blocking errors and warnings for the current draft.
function M.check(c, aircraft)
    local errors, warnings = {}, {}

    -- Collect a validation failure for the review panel.
    local function need(ok, msg)
        if not ok then
            errors[#errors + 1] = msg
        end
    end

    -- Check the field against its allowed limits.
    local function range(lo, hi, label, zero)
        need(
            finite(lo) and finite(hi) and lo <= hi and (zero and lo >= 0 or lo > 0),
            label .. ": invalid range"
        )
    end

    need(
        int(c.initialFlights)
            and int(c.minLiveFlights)
            and int(c.maxLiveFlights)
            and c.initialFlights >= 0
            and c.initialFlights <= c.minLiveFlights
            and c.minLiveFlights <= c.maxLiveFlights,
        "Initial airborne <= minimum live <= maximum live (non-negative integers)"
    )
    range(c.spawnIntervalMin, c.spawnIntervalMax, "Spawn interval", false)
    range(c.altitudeMinFeet, c.altitudeMaxFeet, "Global altitude", true)
    need(finite(c.altitudeStepFeet) and c.altitudeStepFeet > 0, "Altitude step must be positive")

    -- Check alignment with the selected increment.
    local function increment(lo, hi, label)
        if finite(lo) and finite(hi) and finite(c.altitudeStepFeet) and c.altitudeStepFeet > 0 then
            need(
                math.ceil(lo / c.altitudeStepFeet) <= math.floor(hi / c.altitudeStepFeet),
                label .. ": no valid cruise altitude increment"
            )
        end
    end

    increment(c.altitudeMinFeet, c.altitudeMaxFeet, "Global altitude")
    local ac, selected = 0, {}
    for _, a in ipairs(c.airports or {}) do
        if a.enabled then
            ac = ac + 1
            selected[a.name] = true
            need(finite(a.weight) and a.weight > 0, "Positive airport weight required: " .. a.name)
        end
    end

    local count = { inbound = 0, outbound = 0, avoid = 0 }
    for _, z in ipairs(c.zones or {}) do
        if count[z.role] ~= nil then
            count[z.role] = count[z.role] + 1
        end
    end

    local n = 0
    for _, k in ipairs({ "inbound", "outbound", "domestic", "flyover" }) do
        local t = c.flightTypes[k]
        range(t.minDistanceNm, t.maxDistanceNm, k .. " distance", true)
        if t.enabled then
            n = n + 1
            need(finite(t.weight) and t.weight > 0, k .. " weight must be positive")
        end
    end

    for _, k in ipairs({
        "airportMaxActive",
        "airportDepartureInterval",
        "parkedRemovalDelay",
        "stuckTimeout",
        "minSpawnSeparationNm",
        "minPlayerDistanceNm",
        "avoidClearanceNm",
    }) do
        need(finite(c[k]) and c[k] >= 0, k .. " must be non-negative")
    end

    need(int(c.airportMaxActive) and c.airportMaxActive >= 1, "Airport capacity must be a positive integer")
    need(
        finite(c.radioFrequencyMHz) and c.radioFrequencyMHz >= 118 and c.radioFrequencyMHz <= 136.975,
        "AirTrafficManager frequency must be within 118-136.975 MHz"
    )
    for _, band in ipairs(bands) do
        local low, high = c[band.key .. "Min"], c[band.key .. "Max"]
        need(
            int(low) and int(high) and low >= 1 and low <= high and high <= 3600,
            "Radio gap for " .. band.label .. " must be 1-3600 seconds with minimum <= maximum."
        )
    end

    -- Compare channels at the same precision as the MHz controls.
    local used = { [string.format("%.3f", finite(c.radioFrequencyMHz) and c.radioFrequencyMHz or 0)] = 1 }
    for i, mhz in ipairs(c.additionalRadioMHz or {}) do
        if finite(mhz) and mhz >= 118 and mhz <= 136.975 then
            local key = string.format("%.3f", mhz)
            if used[key] then
                need(false, string.format("Channels %d and %d both use %s MHz", used[key], i + 1, key))
            else
                used[key] = i + 1
            end
        else
            need(false, "Channel " .. (i + 1) .. " must be within 118-136.975 MHz")
        end
    end

    need(
        type(c.flightPrefix) == "string" and c.flightPrefix:match("^[%w_-]+$") and #c.flightPrefix <= 12,
        "Flight prefix: 1-12 letters, numbers, underscores or hyphens"
    )
    need(
        finite(c.nightTrafficPercent) and c.nightTrafficPercent >= 0 and c.nightTrafficPercent <= 100,
        "Night scaling must be 0-100%"
    )
    if c.enabled then
        need(c.maxLiveFlights > 0, "Enabled traffic requires a positive maximum")
        need(n > 0, "Choose at least one flight type")
        need(#c.fleet > 0, "Add at least one aircraft")
        local t = c.flightTypes
        if t.domestic.enabled then
            need(ac >= 2, "Domestic traffic requires two airports")
        end

        if t.inbound.enabled or t.outbound.enabled then
            need(ac >= 1, "International arrivals/departures require an airport")
        end

        if t.inbound.enabled or t.flyover.enabled then
            need(count.inbound > 0, "Create an Inbound_Spawn zone")
        end

        if t.outbound.enabled or t.flyover.enabled then
            need(count.outbound > 0, "Create an Outbound_Despawn zone")
        end

        if t.domestic.enabled or t.outbound.enabled or c.scheduledFlightsEnabled then
            need(
                c.startOptions.cold or c.startOptions.hot or c.startOptions.runway,
                "Select a ground departure mode"
            )
        end

        local seen, available, cache = {}, {}, {}
        local types, verifiedTypes = aircraft.types()
        for _, item in ipairs(types) do
            available[item.id] = true
        end

        if not verifiedTypes then
            warnings[#warnings + 1] = "Aircraft database unavailable. Verify installed types in DCS."
        end

        for i, f in ipairs(c.fleet) do
            local p = "Aircraft row " .. i .. " (" .. tostring(f.type) .. "): "
            need(not seen[f.type], p .. "duplicate type")
            if f.type then
                seen[f.type] = true
            end

            need(available[f.type], p .. "type not installed")
            need(type(f.liveries) == "table" and #f.liveries > 0, p .. "select liveries")
            if not cache[f.type] then
                cache[f.type] = { aircraft.liveries(f.type) }
            end

            local choices, verified, reason = unpack(cache[f.type])
            if not verified then
                warnings[#warnings + 1] = p .. (reason or "Unverified liveries")
            end

            local allowed = {}
            for _, choice in ipairs(choices) do
                allowed[choice.id] = true
            end

            for _, l in ipairs(f.liveries or {}) do
                need(allowed[l], p .. "unavailable livery " .. tostring(l))
            end

            need(finite(f.cruiseSpeedKnots) and f.cruiseSpeedKnots > 0, p .. "cruise speed must be positive")
            need(finite(f.weight) and f.weight > 0, p .. "weight must be positive")
            local lo = f.useGlobalAltitude and c.altitudeMinFeet or f.minAltitudeFeet
            local hi = f.useGlobalAltitude and c.altitudeMaxFeet or f.maxAltitudeFeet
            range(lo, hi, p .. "altitude", true)
            increment(lo, hi, p .. "altitude")
            if aircraft.isHelicopter and aircraft.isHelicopter(f.type) then
                need(not f.useGlobalAltitude, p .. "set local helicopter altitudes")
                if not c.flightTypes.domestic.enabled and not c.scheduledFlightsEnabled then
                    warnings[#warnings + 1] = p .. "enable domestic traffic for helicopter trips"
                end

                if c.flightTypes.domestic.minDistanceNm > 150 then
                    warnings[#warnings + 1] = p .. "domestic minimum exceeds 150 NM"
                end
            end

            if aircraft.isGeneralAviation(f.type) then
                need(not f.useGlobalAltitude, p .. "general aviation requires its own altitude profile")
                warnings[#warnings + 1] = p .. "verify performance in DCS"
            end
        end

        if c.scheduledFlightsEnabled then
            need(#c.scheduledFlights > 0, "Add scheduled flights or disable scheduling")
            for i, f in ipairs(c.scheduledFlights) do
                local h, m = tostring(f.time):match("^(%d%d):(%d%d)$")
                need(
                    h and tonumber(h) <= 23 and tonumber(m) <= 59,
                    "Schedule " .. i .. ": time must be HH:MM"
                )
                need(
                    selected[f.origin] and selected[f.destination] and f.origin ~= f.destination,
                    "Schedule " .. i .. ": distinct active airports required"
                )
            end
        end
    end

    if c.startOptions.runway then
        warnings[#warnings + 1] = "Runway starts require congestion testing"
    end

    if c.enabled then
        for _, e in ipairs(require("AirTrafficManager.zones").geometryErrors()) do
            errors[#errors + 1] = e
        end
    end

    return errors, warnings
end

return M
