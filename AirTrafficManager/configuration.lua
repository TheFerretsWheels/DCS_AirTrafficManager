-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
local bands = require("AirTrafficManager.Scripts.AirTrafficData").radioBands
-- Canonical values: feet, nautical miles, knots, seconds.
local M = {}

-- Copy editable settings without sharing nested tables.
function M.copy(v)
    if type(v) ~= "table" then
        return v
    end

    local t = {}
    for k, x in pairs(v) do
        t[k] = M.copy(x)
    end

    return t
end

-- Carry selections and weights onto the current map.
function M.syncAirports(c, airports)
    local prior = {}
    for _, a in ipairs(c.airports or {}) do
        prior[a.name] = a
    end

    c.airports = {}
    for _, a in ipairs(airports or {}) do
        local old = prior[a.dcsName]
        c.airports[#c.airports + 1] = {
            name = a.dcsName,
            enabled = (not a.heli or a.rotor == true)
                and not (a.sizes and not next(a.sizes) and not a.unknown)
                and ((not old and a.defaultEnabled ~= false) or (old and old.enabled == true) or false),
            weight = old and old.weight or 1,
        }
    end

    if c.theatre == "PersianGulf" then
        for _, a in ipairs(c.airports) do
            prior[a.name] = nil
        end

        if next(prior) then
            local kept = {}
            for _, row in ipairs(c.scheduledFlights) do
                if not prior[row.origin] and not prior[row.destination] then
                    kept[#kept + 1] = row
                end
            end

            if #kept == 0 then
                c.scheduledFlightsEnabled = false
            end

            c.scheduledFlights = kept
        end
    end

    table.sort(c.airports, function(a, b)
        return a.name < b.name
    end)
end

-- Create settings for a new mission.
function M.defaults(theatre, airports)
    local c = {
        schemaVersion = 1,
        theatre = theatre,
        enabled = true,
        initialFlights = 3,
        minLiveFlights = 5,
        maxLiveFlights = 15,
        spawnIntervalMin = 60,
        spawnIntervalMax = 180,
        altitudeMinFeet = 19000,
        altitudeMaxFeet = 38000,
        altitudeStepFeet = 1000,
        protection = "Realistic",
        allowRadioChatter = true,
        playCustomRadioAudio = false,
        showF10 = true,
        radioFrequencyMHz = 123.45,
        additionalRadioMHz = {},
        flightPrefix = "ATM",
        airports = {},
        zones = {},
        flightTypes = {
            inbound = { enabled = true, weight = 30, minDistanceNm = 80, maxDistanceNm = 250 },
            outbound = { enabled = true, weight = 30, minDistanceNm = 80, maxDistanceNm = 250 },
            domestic = { enabled = true, weight = 25, minDistanceNm = 30, maxDistanceNm = 200 },
            flyover = { enabled = true, weight = 15, minDistanceNm = 100, maxDistanceNm = 300 },
        },
        startOptions = { cold = true, hot = true, runway = false },
        fleet = {
            {
                type = "A_320",
                liveries = { "British Airways", "Lufthansa", "Turkish Airlines" },
                useGlobalAltitude = true,
                minAltitudeFeet = 19000,
                maxAltitudeFeet = 38000,
                cruiseSpeedKnots = 430,
                weight = 60,
            },
            {
                type = "B_737",
                liveries = { "British Airways", "Jet2" },
                useGlobalAltitude = true,
                minAltitudeFeet = 19000,
                maxAltitudeFeet = 38000,
                cruiseSpeedKnots = 440,
                weight = 40,
            },
        },
        airportMaxActive = 3,
        airportDepartureInterval = 120,
        parkedRemovalDelay = 180,
        stuckTimeout = 600,
        minSpawnSeparationNm = 10,
        avoidNearbyPlayers = true,
        minPlayerDistanceNm = 15,
        avoidClearanceNm = 5,
        dayNightEnabled = false,
        nightTrafficPercent = 35,
        scheduledFlightsEnabled = false,
        scheduledFlights = {},
        debug = true,
    }
    for _, band in ipairs(bands) do
        c[band.key .. "Min"], c[band.key .. "Max"] = band.low, band.high
    end
    M.syncAirports(c, airports)
    return c
end

-- Pick installed aircraft for new missions and resets only. Saved fleets stay intact.
function M.installedDefaults(theatre, airports, aircraft)
    local c = M.defaults(theatre, airports)
    local types, verified = aircraft.types()
    if not verified then
        return c
    end

    local available = {}
    for _, item in ipairs(types) do
        available[item.id] = true
    end

    for i = #c.fleet, 1, -1 do
        if not available[c.fleet[i].type] then
            table.remove(c.fleet, i)
        end
    end

    -- A clean DCS installation can run traffic without third-party airframes.
    if #c.fleet == 0 then
        for _, id in ipairs({ "Yak-40", "An-26B", "C-130" }) do
            if available[id] then
                local choices = aircraft.liveries(id)
                if choices[1] then
                    local row = M.newAircraft(c, id)
                    row.liveries = { choices[1].id }
                    if id ~= "Yak-40" then
                        row.useGlobalAltitude = false
                        row.minAltitudeFeet, row.maxAltitudeFeet = 8000, 22000
                        row.cruiseSpeedKnots = id == "C-130" and 280 or 230
                    end

                    c.fleet[1] = row
                    break
                end
            end
        end
    end

    return c
end

-- Use installed Bell paints for new rows and legacy default-only selections.
local function bellPaints()
    local paints = {}
    local aircraft = require("AirTrafficManager.aircraft")
    for _, paint in ipairs(aircraft.liveries("B206-L3")) do
        if paint.id ~= "__DCS_DEFAULT__" and paint.id ~= "Default" then
            paints[#paints + 1] = paint.id
        end
    end

    return #paints > 0 and paints or { "__DCS_DEFAULT__" }
end

-- Choose initial speeds and heights for a fleet entry.
function M.newAircraft(c, id)
    if id == "B206-L3" or id == "Yak-40" then
        local rotor = id == "B206-L3"
        return {
            type = id,
            liveries = rotor and bellPaints() or {},
            useGlobalAltitude = false,
            minAltitudeFeet = rotor and 2500 or 12000,
            maxAltitudeFeet = rotor and 12000 or 26000,
            cruiseSpeedKnots = rotor and 100 or 290,
            weight = 10,
        }
    end

    return {
        type = id or "A_320",
        liveries = {},
        useGlobalAltitude = true,
        minAltitudeFeet = c.altitudeMinFeet,
        maxAltitudeFeet = c.altitudeMaxFeet,
        cruiseSpeedKnots = 430,
        weight = 10,
    }
end

-- Validate before copying. Reject unknown fields, holes, cycles and non-data values.
local function array(t, limit, check)
    if type(t) ~= "table" or getmetatable(t) then
        return false
    end

    local count = 0
    for k, v in pairs(t) do
        if type(k) ~= "number" or k < 1 or k > limit or k % 1 ~= 0 or not check(v) then
            return false
        end

        count = count + 1
    end

    for i = 1, count do
        if t[i] == nil then
            return false
        end
    end

    return true
end

-- Compare saved values with the expected schema.
local function matches(v, model)
    if type(model) == "function" then
        return model(v)
    end

    if type(v) ~= type(model) then
        return false
    end

    if type(v) == "number" then
        return v >= 0 and v <= 1000000
    end

    if type(v) == "string" then
        return #v <= 256 and not v:find("%z")
    end

    if type(v) ~= "table" then
        return true
    end

    if getmetatable(v) then
        return false
    end

    for key in pairs(v) do
        if model[key] == nil then
            return false
        end
    end

    for key, item in pairs(model) do
        if not matches(v[key], item) then
            return false
        end
    end

    return true
end

-- Describe the allowed structure and length of a saved list.
local function list(model, limit)
    return function(v)
        return array(v, limit, function(row)
            return matches(row, model)
        end)
    end
end

-- Validate and migrate a saved configuration into an editable draft.
function M.fromSaved(s, theatre, airports)
    if type(s) ~= "table" or getmetatable(s) or s.schemaVersion ~= 1 then
        return nil, "Unsupported configuration schema"
    end

    if s.theatre ~= theatre then
        return nil, "Configuration belongs to another terrain"
    end

    local model = M.defaults(theatre, airports)
    -- The optional mode was absent from earlier schema 1 missions.
    model.protection = function(v)
        return v == nil or v == "Realistic" or v == "Protected" or v == "Invulnerable"
    end

    -- Optional in missions saved before custom audio was available.
    model.playCustomRadioAudio = function(v)
        return v == nil or type(v) == "boolean"
    end
    local function seconds(v)
        return v == nil or (type(v) == "number" and v >= 1 and v <= 3600 and v % 1 == 0)
    end
    for _, band in ipairs(bands) do
        model[band.key .. "Min"], model[band.key .. "Max"] = seconds, seconds
    end

    -- Older missions store only the primary frequency.
    model.additionalRadioMHz = function(values)
        return values == nil
            or array(values, 759, function(mhz)
                return type(mhz) == "number" and mhz >= 118 and mhz <= 136.975
            end)
    end

    local plane = M.newAircraft(model)
    plane.liveries = list("", 512)
    model.fleet = list(plane, 64)
    model.airports = list({ name = "", enabled = true, weight = 1 }, 1024)
    model.zones = list({ name = "", role = "" }, 10000)
    model.scheduledFlights = list({ time = "", origin = "", destination = "" }, 512)
    if not matches(s, model) then
        return nil, "Malformed configuration. Check fields and numeric values."
    end

    -- Check the permitted numeric interval.
    local function bounds(n, min, max, integer)
        return n >= min and n <= max and (not integer or n % 1 == 0)
    end

    -- Check a saved selection weight.
    local function weight(n)
        return bounds(n, 1, 1000, true)
    end

    -- Check saved altitude values.
    local function altitude(n)
        return bounds(n, 0, 60000, true)
    end

    local err = "Configuration contains values outside editor limits."
    for _, key in ipairs({
        "initialFlights",
        "minLiveFlights",
        "maxLiveFlights",
        "nightTrafficPercent",
        "airportMaxActive",
        "spawnIntervalMin",
        "spawnIntervalMax",
        "airportDepartureInterval",
        "parkedRemovalDelay",
        "stuckTimeout",
    }) do
        if not bounds(s[key], 0, 86400, true) then
            return nil, err
        end
    end

    if
        s.initialFlights > s.minLiveFlights
        or s.minLiveFlights > s.maxLiveFlights
        or s.maxLiveFlights > 500
        or s.airportMaxActive < 1
        or s.airportMaxActive > 500
        or s.nightTrafficPercent > 100
        or s.spawnIntervalMin < 1
        or s.spawnIntervalMin > s.spawnIntervalMax
        or not altitude(s.altitudeMinFeet)
        or not altitude(s.altitudeMaxFeet)
        or s.altitudeMinFeet > s.altitudeMaxFeet
        or not altitude(s.altitudeStepFeet)
        or s.altitudeStepFeet < 1
        or not bounds(s.radioFrequencyMHz, 118, 136.975)
        or #s.flightPrefix > 12
        or not s.flightPrefix:match("^[%w_-]+$")
        or math.max(s.minSpawnSeparationNm, s.minPlayerDistanceNm, s.avoidClearanceNm) > 1000
    then
        return nil, err
    end

    for _, a in ipairs(s.airports) do
        if not weight(a.weight) then
            return nil, err
        end
    end

    for _, a in pairs(s.flightTypes) do
        if not weight(a.weight) or a.minDistanceNm > a.maxDistanceNm or a.maxDistanceNm > 3000 then
            return nil, err
        end
    end

    for _, a in ipairs(s.fleet) do
        if
            not weight(a.weight)
            or not bounds(a.cruiseSpeedKnots, 1, 800)
            or not altitude(a.minAltitudeFeet)
            or not altitude(a.maxAltitudeFeet)
        then
            return nil, err
        end
    end

    local c = M.copy(s)
    c.playCustomRadioAudio = c.playCustomRadioAudio or false
    -- Upgrade the old default. Preserve a customised interval for single flights.
    if not c.radioPairMin and c.radioGapMin == 3 and c.radioGapMax == 10 then
        c.radioGapMin, c.radioGapMax = nil, nil
    end
    for _, band in ipairs(bands) do
        local lo, hi = band.key .. "Min", band.key .. "Max"
        c[lo], c[hi] = c[lo] or band.low, c[hi] or band.high
    end
    c.additionalRadioMHz = c.additionalRadioMHz or {}

    for _, row in ipairs(c.fleet) do
        if row.type == "Yak_40" then
            row.type = "Yak-40"
        end

        -- Retire selections from the private paint pack only if no longer installed.
        if row.type == "Yak-40" or row.type == "B206-L3" then
            local aircraft = require("AirTrafficManager.aircraft")
            local retired = row.type == "B206-L3" and { Default = true }
                or {
                    ["AIR-FRANCE"] = true,
                    ["PAN AM"] = true,
                    ["Yak-40 EasyJet"] = true,
                    ["Yak-40 South-African-Airways"] = true,
                }
            if aircraft.hasType(row.type) then
                for i = #row.liveries, 1, -1 do
                    local paint = row.liveries[i]
                    if retired[paint] and not aircraft.hasLivery(row.type, paint) then
                        table.remove(row.liveries, i)
                        if #row.liveries == 0 then
                            row.liveries[1] = "__DCS_DEFAULT__"
                        end
                    end
                end
            end
        end

        if
            row.type == "B206-L3"
            and #row.liveries == 1
            and (row.liveries[1] == "__DCS_DEFAULT__" or row.liveries[1] == "Default")
        then
            row.liveries = bellPaints()
        end
    end

    c.protection = c.protection or "Realistic"
    M.syncAirports(c, airports)
    return c
end

return M
