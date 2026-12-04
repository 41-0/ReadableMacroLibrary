local RML = ReadableMacroLibrary
local function indentSize()
    return RMLLocalState and RMLLocalState.indentSize == 4 and 4 or 2
end

local function isCodeAt(text, index)
    local position = 1
    while position < index do
        local last = RML.LuaNonCodeEnd(text, position) or position
        if last >= index then return false end
        position = last + 1
    end
    return true
end

local function insertedNewline(before, after, cursor)
    if string.len(after) ~= string.len(before) + 1 then return nil end
    if not cursor then
        cursor = 1
        while cursor <= string.len(before)
            and string.sub(before, cursor, cursor) == string.sub(after, cursor, cursor) do
            cursor = cursor + 1
        end
        -- Runs of newlines are indistinguishable by content on the original client.
        while cursor > 1 and string.sub(after, cursor - 1, cursor - 1) == "\n" do
            cursor = cursor - 1
        end
    end
    if string.sub(after, cursor, cursor) == "\n"
        and string.sub(after, 1, cursor - 1) .. string.sub(after, cursor + 1) == before then
        return cursor
    end
end

local function newlineIndent(before, after, cursor)
    local newline = insertedNewline(before, after, cursor)
    if not newline then return "" end
    local prefix = string.sub(after, 1, newline - 1)
    local _, _, line = string.find(prefix, "([^\r\n]*)$")
    local _, _, indent = string.find(line, "^([ \t]*)")
    local wordStart, _, word = string.find(line, "([%w_]+)[ \t]*$")
    if (word == "then" or word == "end")
        and isCodeAt(prefix, string.len(prefix) - string.len(line) + wordStart) then
        if word == "then" then return indent .. string.rep(" ", indentSize()) end
        if string.sub(indent, -1) == "\t" then return string.sub(indent, 1, -2) end
        return (string.gsub(indent, string.rep(" ?", indentSize()) .. "$", "", 1))
    end
    return indent
end

local editorWidth, editorHeight, editorTop = 706, 225, 295
local editorBottom = editorTop + editorHeight
local frame = CreateFrame("Frame", "ReadableMacroLibraryFrame", UIParent)
local backdrop = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 24,
    insets = {left = 6, right = 6, top = 6, bottom = 6}
}
frame:SetWidth(758)
frame:SetHeight(editorBottom + 38)
frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
frame:SetFrameStrata("DIALOG")
frame:SetBackdrop(backdrop)
frame:EnableMouse(true)
frame:SetMovable(true)
frame:SetClampedToScreen(false)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", function() frame:StartMoving() end)
frame:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
frame:Hide()
table.insert(UISpecialFrames, "ReadableMacroLibraryFrame")

local function label(parent, value, x, y, font)
    local item = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormalSmall")
    item:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    item:SetText(value)
    return item
end

local function button(parent, value, width, x, y, click)
    local item = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    item:SetWidth(width)
    item:SetHeight(22)
    item:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    item:SetText(value)
    item:SetScript("OnClick", click)
    return item
end

local function input(parent, name, width, x, y)
    local box = CreateFrame("EditBox", name, parent, "InputBoxTemplate")
    box:SetWidth(width)
    box:SetHeight(20)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    box:SetAutoFocus(false)
    return box
end

local roundedTexture = "Interface\\AddOns\\ReadableMacroLibrary\\Media\\RoundedButtons.tga"

local function roundedRegion(item, layer, x, y, width, height)
    local region = item:CreateTexture(nil, layer)
    region:SetAllPoints(item)
    region:SetTexture(roundedTexture)
    region:SetTexCoord(x / 128, (x + width) / 128, y / 128, (y + height) / 128)
    return region
end

local function setRoundedSelection(item, selected)
    if selected then
        item.border:SetVertexColor(1, 0.78, 0.2, 0.85)
    else
        item.border:SetVertexColor(0.8, 0.8, 0.8, 0.28)
    end
end

local function styleRounded(item, isTab)
    local width, height = 35, 35
    local fillY, borderX, borderY = 2, 42, 2
    if isTab then
        width, height = 71, 22
        fillY, borderX, borderY = 42, 2, 68
    end
    local background = roundedRegion(item, "BACKGROUND", 2, fillY, width, height)
    background:SetVertexColor(0, 0, 0, 0.5)
    item.border = roundedRegion(item, "OVERLAY", borderX, borderY, width, height)
    setRoundedSelection(item, false)
    local highlight = roundedRegion(item, "HIGHLIGHT", 2, fillY, width, height)
    highlight:SetVertexColor(1, 0.8, 0.25, 0.15)
end

local function iconButton(parent, size, x, y, rounded)
    local item = CreateFrame("Button", nil, parent)
    item:SetWidth(size)
    item:SetHeight(size)
    item:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local texture = item:CreateTexture(nil, "ARTWORK")
    local inset = rounded and 3 or 2
    texture:SetPoint("TOPLEFT", item, "TOPLEFT", inset, -inset)
    texture:SetPoint("BOTTOMRIGHT", item, "BOTTOMRIGHT", -inset, inset)
    texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    item.texture = texture
    if rounded then
        styleRounded(item, false)
    else
        item:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        local bg = item:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(item)
        bg:SetTexture(0.12, 0.12, 0.12, 0.85)
        item.border = bg
    end
    return item
end

label(frame, "Readable Macro Library", 17, -16, "GameFontNormalLarge")
local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)

local scroll = CreateFrame("ScrollFrame", nil, frame)
scroll:SetWidth(editorWidth)
scroll:SetHeight(editorHeight)
scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 17, -editorTop)
scroll:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8"})
scroll:SetBackdropColor(0, 0, 0, 0.65)
scroll:EnableMouseWheel(true)

local scrollbar = CreateFrame("Slider", nil, frame)
scrollbar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 4, 0)
scrollbar:SetWidth(14)
scrollbar:SetHeight(editorHeight)
scrollbar:SetOrientation("VERTICAL")
scrollbar:SetMinMaxValues(0, 0)
scrollbar:SetValueStep(1)
scrollbar:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
local thumb = scrollbar:GetThumbTexture()
if thumb then
    thumb:SetWidth(14)
    thumb:SetHeight(22)
end
local track = scrollbar:CreateTexture(nil, "BACKGROUND")
track:SetAllPoints(scrollbar)
track:SetTexture(0, 0, 0, 0.45)
scrollbar:EnableMouse(true)
scrollbar:EnableMouseWheel(true)
scrollbar:Hide()

local source = CreateFrame("EditBox", nil, scroll)
source:SetWidth(editorWidth)
source:SetHeight(editorHeight)
source:SetMultiLine(true)
source:SetAutoFocus(false)
source:SetFontObject(ChatFontNormal)
source:SetTextInsets(6, 6, 4, 4)
source:SetAltArrowKeyMode(false)
scroll:SetScrollChild(source)
source:SetScript("OnEscapePressed", function() source:ClearFocus() end)
source:SetScript("OnTabPressed", function() source:Insert(string.rep(" ", indentSize())) end)
local updatingScrollbar
local function scrollTo(offset)
    local range = math.max(0, scroll:GetVerticalScrollRange() or 0)
    local position = math.max(0, math.min(range, offset))
    scroll:SetVerticalScroll(position)
    updatingScrollbar = true
    scrollbar:SetMinMaxValues(0, range)
    scrollbar:SetValue(position)
    updatingScrollbar = nil
    if range > 0 then scrollbar:Show() else scrollbar:Hide() end
end

scrollbar:SetScript("OnValueChanged", function()
    if not updatingScrollbar then scroll:SetVerticalScroll(scrollbar:GetValue()) end
end)

local function scrollWheel()
    scrollTo(scroll:GetVerticalScroll() - arg1 * 36)
end
scroll:SetScript("OnMouseWheel", scrollWheel)
scrollbar:SetScript("OnMouseWheel", scrollWheel)

local cursorTop, cursorBottom
local function scrollToCursor()
    local offset = scroll:GetVerticalScroll()
    if cursorTop and cursorTop < offset then
        offset = cursorTop
    elseif cursorBottom and cursorBottom > offset + editorHeight then
        offset = cursorBottom - editorHeight
    end
    scrollTo(offset)
end

source:SetScript("OnCursorChanged", function()
    cursorTop = -(arg2 or 0)
    cursorBottom = cursorTop + (arg4 or 12) + 8
    scrollToCursor()
end)

local measure = label(frame, "", 17, -editorTop, "ChatFontNormal")
measure:SetWidth(editorWidth - 12)
measure:SetAlpha(0)
measure:SetNonSpaceWrap(true)
local status = label(frame, "", 17, -(editorBottom + 9))
status:SetWidth(724)
status:SetHeight(24)
status:SetJustifyH("LEFT")
status:SetJustifyV("TOP")
local title = label(frame, "", 17, -274)
local category = "Common"
local slotCount = RML.categoryLimit
local selected, loading, moveMode
local drafts, slots, tabs = {}, {}, {}
local refresh, chooseMacro, showPicker
local editButton, deleteButton, moveButton

local function showStatus(message)
    status:SetText((string.gsub(message or "", "|", "||")))
end

RML.OnRunIssue = function(message)
    if frame:IsShown() and not drafts[selected] then showStatus(message) end
end

RML.OnStatus = function(message)
    if not drafts[selected] then showStatus(message) end
end

local function draftStatus(draft)
    if not draft then return nil end
    if draft.queued then return "Body edit queued until combat ends." end
    return "Draft: " .. draft.failure
end

local function showBodyState()
    if not selected then return end
    local draft = drafts[selected]
    title:SetText(selected .. (draft and " *" or ""))
    showStatus(draftStatus(draft) or RML.lastStatus)
end

local function saveBody(name, entry, text)
    local ok, failure = RML.Save(name, name, entry.category, text, entry.icon)
    if ok then
        if text ~= entry.body then RML.lastRunIssue = nil end
        drafts[name] = nil
    else
        drafts[name] = {text = text, failure = failure}
    end
end

local function applyBody()
    if loading or not selected then return end
    local text = source:GetText() or ""
    local entry = RML.Get(selected)
    if not entry then return end
    local draft = drafts[selected]

    if text == entry.body then
        if not draft then return end
        drafts[selected] = nil
    elseif draft and draft.text == text then
        return
    elseif RML.ShouldDeferBodyEdits() then
        drafts[selected] = {
            text = text, queued = true,
            baseBody = draft and draft.queued and draft.baseBody or entry.body
        }
    else
        saveBody(selected, entry, text)
    end
    showBodyState()
end

local retryOldScriptDrafts = true
RML.OnBodyEditsReady = function()
    if RML.ShouldDeferBodyEdits() then return end
    local selectedUpdated
    for name, draft in pairs(drafts) do
        if draft.queued then
            local entry = RML.Get(name)
            if not entry or (entry.body ~= draft.baseBody and entry.body ~= draft.text) then
                drafts[name] = {text = draft.text, failure = "The stored macro changed. Edit the draft to apply it."}
            else
                saveBody(name, entry, draft.text)
            end
            if name == selected then selectedUpdated = true end
        elseif retryOldScriptDrafts and RML.IsScriptMacro(draft.text)
            and string.find(draft.failure or "", "/", 1, true) then
            local entry = RML.Get(name)
            if entry then saveBody(name, entry, draft.text) end
            if name == selected then selectedUpdated = true end
        end
    end
    retryOldScriptDrafts = false
    if selectedUpdated and frame:IsShown() then showBodyState() end
end

local indentCheckbox = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
indentCheckbox:SetWidth(20)
indentCheckbox:SetHeight(20)
indentCheckbox:SetPoint("TOPLEFT", frame, "TOPLEFT", 400, -11)
label(frame, "4-space indent", 423, -16)
indentCheckbox:SetScript("OnClick", function()
    local checked = indentCheckbox:GetChecked()
    RMLLocalState.indentSize = (checked == 1 or checked == true) and 4 or 2
end)

local combatCheckbox = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
combatCheckbox:SetWidth(20)
combatCheckbox:SetHeight(20)
combatCheckbox:SetPoint("TOPLEFT", frame, "TOPLEFT", 513, -11)
label(frame, "Apply body edits in combat", 536, -16)
combatCheckbox:SetScript("OnClick", function()
    local checked = combatCheckbox:GetChecked()
    RML.SetCombatEdits(checked == 1 or checked == true)
end)

local previousText = ""
local insertingIndent
source:SetScript("OnTextChanged", function()
    if insertingIndent then return end
    local text = source:GetText() or ""
    if not loading then
        local cursor = source.GetCursorPosition and source:GetCursorPosition()
        local indent = newlineIndent(previousText, text, cursor)
        if indent ~= "" then
            insertingIndent = true
            source:Insert(indent)
            insertingIndent = nil
            text = source:GetText() or ""
        end
    end
    previousText = text
    applyBody()
    local displayText = string.gsub(text, "|", "||")
    if displayText == "" or string.sub(displayText, -1) == "\n" then
        displayText = displayText .. " "
    end
    measure:SetText(displayText)
    source:SetHeight(math.max(editorHeight, (measure:GetHeight() or 0) + 8))
    scroll:UpdateScrollChildRect()
    if loading then
        scrollTo(0)
    else
        scrollToCursor()
    end
end)
source:SetScript("OnEditFocusLost", function()
    applyBody()
    RML.Flush()
end)

local picker = CreateFrame("Frame", "RMLIconPicker", frame)
picker:SetWidth(434)
picker:SetHeight(410)
picker:SetPoint("CENTER", frame, "CENTER", 0, 0)
picker:SetFrameStrata("FULLSCREEN_DIALOG")
picker:SetBackdrop(backdrop)
picker:EnableMouse(true)
picker:Hide()
table.insert(UISpecialFrames, "RMLIconPicker")
label(picker, "Macro name and icon", 17, -16, "GameFontNormalLarge")
local nameBox = input(picker, "RMLMacroName", 395, 21, -42)
nameBox:SetMaxLetters(48)
label(picker, "Search icons", 17, -76)
local searchBox = input(picker, "RMLIconSearch", 256, 96, -72)
searchBox:SetMaxLetters(80)
local pickerStatus = label(picker, "", 17, -363)
pickerStatus:SetWidth(399)
pickerStatus:SetJustifyH("LEFT")
local iconChoices, iconCatalog = {}, {}
local iconPage, iconCount, matches, selectedIcon, editing
local iconsPerPage = 60
local iconPageLabel = label(picker, "", 59, -324)
local previousPage, nextPage

local function normalizeIconName(value)
    value = string.gsub(string.lower(value), "[_%s%-]+", " ")
    value = string.gsub(value, "^ +", "")
    return (string.gsub(value, " +$", ""))
end

local function getIcon(id)
    local icon = iconCatalog[id]
    if icon == nil then
        local path = GetMacroIconInfo(id)
        if path and path ~= "" then
            local _, _, name = string.find(path, "([^\\/]+)$")
            name = name or path
            name = string.gsub(name, "%.[Bb][Ll][Pp]$", "")
            name = string.gsub(name, "%.[Tt][Gg][Aa]$", "")
            icon = {path = path, name = name, searchName = normalizeIconName(name)}
        else
            icon = false
        end
        iconCatalog[id] = icon
    end
    return icon
end

local function updateIconSelection(item)
    local selected = item.icon and item.icon.path == selectedIcon
    if item.selected == selected then return end
    item.selected = selected
    if selected then
        item.border:SetTexture(1, 0.78, 0.2, 1)
    else
        item.border:SetTexture(0.12, 0.12, 0.12, 0.85)
    end
end

local function updateIcons()
    local count = matches and table.getn(matches) or iconCount
    local pages = math.max(1, math.ceil(count / iconsPerPage))
    iconPage = math.max(1, math.min(iconPage, pages))
    iconPageLabel:SetText(count > 0 and (iconPage .. " / " .. pages) or "No results")
    if iconPage > 1 then previousPage:Enable() else previousPage:Disable() end
    if iconPage < pages then nextPage:Enable() else nextPage:Disable() end

    for _, item in ipairs(iconChoices) do item:Hide() end
    GameTooltip:Hide()
    local offset = (iconPage - 1) * iconsPerPage
    local shown = 0
    local visible = math.min(iconsPerPage, count - offset)
    -- Spread texture loads over frames to limit stalls on previously unseen pages.
    picker:SetScript("OnUpdate", function()
        local last = math.min(shown + 15, visible)
        for index = shown + 1, last do
            local id = offset + index
            local item = iconChoices[index]
            local icon = matches and matches[id] or getIcon(id)
            if item.icon ~= icon then
                item.icon = icon
                item.texture:SetTexture(icon and icon.path or nil)
            end
            if icon then
                updateIconSelection(item)
                item:Show()
            end
        end
        shown = last
        if shown == visible then picker:SetScript("OnUpdate", nil) end
    end)
end

local spellAliases
local function getSpellAliases()
    if not spellAliases then
        spellAliases = {}
        for className, spells in pairs(RML.IconSpellNames) do
            for textureName, spellNames in pairs(spells) do
                local aliases = spellAliases[textureName]
                if not aliases then
                    aliases = {}
                    spellAliases[textureName] = aliases
                end
                table.insert(aliases, className .. " " .. spellNames)
            end
        end
    end
    return spellAliases
end

local function matchesIcon(icon, query, aliases)
    if string.find(icon.searchName, query, 1, true) then return true end
    local names = aliases[string.lower(icon.name)]
    if names then
        for _, name in ipairs(names) do
            if string.find(name, query, 1, true) then return true end
        end
    end
end

local function filterIcons()
    if not iconCount then return end
    local query = normalizeIconName(searchBox:GetText() or "")
    matches = nil
    if query ~= "" then
        matches = {}
        local aliases = getSpellAliases()
        for id = 1, iconCount do
            local icon = getIcon(id)
            if icon and matchesIcon(icon, query, aliases) then
                table.insert(matches, icon)
            end
        end
    end
    iconPage = 1
    updateIcons()
end

for index = 1, iconsPerPage do
    local item = iconButton(picker, 36, 17 + math.mod(index - 1, 10) * 40,
        -100 - math.floor((index - 1) / 10) * 36)
    iconChoices[index] = item
    item:SetScript("OnClick", function()
        if not item.icon then return end
        selectedIcon = item.icon.path
        for _, choice in ipairs(iconChoices) do updateIconSelection(choice) end
    end)
    item:SetScript("OnEnter", function()
        if not item.icon then return end
        GameTooltip:SetOwner(item, "ANCHOR_RIGHT")
        GameTooltip:SetText(item.icon.name)
        GameTooltip:Show()
    end)
    item:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

showPicker = function(name)
    editing = name
    local entry = RML.Get(name)
    selectedIcon = entry and entry.icon or RML.defaultIcon
    local count = GetNumMacroIcons() or 0
    if count ~= iconCount then iconCatalog = {} end
    iconCount = count
    pickerStatus:SetText("")
    nameBox:SetText(name or "")
    filterIcons()
    picker:Show()
    nameBox:SetFocus()
    nameBox:HighlightText()
end

local function accept()
    local name = nameBox:GetText()
    local entry = RML.Get(editing)
    local ok, failure = RML.Save(editing, name, category, entry and entry.body or "", selectedIcon)
    if not ok then pickerStatus:SetText(failure); return end
    if editing and name ~= editing then
        drafts[name] = drafts[editing]
        drafts[editing] = nil
    end
    picker:Hide()
    chooseMacro(name)
end
nameBox:SetScript("OnEnterPressed", accept)
nameBox:SetScript("OnEscapePressed", function() picker:Hide() end)
searchBox:SetScript("OnTextChanged", filterIcons)
button(picker, "Clear", 54, 362, -71, function()
    searchBox:SetText("")
end)
searchBox:SetScript("OnEnterPressed", function() searchBox:ClearFocus() end)
searchBox:SetScript("OnEscapePressed", function() picker:Hide() end)
picker:SetScript("OnHide", function()
    nameBox:ClearFocus()
    searchBox:ClearFocus()
    picker:SetScript("OnUpdate", nil)
    GameTooltip:Hide()
end)
previousPage = button(picker, "<", 34, 17, -317, function()
    iconPage = iconPage - 1
    updateIcons()
end)
nextPage = button(picker, ">", 34, 142, -317, function()
    iconPage = iconPage + 1
    updateIcons()
end)
button(picker, "OK", 68, 274, -317, accept)
button(picker, "Cancel", 68, 348, -317, function() picker:Hide() end)

for index = 1, slotCount do
    local x = 17 + math.mod(index - 1, 15) * 48
    local y = -44 - math.floor((index - 1) / 15) * 49
    local item = iconButton(frame, 35, x + 5, y, true)
    local caption = label(frame, "", x, y - 35)
    caption:SetWidth(46)
    caption:SetHeight(13)
    caption:SetJustifyH("CENTER")
    item.caption = caption
    item:RegisterForDrag("LeftButton")
    item:SetScript("OnDragStart", function() RML.BeginActionDrag(item.macro, item) end)
    item:SetScript("OnDragStop", RML.EndActionDrag)
    item:SetScript("OnClick", function()
        if item.macro then chooseMacro(item.macro) else showPicker(nil) end
    end)
    item:SetScript("OnEnter", function()
        GameTooltip:SetOwner(item, "ANCHOR_RIGHT")
        GameTooltip:SetText(item.macro or "New Macro")
        GameTooltip:Show()
    end)
    item:SetScript("OnLeave", function() GameTooltip:Hide() end)
    slots[index] = item
end

refresh = function()
    local names = RML.List(category)
    for index, item in ipairs(slots) do
        local name = names[index]
        local entry = RML.Get(name)
        item.macro = name
        item.texture:SetTexture(entry and entry.icon or nil)
        local caption = name or ""
        if string.len(caption) > 7 then caption = string.sub(caption, 1, 5) .. "..." end
        item.caption:SetText(caption)
        setRoundedSelection(item, name and name == selected)
    end
    for name, item in pairs(tabs) do
        local active = name == category
        setRoundedSelection(item, active)
        if active then item:LockHighlight() else item:UnlockHighlight() end
    end
end

local sizeLabel = label(frame, "", 392, -248)
local sizeSlider = CreateFrame("Slider", nil, frame)
sizeSlider:SetPoint("TOPLEFT", frame, "TOPLEFT", 504, -244)
sizeSlider:SetWidth(223)
sizeSlider:SetHeight(16)
sizeSlider:SetOrientation("HORIZONTAL")
sizeSlider:SetMinMaxValues(RML.minFontSize, RML.maxFontSize)
sizeSlider:SetValueStep(1)
sizeSlider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
sizeSlider:EnableMouse(true)
local track = sizeSlider:CreateTexture(nil, "BACKGROUND")
track:SetPoint("LEFT", sizeSlider, "LEFT", 0, 0)
track:SetPoint("RIGHT", sizeSlider, "RIGHT", 0, 0)
track:SetHeight(4)
track:SetTexture(0.45, 0.45, 0.45, 0.65)

local settingSlider
local function syncSize(entry)
    if entry then
        local size = entry.fontSize or RML.defaultFontSize
        settingSlider = true
        sizeSlider:SetValue(size)
        settingSlider = nil
        sizeLabel:SetText("Bar text size: " .. size)
        sizeLabel:Show()
        sizeSlider:Show()
    else
        sizeLabel:Hide()
        sizeSlider:Hide()
    end
end

sizeSlider:SetScript("OnValueChanged", function()
    if settingSlider or not selected then return end
    local entry = RML.Get(selected)
    if not entry then return end
    local size = math.floor(sizeSlider:GetValue() + 0.5)
    local ok, failure = RML.Save(selected, selected, entry.category, entry.body, entry.icon, size)
    if ok then
        sizeLabel:SetText("Bar text size: " .. size)
    else
        syncSize(entry)
        showStatus(failure)
    end
end)

chooseMacro = function(name)
    source:ClearFocus()
    local entry = RML.Get(name)
    selected = entry and name or nil
    moveMode = nil
    local draft = drafts[selected]
    loading = true
    source:SetText(draft and draft.text or (entry and entry.body or ""))
    previousText = source:GetText() or ""
    loading = nil
    scrollTo(0)
    source:EnableMouse(entry and true or false)
    syncSize(entry)
    title:SetText(selected and (selected .. (draft and " *" or "")) or "Select or create a macro.")
    if selected then
        editButton:Enable(); deleteButton:Enable(); moveButton:Enable()
    else
        editButton:Disable(); deleteButton:Disable(); moveButton:Disable()
    end
    showStatus(draftStatus(draft) or RML.lastRunIssue or RML.lastStatus)
    refresh()
end

button(frame, "New Macro", 91, 17, -241, function() showPicker(nil) end)
editButton = button(frame, "Name / Icon", 104, 114, -241, function() showPicker(selected) end)
moveButton = button(frame, "Move", 65, 224, -241, function()
    moveMode = not moveMode
    showStatus(moveMode and "Choose the destination tab." or RML.lastStatus)
end)
deleteButton = button(frame, "Delete", 67, 295, -241, function()
    frame.deleteName = selected
    StaticPopup_Show("RML_DELETE_MACRO", selected)
end)
StaticPopupDialogs["RML_DELETE_MACRO"] = {
    text = "Delete macro %s?", button1 = "Delete", button2 = "Cancel",
    timeout = 0, whileDead = 1, hideOnEscape = 1,
    OnAccept = function()
        local name = frame.deleteName
        if not name then return end
        local ok, failure = RML.Delete(name)
        if ok then drafts[name] = nil; chooseMacro(nil) else showStatus(failure) end
    end
}

for index, name in ipairs(RML.categories) do
    local target = name
    local tab = CreateFrame("Button", nil, frame)
    tab:SetWidth(71)
    tab:SetHeight(22)
    tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 17 + (index - 1) * 73, 0)
    styleRounded(tab, true)
    local caption = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    caption:SetPoint("CENTER", tab, "CENTER", 0, 0)
    caption:SetText(target)
    tabs[target] = tab
    tab:SetScript("OnClick", function()
        if target == category then moveMode = nil; showStatus(RML.lastStatus); return end
        if moveMode and selected then
            local entry = RML.Get(selected)
            local ok, failure = RML.Save(selected, selected, target, entry.body, entry.icon)
            if not ok then showStatus(failure); return end
            category = target
            chooseMacro(selected)
        else
            category = target
            chooseMacro(nil)
        end
    end)
end

RML.OnSync = function()
    if not RMLLocalState.drafts then RMLLocalState.drafts = drafts end
    drafts = RMLLocalState.drafts
    RML.RefreshActionBar()
    if not frame:IsShown() then return end
    local entry = RML.Get(selected)
    if selected and (not entry or entry.category ~= category
        or (not drafts[selected] and (source:GetText() or "") ~= entry.body)) then
        chooseMacro(entry and entry.category == category and selected or nil)
    else
        syncSize(entry)
        refresh()
    end
end
frame:SetScript("OnShow", function()
    if RML.ReloadImports() then RML.RefreshActionBar() end
    indentCheckbox:SetChecked(indentSize() == 4 and 1 or nil)
    combatCheckbox:SetChecked(RML.AllowsCombatEdits() and 1 or nil)
    chooseMacro(selected)
end)
frame:SetScript("OnHide", function()
    picker:Hide()
    applyBody()
    source:ClearFocus()
    RML.CancelActionDrag()
    RML.Flush()
end)
function RML.Toggle()
    if frame:IsShown() then frame:Hide() else frame:Show() end
end
SLASH_READABLEMACROLIBRARY1 = "/rml"
SlashCmdList.READABLEMACROLIBRARY = function(message)
    local command = string.lower((string.gsub(message or "", "^%s*(.-)%s*$", "%1")))
    if command == "trace" then RML.PrintExecutionTrace()
    else RML.Toggle() end
end
