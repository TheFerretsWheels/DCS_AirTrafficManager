-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
-- Use the editor's module strip and toggle registry. The bootstrap may run
-- either before toolbar.create or after the editor has already opened.
local M = {}
local log = require("log")
local installed, host, button

-- Build the toolbar icon states from the DCS button skin.
local function iconSkin(toolbar)
    local skin = require("AirTrafficManager.configuration").copy(toolbar.toggleButtonAirplane:getSkin())
    local states = skin.skinData.states
    for name, variants in pairs(states) do
        for index, part in pairs(variants) do
            if part.picture then
                local active = index == 2 or name == "pressed"
                part.picture.file = "MissionEditor/modules/AirTrafficManager/Images/"
                    .. (active and "traffic_active.png" or "traffic.png")
            end
        end
    end

    return skin
end

-- Close the panel and release the toolbar toggle.
local function hide()
    local editor = package.loaded["AirTrafficManager.window"]
    if type(editor) == "table" then
        editor.Hide()
    end

    if button then
        button:setState(false)
    end
end

-- Check that a mission is open for editing.
local function available()
    local planner = rawget(_G, "isPlannerMission")
    return not require("me_map_window").isEmptyME() and not (planner and planner())
end

local scannedMission, scannedTheatre

-- Refresh the toolbar and scan after a mission change.
local function sync()
    if not button then
        return
    end

    local enabled = available()
    button:setEnabled(enabled)
    if not enabled then
        hide()
        scannedMission = nil
        return
    end

    local hostMission = package.loaded["me_mission"]
    local mission = hostMission and hostMission.mission
    if mission and (mission ~= scannedMission or mission.theatre ~= scannedTheatre) then
        scannedMission, scannedTheatre = mission, mission.theatre
        local ok, err = pcall(function()
            local t, _, pending = require("AirTrafficManager.airports").GetAvailable()
            if pending or t ~= mission.theatre then
                scannedMission = nil
            end
        end)
        if not ok then
            scannedMission = nil
        end

        if not ok then
            log.write(
                "AirTrafficManager",
                log.WARNING or log.INFO,
                "Airport scan deferred: " .. tostring(err)
            )
        end
    end
end

-- Attach one toggle to the current toolbar.
local function attach(toolbar)
    local strip = toolbar.pModME
    if not strip or strip == host then
        return
    end

    hide()
    local _, offset = strip:getSize()
    local btn = require("ToggleButton").new()
    btn:setSkin(iconSkin(toolbar))
    btn:setBounds(3, offset, 44, 18)
    btn:setTooltipText("Air Traffic Manager")
    -- Mirror DCS's two-column layout if the extra row would cover Exit.
    local _, y = strip:getPosition()
    local _, h = toolbar.window:getSize()
    if y + offset + 18 > h - 40 and toolbar.getWidth() == 50 then
        toolbar.window:setSize(100, h)
        toolbar.window.panel:setSize(100, h)
        toolbar.pMap:setPosition(50, 0)
        toolbar.pMC:setPosition(50, 116)
        strip:setPosition(50, 116)
        toolbar.width = 100
    end

    strip:insertWidget(btn)
    strip:setSize(56, offset + 23)
    host, button = strip, btn
    toolbar.registerToggleButtonCallback(btn, function(on)
        if button ~= btn then
            return
        end

        if not on or not available() then
            hide()
            return
        end

        local ok, err = pcall(function()
            require("AirTrafficManager.window").Show(function()
                btn:setState(false)
            end)
        end)
        if not ok then
            hide()
            log.write("AirTrafficManager", log.ERROR, "(AirTrafficManager) [EDITOR] " .. tostring(err))
        end
    end)
    sync()
    log.write(
        "AirTrafficManager",
        log.INFO,
        "(AirTrafficManager) [EDITOR] Toolbar registered in pModME at offset " .. offset
    )
end

-- Hook editor toolbar creation and refresh events.
function M.Install()
    if installed then
        return
    end

    local toolbar = require("me_toolbar")

    -- Catch host UI errors and log the cause.
    local function attempt(fn, ...)
        local ok, err = pcall(fn, ...)
        if not ok then
            log.write("AirTrafficManager", log.ERROR, "(AirTrafficManager) [EDITOR] " .. tostring(err))
        end
    end

    local create, show, update = toolbar.create, toolbar.show, toolbar.updateEnabledButtons
    toolbar.create = function(...)
        local result = create(...)
        attempt(attach, toolbar)
        return result
    end

    toolbar.show = function(visible, ...)
        local result = show(visible, ...)
        if visible then
            attempt(attach, toolbar)
            attempt(sync)
        else
            attempt(hide)
        end

        return result
    end

    toolbar.updateEnabledButtons = function(...)
        local result = update(...)
        attempt(sync)
        return result
    end

    installed = true
    attempt(attach, toolbar)
end

return M
