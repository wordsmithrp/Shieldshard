-- Shieldshard: minimap button (drag to move; click to open).
local ADDON, ns = ...

local M = {}
ns.Minimap = M
local button

-- On the rim of the minimap, whatever its size (Forever's is larger than Classic's) and shape.
local function place()
  local a = math.rad(ns.settings.minimapAngle or 200)
  local c, s = math.cos(a), math.sin(a)
  local w = (Minimap.GetWidth and Minimap:GetWidth()) or 140
  if not w or w < 50 then w = 140 end
  local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
  local x, y
  if shape == "SQUARE" then
    local m = math.max(math.abs(c), math.abs(s))
    x, y = c / m * (w / 2 + 4), s / m * (w / 2 + 4)
  else
    local r = w / 2 + 10
    x, y = c * r, s * r
  end
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function M.Update()
  if not button then return end
  button:SetShown(not ns.settings.minimapHidden)
  local me = ns.PlayerName()
  local dark = ns.Data.Ready() and ns.Vows.IsPenitent(me)
  button.icon:SetDesaturated(dark)
  button.icon:SetVertexColor(dark and 0.5 or 1, dark and 0.5 or 0.95, dark and 0.5 or 0.8)
end

local function build()
  if not Minimap then return end
  button = CreateFrame("Button", "ShieldshardMinimapButton", Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")
  local icon = button:CreateTexture(nil, "BACKGROUND")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER", 0, 1)
  icon:SetTexture("Interface\\Icons\\INV_Shield_06")
  button.icon = icon
  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  button:SetScript("OnClick", function() if ns.UI then ns.UI.Toggle() end end)
  button:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local s = Minimap:GetEffectiveScale()
      ns.settings.minimapAngle = math.deg(math.atan2(cy / s - my, cx / s - mx))
      place()
    end)
  end)
  button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Shieldshard")
    if ns.Data.Ready() then
      local me = ns.PlayerName()
      GameTooltip:AddLine(ns.Grace.STANDING_TEXT[ns.Grace.Standing(me)])
      GameTooltip:AddLine(ns.Vows.HeldCount(me) .. " vow(s) held", 1, 1, 1)
      local open = #ns.War.OpenDebts()
      if open > 0 then GameTooltip:AddLine(open .. " open Blood Debt(s)", 1, 0.45, 0.3) end
    end
    GameTooltip:AddLine("Click to open. Drag to move.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  place()
  M.Update()
  -- the minimap may still be sizing itself at login
  if C_Timer then C_Timer.After(2, place) end
  if Minimap.HookScript then Minimap:HookScript("OnSizeChanged", place) end
end

ns.RegisterEvent("PLAYER_LOGIN", function() ns.Try("Minimap.build", build) end)
ns.On("DATA_CHANGED", function() ns.Try("M.Update", M.Update) end)
ns.On("DATA_READY", function() ns.Try("M.Update", M.Update) end)
