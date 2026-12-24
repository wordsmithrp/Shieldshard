-- Shieldshard: the goal engine. A goal is a deed, a place, a count and a time to do it in. Writs are single
-- goals; whatever comes later (a campaign's chapters, a quest sworn, a penance the shard can check) gives the
-- engine its own goals through Goals.Source and is told when one is met.
--   goal = { id, deed, place = shrine key | zone | nil (anywhere), count, scope = "order" | "each", who = one member | nil,
--            from, till, closed }
--   * "order": everyone's deeds are added together. "each": every member meets it alone. `who`: only they can.
--   * Each shard keeps a short log of its own deeds and works out its total from that, so counting again never
--     counts twice, and a writ that reaches a member late still finds what they did since it was issued.
--   * One row per member per goal ("progress"): { goal, who, n, h, at }: n deeds counted, h deeds shared in that a
--     guildmate's shard counted, at = the last of them. A total is sent, never the deed itself.
--   * Lamps lit and debts settled are read from the records everyone already shares; they need no rows at all.
local ADDON, ns = ...
local R = ns.Rules

local Goals = {}
ns.Goals = Goals

R.GOAL_SEND_SECONDS = 60 -- between two rows for one goal, unless the deed completes it
R.GOAL_KEEP_DAYS = 14    -- a goal ended this long ago is no longer settled
R.AGE_DAYS.progress = 60
local LOG_DAYS, LOG_MOST = 40, 2000 -- a campaign's chapter may stand four weeks

local function num(v) return type(v) == "number" and v == v and v > 0 and math.floor(v) or 0 end
local function low(s) return type(s) == "string" and s:lower() or nil end

----------------------------------------------------------------------
-- The deeds a goal can ask. `least`, `most`, `step`, `start`: the count. `place`: what kind of place it can name.
--   `one`, `many`: how its count is read. `title(count, place)`: how it is asked.
--   `read`: counted from records the Order already shares ("lights", "debts"), so no rows are needed.
--   `single`: with a place named, it can only be asked once.
--   `peak`: the greatest number at one time, not a sum. `daily`: once a day for each place and member.
----------------------------------------------------------------------
local function some(n, one, many) return n == 1 and one or n .. " " .. many end
local function at(p) return p and " at " .. p:gsub("^The ", "the ") or "" end
local function within(p, any) return p and " in " .. p or any or "" end
Goals.GROUPS = { "War", "Faith", "Service", "Company" }
Goals.DEEDS = {
  { key = "kills", group = "War", name = "Win honorable kills", place = "zone", least = 1, most = 20, start = 3, one = "honorable kill", many = "honorable kills",
    title = function(n, p) return "Win " .. some(n, "an honorable kill", "honorable kills") .. within(p, " on any road") end },
  { key = "outnumbered", group = "War", name = "Win while outnumbered", place = "zone", least = 1, most = 6, start = 1, one = "fight won against the odds", many = "fights won against the odds",
    title = function(n, p) return "Win " .. some(n, "a fight", "fights") .. " while outnumbered" .. within(p) end },
  { key = "hold", group = "War", name = "Hold a shrine", place = "shrine", least = 1, most = 10, start = 2, one = "foe turned back", many = "foes turned back",
    title = function(n, p) return "Turn back " .. some(n, "a foe", "foes") .. at(p or "a shrine") end },
  { key = "debt", group = "War", name = "Settle a Blood Debt", least = 1, most = 5, start = 1, read = "debts", one = "Blood Debt settled", many = "Blood Debts settled",
    title = function(n) return "Settle " .. some(n, "a Blood Debt", "Blood Debts") end },
  { key = "slay", group = "War", name = "Slay a boss or creature", place = "name", least = 1, most = 20, start = 1, one = "slain", many = "slain",
    title = function(n, p) return "Slay " .. (n == 1 and (p or "a great beast") or n .. " " .. (p or "great beasts")) end },
  { key = "defend", group = "War", name = "Defend a traveler", place = "zone", least = 1, most = 6, start = 1, one = "traveler defended", many = "travelers defended",
    title = function(n, p) return "Defend " .. some(n, "a traveler", "travelers") .. " from the Horde" .. within(p) end },
  { key = "declare", group = "War", name = "Keep a declaration", least = 1, most = 5, start = 1, one = "declaration kept", many = "declarations kept",
    title = function(n) return "Swear and keep " .. some(n, "a declaration", "declarations") end },
  { key = "spare", group = "War", name = "Spare one who yields", least = 1, most = 5, start = 1, one = "foe spared", many = "foes spared",
    title = function(n) return "Spare " .. some(n, "a foe who yields", "foes who yield") end },
  { key = "light", group = "Faith", name = "Light a shrine", place = "shrine", least = 1, most = 6, start = 1, single = true, read = "lights", one = "shrine lit", many = "shrines lit",
    title = function(n, p) return p and "Light " .. p:gsub("^The ", "the ") or "Light " .. some(n, "a shrine", "shrines") end },
  { key = "cleanse", group = "Faith", name = "Cleanse a shrine", place = "shrine", least = 1, most = 3, start = 1, single = true, read = "lights", one = "shrine cleansed", many = "shrines cleansed",
    title = function(n, p) return "Cleanse " .. (p and p:gsub("^The ", "the ") or some(n, "a desecrated shrine", "desecrated shrines")) end },
  { key = "pray", group = "Faith", name = "Pray at a shrine", place = "shrine", least = 1, most = 12, start = 2, daily = true, one = "prayer spoken", many = "prayers spoken",
    title = function(n, p) return "Speak the Oath" .. at(p or "our shrines") .. (n > 1 and ", " .. n .. " prayers in all" or "") end },
  { key = "hours", group = "Faith", name = "Keep the hours", least = 1, most = 12, start = 2, one = "hour kept", many = "hours kept",
    title = function(n) return "Keep Vespers or Compline" .. (n > 1 and ", " .. n .. " times in all" or "") end },
  { key = "mark", group = "Faith", name = "Earn a pilgrim's mark", least = 1, most = 6, start = 1, one = "mark earned", many = "marks earned",
    title = function(n) return "Earn " .. some(n, "a pilgrim's mark", "pilgrim's marks") end },
  { key = "visit", group = "Faith", name = "Journey to a shrine", place = "shrine", least = 1, most = 12, start = 3, daily = true, one = "journey made", many = "journeys made",
    title = function(n, p) return "Journey to " .. (p and p:gsub("^The ", "the ") or "our shrines") .. (n > 1 and ", " .. n .. " journeys in all" or "") end },
  { key = "ride", group = "Service", name = "Ride with the young", least = 15, most = 120, step = 15, start = 30, minutes = true, one = "minute ridden", many = "minutes ridden",
    title = function(n) return "Ride " .. n .. " minutes beside a lower-level member" end },
  { key = "raise", group = "Service", name = "Raise the fallen", least = 1, most = 10, start = 2, one = "raised", many = "raised",
    title = function(n) return "Raise " .. some(n, "a fallen brother or sister", "fallen brothers or sisters") end },
  { key = "heal", group = "Service", name = "Aid travelers", place = "zone", least = 1, most = 12, start = 3, one = "traveler aided", many = "travelers aided",
    title = function(n, p) return "Heal or bless " .. some(n, "a traveler", "travelers") .. " outside the Order" .. within(p) end },
  { key = "equip", group = "Service", name = "Equip a Wayfarer", least = 1, most = 4, start = 1, one = "Wayfarer equipped", many = "Wayfarers equipped",
    title = function(n) return "Equip " .. some(n, "a Wayfarer", "Wayfarers") .. " by your own hand" end },
  { key = "gather", group = "Company", name = "Ride as a company", place = "zone", least = 2, most = 10, start = 3, peak = true, one = "together", many = "together",
    title = function(n, p) return "Ride as a company of " .. n .. within(p) end },
  { key = "page", group = "Company", name = "Open hidden pages", least = 1, most = 6, start = 1, one = "page opened", many = "pages opened",
    title = function(n) return "Open " .. some(n, "a hidden page", "hidden pages") end },
  { key = "delve", group = "Company", name = "Go down into a dungeon", place = "dungeon", least = 15, most = 120, step = 15, start = 30, minutes = true, one = "minute below", many = "minutes below",
    title = function(n, p) return "Spend " .. n .. " minutes" .. within(p, " in any dungeon") end },
}
Goals.DEED = {}
for _, d in ipairs(Goals.DEEDS) do d.step = d.step or 1; Goals.DEED[d.key] = d end

function Goals.PlaceName(g)
  if not g.place then return nil end
  if Goals.DEED[g.deed].place == "shrine" then
    local s = R.SHRINE[g.place]
    return s and s.name or "a shrine of the Order"
  end
  return g.place
end

-- "Win 3 honorable kills in Hillsbrad Foothills"
function Goals.Title(g) local s = Goals.DEED[g.deed].title(g.count, Goals.PlaceName(g)); return s end
function Goals.Progress(g, n)
  local def = Goals.DEED[g.deed]
  return math.min(num(n), g.count) .. " of " .. g.count .. " " .. (g.count == 1 and def.one or def.many)
end

-- Is this a goal the engine can keep? (what a receiving shard checks before it trusts one)
function Goals.Valid(g)
  if type(g) ~= "table" or type(g.id) ~= "string" or g.id == "" or #g.id > 40 or g.id:find("#", 1, true) then return false end
  local def = Goals.DEED[g.deed or ""]
  if not def or type(g.count) ~= "number" or g.count ~= math.floor(g.count) or g.count < def.least or g.count > def.most then return false end
  if g.scope ~= "order" and g.scope ~= "each" then return false end
  if g.place ~= nil and (not def.place or type(g.place) ~= "string" or g.place == "" or #g.place > 60) then return false end
  if def.place == "name" and not g.place then return false end
  if def.single and g.place and g.count ~= 1 then return false end
  if g.who ~= nil and type(g.who) ~= "string" then return false end
  return type(g.from) == "number" and type(g.till) == "number" and g.till > g.from
end

function Goals.ValidProgress(b, d, key)
  return ns.NameKey(b) == ns.NameKey(d.who) and key == d.goal .. "#" .. ns.NameKey(b)
    and d.n >= 0 and d.n <= 10000 and d.n == math.floor(d.n)
    and (d.h == nil or (type(d.h) == "number" and d.h >= 0 and d.h <= 10000 and d.h == math.floor(d.h)))
    and d.at <= ns.Now() + 3600
end

----------------------------------------------------------------------
-- Where goals come from. src = { each = function() -> list of goals, done = function(goal, state), moved = function(goal, state) }
----------------------------------------------------------------------
local sources = {}
function Goals.Source(name, src) sources[#sources + 1] = src; src.name = name end

local function isOpen(g, t) return not g.closed and g.from <= t and t <= g.till end
function Goals.Open(g) return isOpen(g, ns.Now()) end
local function forMe(g) return g.who == nil or ns.SameName(g.who, ns.PlayerName()) end

----------------------------------------------------------------------
-- My own deeds, as my shard saw them: { deed, place, at, n, own }. `own` = mine to count for the Order.
----------------------------------------------------------------------
local soon
function Goals.Note(deed, place, n, own, at)
  if not ns.char then return end
  local log = ns.char.goalLog or {}
  ns.char.goalLog = log
  if deed == "visit" then -- standing there isn't arriving again
    for i = #log, 1, -1 do
      local e = log[i]
      if e.deed == deed and e.place == low(place) then
        if ns.Now() - (e.still or e.at) < 600 then e.still = ns.Now(); return end
        break
      end
    end
  end
  log[#log + 1] = { deed = deed, place = low(place), n = n or 1, own = own and true or false, at = at or ns.Now() }
  local old = ns.Now() - LOG_DAYS * 86400
  while log[1] and (#log > LOG_MOST or log[1].at < old) do table.remove(log, 1) end
  soon(1)
end
ns.On("ORDER_KILL", function(zone, own, at) Goals.Note("kills", zone, 1, own, at) end)
ns.On("RODE_TOGETHER", function(minutes, elder) Goals.Note("ride", nil, minutes, elder) end)

-- When several of us share a deed, one shard counts it for the Order: the first by name of those near who carry
-- a shard that knows goals. The rest are counted among those who shared in it. At worst one goes uncounted.
local function first()
  local me = ns.NameKey(ns.PlayerName())
  for _, w in ipairs(ns.Witness.Nearby()) do
    local p = ns.Comm.peers[ns.Name(w.name)]
    if p and not ns.Comm.IsNewer("0.26.0", p.version) and ns.NameKey(w.name) < me then return false end
  end
  return true
end
-- Deeds the shard already notices, and where they are written: [source] = { deed, shared, place(ref) }
local function here() return ns.War.MainZone() end
local HEARD = {
  outnumbered = { "outnumbered", true, here }, defended = { "defend", true, here }, shrineheld = { "hold", true, function(ref) return ref end },
  yielded = { "spare", true }, declared = { "declare" }, prayed = { "hours" }, marked = { "mark" },
  raised = { "raise" }, healed = { "heal", false, here }, equipped = { "equip" },
}
ns.On("DEED", function(src, ref)
  local x = HEARD[src]
  if not x then return end
  Goals.Note(x[1], x[3] and x[3](ref) or nil, 1, not x[2] or first())
end)
ns.On("CREATURE_SLAIN", function(name) Goals.Note("slay", name, 1, first()) end)
ns.On("PAGE_FOUND", function() Goals.Note("page", nil, 1, true) end)
-- the Oath spoken to its end at a shrine, a lighting or a cleansing (call and response isn't a prayer)
ns.On("PRAYED", function(_, kind, shrine)
  local at = kind ~= "chorus" and (shrine or ns.Shrines.Here())
  if at then Goals.Note("pray", at, 1, true) end
end)

local below -- the dungeon I was in at the last look: { name, at }
function Goals.Look()
  if not ns.Data.Ready() or not ns.char then return end
  local t = ns.Now()
  -- a shrine reached (passing over it on a flight is no journey)
  if not (UnitOnTaxi and UnitOnTaxi("player")) then
    local at = ns.Shrines.Here()
    if at then Goals.Note("visit", at, 1, true) end
  end
  -- a company riding together, noted again when it grows, when the place changes, or every ten minutes
  if ns.War.InWorld() then
    local n, z = #ns.Witness.Nearby() + 1, here()
    local c = Goals.company
    if n >= 2 and z ~= "" and (not c or c.zone ~= z or n > c.n or t - c.at > 600) then
      Goals.company = { zone = z, n = n, at = t }
      Goals.Note("gather", z, n, true)
    end
  end
  -- minutes in a dungeon, five at a time
  local name
  if GetInstanceInfo then
    local ok, n, kind = pcall(GetInstanceInfo)
    if ok and kind == "party" and type(n) == "string" and not ns.IsSecret(n) then name = n end
  end
  if not name then below = nil
  elseif not below or below.name ~= name or t - below.at > 600 then below = { name = name, at = t }
  elseif t - below.at >= 300 then
    below.at = below.at + 300
    Goals.Note("delve", name, 5, first())
  end
end
ns.On("DATA_READY", function() C_Timer.NewTicker(20, function() ns.Try("Goals.Look", Goals.Look) end) end)

-- What my log says I did for a goal, up to `upto`: counted, shared, the last of them.
local function mine(g, upto)
  local n, h, last = 0, 0, nil
  local peak, daily, had = Goals.DEED[g.deed].peak, Goals.DEED[g.deed].daily, {}
  for _, e in ipairs(ns.char and ns.char.goalLog or {}) do
    if e.deed == g.deed and e.at >= g.from and e.at <= math.min(g.till, upto or g.till) and (g.place == nil or e.place == low(g.place))
      and not (daily and had[tostring(e.place) .. ns.Writs.Day(e.at)]) then
      if daily then had[tostring(e.place) .. ns.Writs.Day(e.at)] = true end
      if peak then if num(e.n) > n then n, last = num(e.n), e.at end
      else
        if e.own then n = n + num(e.n) else h = h + num(e.n) end
        last = math.max(last or 0, e.at)
      end
    end
  end
  return n, h, last
end

----------------------------------------------------------------------
-- How a goal stands: { n, done, by = { { who, n, h, at } }, mine = that of mine or nil, last }
----------------------------------------------------------------------
local function fromLights(g)
  local rows, seen, by = {}, {}, {}
  for key, d in ns.Data.Each("lights") do
    if d.at >= g.from and d.at <= g.till and (g.place == nil or d.shrine == g.place) and (g.deed ~= "cleanse" or d.reconsecrated) then rows[#rows + 1] = { key, d } end
  end
  table.sort(rows, function(a, b) if a[2].at ~= b[2].at then return a[2].at < b[2].at end return a[1] < b[1] end)
  local function add(who, shrine, at, counts)
    local k = ns.NameKey(who)
    if k == "" then return end
    local x = by[k] or { who = ns.Name(who), n = 0, h = 0, at = at, had = {} }
    by[k] = x
    if x.had[shrine] then return end
    x.had[shrine], x.at = true, math.max(x.at, at)
    if counts then x.n = x.n + 1 else x.h = x.h + 1 end
  end
  local total = 0
  for _, r in ipairs(rows) do
    local d = r[2]
    local what = g.deed == "cleanse" and r[1] or d.shrine -- the same shrine may need cleansing twice
    local first = not seen[what]
    -- once the count is met, a lamp lit afterwards is not part of it; nor is one already lit for this goal
    if g.scope == "each" or (first and total < g.count) then
      if first then seen[what] = true; total = total + 1 end
      add(d.who, what, d.at, true)
      if type(d.second) == "string" then add(d.second, what, d.at, false) end
    end
  end
  return by
end
-- each debt ends once, whoever settled it
local function fromDebts(g)
  local by = {}
  for _, d in ns.Data.Each("debtends") do
    if d.how == "settled" and d.at >= g.from and d.at <= g.till then
      local k = ns.NameKey(d.by)
      by[k] = by[k] or { who = ns.Name(d.by), n = 0, h = 0, at = d.at }
      by[k].n, by[k].at = by[k].n + 1, math.max(by[k].at, d.at)
    end
  end
  return by
end
local READ = { lights = fromLights, debts = fromDebts }
local function fromRows(g)
  local by, pre = {}, g.id .. "#"
  for key, d in ns.Data.Each("progress") do
    if d.goal == g.id and key:sub(1, #pre) == pre and d.at >= g.from and d.at <= g.till then
      by[ns.NameKey(d.who)] = { who = ns.Name(d.who), n = num(d.n), h = num(d.h), at = d.at }
    end
  end
  return by
end

function Goals.State(g)
  local st = { n = 0, by = {}, done = false }
  local def = Goals.DEED[g.deed]
  for k, x in pairs((READ[def.read or ""] or fromRows)(g)) do
    if ns.IsGuildmate(x.who) and (g.who == nil or ns.SameName(g.who, x.who)) and x.n + x.h > 0 then
      st.by[#st.by + 1] = x
      st.n = def.peak and math.max(st.n, x.n) or st.n + x.n
      st.last = math.max(st.last or 0, x.at)
      if k == ns.NameKey(ns.PlayerName()) then st.mine = x end
    end
  end
  table.sort(st.by, function(a, b)
    if a.n ~= b.n then return a.n > b.n end
    if a.h ~= b.h then return a.h > b.h end
    return a.who < b.who
  end)
  if g.scope == "each" then
    -- alone, a deed shared in counts as fully as one's own
    st.n = st.mine and st.mine.n + st.mine.h or 0
    st.met = {}
    for _, x in ipairs(st.by) do if x.n + x.h >= g.count then st.met[#st.met + 1] = x end end
  end
  st.done = not g.closed and st.n >= g.count
  -- a company is answered by those who rode in it when it was whole
  if def.peak and st.done and g.scope == "order" then
    local whole = {}
    for _, x in ipairs(st.by) do if x.n >= g.count then whole[#whole + 1] = x end end
    st.by = whole
    if st.mine and st.mine.n < g.count then st.mine = nil end
  end
  return st
end

----------------------------------------------------------------------
-- Sharing my totals, and noticing when a goal is met
----------------------------------------------------------------------
local sentAt = {}
local function publish(g, t)
  local def = Goals.DEED[g.deed]
  if g.closed or def.read or not forMe(g) or t < g.from then return end
  local me = ns.PlayerName()
  local st = Goals.State(g)
  -- met already: only what I did before it was met still belongs to it
  local upto
  if g.scope == "order" and st.done then upto = st.last + (def.peak and 90 or 15) end -- shards see the same deed a moment apart
  local n, h, last = mine(g, upto)
  local key = g.id .. "#" .. ns.NameKey(me)
  local have = ns.Data.Get("progress", key)
  if have then n, h = math.max(n, num(have.n)), math.max(h, num(have.h)) end -- played elsewhere, or a log lost
  if n + h == 0 or not last or (have and have.n == n and num(have.h) == h) then return end
  local had = st.mine and st.mine.n + (g.scope == "each" and st.mine.h or 0) or 0
  local completes = not st.done and def.peak and n >= g.count or not st.done and not def.peak and st.n - had + n + (g.scope == "each" and h or 0) >= g.count
  if have and not completes and t <= g.till and sentAt[g.id] and t - sentAt[g.id] < R.GOAL_SEND_SECONDS then return true end
  if have then last = math.max(last, have.at) end
  sentAt[g.id] = t
  ns.Data.Put("progress", key, { goal = g.id, who = me, n = n, h = h > 0 and h or nil, at = last })
end

function Goals.Check()
  if not ns.Data.Ready() or not ns.char or not ns.IsGuildmate(ns.PlayerName()) then return end
  local t, wait = ns.Now(), false
  for _, src in ipairs(sources) do
    for _, g in ipairs(src.each()) do
      if g.from <= t and t - g.till < R.GOAL_KEEP_DAYS * 86400 then
        if publish(g, t) then wait = true end
        if not g.closed then
          local st = Goals.State(g)
          if st.done and src.done then ns.Try("goal met: " .. src.name, src.done, g, st)
          elseif src.moved then ns.Try("goal: " .. src.name, src.moved, g, st) end
        end
      end
    end
  end
  if wait then soon(R.GOAL_SEND_SECONDS) end
end

local due -- when the next look is set for
soon = function(secs)
  if not C_Timer then return end
  local at = ns.Now() + secs
  if due and due <= at and due >= ns.Now() then return end
  due = at
  C_Timer.After(secs, function()
    if due ~= at then return end
    due = nil
    ns.Try("Goals.Check", Goals.Check)
  end)
end
Goals.Soon = function(secs) soon(secs or 1) end

ns.On("DATA_CHANGED", function(coll) if coll == nil or coll == "progress" or coll == "lights" or coll == "debtends" or coll == "writs" or coll == "acts" then soon(2) end end)
ns.On("DATA_READY", function() soon(40) end)
