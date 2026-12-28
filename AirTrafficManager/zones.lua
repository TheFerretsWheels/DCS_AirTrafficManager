-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
local TZ = require("Mission.TriggerZoneData")
local Map = require("me_map_window")
local log = require("log")
local M = {}
local prefix = { inbound = "Inbound_Spawn_", outbound = "Outbound_Despawn_", avoid = "Avoid_" }
local colors = { inbound = { 0.15, 0.55, 1, 0.45 }, outbound = { 0.18, 0.85, 0.35, 0.45 }, avoid = {
    1,
    0.2,
    0.2,
    0.45,
} }
local pending

-- Infer the role from the trigger zone prefix.
local function roleFor(name)
    for role, p in pairs(prefix) do
        if name:sub(1, #p) == p then
            return role
        end
    end
end

-- Find recognised zones and sort them by name.
function M.list()
    local out = {}
    for _, id in ipairs(TZ.getTriggerZoneIds() or {}) do
        local name = TZ.getTriggerZoneName(id)
        local role = type(name) == "string" and roleFor(name)
        if role then
            out[#out + 1] = {
                name = name,
                role = role,
                id = id,
                radiusMetres = TZ.getTriggerZoneRadius(id),
                shape = TZ.getTriggerZoneType(id),
            }
        end
    end

    table.sort(out, function(a, b)
        return a.name < b.name
    end)
    return out
end

-- Validate polygon vertices before saving.
function M.geometryErrors()
    local errors = {}
    local geometry = require("AirTrafficManager.Scripts.AirTrafficData").geometry
    local seen = {}
    for _, z in ipairs(M.list()) do
        local reason
        if seen[z.name] then
            reason = "duplicate zone name"
        elseif z.shape == 2 then
            if z.role ~= "avoid" then
                reason = "use a circle for entry or exit"
            else
                local ok, points = pcall(TZ.getTriggerZonePoints, z.id)
                local _, why = geometry.polygon(ok and points or nil, 0, 0)
                reason = why
            end
        elseif z.shape ~= 0 then
            reason = "unsupported zone shape"
        elseif type(z.radiusMetres) ~= "number" or not (z.radiusMetres > 0 and z.radiusMetres <= 1e8) then
            reason = "invalid radius"
        end

        seen[z.name] = true
        if reason then
            errors[#errors + 1] = z.name .. ": " .. reason
        end
    end

    return errors
end

-- Store only zone names and roles in the mission.
function M.references()
    local out = {}
    for _, z in ipairs(M.list()) do
        out[#out + 1] = { name = z.name, role = z.role }
    end

    return out
end

-- Choose the next unused number for this role.
function M.nextName(role)
    local p = assert(prefix[role], "Unknown zone role")
    local used, max = {}, 0
    for _, id in ipairs(TZ.getTriggerZoneIds() or {}) do
        local name = TZ.getTriggerZoneName(id)
        if type(name) == "string" then
            used[name] = true
            local suffix = name:match("^" .. p .. "(%d+)$")
            if suffix and #suffix <= 9 then
                max = math.max(max, tonumber(suffix))
            end
        end
    end

    local n = max + 1
    while used[p .. n] do
        n = n + 1
    end

    return p .. n
end

-- Restore the previous map input mode.
local function restore(p)
    local ok, restored = pcall(function()
        if Map.getState() ~= p.state then
            return true
        end

        local target = p.prior
        if p.valid and not p.valid() then
            target = Map.getPanState()
        end

        if not target then
            return false
        end

        Map.setState(target)
        return Map.getState() == target
    end)
    return ok and restored
end

-- Cancel the active placement session.
function M.cancel(message)
    if not pending then
        return
    end

    local p = pending
    pending = nil
    if not restore(p) then
        message = "Placement cancelled. Select a map mode to resume."
    end

    p.done(false, message or "Zone placement cancelled")
end

-- Capture the next map click for a new trigger zone.
function M.place(role, done, valid)
    assert(prefix[role], "Unknown zone role")
    if pending then
        M.cancel()
    end

    local prior = Map.getState()
    if not prior then
        return false, "No active map"
    end

    local pan = Map.getPanState() or prior
    local state = {}

    -- Pass unused mouse input to the native pan tool.
    local function forward(method, ...)
        if pan and type(pan[method]) == "function" then
            pcall(pan[method], pan, ...)
        end
    end

    -- Ignore double clicks during placement.
    function state:onMouseDoubleClick() end

    -- Create the zone at the selected map position.
    function state:onMouseDown(x, y, button)
        if not pending or pending.state ~= self then
            return
        end

        if Map.getState() ~= self or (valid and not valid()) then
            M.cancel("Mission or map mode changed. Placement cancelled.")
            return
        end

        if button == 3 then
            M.cancel()
            return
        end

        if button ~= 1 then
            forward("onMouseDown", x, y, button)
            return
        end

        local ok, result = pcall(function()
            local north, east = Map.getMapPoint(x, y)
            assert(type(north) == "number" and type(east) == "number", "Map coordinate conversion failed")
            local name = M.nextName(role)
            local id = TZ.addTriggerZone(
                name,
                north,
                east,
                role == "avoid" and 37040 or 3048,
                {},
                colors[role],
                0,
                {}
            )
            assert(id ~= nil, "DCS did not return a zone ID")
            return TZ.getTriggerZoneName(id) or name
        end)
        local p = pending
        pending = nil
        if p then
            local restored = restore(p)
            local message = ok and ("Created " .. result) or tostring(result)
            if not restored then
                message = message .. ". Could not restore map mode."
            end

            p.done(ok, message)
        end

        if not ok then
            log.write("AirTrafficManager", log.ERROR, "(AirTrafficManager) [EDITOR] " .. tostring(result))
        end
    end

    -- Forward non-placement button releases.
    function state:onMouseUp(x, y, button)
        if button ~= 1 then
            forward("onMouseUp", x, y, button)
        end
    end

    -- Keep map dragging available during placement.
    function state:onMouseDrag(dx, dy, button, x, y)
        if button ~= 1 then
            forward("onMouseDrag", dx, dy, button, x, y)
        end
    end

    -- Update native cursor handling.
    function state:onMouseMove(x, y)
        forward("onMouseMove", x, y)
    end

    -- Preserve map zoom controls.
    function state:onMouseWheel(x, y, clicks)
        forward("onMouseWheel", x, y, clicks)
    end

    pending = { state = state, prior = prior, done = done, valid = valid }
    local ok, err = pcall(Map.setState, state)
    local checked, active = pcall(Map.getState)
    if not ok or not checked or active ~= state then
        pending = nil
        pcall(Map.setState, prior)
        return false, tostring(err or "Cannot enter map placement mode")
    end

    return true
end

return M
