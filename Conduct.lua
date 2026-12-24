-- Shieldshard: conduct the shard catches on its own (needful updates, "Losses the shard can catch").
-- Most of these are not judged by the shard: they come before the Inquisitor as a case, as Mercy does,
-- and only a ruling darkens the shard. Two small marks the shard writes itself (-1 each):
--   * taking the Spirit Healer while a brother or sister who could raise you was alive and near
--   * answering "I ride" or "I will attend" and not being there when attendance was credited
-- Cases for the Inquisitor:
--   * slaying the same Horde player 3+ times in 15 minutes (not in battlegrounds)
--   * an honorable kill at Light's Hope Chapel when the foe wasn't seen attacking first
--   * a grouped brother or sister dies near you, you never join the fight, and no one raises them
--   * leaving a group of guildmates mid-fight in a dungeon or raid, or taking the Deserter mark
-- A traveller of the Alliance slain near you while you held back is only a nudge on the banner.
local ADDON, ns = ...

local Conduct = {}
ns.Conduct = Conduct

local R = ns.Rules

local function ready() return ns.Data.Ready() and ns.char ~= nil end

function Conduct.InBattleground()
  if not IsInInstance then return false end
  local _, kind = IsInInstance()
  return kind == "pvp" or kind == "arena"
end

local function inDungeon()
  if not IsInInstance then return false end
  local inside, kind = IsInInstance()
  return inside and (kind == "party" or kind == "raid")
end

local function groupUnits()
  local units = {}
  if IsInRaid and IsInRaid() then
    for i = 1, 40 do units[#units + 1] = "raid" .. i end
  else
    for i = 1, 4 do units[#units + 1] = "party" .. i end
  end
  return units
end

local function unitFor(name)
  for _, u in ipairs(groupUnits()) do
    if UnitExists(u) and ns.SameName(ns.UnitFullName(u), name) then return u end
  end
  return nil
end

local function isDead(unit)
  local ok, dead = pcall(UnitIsDeadOrGhost, unit)
  return ok and dead == true
end

----------------------------------------------------------------------
-- In the fight? (the combat log is closed, so: was I in combat, by the game's own flag)
----------------------------------------------------------------------
local combat = { inFight = false, last = 0 }
function Conduct.InFightSince(t)
  return combat.inFight or combat.last >= t
end
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function() combat.inFight = true; combat.last = ns.Now() end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function() combat.inFight = false; combat.last = ns.Now() end)
Conduct._combat = combat

----------------------------------------------------------------------
-- Bring a case before the Inquisitor: a vow row in doubt, as Mercy does.
----------------------------------------------------------------------
function Conduct.Case(vowKey, evidence)
  if not ready() or not R.VOW[vowKey] then return false end
  local me, t = ns.PlayerName(), ns.Now()
  local key = ns.NameKey(me) .. "#" .. ns.NewId()
  local ok = ns.Data.Put("vows", key, { owner = me, vow = vowKey, days = 0, from = t, till = t, state = "doubt", at = t,
    implicit = true, evidence = ns.Clean(evidence, 200) })
  if ok then
    ns.Announce("Your Shieldshard flickers: " .. R.VOW[vowKey].name .. " is brought before the Inquisitor.", 1, 0.75, 0.3, "warn")
    ns.Print(evidence .. " Give your account in the Shieldshard (Service Record, Vows).")
  end
  return ok, key
end

----------------------------------------------------------------------
-- Kills: corpse camping and holy ground
----------------------------------------------------------------------
local killsOf, campedAt = {}, {}

function Conduct.OnKill(name, honorable, mine, foe)
  if not ready() or not (honorable or mine) then return end
  local t = ns.Now()
  local k = ns.NameKey(name)
  local struckFirst = foe and foe.struck and t - foe.struck < 60
  -- holy ground
  local sub = ((GetSubZoneText and GetSubZoneText()) or ""):lower()
  if honorable then
    for _, place in ipairs(R.HOLY_GROUND) do
      if sub:find(place, 1, true) and not struckFirst then
        Conduct.Case("holyground", "You slew " .. name .. " at " .. (GetSubZoneText and GetSubZoneText() or "holy ground") ..
          ", and the shard did not see them strike first.")
        break
      end
    end
  end
  -- the same foe again and again (battlegrounds are war, not the road)
  if Conduct.InBattleground() then return end
  local list = killsOf[k] or {}
  local fresh = {}
  for _, at in ipairs(list) do if t - at < R.CAMP_MINUTES * 60 and t - at >= 10 then fresh[#fresh + 1] = at end end
  fresh[#fresh + 1] = t
  killsOf[k] = fresh
  if #fresh >= R.CAMP_KILLS and not (campedAt[k] and t - campedAt[k] < R.CAMP_MINUTES * 60) then
    campedAt[k] = t
    local mins = math.max(1, math.ceil((t - fresh[1]) / 60))
    Conduct.Case("camp", "You slew " .. name .. " " .. #fresh .. " times in " .. mins .. " minutes in " .. ns.War.Zone() ..
      (struckFirst and ". They had come at the Order again before this last kill." or "."))
  end
end
ns.On("KILL", function(...) ns.Try("Conduct.OnKill", Conduct.OnKill, ...) end)

----------------------------------------------------------------------
-- Deaths near me: a brother left to fall, a traveller left to fall
----------------------------------------------------------------------
function Conduct.OnFriendlyDeath(who)
  if not ready() or Conduct.InBattleground() then return end
  local name = ns.Name(who)
  local me = ns.PlayerName()
  if name == "" or ns.SameName(name, me) or isDead("player") then return end
  local t = ns.Now()
  if Conduct.InFightSince(t - 60) then return end
  if ns.IsGuildmate(name) then
    local unit = unitFor(name)
    if not unit then return end -- only a brother or sister grouped with me
    if not C_Timer then return end
    C_Timer.After(R.ABANDON_MINUTES * 60, function() ns.Try("Conduct.CheckAbandoned", Conduct.CheckAbandoned, name, t) end)
  else
    -- a traveller: was the Horde hunting them?
    for _, f in pairs(ns.War.foes) do
      if f.hostile and f.prey and ns.SameName(f.prey, name) and t - (f.huntAt or 0) < 30 then
        ns.Announce("A traveller fell on your road: " .. name .. ", slain by " .. f.name .. " while you held back.", 0.9, 0.6, 0.45)
        return
      end
    end
  end
end

function Conduct.CheckAbandoned(name, diedAt)
  if not ready() then return end
  if Conduct.InFightSince(diedAt) then return end -- I joined the fight after all
  local unit = unitFor(name)
  if not unit or not isDead(unit) then return end -- raised, or no longer with me
  Conduct.Case("abandon", name .. " fell near you in " .. ns.War.Zone() .. ". You did not join the fight, and no one raised them within " ..
    R.ABANDON_MINUTES .. " minutes.")
end

ns.RegisterEvent("CHAT_MSG_COMBAT_FRIENDLY_DEATH", function(text)
  if type(text) ~= "string" or ns.IsSecret(text) then return end
  local who = text:match("^(.-) dies%.$")
  if who then ns.Try("Conduct.OnFriendlyDeath", Conduct.OnFriendlyDeath, who) end
end)

----------------------------------------------------------------------
-- The Spirit Healer
----------------------------------------------------------------------
local lastDeath -- { t, raisers = { names } }

function Conduct.OnMyDeath()
  if Conduct.InBattleground() then lastDeath = nil; return end
  local raisers = {}
  for _, u in ipairs(groupUnits()) do
    if UnitExists(u) and not UnitIsUnit(u, "player") then
      local name = ns.UnitFullName(u)
      local _, classFile = UnitClass(u)
      local visible = UnitIsVisible and UnitIsVisible(u)
      if ns.IsSecret(visible) then visible = true end
      local online = not UnitIsConnected or UnitIsConnected(u)
      if name and ns.IsGuildmate(name) and R.RAISE_CLASSES[classFile or ""] and visible and online and not isDead(u) then
        raisers[#raisers + 1] = ns.Name(name)
      end
    end
  end
  lastDeath = { t = ns.Now(), raisers = raisers }
end

function Conduct.OnSpiritHealer()
  if not ready() or not lastDeath or Conduct.InBattleground() then return end
  local d = lastDeath
  lastDeath = nil
  if ns.Now() - d.t > 3600 then return end
  for _, name in ipairs(d.raisers) do
    local u = unitFor(name)
    if u and not isDead(u) and (not UnitIsConnected or UnitIsConnected(u)) then
      ns.Grace.Earn("spirited", nil, name .. " could have raised you")
      ns.Print("You took the Spirit Healer while " .. name .. " could have raised you. A small mark on your record.")
      return
    end
  end
end

ns.RegisterEvent("PLAYER_DEAD", function() ns.Try("Conduct.OnMyDeath", Conduct.OnMyDeath) end)
ns.RegisterEvent("PLAYER_LOGIN", function()
  if hooksecurefunc and AcceptXPLoss then hooksecurefunc("AcceptXPLoss", function() ns.Try("Conduct.OnSpiritHealer", Conduct.OnSpiritHealer) end) end
end)

----------------------------------------------------------------------
-- Breaking your word: "I ride" and then not there when attendance was credited
----------------------------------------------------------------------
function Conduct.CheckWord()
  if not ready() then return end
  local me = ns.PlayerName()
  for _, c in ipairs(ns.Herald.Calls(14)) do
    local d = c.d
    if d.credited and type(d.present) == "table" and not ns.SameName(d.by, me) then
      local said = ns.Data.Get("answers", c.key .. "#" .. ns.NameKey(me))
      if said and said.ans == "Y" then
        local came = false
        for _, n in ipairs(d.present) do if ns.SameName(n, me) then came = true; break end end
        if not came and not ns.Grace.Settled("brokenword", c.key, me) then
          local def = R.CALL[d.kind]
          ns.Grace.Earn("brokenword", c.key, (def and def.name or "A call") .. ", " .. ns.FormatDate(d.at))
          ns.Print("You answered " .. (def and def.name or "a call") .. " but were not counted among those who came. A small mark on your record.")
        end
      end
    end
  end
end

local wordPending = false
ns.On("DATA_CHANGED", function(coll)
  if coll ~= "calls" or wordPending or not C_Timer then return end
  wordPending = true
  C_Timer.After(5, function() wordPending = false; ns.Try("Conduct.CheckWord", Conduct.CheckWord) end)
end)
ns.On("DATA_READY", function()
  if C_Timer then C_Timer.After(120, function() ns.Try("Conduct.CheckWord", Conduct.CheckWord) end) end
end)

----------------------------------------------------------------------
-- Deserting: leaving guildmates mid-fight in a dungeon or raid, or the battleground Deserter mark
----------------------------------------------------------------------
local group = { inGroup = false, guildmates = 0 }

local function countGuildmates()
  local n = 0
  for _, u in ipairs(groupUnits()) do
    if UnitExists(u) and not UnitIsUnit(u, "player") then
      local name = ns.UnitFullName(u)
      if name and ns.IsGuildmate(name) then n = n + 1 end
    end
  end
  return n
end

function Conduct.OnGroupChanged()
  if not ready() then return end
  local now = IsInGroup and IsInGroup() or false
  if group.inGroup and not now and group.guildmates > 0 and inDungeon() and combat.inFight then
    Conduct.Case("desert", "You left a group with " .. group.guildmates .. (group.guildmates == 1 and " brother or sister" or " brothers and sisters") ..
      " in " .. ns.War.Zone() .. " in the middle of a fight.")
  end
  group.inGroup = now
  group.guildmates = now and countGuildmates() or 0
end
ns.RegisterEvent("GROUP_ROSTER_UPDATE", function() ns.Try("Conduct.OnGroupChanged", Conduct.OnGroupChanged) end)
ns.RegisterEvent("GROUP_LEFT", function() ns.Try("Conduct.OnGroupChanged", Conduct.OnGroupChanged) end)

local DESERTER = 26013
local function hasDeserter()
  if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    for i = 1, 40 do
      -- in a fight the game may refuse to show auras at all: then nothing is known
      local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HARMFUL")
      if not ok or ns.IsSecret(a) then return nil end
      if not a then break end
      if ns.IsSecret(a.spellId) or ns.IsSecret(a.name) then return nil end
      if a.spellId == DESERTER or a.name == "Deserter" then return true, a.expirationTime end
    end
    return false
  end
  if UnitDebuff then
    for i = 1, 40 do
      local name, _, _, _, _, expires, _, _, _, spellId = UnitDebuff("player", i)
      if not name then break end
      if spellId == DESERTER or name == "Deserter" then return true, expires end
    end
  end
  return false
end

function Conduct.CheckDeserter(quiet)
  if not ready() then return end
  local has = hasDeserter()
  if has == nil then return end
  if has and not ns.char.deserter then
    ns.char.deserter = ns.Now()
    if quiet then return end
    Conduct.Case("desert", "You took the Deserter mark, leaving a battleground before its end.")
  elseif not has then
    ns.char.deserter = nil
  end
end
ns.RegisterEvent("UNIT_AURA", function(unit) if unit == "player" then ns.Try("Conduct.CheckDeserter", Conduct.CheckDeserter) end end)
ns.On("DATA_READY", function()
  -- a mark already on me at login began before the shard could see it: note it, bring no case
  ns.Try("Conduct.CheckDeserter", Conduct.CheckDeserter, true)
  ns.Try("Conduct.OnGroupChanged", Conduct.OnGroupChanged)
end)
