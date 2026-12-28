-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
local M = {}

-- Read unsigned little-endian fields without requiring Lua 5.3 string.unpack.
local function uint(bytes, offset, width)
    local n = 0
    for i = offset + width - 1, offset, -1 do
        n = n * 256 + bytes:byte(i)
    end

    return n
end

-- Skip metadata chunks and time the actual PCM sample data.
local function duration(bytes)
    if bytes:sub(1, 4) == "RIFF" and bytes:sub(9, 12) == "WAVE" then
        local i = 13
        local rate, count
        while i + 7 <= #bytes do
            local tag, size = bytes:sub(i, i + 3), uint(bytes, i + 4, 4)
            if i + 7 + size > #bytes then
                return
            end

            if tag == "fmt " and size >= 16 and uint(bytes, i + 8, 2) == 1 then
                rate = uint(bytes, i + 16, 4)
            elseif tag == "data" then
                count = size
            end

            i = i + 8 + size + size % 2
        end

        if rate and rate > 0 and count and count > 0 then
            return count / rate, "wav"
        end
    elseif bytes:sub(1, 4) == "OggS" and bytes:sub(29, 35) == "\1vorbis" and #bytes >= 44 then
        -- Vorbis stores the final sample position on the last page.
        local rate = uint(bytes, 41, 4)
        local i, samples = 1, 0
        while i + 26 <= #bytes and bytes:sub(i, i + 3) == "OggS" do
            local segments = bytes:byte(i + 26)
            local nextPage = i + 27 + segments
            if nextPage - 1 > #bytes then
                return
            end
            for j = i + 27, nextPage - 1 do
                nextPage = nextPage + bytes:byte(j)
            end

            if nextPage - 1 > #bytes then
                return
            end
            samples = uint(bytes, i + 6, 8)
            i = nextPage
        end

        if samples > 0 and rate > 0 and i == #bytes + 1 then
            return samples / rate, "ogg"
        end
    end
end

-- Read one recording at a time to bound memory during large imports.
local function read(path)
    local file = io.open(path, "rb")
    if not file then
        return
    end
    local bytes = file:read("*a")
    file:close()
    return bytes
end

-- Recognise only our own key and filename pairs.
local function owned(key, name)
    return type(key) == "string"
        and type(name) == "string"
        and (name == key .. ".wav" or name == key .. ".ogg")
        and key:match("^ATMRadio_%d+_(%d+)_%d+_%d+$")
end

-- Stage new files under private names. Do not replace other mission resources.
local function import(dict, map, wanted)
    local fs = require("lfs")
    local root = fs.writedir() .. "Mods/AirTrafficManager/Custom Radio Audio/"
    assert(fs.attributes(root, "mode") == "directory", "Missing Custom Radio Audio folder")
    local names = {}
    for name in fs.dir(root) do
        local ext = name:lower():sub(-4)
        if
            (ext == ".wav" or ext == ".ogg")
            and name:sub(1, 2) ~= "._"
            and fs.attributes(root .. name, "mode") == "file"
        then
            names[#names + 1] = name
        end
    end

    table.sort(names)
    local total, count = 0, 0
    for i, name in ipairs(names) do
        local path = root .. name
        local bytes = assert(read(path), "Cannot read " .. name)
        local seconds, ext = duration(bytes)
        if seconds and seconds > 0 and seconds <= 86400 then
            local base = string.format("ATMRadio_%04d_%d_%d_", i, math.ceil(seconds * 1000), #bytes)
            local n = 0
            local key, file, target, old
            repeat
                key = base .. n
                file = key .. "." .. ext
                target = tempMissionPath .. "l10n/DEFAULT/" .. file
                old = read(target)
                n = n + 1
            until (not map[key] or map[key] == file) and (not old or old == bytes)
            if not old then
                assert(
                    dict.insertFileIntoMission(path, file, key, "DEFAULT") and read(target) == bytes,
                    "Could not stage " .. name
                )
            end

            wanted[key] = file
            total, count = total + #bytes, count + 1
        else
            local log = require("log")
            log.write(
                "AirTrafficManager",
                log.WARNING,
                "(AirTrafficManager) [EDITOR] Unsupported audio skipped: " .. name
            )
        end
    end

    assert(count > 0, "No playable PCM WAV or Vorbis OGG in Custom Radio Audio")
    local log = require("log")
    log.write(
        "AirTrafficManager",
        log.INFO,
        string.format("(AirTrafficManager) [EDITOR] Custom radio: %d clips, %.1f MiB", count, total / 1048576)
    )
end

-- Apply imports from the editor only. Status checks reuse the mission's playlist.
function M.plan(dict, map, config, refresh)
    local current, wanted = {}, {}
    for key, name in pairs(map) do
        if owned(key, name) then
            current[key] = name
        end
    end

    if config and config.playCustomRadioAudio then
        if refresh then
            import(dict, map, wanted)
        else
            for key, name in pairs(current) do
                wanted[key] = name
            end
        end
    end

    local lines, changed = {}, false
    for key, name in pairs(wanted) do
        local ms = tonumber(owned(key, name))
        lines[#lines + 1] = string.format("{file=%q,ms=%d},", "l10n/DEFAULT/" .. name, ms)
        if not current[key] then
            changed = true
        end
    end

    for key in pairs(current) do
        if not wanted[key] then
            changed = true
        end
    end

    table.sort(lines)
    -- Commit only after both Lua resources have been staged successfully.
    local function commit()
        for key in pairs(current) do
            map[key] = nil
        end
        for key, name in pairs(wanted) do
            map[key] = name
        end
    end

    return { lines = lines, changed = changed, commit = commit }
end

return M
