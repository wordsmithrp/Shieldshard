-- Shieldshard: deeds the shard notices on its own, with no officer needed.
--   War        yielding (spared, or struck: a case for the Inquisitor), holding a shrine, winning while
--              outnumbered, keeping the road
--   Service    healing or blessing travellers outside the Order, equipping a Wayfarer
--   Devotion   tithing to the Almoner, keeping the hours of prayer
--   Fellowship crediting attendance at musters and feasts (the caller's shard), and at the moot (a
--              roll call; see Presiding.lua)
-- Every source sits under its weekly cap in Rules.lua.
local ADDON, ns = ...

local Deeds = {}
ns.Deeds = Deeds

local R = ns.Rules

local function ready() return ns.Data.Ready() end

----------------------------------------------------------------------
-- Yielding (Rule, Section VI: "Spare any foe who yields.")
----------------------------------------------------------------------
Deeds.yielded = {} -- name -> { t, zone }

function Deeds.OnEmote(text, sender)
  if type(text) ~= "string" or ns.IsSecret(text) or type(sender) ~= "string" or ns.IsSecret(sender) then return end
  local who = ns.Name(sender)
  local me = ns.PlayerName()
  if ns.SameName(who, me) then return end
  local t = text:lower()
  -- a foe who salutes: kept if they let me live (Honor.lua)
  if t:find("you", 1, true) and (t:find("salute", 1, true) or t:find("bows", 1, true)) then
    local f = ns.War.Foe(who)
    if f and f.hostile then ns.Fire("FOE_SALUTES", f.name) end
    return
  end
  if not t:find("before you", 1, true) then return end
  if not (t:find("kneel", 1, true) or t:find("surrender", 1, true)) then return end
  local foe = ns.War.Foe(who)
  if not foe or not foe.hostile then return end
  Deeds.yielded[foe.name] = { t = ns.Now(), zone = ns.War.Zone() }
  ns.Announce(foe.name .. " yields before you. The code says: spare them.", 0.95, 0.85, 0.5, "chime")
end

-- A kill of mine: a foe who yielded was struck.
local function struckYielded(name, mine)
  local y = Deeds.yielded[name]
  if not y or ns.Now() - y.t > R.YIELD_SECONDS or not mine then return end
  Deeds.yielded[name] = nil
  local me, t = ns.PlayerName(), ns.Now()
  local key = ns.NameKey(me) .. "#" .. ns.NewId()
  ns.Data.Put("vows", key, { owner = me, vow = "code", days = 0, from = t, till = t, state = "held", at = t, implicit = true })
  ns.Vows.Breach(key, "You slew " .. name .. " after they yielded before you" .. (y.zone ~= "" and (" in " .. y.zone) or "") .. ".", true)
end

function Deeds.TickYield()
  local t = ns.Now()
  for name, y in pairs(Deeds.yielded) do
    if t - y.t >= R.YIELD_SECONDS then
      Deeds.yielded[name] = nil
      -- spared once per foe per day
      ns.char.spared = ns.char.spared or {}
      local k = ns.NameKey(name)
      if not ns.char.spared[k] or t - ns.char.spared[k] > 86400 then
        ns.char.spared[k] = t
        ns.Grace.Earn("yielded", k, name)
        ns.Data.Put("regard", ns.NewId(), { who = ns.PlayerName(), foe = name, kind = "spared", at = t })
        ns.Print("You spared " .. name .. ", who yielded. Mercy is the knight's mark.")
        ns.Data.Chronicle("mercy", ns.PlayerName() .. " spared " .. name .. ", who yielded" .. (y.zone ~= "" and (" in " .. y.zone) or "") .. ".")
      end
    end
  end
end

----------------------------------------------------------------------
-- Holding a shrine, outnumbered, keeping the road
----------------------------------------------------------------------
-- Horde players seen alive in the last few seconds vs. brothers and sisters with me.
function Deeds.Odds()
  local t, foes = ns.Now(), 0
  for _, f in pairs(ns.War.foes) do
    if f.hostile and t - (f.seen or 0) <= 8 and not f.dead then foes = foes + 1 end
  end
  return foes, #ns.Witness.Nearby() + 1
end

function Deeds.OnKill(name, honorable, mine, foe)
  if not ready() then return end
  if mine or honorable then struckYielded(name, mine) end
  if honorable then Deeds.OnHonor() end
end

-- What an honorable kill earns whoever it was.
function Deeds.OnHonor()
  if not ready() then return end
  local zone = GetZoneText and GetZoneText() or ""
  -- a shrine held
  local here = ns.Shrines.Here()
  if here then
    local st = ns.Shrines.State(here)
    if st.active and not st.desecrated then
      ns.Grace.Earn("shrineheld", here, st.def.name)
      ns.Print("You held " .. st.def.name .. " against the Horde.")
    end
  end
  -- outnumbered
  local foes, friends = Deeds.Odds()
  if foes > friends then
    ns.Grace.Earn("outnumbered", nil, foes .. " against " .. friends .. " in " .. zone)
    ns.Print("Outnumbered " .. foes .. " to " .. friends .. ", and still you prevail.")
  end
  -- the road
  if R.ROAD_ZONES[zone] then ns.Grace.Earn("road", zone, zone) end
end

----------------------------------------------------------------------
-- Healing and blessing travellers outside the Order
----------------------------------------------------------------------
local function helpful(spellID)
  if C_Spell and C_Spell.IsSpellHelpful then
    local ok, h = pcall(C_Spell.IsSpellHelpful, spellID)
    if ok and h ~= nil and not ns.IsSecret(h) and h == false then return false end
  end
  local name
  if C_Spell and C_Spell.GetSpellName then name = C_Spell.GetSpellName(spellID)
  elseif GetSpellInfo then name = GetSpellInfo(spellID) end
  if type(name) ~= "string" or ns.IsSecret(name) then return false end
  for _, p in ipairs(R.HELP_SPELLS) do
    if name == p or name:find(p, 1, true) == 1 then return true end
  end
  return false
end

local pendingHelp = {}
function Deeds.OnSpellSent(unit, target, castGUID, spellID)
  if unit ~= "player" or type(target) ~= "string" or ns.IsSecret(target) or target == "" then return end
  if ns.IsGuildmate(target) or ns.SameName(target, ns.PlayerName()) then return end
  if R.RES_SPELL_IDS[spellID] or not helpful(spellID) then return end
  local f = ns.War.Foe(ns.Name(target))
  if not f or f.hostile ~= false then return end -- only Alliance players the shard has seen
  pendingHelp[castGUID or "?"] = f.name
end

function Deeds.OnSpellDone(unit, castGUID)
  if unit ~= "player" then return end
  local who = pendingHelp[castGUID or "?"]
  pendingHelp[castGUID or "?"] = nil
  if not who or not ready() then return end
  ns.char.helped = ns.char.helped or {}
  local k, t = ns.NameKey(who), ns.Now()
  if ns.char.helped[k] and t - ns.char.helped[k] < 3600 then return end -- once an hour per traveller
  ns.char.helped[k] = t
  ns.Grace.Earn("healed", k, who)
end

----------------------------------------------------------------------
-- Equipping a Wayfarer (a gift by trade: I give, they give nothing back)
----------------------------------------------------------------------
local trade -- { partner, giving, getting }

local function tradeState()
  if not trade then return end
  local giving, getting = false, false
  for i = 1, 6 do
    if GetTradePlayerItemInfo and GetTradePlayerItemInfo(i) then giving = true end
    if GetTradeTargetItemInfo and GetTradeTargetItemInfo(i) then getting = true end
  end
  if GetPlayerTradeMoney and (tonumber(GetPlayerTradeMoney()) or 0) > 0 then giving = true end
  if GetTargetTradeMoney and (tonumber(GetTargetTradeMoney()) or 0) > 0 then getting = true end
  trade.giving, trade.getting = giving, getting
end

function Deeds.OnTradeShow()
  local partner = UnitExists("NPC") and ns.UnitFullName("NPC")
  trade = partner and { partner = partner } or nil
end

function Deeds.OnTradeComplete()
  local tr = trade
  trade = nil
  if not tr or not tr.giving or tr.getting or not ready() then return end
  if not ns.IsGuildmate(tr.partner) then return end
  local rk = ns.RankKey(tr.partner)
  if rk ~= "pilgrim" and rk ~= "companion" then return end
  if ns.RankStep(tr.partner) >= ns.RankStep(ns.PlayerName()) then return end
  ns.Grace.Earn("equipped", ns.NameKey(tr.partner), tr.partner)
  ns.Print("You equipped " .. ns.Name(tr.partner) .. " for the road.")
end

----------------------------------------------------------------------
-- Tithing: gold mailed to the Almoner
----------------------------------------------------------------------
local outgoing -- { to, money }
function Deeds.OnSendMail(recipient)
  local money = GetSendMailMoney and tonumber(GetSendMailMoney()) or 0
  outgoing = { to = recipient, money = money }
end

function Deeds.OnMailSent()
  local m = outgoing
  outgoing = nil
  if not m or (m.money or 0) <= 0 or not ready() then return end
  local almoner = ns.Treasury.Almoner()
  if not almoner or not ns.SameName(m.to, almoner) or ns.SameName(almoner, ns.PlayerName()) then return end
  local toward = ns.Treasury.PayTithe(m.money) and ns.Treasury.Coffer()
  ns.Grace.Earn("tithed", nil, ns.FormatMoney and ns.FormatMoney(m.money) or tostring(m.money))
  ns.Print("Your tithe is on its way to " .. ns.Short(almoner) .. (toward and (", toward " .. toward.d.name) or "") .. ".")
end

----------------------------------------------------------------------
-- The hours of prayer: the Oath, spoken to its end during Vespers or Compline, wherever one stands
----------------------------------------------------------------------
function Deeds.CurrentHour()
  local h = GetGameTime and GetGameTime() or tonumber(date("%H"))
  for _, x in ipairs(R.HOURS) do
    if h == x.hour then return x end
  end
  return nil
end

-- The hours are kept by finishing the Oath anywhere at all, once an hour of prayer (Rites.lua).
-- Each bell has a number, two to a day by the server's clock, so the shard knows when one was missed.
local function serverDay(hourNow)
  local t = ns.Now()
  local off = ((hourNow - math.floor(t / 3600) % 24 + 36) % 24 - 12) * 3600
  return math.floor((t + off) / 86400)
end
function Deeds.Bell(hour)
  local place = 1
  for i, x in ipairs(R.HOURS) do if x.name == hour.name then place = i end end
  return serverDay(hour.hour) * #R.HOURS + place
end
-- The last bell that has rung and passed.
function Deeds.LastBell()
  local h = GetGameTime and GetGameTime() or tonumber(date("%H"))
  local n = 0
  for i, x in ipairs(R.HOURS) do if h > x.hour then n = i end end
  return serverDay(h) * #R.HOURS + n
end

function Deeds.KeepHour(hour)
  if not ready() then return end
  ns.char.prayed = ns.char.prayed or {}
  local k = date("%Y-%m-%d") .. hour.name
  if ns.char.prayed[k] then return end
  ns.char.prayed[k] = true
  ns.Fire("HOUR_KEPT", Deeds.Bell(hour), hour)
  ns.Grace.Earn("prayed", k, hour.name)
  ns.Announce("You keep " .. hour.name .. ". The Light hears.", 1, 0.9, 0.6, "holy")
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
ns.RegisterEvent("CHAT_MSG_TEXT_EMOTE", function(text, sender) ns.Try("Deeds.OnEmote", Deeds.OnEmote, text, sender) end)
ns.On("KILL", function(...) ns.Try("Deeds.OnKill", Deeds.OnKill, ...) end)
ns.On("UNNAMED_KILL", function() ns.Try("Deeds.OnHonor", Deeds.OnHonor) end)
ns.RegisterEvent("UNIT_SPELLCAST_SENT", function(...) ns.Try("Deeds.OnSpellSent", Deeds.OnSpellSent, ...) end)
ns.RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(...) ns.Try("Deeds.OnSpellDone", Deeds.OnSpellDone, ...) end)
ns.RegisterEvent("TRADE_SHOW", function() ns.Try("Deeds.OnTradeShow", Deeds.OnTradeShow) end)
for _, e in ipairs({ "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED", "TRADE_MONEY_CHANGED", "TRADE_ACCEPT_UPDATE" }) do
  ns.RegisterEvent(e, function() ns.Try("Deeds.tradeState", tradeState) end)
end
ns.RegisterEvent("UI_INFO_MESSAGE", function(_, msg)
  if type(msg) == "string" and not ns.IsSecret(msg) and msg == (ERR_TRADE_COMPLETE or "Trade complete.") then ns.Try("Deeds.OnTradeComplete", Deeds.OnTradeComplete) end
end)
ns.RegisterEvent("TRADE_CLOSED", function()
  -- the "Trade complete." message comes before TRADE_CLOSED; a trade closed without it was cancelled
  if C_Timer then C_Timer.After(1, function() trade = nil end) end
end)
ns.RegisterEvent("MAIL_SEND_SUCCESS", function() ns.Try("Deeds.OnMailSent", Deeds.OnMailSent) end)
ns.RegisterEvent("PLAYER_LOGIN", function()
  if hooksecurefunc and SendMail then hooksecurefunc("SendMail", function(to) ns.Try("Deeds.OnSendMail", Deeds.OnSendMail, to) end) end
end)
ns.On("DATA_READY", function()
  if C_Timer then C_Timer.NewTicker(10, function() ns.Try("Deeds.TickYield", Deeds.TickYield) end) end
end)

----------------------------------------------------------------------
-- Attendance, credited by the caller's shard: everyone grouped with the caller or in the caller's zone
-- (the guild roster tells every shard where each member is), R.AUTO_CREDIT_MINUTES after the call.
----------------------------------------------------------------------
function Deeds.AutoCredit()
  if not ready() then return end
  local me = ns.PlayerName()
  local t = ns.Now()
  local myZone = GetRealZoneText and GetRealZoneText() or (GetZoneText and GetZoneText()) or ""
  for _, c in ipairs(ns.Herald.Calls(1)) do
    local d = c.d
    local def = R.CALL[d.kind]
    if def and def.grace and not d.credited and ns.SameName(d.by, me) and ns.Herald.MayCredit(me, d)
      and t - (d.at or 0) >= R.AUTO_CREDIT_MINUTES * 60
      and t - (d.at or 0) < R.AUTO_CREDIT_MINUTES * 60 + 3600 then
      local set = { [me] = true }
      for _, w in ipairs(ns.Witness.Nearby()) do set[w.name] = true end
      for _, n in ipairs(ns.rosterList) do
        local info = ns.roster[n]
        if info.online and info.zone and info.zone ~= "" and info.zone == myZone then
          set[n] = true
        end
      end
      local ok, n = ns.Herald.Credit(c.key, set)
      if ok then ns.Print(def.name .. ": credited " .. n .. " who came (everyone with you or in " .. myZone .. ").") end
    end
  end
end

ns.On("DATA_READY", function()
  if C_Timer then C_Timer.NewTicker(60, function() ns.Try("Deeds.AutoCredit", Deeds.AutoCredit) end) end
end)
