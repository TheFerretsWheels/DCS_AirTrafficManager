-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
local Data = require("AirTrafficManager.Scripts.AirTrafficData")
local M = {}
-- Conservative whitelist. Ambiguous, military and government liveries are not auto-offered.
local approved = {
    A_320 = {
        "Airbus Neo",
        "Aeroflot",
        "Aeroflot 1",
        "Air Asia",
        "Air Berlin",
        "Air Berlin FFO",
        "Air Berlin OLT",
        "Air Berlin retro",
        "Air France",
        "Air Moldova",
        "Al Maha",
        "Alitalia",
        "American Airlines",
        "British Airways",
        "Cebu Pacific",
        "Condor",
        "Delta Airlines",
        "Easy Jet",
        "Easy Jet Berlin",
        "Easy Jet w",
        "Edelweiss",
        "Emirates",
        "Etihad",
        "Eurowings",
        "Eurowings BVB09",
        "Eurowings Europa Park",
        "Fly Georgia",
        "Fly Niki",
        "Frontier",
        "German Wings",
        "Gulf Air",
        "Iberia",
        "Iran Air",
        "Jet Blue NY",
        "JetBlue",
        "jetBlue FDNY",
        "Kish Air",
        "Kuwait Airways",
        "Lufthansa",
        "Lufthansa New",
        "MEA",
        "Qatar",
        "S7",
        "SAS",
        "Saudi Gulf",
        "Saudia",
        "Small Planet",
        "Star Alliance",
        "SWISS",
        "Thomas Cook",
        "Tunis Air",
        "Turkish Airlines",
        "United",
        "Ural Airlines",
        "US Airways",
        "Vietnam Airlines",
        "Virgin",
        "WiZZ",
        "WiZZ Budapest",
        "WOW",
    },
    A_330 = {
        "Airbus",
        "Orbit",
        "WorldTrave",
        "Aer Lingus",
        "Aeroflot",
        "Air Canada",
        "Air China",
        "Air Tahiti Nui",
        "AirAsia",
        "Brussels Airline",
        "Cathay Pacific",
        "CEBU Pacific",
        "China Eastern",
        "DELTA",
        "DragonAir",
        "Edelweiss",
        "Egypt Air",
        "Emirates",
        "ETIHAD",
        "EVA",
        "FIJI",
        "FinnAir",
        "FrenchBlue",
        "Garude Indunesia",
        "GulfAir",
        "Hainan Airlines",
        "Iberia",
        "KLM",
        "LAN Airways",
        "Lion Air PK-LEG",
        "LTU",
        "Lufthansa",
        "NWA",
        "nwaold",
        "Olympic",
        "OmanAir",
        "Philipines",
        "Qantas",
        "Qatar",
        "Singapore",
        "Skyteam",
        "Srilankan",
        "Star Aliance",
        "Swiss",
        "Thomas Cook",
        "Turkish Airlines",
        "US Airways",
        "Virgin Atlantic",
    },
    A_380 = {
        "KA",
        "LH",
        "LHF",
        "QTR",
        "SA",
        "TA",
        "Air France",
        "BA",
        "China Southern",
        "Emirates",
        "Qantas Airways",
    },
    B_727 = {
        "ZERO G",
        "AEROFLOT",
        "Air France",
        "Alaska",
        "Alitalia",
        "American Airlines",
        "Delta Airlines",
        "Delta Airlines OLD",
        "FedEx",
        "Hapag Lloyd",
        "Lufthansa",
        "Lufthansa Oberhausen Old",
        "Northwest",
        "Pan Am",
        "Singapore Airlines",
        "Southwest",
        "UNITED",
        "UNITED Old",
    },
    B_737 = {
        "Air Algerie",
        "Air Berlin",
        "Air France",
        "airBaltic",
        "Airzena",
        "American_Airlines",
        "British Airways",
        "Disney",
        "easyJet",
        "FINNAIR",
        "HARIBO",
        "Jet2",
        "kulula",
        "LH",
        "Lufthansa BA",
        "Lufthansa KR",
        "OLD_BA",
        "OMAN AIR",
        "PAN AM",
        "Polskie Linie Lotnicze LOT",
        "QANTAS",
        "RYANAIR",
        "SouthWest Lone Star",
        "ThomsonFly",
        "TNT",
        "Ukraine Airlines",
        "UPS",
    },
    B_747 = { "AI", "CP", "IM", "AF", "KLM", "LH", "NW", "PA", "QA", "TA" },
    B_757 = { "AA", "BA", "Delta", "DHL", "easyJet", "Swiss", "Thomson" },
    DC_10 = { "SWISSAIR HB-IHL", "SWISSAIR HB-IMC", "SWISSAIR HB-IPF" },
    Cessna_210N = { "D-EKVW", "N9572H", "SEagle blue", "SEagle red", "V5-BUG", "VH-JGA" },
}
local sizes = {
    Cessna_210N = "Small",
    A_320 = "Medium",
    B_727 = "Medium",
    B_737 = "Medium",
    B_757 = "Medium",
    A_330 = "Large",
    A_380 = "Large",
    B_747 = "Large",
    DC_10 = "Large",
}
local extras = {}
local discovered = false
local order = { Small = 1, Medium = 2, Large = 3 }
local log = require("log")
local paths, added = {}, {}

-- DCS supplies geometry and task metadata. The transport list also covers
-- stock types with missing or localised task descriptors on older builds.
local planes = {
    ["Yak-40"] = true,
    ["An-26B"] = true,
    ["C-130"] = true,
    ["C-17A"] = true,
    ["IL-76MD"] = true,
    ["C-47"] = true,
}
local helicopters = {
    ["B206-L3"] = true,
    ["CH-47D"] = true,
    ["CH-53E"] = true,
    ["Mi-26"] = true,
    ["Mi-8MT"] = true,
    ["UH-1H"] = true,
    ["UH-60A"] = true,
}

-- Identify DCS transport tasks.
local function transport(unit)
    if type(unit.Tasks) == "table" then
        for _, task in pairs(unit.Tasks) do
            if task == "Transport" or (type(task) == "table" and task.Name == "Transport") then
                return true
            end
        end
    end

    return false
end

-- Include registered DCS and third-party transport aircraft with known dimensions.
local function registeredTransports(db)
    for id, unit in pairs(db.unit_by_type) do
        local rotor = helicopters[id] or (db.helicopter_by_type and db.helicopter_by_type[id] ~= nil)
        local plane = planes[id] or (db.plane_by_type and db.plane_by_type[id] ~= nil)
        if
            type(id) == "string"
            and id ~= "Yak_40"
            and type(unit) == "table"
            and not Data.aircraft[id]
            and (plane or rotor)
            and (planes[id] or helicopters[id] or transport(unit))
        then
            local w = tonumber(rotor and unit.rotor_diameter or unit.wing_span)
            local l = tonumber(unit.length)
            if id == "B206-L3" then
                w = w and w > 0 and w or 10.53
                l = l and l > 0 and l or 10.56
            elseif id == "Yak-40" then
                w = w or 25
                l = l or 20.36
            end

            if w and w > 0 and l and l > 0 then
                local extent = math.max(w, l)
                sizes[id] = extent <= 20 and "Small" or extent <= 50 and "Medium" or "Large"
                Data.aircraft[id] = {
                    displayName = id,
                    kind = rotor and "helicopter" or "airliner",
                    native = true,
                    liveries = {},
                    dimensions = { w, l },
                }
                approved[id], extras[id] = {}, true
            else
                log.write(
                    "AirTrafficManager",
                    log.WARNING or log.INFO,
                    "(AirTrafficManager) [EDITOR] Missing transport dimensions: " .. id
                )
            end
        end
    end
end

-- DCS owns registration. Read optional paints without executing plugin scripts.
local function discover(db)
    local fs = require("lfs")
    local home = fs.writedir()
    registeredTransports(db)
    for id in pairs(Data.aircraft) do
        if db.unit_by_type[id] and id:match("^[%w_ .%-]+$") and id ~= ".." and id ~= "." then
            local roots = {}
            if not extras[id] then
                roots[1] = home .. "Mods/aircraft/Civil Aircraft Mod/Liveries/" .. id .. "/"
            end

            roots[#roots + 1] = home .. "Liveries/" .. id .. "/"
            paths[id] = roots
        end
    end
end

-- Insert discovered aircraft and paint IDs into the mission payload.
function M.embed(bytes)
    M.types()
    local rows = {}
    for id in pairs(paths) do
        M.liveries(id)
    end

    for id, list in pairs(added) do
        if not extras[id] then
            for _, name in ipairs(list) do
                rows[#rows + 1] =
                    string.format("table.insert(AirTrafficData.aircraft[%q].liveries,%q)", id, name)
            end
        end
    end

    for id in pairs(extras) do
        local a = Data.aircraft[id]
        local names = {}
        for i, name in ipairs(a.liveries) do
            names[i] = string.format("%q", name)
        end

        rows[#rows + 1] = string.format(
            "AirTrafficData.aircraft[%q]={displayName=%q,kind=%q,native=%s,dimensions={%.17g,%.17g},liveries={%s}}",
            id,
            id,
            a.kind,
            tostring(a.native == true),
            a.dimensions[1],
            a.dimensions[2],
            table.concat(names, ",")
        )
    end

    if #rows == 0 then
        return bytes
    end

    table.sort(rows)
    local at = assert(bytes:find("return AirTrafficData%s*$"))
    return bytes:sub(1, at - 1) .. table.concat(rows, "\n") .. "\n" .. bytes:sub(at)
end

-- Return installed aircraft ordered by size and type.
function M.types()
    local out = {}
    local ok, db = pcall(require, "me_db_api")
    local verified = ok and type(db.unit_by_type) == "table" and next(db.unit_by_type) ~= nil
    if verified and not discovered then
        local ok, err = pcall(discover, db)
        if not ok then
            log.write(
                "AirTrafficManager",
                log.WARNING or log.INFO,
                "(AirTrafficManager) [EDITOR] Aircraft discovery failed: " .. tostring(err)
            )
        end

        discovered = ok
    end

    for id, a in pairs(Data.aircraft) do
        if not verified or db.unit_by_type[id] then
            out[#out + 1] = {
                id = id,
                name = (a.kind == "helicopter" and "Helicopter" or sizes[id] or "?")
                    .. " - "
                    .. a.displayName,
                kind = a.kind,
            }
        end
    end

    table.sort(out, function(a, b)
        local x, y = order[sizes[a.id]] or 4, order[sizes[b.id]] or 4
        if x ~= y then
            return x < y
        end

        return a.id < b.id
    end)
    return out, verified
end

local folders = {}
local previous = {}

-- Normalise a paint identifier for matching.
local function key(s)
    if type(s) ~= "string" then
        return ""
    end

    return (s:lower():gsub("[^%w]", ""))
end

-- Only read plain display names. Never run an installed livery's description.lua.
local function scan(id)
    local fs = require("lfs")
    local found = {}
    for _, root in ipairs(paths[id] or {}) do
        if fs.attributes(root, "mode") == "directory" then
            for folder in fs.dir(root) do
                if folder ~= "." and folder ~= ".." then
                    local path = root .. folder .. "/description.lua"
                    if fs.attributes(path, "mode") == "file" then
                        local label = folder
                        local file = io.open(path, "rb")
                        if file then
                            local text = file:read(65536) or ""
                            file:close()
                            label = ("\n" .. text):match("\n%s*name%s*=%s*[\"']([^\"'\r\n]+)[\"']") or folder
                        end

                        found[key(folder)] = { id = folder, name = label }
                    end
                end
            end
        end
    end

    return next(found) and found or false
end

-- Clear cached choices before rebuilding the editor.
function M.refresh()
    for id, list in pairs(added) do
        for i = 1, #list do
            table.remove(approved[id])
            table.remove(Data.aircraft[id].liveries)
        end
    end

    for id in pairs(extras) do
        Data.aircraft[id], approved[id], sizes[id] = nil, nil, nil
    end

    folders, paths, added, extras, discovered = {}, {}, {}, {}, false
end

-- Merge local and DCS paint options without duplicates.
local function extend(id, disk, schemes)
    if added[id] or paths[id] == nil then
        return
    end

    local known, list = {}, {}
    -- Keep the original exclusions for known CAM military and government paint.
    for _, name in ipairs(Data.aircraft[id].liveries) do
        known[name:lower()] = true
    end

    -- Add a previously unseen paint.
    local function include(name)
        if type(name) == "string" and name ~= "" and not name:find("[%c/\\]") and not known[name:lower()] then
            list[#list + 1] = name
            known[name:lower()] = true
        end
    end

    for _, item in pairs(disk or {}) do
        include(item.id)
    end

    if extras[id] then
        for _, scheme in ipairs(schemes or {}) do
            if type(scheme) == "table" then
                include(scheme.itemId)
            end
        end
    end

    if Data.aircraft[id].native and (#list == 0 or id == "B206-L3" or id == "Yak-40") then
        include("__DCS_DEFAULT__")
    end

    table.sort(list)
    for _, name in ipairs(list) do
        table.insert(approved[id], name)
        table.insert(Data.aircraft[id].liveries, name)
    end

    added[id] = list
end

-- Match catalogue paints against folders and DCS schemes.
function M.liveries(id)
    if not discovered then
        M.types()
    end

    if not approved[id] then
        return {}, false, "Unknown aircraft"
    end

    if folders[id] == nil then
        local ok, result = false, nil
        if paths[id] then
            ok, result = pcall(scan, id)
        end

        if not ok and not extras[id] and not previous[id] then
            log.write(
                "AirTrafficManager",
                log.WARNING or log.INFO,
                "(AirTrafficManager) [EDITOR] "
                    .. "Livery scan unavailable for "
                    .. id
                    .. ": "
                    .. tostring(result)
            )
        end

        folders[id] = ok and result or false
    end

    local disk = folders[id]
    local success, schemes = pcall(function()
        local db = require("me_db_api")
        return require("loadLiveries").loadSchemes(db.liveryEntryPoint(id), nil)
    end)
    local queried = success and type(schemes) == "table"
    extend(id, disk, queried and schemes)
    local index = {}
    if queried then
        for _, s in ipairs(schemes) do
            if type(s) == "table" and type(s.itemId) == "string" then
                index[key(s.itemId)] = s
                if type(s.name) == "string" and key(s.name) ~= "" then
                    index[key(s.name)] = s
                end
            end
        end
    end

    local out, matched, localOnly = {}, 0, 0
    for _, canonical in ipairs(approved[id]) do
        local folder = disk and disk[key(canonical)]
        local row = index[key(canonical)] or (folder and index[key(folder.name)])
        if canonical == "__DCS_DEFAULT__" then
            out[#out + 1] = { id = canonical, name = "DCS default" }
        elseif row or folder or (not queried and not disk) then
            if row then
                matched = matched + 1
            elseif folder then
                localOnly = localOnly + 1
            end

            local label = (row and type(row.name) == "string" and row.name ~= "" and row.name)
                or (folder and folder.name)
                or canonical
            -- Several original Bell descriptions share a display name.
            if id == "B206-L3" and folder then
                label = folder.id:gsub("_", " ")
            end

            out[#out + 1] = { id = canonical, name = label }
        end
    end

    table.sort(out, function(a, b)
        return a.name:lower() < b.name:lower()
    end)
    local report = string.format(
        "%s: database=%s matched=%d disk-only=%d offered=%d",
        id,
        queried and tostring(#schemes) or "unavailable",
        matched,
        localOnly,
        #out
    )
    if previous[id] ~= report then
        log.write("AirTrafficManager", log.INFO, "(AirTrafficManager) [EDITOR] Liveries " .. report)
        previous[id] = report
    end

    if localOnly > 0 then
        return out, false, localOnly .. " installed liveries not confirmed by editor."
    end

    if not queried then
        return out, false, "Livery database unavailable. Verify catalogue selections in DCS."
    end

    return out, true
end

-- Check the selected aircraft category.
function M.isHelicopter(id)
    return Data.aircraft[id] and Data.aircraft[id].kind == "helicopter"
end

-- Identify light general aviation aircraft.
function M.isGeneralAviation(id)
    return Data.aircraft[id] and Data.aircraft[id].kind == "general aviation"
end

-- Confirm the type is available in this installation.
function M.hasType(id)
    for _, t in ipairs(M.types()) do
        if t.id == id then
            return true
        end
    end

    return false
end

-- Check a saved paint against the current choices.
function M.hasLivery(id, l)
    for _, v in ipairs(M.liveries(id)) do
        if v.id == l then
            return true
        end
    end

    return false
end

return M
