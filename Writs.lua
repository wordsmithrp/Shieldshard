-- Shieldshard: writs. One deed a day asked of the whole Order, under the seal of the Marshal of the Road or the
-- High Clerist. Row: writs["2026-12-24"] = { id, deed, place, count, scope, at, till, text, by, closed }.
--   * The key is the day it was issued (Eastern, like the week), so there is never more than one to a day.
--   * Once it is met, each member who lent a hand is given a little Grace by their own shard, and one of them
--     writes it in the Book. A writ no one met simply passes: nothing is recorded against anyone.
local ADDON, ns = ...
local R, Goals = ns.Rules, ns.Goals

local Writs = {}
ns.Writs = Writs

R.WRIT_HOURS = { 6, 12, 24 }
R.WRIT_TEXT = 160
R.AGE_DAYS.writs = 60
-- places the writ maker offers (where you stand, and wherever the Order fought this week, come first)
R.WRIT_ZONES = { "Alterac Mountains", "Arathi Highlands", "Ashenvale", "Badlands", "Blasted Lands", "Burning Steppes", "Darkshore", "Desolace",
  "Dun Morogh", "Duskwood", "Dustwallow Marsh", "Eastern Plaguelands", "Elwynn Forest", "Felwood", "Feralas", "Hillsbrad Foothills", "Loch Modan", "Redridge Mountains",
  "Searing Gorge", "Silithus", "Stonetalon Mountains", "Stranglethorn Vale", "Swamp of Sorrows", "Tanaris", "The Hinterlands",
  "Thousand Needles", "Un'Goro Crater", "Western Plaguelands", "Westfall", "Wetlands", "Winterspring" }

R.WRIT_DUNGEONS = { "Blackfathom Deeps", "Blackrock Depths", "Blackrock Spire", "Dire Maul", "Gnomeregan", "Maraudon", "Razorfen Downs",
  "Razorfen Kraul", "Scarlet Monastery", "Scholomance", "Shadowfang Keep", "Stratholme", "The Deadmines", "The Stockade", "The Temple of Atal'Hakkar",
  "Uldaman", "Wailing Caverns", "Zul'Farrak" }

function Writs.Day(t) t = t or ns.Now(); return date("!%Y-%m-%d", t + ns.EasternOffset(t)) end

-- The Marshal of the Road issues writs, and the High Clerist.
function Writs.MayIssue(name)
  return ns.IsHighClerist(name) or ns.Data.HoldsOffice(name, "marshal")
end

local function goalOf(d)
  return { id = d.id, deed = d.deed, place = d.place, count = d.count, scope = d.scope, from = d.at, till = d.till, closed = d.closed }
end
Writs.Goal = goalOf

-- What a receiving shard asks of a writ (Data.lua): the author holds the office, and the writ is a sound one.
function Writs.Valid(b, d, key)
  if not Writs.MayIssue(b) then return false end
  if key ~= Writs.Day(d.at) or d.at > ns.Now() + 600 then return false end
  if d.till - d.at > 24 * 3600 or d.till - d.at < 600 then return false end
  if #d.text > R.WRIT_TEXT or type(d.by) ~= "string" then return false end
  return Goals.Valid(goalOf(d))
end

function Writs.List()
  local out = {}
  for key, d in ns.Data.Each("writs") do out[#out + 1] = { key = key, d = d, g = goalOf(d) } end
  table.sort(out, function(a, b) return a.d.at > b.d.at end)
  return out
end

-- The writ that stands now, or was met today; and those gone by.
function Writs.Now()
  local w = Writs.List()[1]
  if not w or w.d.closed then return nil end
  if Goals.Open(w.g) then return w end
  return nil
end
function Writs.Past(most)
  local out, now = {}, Writs.Now()
  for _, w in ipairs(Writs.List()) do
    if not (now and w.key == now.key) and not w.d.closed and #out < (most or 30) then out[#out + 1] = w end
  end
  return out
end

-- Why no writ can be issued now, or nil.
function Writs.Blocked()
  if not Writs.MayIssue(ns.PlayerName()) then return "Only the Marshal of the Road and the High Clerist issue writs." end
  local now = Writs.Now()
  if now and not Goals.State(now.g).done then return "A writ already stands. Let it be answered, or let the hour pass." end
  local today = ns.Data.Get("writs", Writs.Day())
  if today and not today.closed then return "Today's writ has been issued. The next may be sealed tomorrow." end
end

-- spec = { deed, place, count, scope, hours, text }
function Writs.Issue(spec)
  local why = Writs.Blocked()
  if why then return false, why end
  local t = ns.Now()
  local d = { id = "w" .. ns.NewId(), deed = spec.deed, place = spec.place, count = spec.count, scope = spec.scope or "order",
    at = t, till = t + (spec.hours or 24) * 3600, text = ns.Clean(((spec.text or ""):gsub("[\r\n]+", " ")), R.WRIT_TEXT), by = ns.PlayerName() }
  if spec.place and (Goals.DEED[spec.deed or ""] or {}).single then d.count = 1 end
  if not Writs.Valid(d.by, d, Writs.Day(t)) then return false, "The shard can't seal that. Look again at the deed, the place and the count." end
  if not ns.Data.Put("writs", Writs.Day(t), d) then return false, "The shard could not seal the writ." end
  Goals.Soon(1)
  ns.Announce("A writ is sealed: " .. Goals.Title(goalOf(d)) .. ".", 0.95, 0.85, 0.5, "bell")
  return true
end

function Writs.Withdraw(key)
  local d = ns.Data.Get("writs", key)
  if not d or d.closed or not Writs.MayIssue(ns.PlayerName()) then return false, "Only the Marshal of the Road and the High Clerist withdraw a writ." end
  if Goals.State(goalOf(d)).done then return false, "It has been answered. What is done stands." end
  local c = {}
  for k, v in pairs(d) do c[k] = v end
  c.closed = ns.Now()
  return ns.Data.Put("writs", key, c)
end

----------------------------------------------------------------------
-- When a writ is met
----------------------------------------------------------------------
local function bookKey(id) return "writ#" .. id end
local function names(list)
  local out = {}
  for _, x in ipairs(list) do out[#out + 1] = x.who end
  table.sort(out)
  if #out > 8 then local more = #out - 8; while #out > 8 do table.remove(out) end; out[#out + 1] = more .. " more" end
  if #out < 2 then return out[1] or "the Order" end
  local last = table.remove(out)
  return table.concat(out, ", ") .. " and " .. last
end
Writs._Names = names

-- One of those who answered writes the Book: the first by name who is online; the next only if they don't.
local setToWrite = {}
local function writeBook(g, st)
  local key, me = bookKey(g.id), ns.PlayerName()
  if not st.mine or setToWrite[g.id] or ns.Data.Get("book", key) then return end
  local place, list = 0, {}
  for _, x in ipairs(st.by) do if ns.Online(x.who) or ns.SameName(x.who, me) then list[#list + 1] = ns.NameKey(x.who) end end
  table.sort(list)
  for i, k in ipairs(list) do if k == ns.NameKey(me) then place = i end end
  setToWrite[g.id] = true
  C_Timer.After(20 + (place - 1) * 45, function()
    setToWrite[g.id] = nil
    if ns.Data.Get("book", key) then return end
    local now = Goals.State(g)
    if not now.done then return end
    ns.Data.Put("book", key, { kind = "writ", who = me, at = now.last or ns.Now(),
      text = ns.Clean("The writ is answered: " .. Goals.Title(g) .. ". By the hand of " .. names(now.by) .. ".", 240) })
  end)
end

-- A Book entry for a writ may be written over only by another who answered it (two shards that missed each other).
function Writs.MayRewriteBook(b, key)
  local id = type(key) == "string" and key:match("^writ#(.+)$")
  if not id then return false end
  for _, w in ipairs(Writs.List()) do
    if w.d.id == id then
      for _, x in ipairs(Goals.State(w.g).by) do if ns.NameKey(x.who) == ns.NameKey(b) then return true end end
    end
  end
  return false
end

local function memory(id)
  ns.char.writs = ns.char.writs or {}
  local m = ns.char.writs[id]
  if not m then m = { at = ns.Now() }; ns.char.writs[id] = m end
  return m
end

local function done(g, st)
  local m = memory(g.id)
  if not m.seen then
    m.seen = true
    if g.scope == "each" then ns.Announce("You have answered the writ: " .. Goals.Title(g) .. ".", 1, 0.9, 0.55, "holy")
    elseif ns.Now() - (st.last or 0) < 900 then ns.Announce("The writ is answered: " .. Goals.Title(g) .. ".", 1, 0.9, 0.55, "holy")
    elseif st.mine or ns.Now() - g.till < 36 * 3600 then ns.Print("While you were away the writ was answered: " .. Goals.Title(g) .. ".") end
  end
  if st.mine and not m.paid then
    m.paid = true
    if not ns.Grace.Settled("answered", g.id, ns.PlayerName()) then
      local ok, why = ns.Grace.Earn("answered", g.id, Goals.Title(g))
      if ok then ns.Print("You lent your hand to it. The shard remembers.")
      elseif why == "capped" then ns.Print("You lent your hand to it. You have all the Grace writs give in a week; the deed stands without it.") end
    end
  end
  if g.scope == "each" then
    local key = bookKey(g.id) .. "#" .. ns.NameKey(ns.PlayerName())
    if st.mine and not ns.Data.Get("book", key) then
      ns.Data.Put("book", key, { kind = "writ", who = ns.PlayerName(), at = st.mine.at, text = ns.Clean(ns.PlayerName() .. " answered the writ: " .. Goals.Title(g) .. ".", 240) })
    end
  else writeBook(g, st) end
end

-- Word of how it goes, when my own deed moved it.
local function moved(g, st)
  if not st.mine or not Goals.Open(g) then return end
  local m = memory(g.id)
  local n = st.mine.n + st.mine.h
  if n > (m.told or 0) then
    m.told = n
    ns.Print("The writ: " .. Goals.Progress(g, st.n) .. ".")
  end
end

Goals.Source("writ", {
  each = function()
    local out = {}
    for _, w in ipairs(Writs.List()) do out[#out + 1] = w.g end
    return out
  end,
  done = done, moved = moved,
})

----------------------------------------------------------------------
-- Word of a new writ
----------------------------------------------------------------------
ns.On("ROW_ARRIVED", function(coll, key)
  if coll ~= "writs" then return end
  local d = ns.Data.Get("writs", key)
  if not d or ns.Now() - (d.closed or d.at) > 300 then return end
  local m = memory(d.id)
  if d.closed then
    if not m.gone then m.gone = true; ns.Print("The writ is withdrawn. Whatever was done for it was still well done.") end
    return
  end
  if m.heard then return end
  m.heard = true
  ns.Announce("A writ is issued: " .. Goals.Title(goalOf(d)) .. ".", 0.95, 0.85, 0.5, "bell")
  if d.text ~= "" then ns.Print("|cfff0e8d0" .. d.text .. "|r") end
end)
ns.On("DATA_READY", function()
  if not C_Timer then return end
  C_Timer.After(55, function()
    for id, m in pairs(ns.char.writs or {}) do if ns.Now() - (m.at or 0) > 70 * 86400 then ns.char.writs[id] = nil end end
    local w = Writs.Now()
    if not w then return end
    local st = Goals.State(w.g)
    if st.done then return end
    memory(w.d.id).heard = true
    ns.Print("|cffe8d27aToday's writ:|r " .. Goals.Title(w.g) .. ". " .. Goals.Progress(w.g, st.n) .. ". (/shard writ)")
  end)
end)

----------------------------------------------------------------------
-- What the road needs: writs drawn from what is true now. Each is { why, spec }.
----------------------------------------------------------------------
function Writs.Suggest()
  local out, me = {}, ns.PlayerName()
  local function add(title, why, spec) out[#out + 1] = { title = title, why = why, spec = spec } end
  local t = ns.Now()
  local grail = ns.War.Relic()
  if grail.state == "lost" and type(grail.fellZone) == "string" and grail.fellZone ~= "" then
    add("The Grail is lost", "It fell in " .. grail.fellZone .. ".", { deed = "kills", place = grail.fellZone, count = 3, hours = 24,
      text = "The Grail lies in Horde hands. Ride where it fell, and let them know we have not forgotten." })
  end
  if not ns.War.RelicLost() then
    local dark, fading = {}, nil
    for _, st in ipairs(ns.Shrines.All()) do
      if st.active and st.placed then
        if not st.lit then dark[#dark + 1] = st
        elseif st.fades and st.fades - t < 86400 and (not fading or st.fades < fading.fades) then fading = st end
      end
    end
    -- the desecrated first: they need two
    table.sort(dark, function(a, b)
      if (a.desecrated and 1 or 0) ~= (b.desecrated and 1 or 0) then return a.desecrated and true or false end
      return a.def.name < b.def.name
    end)
    for i = 1, math.min(3, #dark) do
      local st = dark[i]
      if st.desecrated then
        add(st.def.name .. " is desecrated", "It takes two to cleanse it.", { deed = "cleanse", place = st.key, count = 1, hours = 24,
          text = "Blood was spilled on holy ground. Let two go together, make it clean, and light the lamp again." })
      else
        add(st.def.name .. " is dark", "No lamp burns there.", { deed = "light", place = st.key, count = 1, hours = 24,
          text = "The lamp is out, and travelers pass it blind. Let it burn before the day turns." })
      end
    end
    if #dark == 0 and fading then
      add(fading.def.name .. " burns low", "Its lamp fades within the day.", { deed = "light", place = fading.key, count = 1, hours = 24,
        text = "The oil runs low. Tend the lamp before it gutters." })
    end
  end
  local _, worst = ns.Tally.Road()
  if worst then
    add("The Horde press " .. worst.zone, worst.falls .. (worst.falls == 1 and " of ours fell there this week." or " of ours fell there this week."),
      { deed = "kills", place = worst.zone, count = math.max(2, math.min(5, worst.falls)), hours = 24,
        text = "Our own have fallen on this road. Ride there together, and hold it." })
  end
  local debts = ns.War.OpenDebts()
  if #debts > 0 then
    add("A Blood Debt stands", #debts == 1 and "One of ours is still unanswered." or #debts .. " of ours are still unanswered.",
      { deed = "debt", count = 1, hours = 24, text = "One of our own fell, and the debt is unpaid. Find the one who owes it." })
  end
  local top, young = 0, nil
  for _, n in ipairs(ns.rosterList) do top = math.max(top, tonumber(ns.roster[n].level) or 0) end
  for _, n in ipairs(ns.rosterList) do
    local r = ns.roster[n]
    if (tonumber(r.level) or 0) > 0 and r.level <= top - R.LOWBIE_LEVELS and (not young or (r.online and not ns.roster[young].online)) then young = n end
  end
  if young then
    add(ns.Short(young) .. " is still learning the road", "Level " .. ns.roster[young].level .. (ns.roster[young].online and ", and in the world now." or "."),
      { deed = "ride", count = 30, hours = 24, text = "No Wayfarer should walk alone. Go and ride beside one who is still learning the road." })
  end
  -- for any night: three of these, a different three each day
  local any = {
    { "The road is long", "Honorable kills, on any road.", { deed = "kills", count = 2, text = "Wherever you ride tonight, let the road be safer for your passing." } },
    { "The bells will ring", "Vespers at six, Compline at nine.", { deed = "hours", count = 2, text = "Lay down your burdens for an hour. When the bells ring, kneel wherever you stand, and speak the Oath." } },
    { "We have been long apart", "A company of three.", { deed = "gather", count = 3, text = "A knight alone is only a traveler. Find your brothers and sisters, and ride together." } },
    { "Travelers need aid", "Those outside the Order.", { deed = "heal", count = 3, text = "Ask no one's name before you help them. She never did." } },
    { "The shrines stand waiting", "Three journeys among us.", { deed = "visit", count = 3, text = "Walk the old road again, and see that all is well along it." } },
    { "Swear it, and do it", "A declaration kept.", { deed = "declare", count = 1, text = "Stand at a consecrated shrine, say what you will do, and do it." } },
    { "Down into the dark", "Half an hour in any dungeon.", { deed = "delve", count = 30, text = "There is work below as well as above. Go down together, and come back together." } },
  }
  local from = ns.Hash(Writs.Day()) % #any
  for i = 0, 2 do local x = any[(from + i) % #any + 1]; x[3].hours = 24; add(x[1], x[2], x[3]) end
  return out
end

-- Places the maker offers for a deed: { { text, value } }
function Writs.Places(deed)
  local out = {}
  local kind = Goals.DEED[deed].place
  if kind == "shrine" then
    out[1] = { "Any shrine", "" }
    for _, st in ipairs(ns.Shrines.All()) do
      if st.active and st.placed then out[#out + 1] = { st.def.name .. "  |cff8a8a8a(" .. (st.desecrated and "desecrated" or st.lit and "lit" or "dark") .. ")|r", st.key } end
    end
  elseif kind == "dungeon" then
    out[1] = { "Any dungeon", "" }
    for _, d in ipairs(R.WRIT_DUNGEONS) do out[#out + 1] = { d, d } end
  elseif kind == "zone" then
    out[1] = { "Any road", "" }
    local seen = {}
    local here = ns.War.MainZone()
    if here ~= "" and ns.War.InWorld() then seen[here:lower()] = true; out[#out + 1] = { here .. "  |cff8a8a8a(where you stand)|r", here } end
    for _, z in ipairs((ns.Tally.Road())) do
      if not seen[z.zone:lower()] then seen[z.zone:lower()] = true; out[#out + 1] = { z.zone .. "  |cff8a8a8a(" .. z.kills .. " slain, " .. z.falls .. " fallen this week)|r", z.zone } end
    end
    for _, z in ipairs(R.WRIT_ZONES) do if not seen[z:lower()] then out[#out + 1] = { z, z } end end
  end
  return out
end
