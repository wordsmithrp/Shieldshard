-- Shieldshard: the tally. What every member does, counted in full: past the weekly Grace cap, and with no
-- Grace of its own. One row per member per week, so a busy night is one message, not a hundred:
--   { who, wk, at, k = kills by zone, counted once for the Order; z = my kills by zone, shared or not;
--     c = deeds by source; f = foes slain, by name; d = deaths to the Horde }
-- "World PvP" is an honorable kill in the open world: no battlegrounds, no dungeons.
-- A death to the Horde is a row of its own ("falls"): who fell, to whom and where.
local ADDON, ns = ...
local R = ns.Rules

local Tally = {}
ns.Tally = Tally

local MAPS = { "k", "z", "c", "f" }

local function key(who, wk) return ns.NameKey(who) .. "#" .. tostring(wk) end
local function num(v) return type(v) == "number" and v == v and v > 0 and math.floor(v) or 0 end

-- What I have counted and not yet written: { [week] = { k = {}, ... } } (kept through a logout)
local function pending(wk)
  ns.char.tally = ns.char.tally or {}
  local id = tostring(wk or ns.Week())
  local p = ns.char.tally[id]
  if not p then p = { k = {}, z = {}, c = {}, f = {}, d = 0 }; ns.char.tally[id] = p end
  return p
end

local cache
local function dirty() cache = nil end
function Tally.Add(map, name, n)
  if not ns.char or type(name) ~= "string" or name == "" then return end
  local p = pending()
  p[map][name] = (p[map][name] or 0) + (n or 1)
  dirty()
end

ns.On("DEED", function(src, ref, note, n)
  local def = R.SOURCES[src]
  if def and def.kind == "offering" then return end
  Tally.Add("c", src, n)
end)

local function add(a, b)
  for _, m in ipairs(MAPS) do
    a[m] = a[m] or {}
    for name, n in pairs(type(b[m]) == "table" and b[m] or {}) do
      if type(name) == "string" and num(n) > 0 then a[m][name] = num(a[m][name]) + num(n) end
    end
  end
  a.d = num(a.d) + num(b.d)
  return a
end
Tally._Add = add

-- Only the foes met most are kept by name, so a row stays small.
local function trim(row)
  local list = {}
  for name, n in pairs(row.f) do list[#list + 1] = { name, n } end
  if #list <= 25 then return end
  table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  row.f = {}
  for i = 1, 25 do row.f[list[i][1]] = list[i][2] end
end

-- Write what I've counted. Not in a fight; a few minutes late is soon enough.
function Tally.Flush()
  if not ns.Data.Ready() or not ns.char or not ns.char.tally or (InCombatLockdown and InCombatLockdown()) then return 0 end
  local me, wrote = ns.PlayerName(), 0
  if not ns.IsGuildmate(me) then return 0 end
  for id, p in pairs(ns.char.tally) do
    local wk = tonumber(id)
    local some = p.d > 0
    for _, m in ipairs(MAPS) do if next(p[m]) then some = true end end
    if wk and some then
      local row = add(add({}, ns.Data.Get("tally", key(me, wk)) or {}), p)
      row.who, row.wk, row.at = me, wk, ns.WeekStart(wk)
      trim(row)
      if ns.Data.Put("tally", key(me, wk), row) then ns.char.tally[id] = nil; wrote = wrote + 1 end
    elseif not some then ns.char.tally[id] = nil end
  end
  return wrote
end

-- My weeks older than R.TALLY_WEEKS go into one row for all time ("<me>#all", covering weeks from..upto).
function Tally.RollUp()
  if not ns.Data.Ready() then return 0 end
  local me, last = ns.PlayerName(), ns.Week() - R.TALLY_WEEKS
  local all = ns.Data.Get("tally", key(me, "all"))
  local old, row = {}, nil
  for k, d in ns.Data.Each("tally") do
    if ns.SameName(d.who, me) and type(d.wk) == "number" and d.wk <= last then old[#old + 1] = { k, d } end
  end
  if #old == 0 then return 0 end
  row = add({}, all or {})
  row.who, row.from, row.upto = me, all and all.from, all and all.upto
  local n = 0
  for _, o in ipairs(old) do
    local d = o[2]
    -- a week already rolled up (a guildmate still held the old row) isn't counted twice
    if not row.upto or d.wk > row.upto then
      add(row, d)
      row.from = math.min(row.from or d.wk, d.wk)
      n = n + 1
    end
  end
  for _, o in ipairs(old) do row.top = math.max(row.top or 0, o[2].wk) end
  row.upto, row.top = math.max(row.upto or 0, row.top), nil
  trim(row)
  if n == 0 or ns.Data.Put("tally", key(me, "all"), row) then
    for _, o in ipairs(old) do ns.Data.Raw("tally")[o[1]] = nil end -- every shard lets these go by age
  end
  return n
end

----------------------------------------------------------------------
-- Kills. Every player near a kill gets its honor, so when several of us share one, the shards agree on who
-- counts it for the Order: whoever landed the blow, or else the first by name of those who fought.
----------------------------------------------------------------------
local claims = {} -- foe key -> { t, zone, name, me = bool, blow = bool, others = { [name] = blow } }

local function claim(foe)
  local k = ns.NameKey(foe)
  local c = claims[k]
  if not c or ns.Now() - c.t > 12 then c = { t = ns.Now(), name = foe, others = {} }; claims[k] = c end
  return c
end

local function nearNames()
  local out = {}
  for _, w in ipairs(ns.Witness.Nearby()) do out[#out + 1] = w.name end
  return out
end

local function myBlow(foe)
  for _, lk in ipairs(ns.char.lastKills or {}) do
    if lk.mine and ns.SameName(lk.name, foe) and ns.Now() - (lk.at or 0) <= 12 then return true end
  end
  return false
end

function Tally.OnKill(foe)
  if not ns.War.InWorld() then return end
  local mine = myBlow(foe)
  if not mine and not ns.War.Fought(foe) then return end -- near it, not in it
  local c = claim(foe)
  if c.me then return end
  c.me, c.zone = true, ns.War.MainZone()
  Tally.Add("z", c.zone)
  ns.Comm.ToNames({ op = "K", n = foe, b = mine or nil }, nearNames())
  local function settle()
    if claims[ns.NameKey(foe)] == c then claims[ns.NameKey(foe)] = nil end
    local blow = myBlow(foe)
    local count = true
    for name, theirs in pairs(c.others) do
      if theirs and not blow then count = false end
      if not theirs and not blow and ns.NameKey(name) < ns.NameKey(ns.PlayerName()) then count = false end
    end
    if count then Tally.Add("k", c.zone); Tally.Add("f", ns.Name(foe)) end
    ns.Fire("ORDER_KILL", c.zone, count, c.t)
  end
  if C_Timer then
    -- the killing blow is known a moment after the honor: tell the others if it was mine
    if not mine then C_Timer.After(3, function() if myBlow(foe) then ns.Comm.ToNames({ op = "K", n = foe, b = true }, nearNames()) end end) end
    C_Timer.After(7, function() ns.Try("Tally.settle", settle) end)
  else settle() end
end
ns.On("HONORABLE_KILL", function(foe) ns.Try("Tally.OnKill", Tally.OnKill, foe) end)

ns.On("KILL_CLAIMED", function(foe) ns.Try("Tally.OnKill", Tally.OnKill, foe) end)

-- A kill with no name can't be matched to a guildmate's by the foe, only by the moment. If a guildmate beside
-- me told of a kill then, it is taken for the same one: the Order's count may miss one, but never invents one.
local told = {} -- { from, t, named }
function Tally.OnUnnamed()
  if not ns.War.InWorld() then return end
  local z, t0 = ns.War.MainZone(), ns.Now()
  Tally.Add("z", z)
  ns.Comm.ToNames({ op = "K", n = "?" }, nearNames())
  local function settle()
    for _, x in ipairs(told) do
      if math.abs(x.t - t0) <= 5 and (x.named or ns.NameKey(x.from) < ns.NameKey(ns.PlayerName())) then ns.Fire("ORDER_KILL", z, false, t0); return end
    end
    Tally.Add("k", z)
    ns.Fire("ORDER_KILL", z, true, t0)
  end
  if C_Timer then C_Timer.After(7, function() ns.Try("Tally.settle", settle) end) else settle() end
end
ns.On("UNNAMED_KILL", function() ns.Try("Tally.OnUnnamed", Tally.OnUnnamed) end)

ns.Comm.NEAR.K = function(sender, msg)
  if type(msg.n) ~= "string" or msg.n == "" then return end
  table.insert(told, 1, { from = ns.Name(sender), t = ns.Now(), named = msg.n ~= "?" })
  while #told > 30 do table.remove(told) end
  if msg.n == "?" then return end
  local c = claim(ns.Clean(msg.n, 80))
  c.others[ns.Name(sender)] = msg.b == true or c.others[ns.Name(sender)] or false
end

----------------------------------------------------------------------
-- Deaths to the Horde
----------------------------------------------------------------------
-- Was I at a rite or a gathering when I fell?
local function gathering(o)
  if o.rite then return true end
  if #ns.Witness.Nearby() == 0 then return false end
  for _, c in ipairs(ns.Herald.Calls(1)) do
    if (c.d.kind == "feast" or c.d.kind == "vigilnight") and o.at - (c.d.at or 0) >= 0 and o.at - (c.d.at or 0) < 3600 then return true end
  end
  return false
end

function Tally.OnSlain(foe, o)
  local me = ns.PlayerName()
  local p = pending()
  p.d = p.d + 1
  dirty()
  local f = ns.War.Foe(foe)
  -- slain twice by the same foe within the hour
  for _, d in ns.Data.Each("falls") do
    if ns.SameName(d.who, me) and ns.SameName(d.foe, foe) and math.abs(o.at - d.at) < 3600 then ns.Fire("LAUREL", "twiceslain"); break end
  end
  ns.Data.Put("falls", ns.NewId(), { who = me, foe = ns.Name(foe), guild = f and f.guild, zone = o.fellZone or "", sub = o.sub or "",
    at = o.at, rank = ns.RankStep(me), grail = o.grail and true or nil, feast = gathering(o) or nil })
end
ns.On("SLAIN", function(foe, o) ns.Try("Tally.OnSlain", Tally.OnSlain, foe, o) end)

----------------------------------------------------------------------
-- Reading. Everything is worked out once and reused until the record changes.
----------------------------------------------------------------------
ns.On("DATA_CHANGED", function(coll)
  if coll == nil or coll == "tally" or coll == "grace" or coll == "falls" then dirty() end
end)

-- { [name key] = { name, months = { [month] = { c, z, k, d } }, all = row or nil, weeks = { [wk] = row } } }
local function gather()
  if cache and ns.Now() - cache.at < 60 then return cache.m end
  local m, me = {}, ns.PlayerName()
  local function of(name)
    local k = ns.NameKey(name)
    m[k] = m[k] or { name = ns.Name(name), months = {}, weeks = {}, grace = {} }
    return m[k]
  end
  local function week(x, wk, d)
    x.weeks[wk] = add(x.weeks[wk] or {}, d)
    local mo = ns.Grace.MonthOfWeek(wk)
    x.months[mo] = add(x.months[mo] or {}, d)
  end
  for _, d in ns.Data.Each("tally") do
    if type(d.who) == "string" then
      if type(d.wk) == "number" then week(of(d.who), d.wk, d) elseif type(d.upto) == "number" then of(d.who).all = d end
    end
  end
  -- a week already rolled up may still be held by a shard that hasn't let it go
  for _, x in pairs(m) do
    if x.all then
      x.months = {}
      for wk, w in pairs(x.weeks) do
        if wk <= x.all.upto then x.weeks[wk] = nil
        else local mo = ns.Grace.MonthOfWeek(wk); x.months[mo] = add(x.months[mo] or {}, w) end
      end
    end
  end
  for id, p in pairs(ns.char and ns.char.tally or {}) do if tonumber(id) then week(of(me), tonumber(id), p) end end
  -- deeds from before the tally, or from an older shard, stand in the Grace record: a month counts whichever
  -- is greater, so nothing is lost and nothing is counted twice
  for _, d in ns.Data.Each("grace") do
    if type(d.who) == "string" then
      local mo, srcs
      if d.src == "ledger" then mo, srcs = d.month, type(d.srcs) == "table" and d.srcs or {}
      else mo, srcs = ns.Grace.MonthOfWeek(ns.Week(d.at or 0)), { [d.src or "?"] = 1 } end
      local x = of(d.who)
      x.grace[mo] = x.grace[mo] or {}
      for s, n in pairs(srcs) do x.grace[mo][s] = (x.grace[mo][s] or 0) + num(n) end
    end
  end
  cache = { at = ns.Now(), m = m }
  return m
end
Tally.Gather = gather

local function monthsBack(n)
  local out, y, mo = {}, tonumber(date("!%Y", ns.Grace.WeekStart(ns.Week()))), tonumber(date("!%m", ns.Grace.WeekStart(ns.Week())))
  for _ = 1, n do
    out[("%04d-%02d"):format(y, mo)] = true
    mo = mo - 1
    if mo == 0 then y, mo = y - 1, 12 end
  end
  return out
end
Tally.MonthsBack = monthsBack

local function valueIn(row, src)
  if not row then return 0 end
  if src == "fallen" then return num(row.d) end
  local z = src:match("^zone:(.+)$")
  if z then return num(row.z and row.z[z]) end
  return num(row.c and row.c[src])
end

-- How much of a deed a member has done. when: "month" | "season" | "all"
function Tally.Count(x, src, when)
  if type(src) == "table" then
    local n = 0
    for _, s in ipairs(src) do n = n + Tally.Count(x, s, when) end
    return n
  end
  local want = when ~= "all" and monthsBack(when == "month" and 1 or R.SEASON_MONTHS) or nil
  local n, seen = 0, {}
  local function month(mo)
    if seen[mo] or (want and not want[mo]) then return end
    seen[mo] = true
    local rolled = x.all and x.all.from and mo >= ns.Grace.MonthOfWeek(x.all.from) and mo <= ns.Grace.MonthOfWeek(x.all.upto)
    local g = x.grace[mo] and num(x.grace[mo][src]) or 0
    -- a month partly rolled up can't be compared with the Grace record: the tally's word is taken
    n = n + (rolled and not want and valueIn(x.months[mo], src) or math.max(valueIn(x.months[mo], src), g))
  end
  for mo in pairs(x.months) do month(mo) end
  for mo in pairs(x.grace) do month(mo) end
  if not want then n = n + valueIn(x.all, src) end
  return n
end

-- Honorable kills of a member's own in the open world, since the count began.
function Tally.WorldKills(name)
  local x = gather()[ns.NameKey(name)]
  if not x then return 0 end
  local n = 0
  local function take(row) for _, k in pairs(row and type(row.z) == "table" and row.z or {}) do n = n + num(k) end end
  for _, row in pairs(x.months) do take(row) end
  take(x.all)
  return n
end

-- { { name, n } } for a deed, most first.
function Tally.Board(src, when)
  local out = {}
  for _, x in pairs(gather()) do
    if ns.IsGuildmate(x.name) then
      local n = Tally.Count(x, src, when)
      if n > 0 then out[#out + 1] = { name = x.name, n = n } end
    end
  end
  table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
  return out
end

-- The road this week: { { zone, kills, falls } }, bloodiest first; and the zone where the Order fell most.
function Tally.Road(wk)
  wk = wk or ns.Week()
  local zones = {}
  local function z(name) zones[name] = zones[name] or { zone = name, kills = 0, falls = 0 }; return zones[name] end
  local month = {}
  for _, x in pairs(gather()) do
    local w = x.weeks[wk]
    if w then for name, n in pairs(w.k or {}) do z(name).kills = z(name).kills + num(n) end end
    if w then month[ns.NameKey(x.name)] = true end
  end
  -- a member whose shard is too old to keep a tally still has their Grace for keeping the road
  for _, d in ns.Data.Each("grace") do
    if d.src == "road" and d.ref and ns.Week(d.at) == wk and not month[ns.NameKey(d.who)] then z(d.ref).kills = z(d.ref).kills + 1 end
  end
  for _, d in ns.Data.Each("falls") do
    if ns.Week(d.at) == wk and type(d.zone) == "string" and d.zone ~= "" then z(d.zone).falls = z(d.zone).falls + 1 end
  end
  local out, worst = {}, nil
  for _, v in pairs(zones) do out[#out + 1] = v end
  table.sort(out, function(a, b)
    if a.kills + a.falls ~= b.kills + b.falls then return a.kills + a.falls > b.kills + b.falls end
    return a.zone < b.zone
  end)
  for _, v in ipairs(out) do if v.falls > 0 and (not worst or v.falls > worst.falls) then worst = v end end
  return out, worst
end

ns.On("DATA_READY", function()
  if not C_Timer then return end
  C_Timer.After(60, function() ns.Try("Tally.RollUp", Tally.RollUp) end)
  C_Timer.NewTicker(240, function() ns.Try("Tally.Flush", Tally.Flush) end)
end)
