-- Shieldshard: vows, confession, penance and absolution (Rule, Section V).
--
-- A vow row (collection "vows", written only by its owner's shard):
--   { owner, vow, days, from, till, state, at, evidence, confessed, account, penanceDone, implicit }
--   state: "held" | "kept" | "broken" (the shard saw it, or it was confessed) | "doubt" (for the Inquisitor)
-- A ruling row (collection "rulings", same key, written by the Inquisitor or an officer):
--   { verdict = "broken" | "cleared", penance, by, at, light, absolved, absolvedAt }
local ADDON, ns = ...

local Vows = {}
ns.Vows = Vows

local R = ns.Rules

----------------------------------------------------------------------
-- Reading
----------------------------------------------------------------------
-- Every vow of a member, newest first: { key, d, ruling }.
function Vows.Of(name)
  local out = {}
  for _, row in ipairs(ns.Data.OfMember("vows", "owner", name)) do
    out[#out + 1] = { key = row[1], d = row[2], ruling = ns.Data.Get("rulings", row[1]) }
  end
  table.sort(out, function(a, b) return (a.d.from or 0) > (b.d.from or 0) end)
  return out
end

-- What a vow comes to after any ruling.
--   "held", "kept", "awaiting" (a doubt or a confession not yet ruled on), "penance" (broken,
--   penance not yet absolved), "absolved", "cleared"
function Vows.Status(v)
  local d, r = v.d, v.ruling
  if r and r.verdict == "cleared" then return "cleared" end
  if r and r.absolved then return "absolved" end
  if r and r.verdict == "broken" then return "penance" end
  if d.state == "broken" or d.state == "doubt" then return "awaiting" end
  if d.state == "kept" then return "kept" end
  return "held"
end

-- Vows that still matter: held, in question, or owing a penance. What is kept, absolved or cleared is history.
function Vows.Standing(name)
  local out = {}
  for _, v in ipairs(Vows.Of(name)) do
    local s = Vows.Status(v)
    if (s == "held" and not (v.d.implicit and ns.Now() >= (v.d.till or 0) + 86400)) or s == "awaiting" or s == "penance" then out[#out + 1] = v end
  end
  return out
end

-- A vow broken and not yet absolved darkens the shard. A doubt does not, until it is ruled broken;
-- a breach the shard saw itself does at once.
function Vows.Darkens(v)
  local s = Vows.Status(v)
  if s == "penance" then return true end
  return s == "awaiting" and v.d.state == "broken"
end

function Vows.IsPenitent(name)
  for _, v in ipairs(Vows.Of(name)) do if Vows.Darkens(v) then return true end end
  return false
end

function Vows.HeldCount(name)
  local n = 0
  for _, v in ipairs(Vows.Of(name)) do if Vows.Status(v) == "held" then n = n + 1 end end
  return n
end

-- My held vow of this kind that is in force right now, or nil.
function Vows.Active(vowKey)
  local me = ns.PlayerName()
  local t = ns.Now()
  for key, d in ns.Data.Each("vows") do
    if d.vow == vowKey and d.state == "held" and ns.SameName(d.owner, me) and (d.from or 0) <= t and t < (d.till or 0) then
      return key, d
    end
  end
  return nil
end

----------------------------------------------------------------------
-- Writing (my own vows)
----------------------------------------------------------------------
local function copy(d)
  local c = {}
  for k, v in pairs(d) do c[k] = v end
  return c
end

local function update(key, changes)
  local d = ns.Data.Get("vows", key)
  if not d then return false end
  local c = copy(d)
  for k, v in pairs(changes) do c[k] = v end
  if c.sealed then c.account = nil end
  return ns.Data.Put("vows", key, c)
end

function Vows.Take(vowKey, days)
  local def = R.VOW[vowKey]
  if not def then return false, "No such vow." end
  days = tonumber(days) or 7
  if Vows.Active(vowKey) then return false, "You already hold the Vow of " .. def.name .. "." end
  local me = ns.PlayerName()
  local t = ns.Now()
  local key = ns.NameKey(me) .. "#" .. ns.NewId()
  local ok = ns.Data.Put("vows", key, { owner = me, vow = vowKey, days = days, from = t, till = t + days * 86400, state = "held", at = t })
  if ok then
    ns.Data.Chronicle("vow", me .. " took the Vow of " .. def.name .. " for " .. days .. (days == 1 and " day." or " days."))
    Vows.ArmWatchers()
  end
  return ok
end

-- The shard saw a breach. `doubtful` sends it to the Inquisitor instead of darkening the shard.
function Vows.Breach(key, evidence, doubtful)
  local d = ns.Data.Get("vows", key)
  if not d or d.state ~= "held" then return false end
  local def = R.VOW[d.vow]
  update(key, { state = doubtful and "doubt" or "broken", at = ns.Now(), evidence = ns.Clean(evidence, 200) })
  if not doubtful then ns.Fire("DEED", "broke:" .. d.vow, key) end
  if doubtful then
    ns.Announce("Your Shieldshard flickers: the Vow of " .. def.name .. " is brought before the Inquisitor.", 1, 0.75, 0.3, "warn")
    ns.Print(evidence .. " Give your account in the Shieldshard (Service Record, Vows), or confess if you broke it.")
  else
    ns.Announce("Your Shieldshard goes dark. The Vow of " .. def.name .. " is broken.", 1, 0.3, 0.25, "dark")
    ns.Print(evidence .. " Confess it in the Shieldshard for the lighter penance.")
  end
  Vows.ArmWatchers()
  return true
end

-- Confess a vow you broke. Before the shard saw it, or while the case is in doubt, confession earns the
-- lighter penance (the Inquisitor sees that it was confessed).
function Vows.Confess(key, words)
  local d = ns.Data.Get("vows", key)
  if not d or not ns.SameName(d.owner, ns.PlayerName()) then return false end
  if d.state ~= "held" and d.state ~= "doubt" then return false end
  -- under the seal: the words go to the Confessor alone, and the record holds only that a confession was made
  words = ns.Clean(words or "", 200)
  local ok = update(key, { state = "broken", confessed = true, at = ns.Now(), sealed = words ~= "" or nil,
    evidence = d.evidence or "Confessed." })
  if ok and words ~= "" and ns.Seal then ns.Seal.Send(key, words) end
  if ok then ns.Fire("DEED", "broke:" .. d.vow, key) end
  Vows.ArmWatchers()
  return ok
end

-- Your account of a case the shard could not judge.
function Vows.GiveAccount(key, words)
  local d = ns.Data.Get("vows", key)
  if not d or d.state ~= "doubt" then return false end
  return update(key, { account = ns.Clean(words or "", 200) })
end

function Vows.MarkPenanceDone(key)
  return update(key, { penanceDone = true, penanceAt = ns.Now() })
end

-- Vows that have run their course are kept (my own only; each shard keeps its owner's).
function Vows.CheckKept()
  if not ns.Data.Ready() then return end
  local me, t = ns.PlayerName(), ns.Now()
  local kept = {}
  for key, d in ns.Data.Each("vows") do
    if d.state == "held" and ns.SameName(d.owner, me) and t >= (d.till or 0) then kept[#kept + 1] = { key, d } end
  end
  for _, k in ipairs(kept) do
    local key, d = k[1], k[2]
    update(key, { state = "kept", at = d.till })
    local def = R.VOW[d.vow]
    ns.Announce("The Vow of " .. def.name .. " is kept. Your Shieldshard glows warm.", 0.95, 0.85, 0.45, "holy")
    if not d.implicit then ns.Fire("DEED", "vowdays", key, nil, d.days or 0); ns.Fire("VOW_KEPT", d) end
    ns.Data.Chronicle("vow", me .. " kept the Vow of " .. def.name .. " for " .. (d.days or 0) .. " days.")
  end
  if #kept > 0 then Vows.ArmWatchers() end
end

----------------------------------------------------------------------
-- Judging (the Inquisitor and officers)
----------------------------------------------------------------------
function Vows.Rule(key, verdict, penance)
  local d = ns.Data.Get("vows", key)
  if not d then return false end
  if not (ns.ICanJudge() or (ns.IsConfessor(ns.PlayerName()) and d.confessed)) then return false end
  return ns.Data.Put("rulings", key, { verdict = verdict, penance = ns.Clean(penance or "", 200), by = ns.PlayerName(),
    at = ns.Now(), light = d.confessed and true or nil })
end

function Vows.Absolve(key)
  if not ns.ICanShrive() then return false end
  local r = ns.Data.Get("rulings", key)
  local d = ns.Data.Get("vows", key)
  if not d then return false end
  r = r and copy(r) or { verdict = "broken", by = ns.PlayerName(), at = ns.Now() }
  r.absolved, r.absolvedAt, r.absolvedBy = true, ns.Now(), ns.PlayerName()
  local ok = ns.Data.Put("rulings", key, r)
  if ok then ns.Sound("holy") end
  if ok then ns.Data.Chronicle("absolution", ns.Name(d.owner) .. " was absolved. The shard is rekindled, and the matter is closed.") end
  return ok
end

-- Cases waiting on a judge: doubts and broken vows not yet ruled, and penances marked done.
function Vows.Docket()
  local list = {}
  for key, d in ns.Data.Each("vows") do
    local v = { key = key, d = d, ruling = ns.Data.Get("rulings", key) }
    local s = Vows.Status(v)
    if s == "awaiting" or (s == "penance" and d.penanceDone) then list[#list + 1] = v end
  end
  table.sort(list, function(a, b) return (a.d.at or 0) < (b.d.at or 0) end)
  return list
end

function Vows.PrintMine()
  local list = Vows.Standing(ns.PlayerName())
  if #list == 0 then ns.Print("You hold no vows.") return end
  for _, v in ipairs(list) do
    local def = R.VOW[v.d.vow]
    local s = Vows.Status(v)
    ns.Print("Vow of " .. def.name .. ": " .. s .. (s == "held" and (" (" .. ns.Left(v.d.till) .. ")") or ""))
  end
end

----------------------------------------------------------------------
-- The shard bears witness. Watchers run only while a matching vow is held.
----------------------------------------------------------------------
local function myLevel() return UnitLevel and UnitLevel("player") or 1 end

-- The highest level that is grey to a player of level L (Classic rules).
function Vows.GreyAtOrBelow(L)
  if L <= 5 then return 0 end
  if L <= 39 then return L - math.floor(L / 10) - 5 end
  if L <= 59 then return L - math.floor(L / 5) - 1 end
  return L - 9
end

-- Mercy. Called by War when I slay a player. The shard cannot see who struck first (the combat log is
-- closed on Forever), so a grey kill is a doubt for the Inquisitor, unless the foe was seen with me or a
-- brother or sister as their target, which the Rule counts as taking up arms.
function Vows.OnSlewPlayer(name, foe)
  if not foe or not foe.hostile or type(foe.level) ~= "number" or foe.level < 1 then return end
  local L = myLevel()
  if foe.level > Vows.GreyAtOrBelow(L) then return end
  local key = Vows.Active("mercy")
  if not key then
    -- the Vow of Mercy binds every Sworn member whether or not they took it formally
    if ns.RankStep(ns.PlayerName()) < R.RANK_STEP.sworn then return end
    local me, t = ns.PlayerName(), ns.Now()
    key = ns.NameKey(me) .. "#" .. ns.NewId()
    ns.Data.Put("vows", key, { owner = me, vow = "mercy", days = 0, from = t, till = t, state = "held", at = t, implicit = true })
  end
  local struck = foe.struck and (ns.Now() - foe.struck) < 60
  if struck then
    ns.Print("You slew " .. name .. " (level " .. foe.level .. "), who had taken up arms against the Order. Mercy is kept.")
    -- the implicit Mercy row is only a vessel for a case: close it as kept
    local d = ns.Data.Get("vows", key)
    if d and d.implicit then update(key, { state = "kept", at = ns.Now() }) end
    return
  end
  Vows.Breach(key, "You slew " .. name .. " (level " .. foe.level .. ") at level " .. L .. " in " ..
    (GetZoneText and GetZoneText() or "the field") .. ". The shard could not see who struck first.", true)
end

local watchFrame = CreateFrame("Frame")
local tabardDeadline, fallen = nil, {}

local function drunkMessages()
  local t = {}
  for _, m in ipairs({ DRUNK_MESSAGE_SELF3 or "", DRUNK_MESSAGE_SELF4 or "", "You feel drunk.", "You feel completely smashed." }) do
    if m ~= "" then t[m] = true end
  end
  return t
end

local function wearingTabard()
  local id = GetInventoryItemID and GetInventoryItemID("player", 19)
  return id ~= nil and R.TABARD_ITEMS[id] == true
end

local function checkMount()
  local key = Vows.Active("humility")
  if key and IsMounted and IsMounted() and not (UnitOnTaxi and UnitOnTaxi("player")) then
    Vows.Breach(key, "You mounted.")
  end
end

local function checkTaxi()
  local key = Vows.Active("road")
  if key and UnitOnTaxi and UnitOnTaxi("player") then Vows.Breach(key, "You took a flight.") end
end

local function checkTabard()
  local key = Vows.Active("tabard")
  if not key then tabardDeadline = nil; return end
  if wearingTabard() then tabardDeadline = nil; return end
  if not tabardDeadline then
    tabardDeadline = ns.Now() + 60
    ns.Announce("Your vow: put the Order's tabard back on within a minute.", 1, 0.75, 0.3, "warn")
  elseif ns.Now() >= tabardDeadline then
    tabardDeadline = nil
    Vows.Breach(key, "You went without the Order's tabard.")
  end
end
Vows._CheckTabard = checkTabard

local judged
local function onEvent(_, event, ...)
  if event == "TAXIMAP_OPENED" then
    if Vows.Active("road") then
      if CloseTaxiMap then CloseTaxiMap() end
      ns.Announce("The Vow of the Road: you walk. The shard closed the flight map.", 1, 0.75, 0.3)
    end
  elseif event == "PLAYER_CONTROL_LOST" then
    if C_Timer then C_Timer.After(1, function() judged(checkTaxi) end) else checkTaxi() end
  elseif event == "AUCTION_HOUSE_SHOW" then
    local key = Vows.Active("poverty")
    if key then
      if C_AuctionHouse and C_AuctionHouse.CloseAuctionHouse then C_AuctionHouse.CloseAuctionHouse()
      elseif CloseAuctionHouse then CloseAuctionHouse() end
      ns.Announce("The Vow of Poverty: the shard closed the auction house.", 1, 0.75, 0.3)
      if C_Timer then
        C_Timer.After(3, function()
          if AuctionFrame and AuctionFrame:IsShown() or (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then
            judged(Vows.Breach, key, "You used the auction house.")
          end
        end)
      end
    end
  elseif event == "CHAT_MSG_SYSTEM" then
    local text = ...
    if type(text) == "string" and not ns.IsSecret(text) and drunkMessages()[text] then
      local key = Vows.Active("temperance")
      if key then Vows.Breach(key, "You became drunk.") end
    end
  elseif event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL" then
    -- only who spoke is looked at; what was said is never read or kept
    local _, author = ...
    if author and not ns.IsSecret(author) and ns.SameName(author, ns.PlayerName()) then
      local key = Vows.Active("silence")
      if key then Vows.Breach(key, event == "CHAT_MSG_SAY" and "You spoke aloud (/say)." or "You spoke aloud (/yell).") end
    end
  elseif event == "PLAYER_MOUNT_DISPLAY_CHANGED" or (event == "UNIT_AURA" and ... == "player") then
    checkMount()
  elseif event == "PLAYER_EQUIPMENT_CHANGED" then
    checkTabard()
  elseif event == "CHAT_MSG_COMBAT_FRIENDLY_DEATH" then
    local text = ...
    if type(text) ~= "string" or ns.IsSecret(text) then return end
    local who = text:match("^(.-) dies%.$")
    if who and ns.IsGuildmate(who) and not ns.SameName(who, ns.PlayerName()) and Vows.Active("shield") then
      fallen[#fallen + 1] = { name = ns.Name(who), t = ns.Now() }
    end
  elseif event == "PLAYER_REGEN_ENABLED" then
    local key = Vows.Active("shield")
    if key and #fallen > 0 then
      local recent = {}
      for _, f in ipairs(fallen) do if ns.Now() - f.t < 120 then recent[#recent + 1] = f.name end end
      fallen = {}
      if #recent > 0 and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) and ns.UI and ns.UI.AskShield then
        ns.UI.AskShield(key, table.concat(recent, ", "))
      end
    end
  elseif event == "PLAYER_LOGOUT" then
    local key, d = Vows.Active("vigilance")
    if key and ns.char then
      ns.char.logout = { key = key, t = ns.Now(), resting = (IsResting and IsResting()) and true or false,
        zone = GetZoneText and GetZoneText() or "" }
    elseif ns.char then
      ns.char.logout = nil
    end
  end
end
-- While practicing, what the game tells of is still judged by the true record.
judged = function(fn, ...)
  if ns.practice then return ns.Practice.Real(fn, ...) end
  return fn(...)
end
watchFrame:SetScript("OnEvent", function(self, event, ...)
  if ns.practice and event == "UNIT_AURA" and not (IsMounted and IsMounted()) then return end
  judged(onEvent, self, event, ...)
end)
Vows._OnEvent = onEvent

local WATCH = {
  road = { "TAXIMAP_OPENED", "PLAYER_CONTROL_LOST" },
  poverty = { "AUCTION_HOUSE_SHOW" },
  temperance = { "CHAT_MSG_SYSTEM" },
  silence = { "CHAT_MSG_SAY", "CHAT_MSG_YELL" },
  humility = { "PLAYER_MOUNT_DISPLAY_CHANGED", "UNIT_AURA" },
  tabard = { "PLAYER_EQUIPMENT_CHANGED" },
  shield = { "CHAT_MSG_COMBAT_FRIENDLY_DEATH", "PLAYER_REGEN_ENABLED" },
}

-- Listen only for what my held vows need. Logging out is always watched (Vigilance).
function Vows.ArmWatchers()
  if ns.practice then return end -- made-up vows bind no one
  watchFrame:UnregisterAllEvents()
  pcall(watchFrame.RegisterEvent, watchFrame, "PLAYER_LOGOUT")
  for vowKey, events in pairs(WATCH) do
    if Vows.Active(vowKey) then
      for _, e in ipairs(events) do pcall(watchFrame.RegisterEvent, watchFrame, e) end
    end
  end
  checkTabard()
  checkMount()
end

-- Vigilance: judged at the next login from where the last logout happened. A /reload is not a logout.
local function judgeLastLogout(isLogin, isReload)
  local lo = ns.char and ns.char.logout
  if not lo then return end
  if isReload then return end
  ns.char.logout = nil
  if not isLogin or lo.resting then return end
  local d = ns.Data.Get("vows", lo.key)
  if d and d.state == "held" and lo.t < (d.till or 0) then
    Vows.Breach(lo.key, "You last rested outside an inn or wayshrine" .. (lo.zone ~= "" and (" (" .. lo.zone .. ")") or "") .. ".")
  end
end
Vows._JudgeLastLogout = judgeLastLogout

local enteredArgs
ns.RegisterEvent("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
  if enteredArgs == nil then enteredArgs = { isLogin, isReload } end
  if ns.Data.Ready() then judgeLastLogout(isLogin, isReload); enteredArgs = false end
end)

ns.On("DATA_READY", function()
  if enteredArgs then judgeLastLogout(enteredArgs[1], enteredArgs[2]); enteredArgs = false end
  Vows.CheckKept()
  Vows.ArmWatchers()
  if C_Timer then
    C_Timer.NewTicker(30, function()
      if ns.practice then return end
      Vows.CheckKept()
      if Vows.Active("tabard") then checkTabard() end
      if Vows.Active("humility") then checkMount() end
      if Vows.Active("road") then checkTaxi() end
    end)
  end
end)

-- A ruling on my own vow reaches me.
ns.On("ROW_ARRIVED", function(coll, key)
  if coll ~= "rulings" then return end
  local d = ns.Data.Get("vows", key)
  local r = ns.Data.Get("rulings", key)
  if not d or not r or not ns.SameName(d.owner, ns.PlayerName()) then return end
  local def = R.VOW[d.vow]
  if r.absolved then
    ns.Announce("You are absolved. Your Shieldshard is rekindled, and the matter is closed.", 1, 0.9, 0.6, "holy")
  elseif r.verdict == "cleared" then
    ns.Announce("The Inquisitor finds no sin in the Vow of " .. def.name .. ".", 1, 0.9, 0.6, "holy")
  elseif r.verdict == "broken" then
    ns.Announce("Your penance for the Vow of " .. def.name .. ": " .. (r.penance or ""), 0.9, 0.75, 0.5, "bell")
  end
end)

-- Tell judges when a case comes before them.
ns.On("ROW_ARRIVED", function(coll, key, sender)
  if not ns.ICanShrive() then return end
  local judge = ns.ICanJudge()
  if coll == "vows" then
    local d = ns.Data.Get("vows", key)
    if d and (d.state == "doubt" or d.state == "broken") and (judge or d.confessed) and (ns.Now() - (d.at or 0)) < 600 then
      ns.Print(ns.Name(d.owner) .. "'s Vow of " .. R.VOW[d.vow].name .. " is before you" ..
        (d.confessed and " (confessed)." or ".") .. " See Officer, Cases.")
    elseif d and d.penanceDone and (ns.Now() - (d.penanceAt or 0)) < 600 then
      ns.Print(ns.Name(d.owner) .. " has done their penance and awaits absolution.")
    end
  end
end)

----------------------------------------------------------------------
-- Penitents (Rule, Section III): a warlock, or any member whose craft is suspect to the Church, keeps one
-- standing vow of the Inquisitor's choosing until made Knight-Clerist. The Inquisitor (or an officer) sets
-- it; the member's own shard takes it up, takes it up again after absolution, and lets it go at the
-- Accolade. Collection "penitents", key = the member's name key: { who, vow, by, at }.
----------------------------------------------------------------------
function Vows.PenitentVow(name)
  local d = ns.Data.Get("penitents", ns.NameKey(name))
  return d and d.vow, d
end

function Vows.SetPenitent(name, vowKey)
  if not ns.ICanShrive() then return false, "The Confessor, the Inquisitor or an officer sets a penitent's vow." end
  local key = ns.NameKey(name)
  if not vowKey then
    local ok = ns.Data.Delete("penitents", key)
    if ok then ns.Data.Chronicle("penitent", ns.Name(name) .. " is released from the penitent's standing vow.") end
    return ok
  end
  if not R.VOW[vowKey] or R.VOW[vowKey].watch == nil or vowKey == "code" then return false, "No such vow." end
  local ok = ns.Data.Put("penitents", key, { who = ns.Name(name), vow = vowKey, by = ns.PlayerName(), at = ns.Now() })
  if ok then ns.Data.Chronicle("penitent", ns.Name(name) .. " enters the Order as a penitent, under the standing Vow of " .. R.VOW[vowKey].name .. ".") end
  return ok
end

-- My standing vow, if I hold one: key, d
local function myStanding()
  local me = ns.PlayerName()
  for key, d in ns.Data.Each("vows") do
    if d.standing and d.state == "held" and ns.SameName(d.owner, me) then return key, d end
  end
  return nil
end

-- A standing vow broken and not yet absolved: wait for absolution before taking it up again.
local function standingUnderPenance()
  for _, v in ipairs(Vows.Of(ns.PlayerName())) do
    if v.d.standing and (Vows.Darkens(v) or Vows.Status(v) == "awaiting") then return true end
  end
  return false
end

local burned = false
function Vows.CheckStanding()
  if not ns.Data.Ready() then return end
  local me = ns.PlayerName()
  local vowKey = Vows.PenitentVow(me)
  local freed = not vowKey or ns.RankStep(me) >= R.RANK_STEP.knight
  local key, d = myStanding()
  if key and (freed or d.vow ~= vowKey) then
    update(key, { state = "kept", at = ns.Now() })
    if freed and vowKey then
      ns.Announce("You are made Knight-Clerist. Your shard no longer burns, and the penitent's vow is lifted.", 1, 0.9, 0.6, "holy")
    end
    Vows.ArmWatchers()
    key = nil
  end
  if freed or key or standingUnderPenance() then return end
  local t = ns.Now()
  local ok = ns.Data.Put("vows", ns.NameKey(me) .. "#" .. ns.NewId(), { owner = me, vow = vowKey, days = 0, from = t,
    till = t + 365 * 86400, state = "held", at = t, standing = true })
  if ok then
    ns.Announce("As a penitent you keep the Vow of " .. R.VOW[vowKey].name .. " until you are made Knight-Clerist.", 0.9, 0.6, 0.45, "warn")
    Vows.ArmWatchers()
  end
  if not burned then
    burned = true
    ns.Print("Your shard burns in your hand: a sign of the Light's suspicion.")
  end
end

ns.On("DATA_READY", function()
  if C_Timer then
    C_Timer.After(20, function() ns.Try("Vows.CheckStanding", Vows.CheckStanding) end)
    C_Timer.NewTicker(60, function() ns.Try("Vows.CheckStanding", Vows.CheckStanding) end)
  end
end)
ns.On("ROW_ARRIVED", function(coll, key)
  if coll == "penitents" or coll == "rulings" then ns.Try("Vows.CheckStanding", Vows.CheckStanding) end
end)
