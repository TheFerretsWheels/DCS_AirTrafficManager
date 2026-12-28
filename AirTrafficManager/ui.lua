-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
local U = {}
local Units = require("AirTrafficManager.units")
local log = require("log")
-- Read the same widget skin overrides used by DCS. No hidden windows or
-- copies of native textures are needed. Keep the base skin as a fallback.
local templates, loader
local reported = {}

-- Load reusable editor skin templates.
local function loadTemplates()
    templates = {}
    loader = require("DialogLoader")
    local root = "MissionEditor/modules/dialogs/"
    local options = assert(loader.loadFile(root .. "misoptions.dlg"))
    local vehicle = assert(loader.loadFile(root .. "me_vehicle_group.dlg")).children
    local aircraft = assert(loader.loadFile(root .. "me_aircraft_group.dlg")).children
    templates = {
        windowSkinME = options,
        staticTitleSkin_ME = options.children.enforceLabel,
        staticSkin_ME = options.children.pNoVisible.children.sLabel,
        checkBoxSkin_MENew = vehicle.cbHiddenOnMFD,
        spinBoxSkin_MENew = aircraft.sp_heading,
        comboListSkinNew_ = vehicle.c_category,
        editBoxSkin_ME = vehicle.e_group_condition,
        buttonSkin_ME = vehicle.btnRequiredUnits,
        toggleButtonSkin_ME = aircraft.tbFilter,
    }
    log.write(
        "AirTrafficManager",
        log.INFO,
        "(AirTrafficManager) [EDITOR] Loaded Mission Options, aircraft and vehicle dialog styles"
    )
end

-- Report each missing skin once.
local function reportOnce(name, message)
    if reported[name] then
        return
    end

    reported[name] = true
    log.write(
        "AirTrafficManager",
        log.WARNING or log.INFO,
        "(AirTrafficManager) [EDITOR] Skin fallback " .. name .. ": " .. tostring(message)
    )
end

-- Only change this manager's widget skins. Leave disabled text, selection
-- backgrounds, check marks and scrollbar artwork in their native states.
local function whiteText(skin)
    local data = skin and skin.skinData
    for state, variants in pairs(data and data.states or {}) do
        if state ~= "disabled" then
            for _, part in pairs(variants) do
                if part.text then
                    part.text.color = "0xffffffff"
                end
            end
        end
    end
end

-- Apply the chosen template to a widget.
local function applySkin(w, name, skin)
    local data = skin.skinData
    local children = data.skins or {}
    if name == "scrollPaneSkin_ME" then
        for _, variants in pairs(data.states) do
            for _, part in pairs(variants) do
                if part.bkg then
                    part.bkg.center_center = "0x2d3e50ff"
                end
            end
        end
    elseif name == "comboListSkinNew_" then
        whiteText(skin)
        whiteText(children.view)
        whiteText(children.editBox)
        whiteText(children.item)
        local list = children.listBox and children.listBox.skinData
        if list and list.skins then
            whiteText(list.skins.item)
        end
    elseif name == "listBoxItem_ME" then
        whiteText(skin)
    end

    w:setSkin(skin)
end

-- Resolve a skin with a native fallback.
function U.skin(w, name)
    if not templates then
        local ok, err = pcall(loadTemplates)
        if not ok then
            reportOnce("dialogs", err)
        end
    end

    local template = templates[name]
    if template and template.skin then
        local ok, err = pcall(function()
            local skin = assert(loader.createSkin(template.skin))
            applySkin(w, name, skin)
        end)
        if ok then
            return w
        end

        reportOnce(name, err)
    end

    local ok, err = pcall(function()
        applySkin(w, name, assert(require("Skin").getSkin(name)))
    end)
    if not ok then
        reportOnce(name, err)
    end

    return w
end

-- Position a widget inside its parent.
local function add(parent, w, x, y, width, height)
    w:setBounds(x, y, width, height)
    parent:insertWidget(w)
    return w
end

-- Catch callback errors before they reach the editor.
function U.guard(fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then
            if U.report then
                U.report("Action failed: " .. tostring(err))
            end

            log.write("AirTrafficManager", log.ERROR, "(AirTrafficManager) [EDITOR] " .. tostring(err))
        end
    end
end

-- Draw a static caption.
function U.label(p, text, x, y, w, h)
    local a = U.skin(require("Static").new(), "staticSkin_ME")
    a:setText(tostring(text))
    return add(p, a, x, y, w, h or 20)
end

-- Bind an action to a push button.
function U.button(p, text, x, y, w, fn)
    local a = U.skin(require("Button").new(), "buttonSkin_ME")
    a:setText(text)
    add(p, a, x, y, w, 20)
    a:addChangeCallback(U.guard(fn))
    return a
end

-- Connect a Boolean setting to a checkbox.
function U.check(p, text, x, y, w, obj, key, changed)
    local a = U.skin(require("CheckBox").new(text), "checkBoxSkin_MENew")
    add(p, a, x, y, w, 20)
    a:setState(obj[key] == true)
    a.onChange = U.guard(function(self)
        obj[key] = self:getState() == true
        if changed then
            changed(obj[key])
        end
    end)
    return a
end

-- Bind a numeric control with unit conversion.
function U.number(p, x, y, w, obj, key, opts)
    opts = opts or {}
    local a = U.skin(require("SpinBox").new(), "spinBoxSkin_MENew")
    add(p, a, x, y, w, 24)
    local kind, metric = opts.kind, opts.metric
    local scale = Units.scale(kind, metric)
    local step = opts.step or 1
    a:setRange((opts.min or 0) * scale, (opts.max or 100000) * scale)
    a:setStep(step * scale)
    local decimal = opts.decimal or kind == "distance" or kind == "speed" or (metric and kind ~= nil)
    a:setAcceptDecimalPoint(decimal == true)
    a:setFormatString(opts.format or (decimal and "%.1f" or "%.0f"))
    local shown = obj[key] * scale
    a:setValue(shown)
    local last = a:getValue()
    a.onChange = U.guard(function(self)
        local v = self:getValue()
        if type(v) ~= "number" or v == last then
            return
        end

        last = v
        local c = Units.canonical(v, kind, metric)
        -- Conversion rounding avoids 5791.2 m becoming 18999.999999 feet.
        if kind == "distance" or kind == "speed" then
            c = math.max(opts.min or 0, math.min(opts.max or 100000, c))
        elseif not opts.decimal then
            c = math.floor(c + 0.5)
        elseif opts.format == "%.3f" then
            c = math.floor(c * 1000 + 0.5) / 1000
        end

        obj[key] = c
        if opts.changed then
            opts.changed(c)
        end
    end)
    return a
end

-- Pair a numeric input with its caption.
function U.field(p, label, x, y, obj, key, opts)
    U.label(p, label, x, y, 224)
    return U.number(p, x + 228, y, 112, obj, key, opts)
end

-- Bind an editable text setting.
function U.edit(p, x, y, w, obj, key)
    local a = U.skin(require("EditBox").new(tostring(obj[key] or "")), "editBoxSkin_ME")
    add(p, a, x, y, w, 20)
    a.onChange = U.guard(function(self)
        obj[key] = self:getText()
    end)
    return a
end

-- Map dropdown rows back to stable option IDs.
function U.combo(p, x, y, w, options, value, changed)
    local a = U.skin(require("ComboList").new(), "comboListSkinNew_")
    add(p, a, x, y, w, 20)
    local values = {}
    local initial
    for _, o in ipairs(options) do
        local item = require("ListBoxItem").new(o.name or o.id)
        a:insertItem(item)
        U.skin(item, "listBoxItem_ME")
        values[item] = o.id
        if o.id == value then
            initial = item
        end
    end

    if initial then
        a:selectItem(initial)
    end

    a.onChange = U.guard(function(self, item)
        local id = values[item or self:getSelectedItem()]
        if id ~= nil then
            changed(id)
        end
    end)
    return a
end

-- Build a selectable list and track checked rows.
function U.list(p, x, y, w, h, options, selected, changed)
    local a = U.skin(require("CheckListBox").new(), "checkListBoxSkin_ME")
    add(p, a, x, y, w, h)
    local items, checked = {}, {}
    for _, v in ipairs(selected or {}) do
        checked[v] = true
    end

    for _, o in ipairs(options) do
        local item = require("CheckListBoxItem").new(o.name or o.id)
        a:insertItem(item)
        -- DXGUI owns the line skin. Overriding it after insertion caused
        -- native CheckListBoxLineSkin redraw failures on the Aircraft tab.
        item:setChecked(checked[o.id] == true)
        items[#items + 1] = { id = o.id, item = item }
    end

    a.onItemChange = U.guard(function()
        local result = {}
        for _, entry in ipairs(items) do
            if entry.item:getChecked() then
                result[#result + 1] = entry.id
            end
        end

        changed(result)
    end)
    return a
end

-- Draw a section heading.
function U.title(p, t, y)
    local title = U.skin(require("Static").new(), "staticTitleSkin_ME")
    title:setText(t)
    add(p, title, 6, y, 352, 20)
    return y + 29
end

-- Render wrapped explanatory text.
function U.lines(p, text, y)
    for _, line in ipairs(U.wrap(text, 44)) do
        U.label(p, line, 12, y, 342, 20)
        y = y + 20
    end

    return y + 5
end

-- Break a message into lines at word boundaries.
function U.wrap(text, limit)
    local lines, line = {}, ""
    for word in tostring(text):gmatch("%S+") do
        if #line > 0 and #line + #word + 1 > limit then
            lines[#lines + 1] = line
            line = ""
        end

        line = line == "" and word or line .. " " .. word
    end

    lines[#lines + 1] = line
    return lines
end

-- Build a navigation button.
function U.tab(p, text, x, y, w, fn)
    local a = U.skin(require("ToggleButton").new(text), "toggleButtonSkin_ME")
    add(p, a, x, y, w, 20)
    a.onChange = U.guard(fn)
    return a
end

return U
