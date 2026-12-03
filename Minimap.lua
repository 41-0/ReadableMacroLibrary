local RML = ReadableMacroLibrary
local button = CreateFrame("Button", "RMLMinimapButton", Minimap)
local radius = 78
local defaultAngle = 220
button:SetWidth(32)
button:SetHeight(32)
button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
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

local function place()
    local angle = math.rad(tonumber(RMLMinimapAngle) or defaultAngle)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER",
        radius * math.cos(angle), radius * math.sin(angle))
end

local function followCursor()
    local centerX, centerY = Minimap:GetCenter()
    if not centerX then return end
    local scale = Minimap:GetEffectiveScale()
    local cursorX, cursorY = GetCursorPosition()
    local x, y = cursorX / scale - centerX, cursorY / scale - centerY
    local distance = math.sqrt(x * x + y * y)
    if distance < 1 then return end
    local angle = math.deg(math.acos(x / distance))
    RMLMinimapAngle = y < 0 and -angle or angle
    place()
end

button:SetScript("OnClick", RML.Toggle)
button:SetScript("OnDragStart", function()
    GameTooltip:Hide()
    button:SetScript("OnUpdate", followCursor)
end)
button:SetScript("OnDragStop", function()
    button:SetScript("OnUpdate", nil)
    followCursor()
end)
button:SetScript("OnHide", function() button:SetScript("OnUpdate", nil) end)
button:SetScript("OnEnter", function()
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:SetText("Readable Macro Library")
    GameTooltip:AddLine("Left-click to open. Drag to move.", 1, 1, 1)
    GameTooltip:Show()
end)
button:SetScript("OnLeave", function() GameTooltip:Hide() end)
button:RegisterEvent("PLAYER_LOGIN")
button:SetScript("OnEvent", place)
place()
