ReadableMacroLibrary = {}
local RML = ReadableMacroLibrary
local fileName = "ReadableMacroLibrary"
local header = "RML3"
RML.defaultIcon = "Interface\\Icons\\INV_Misc_QuestionMark"
local records, compiled = {}, {}
local ready = false
local pending = {}

RML.defaultFontSize = 8
RML.minFontSize = 6
RML.maxFontSize = 16
RML.categoryLimit = 60
RML.categories = {"Common", "Druid", "Hunter", "Mage", "Paladin", "Priest",
    "Rogue", "Shaman", "Warlock", "Warrior"}
local categories = {}
for _, category in ipairs(RML.categories) do categories[category] = true end

local function validName(name)
    return type(name) == "string" and string.len(name) <= 48
        and string.find(name, "^[A-Za-z_][A-Za-z0-9_%-]*$") ~= nil
end

local function compile(name, body)
    -- Pasted native Lua macros can include a single leading command.
    local _, prefixEnd = string.find(body, "^%s*/[sS][cC][rR][iI][pP][tT][ \t]+")
    if not prefixEnd then
        _, prefixEnd = string.find(body, "^%s*/[rR][uU][nN][ \t]+")
    end
    if prefixEnd then body = string.sub(body, prefixEnd + 1) end
    return loadstring(body, "=RML " .. name)
end

local function toHex(char)
    return string.format("%02x", string.byte(char))
end

local function fromHex(pair)
    return string.char(tonumber(pair, 16))
end

local function pack(entries)
    local lines = {}
    for name, entry in pairs(entries) do
        table.insert(lines, name .. "\t" .. entry.category .. "\t"
            .. string.gsub(entry.body, "(.)", toHex) .. "\t"
            .. string.gsub(entry.icon, "(.)", toHex) .. "\t"
            .. (entry.fontSize or RML.defaultFontSize))
    end
    table.sort(lines)
    table.insert(lines, 1, header)
    return table.concat(lines, "\n") .. "\n"
end

local function unpackFile(raw)
    if raw == nil then return {} end
    if type(raw) ~= "string" then return nil, "Unexpected Imports response." end
    raw = string.gsub(raw, "\r\n", "\n")
    local _, position, version = string.find(raw, "^RML([123])\n")
    if not position then return nil, "Invalid library file header." end
    local pattern = "([^\t\n]+)\t([^\t\n]+)\t([0-9a-f]*)"
    if version ~= "1" then pattern = pattern .. "\t([0-9a-f]+)" end
    if version == "3" then pattern = pattern .. "\t(%d+)" end

    local entries = {}
    while position < string.len(raw) do
        local first, last, name, category, body, icon, size =
            string.find(raw, pattern .. "\n", position + 1)
        if first ~= position + 1 or not validName(name) or not categories[category]
            or math.mod(string.len(body), 2) ~= 0
            or (icon and math.mod(string.len(icon), 2) ~= 0) or entries[name] then
            return nil, "Invalid or duplicate entry in the library file."
        end
        local fontSize = tonumber(size)
        if fontSize and (fontSize < RML.minFontSize or fontSize > RML.maxFontSize) then
            return nil, "Invalid caption size in the library file."
        end
        entries[name] = {
            category = category,
            body = (string.gsub(body, "(..)", fromHex)),
            icon = icon and string.gsub(icon, "(..)", fromHex) or RML.defaultIcon,
            fontSize = fontSize or RML.defaultFontSize
        }
        position = last
    end
    return entries
end

local function readFile()
    if type(ImportFile) ~= "function" then return nil, "Imports API unavailable." end
    local ok, raw = pcall(ImportFile, fileName)
    if not ok then return nil, "Could not read Imports: " .. tostring(raw) end
    return unpackFile(raw)
end

local function install(entries)
    local functions = {}
    local invalid = 0
    for name, entry in pairs(entries) do
        if records[name] and records[name].body == entry.body and compiled[name] then
            functions[name] = compiled[name]
        else
            functions[name] = compile(name, entry.body)
            if not functions[name] then invalid = invalid + 1 end
        end
    end
    records, compiled, ready = entries, functions, true
    RMLLocalState.entries = records
    return invalid
end

function RML.Status(message)
    RML.lastStatus = message
    if RML.OnStatus then RML.OnStatus(message) end
end

function RML.RunIssue(name, message)
    RML.lastRunIssue = name .. ": " .. message
    if RML.OnRunIssue then RML.OnRunIssue(RML.lastRunIssue) end
end

function RML_Run(name)
    local entry = records[name]
    if not entry then
        RML.RunIssue(tostring(name), "Macro unavailable.")
    elseif entry.body == "" then
        RML.RunIssue(name, "No executable Lua body. Check the editor for a draft.")
    elseif compiled[name] then
        return compiled[name]()
    else
        RML.RunIssue(name, "Lua could not be compiled.")
    end
end

function RML.List(category)
    local names = {}
    for name, entry in pairs(records) do
        if entry.category == category then table.insert(names, name) end
    end
    table.sort(names)
    return names
end

function RML.Get(name)
    return records[name]
end

local function same(first, second)
    return first == second or (first and second and first.category == second.category
        and first.body == second.body and first.icon == second.icon
        and (first.fontSize or RML.defaultFontSize) == (second.fontSize or RML.defaultFontSize))
end

local function inCombat()
    return UnitAffectingCombat("player")
end

local timer = CreateFrame("Frame")
timer:Hide()
local elapsed = 0

function RML.Flush()
    timer:Hide()
    if not next(pending) or inCombat() then return end
    if type(ExportFile) ~= "function" then
        RML.Status("Stored for this account. Imports writing is unavailable.")
        return
    end
    local latest, failure = readFile()
    if not latest then
        RML.Status("Stored for this account. " .. failure)
        return
    end

    for name, change in pairs(pending) do
        if not same(latest[name], change.before) and not same(latest[name], records[name]) then
            RML.Status("Imports conflict for " .. name .. ". Changes kept for this account.")
            return
        end
    end
    local counts, changes = {}, {}
    for _, entry in pairs(latest) do
        counts[entry.category] = (counts[entry.category] or 0) + 1
    end
    for name in pairs(pending) do
        local before, after = latest[name], records[name]
        if before then changes[before.category] = (changes[before.category] or 0) - 1 end
        if after then changes[after.category] = (changes[after.category] or 0) + 1 end
    end
    for category, change in pairs(changes) do
        if change > 0 and (counts[category] or 0) + change > RML.categoryLimit then
            RML.Status(category .. " is full in Imports. Changes kept for this account.")
            return
        end
    end
    for name in pairs(pending) do latest[name] = records[name] end

    local payload = pack(latest)
    local ok, result = pcall(ExportFile, fileName, payload)
    if not ok or result == false then
        RML.Status("Stored for this account. Could not write Imports: " .. tostring(result))
        return
    end
    local readOK, written = pcall(ImportFile, fileName)
    if not readOK or type(written) ~= "string" or string.gsub(written, "\r\n", "\n") ~= payload then
        RML.Status("Stored for this account. Could not verify the Imports write.")
        return
    end
    pending = {}
    RMLLocalState.pending = pending
    install(latest)
    RML.Status("Saved to Imports.")
    if RML.OnSync then RML.OnSync() end
end

timer:SetScript("OnUpdate", function()
    elapsed = elapsed + arg1
    if elapsed >= 0.8 then RML.Flush() end
end)

local function update(name, entry, fn)
    if not pending[name] then pending[name] = { before = records[name] } end
    records[name], compiled[name] = entry, fn
    if same(entry, pending[name].before) then pending[name] = nil end
end

local function scheduleWrite()
    if not next(pending) then
        timer:Hide()
    elseif inCombat() then
        timer:Hide()
        RML.Status("Active now. Imports will update after combat.")
    else
        elapsed = 0
        timer:Show()
        RML.Status("Active now. Saving to Imports...")
    end
end

function RML.Save(old, name, category, body, icon, fontSize)
    if not ready then return nil, RML.lastStatus or "Library unavailable." end
    if not validName(name) then
        return nil, "Use 1–48 letters, digits, underscores or hyphens. Start with a letter or underscore."
    end
    if name ~= old and records[name] then return nil, "That name is already in use." end
    if not categories[category] then return nil, "Choose a category." end
    local previous = records[old]
    if (not previous or previous.category ~= category)
        and table.getn(RML.List(category)) >= RML.categoryLimit then
        return nil, category .. " already has " .. RML.categoryLimit .. " macros."
    end
    local size = fontSize or (previous and previous.fontSize) or RML.defaultFontSize
    local entry = { category = category, body = body, icon = icon or RML.defaultIcon,
        fontSize = math.max(RML.minFontSize, math.min(RML.maxFontSize, math.floor(size + 0.5))) }
    if name == old and same(records[name], entry) then return true end

    local fn, failure
    if old and records[old] and records[old].body == body then
        fn = compiled[old]
    else
        fn, failure = compile(name, body)
        if not fn then return nil, failure or "Invalid Lua." end
    end
    if old and old ~= name then update(old, nil, nil) end
    update(name, entry, fn)
    if old and old ~= name then
        RML.UpdateActionBarName(old, name)
    elseif previous and (previous.icon ~= entry.icon or previous.fontSize ~= entry.fontSize) then
        RML.RefreshActionBar()
    end
    scheduleWrite()
    return true
end

function RML.Delete(name)
    if not records[name] then return nil, "Select a macro first." end
    update(name, nil, nil)
    RML.UpdateActionBarName(name, nil)
    scheduleWrite()
    return true
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function()
    if event ~= "PLAYER_LOGIN" then
        RML.Flush()
        return
    end
    if type(RMLLocalState) ~= "table" then RMLLocalState = {} end
    local cached = RMLLocalState.entries or {}
    pending = RMLLocalState.pending or {}
    RMLLocalState.pending = pending

    local entries, failure = readFile()
    if entries then
        for name in pairs(pending) do entries[name] = cached[name] end
    else
        entries = cached
    end
    local invalid = install(entries)
    if failure then
        RML.Status("Using storage for this account. " .. failure)
    elseif invalid > 0 then
        RML.Status(invalid .. " macros have Lua errors and cannot run.")
    else
        RML.Status("Library loaded.")
    end
    if RML.OnSync then RML.OnSync() end
    if not failure and next(pending) then scheduleWrite() end
end)
