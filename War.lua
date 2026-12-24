-- Shieldshard: conduct in war (Rule, Section VI). Watching foes, Anathema, Blood Debts.
--
-- Forever closes the combat log to addons, so the shard learns about foes from what it can see
-- (nameplates, target, mouseover, and whom they are targeting) and about deaths from the game's chat
-- lines: "You have slain X!", "X dies." and "X dies, honorable kill...".
local ADDON, ns = ...

local War = {}
ns.War = War

local R = ns.Rules

----------------------------------------------------------------------
-- Foes seen
----------------------------------------------------------------------
-- name -> { level, faction, guild, class, hostile, seen, struck (they targeted me or a brother),
--           struckMe (they targeted me) }
War.foes = {}

local function myFaction() return UnitFactionGroup and UnitFactionGroup("player") end

local function zone()
  local z = GetZoneText and GetZoneText() or ""
  local s = GetSubZoneText and GetSubZoneText() or ""
  if s ~= "" and s ~= z then return s .. ", " .. z end
  return z
end
War.Zone = zone
-- the zone alone, without its sub-zone ("Arathi Highlands")
local function mainZone()
  local z = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
  if ns.IsSecret(z) then return "" end
  return z
end
War.MainZone = mainZone

local function learn(unit)
  if not (UnitExists and UnitExists(unit)) or not UnitIsPlayer(unit) or UnitIsUnit(unit, "player") then return nil end
  local name = ns.UnitFullName(unit)
  if not name or name == "" then return nil end
  local faction = UnitFactionGroup(unit)
  if ns.IsSecret(faction) then faction = nil end
  local hostile = (faction ~= nil and faction ~= myFaction()) or (UnitIsEnemy and UnitIsEnemy("player", unit)) or false
  if ns.IsSecret(hostile) then hostile = faction ~= nil and faction ~= myFaction() end
  local f = War.foes[name] or {}
  War.foes[name] = f
  f.name, f.faction, f.hostile, f.seen = name, faction, hostile and true or false, ns.Now()
  local lvl = UnitLevel(unit)
  if type(lvl) == "number" and not ns.IsSecret(lvl) then f.level = lvl end
  local g = GetGuildInfo and GetGuildInfo(unit)
  if type(g) == "string" and not ns.IsSecret(g) then f.guild = g end
  local _, classFile = UnitClass(unit)
  if type(classFile) == "string" and not ns.IsSecret(classFile) then f.class = classFile end
  -- whom are they fighting?
  if f.hostile then
    local tu = unit .. "target"
    if UnitExists(tu) and UnitIsPlayer(tu) then
      if UnitIsUnit(tu, "player") then
        f.struck, f.struckMe = ns.Now(), ns.Now()
      else
        local tn = ns.UnitFullName(tu)
        if tn and ns.IsGuildmate(tn) then
          f.struck = ns.Now()
        elseif tn and UnitFactionGroup(tu) == myFaction() then
          -- hunting an Alliance traveller outside the Order: mine to defend
          f.prey, f.huntAt = tn, ns.Now()
        end
      end
    end
  end
  return f, name
end
War.Learn = learn

function War.Foe(name)
  if War.foes[name] then return War.foes[name] end
  -- chat lines may give only the first name: take the most recently seen foe with that first name
  local best
  for n, f in pairs(War.foes) do
    if ns.SameName(n, name) and (not best or (f.seen or 0) > (best.seen or 0)) then best = f end
  end
  return best
end

----------------------------------------------------------------------
-- Anathema (declared by the High Clerist)
----------------------------------------------------------------------
-- The Anathema matching a foe (by name, or by guild), or nil.
function War.AnathemaFor(name, guild)
  for key, d in ns.Data.Each("anathema") do
    if d.name and d.name ~= "" and ns.SameName(d.name, name) then return key, d end
    if d.guild and d.guild ~= "" and guild and d.guild:lower() == guild:lower() then return key, d end
  end
  return nil
end

function War.DeclareAnathema(name, guild, reason)
  if not ns.IsHighClerist(ns.PlayerName()) then return false, "Only the High Clerist may declare Anathema." end
  name, guild = ns.Clean(name, 60), ns.Clean(guild, 60)
  if name == "" and guild == "" then return false, "Name a foe or a guild." end
  local ok = ns.Data.Put("anathema", ns.NewId(), { name = name ~= "" and ns.Name(name) or nil, guild = guild ~= "" and guild or nil,
    reason = ns.Clean(reason, 200), by = ns.PlayerName(), at = ns.Now() })
  if ok then
    ns.Data.Chronicle("anathema", "The High Clerist declared " .. (name ~= "" and name or ("the guild <" .. guild .. ">")) ..
      " Anathema" .. (reason and reason ~= "" and (": " .. reason) or "."))
  end
  return ok
end

function War.Lift(key)
  local d = ns.Data.Get("anathema", key)
  if not d or not ns.IsHighClerist(ns.PlayerName()) then return false end
  local ok = ns.Data.Delete("anathema", key)
  if ok then ns.Data.Chronicle("anathema", "The Anathema on " .. (d.name or ("<" .. tostring(d.guild) .. ">")) .. " is lifted.") end
  return ok
end

----------------------------------------------------------------------
-- The Grail's record (first: a death below writes to it)
----------------------------------------------------------------------
-- { state = "kept" | "borne" | "lost", bearer, takenBy, ..., losses = { { from, to } } }
function War.Relic()
  return ns.Data.Get("relic", "relic") or { state = "kept" }
end

-- Every Relic row carries the history of its losses, so any shard can tell when the Horde held it.
-- open: a new loss starts now; close: the open loss ends now.
local function relicLosses(change)
  local out = {}
  for _, l in ipairs(War.Relic().losses or {}) do
    if type(l) == "table" and type(l.from) == "number" then out[#out + 1] = { from = l.from, to = l.to } end
  end
  local t = ns.Now()
  if change == "close" or change == "open" then
    local last = out[#out]
    if last and not last.to then last.to = t end
  end
  if change == "open" then out[#out + 1] = { from = t } end
  while #out > 12 do table.remove(out, 1) end
  return out
end
War._RelicLosses = relicLosses

-- The Grail falls with its bearer: `slayer` takes it. `spot` is where the bearer fell.
local function loseRelic(slayer, spot)
  local rel, me = War.Relic(), ns.PlayerName()
  if rel.state ~= "borne" or not ns.SameName(rel.bearer, me) then return false end
  if not ns.Data.Put("relic", "relic", { state = "lost", bearer = me, lostBy = me, takenBy = slayer, zone = spot.zone,
    fellZone = spot.fellZone, fellAt = spot.fellAt, at = ns.Now(), losses = relicLosses("open") }) then return false end
  ns.Announce("The Grail is lost! " .. slayer .. " took it. Until it's home every shrine is dark and the Order's Grace counts half. Slay them, or seek it where it fell.",
    1, 0.25, 0.2, "horn")
  ns.Data.Chronicle("relic", slayer .. " slew " .. me .. " and took " .. R.RELIC_NAME .. " in " .. tostring(spot.zone) .. ".")
  return true
end

local function fallSpot()
  return { at = ns.Now(), zone = zone(), fellZone = mainZone(), fellAt = ns.Shrines and ns.Shrines.Pos and ns.Shrines.Pos() or nil }
end

----------------------------------------------------------------------
-- Blood Debts
----------------------------------------------------------------------
-- A debt is declared by the one who fell, and stands until it ends: settled by a kill, released by the
-- Confessor (only when the fallen asks), struck by the Inquisitor (a false one), or lapsed after a month. The ending is a row of its
-- own ("debtends", same key). Debts from before 0.23.0 were written at death and lapsed after a day.
local function endOf(key, d)
  local e = ns.Data.Get("debtends", key)
  if e then return e.how, e.by, e end
  if not d.declared then
    local settled, by = ns.Grace.Settled("debt", key)
    if settled then return "settled", by end
    if ns.Now() - (d.at or 0) >= R.DEBT_HOURS * 3600 then return "lapsed" end
  end
  if ns.Now() - (d.at or 0) >= R.DEBT_DAYS * 86400 then return "lapsed" end
end
War.DebtEnd = endOf

local debtCache
ns.On("DATA_CHANGED", function(coll) if coll == nil or coll == "debts" or coll == "debtends" or coll == "grace" then debtCache = nil end end)

-- Open debts, the oldest first.
function War.OpenDebts()
  if debtCache and ns.Now() - debtCache.at < 30 then return debtCache.list end
  local list = {}
  for key, d in ns.Data.Each("debts") do
    if not endOf(key, d) then list[#list + 1] = { key = key, d = d } end
  end
  table.sort(list, function(a, b) if a.d.at ~= b.d.at then return (a.d.at or 0) < (b.d.at or 0) end return a.key < b.key end)
  debtCache = { at = ns.Now(), list = list }
  return list
end

-- Every open debt, and those that ended or were written lately, newest first.
function War.RecentDebts(days)
  local list, t = {}, ns.Now()
  for key, d in ns.Data.Each("debts") do
    local how, by, e = endOf(key, d)
    local at = e and e.at or (how == "lapsed" and d.declared and d.at + R.DEBT_DAYS * 86400) or d.at or 0
    if not how or t - at < (days or 7) * 86400 then
      list[#list + 1] = { key = key, d = d, how = how, by = by, reason = e and e.reason }
    end
  end
  table.sort(list, function(a, b) return (a.d.at or 0) > (b.d.at or 0) end)
  return list
end

-- The oldest open debt a foe owes: one kill pays one debt.
function War.DebtFor(name)
  for _, e in ipairs(War.OpenDebts()) do
    if ns.SameName(e.d.slayer, name) then return e.key, e.d end
  end
  return nil
end

local function declareDebt(slayer, how, fell)
  slayer = ns.Name(slayer)
  if slayer == "" or ns.IsGuildmate(slayer) then return false, "A Blood Debt is owed by a foe, not a guildmate." end
  local me = ns.PlayerName()
  -- one open debt per slayer per victim
  for _, e in ipairs(War.OpenDebts()) do
    if ns.SameName(e.d.slayer, slayer) and ns.SameName(e.d.victim, me) then return false, slayer .. " already owes you a Blood Debt." end
  end
  local foe = War.Foe(slayer)
  local ok = ns.Data.Put("debts", ns.NewId(), { victim = me, slayer = slayer, zone = fell and fell.zone or zone(), at = ns.Now(),
    fell = fell and fell.at or nil, level = foe and foe.level, guild = foe and foe.guild, how = how, declared = true })
  if not ok then return false, "The shard would not write it." end
  ns.Announce("You declare a Blood Debt on " .. slayer .. ". It stands a month, or until it is paid.", 0.9, 0.25, 0.2, "dark")
  ns.Data.Chronicle("debt", me .. " declared a Blood Debt on " .. slayer .. ", who slew them in " .. tostring(fell and fell.zone or zone()) .. ".")
  return true
end

-- The last time the Horde slew me, while it can still be declared: { slayer or nil, zone, at }
function War.DebtOffer()
  local o = ns.char.debtOffer
  if o and not o.done and ns.Now() - o.at < R.DEBT_HOURS * 3600 then return o end
end
function War.DeclineDebt() if ns.char.debtOffer then ns.char.debtOffer.done = true end end

local function endDebt(key, how, reason)
  return ns.Data.Put("debtends", key, { how = how, by = ns.PlayerName(), at = ns.Now(), reason = reason })
end

-- The fallen asks the Confessor to release their debt.
function War.AskRelease(key)
  local d = ns.Data.Get("debts", key)
  if not d or not ns.SameName(d.victim, ns.PlayerName()) then return false, "Only the one who fell can ask." end
  if endOf(key, d) then return false, "That debt has ended." end
  local c = {}
  for k, v in pairs(d) do c[k] = v end
  c.ask = true
  return ns.Data.Put("debts", key, c)
end

function War.MayRelease(d)
  local me = ns.PlayerName()
  if ns.IsHighClerist(me) then return true end
  if not ns.IsConfessor(me) then return false, "The Confessor releases Blood Debts." end
  if not d.ask then return false, "The Confessor releases a debt only when the one who fell asks." end
  return true
end
function War.ReleaseDebt(key)
  local d = ns.Data.Get("debts", key)
  if not d or endOf(key, d) then return false, "That debt has ended." end
  local ok, why = War.MayRelease(d)
  if not ok then return false, why end
  ok = endDebt(key, "released")
  if ok then ns.Data.Chronicle("debt", ns.Name(d.victim) .. " laid down their Blood Debt on " .. d.slayer .. ", and it was released by " .. ns.PlayerName() .. ".") end
  return ok
end

function War.MayStrike()
  local me = ns.PlayerName()
  return ns.IsHighClerist(me) or ns.Data.HoldsOffice(me, "chaplain")
end
function War.StrikeDebt(key, reason)
  local d = ns.Data.Get("debts", key)
  if not d or endOf(key, d) then return false, "That debt has ended." end
  if not War.MayStrike() then return false, "The Inquisitor strikes a false debt." end
  reason = ns.Clean(reason or "", 120)
  if reason == "" then return false, "Say why the debt is false." end
  local ok = endDebt(key, "struck", reason)
  if ok then ns.Data.Chronicle("debt", "The Blood Debt of " .. ns.Name(d.victim) .. " on " .. d.slayer .. " was struck by " .. ns.PlayerName() .. ": " .. reason) end
  return ok
end

-- "/shard debt First Surname": name the slayer yourself when the shard could not tell.
function War.DeclareDebtByHand(name)
  name = ns.Trim(name or "")
  local offer = War.DebtOffer()
  if name == "" then
    local f = War.LastAttacker(120)
    name = offer and offer.slayer or f and f.name or ""
    if name == "" then return false, "Name your slayer: /shard debt First Surname" end
  end
  name = ns.Name(name)
  War.NameSlayer(name)
  local ok, why = declareDebt(name, "named", offer)
  if ok then War.DeclineDebt() end
  return ok, why
end

-- The shard didn't see who slew me; now it knows. The death is recorded, and the Grail goes with the name.
function War.NameSlayer(name)
  if name == "" or ns.IsGuildmate(name) then return false end
  local offer = War.DebtOffer()
  if offer and not offer.slayer then
    offer.slayer = name
    ns.Fire("SLAIN", name, offer)
  end
  local spot = ns.char.grailFall
  if spot and ns.Now() - spot.at < R.GRAIL_NAME_MINUTES * 60 then
    if loseRelic(name, spot) then ns.char.grailFall = nil end
  end
  return true
end

-- The Horde player most recently seen targeting me within `secs`.
function War.LastAttacker(secs)
  local best, t = nil, ns.Now()
  for _, f in pairs(War.foes) do
    if f.hostile and f.struckMe and t - f.struckMe < (secs or 15) and (not best or f.struckMe > best.struckMe) then best = f end
  end
  return best
end

-- I died. The slayer is the Horde player I was fighting: my own target if it was one, otherwise the last
-- one seen targeting me.
function War.InWorld()
  if not IsInInstance then return true end
  local ok, inst = pcall(IsInInstance)
  return not (ok and inst == true)
end
function War.OnMyDeath()
  local f
  if UnitExists("target") and UnitIsPlayer("target") then
    local tf = learn("target")
    if tf and tf.hostile and ns.Now() - (tf.struckMe or 0) < 30 then f = tf end
  end
  f = f or War.LastAttacker(15)
  -- the Grail first: nothing after it may keep it from falling
  local rel = War.Relic()
  local bearing = rel.state == "borne" and ns.SameName(rel.bearer, ns.PlayerName())
  ns.char.grailFall = nil
  -- not in battlegrounds or dungeons: the Grail is carried in the open world
  local world = War.InWorld()
  if not world then bearing = false end
  if bearing then
    if f then loseRelic(f.name, fallSpot())
    else ns.char.grailFall = fallSpot() end -- taken once the slayer is named
  end
  local spot = fallSpot()
  spot.slayer, spot.sub = f and f.name or nil, GetSubZoneText and GetSubZoneText() or ""
  spot.grail = bearing or nil
  spot.rite = ns.Rites and ns.Rites.Active() and true or nil
  -- a debt is mine to declare, not the shard's: it only offers (never in battlegrounds or dungeons)
  if world then ns.char.debtOffer = spot end
  if f then
    if world then
      ns.Fire("SLAIN", f.name, spot)
      if ns.UI and ns.UI.OfferDebt then ns.UI.OfferDebt(spot) end
    end
  elseif bearing then
    ns.Announce("You fell bearing the Grail, and the shard didn't see who slew you.", 1, 0.6, 0.3, "warn")
    ns.Print("If the Horde slew you, they took it. Name them: /shard debt First Surname. If a beast did, you bear it still.")
  else
    if world then ns.Print("If the Horde slew you, you may name your slayer and declare a Blood Debt: /shard debt First Surname") end
  end
  if ns.Rites then ns.Rites.Break("you fell") end
  if f and world and ns.Shrines then ns.Shrines.OnSlain(f.name) end
end

----------------------------------------------------------------------
-- The Grail
----------------------------------------------------------------------
function War.RelicLost() return War.Relic().state == "lost" end

-- Was the Relic in Horde hands at this moment?
function War.RelicLostAt(t)
  for _, l in ipairs(War.Relic().losses or {}) do
    if type(l) == "table" and type(l.from) == "number" and t >= l.from and (not l.to or t < l.to) then return true end
  end
  return false
end

-- When the latest loss began (shrines lit before it went dark with it), or nil.
function War.LastLossStart()
  local last
  for _, l in ipairs(War.Relic().losses or {}) do
    if type(l) == "table" and type(l.from) == "number" and (not last or l.from > last) then last = l.from end
  end
  return last
end

function War.CanBear(name)
  if ns.Vows.IsPenitent(name) then return false, ns.Name(name) .. " is under penance." end
  if ns.Grace.BelowRank(name) then return false, ns.Name(name) .. "'s light wavers." end
  if ns.Grace.Compute(name).total < R.RELIC_GRACE then return false, ns.Name(name) .. " lacks the Grace to carry the Grail." end
  if not ns.Grace.StandingTier(ns.Grace.Standing(name)) then return false, ns.Name(name) .. " must be Faithful or higher to carry the Grail." end
  if ns.Grace.OnLeave(name) then return false, ns.Name(name) .. " is on sabbatical." end
  return true
end

function War.GiveRelic(name)
  local me = ns.PlayerName()
  if not (ns.IsOfficer(me) or ns.Data.HoldsOffice(me, "relickeeper")) then return false, "Only officers and the Grail-Keeper give the Grail." end
  local ok, why = War.CanBear(name)
  if not ok then return false, why end
  ok = ns.Data.Put("relic", "relic", { state = "borne", bearer = ns.Name(name), by = me, at = ns.Now(), losses = relicLosses("close") })
  if ok then ns.Data.Chronicle("relic", ns.Name(name) .. " took up " .. R.RELIC_NAME .. ".") end
  return ok
end

function War.KeepRelic()
  local me = ns.PlayerName()
  if not (ns.IsOfficer(me) or ns.Data.HoldsOffice(me, "relickeeper")) then return false, "Only officers and the Grail-Keeper keep the Grail." end
  local ok = ns.Data.Put("relic", "relic", { state = "kept", by = me, at = ns.Now(), losses = relicLosses("close") })
  if ok then ns.Data.Chronicle("relic", R.RELIC_NAME .. " was laid up in keeping.") end
  return ok
end

----------------------------------------------------------------------
-- Kills
----------------------------------------------------------------------
local recent = {}
local recentMine, recentCredited, recentHonor = {}, {}, {} -- same kill: by my hand? credited? known to be honorable?

-- A player died and the shard credits me: `honorable` from an honorable kill (mine or my group's),
-- `mine` when the game said I slew them myself ("You have slain X!"). Only my own kill can touch Mercy.
-- Was I in the fight with this foe? (my target, or targeting me, lately)
function War.Fought(name)
  local f = War.foes[name] or War.Foe(name)
  if not f then return false end
  local t, w = ns.Now(), R.FOUGHT_SECONDS
  return (f.struckMe and t - f.struckMe <= w) or (f.targetedAt and t - f.targetedAt <= w) or false
end

function War.OnKill(name, honorable, mine)
  name = ns.Name(name)
  if name == "" or ns.IsGuildmate(name) then return end
  local foe = War.Foe(name)
  local full = foe and foe.name or name
  local k = ns.NameKey(full)
  local t = ns.Now()
  -- The same kill, noticed more than one way, in any order: seen to fall, its honor, my killing blow. Each
  -- adds what it knows, and nothing is counted twice.
  local function lately(m) return m[k] and t - m[k] < 10 or false end
  local again, wasMine, wasHonor, wasCredited = lately(recent), lately(recentMine), lately(recentHonor), lately(recentCredited)
  if mine and not honorable and not wasHonor and foe and foe.hostile and ns.Vows then ns.Vows.OnSlewPlayer(full, foe) end
  local newMine, newHonor = mine and not wasMine, honorable and not wasHonor
  if again and not newMine and not newHonor then return end
  recent[k] = t
  if mine then recentMine[k] = t end
  if honorable then recentHonor[k] = t end
  mine, honorable = mine or wasMine, honorable or wasHonor
  ns.char.lastKills = ns.char.lastKills or {}
  local entry
  if again then
    for _, lk in ipairs(ns.char.lastKills) do if lk.name == full and t - (lk.at or 0) < 20 then entry = lk; break end end
  end
  if entry then entry.mine, entry.honorable = mine, honorable
  else
    table.insert(ns.char.lastKills, 1, { name = full, level = foe and foe.level, honorable = honorable, mine = mine, at = t })
    while #ns.char.lastKills > 10 do table.remove(ns.char.lastKills) end
  end
  if foe and foe.hostile == false then return end
  -- On Forever every player near a kill gets its honorable kill, so an honorable kill alone proves
  -- nothing. Deeds are credited for my own killing blow, or (R.KILL_CREDIT "fight") for a foe I was
  -- fighting: my target, or targeting me, within R.FOUGHT_SECONDS. A bystander gets nothing.
  local credited = mine or (R.KILL_CREDIT ~= "blow" and War.Fought(full))
  if not again or newHonor then
    if not again and not credited and War.Diag then local d = War.Diag(); d.bystander = (d.bystander or 0) + 1 end
    if honorable then ns.Fire("HONORABLE_KILL", full) end
    ns.Fire("KILL", full, honorable, mine, foe)
    if ns.Witness then
      if honorable then ns.Try("Witness.OnHonorableKill", ns.Witness.OnHonorableKill, full) end
      if foe and (honorable or mine) then ns.Try("Witness.OnSlewHunter", ns.Witness.OnSlewHunter, foe) end
    end
  elseif honorable and credited and not wasCredited then
    -- it looked like someone else's kill, until my blow was known
    ns.Fire("KILL_CLAIMED", full)
  end
  if not credited or wasCredited then return end
  recentCredited[k] = t
  -- a Blood Debt on them is settled
  local dkey, dd = War.DebtFor(full)
  if dkey and credited then
    endDebt(dkey, "settled")
    ns.Grace.Earn("debt", dkey, "for " .. ns.Name(dd.victim))
    ns.Fire("DEBT_SETTLED", dkey, dd, full)
    ns.Announce("Blood Debt settled: " .. full .. " has paid for " .. ns.Name(dd.victim) .. ".", 0.95, 0.8, 0.4, "bell")
    ns.Data.Chronicle("debt", ns.PlayerName() .. " settled the Blood Debt of " .. ns.Name(dd.victim) .. " on " .. full .. " in " .. zone() .. ".")
  end
  -- the Relic recovered from its taker
  local rel = War.Relic()
  if credited and rel.state == "lost" and rel.takenBy and ns.SameName(rel.takenBy, full) then
    ns.Data.Put("relic", "relic", { state = "kept", recoveredBy = ns.PlayerName(), takenBy = rel.takenBy, at = ns.Now(),
      losses = relicLosses("close") })
    ns.Grace.Earn("relic", "relic", full)
    ns.Announce("The Grail is recovered! " .. full .. " is slain.", 1, 0.9, 0.55, "holy")
    ns.Data.Chronicle("relic", ns.PlayerName() .. " slew " .. full .. " and recovered " .. R.RELIC_NAME .. ".")
  end
  -- an Anathema is struck down
  local akey = credited and War.AnathemaFor(full, foe and foe.guild)
  if akey then
    ns.Grace.Earn("anathema", akey, full)
    ns.Announce("The Anathema " .. full .. " is struck down!", 0.95, 0.8, 0.4, "horn")
    ns.Data.Chronicle("anathema", ns.PlayerName() .. " struck down the Anathema " .. full .. " in " .. zone() .. ".")
  end
end

local function toPattern(fmt)
  local p = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
  p = p:gsub("%%%%s", "(.+)"):gsub("%%%%d", "%%d+"):gsub("%%%%%.?%d*f", "[%%d%%.]+")
  return "^" .. p .. "$"
end

local honorPatterns, slainPatterns
function War.VictimFromHonor(text)
  if not honorPatterns then
    honorPatterns = {}
    for _, g in ipairs({ "COMBATLOG_HONORGAIN", "COMBATLOG_HONORGAIN_NO_RANK", "COMBATLOG_HONORGAIN_EXHAUSTION1" }) do
      if type(_G[g]) == "string" then honorPatterns[#honorPatterns + 1] = toPattern(_G[g]) end
    end
    honorPatterns[#honorPatterns + 1] = "^(.-) dies, honorable kill"
  end
  for _, p in ipairs(honorPatterns) do
    local v = text:match(p)
    if v then return v end
  end
end

function War.VictimFromSlain(text)
  if not slainPatterns then
    slainPatterns = {}
    if type(SELFKILLOTHER) == "string" then slainPatterns[1] = toPattern(SELFKILLOTHER) end
    slainPatterns[#slainPatterns + 1] = "^You have slain (.+)!$"
  end
  for _, p in ipairs(slainPatterns) do
    local v = text:match(p)
    if v then return v end
  end
end

-- Kill diagnostics for /shard kills (from Ironforged's /hold kills)
local function diag()
  ns.char.killDiag = ns.char.killDiag or { honorMsgs = 0, named = 0, slainMsgs = 0, counts = 0, matched = 0, fromTarget = 0, seenDying = 0 }
  return ns.char.killDiag
end
War.Diag = diag

ns.RegisterEvent("CHAT_MSG_COMBAT_HONOR_GAIN", function(text)
  local d = diag()
  d.honorMsgs = d.honorMsgs + 1
  if ns.IsSecret(text) then d.honorHidden = (d.honorHidden or 0) + 1; return end
  if type(text) ~= "string" then return end
  d.honorText = text:sub(1, 120) -- the last one, so its wording can be read
  local v = War.VictimFromHonor(text)
  if v then d.named = d.named + 1; War.OnKill(v, true, false) end
end)

ns.RegisterEvent("CHAT_MSG_COMBAT_HOSTILE_DEATH", function(text)
  if type(text) ~= "string" or ns.IsSecret(text) then return end
  local v = War.VictimFromSlain(text)
  if v and War.Foe(v) then diag().slainMsgs = diag().slainMsgs + 1; War.OnKill(v, false, true) end
end)

----------------------------------------------------------------------
-- Ported from Ironforged (Blood.lua, by Firebird Bronze, with permission): the second and third ways
-- to notice a kill when the game doesn't name the victim in chat.
--   * Seeing a Horde player die on my target or a nameplate (dead flag, or an empty health bar when
--     the game hides "dead").
--   * The honorable-kill count going up, matched to a player just seen dying, else to the Horde
--     player I was fighting.
----------------------------------------------------------------------
local recentDeaths = {} -- { name, t }
local lastFoeTarget     -- { name, t }

-- true, false, or nil when the game won't say
local function isDead(unit)
  local okD, dead = pcall(UnitIsDeadOrGhost, unit)
  if okD and dead ~= nil and not ns.IsSecret(dead) then
    if dead then return true end
    return false
  end
  local okH, hp = pcall(UnitHealth, unit)
  if okH and type(hp) == "number" and not ns.IsSecret(hp) then return hp <= 0 end
end

local function isPlayer(unit)
  if not unit or not UnitExists(unit) then return false end
  local ok, p = pcall(UnitIsPlayer, unit)
  return ok and not ns.IsSecret(p) and p and true or false
end

local function noteTarget()
  if not isPlayer("target") then return end
  local f = learn("target")
  if not f or not f.hostile then return end
  -- turning to a corpse is not fighting it
  if isDead("target") then return end
  lastFoeTarget = { name = f.name, t = ns.Now() }
  f.targetedAt, f.aliveAt, f.deadAt = ns.Now(), ns.Now(), nil
end
War.LastFoeTarget = function() return lastFoeTarget end

-- `scan`: looking round after an honorable kill. A corpse I never saw alive is somebody's older kill.
local function noteDeath(unit, scan)
  if not isPlayer(unit) then return end
  local dead, t = isDead(unit), ns.Now()
  if not dead then
    local n = dead == false and ns.UnitFullName(unit)
    local f = n and War.foes[n]
    if f then f.aliveAt, f.deadAt = t, nil end
    if n and not f and not scan then f = learn(unit); if f then f.aliveAt = t end end
    return
  end
  local f = learn(unit)
  if not f or not f.hostile then return end
  local lying = f.deadAt and t - f.deadAt < 120 -- the same corpse, still there
  f.deadAt = t
  if lying or (scan and not (f.aliveAt and t - f.aliveAt < 60)) then return end
  table.insert(recentDeaths, 1, { name = f.name, t = t })
  while #recentDeaths > 20 do table.remove(recentDeaths) end
  diag().seenDying = diag().seenDying + 1
  -- the foe I was fighting fell (a grey one-shot gives no honor): debts and Anathemas still count,
  -- while I'm in the fight
  if unit == "target" or War.DebtFor(f.name) or War.AnathemaFor(f.name, f.guild) then
    local okC, inCombat = pcall(UnitAffectingCombat, "player")
    if okC and inCombat == true then War.OnKill(f.name, false, false) end
  end
end

-- Everyone I can see: my target, my group's targets, and the nameplates.
local function scanDeaths()
  for _, u in ipairs({ "target", "focus", "mouseover", "targettarget", "pettarget" }) do noteDeath(u, true) end
  local raid = IsInRaid and IsInRaid()
  for i = 1, raid and 40 or 4 do noteDeath((raid and "raid" or "party") .. i .. "target", true) end
  for i = 1, 40 do noteDeath("nameplate" .. i, true) end
end
War._NoteDeath = noteDeath

local function killCount()
  if GetPVPSessionStats then
    local ok, hk = pcall(GetPVPSessionStats)
    if ok and type(hk) == "number" and not ns.IsSecret(hk) then return hk, "session" end
  end
  if GetPVPLifetimeStats then
    local ok, hk = pcall(GetPVPLifetimeStats)
    if ok and type(hk) == "number" and not ns.IsSecret(hk) then return hk, "lifetime" end
  end
end

----------------------------------------------------------------------
-- Killing blows. Forever sends PARTY_KILL when anyone in my group (me included) lands a killing
-- blow, naming the killer and the slain by GUID. My own blow is the one sure proof of "by my hand".
-- Whether it was honorable is told by the honorable-kill count rising with it: a blow with no
-- honorable kill beside it (within R.PAIR_SECONDS) was on a grey player, or gave no honor.
----------------------------------------------------------------------
local pendingBlow   -- { name, t, honorable }
local lastHonor     -- { name, t }: an honorable kill given to a foe seen to fall; the blow may follow
local waiting = {}  -- honorable kills with no name yet: { t, foe }

local function nameFromGUID(guid)
  if type(guid) ~= "string" or ns.IsSecret(guid) or not guid:find("^Player%-") then return nil end
  if not GetPlayerInfoByGUID then return nil end
  local ok, _, _, _, _, _, name, realm = pcall(GetPlayerInfoByGUID, guid)
  if not ok or type(name) ~= "string" or ns.IsSecret(name) or name == "" then return nil end
  if type(realm) == "string" and realm ~= "" and not ns.IsSecret(realm) then name = name .. "-" .. realm end
  return name
end
War._NameFromGUID = nameFromGUID

-- Total killing blows, from the achievement the game keeps (1487, its first criterion).
local function killingBlows()
  if not GetAchievementCriteriaInfo then return nil end
  local ok, _, _, _, q = pcall(GetAchievementCriteriaInfo, 1487, 1)
  if ok and type(q) == "number" and not ns.IsSecret(q) then return q end
end
local lastBlows

local function settleBlow()
  local b = pendingBlow
  if not b then return end
  pendingBlow = nil
  local d = diag()
  d.blows = (d.blows or 0) + 1
  War.OnKill(b.name, b.honorable, true)
end
War._SettleBlow = settleBlow

function War.OnBlow(victim)
  if not victim then return end
  if pendingBlow then settleBlow() end
  local t = ns.Now()
  pendingBlow = { name = victim, t = t, honorable = false }
  -- the honorable kill sometimes comes a moment before the blow
  if lastHonor and t - lastHonor.t <= R.PAIR_SECONDS and ns.SameName(lastHonor.name, victim) then pendingBlow.honorable = true; lastHonor = nil
  elseif waiting[1] and t - waiting[1].t <= R.PAIR_SECONDS then pendingBlow.honorable = true; table.remove(waiting, 1).done = "blow" end
  if C_Timer then C_Timer.After(R.PAIR_SECONDS, settleBlow) else settleBlow() end
end

function War.OnPartyKill(a1, a2)
  if IsInInstance then
    local ok, inInst = pcall(IsInInstance)
    if ok and inInst == true then return end
  end
  local me = UnitGUID and UnitGUID("player")
  local attacker, victim
  if type(a1) == "string" and not ns.IsSecret(a1) and a1:find("%-") then
    -- (attackerGUID, targetGUID)
    attacker, victim = a1, nameFromGUID(a2)
    if not victim then return end
    if attacker == me then return War.OnBlow(victim) end
    return -- a group mate's blow: their own shard credits them
  end
  -- an older form, or a hidden killer: my killing-blow count tells whether it was mine
  local n = killingBlows()
  if n and lastBlows and n > lastBlows then
    lastBlows = n
    victim = nameFromGUID(a2) or (type(a1) == "string" and not ns.IsSecret(a1) and UnitExists(a1) and ns.UnitFullName(a1)) or nil
    if victim then War.OnBlow(victim) end
  elseif n then lastBlows = n end
end

ns.RegisterEvent("PARTY_KILL", function(a1, a2) ns.Try("War.OnPartyKill", War.OnPartyKill, a1, a2) end)

-- What became of the last honorable kills, for /shard kills (kept on this computer only).
local function logKill(how, name)
  ns.char.killLog = ns.char.killLog or {}
  table.insert(ns.char.killLog, 1, { at = ns.Now(), how = how, name = name, zone = War.Zone and War.Zone() or nil })
  while #ns.char.killLog > 20 do table.remove(ns.char.killLog) end
end

-- Was I fighting any Horde player just now?
function War.InFight()
  local t = ns.Now()
  for _, f in pairs(War.foes) do
    if f.hostile and ((f.struckMe and t - f.struckMe <= R.FOUGHT_SECONDS) or (f.targetedAt and t - f.targetedAt <= R.FOUGHT_SECONDS)) then return true end
  end
  return false
end

-- Has this foe had their honorable kill already, or is it bound to a blow of mine not yet settled?
local function counted(name)
  if pendingBlow and pendingBlow.honorable and ns.SameName(pendingBlow.name, name) then return true end
  local at = recentHonor[ns.NameKey(name)]
  return at ~= nil and ns.Now() - at < 10
end

local function takeDeath()
  local t = ns.Now()
  for i = #recentDeaths, 1, -1 do if t - recentDeaths[i].t > 10 then table.remove(recentDeaths, i) end end
  while recentDeaths[1] do
    local r = table.remove(recentDeaths, 1)
    if not counted(r.name) then return r.name end
  end
end

local function standsYet(name)
  for _, u in ipairs({ "target", "focus", "mouseover" }) do
    if isPlayer(u) and isDead(u) == false then
      local n = ns.UnitFullName(u)
      if n and ns.SameName(n, name) then return true end
    end
  end
  return false
end

local function giveHonor(name, how)
  local d = diag()
  d[how] = (d[how] or 0) + 1
  logKill(how, name)
  War.OnKill(name, true, false)
end

-- An honorable kill the shard can't put a name to. If I was fighting the Horde it counts for all that needs
-- no name: the road, the zones, a shrine held, First Blood. A Blood Debt or a declaration needs the name.
local function unnamed()
  local d = diag()
  if not War.InWorld() then d.inside = (d.inside or 0) + 1; return logKill("inside") end
  if not War.InFight() then d.bystander = (d.bystander or 0) + 1; return logKill("near") end
  d.unnamed = (d.unnamed or 0) + 1
  logKill("unnamed")
  ns.Fire("UNNAMED_KILL")
end

local function lookAgain(w, last)
  if w.done then return end
  scanDeaths()
  local name = takeDeath()
  local how = "matched"
  if not name and last and w.foe and not counted(w.foe) and not standsYet(w.foe) then name, how = w.foe, "fromTarget" end
  if not name and not last then return end
  w.done = how
  for i, x in ipairs(waiting) do if x == w then table.remove(waiting, i); break end end
  if name then giveHonor(name, how) else unnamed() end
end

local lastCount, lastKind
function War.OnKillCountChanged()
  local n, kind = killCount()
  if not n then return end
  if lastCount == nil or kind ~= lastKind or n < lastCount then lastCount, lastKind = n, kind; return end
  local gained = n - lastCount
  lastCount = n
  if gained <= 0 then return end
  local d = diag()
  d.counts = d.counts + gained
  -- my own blow takes the first honorable kill that comes with it
  if pendingBlow and not pendingBlow.honorable and ns.Now() - pendingBlow.t <= R.PAIR_SECONDS then
    pendingBlow.honorable = true
    logKill("blow", pendingBlow.name)
    gained = gained - 1
    if gained <= 0 then return end
  end
  scanDeaths()
  for _ = 1, gained do
    local name = takeDeath()
    if name then
      lastHonor = { name = name, t = ns.Now() }
      giveHonor(name, "matched")
    else
      -- the blow, or the sight of the fallen, may come a moment later
      local w = { t = ns.Now(), foe = lastFoeTarget and ns.Now() - lastFoeTarget.t <= 15 and lastFoeTarget.name or nil }
      waiting[#waiting + 1] = w
      if C_Timer then
        for _, s in ipairs({ 0.3, 1 }) do C_Timer.After(s, function() ns.Try("War.lookAgain", lookAgain, w) end) end
        C_Timer.After(R.PAIR_SECONDS, function() ns.Try("War.lookAgain", lookAgain, w, true) end)
      else lookAgain(w, true) end
    end
  end
end

ns.RegisterEvent("PLAYER_PVP_KILLS_CHANGED", function() ns.Try("War.OnKillCountChanged", War.OnKillCountChanged) end)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", function()
  local n, kind = killCount()
  if n then lastCount, lastKind = n, kind end
  lastBlows = killingBlows()
end)
ns.RegisterEvent("PLAYER_TARGET_CHANGED", function() ns.Try("War.noteTarget", noteTarget) end)
ns.RegisterEvent("UNIT_HEALTH", function(unit)
  if unit == "target" then ns.Try("War.noteTarget", noteTarget) end
  if unit == "target" or (type(unit) == "string" and unit:find("^nameplate")) then ns.Try("War.noteDeath", noteDeath, unit) end
end)
ns.RegisterEvent("UNIT_FLAGS", function(unit)
  if unit == "target" or (type(unit) == "string" and unit:find("^nameplate")) then ns.Try("War.noteDeath", noteDeath, unit) end
end)

ns.RegisterEvent("PLAYER_DEAD", function()
  if ns.Data.Ready() then ns.Try("War.OnMyDeath", War.OnMyDeath) end
end)

----------------------------------------------------------------------
-- Sightings: an Anathema or a foe owing a Blood Debt comes into view
----------------------------------------------------------------------
local alerted = {}

local function relicTaker(name)
  local rel = War.Relic()
  return rel.state == "lost" and rel.takenBy and ns.SameName(rel.takenBy, name)
end
War.IsRelicTaker = relicTaker

local function alert(foe)
  local akey, ad = War.AnathemaFor(foe.name, foe.guild)
  local dkey, dd = War.DebtFor(foe.name)
  local taker = relicTaker(foe.name)
  local hunt = ns.Treasury and ns.Treasury.HuntFor(foe.name)
  if not akey and not dkey and not taker and not hunt then return end
  local t = ns.Now()
  if alerted[foe.name] and t - alerted[foe.name] < 30 * 60 then return end
  alerted[foe.name] = t
  if taker then
    ns.Announce("The GRAIL is near! " .. foe.name .. " carries it.", 1, 0.25, 0.2, "horn")
  elseif akey and ns.settings.anathemaAlerts then
    ns.Announce("ANATHEMA: " .. foe.name .. (foe.guild and (" <" .. foe.guild .. ">") or "") .. " is near!", 1, 0.25, 0.2, "horn")
  elseif hunt then
    ns.Announce("THE HUNT: " .. foe.name .. " is near! " .. ns.Short(hunt.who) .. " called it.", 1, 0.35, 0.2, "horn")
  elseif dkey and ns.settings.debtAlerts then
    ns.Announce("Blood Debt: " .. foe.name .. " owes for " .. ns.Name(dd.victim) .. ". They are near.", 1, 0.4, 0.25, "horn")
  end
  ns.Comm.Sighting(foe.name, zone())
end

local function look(unit)
  local f = learn(unit)
  if f and f.hostile and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit)) then alert(f) end
end
War._Look = look

ns.RegisterEvent("NAME_PLATE_UNIT_ADDED", function(unit) ns.Try("War.look", look, unit) end)
ns.RegisterEvent("PLAYER_TARGET_CHANGED", function() ns.Try("War.look", look, "target") end)
ns.RegisterEvent("UPDATE_MOUSEOVER_UNIT", function() ns.Try("War.look", look, "mouseover") end)
ns.RegisterEvent("UNIT_TARGET", function(unit)
  if unit and (unit == "target" or unit:find("^nameplate")) then ns.Try("War.learn", learn, unit) end
end)

-- Every second, see whom the foes around me are fighting (it decides Mercy and Blood Debts).
local function scan()
  if UnitExists("target") then ns.Try("War.learn", learn, "target") end
  if C_NamePlate and C_NamePlate.GetNamePlates then
    for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
      local u = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
      if u then ns.Try("War.learn", learn, u) end
    end
  end
end
War._Scan = scan

ns.RegisterEvent("PLAYER_LOGIN", function()
  if C_Timer then C_Timer.NewTicker(1, scan) end
  -- tooltips: a red line on an Anathema or a debtor
  local function addLines(tt)
    if not ns.settings.tooltips or not tt.GetUnit then return end
    local _, unit = tt:GetUnit()
    if not unit or not UnitIsPlayer(unit) then return end
    local f = learn(unit)
    if not f or not f.hostile then return end
    local akey, ad = War.AnathemaFor(f.name, f.guild)
    if akey then tt:AddLine("ANATHEMA" .. (ad.reason and ad.reason ~= "" and (": " .. ad.reason) or ""), 1, 0.25, 0.2, true) end
    if relicTaker(f.name) then tt:AddLine("Carries the Order's Grail", 1, 0.25, 0.2) end
    local dkey, dd = War.DebtFor(f.name)
    local title = ns.Honor and ns.Honor.FoeTitle(f.name)
    if title then tt:AddLine(title, 0.9, 0.55, 0.4) end
    if ns.Treasury and ns.Treasury.HuntFor(f.name) then tt:AddLine("The Hunt is called on them", 1, 0.35, 0.2) end
    if dkey then tt:AddLine("Blood Debt: slew " .. ns.Name(dd.victim) .. " (" .. ns.Ago(dd.at) .. ")", 1, 0.45, 0.3, true) end
  end
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt) pcall(addLines, tt) end)
  elseif GameTooltip and GameTooltip.HookScript then
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tt) pcall(addLines, tt) end)
  end
end)

ns.On("SIGHTING", function(sender, foe, where)
  local t = ns.Now()
  if alerted[foe] and t - alerted[foe] < 5 * 60 then return end
  alerted[foe] = t
  local akey = War.AnathemaFor(foe, War.foes[foe] and War.foes[foe].guild)
  local hunt = ns.Treasury and ns.Treasury.HuntFor(foe)
  if relicTaker(foe) then
    ns.Announce("The Grail's taker " .. foe .. " sighted by " .. ns.Short(sender) .. " at " .. where .. ".", 1, 0.3, 0.2, "horn")
  elseif akey and ns.settings.anathemaAlerts then
    ns.Announce("ANATHEMA " .. foe .. " sighted by " .. ns.Short(sender) .. " at " .. where .. ".", 1, 0.3, 0.2, "horn")
  elseif hunt then
    ns.Announce("THE HUNT: " .. foe .. " sighted by " .. ns.Short(sender) .. " at " .. where .. ".", 1, 0.35, 0.2, "horn")
  elseif War.DebtFor(foe) and ns.settings.debtAlerts then
    ns.Announce("Debtor " .. foe .. " sighted by " .. ns.Short(sender) .. " at " .. where .. ".", 1, 0.45, 0.25, "bell")
  end
end)

-- A brother or sister's new Blood Debt or Anathema reaches me.
ns.On("ROW_ARRIVED", function(coll, key)
  if coll == "debts" and ns.settings.debtAlerts then
    local d = ns.Data.Get("debts", key)
    if d and not d.ask and ns.Now() - (d.at or 0) < 300 then
      ns.Announce(ns.Name(d.victim) .. " was slain by " .. ns.Name(d.slayer) .. " in " .. (d.zone or "?") .. ". They declare a Blood Debt.", 1, 0.4, 0.25, "bell")
    end
  elseif coll == "relic" then
    local d = ns.Data.Get("relic", key)
    if d and ns.Now() - (d.at or 0) < 300 then
      if d.state == "lost" then
        ns.Announce("The Grail is lost! " .. tostring(d.takenBy) .. " slew " .. ns.Name(d.bearer) .. " and took it.", 1, 0.25, 0.2, "horn")
      elseif d.state == "kept" and d.recoveredBy then
        ns.Announce(ns.Name(d.recoveredBy) .. " has recovered the Grail!", 1, 0.9, 0.55, "holy")
      elseif d.state == "borne" then
        ns.Print(ns.Name(d.bearer) .. " now carries the Grail.")
      end
    end
  elseif coll == "anathema" then
    local d = ns.Data.Get("anathema", key)
    if d and ns.Now() - (d.at or 0) < 300 then
      ns.Announce("The High Clerist declares " .. (d.name or ("<" .. tostring(d.guild) .. ">")) .. " ANATHEMA.", 1, 0.25, 0.2, "horn")
    end
  end
end)

----------------------------------------------------------------------
-- Declarations (Gadrick's): sworn at a consecrated shrine, an honorable foe will fall by my hand
-- within R.DECLARE_MINUTES. Kept: the Book, Grace, and a witnessed kill. Broken: no more today.
----------------------------------------------------------------------
local function today(t) return date("%Y-%m-%d", t or ns.Now()) end

-- My latest declaration: key, record
function War.MyDeclaration()
  local me, bestK, bestD = ns.PlayerName()
  for k, d in ns.Data.Each("declarations") do
    if ns.SameName(d.who, me) and (not bestD or d.at > bestD.at) then bestK, bestD = k, d end
  end
  return bestK, bestD
end

function War.ActiveDeclaration()
  local k, d = War.MyDeclaration()
  if d and d.state == "sworn" and ns.Now() <= d.till then return k, d end
end

-- true, shrine key; or false and why not
function War.CanDeclare()
  if War.ActiveDeclaration() then return false, "You have already declared." end
  if War.RelicLost() then return false, "The Grail is in Horde hands. No declarations until it's home." end
  local _, d = War.MyDeclaration()
  if d and d.state == "failed" and d.failedDay == today() then
    return false, "Your last declaration went unfulfilled. You may declare again tomorrow."
  end
  local key = ns.Shrines.Here()
  if not key then return false, "Declarations are sworn at a wayshrine (stand within " .. R.SHRINE_RADIUS .. " yards)." end
  local st = ns.Shrines.State(key)
  if not st.active then return false, st.def.name .. " rests this season." end
  if st.desecrated then return false, st.def.name .. " is desecrated. It must be cleansed first." end
  return true, key
end

function War.Declare()
  local ok, key = War.CanDeclare()
  if not ok then return false, key end
  local t = ns.Now()
  ns.Data.Put("declarations", ns.NewId(), { who = ns.PlayerName(), at = t, till = t + R.DECLARE_MINUTES * 60, shrine = key, state = "sworn" })
  ns.Announce("You have declared at " .. R.SHRINE[key].name .. ": an honorable foe falls by your hand within " ..
    R.DECLARE_MINUTES .. " minutes.", 1, 0.85, 0.45, "horn")
  return true
end

local function settle(k, d, changes)
  local c = {}
  for f, v in pairs(d) do c[f] = v end
  for f, v in pairs(changes) do c[f] = v end
  ns.Data.Put("declarations", k, c)
end

-- A kill of mine: does it keep my declaration?
function War.OnDeclaredKill(name, honorable, mine)
  if not honorable then return end
  local k, d = War.ActiveDeclaration()
  if not k then return end
  if not (mine or (R.KILL_CREDIT ~= "blow" and War.Fought(name))) then return end
  local me = ns.PlayerName()
  local names = {}
  if ns.Witness then for _, w in ipairs(ns.Witness.Nearby()) do names[#names + 1] = w.name end end
  local mins = math.max(1, math.ceil((ns.Now() - d.at) / 60))
  settle(k, d, { state = "won", foe = name, wonAt = ns.Now(), witnesses = names })
  ns.Grace.Earn("declared", k, name)
  ns.Announce("Your declaration is kept: " .. name .. " has fallen.", 1, 0.9, 0.55, "holy")
  ns.Data.Chronicle("declaration", me .. " declared at " .. R.SHRINE[d.shrine].name .. " and kept their word: " .. name ..
    " fell by their hand in " .. zone() .. " within " .. mins .. " minutes, witnessed by the Order" ..
    (#names > 0 and (" and " .. table.concat(names, ", ")) or "") .. ".")
end
ns.On("KILL", function(name, honorable, mine) ns.Try("War.OnDeclaredKill", War.OnDeclaredKill, name, honorable, mine) end)

-- A declaration kept a moment ago, for this foe? (it makes the kill a witnessed one)
function War.DeclaredWitness(foe)
  local _, d = War.MyDeclaration()
  if d and d.state == "won" and d.foe and ns.SameName(d.foe, foe) and ns.Now() - (d.wonAt or 0) < 30 then
    return "the Order (declared at " .. R.SHRINE[d.shrine].name .. ")"
  end
end

function War.CheckDeclaration()
  local k, d = War.MyDeclaration()
  if d and d.state == "sworn" and ns.Now() > d.till then
    settle(k, d, { state = "failed", failedDay = today() })
    ns.Fire("DEED", "undeclared", k)
    ns.Announce("Your declaration went unfulfilled. You may declare again tomorrow.", 1, 0.6, 0.3, "warn")
  end
end

ns.On("DATA_READY", function()
  ns.Try("War.CheckDeclaration", War.CheckDeclaration)
  if C_Timer then C_Timer.NewTicker(15, function() ns.Try("War.CheckDeclaration", War.CheckDeclaration) end) end
end)

-- a brother or sister declares: everyone hears it
ns.On("ROW_ARRIVED", function(coll, key)
  if coll ~= "declarations" then return end
  local d = ns.Data.Get("declarations", key)
  if not d or ns.SameName(d.who, ns.PlayerName()) or not R.SHRINE[d.shrine or ""] then return end
  local t = ns.Now()
  if d.state == "sworn" and t - (d.at or 0) < 120 then
    ns.Announce(ns.Name(d.who) .. " has declared at " .. R.SHRINE[d.shrine].name .. ": an honorable foe falls by their hand within " ..
      R.DECLARE_MINUTES .. " minutes.", 0.95, 0.8, 0.45, "horn")
  elseif d.state == "won" and t - (d.wonAt or 0) < 120 then
    ns.Announce(ns.Name(d.who) .. " has kept their declaration: " .. tostring(d.foe) .. " has fallen.", 1, 0.9, 0.55, "chime")
  end
end)

----------------------------------------------------------------------
-- Bearing the Relic pays a little: each R.RELIC_BEAR_MINUTES carried in the open world earns Grace
-- (not in an instance, a city or an inn, and not dead).
----------------------------------------------------------------------
function War.BearTick()
  local rel = War.Relic()
  if rel.state ~= "borne" or not ns.SameName(rel.bearer or "", ns.PlayerName()) then return end
  if IsInInstance then local ok, inst = pcall(IsInInstance); if ok and inst == true then return end end
  if IsResting then local ok, rest = pcall(IsResting); if ok and rest == true then return end end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
  ns.char.relicMinutes = (ns.char.relicMinutes or 0) + 1
  if ns.char.relicMinutes >= R.RELIC_BEAR_MINUTES then
    ns.char.relicMinutes = 0
    if ns.Grace.Earn("relicborne", "relic", R.RELIC_NAME) then
      ns.Print("An hour bearing " .. R.RELIC_NAME .. " in the field: Grace earned.")
    end
  end
end

-- The Grail's light. The bearer's shard marks the Grace they earn against the Horde (Grace.Earn); every other shard
-- adds up the week's and writes its own member's share in one row, now and then, never one for each deed.
function War.IBearGrail()
  local rel = War.Relic()
  return rel.state == "borne" and ns.SameName(rel.bearer or "", ns.PlayerName())
end
function War.GrailLight()
  local n, me, wk, who = 0, ns.PlayerName(), ns.Week(), nil
  local used = {}
  for _, d, rec in ns.Data.Each("grace") do
    if d.grail == true and R.GRAIL_DEEDS[d.src] and ns.Week(d.at) == wk and not ns.SameName(d.who, me) and ns.SameName(rec.b, d.who) then
      local def, k = R.SOURCES[d.src], ns.NameKey(d.who) .. d.src
      used[k] = (used[k] or 0) + 1
      if used[k] <= (def.cap or 99) then n = n + def.pts; who = d.who end
    end
  end
  return math.min(R.GRAIL_SHARE, n), who
end
local function lightKey() return "grail#" .. ns.Week() .. "#" .. ns.NameKey(ns.PlayerName()) end
function War.MyGrailLight() local d = ns.Data.Get("grace", lightKey()); return d and d.pts or 0 end
function War.TakeLight()
  if not ns.Data.Ready() or not ns.IsGuildmate(ns.PlayerName()) then return end
  local n, who = War.GrailLight()
  if n <= War.MyGrailLight() then return end
  if ns.Data.Put("grace", lightKey(), { who = ns.PlayerName(), src = "grailshare", pts = n, at = ns.Now(), note = "through " .. ns.Name(who) }) then
    ns.Print("|cffe8d27aThe Grail's light reaches you|r through " .. ns.Name(who) .. ": " .. n .. " of " .. R.GRAIL_SHARE .. " Grace this week.")
  end
end

ns.On("DATA_READY", function()
  if C_Timer then
    C_Timer.NewTicker(60, function() ns.Try("War.BearTick", War.BearTick) end)
    C_Timer.NewTicker(900, function() ns.Try("War.TakeLight", War.TakeLight) end)
    C_Timer.After(240, function() ns.Try("War.TakeLight", War.TakeLight) end)
  end
  -- while it's lost, say so at every login
  local rel = War.Relic()
  if rel.state == "lost" and C_Timer then
    C_Timer.After(8, function()
      ns.Announce(R.RELIC_NAME .. " is in Horde hands" .. (rel.takenBy and (", carried by " .. rel.takenBy) or "") ..
        ". Every shrine is dark and the Order's Grace counts half until it's home.", 1, 0.3, 0.25, "horn")
    end)
  end
end)

----------------------------------------------------------------------
-- Seeking the Grail where it fell: an honorable kill in that zone and a run of its nearest dungeon,
-- by any members. Whoever completes the second part brings it home.
----------------------------------------------------------------------
-- { zone, dungeons, kill = row, dungeon = row } while the Grail is lost, else nil
function War.GrailQuest()
  local rel = War.Relic()
  if rel.state ~= "lost" then return nil end
  local since = War.LastLossStart() or rel.at or 0
  local z = rel.fellZone or rel.zone
  -- an older row may hold "Sub-zone, Zone": the zone is the last part
  if z and not rel.fellZone then z = z:match(",%s*([^,]+)$") or z end
  local q = { zone = z, dungeons = z and R.GRAIL_DUNGEON[z] or nil }
  for _, d in ns.Data.Each("grailquest") do
    if (d.at or 0) >= since and (not q[d.part] or d.at < q[d.part].at) then q[d.part] = d end
  end
  return q
end

local function bringHome(how)
  local rel = War.Relic()
  if rel.state ~= "lost" then return end
  local me = ns.PlayerName()
  ns.Data.Put("relic", "relic", { state = "kept", recoveredBy = me, takenBy = rel.takenBy or "the Horde", how = how, at = ns.Now(),
    losses = relicLosses("close") })
  ns.Grace.Earn("relic", "relic", how)
  ns.Announce("The Grail is found where it fell, and brought home!", 1, 0.9, 0.55, "holy")
  ns.Data.Chronicle("relic", "The Order sought " .. R.RELIC_NAME .. " in " .. tostring(rel.zone) .. ", and " .. me .. " brought it home.")
end

-- If both parts are done and I did one of them, I bring it home (the other may have reached me late).
function War.CheckGrailQuest()
  local q = War.GrailQuest()
  if not q or not q.kill or not q.dungeon then return end
  local me = ns.PlayerName()
  if ns.SameName(q.kill.who, me) or ns.SameName(q.dungeon.who, me) then bringHome("sought") end
end

local function seek(part, note)
  local q = War.GrailQuest()
  if not q or q[part] then return end
  local me = ns.PlayerName()
  ns.Data.Put("grailquest", ns.NewId(), { who = me, part = part, zone = q.zone, note = note, at = ns.Now() })
  ns.Grace.Earn("grailsought", part, note)
  local other = part == "kill" and "dungeon" or "kill"
  if q[other] then
    War.CheckGrailQuest()
  else
    ns.Announce("You seek the Grail: " .. (part == "kill" and ("an honorable kill in " .. q.zone) or ("a run of " .. note)) ..
      ". Still needed: " .. (other == "kill" and ("an honorable kill in " .. q.zone) or
      ("a run of " .. table.concat(q.dungeons or { "the nearest dungeon" }, " or "))) .. ".", 1, 0.85, 0.45, "chime")
  end
end
War._Seek = seek

-- an honorable kill, credited to me, in the zone where it fell
ns.On("KILL", function(name, honorable, mine)
  if not honorable then return end
  local q = War.GrailQuest()
  if not q or not q.zone or q.kill or mainZone() ~= q.zone then return end
  if not (mine or (R.KILL_CREDIT ~= "blow" and War.Fought(name))) then return end
  ns.Try("War.seek", seek, "kill", name)
end)

-- one with no name counts too; and one that proved to be mine a moment later
ns.On("UNNAMED_KILL", function()
  local q = War.GrailQuest()
  if q and q.zone and not q.kill and mainZone() == q.zone then ns.Try("War.seek", seek, "kill", "an honorable kill") end
end)
ns.On("KILL_CLAIMED", function(name)
  ns.Try("War.OnDeclaredKill", War.OnDeclaredKill, name, true, true)
  local q = War.GrailQuest()
  if q and q.zone and not q.kill and mainZone() == q.zone then ns.Try("War.seek", seek, "kill", name) end
end)

-- a run of the nearest dungeon: inside it for R.GRAIL_DUNGEON_MINUTES
local inside -- { name, since }
function War.DungeonTick()
  local q = War.GrailQuest()
  if not q or q.dungeon or not q.dungeons then inside = nil; return end
  if not GetInstanceInfo then return end
  local ok, name, itype = pcall(GetInstanceInfo)
  if not ok or itype ~= "party" or type(name) ~= "string" or ns.IsSecret(name) then inside = nil; return end
  local match
  for _, dn in ipairs(q.dungeons) do if dn:lower() == name:lower() then match = dn end end
  if not match then inside = nil; return end
  if not inside or inside.name ~= match then
    inside = { name = match, since = ns.Now() }
    ns.Print("You seek the Grail in " .. match .. ". Stay " .. R.GRAIL_DUNGEON_MINUTES .. " minutes.")
    return
  end
  if ns.Now() - inside.since >= R.GRAIL_DUNGEON_MINUTES * 60 then
    inside = nil
    ns.Try("War.seek", seek, "dungeon", match)
  end
end

ns.On("DATA_READY", function()
  if C_Timer then C_Timer.NewTicker(30, function() ns.Try("War.DungeonTick", War.DungeonTick) end) end
  ns.Try("War.CheckGrailQuest", War.CheckGrailQuest)
end)

ns.On("ROW_ARRIVED", function(coll, key)
  if coll ~= "grailquest" then return end
  local d = ns.Data.Get("grailquest", key)
  if not d or ns.SameName(d.who, ns.PlayerName()) then return end
  if ns.Now() - (d.at or 0) < 300 then
    ns.Announce(ns.Name(d.who) .. " seeks the Grail: " .. (d.part == "kill" and ("an honorable kill in " .. tostring(d.zone))
      or ("a run of " .. tostring(d.note))) .. ".", 0.95, 0.85, 0.5, "chime")
  end
  ns.Try("War.CheckGrailQuest", War.CheckGrailQuest)
end)
