local RML = ReadableMacroLibrary
local buttons, actionButtons = {}, {}
local overlayTargets = {}
local bongosUpdate, hookedPfBars, hookedDabPage, hookedBartenderGrid
local refreshFrame, hookedDabAction
local stockUpdate, pfUpdate
local rediscover, loggedIn
local revealed = {}
local dragName, dragSource, dragSlot
local prefixes = {
    "ActionButton", "BonusActionButton", "MultiBarBottomLeftButton",
    "MultiBarBottomRightButton", "MultiBarRightButton", "MultiBarLeftButton"
}

local function validSlot(value)
    local slot = tonumber(value)
    if slot and slot >= 1 and slot <= 120 and slot == math.floor(slot) then return slot end
end

local function getSlot(item)
    local button, provider = item.button, item.provider
    if provider == "bongos" then return validSlot(BActionButton.GetPagedID(button:GetID())) end
    if provider == "pfui" then return validSlot(button.id) end
    if item.resolve then
        local ok, value = pcall(item.resolve, button)
        if ok then return validSlot(value) end
        return nil
    end
    if type(ActionButton_GetPagedID) == "function" then
        return validSlot(ActionButton_GetPagedID(button))
    end
end

local function isDropVisible(item)
    local button = item.button
    if not button:IsVisible() then return false end
    if item.provider == "dab" and button.fauxhidden then return false end
    local alpha = button.GetEffectiveAlpha and button:GetEffectiveAlpha()
    return not alpha or alpha > 0
end

local function binding(slot)
    local name = slot and RMLActionSlots and RMLActionSlots[slot]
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

local function renderWithButton(update, item)
    local previous = this
    this = item.button
    local ok, failure = pcall(update)
    this = previous
    if not ok then RML.RunIssue("Action bar", tostring(failure)) end
end

local function renderButton(item, slot)
    local button = item.button
    if item.provider == "bongos" and bongosUpdate then
        bongosUpdate(button)
    elseif item.provider == "pfui" and pfUpdate then
        pfUpdate(button)
    elseif item.provider == "dab" and type(DAB_ActionButton_Update) == "function" then
        renderWithButton(DAB_ActionButton_Update, item)
    elseif (not item.provider or item.provider == "bartender") and stockUpdate then
        renderWithButton(stockUpdate, item)
    else
        -- An unrecognized bar may expose an icon without exposing a refresh API.
        local name = button:GetName()
        local icon = button.icon or (name and getglobal(name .. "Icon"))
        if icon and type(icon.SetTexture) == "function" and slot then
            local texture = GetActionTexture(slot)
            icon:SetTexture(texture)
            if texture then icon:Show() else icon:Hide() end
        end
    end
end

local function refreshButton(item, nativeUpdated)
    local slot = getSlot(item)
    local entry, name = binding(slot)
    local wasAssigned = item.overlay:IsShown()
    if not nativeUpdated and (entry or wasAssigned) then renderButton(item, slot) end
    if entry then
        updateCaption(item, name, entry.fontSize or RML.defaultFontSize)
        item.overlay:SetFrameLevel(item.button:GetFrameLevel() + 2)
        item.overlay:Show()
        local button = item.button
        -- Some bars hide empty game slots even when GetActionTexture returns an icon.
        if not button:IsShown() and button:GetParent():IsVisible() then
            item.shownByRML = true
            button:Show()
        end
    else
        item.overlay:Hide()
        if wasAssigned and item.provider == "bartender" and item.shownByRML
            and slot and not HasAction(slot) then item.button:Hide() end
        item.shownByRML = nil
    end
end

local function refresh()
    for _, item in ipairs(buttons) do refreshButton(item) end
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

local function runBoundMacro(name, mouseButton)
    local previousArg1 = arg1
    if mouseButton then arg1 = mouseButton end
    local ok, result = pcall(RML_Run, name)
    arg1 = previousArg1
    if ok then return result end
    RML.RunIssue(name, tostring(result))
end

local function canMove(item)
    if item.provider == "bongos" then
        return (BActionSets_ButtonsLocked and not isActive(BActionSets_ButtonsLocked()))
            or (BActionSets_IsQuickMoveKeyDown and isActive(BActionSets_IsQuickMoveKeyDown()))
            or isActive(bg_showGrid)
    end
    if item.canMove then return isActive(item.canMove(item.button)) end
    if item.provider == "pfui" and pfUI_config and pfUI_config.bars
        and pfUI_config.bars.shiftdrag ~= "1" then
        return LOCK_ACTIONBAR ~= "1" and not isActive(LOCK_ACTIONBAR)
    end
    return (LOCK_ACTIONBAR ~= "1" and not isActive(LOCK_ACTIONBAR))
        or isActive(IsShiftKeyDown())
end

local function attach(button, provider, resolve, move)
    local item = actionButtons[button]
    if item then
        if provider then item.provider, item.resolve, item.canMove = provider, resolve, move end
        return item
    end

    local overlay = CreateFrame("Button", nil, button)
    overlay:SetAllPoints(button)
    overlay:SetFrameLevel(button:GetFrameLevel() + 2)
    overlay:EnableMouse(true)
    overlay:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    overlay:RegisterForDrag("LeftButton")
    overlay:Hide()
    local caption = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    caption:SetPoint("BOTTOM", overlay, "BOTTOM", 0, 0)
    item = {button = button, overlay = overlay, caption = caption,
        captionFont = STANDARD_TEXT_FONT or caption:GetFont(), provider = provider,
        resolve = resolve, canMove = move}
    table.insert(buttons, item)
    actionButtons[button] = item
    overlayTargets[overlay] = item

    overlay:SetScript("OnClick", function()
        local mouseButton = arg1
        if dragName then return end
        local slot = getSlot(item)
        local entry, name = binding(slot)
        if not entry then return end
        if cursorHasAction() then
            if mouseButton ~= "RightButton" then PlaceAction(slot) end
        else
            runBoundMacro(name, mouseButton)
        end
    end)
    overlay:SetScript("OnReceiveDrag", function()
        local slot = getSlot(item)
        if slot and not dragName then PlaceAction(slot) end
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
        if button then attach(button, "bongos") end
    end
    BActionButton.Update = function(button)
        bongosUpdate(button)
        refreshButton(attach(button, "bongos"), true)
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

local function dabCanMove(button)
    local profile = DAB_Settings and DAB_Settings[DAB_INDEX]
    local id = button:GetID()
    local entry = profile and profile.Buttons and profile.Buttons[id]
    if not entry or isActive(DAB_DRAGGING_UNLOCKED)
        or (DAB_Check_ModifierKey and DAB_Check_ModifierKey(profile.DragLockOverride)) then return false end
    if entry.Bar == "F" then
        local floater = profile.Floaters and profile.Floaters[id]
        return floater and not isActive(floater.buttonLocked)
    end
    local bar = profile.Bar and profile.Bar[entry.Bar]
    return bar and not isActive(bar.buttonsLocked)
end

local function discoverKnown()
    connectBongos()
    local bartender = Bar1Button1 and Bar1Button1 == getglobal("ActionButton1")
        and IsAddOnLoaded and isActive(IsAddOnLoaded("Bartender2"))
    if bartender and not hookedBartenderGrid and type(MultiActionBar_HideAllGrids) == "function" then
        local nativeHideGrids = MultiActionBar_HideAllGrids
        hookedBartenderGrid = true
        MultiActionBar_HideAllGrids = function()
            nativeHideGrids()
            refreshFrame:Show()
        end
    end
    for _, prefix in ipairs(prefixes) do
        for index = 1, 12 do
            local button = getglobal(prefix .. index)
            if button then
                local item = actionButtons[button]
                if bartender and (not item or not item.provider) then
                    attach(button, "bartender")
                else
                    attach(button)
                end
            end
        end
    end

    local bars = pfUI and pfUI.bars
    if bars then
        for bar = 1, 10 do
            if bars[bar] then
                for index = 1, 12 do
                    local button = bars[bar][index]
                    if button then attach(button, "pfui") end
                end
            end
        end
        if hookedPfBars ~= bars and type(bars.ButtonFullUpdate) == "function" then
            local nativeUpdate = bars.ButtonFullUpdate
            pfUpdate = nativeUpdate
            hookedPfBars = bars
            bars.ButtonFullUpdate = function(button)
                nativeUpdate(button)
                if button and button.bar and button.bar >= 1 and button.bar <= 10 then
                    refreshButton(attach(button, "pfui"), true)
                end
            end
        end
    end

    if DAB_Settings then
        for index = 1, 120 do
            local button = getglobal("DAB_ActionButton_" .. index)
            if button and type(button.GetActionID) == "function" then
                attach(button, "dab", button.GetActionID, dabCanMove)
            end
        end
        if not hookedDabPage and type(DAB_Bar_SetPage) == "function" then
            local nativeSetPage = DAB_Bar_SetPage
            hookedDabPage = true
            DAB_Bar_SetPage = function(bar, page, override)
                nativeSetPage(bar, page, override)
                refresh()
            end
        end
        if not hookedDabAction and type(DAB_ActionButton_SetAction) == "function" then
            local nativeSetAction = DAB_ActionButton_SetAction
            hookedDabAction = true
            DAB_ActionButton_SetAction = function(id, slot)
                nativeSetAction(id, slot)
                local item = actionButtons[getglobal("DAB_ActionButton_" .. id)]
                if item then refreshButton(item) end
            end
        end
    end
end

local function resolveAttribute(button)
    if button:GetAttribute("type") == "action" then return button:GetAttribute("action") end
end

local function resolveTypedAction(button)
    local kind, slot = button:GetAction()
    if kind == "action" then return slot end
end

local function discoverButton(button)
    local item = actionButtons[button] or overlayTargets[button]
    if item then return item end
    if not button or type(button.GetObjectType) ~= "function" then return nil end
    local kind = button:GetObjectType()
    if kind ~= "Button" and kind ~= "CheckButton" then return nil end
    local resolve
    if type(button.GetAttribute) == "function" then
        local ok, slot = pcall(resolveAttribute, button)
        if ok and validSlot(slot) then resolve = resolveAttribute end
    end
    if not resolve and button:GetScript("OnReceiveDrag") then
        resolve = button.GetActionSlot or button.GetActionID
        if not resolve and type(button.GetAction) == "function" then resolve = resolveTypedAction end
    end
    if type(resolve) ~= "function" then return nil end
    local ok, value = pcall(resolve, button)
    if ok and validSlot(value) then return attach(button, "generic", resolve) end
end

local function discoverVisibleButtons()
    if type(EnumerateFrames) ~= "function" then return end
    local button = EnumerateFrames()
    while button do
        if button:IsVisible() then discoverButton(button) end
        button = EnumerateFrames(button)
    end
end

-- Compatible addons can supply the effective action-slot resolver explicitly.
function RML.RegisterActionButton(button, resolve, move)
    if not button or type(button.CreateTexture) ~= "function" or type(resolve) ~= "function" then return end
    local item = attach(button, "generic", resolve, move)
    refreshButton(item)
    return true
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
    discoverKnown()
    discoverVisibleButtons()
    GameTooltip:Hide()
    dragName, dragSource, dragSlot = name, source, originSlot
    texture:SetTexture(entry.icon)
    followCursor()
    dragIcon:Show()
    for _, item in ipairs(buttons) do
        local button = item.button
        if item.provider == "bongos" or item.provider == "bartender" then
            local slot = getSlot(item)
            if slot and not button:IsShown() and button:GetParent():IsVisible() and not HasAction(slot) then
                revealed[button] = item
                button:Show()
            end
        end
    end
end

function RML.CancelActionDrag()
    dragName, dragSource, dragSlot = nil, nil, nil
    dragIcon:Hide()
    for button, item in pairs(revealed) do
        if item.provider == "bongos" then
            bongosUpdate(button)
        else
            local slot = getSlot(item)
            if slot and not HasAction(slot) then button:Hide() end
        end
        refreshButton(item, true)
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
    local item = discoverButton(target)
    local parent = target
    for _ = 1, 4 do
        if item or not parent or parent == UIParent or parent == WorldFrame then break end
        parent = parent:GetParent()
        item = discoverButton(parent)
    end
    local x, y = GetCursorPosition()

    -- The client may leave mouse focus on the source until the drag handler returns.
    if target == source or (not item and (not target or target == WorldFrame)) then
        item = nil
        if not ReadableMacroLibraryFrame or not cursorOver(ReadableMacroLibraryFrame, x, y) then
            for _, candidate in ipairs(buttons) do
                if isDropVisible(candidate) and cursorOver(candidate.button, x, y)
                    and (not item or candidate.button:GetFrameLevel() > item.button:GetFrameLevel()) then
                    item = candidate
                end
            end
        end
    end

    local slot = item and isDropVisible(item) and getSlot(item)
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

-- Update after other addons have finished changing pages or hiding their empty slots.
refreshFrame = CreateFrame("Frame")
refreshFrame:Hide()
refreshFrame:SetScript("OnUpdate", function()
    refreshFrame:Hide()
    if rediscover then
        rediscover = nil
        discoverKnown()
        if RMLActionSlots and next(RMLActionSlots) then discoverVisibleButtons() end
    end
    refresh()
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
events:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
events:RegisterEvent("UPDATE_BONUS_ACTIONBAR")
events:RegisterEvent("ACTIONBAR_HIDEGRID")
events:RegisterEvent("ACTIONBAR_SHOWGRID")
events:SetScript("OnEvent", function()
    if event == "ADDON_LOADED" then
        if not loggedIn then return end
        rediscover = true
    elseif event == "PLAYER_LOGIN" then
        loggedIn = true
        if type(RMLActionSlots) ~= "table" then RMLActionSlots = {} end
        discoverKnown()

        local nativeGetTexture = GetActionTexture
        GetActionTexture = function(slot)
            local entry = binding(slot)
            if entry then return entry.icon end
            return nativeGetTexture(slot)
        end

        -- Range addons use the action text to distinguish macros from spells.
        local nativeGetText = GetActionText
        if type(nativeGetText) == "function" then
            GetActionText = function(slot)
                local entry, name = binding(slot)
                if entry then return name end
                return nativeGetText(slot)
            end
        end

        local nativeIsUsable = IsUsableAction
        if type(nativeIsUsable) == "function" then
            IsUsableAction = function(slot)
                if binding(slot) then return 1 end
                return nativeIsUsable(slot)
            end
        end

        if type(ActionButton_Update) == "function" then
            stockUpdate = ActionButton_Update
            ActionButton_Update = function()
                local item = actionButtons[this]
                stockUpdate()
                if item and (not item.provider or item.provider == "bartender") then
                    refreshButton(item, true)
                end
            end
        end

        local nativeUseAction = UseAction
        UseAction = function(slot, checkCursor, onSelf)
            if RMLActionSlots[slot] and not isActive(SpellIsTargeting()) and not cursorHasAction() then
                local entry, name = binding(slot)
                if entry then return runBoundMacro(name) end
            end
            return nativeUseAction(slot, checkCursor, onSelf)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        discoverKnown()
        if RMLActionSlots and next(RMLActionSlots) then discoverVisibleButtons() end
    elseif event == "ACTIONBAR_SLOT_CHANGED" and RMLActionSlots then
        local slot = tonumber(arg1)
        if slot and RMLActionSlots[slot] and HasAction(slot) then RMLActionSlots[slot] = nil end
    end
    refreshFrame:Show()
end)
