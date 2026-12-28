-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
local compatibility = require("AirTrafficManager.compatibility")
local Radio = require("AirTrafficManager.radioAudio")
-- DCS owns the mission archive. Register only the two managed DEFAULT resources.
local M = { version = "R1.0" }
local title = "Initialize AirTrafficManager"
local label = title .. " [" .. M.version .. "]"
local files = { "AirTrafficData.Lua", "AirTraffic.lua" }
local folder = "MissionEditor/modules/AirTrafficManager/Scripts/"

-- Read a script as bytes for exact comparisons.
local function read(path)
    local f = io.open(path, "rb")
    if not f then
        return nil
    end

    local bytes = f:read("*a")
    f:close()
    return bytes
end

-- Resolve a DCS predicate name from either representation.
local function predicate(node)
    local p = node and node.predicate
    return type(p) == "table" and p.name or p
end

-- Identify managed triggers and protect unrelated mission resources.
local function inspect(ref, config, refresh)
    local dict = require("dictionary")
    local maps = dict.getMapResource()
    local map = assert(maps.DEFAULT, "No DEFAULT resource dictionary")
    local items, byName, byKey = {}, {}, {}
    assert(tempMissionPath and tempMissionPath ~= "", "Mission staging folder unavailable")
    for i, name in ipairs(files) do
        local bytes = read(folder .. name)
        assert(bytes and #bytes > 0, "Missing editor file " .. name)
        if name == "AirTrafficData.Lua" then
            bytes = require("AirTrafficManager.aircraft").embed(bytes)
            bytes = require("AirTrafficManager.airports").embed(bytes)
        end

        local path = tempMissionPath .. "l10n/DEFAULT/" .. name
        local item = { index = i, name = name, path = path, bytes = bytes, old = read(path) }
        items[i] = item
        byName[name:lower()] = item
        byName[compatibility.resources[i]:lower()] = item
    end

    for key, value in pairs(map) do
        local item = type(value) == "string" and byName[value:lower()]
        if item then
            assert(
                not item.key and (value == item.name or value == compatibility.resources[item.index]),
                "Conflicting resource " .. value
            )
            item.previousName = value
            item.key = key
            byKey[key] = item
        end
    end

    local found
    for _, rule in ipairs(ref.trigrules or {}) do
        local actions = rule.actions or {}
        local owned = compatibility.owns(rule.comment)
            or rule.comment == title
            or (rule.comment or ""):match("^Initialize AirTrafficManager %[R%d[%d%.]*%]$")
        for _, action in ipairs(actions) do
            if predicate(action) == "a_do_script_file" and byKey[action.file] and not owned then
                error("Traffic script already used by another trigger. Check Triggers.", 0)
            end
        end

        if owned then
            assert(not found, "Duplicate traffic triggers. Check Triggers.")
            assert(
                predicate(rule) == "triggerOnce"
                    and (rule.eventlist or "") == ""
                    and #(rule.rules or {}) == 1
                    and predicate(rule.rules[1]) == "c_time_after"
                    and rule.rules[1].seconds == 1
                    and #actions == 2,
                "Custom traffic trigger. Check Triggers."
            )
            for i, action in ipairs(actions) do
                assert(
                    predicate(action) == "a_do_script_file"
                        and action.file
                        and (byKey[action.file] == items[i] or (not map[action.file] and not items[i].key)),
                    "Custom traffic actions. Check Triggers."
                )
            end

            found = rule
        end
    end

    config = config or (ref.generatorParams and ref.generatorParams.AirTrafficManager)
    local audio = Radio.plan(dict, map, config, refresh)
    if #audio.lines > 0 then
        local bytes = items[1].bytes
        local at = assert(bytes:find("return AirTrafficData%s*$"))
        items[1].bytes = bytes:sub(1, at - 1)
            .. "AirTrafficData.radioClips={\n"
            .. table.concat(audio.lines, "\n")
            .. "\n}\n"
            .. bytes:sub(at)
    end

    local ready = found and found.comment == label and not audio.changed
    for _, item in ipairs(items) do
        if not found and (item.key or item.old) and item.old ~= item.bytes then
            error("Unmanaged resource " .. item.name .. ". Check Triggers.", 0)
        end

        if item.key then
            for locale, values in pairs(maps) do
                assert(locale == "DEFAULT" or not values[item.key], "Localized traffic script conflict")
            end
        end

        if item.previousName and item.previousName ~= item.name then
            assert(found and not item.old, "Legacy script conflicts with an existing mission resource")
            ready = false
        end

        if not item.key or item.old ~= item.bytes then
            ready = false
        end
    end

    return { audio = audio, items = items, map = map, maps = maps, dict = dict, rule = found, ready = ready }
end

-- Check the trigger and embedded files without writing.
function M.status(ref)
    local ok, s = pcall(inspect, ref)
    if not ok then
        return false, tostring(s)
    end

    if s.ready then
        return true, M.version .. " ready. Both scripts and startup trigger verified."
    end

    return false, s.rule and "Runtime update pending on save." or "Runtime will be installed on save."
end

-- Stage both scripts and update the managed trigger.
local function prepare(ref, config, refresh)
    local s = inspect(ref, config, refresh)
    if s.ready then
        return "verified"
    end

    local dict = s.dict

    -- Reserve a resource key unused across locales.
    local function allocate()
        for i = 1, 10000 do
            local key = dict.getNewResourceId("Action")
            local free = true
            for _, values in pairs(s.maps) do
                if values[key] then
                    free = false
                end
            end

            if free then
                return key
            end
        end

        error("Unable to allocate resource key")
    end

    local actions = {}
    for i, item in ipairs(s.items) do
        item.key = item.key or allocate()
        actions[i] = { predicate = "a_do_script_file", file = item.key }
    end

    local trigger = require("me_trigrules").loadTriggers({
        {
            comment = label,
            predicate = "triggerOnce",
            eventlist = "",
            rules = { { predicate = "c_time_after", seconds = 1 } },
            actions = actions,
        },
    })[1]
    assert(
        trigger
            and predicate(trigger) == "triggerOnce"
            and predicate(trigger.rules[1]) == "c_time_after"
            and predicate(trigger.actions[1]) == "a_do_script_file"
            and predicate(trigger.actions[2]) == "a_do_script_file",
        "DCS trigger conversion failed"
    )
    local touched = {}
    local ok, why = pcall(function()
        for _, v in ipairs(s.items) do
            if v.old ~= v.bytes then
                touched[#touched + 1] = v
                assert(
                    dict.insertFileIntoMission(folder .. v.name, v.name, v.key, "DEFAULT"),
                    "Cannot stage " .. v.name
                )
                if v.name == "AirTrafficData.Lua" and v.bytes ~= read(folder .. v.name) then
                    local file = assert(io.open(v.path, "wb"))
                    -- Some DCS file wrappers return nil on success. Verify persisted bytes below.
                    file:write(v.bytes)
                    file:close()
                end

                assert(read(v.path) == v.bytes, "Resource verification failed for " .. v.name)
            end
        end
    end)
    if not ok then
        for _, v in ipairs(touched) do
            if v.old then
                local f = assert(io.open(v.path, "wb"))
                f:write(v.old)
                f:close()
                assert(read(v.path) == v.old, "Could not restore " .. v.name)
            end
        end

        error(why, 0)
    end

    for _, v in ipairs(s.items) do
        s.map[v.key] = v.name
    end

    s.audio.commit()
    if s.rule then
        s.rule.actions = trigger.actions
        s.rule.comment = label
    else
        ref.trigrules = ref.trigrules or {}
        table.insert(ref.trigrules, trigger)
    end

    return s.rule and "updated" or "installed"
end

-- Prepare mission resources and return any staging error.
function M.ensure(ref, config, refresh)
    return pcall(prepare, ref, config, refresh)
end

-- Remove registered clips even if managed flights are disabled.
function M.clearRadio()
    local dict = require("dictionary")
    Radio.plan(dict, dict.getMapResource().DEFAULT, nil, false).commit()
end

return M
