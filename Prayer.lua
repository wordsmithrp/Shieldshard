-- Shieldshard: the prayer window. At Vespers and Compline the bells ring and the Oath is shown.
-- The first click kneels; each click after speaks the next line in /say. The game lets an addon /say
-- out in the world only on the player's own click, so every line is one click: a ceremonial pace,
-- and well under the chat limits when many pray together.
-- Under the Vow of Silence the lines become emotes ("Gorm silently prays: ..."), so prayer never
-- breaks the vow.
local ADDON, ns = ...
local R = ns.Rules

local Prayer = {}
ns.Prayer = Prayer

local win
local state = { lines = nil, i = 0, title = nil, hiddenForCombat = false }

local function silent()
  return ns.Vows and ns.Vows.Active and ns.Vows.Active("silence") and true or false
end

-- What the button says for the next click.
function Prayer.NextLabel()
  local n = #(state.lines or {})
  if state.i == 0 then return "Kneel and begin" end
  if state.i >= n then return "May it be so" end
  return "Speak the next line (" .. (state.i + 1) .. " of " .. n .. ")"
end

local function refresh()
  if not win then return end
  local n = #(state.lines or {})
  local out = {}
  for i, l in ipairs(state.lines or {}) do
    if i <= state.i then out[#out + 1] = "|cff8a8a8a" .. l .. "|r"
    elseif i == state.i + 1 and state.i > 0 then out[#out + 1] = "|cffffffff> " .. l .. "|r"
    else out[#out + 1] = "|cffd8d0b8" .. l .. "|r" end
  end
  win.title:SetText(state.title or "The Oath")
  win.note:SetText(state.note or "")
  win.body:SetText(table.concat(out, "\n"))
  win.silent:SetText(silent() and "|cff8a8a8aYou hold the Vow of Silence: you will pray silently, as emotes.|r" or "")
  win.speak:SetText(Prayer.NextLabel())
  local h = 120 + (win.note:GetStringHeight() or 0) + (win.body:GetStringHeight() or 0)
  win:SetHeight(math.max(240, h))
  win.speak:SetEnabled(n > 0)
end

-- Say one line: /say, or an emote under the Vow of Silence. Must run inside a click.
local function speak(line)
  if not SendChatMessage then return end
  if silent() then
    pcall(SendChatMessage, "silently prays: \"" .. line .. "\"", "EMOTE")
  else
    pcall(SendChatMessage, line, "SAY")
  end
end

-- One click: kneel, then each line, then "May it be so" and close.
function Prayer.Step()
  local n = #(state.lines or {})
  if n == 0 then return end
  if InCombatLockdown and InCombatLockdown() then return end
  if state.i == 0 then
    if DoEmote then pcall(DoEmote, "KNEEL") end
    state.i = 1
    speak(state.lines[1])
  elseif state.i < n then
    state.i = state.i + 1
    speak(state.lines[state.i])
  else
    if silent() then pcall(SendChatMessage, "whispers silently: \"May it be so.\"", "EMOTE")
    else pcall(SendChatMessage, "May it be so.", "SAY") end
    ns.Fire("PRAYED", state.title)
    Prayer.Close()
    return
  end
  refresh()
end

local function build()
  local f = CreateFrame("Frame", "ShieldshardPrayer", UIParent, "BackdropTemplate")
  ns.UI.Backdrop(f)
  f:SetSize(520, 300)
  f:SetPoint("TOP", 0, -140)
  f:SetFrameStrata("DIALOG")
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f.title = f:CreateFontString(nil, "OVERLAY")
  ns.UI.Title(f.title, 19)
  f.title:SetPoint("TOP", 0, -18)
  f.note = ns.UI.Label(f, "", "GameFontNormalSmall", 476)
  f.note:SetPoint("TOPLEFT", 22, -46)
  f.body = ns.UI.Label(f, "", "GameFontHighlight", 476)
  f.body:SetPoint("TOPLEFT", f.note, "BOTTOMLEFT", 0, -10)
  f.body:SetSpacing(4)
  f.silent = ns.UI.Label(f, "", "GameFontDisableSmall", 476)
  f.silent:SetPoint("BOTTOMLEFT", 22, 50)
  f.speak = ns.UI.Button(f, "", 260, 26, function() Prayer.Step() end)
  f.speak:SetPoint("BOTTOMLEFT", 20, 18)
  f.later = ns.UI.Button(f, "Not now", 110, 26, function() Prayer.Close() end)
  f.later:SetPoint("BOTTOMRIGHT", -20, 18)
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)
  close:SetScript("OnClick", function() Prayer.Close() end)
  tinsert(UISpecialFrames, "ShieldshardPrayer")
  return f
end

-- Open the window on the Oath. `title` and `note` say why (the hour, or the Oath before a presider).
function Prayer.Open(title, note)
  win = win or build()
  state.lines = R.OATH
  state.i = 0
  state.title = title or "The Oath"
  state.note = note or "Kneel, and speak the Oath one line at a time."
  state.hiddenForCombat = false
  refresh()
  if InCombatLockdown and InCombatLockdown() then state.hiddenForCombat = true; return end
  win:Show()
end

function Prayer.Close()
  state.lines, state.i, state.hiddenForCombat = nil, 0, false
  if win then win:Hide() end
end

function Prayer.IsOpen() return state.lines ~= nil end

-- The bells: at the start of each hour of prayer (or on login during one), once a day per hour.
function Prayer.Tick()
  if not (ns.settings and ns.settings.prayerPrompt) or not ns.char then return end
  local hour = ns.Deeds and ns.Deeds.CurrentHour()
  if not hour then return end
  ns.char.prayerPrompted = ns.char.prayerPrompted or {}
  local k = date("%Y-%m-%d") .. hour.name
  if ns.char.prayerPrompted[k] then return end
  ns.char.prayerPrompted[k] = true
  -- forget prompts older than a week
  local cutoff = date("%Y-%m-%d", ns.Now() - 7 * 86400)
  for key in pairs(ns.char.prayerPrompted) do
    if key:sub(1, 10) < cutoff then ns.char.prayerPrompted[key] = nil end
  end
  ns.Sound("bell")
  if C_Timer then C_Timer.After(3, function() ns.Sound("bell") end) end
  Prayer.Open(hour.name, "The bells ring for " .. hour.name .. ". Kneel where you stand and speak the Oath. "
    .. "At a wayshrine or a holy place, it keeps the hours of prayer.")
end

-- A fight puts the window away; it comes back when the fight ends.
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
  if win and win:IsShown() then state.hiddenForCombat = true; win:Hide() end
end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  if state.hiddenForCombat and state.lines then
    state.hiddenForCombat = false
    if win then refresh(); win:Show() end
  end
end)

ns.On("DATA_READY", function()
  if C_Timer then C_Timer.NewTicker(15, function() ns.Try("Prayer.Tick", Prayer.Tick) end) end
end)
