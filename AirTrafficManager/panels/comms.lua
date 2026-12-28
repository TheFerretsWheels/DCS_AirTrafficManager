-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
local bands = require("AirTrafficManager.Scripts.AirTrafficData").radioBands
-- Configure radio settings and F10 flight reports.

local U = require("AirTrafficManager.ui")

local frequency = { min = 118, max = 136.975, step = 0.025, decimal = true, format = "%.3f" }

-- Offer the next unused 25 kHz step, wrapping at the top of the AM band.
local function addChannel(c, ctx)
    local extra = c.additionalRadioMHz
    local last = extra[#extra] or c.radioFrequencyMHz
    local used = { [math.floor(c.radioFrequencyMHz * 1000 + 0.5)] = true }
    for _, mhz in ipairs(extra) do
        used[math.floor(mhz * 1000 + 0.5)] = true
    end

    local stepKhz = 25
    local firstKhz = 118000
    local slots = (136975 - firstKhz) / stepKhz + 1
    local current = math.floor((math.floor(last * 1000 + 0.5) - firstKhz) / stepKhz)
    for offset = 1, slots do
        local khz = firstKhz + (current + offset) % slots * stepKhz
        if not used[khz] and #extra < slots - 1 then
            extra[#extra + 1] = khz / 1000
            ctx.refresh()
            return
        end
    end

    ctx.status("No more channels available.")
end

-- Keep the original primary channel and allow additional rows to be removed.
return function(p, c, ctx)
    U.title(p, "Radio and flight identification", 10)
    U.check(p, "Allow AI radio chatter", 12, 48, 340, c, "allowRadioChatter")
    U.check(p, "Show civilian traffic and radio in F10", 12, 84, 340, c, "showF10")
    U.label(p, "Flight name prefix", 12, 122, 220)
    U.edit(p, 240, 122, 112, c, "flightPrefix")

    U.label(p, "AM channels (MHz)", 12, 160, 190)
    U.button(p, "+ Add channel", 218, 160, 134, function()
        addChannel(c, ctx)
    end)

    local y =
        U.lines(p, "Airfields share these channels. A flight activates its nearest hub within 75 NM.", 192)
    U.label(p, "1  Primary", 12, y, 110)
    U.number(p, 130, y, 112, c, "radioFrequencyMHz", frequency)
    y = y + 34

    for i in ipairs(c.additionalRadioMHz) do
        local index = i
        U.label(p, "Channel " .. (index + 1), 12, y, 110)
        U.number(p, 130, y, 112, c.additionalRadioMHz, index, frequency)
        U.button(p, "Remove", 250, y, 102, function()
            table.remove(c.additionalRadioMHz, index)
            ctx.refresh()
        end)
        y = y + 34
    end

    y = U.lines(
        p,
        "F10 > Other > Air Traffic Manager shows the nearest 20 flights within 75 NM or the closest active hub per frequency for 15 seconds.",
        y + 6
    )
    U.title(p, "Custom radio chatter", y + 8)
    U.check(p, "Play custom radio audio", 12, y + 40, 340, c, "playCustomRadioAudio")
    y = U.lines(p, "Gaps after each clip depend on aircraft using this channel at this airfield.", y + 74)
    U.label(p, "Aircraft", 12, y, 110)
    U.label(p, "Min (s)", 130, y, 100)
    U.label(p, "Max (s)", 246, y, 106)
    y = y + 26
    for _, band in ipairs(bands) do
        U.label(p, band.label, 12, y, 110)
        U.number(p, 130, y, 100, c, band.key .. "Min", { min = 1, max = 3600 })
        U.number(p, 246, y, 106, c, band.key .. "Max", { min = 1, max = 3600 })
        y = y + 34
    end
    y = U.lines(p, "Save PCM WAV or Vorbis OGG files in", y + 6)
    U.label(p, [[.\Saved Games\DCS\Mods\AirTrafficManager\]], 12, y, 344)
    U.label(p, "Custom Radio Audio", 12, y + 20, 344)
    y = U.lines(p, "Save the mission with Air Traffic Manager open to update settings and clips.", y + 48)
    U.title(p, "Flight protection", y + 10)
    U.combo(
        p,
        12,
        y + 46,
        330,
        { { id = "Realistic" }, { id = "Protected" }, { id = "Invulnerable" } },
        c.protection,
        function(id)
            c.protection = id
        end
    )
    y = U.lines(
        p,
        "Realistic is the default. SAMs will engage managed aircraft from enemy coalitions and 'Avoid' zones should be used around SAM engagement areas and active warzones",
        y + 82
    )
    U.lines(
        p,
        "Protected hides managed flights from AI. Invulnerable prevents damage but allows AI detection.",
        y + 12
    )
end
