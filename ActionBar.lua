local RML = ReadableMacroLibrary
local buttons, actionButtons = {}, {}
local overlayTargets = {}
local bongosUpdate
local revealed = {}
local dragName, dragSource, dragSlot
local prefixes = {
    "ActionButton", "BonusActionButton", "MultiBarBottomLeftButton",
    "MultiBarBottomRightButton", "MultiBarRightButton", "MultiBarLeftButton"
}

local function getSlot(item)
    if item.bongos then return BActionButton.GetPagedID(item.button:GetID()) end
    return ActionButton_GetPagedID(item.button)
end

local function binding(slot)
    local name = RMLActionSlots and RMLActionSlots[slot]
    if name and not HasAction(slot) then return RML.Get(name), name end
end

local function updateCaption(item, name, size)
    local width = item.button:GetWidth() or 0
    if item.captionName == name and item.captionWidth == width and item.captionSize == size then return end
    item.captionName, item.captionWidth, item.captionSize = name, width, size

    local caption = item.caption
    if item.captionFont then caption:SetFont(item.captionFont, size, "OUTLINE") end
    caption:SetText(name)
    local length = string.len(name)
    while length > 0 and caption:GetStringWidth() > width do
        length = length - 1
        caption:SetText(string.sub(name, 1, length) .. "...")
    end
    if caption:GetStringWidth() > width then caption:SetText("") end
end

local function refreshButton(item, restoreVisibility)
    local entry, name = binding(getSlot(item))
    if entry then
        updateCaption(item, name, entry.fontSize or RML.defaultFontSize)
        item.icon:SetTexture(entry.icon)
        item.icon:Show()
        item.overlay:Show()
        if item.bongos then item.button:Show() end
    else
        local wasAssigned = item.overlay:IsShown()
        item.icon:Hide()
        item.overlay:Hide()
        if item.bongos and restoreVisibility and wasAssigned then bongosUpdate(item.button) end
    end
end

local function refresh()
    for _, item in ipairs(buttons) do refreshButton(item, true) end
end

RML.RefreshActionBar = refresh

function RML.UpdateActionBarName(oldName, newName)
    if not RMLActionSlots then return end
    for slot, name in pairs(RMLActionSlots) do
        if name == oldName then RMLActionSlots[slot] = newName end
    end
    refresh()
end

local function isActive(value)
    return value == true or (type(value) == "number" and value > 0)
end

local function cursorHasAction()
    return isActive(CursorHasItem()) or isActive(CursorHasSpell()) or isActive(CursorHasMoney())
        or (CursorHasMacro and isActive(CursorHasMacro()))
end

local function runBoundMacro(name)
    local ok, result = pcall(RML_Run, name)
    if ok then return result end
    RML.RunIssue(name, tostring(result))
end

local function canMove(item)
    if item.bongos then
        return (BActionSets_ButtonsLocked and not isActive(BActionSets_ButtonsLocked()))
            or (BActionSets_IsQuickMoveKeyDown and isActive(BActionSets_IsQuickMoveKeyDown()))
            or isActive(bg_showGrid)
    end
    return (LOCK_ACTIONBAR ~= "1" and not isActive(LOCK_ACTIONBAR))
        or isActive(IsShiftKeyDown())
end

local function attach(button, bongos)
    local item = actionButtons[button]
    if item then
        if bongos then item.bongos = true end
        return item
    end

    local overlay = CreateFrame("Button", nil, button)
    overlay:SetAllPoints(button)
    overlay:SetFrameLevel(button:GetFrameLevel() + 2)
    overlay:EnableMouse(true)
    overlay:RegisterForClicks("LeftButtonUp")
    overlay:RegisterForDrag("LeftButton")
    overlay:Hide()
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", 3, -3)
    icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 3)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:Hide()
    local caption = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    caption:SetPoint("BOTTOM", overlay, "BOTTOM", 0, 0)
    item = {button = button, overlay = overlay, icon = icon, caption = caption,
        captionFont = STANDARD_TEXT_FONT or caption:GetFont(), bongos = bongos}
    table.insert(buttons, item)
    actionButtons[button] = item
    overlayTargets[overlay] = item

    overlay:SetScript("OnClick", function()
        if dragName then return end
        local slot = getSlot(item)
        local entry, name = binding(slot)
        if not entry then return end
        if cursorHasAction() then
            PlaceAction(slot)
        else
            runBoundMacro(name)
        end
    end)
    overlay:SetScript("OnReceiveDrag", function()
        if not dragName then PlaceAction(getSlot(item)) end
    end)
    overlay:SetScript("OnDragStart", function()
        if not canMove(item) then return end
        local slot = getSlot(item)
        local entry, name = binding(slot)
        if entry then RML.BeginActionDrag(name, overlay, slot) end
    end)
    overlay:SetScript("OnDragStop", function() RML.EndActionDrag() end)
    overlay:SetScript("OnEnter", function()
        if dragName then return end
        local entry, name = binding(getSlot(item))
        if entry then
            GameTooltip:SetOwner(overlay, "ANCHOR_RIGHT")
            GameTooltip:SetText(name)
            GameTooltip:Show()
        end
    end)
    overlay:SetScript("OnLeave", function()
        if GameTooltip:IsOwned(overlay) then GameTooltip:Hide() end
    end)
    return item
end

local function connectBongos()
    if bongosUpdate or not BActionButton or type(BActionButton.GetPagedID) ~= "function"
        or type(BActionButton.Update) ~= "function" then return end
    bongosUpdate = BActionButton.Update
    for id = 1, 120 do
        local button = getglobal("BActionButton" .. id)
        if button then attach(button, true) end
    end
    BActionButton.Update = function(button)
        bongosUpdate(button)
        refreshButton(attach(button, true))
        if revealed[button] then button:Show() end
    end
    local hideGrid = BActionButton.HideGrid
    if hideGrid then
        BActionButton.HideGrid = function(button)
            local item = actionButtons[button]
            if not revealed[button] and not (item and binding(getSlot(item))) then
                hideGrid(button)
            end
        end
    end
end

local dragIcon = CreateFrame("Frame", nil, UIParent)
dragIcon:SetFrameStrata("TOOLTIP")
dragIcon:SetWidth(30)
dragIcon:SetHeight(30)
dragIcon:EnableMouse(false)
dragIcon:Hide()
local texture = dragIcon:CreateTexture(nil, "ARTWORK")
texture:SetAllPoints(dragIcon)

local function followCursor()
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    dragIcon:ClearAllPoints()
    dragIcon:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale + 12, y / scale - 12)
end
dragIcon:SetScript("OnUpdate", followCursor)

function RML.BeginActionDrag(name, source, originSlot)
    local entry = RML.Get(name)
    if not entry or not RMLActionSlots or cursorHasAction() or isActive(SpellIsTargeting()) then return end
    GameTooltip:Hide()
    dragName, dragSource, dragSlot = name, source, originSlot
    texture:SetTexture(entry.icon)
    followCursor()
    dragIcon:Show()
    for _, item in ipairs(buttons) do
        local button = item.button
        if item.bongos and not button:IsShown() and button:GetParent():IsVisible()
            and not HasAction(getSlot(item)) then
            revealed[button] = item
            button:Show()
        end
    end
end

function RML.CancelActionDrag()
    dragName, dragSource, dragSlot = nil, nil, nil
    dragIcon:Hide()
    for button, item in pairs(revealed) do
        bongosUpdate(button)
        refreshButton(item)
        revealed[button] = nil
    end
end

local function cursorOver(button, x, y)
    if not button:IsVisible() then return false end
    local left, right, bottom, top = button:GetLeft(), button:GetRight(), button:GetBottom(), button:GetTop()
    if not left or not right or not bottom or not top then return false end
    local scale = button:GetEffectiveScale()
    return x >= left * scale and x <= right * scale and y >= bottom * scale and y <= top * scale
end

function RML.EndActionDrag()
    if not dragName then return end
    local name, source, originSlot = dragName, dragSource, dragSlot
    local target = GetMouseFocus()
    local item = actionButtons[target] or overlayTargets[target]
    local x, y = GetCursorPosition()

    -- The client may leave mouse focus on the source until the drag handler returns.
    if target == source or (not item and (not target or target == WorldFrame)) then
        item = nil
        if not ReadableMacroLibraryFrame or not cursorOver(ReadableMacroLibraryFrame, x, y) then
            for _, candidate in ipairs(buttons) do
                if cursorOver(candidate.button, x, y) then item = candidate; break end
            end
        end
    end

    local slot = item and item.button:IsVisible() and getSlot(item)
    RML.CancelActionDrag()
    if not RML.Get(name) or cursorHasAction() or isActive(SpellIsTargeting()) then return end
    if originSlot and RMLActionSlots[originSlot] ~= name then return end
    if slot and (HasAction(slot) or (RMLActionSlots[slot] and RMLActionSlots[slot] ~= name)) then
        RML.Status("Drop onto an empty action bar slot.")
        return
    end
    if slot == originSlot then return end
    if originSlot then RMLActionSlots[originSlot] = nil end
    if slot then RMLActionSlots[slot] = name end
    refresh()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
events:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
events:RegisterEvent("UPDATE_BONUS_ACTIONBAR")
events:SetScript("OnEvent", function()
    if event == "PLAYER_LOGIN" then
        if type(ActionButton_GetPagedID) ~= "function" then return end
        if type(RMLActionSlots) ~= "table" then RMLActionSlots = {} end
        connectBongos()
        for _, prefix in ipairs(prefixes) do
            for index = 1, 12 do
                local button = getglobal(prefix .. index)
                if button then attach(button) end
            end
        end

        -- The stock key bindings call UseAction with the same paged slot ID.
        local nativeUseAction = UseAction
        UseAction = function(slot, checkCursor, onSelf)
            if RMLActionSlots[slot] and not isActive(SpellIsTargeting()) and not cursorHasAction() then
                local entry, name = binding(slot)
                if entry then return runBoundMacro(name) end
            end
            return nativeUseAction(slot, checkCursor, onSelf)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        connectBongos()
    elseif event == "ACTIONBAR_SLOT_CHANGED" and RMLActionSlots then
        local slot = tonumber(arg1)
        if slot and RMLActionSlots[slot] and HasAction(slot) then
            RMLActionSlots[slot] = nil
        end
    end
    refresh()
end)
