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

local function skipLongBracket(text, startAt)
    local _, openerEnd, equals = string.find(text, "^%[(=*)%[", startAt)
    if not openerEnd then return nil end
    local closer = "]" .. equals .. "]"
    if equals ~= "" then
        local _, last = string.find(text, closer, openerEnd + 1, true)
        return last
    end

    -- Lua 5.0 also allows nested plain long brackets.
    local depth, position = 1, openerEnd + 1
    while depth > 0 do
        local first, last = string.find(text, "[[", position, true)
        local closeStart, closeEnd = string.find(text, closer, position, true)
        if not closeStart then return nil end
        if first and first < closeStart then
            depth, position = depth + 1, last + 1
        else
            depth, position = depth - 1, closeEnd + 1
        end
    end
    return position - 1
end

local function skipQuoted(text, position, quote)
    position = position + 1
    while position <= string.len(text) do
        local char = string.sub(text, position, position)
        if char == quote then return position end
        if char == "\\" then position = position + 1 end
        position = position + 1
    end
end

function RML.LuaNonCodeEnd(text, position)
    local char = string.sub(text, position, position)
    if char == "'" or char == '"' then
        return skipQuoted(text, position, char) or string.len(text)
    end
    local bracket = position
    if string.sub(text, position, position + 1) == "--" then
        bracket = position + 2
        if not string.find(text, "^%[=*%[", bracket) then
            local newline = string.find(text, "[\r\n]", bracket)
            return newline and newline - 1 or string.len(text)
        end
    end
    if string.find(text, "^%[=*%[", bracket) then
        return skipLongBracket(text, bracket) or string.len(text)
    end
end

local function commandAt(text, position)
    -- Match a line-local substring: do not depend on ^ with a non-1 start
    -- position in the client's old Lua pattern implementation.
    local tail = string.sub(text, position)
    local _, ending, command = string.find(tail, "^[ \t]*/([^%s]+)[ \t]*")
    if command then return string.lower(command), position + ending end
end

local function firstCommandAt(text)
    local _, lastWhitespace = string.find(text, "^%s*")
    return lastWhitespace + 1
end

function RML.IsScriptMacro(text)
    return commandAt(text, firstCommandAt(text)) ~= nil
end

RML.version = "0.4.38"
local executionTrace
local function traceNote(message)
    if executionTrace and table.getn(executionTrace.lines) < 40 then
        table.insert(executionTrace.lines, message)
    end
end
local function tracedAction(fn, label)
    return function()
        traceNote("START " .. label)
        local result = fn()
        traceNote("DONE " .. label)
        return result
    end
end
function RML.PrintExecutionTrace()
    local prefix = "RML " .. RML.version .. ": "
    DEFAULT_CHAT_FRAME:AddMessage(prefix .. "loaded; last macro: " ..
        (RML.lastExecution and RML.lastExecution.name or "none"))
    if RML.lastExecution then
        for _, line in ipairs(RML.lastExecution.lines) do
            DEFAULT_CHAT_FRAME:AddMessage(prefix .. line)
        end
    end
end
local traceEvents = CreateFrame("Frame")
traceEvents:RegisterEvent("UI_ERROR_MESSAGE")
traceEvents:SetScript("OnEvent", function()
    if event == "UI_ERROR_MESSAGE" then traceNote("GAME: " .. tostring(arg1)) end
end)

local commandBox
local function sendCommand(line)
    if not commandBox then
        commandBox = CreateFrame("EditBox", "RMLCommandEditBox", UIParent)
        commandBox:SetAutoFocus(false)
        commandBox:Hide()
    end
    local chat = ChatFrameEditBox
    commandBox.chatFrame = DEFAULT_CHAT_FRAME
    commandBox.language = chat and chat.language
    commandBox.lastTell = chat and chat.lastTell or {}
    commandBox.stickyType, commandBox.chatType = "SAY", "SAY"
    commandBox.tellTarget, commandBox.channelTarget = nil, nil
    commandBox:SetText(line)
    local oldThis = this
    local oldArgs = {arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9}
    -- Addon commands use the public registration table directly. This also
    -- avoids chat edit-box hooks swallowing a command or stopping execution.
    local _, commandEnd, command = string.find(line, "^/([^%s]+)")
    local handler
    if command and type(SlashCmdList) == "table" then
        local wanted = "/" .. string.lower(command)
        for key, callback in pairs(SlashCmdList) do
            if type(callback) == "function" then
                local index = 1
                local alias = getglobal("SLASH_" .. key .. index)
                while type(alias) == "string" do
                    if string.lower(alias) == wanted then
                        handler = callback
                        break
                    end
                    index = index + 1
                    alias = getglobal("SLASH_" .. key .. index)
                end
            end
            if handler then break end
        end
    end
    -- Vanilla handlers may read the global this rather than an argument.
    this = commandBox
    local ok, failure
    if handler then
        traceNote("Dispatch: registered addon handler")
        local arguments = string.sub(line, commandEnd + 1)
        arguments = string.gsub(arguments, "^[ \t]+", "")
        ok, failure = pcall(handler, arguments, commandBox)
    else
        traceNote("Dispatch: chat handler")
        ok, failure = pcall(ChatEdit_SendText, commandBox)
    end
    this = oldThis
    arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9 = oldArgs[1], oldArgs[2], oldArgs[3], oldArgs[4], oldArgs[5], oldArgs[6], oldArgs[7], oldArgs[8], oldArgs[9]
    if not ok then error(failure) end
end

local function wrapCommand(line)
    return function() sendCommand(line) end
end

local function compile(name, body)
    local chunkName = "=RML " .. name
    local position = firstCommandAt(body)
    if not commandAt(body, position) then
        local fn, failure = loadstring(body, chunkName)
        if not fn then return nil, failure end
        return tracedAction(fn, "Lua body")
    end

    local actions = {}
    local length = string.len(body)
    while position <= length do
        local command, startAt = commandAt(body, position)
        if command and command ~= "script" and command ~= "run" then
            local endAt = string.find(body, "[\r\n]", startAt) or length + 1
            local line = string.sub(body, position, endAt - 1)
            table.insert(actions, tracedAction(
                wrapCommand((string.gsub(line, "^[ \t]+", ""))),
                "step " .. (table.getn(actions) + 1) .. " /" .. command))
            position = endAt
            while position <= length do
                local char = string.sub(body, position, position)
                if char ~= "\r" and char ~= "\n" then break end
                position = position + 1
            end
        else
            startAt = startAt or position
            local endAt = startAt
            while endAt <= length do
                local char = string.sub(body, endAt, endAt)
                if (char == "\r" or char == "\n") and commandAt(body, endAt + 1) then break end
                endAt = (RML.LuaNonCodeEnd(body, endAt) or endAt) + 1
            end
            local index = table.getn(actions) + 1
            local label = index == 1 and chunkName or chunkName .. " (step " .. index .. ")"
            local fn, failure = loadstring(string.sub(body, startAt, endAt - 1), label)
            if not fn then return nil, failure end
            table.insert(actions, tracedAction(fn, "step " .. index .. " /" .. (command or "Lua")))
            position = endAt + 1
        end
    end

    local count = table.getn(actions)
    if count == 1 then return actions[1] end
    return function()
        for index = 1, count - 1 do actions[index]() end
        return actions[count]()
    end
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
    local previousTrace = executionTrace
    executionTrace = {name = tostring(name), lines = {}}
    RML.lastExecution = executionTrace
    local entry = records[name]
    local result
    if not entry then
        traceNote("ERROR: Macro unavailable")
        RML.RunIssue(tostring(name), "Macro unavailable.")
    elseif entry.body == "" then
        traceNote("ERROR: Empty executable body")
        RML.RunIssue(name, "No executable Lua body. Check the editor for a draft.")
    elseif compiled[name] then
        local ok, value = pcall(compiled[name])
        if ok then
            result = value
            traceNote("FINISHED")
        else
            traceNote("ERROR: " .. tostring(value))
            RML.RunIssue(name, tostring(value))
        end
    else
        traceNote("ERROR: No compiled Lua body")
        RML.RunIssue(name, "Lua could not be compiled.")
    end
    executionTrace = previousTrace
    return result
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
    local active = UnitAffectingCombat("player")
    return active == true or active == 1
end

local function installShared(entries, localEntries)
    for name in pairs(pending) do entries[name] = localEntries[name] end
    return install(entries)
end

function RML.ReloadImports()
    if not ready or inCombat() then return false end
    local entries, failure = readFile()
    if not entries then
        RML.Status("Imports refresh failed. " .. failure)
        return false
    end

    local invalid = installShared(entries, records)
    if invalid > 0 then
        RML.Status(invalid .. " macros have Lua errors and cannot run.")
    else
        RML.Status("Library refreshed from Imports.")
    end
    return true
end

function RML.AllowsCombatEdits()
    return not RMLLocalState or RMLLocalState.combatEdits ~= false
end

function RML.ShouldDeferBodyEdits()
    return not RML.AllowsCombatEdits() and inCombat()
end

function RML.SetCombatEdits(enabled)
    RMLLocalState.combatEdits = enabled
    if enabled and RML.OnBodyEditsReady then RML.OnBodyEditsReady() end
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
        if event == "PLAYER_REGEN_ENABLED" and RML.OnBodyEditsReady then
            RML.OnBodyEditsReady()
        end
        RML.Flush()
        return
    end
    if type(RMLLocalState) ~= "table" then RMLLocalState = {} end
    local cached = RMLLocalState.entries or {}
    pending = RMLLocalState.pending or {}
    RMLLocalState.pending = pending

    local entries, failure = readFile()
    local invalid
    if entries then
        invalid = installShared(entries, cached)
    else
        invalid = install(cached)
    end
    if failure then
        RML.Status("Using storage for this account. " .. failure)
    elseif invalid > 0 then
        RML.Status(invalid .. " macros have Lua errors and cannot run.")
    else
        RML.Status("Library loaded.")
    end
    if RML.OnSync then RML.OnSync() end
    if RML.OnBodyEditsReady then RML.OnBodyEditsReady() end
    if not failure and next(pending) then scheduleWrite() end
end)
