-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
local M = {}

-- Read the editor unit preference.
function M.isMetric()
    local ok, o = pcall(require, "Options.Data")
    if ok and o.getDifficulty then
        local good, v = pcall(o.getDifficulty, "units")
        if good then
            return v == "metric"
        end
    end

    return false
end

-- Choose a conversion factor for the displayed units.
function M.scale(kind, metric)
    if not metric then
        return 1
    end

    if kind == "height" then
        return 0.3048
    end

    if kind == "distance" or kind == "speed" then
        return 1.852
    end

    return 1
end

-- Draw a static caption.
function M.label(kind, metric)
    if kind == "height" then
        return metric and "m" or "ft"
    end

    if kind == "distance" then
        return metric and "km" or "nm"
    end

    if kind == "speed" then
        return metric and "km/h" or "kt"
    end

    return ""
end

-- Round a stored quantity for the editor.
function M.display(v, kind, metric)
    return math.floor(v * M.scale(kind, metric) * 10 + 0.5) / 10
end

-- Convert an edited value back to mission units.
function M.canonical(v, kind, metric)
    return v / M.scale(kind, metric)
end

return M
