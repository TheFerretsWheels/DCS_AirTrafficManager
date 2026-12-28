-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
-- Register the editor controls.

local log = require("log")

local success, err = pcall(function()
    local menu = require("AirTrafficManager.menu")

    menu.Install()
end)

if success then
    log.write("AirTrafficManager", log.INFO, "(AirTrafficManager) [EDITOR] Extension initialised")
else
    log.write(
        "AirTrafficManager",
        log.ERROR,
        "(AirTrafficManager) [EDITOR] Initialisation failed: " .. tostring(err)
    )
end
