-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
local compatibility = require("AirTrafficManager.compatibility")
-- me_mission.unload explicitly carries generatorParams into the .miz mission table.
-- Never write the archive directly or execute configuration files.
local Config = require("AirTrafficManager.configuration")
local M = {}
local log = require("log")

-- Write an editor diagnostic.
function M.trace(text, warning)
    log.write(
        "AirTrafficManager",
        warning and (log.WARNING or log.INFO) or log.INFO,
        "(AirTrafficManager) [EDITOR] " .. tostring(text)
    )
end

-- Compare saved settings while allowing DCS numeric rounding.
function M.equal(a, b)
    if a == b then
        return true
    end

    -- DCS writes decimal text with limited significant digits.
    if type(a) == "number" and type(b) == "number" then
        return math.abs(a - b) <= 1e-12 * math.max(1, math.abs(a), math.abs(b))
    end

    if type(a) ~= "table" or type(b) ~= "table" then
        return false
    end

    for k, v in pairs(a) do
        if not M.equal(v, b[k]) then
            return false
        end
    end

    for k in pairs(b) do
        if a[k] == nil then
            return false
        end
    end

    return true
end

-- Check that the draft still belongs to the open mission.
local function container(ref)
    if not ref or require("me_mission").mission ~= ref then
        return nil, "Mission changed. Reopen AirTrafficManager."
    end

    local params = ref.generatorParams
    if params ~= nil and (type(params) ~= "table" or getmetatable(params)) then
        return nil, "Unexpected mission generator data. No changes made."
    end

    return params or {}
end

-- Read stored settings without modifying the mission.
function M.load(ref)
    local params, err = container(ref)
    if not params then
        return nil, err
    end

    return params.AirTrafficManager or params[compatibility.settings]
end

-- Validate a snapshot before replacing the managed settings.
function M.save(c, ref, airports, runtime)
    local params, err = container(ref)
    if not params then
        return nil, err
    end

    local snapshot, why = Config.fromSaved(c, c.theatre, airports)
    if not snapshot then
        return nil, why
    end

    if runtime and not snapshot.enabled and not snapshot.playCustomRadioAudio and runtime.clearRadio then
        runtime.clearRadio()
    end

    if runtime and snapshot.enabled then
        local ready, result = runtime.ensure(ref, snapshot, snapshot.playCustomRadioAudio)
        if not ready then
            M.trace("Runtime preparation failed: " .. tostring(result), true)
            return nil, result
        end

        M.trace("Runtime " .. runtime.version .. " " .. result)
    end

    -- Replace only after all validation and copying succeeds.
    params.AirTrafficManager = snapshot
    params[compatibility.settings] = nil
    ref.generatorParams = params
    M.trace(
        string.format(
            "Embedded schema %d, terrain=%s, fleet=%d, zones=%d",
            snapshot.schemaVersion,
            snapshot.theatre,
            #snapshot.fleet,
            #snapshot.zones
        )
    )
    return true
end

-- DCS save_mission builds the mission table and normally reloads the .miz.
-- Prepare data before it starts and leave all archive handling to the editor.
local installed = false

-- Bridge the native save and reload callbacks.
function M.install(beforeSave, afterReload)
    if installed then
        return
    end

    local host = require("me_mission")
    local original = host.save_mission
    if type(original) ~= "function" then
        M.trace("DCS save hook unavailable. Reopen the editor before saving traffic settings.", true)
        return
    end

    host.save_mission = function(filename, ...)
        local ref = host.mission
        local ok, expected = pcall(function()
            beforeSave(ref)
            return M.load(ref)
        end)
        if not ok then
            M.trace("Save preparation failed: " .. tostring(expected), true)
        end

        local saved = original(filename, ...)
        local checked, err = pcall(function()
            if not saved then
                M.trace("DCS save failed", true)
                return
            end

            local reloaded = host.mission ~= ref
            local actual, loadError = M.load(host.mission)
            local verified = ok and reloaded and expected ~= nil and M.equal(expected, actual)
            local name = tostring(filename):match("[^/\\]+$") or "mission"
            M.trace(
                "DCS saved "
                    .. name
                    .. " reload="
                    .. tostring(reloaded)
                    .. " embedded="
                    .. tostring(actual ~= nil)
                    .. " snapshotMatch="
                    .. (reloaded and expected ~= nil and tostring(verified) or "unchecked"),
                reloaded and ok and expected ~= nil and not verified
            )
            if reloaded and ok and not loadError and (verified or (expected == nil and actual == nil)) then
                afterReload(ref, host.mission)
            end
        end)
        if not checked then
            M.trace("Save check failed: " .. tostring(err), true)
        end

        return saved
    end

    installed = true
    M.trace("Native mission save callback installed")
end

return M
