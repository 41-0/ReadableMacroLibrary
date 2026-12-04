local RML = ReadableMacroLibrary
local button = CreateFrame("Button", "RMLMinimapButton", UIParent)
button:SetWidth(32)
button:SetHeight(32)
button:SetFrameStrata("MEDIUM")
button:SetMovable(true)
button:SetClampedToScreen(true)
button:EnableMouse(true)
button:RegisterForClicks("LeftButtonUp")
button:RegisterForDrag("LeftButton")
button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

local icon = button:CreateTexture(nil, "ARTWORK")
icon:SetWidth(19)
icon:SetHeight(19)
icon:SetPoint("CENTER", button, "CENTER", 0, 0)
icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")

local border = button:CreateTexture(nil, "OVERLAY")
border:SetWidth(53)
border:SetHeight(53)
border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

local function isBagged()
    for _, name in ipairs(MBB_Buttons or {}) do
        if name == "RMLMinimapButton" then return true end
    end
    return false
end

local registeredInclude
local function registerWithButtonBag()
    if type(MBB_Include) ~= "table" or registeredInclude == MBB_Include then return end
    registeredInclude = MBB_Include
    local included = false
    for _, name in ipairs(MBB_Include) do
        if name == "RMLMinimapButton" then included = true; break end
    end
    if not included then table.insert(MBB_Include, "RMLMinimapButton") end

    if type(MBB_CallBack) == "table" and not MBB_CallBack.RMLMinimapButton then
        MBB_CallBack.RMLMinimapButton = function()
            -- Preserve MBB's Ctrl-right-click and keep left clicks on release for dragging.
            button:RegisterForClicks("LeftButtonUp", "RightButtonDown")
        end
    end
end

local function relativeScale()
    return button:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

local function place()
    if isBagged() then return end
    button:SetParent(UIParent)
    button:SetScale(1)
    button:SetUserPlaced(false)
    button:ClearAllPoints()
    local position = RMLMinimapPosition
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number" then
        local x, y = position.x, position.y
        if position.space == "screenFraction" then
            x = x * UIParent:GetWidth()
            y = y * UIParent:GetHeight()
        end
        button:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    else
        button:SetPoint("TOP", Minimap, "BOTTOM", 0, -8)
    end
end

local restoreAt, offsetX, offsetY, suppressClick
local restoreFrame = CreateFrame("Frame", nil, UIParent)
restoreFrame:Hide()
restoreFrame:SetScript("OnUpdate", function()
    if GetTime() < restoreAt then return end
    restoreFrame:Hide()
    if not offsetX then place() end
end)

local function followCursor()
    if isBagged() then return end
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if width <= 0 or height <= 0 then return end
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    RMLMinimapPosition = {
        space = "screenFraction",
        x = (x / scale + offsetX - (UIParent:GetLeft() or 0)) / width,
        y = (y / scale + offsetY - (UIParent:GetBottom() or 0)) / height
    }
    place()
end

local function stopDrag()
    if not offsetX then return end
    followCursor()
    offsetX, offsetY = nil, nil
    button:SetScript("OnUpdate", nil)
end

button:SetScript("OnMouseDown", function() suppressClick = nil end)
button:SetScript("OnClick", function()
    if suppressClick then
        suppressClick = nil
        return
    end
    if not arg1 or arg1 == "LeftButton" then RML.Toggle() end
end)
button:SetScript("OnDragStart", function()
    if isBagged() then return end
    local centerX, centerY = button:GetCenter()
    if not centerX or not centerY then return end
    local x, y = GetCursorPosition()
    local scale, ratio = UIParent:GetEffectiveScale(), relativeScale()
    offsetX, offsetY = centerX * ratio - x / scale, centerY * ratio - y / scale
    suppressClick = true
    restoreFrame:Hide()
    GameTooltip:Hide()
    button:SetScript("OnUpdate", followCursor)
end)
button:SetScript("OnDragStop", stopDrag)
button:SetScript("OnHide", stopDrag)
button:SetScript("OnEnter", function()
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:SetText("Readable Macro Library")
    local help = isBagged() and "Left-click to open. Ctrl-right-click to unbag." or "Left-click to open. Drag to move."
    GameTooltip:AddLine(help, 1, 1, 1)
    GameTooltip:Show()
end)
button:SetScript("OnLeave", function() GameTooltip:Hide() end)
button:RegisterEvent("PLAYER_LOGIN")
button:RegisterEvent("ADDON_LOADED")
button:RegisterEvent("PLAYER_ENTERING_WORLD")
button:SetScript("OnEvent", function()
    registerWithButtonBag()
    if event == "PLAYER_LOGIN" then
        place()
    elseif event == "PLAYER_ENTERING_WORLD" then
        restoreAt = GetTime() + 2
        restoreFrame:Show()
    end
end)
registerWithButtonBag()
place()
