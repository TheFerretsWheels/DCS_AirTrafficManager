-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
local Window = require("Window")
local U = require("AirTrafficManager.ui")
local Airports = require("AirTrafficManager.airports")
local Config = require("AirTrafficManager.configuration")
local Aircraft = require("AirTrafficManager.aircraft")
local Units = require("AirTrafficManager.units")
local Zones = require("AirTrafficManager.zones")
local Persistence = require("AirTrafficManager.persistence")
local Validation = require("AirTrafficManager.validation")
local Runtime = require("AirTrafficManager.runtime")
local M = {}
local window, content, statusLabel, config, theatre, airports, missionRef
local width, height, metric, placement, applyBlocked
local baseline
local current = "general"
local tabs = {
    { "General", "general" },
    { "Airports", "airports" },
    { "Flight types", "flights" },
    { "Zones", "zones" },
    { "Aircraft", "aircraft" },
    { "Comms", "comms" },
    { "Advanced", "advanced" },
    { "Review", "review" },
}
local tabButtons = {}
local onHide
local statusText = ""
local resetPending = false

-- Update the message below the settings panel.
local function status(t)
    statusText = tostring(t or "")
    Persistence.trace("Panel: " .. statusText)
    if statusLabel then
        local lines = U.wrap(statusText, 48)
        for i, label in ipairs(statusLabel) do
            label:setText(lines[i] or "")
            label:setTooltipText(statusText)
        end
    end
end

U.report = status

-- Check whether the manager is visible.
local function active()
    return missionRef ~= nil
        and require("me_mission").mission == missionRef
        and require("Mission.TheatreOfWarData").getName() == theatre
end

-- Reject edits after switching missions or theatres.
local function checkMission()
    if active() then
        return true
    end

    status("Mission changed. Reopen Air Traffic Manager before continuing.")
    return false
end

local render

-- Start map placement for the selected zone role.
local function place(role)
    if not checkMission() then
        return
    end

    if not placement then
        placement = Window.new(
            window:getPosition(),
            require("me_utilities").top_toolbar_h,
            width,
            78,
            "Left-click map to place a zone"
        )
        U.skin(placement, "windowSkinME")
        placement:setDraggable(false)
        placement:setResizable(false)
        local cancel = U.guard(function()
            Zones.cancel()
        end)
        U.button(placement, "Cancel placement (Esc or right-click)", 10, 37, width - 20, cancel)
        placement.onClose = cancel
        placement:addHotKeyCallback("escape", cancel)
    end

    local ok, err = Zones.place(
        role,
        U.guard(function(success, message)
            placement:setVisible(false)
            window:setVisible(true)
            if not checkMission() then
                return
            end

            config.zones = Zones.references()
            render("zones")
            status(message)
        end),
        active
    )
    if not ok then
        placement:setVisible(false)
        status(err)
        return
    end

    placement:setVisible(true)
    window:setVisible(false)
end

-- Rebuild the selected tab and refresh its controls.
render = function(tab)
    if not checkMission() then
        return
    end

    current = tab or current
    resetPending = false
    if content then
        window:removeWidget(content)
        content = nil
    end

    content = U.skin(require("ScrollPane").new(), "scrollPaneSkin_ME")
    local top = 82
    for key, btn in pairs(tabButtons) do
        btn:setState(key == current)
    end

    content:setBounds(3, top, width - 6, height - top - 101)
    window:insertWidget(content)
    local ctx = {
        metric = metric,
        status = status,
        refresh = function()
            render(current)
        end,
        place = place,
    }
    require("AirTrafficManager.panels." .. current)(content, config, ctx)
    content:updateWidgetsBounds()
    if current == "aircraft" then
        Persistence.trace("Aircraft: Lua layout complete, awaiting native redraw")
    end
end

-- Validate the draft and update the open mission.
local function apply(automatic)
    -- Report a failed apply operation.
    local function reject(why)
        status("Not applied. " .. why)
        if automatic then
            local host = require("me_mission")
            if host.showWarningMessageBox then
                host.showWarningMessageBox(
                    "Traffic settings were not applied. DCS will save the rest of the mission.\n"
                        .. why
                        .. "\nOpen Air Traffic Manager > Review.",
                    "Air Traffic Manager"
                )
            end
        else
            render("review")
        end
    end

    if not checkMission() then
        return
    end

    if applyBlocked then
        status("Invalid embedded settings. Reset twice to allow replacement.")
        return
    end

    config.zones = Zones.references()
    if automatic and baseline and Persistence.equal(baseline, config) then
        local stored = Persistence.load(missionRef)
        if not stored and #config.zones == 0 then
            return
        end

        -- Saving must also refresh added or replaced clips when the settings are unchanged.
        if
            stored
            and (not config.enabled or (not config.playCustomRadioAudio and Runtime.status(missionRef)))
        then
            return
        end
    end

    local errors, warnings = Validation.check(config, Aircraft)
    Persistence.trace(
        (automatic and "Auto-apply" or "Apply")
            .. " validation: "
            .. #errors
            .. " errors, "
            .. #warnings
            .. " warnings"
    )
    for _, message in ipairs(warnings) do
        Persistence.trace(message, true)
    end

    if #errors > 0 then
        for _, message in ipairs(errors) do
            Persistence.trace("Validation: " .. message, true)
        end

        reject(errors[1])
        return
    end

    local ok, err = Persistence.save(config, missionRef, airports, Runtime)
    if ok then
        baseline = Config.copy(config)
        if current == "review" and not automatic then
            render("review")
        end

        status(
            config.enabled and ("Runtime " .. Runtime.version .. " ready. Save the mission in DCS.")
                or "Traffic disabled. Save the mission in DCS."
        )
        resetPending = false
    else
        reject(tostring(err))
    end
end

-- Reload saved settings into the current draft.
local function load()
    if not checkMission() then
        return
    end

    local data, err = Persistence.load(missionRef)
    if data == nil then
        if err then
            applyBlocked = true
        end

        status(err or "No settings applied to this mission yet.")
        return
    end

    local parsed
    if not err then
        parsed, err = Config.fromSaved(data, theatre, airports)
    end

    if not parsed then
        applyBlocked = true
        status(err)
        return
    end

    applyBlocked = false
    config = parsed
    baseline = Config.copy(parsed)
    config.zones = Zones.references()
    render(current)
    if #parsed.airports < #data.airports or #parsed.scheduledFlights < #data.scheduledFlights then
        status("Unavailable airports or schedules removed. Review and save the mission.")
    else
        status("Loaded settings from the open mission.")
    end

    return true
end

-- Restore defaults only after confirmation.
local function reset()
    if not checkMission() then
        return
    end

    if not resetPending then
        resetPending = true
        status("Click Reset again to restore defaults. Native trigger zones will not be changed.")
        return
    end

    applyBlocked = false
    config = Config.installedDefaults(theatre, airports, Aircraft)
    config.zones = Zones.references()
    render("general")
    status("Defaults restored in memory.")
end

-- Dismiss the window and cancel pending placement.
function M.Hide()
    if placement and placement:getVisible() then
        Zones.cancel()
    end

    if window then
        window:setVisible(false)
    end

    if onHide then
        onHide()
    end
end

-- Build the editor window and its persistent controls.
local function create()
    window = Window.new(0, 0, width, height, "Air Traffic Manager")
    U.skin(window, "windowSkinME")
    window:setDraggable(false)
    window:setResizable(false)
    window.onClose = M.Hide
    local step = math.floor((width - 12) / 4)
    for i, t in ipairs(tabs) do
        local key = t[2]
        tabButtons[key] = U.tab(
            window,
            t[1],
            6 + ((i - 1) % 4) * step,
            34 + math.floor((i - 1) / 4) * 23,
            step - 2,
            function()
                render(key)
            end
        )
    end

    window.credit = U.label(window, "By TheFerretsWheels", 10, 0, width - 20, 19)
    statusLabel = {}
    for i = 1, 2 do
        statusLabel[i] = U.label(window, "", 10, 0, width - 20, 19)
    end

    window.apply = U.button(window, "Apply to mission", 6, 0, 140, function()
        apply(false)
    end)
    window.reload = U.button(window, "Reload settings", 150, 0, 132, load)
    window.reset = U.button(window, "Reset", 286, 0, width - 292, reset)
end

-- Align the window with the DCS toolbar.
local function dock()
    local layout = require("me_utilities")
    local sw, sh = require("dxgui").GetWindowSize()
    width = layout.right_toolbar_width
    height = sh - layout.top_toolbar_h - layout.bottom_toolbar_h
    if not window then
        create()
    end

    window:setBounds(sw - width, layout.top_toolbar_h, width, height)
    for i, label in ipairs(statusLabel) do
        label:setPosition(10, height - 97 + (i - 1) * 19)
    end

    window.credit:setPosition(10, height - 54)
    for _, btn in ipairs({ window.apply, window.reload, window.reset }) do
        local x = btn:getPosition()
        btn:setPosition(x, height - 31)
    end

    if placement then
        placement:setPosition(sw - width, layout.top_toolbar_h)
    end
end

-- Open the current mission and rebuild its selected panel.
function M.Show(closeCallback)
    onHide = closeCallback or onHide
    Zones.cancel("Zone placement cancelled by reopening manager")
    local ref = require("me_mission").mission
    if not ref then
        M.Hide()
        return
    end

    Persistence.install(function(saving)
        if saving == missionRef and active() and config and not applyBlocked then
            apply(true)
        end
    end, function(old, new)
        -- DCS reopens the file during Save. Keep a still-open panel bound to
        -- this verified reload, but never carry a draft into another mission.
        if old == missionRef and new and new.theatre == theatre then
            missionRef = new
            if not applyBlocked and Persistence.load(new) and Persistence.equal(config, baseline) then
                local ready, message = Runtime.status(new)
                if config.enabled and not ready then
                    status("Settings saved. " .. message)
                    Persistence.trace("Runtime verification failed: " .. message, true)
                else
                    status(
                        config.enabled and ("Mission saved. Runtime " .. Runtime.version .. " verified.")
                            or "Mission saved. Traffic disabled."
                    )
                end
            end
        end
    end)
    Aircraft.refresh()
    local t, a, pending = Airports.GetAvailable()
    if pending or (ref.theatre and t ~= ref.theatre) then
        M.Hide()
        status("Terrain loading. Reopen Air Traffic Manager after the map loads.")
        return
    end

    dock()
    metric = Units.isMetric()
    airports = a
    if not config or theatre ~= t or missionRef ~= ref then
        theatre, missionRef = t, ref
        config = Config.installedDefaults(t, a, Aircraft)
        config.zones = Zones.references()
        baseline = Config.copy(config)
        current = "general"
        applyBlocked = false
        local data, err = Persistence.load(ref)
        if data ~= nil or err then
            if load() then
                window:setVisible(true)
                return
            end
        else
            status("Add traffic zones and save in DCS to install the runtime.")
        end
    else
        Config.syncAirports(config, a)
    end

    config.zones = Zones.references()
    render(current)
    window:setVisible(true)
end

return M
