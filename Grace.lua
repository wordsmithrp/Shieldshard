-- Shieldshard: Grace (Rule, Section IV). An offering is a row like any other: Grace is worked out fresh from the record
-- each time, using the point values and caps in Rules.lua, so tuning the table re-weighs every deed.
local ADDON, ns = ...

local Grace = {}
ns.Grace = Grace

local R = ns.Rules

-- Tokens of Favor: each giver's first FAVOR_PER_WEEK each week count, the rest don't.
local function favorAllowed()
  local byGiver, feasts = {}, {}
  for key, d, rec in ns.Data.Each("grace") do
    if d.src == "endowed" and d.ref then feasts[d.ref] = true end
    if d.src == "favor" then
      local k = ns.NameKey(rec.b) .. "#" .. ns.Week(d.at)
      byGiver[k] = byGiver[k] or {}
      table.insert(byGiver[k], { key = key, at = rec.t or 0 })
    end
  end
  local ok = { feasts = feasts }
  for _, list in pairs(byGiver) do
    table.sort(list, function(a, b) return a.at < b.at end)
    for i = 1, math.min(#list, R.FAVOR_PER_WEEK) do ok[list[i].key] = true end
  end
  return ok
end

-- Which month a week belongs to: the month of its Monday, so a week is never split between two ledgers.
function Grace.WeekStart(wk) return ns.WeekStart(wk) end
function Grace.MonthOfWeek(wk) return date("!%Y-%m", Grace.WeekStart(wk)) end
function Grace.MonthName(month)
  local y, m = tostring(month or ""):match("^(%d+)%-(%d+)$")
  if not y then return tostring(month) end
  return date("!%B %Y", time({ year = tonumber(y), month = tonumber(m), day = 15, hour = 12 }))
end

-- A vow broken again within a month of breaking the same vow costs double.
local function habitual(v, all)
  local d = v.d
  for _, o in ipairs(all) do
    if o.key ~= v.key and o.d.vow == d.vow then
      local s = ns.Vows.Status(o)
      local recorded = s == "penance" or s == "absolved" or (s == "awaiting" and o.d.state == "broken")
      local gap = (d.at or 0) - (o.d.at or 0)
      if recorded and gap > 0 and gap <= R.HABITUAL_DAYS * 86400 then return true end
    end
  end
  return false
end
Grace._Habitual = habitual

function Grace.SuretyReturned(vowKey)
  local v = vowKey and ns.Data.Get("vows", vowKey)
  if not v then return false end
  local s = ns.Vows.Status({ d = v, ruling = ns.Data.Get("rulings", vowKey) })
  return s == "absolved" or s == "cleared"
end
function Grace.PledgeReturned(debtKey)
  local e = debtKey and ns.Data.Get("debtends", debtKey)
  if e then return e.how ~= "settled" end
  local d = debtKey and ns.Data.Get("debts", debtKey)
  return d ~= nil and d.declared == true and ns.Now() - (d.at or 0) >= R.DEBT_DAYS * 86400 -- lapsed
end

-- Every deed and sin of a member: { at, src, kind, name, pts, by, note, counted }
local function events(name, favor)
  local list = {}
  for _, row in ipairs(ns.Data.OfMember("grace", "who", name)) do
    local key, d, rec = row[1], row[2], row[3]
    do
      if d.src == "ledger" then
        list[#list + 1] = { at = d.at or 0, src = "ledger", kind = "ledger", ledger = d, note = Grace.LedgerSummary(d),
          name = "The ledger for " .. Grace.MonthName(d.month), pts = d.pts or 0, counted = d.pts or 0, rowKey = key }
      else
        local src = R.SOURCES[d.src]
        if src and (d.src ~= "favor" or favor[key]) then
          local pts, note = ((src.by == "high" or src.var) and d.pts) or src.pts, d.note
          -- given back: surety once the penitent is absolved, a pledge on a debt that was never settled
          if d.src == "surety" and Grace.SuretyReturned(d.ref) then pts, note = 0, (note or "") .. " (returned)" end
          if d.src == "pledged" and Grace.PledgeReturned(d.ref) then pts, note = 0, (note or "") .. " (returned)" end
          if d.src == "feast" and d.call and favor.feasts and favor.feasts[d.call] then pts = pts + 1; note = (note or "") .. " (endowed)" end
          list[#list + 1] = { at = d.at or 0, src = d.src, kind = src.kind, name = src.name, pts = pts,
            by = rec.b, note = note, ref = d.ref, capped = src.cap, rowKey = key }
        end
      end
    end
  end
  local all = ns.Vows.Of(name)
  for _, v in ipairs(all) do
    local d, def = v.d, R.VOW[v.d.vow]
    local status = ns.Vows.Status(v)
    if d.state == "kept" and not d.implicit then
      list[#list + 1] = { at = d.at or d.till or 0, src = "vowkept", kind = "vows", name = "Kept the Vow of " .. def.name,
        pts = R.VOW_KEPT[d.days or 0] or 0, capped = R.VOW_KEPT_CAP }
    end
    local factor = (status == "absolved" or ns.Vows.Darkens(v)) and habitual(v, all) and R.HABITUAL_FACTOR or 1
    local again = factor > 1 and " (again within a month)" or ""
    if status == "absolved" then
      -- the -10 lifts, but a small mark stays: penance restores standing, it does not pay
      local caught = not d.confessed
      list[#list + 1] = { at = v.ruling.absolvedAt or 0, src = "absolved", kind = "sin",
        name = "Broke the Vow of " .. def.name .. ", absolved (" .. (caught and "the shard caught it" or "confessed") .. ")" .. again,
        pts = (caught and R.MARK_CAUGHT or R.MARK_CONFESSED) * factor }
    end
    if ns.Vows.Darkens(v) then
      list[#list + 1] = { at = d.at or 0, src = "broken", kind = "sin", name = "Broke the Vow of " .. def.name ..
        " (until absolved)" .. again, pts = R.VOW_BROKEN * factor }
    end
  end
  table.sort(list, function(a, b) return a.at < b.at end)
  return list
end

-- Attrition: Grace fades with age, so it must be kept up. A deed is worth its full Grace for
-- R.FADE_AFTER_WEEKS weeks, then loses R.FADE_RATE of what is left each week after.
-- The marks a broken vow leaves (and a broken vow not yet absolved) never fade.
local NO_FADE = { broken = true, absolved = true }
function Grace.Age(at, now, leaves)
  now, at = now or ns.Now(), at or 0
  -- on sabbatical Grace doesn't fade: that time doesn't age a deed
  local paused = 0
  for _, l in ipairs(leaves or {}) do
    paused = paused + math.max(0, math.min(l.till, now) - math.max(l.from, at))
  end
  return math.floor((now - at - paused) / 604800)
end
function Grace.Fade(at, now, leaves)
  local age = Grace.Age(at, now, leaves)
  if age < R.FADE_AFTER_WEEKS then return 1 end
  return (1 - R.FADE_RATE) ^ (age - R.FADE_AFTER_WEEKS + 1)
end

-- Work out a member's Grace (no cache).
--   total   Grace as it stands now, after attrition (what ranks, standing and privileges look at)
--   earned  every point ever earned, before attrition (the record of service)
local function compute(name, favor, when)
  local leaves = Grace.LeavesOf(name)
  local list = events(name, favor)
  local used, kindsInWeek, weekPts, ledgerWeeks = {}, {}, {}, {}
  local now = when or ns.Now()
  local total, month, byKind = 0, 0, {}
  local earned = 0
  -- Grace (pos) and sins (neg) are kept apart, so the High Clerist's floor holds up faded Grace
  -- without hiding a fresh sin
  local pos, neg, earnedPos = 0, 0, 0
  -- Grace given in offerings: taken off before the floor (a sin counts after it)
  local given, givenFull = 0, 0
  local lastBreak
  -- what was earned and given, by how many weeks old it is now: the floor needs to know when
  local flow, oldest = {}, 0
  local function add(pts, faded, offering, at)
    earned = earned + pts
    if pts >= 0 then pos = pos + faded; earnedPos = earnedPos + pts
    elseif offering then given = given + faded; givenFull = givenFull + pts
    else neg = neg + faded end
    if pts > 0 or offering then
      local a = math.max(0, math.min(1000, Grace.Age(at, now, leaves)))
      flow[a] = (flow[a] or 0) + pts
      oldest = math.max(oldest, a)
    end
  end
  for _, e in ipairs(list) do
    if e.ledger then
      -- already counted, capped and given its breadth when it was rolled up
      local inWeeks = 0
      local offered = math.min(0, e.ledger.kinds and e.ledger.kinds.offering or 0)
      for wk, pts in pairs(e.ledger.weeks or {}) do
        local w = tonumber(wk)
        if w then
          inWeeks = inWeeks + pts
          local fade = Grace.Fade(Grace.WeekStart(w), now, leaves)
          -- a week below nothing: what the month gave in offerings explains it first, then sins
          local off = pts < 0 and math.max(pts, offered) or 0
          if off < 0 then offered = offered - off; add(off, off * fade, true, Grace.WeekStart(w)) end
          if pts - off ~= 0 then add(pts - off, (pts - off) * fade, false, Grace.WeekStart(w)) end
        end
      end
      local rest = e.counted - inWeeks
      if rest ~= 0 then add(rest, rest * Grace.Fade(e.at, now, leaves), false, e.at) end
      for k, pts in pairs(e.ledger.kinds or {}) do byKind[k] = (byKind[k] or 0) + pts end
      for wk, pts in pairs(e.ledger.weeks or {}) do
        local w = tonumber(wk)
        if w then
          weekPts[w] = (weekPts[w] or 0) + pts; ledgerWeeks[w] = true
          -- a ledger keeps its kinds for the month, not by week: every week it holds shares them
          kindsInWeek[w] = kindsInWeek[w] or {}
          for k, kp in pairs(e.ledger.kinds or {}) do if kp > 0 then kindsInWeek[w][k] = true end end
        end
      end
    else
      local wk = ns.Week(e.at)
      local counted = e.pts
      if (e.src == "broken" or e.src == "absolved") and e.at > (lastBreak or 0) then lastBreak = e.at end
      if e.pts > 0 and e.capped then
        local k = e.src .. "#" .. wk
        used[k] = (used[k] or 0) + 1
        if used[k] > e.capped then counted = 0 end
      end
      -- while the Horde held the Relic, every deed counted for less (recovering it excepted)
      if counted > 0 and e.src ~= "relic" and e.src ~= "grailsought" and ns.War and ns.War.RelicLostAt and ns.War.RelicLostAt(e.at) then
        counted = counted * R.RELIC_LOST_FACTOR
        e.halved = true
      end
      e.counted = counted
      if counted > 0 and e.kind ~= "sin" then
        kindsInWeek[wk] = kindsInWeek[wk] or {}
        kindsInWeek[wk][e.kind] = true
      end
      add(counted, NO_FADE[e.src] and counted or counted * Grace.Fade(e.at, now, leaves), e.kind == "offering", e.at)
      byKind[e.kind] = (byKind[e.kind] or 0) + counted
      -- an offering is Grace given up, not a sin: it lowers Grace but never spoils a good week
      if e.kind ~= "offering" then weekPts[wk] = (weekPts[wk] or 0) + counted end
      if counted > 0 and now - e.at < 28 * 86400 then month = month + counted end
    end
  end
  -- breadth: Grace in enough different kinds in one week brings a bonus (a ledger already holds its own)
  for wk, kinds in pairs(kindsInWeek) do
    local n = 0
    for _ in pairs(kinds) do n = n + 1 end
    if n >= R.BREADTH_KINDS and not ledgerWeeks[wk] then
      local at = Grace.WeekStart(wk) + 6 * 86400
      list[#list + 1] = { at = at, src = "breadth", kind = "recognition", name = "Breadth: Grace in " .. n .. " kinds this week",
        pts = R.BREADTH_BONUS, counted = R.BREADTH_BONUS }
      add(R.BREADTH_BONUS, R.BREADTH_BONUS * Grace.Fade(at, now, leaves), false, at)
      byKind.recognition = (byKind.recognition or 0) + R.BREADTH_BONUS
      weekPts[wk] = (weekPts[wk] or 0) + R.BREADTH_BONUS
      if now - at < 28 * 86400 then month = month + R.BREADTH_BONUS end
    end
  end
  table.sort(list, function(a, b) return a.at > b.at end)
  -- the High Clerist's floor: attrition stops here, but it never gives what wasn't earned,
  -- and sins still count below it
  local fl = ns.Data.Get("floors", ns.NameKey(name))
  local hand = fl and fl.floor
  -- every rank has a floor a little below what it asks
  local auto = Grace.AutoFloor(name)
  local floor, floored = math.max(hand or 0, auto), false
  if floor == 0 then floor = nil end
  pos = pos + given
  if floor then
    -- Walk the weeks from the first deed to now. Fading stops at the floor as it happens, so what is earned
    -- afterwards is added on top: a member resting at 64 is back at 80 with 16 more, not sixty.
    -- A floor holds only from when it began: a new rank's from the promotion, a hand-set one from its day.
    local prof = ns.Data.Get("profiles", ns.NameKey(name))
    local step = ns.RankStep(name)
    local risen = prof and prof.rank == step and type(prof.rankAt) == "number" and Grace.Age(prof.rankAt, now, leaves) or nil
    local before = risen and R.RANKS[step - 1] and math.floor((R.RANKS[step - 1].grace or 0) * R.FLOOR_SHARE + 0.5) or auto
    local handAge = hand and Grace.Age(fl.at, now, leaves) or -1
    local pool, had = 0, 0
    for i = oldest, 0, -1 do
      had = had + (flow[i] or 0)
      pool = (pool + (flow[i + R.FADE_AFTER_WEEKS] or 0)) * (1 - R.FADE_RATE)
      local fresh = 0
      for a = i, i + R.FADE_AFTER_WEEKS - 1 do fresh = fresh + (flow[a] or 0) end
      local f = (risen and i > risen) and before or auto
      if hand and i <= handAge then f = math.max(f, hand) end
      if i == 0 then f = floor end
      local keep = math.min(f, math.max(0, had))
      floored = false
      if pool + fresh < keep then pool = keep - fresh; floored = true end
      if i == 0 then pos = pool + fresh end
    end
  end
  total = pos + neg
  total = total >= 0 and math.floor(total + 0.5) or -math.floor(-total + 0.5)
  return { total = total, earned = earned, floor = floor, hand = hand, floored = floored, month = month, weeks = weekPts, list = list, byKind = byKind,
    kindWeeks = kindsInWeek, lastBreak = lastBreak, away = Grace.AwayWeeks(leaves) }
end

-- Grace is worked out once and reused until a record that bears on it changes (or a minute passes),
-- so the Roll doesn't lag the game.
local cache, gen, favorCache = {}, 0, nil
local function invalidate() gen = gen + 1; favorCache = nil end
Grace.Invalidate = invalidate
local AFFECTS = { grace = true, vows = true, rulings = true, floors = true, relic = true, leaves = true, debtends = true, profiles = true }
ns.On("DATA_CHANGED", function(coll) if coll == nil or AFFECTS[coll] then invalidate() end end)
ns.On("ROSTER", invalidate)

local function favorNow()
  if not favorCache or favorCache.gen ~= gen then favorCache = { gen = gen, ok = favorAllowed() } end
  return favorCache.ok
end

-- Returns { total (after attrition), earned (lifetime), month, weeks = { [week] = pts }, list = events (each with .counted), byKind,
--   kindWeeks = { [week] = { [kind] = true } }, lastBreak = time of the latest broken or absolved vow }
-- `fresh` skips the cache.
function Grace.Compute(name, fresh)
  local k = ns.NameKey(name)
  local c = cache[k]
  local t = ns.Now()
  if not fresh and c and c.gen == gen and t - c.at < 60 then return c.g end
  local g = compute(name, favorNow())
  cache[k] = { gen = gen, at = t, g = g }
  return g
end

----------------------------------------------------------------------
-- Standing: Penitent, In good standing, then the tiers in R.STANDINGS (Faithful, Steadfast, Exemplary)
----------------------------------------------------------------------
-- Good weeks among the last `of` weeks, this week included.
function Grace.GoodWeeks(g, of, now)
  local n = 0
  for wk = Grace.WindowStart(g, of, now), ns.Week(now or ns.Now()) do
    if (g.weeks[wk] or 0) >= R.GOOD_WEEK then n = n + 1 end
  end
  return math.min(n, of)
end
-- The first week of a window of `of` weeks. Weeks away on sabbatical don't count against anyone: the window
-- reaches back past them.
function Grace.WindowStart(g, of, now)
  local wk = ns.Week(now or ns.Now())
  local used = 0
  while true do
    if not (g.away and g.away[wk]) or (g.weeks[wk] or 0) >= R.GOOD_WEEK then used = used + 1 end
    if used >= of then return wk end
    wk = wk - 1
  end
end
-- The start of the latest good week, or nil.
function Grace.LastGoodWeek(g)
  local best
  for wk, pts in pairs(g.weeks) do if pts >= R.GOOD_WEEK and (not best or wk > best) then best = wk end end
  return best
end

-- Different kinds of Grace earned within the last `of` weeks.
function Grace.KindsWithin(g, of, now)
  local from = Grace.WindowStart(g, of, now)
  local seen, n = {}, 0
  for wk, kinds in pairs(g.kindWeeks or {}) do
    if wk >= from then
      for k in pairs(kinds) do
        if R.STANDING_KINDS[k] and not seen[k] then seen[k] = true; n = n + 1 end
      end
    end
  end
  return n
end

-- What a tier needs, and which needs are met: { { text, met } }, allMet
function Grace.TierNeeds(tier, g, now)
  now = now or ns.Now()
  local lines, all = {}, true
  local function need(text, met)
    lines[#lines + 1] = { text = text, met = met and true or false }
    if not met then all = false end
  end
  local good = Grace.GoodWeeks(g, tier.of, now)
  need(("Good weeks (%d+ Grace): %d of the last %d, need %d"):format(R.GOOD_WEEK, good, tier.of, tier.weeks), good >= tier.weeks)
  if tier.total then need(("Grace in all: %d of %d"):format(g.total, tier.total), g.total >= tier.total) end
  if tier.kinds then
    local k = Grace.KindsWithin(g, tier.of, now)
    need(("Kinds of Grace in those weeks: %d of %d (war, service, devotion, fellowship, vows)"):format(k, tier.kinds), k >= tier.kinds)
  end
  if tier.clean then
    local since = g.lastBreak and math.floor((now - g.lastBreak) / 604800) or nil
    need(("No vow broken in the last %d weeks"):format(tier.clean), not since or since >= tier.clean)
  end
  return lines, all
end

-- "penitent" | "good" | a tier key from R.STANDINGS
function Grace.Standing(name, g)
  if ns.Vows.IsPenitent(name) then return "penitent" end
  g = g or Grace.Compute(name)
  local now, best = ns.Now(), "good"
  for _, tier in ipairs(R.STANDINGS) do
    local _, met = Grace.TierNeeds(tier, g, now)
    if met then best = tier.key end
  end
  return best
end

-- The next tier above the member's standing and what it needs, or nil at the top (or under penance).
function Grace.NextStanding(name, g)
  g = g or Grace.Compute(name)
  local cur = Grace.Standing(name, g)
  if cur == "penitent" then return nil end
  local passed = cur == "good"
  for _, tier in ipairs(R.STANDINGS) do
    if passed then
      local lines = Grace.TierNeeds(tier, g)
      return { tier = tier, lines = lines }
    end
    if tier.key == cur then passed = true end
  end
  return nil
end

-- A member whose Grace has faded below the floor of the rank they hold. The rank isn't taken away
-- (officers decide that), but the shard says so. Returns the floor, or nil if they meet it.
function Grace.BelowRank(name, g)
  local step = ns.RankStep(name)
  local cur = step and step > 0 and R.RANKS[step]
  if not cur or cur.officer or not cur.grace then return nil end
  if Grace.AtPeace(name) then return nil end
  g = g or Grace.Compute(name)
  if g.total < cur.grace then return cur.grace end
end

-- What a member's rank asks of them (officers are held to a Knight's number), or 0.
function Grace.RankNeed(name)
  local cur = R.RANKS[ns.RankStep(name) or 0]
  if not cur then return 0 end
  if cur.officer then return R.RANKS[R.RANK_STEP.knight].grace end
  return cur.grace or 0
end
function Grace.AutoFloor(name) return math.floor(Grace.RankNeed(name) * R.FLOOR_SHARE + 0.5) end

-- In the first weeks at a new rank no one wavers. (Each shard notes its owner's promotions in their profile.)
function Grace.AtPeace(name)
  local p = ns.Data.Get("profiles", ns.NameKey(name))
  return p ~= nil and type(p.rankAt) == "number" and p.rank == ns.RankStep(name) and ns.Now() - p.rankAt < R.PEACE_DAYS * 86400
end

-- May this member spend this much Grace? true, or false and why not.
function Grace.CanSpend(name, n)
  if ns.Vows.IsPenitent(name) then return false, "Those under penance make no offerings. Seek absolution first." end
  if Grace.BelowRank(name) then return false, "Your light wavers. Climb back to your rank before you spend Grace." end
  local g = Grace.Compute(name)
  local keep = ns.IsOfficer(name) and Grace.AutoFloor(name) or Grace.RankNeed(name)
  keep = math.max(keep, g.hand or 0)
  if g.total - n < keep then
    return false, "That is " .. n .. " Grace. You have " .. g.total .. ", and your rank keeps " .. keep .. "."
  end
  return true
end

-- Spend Grace. `pts` only for offerings of any amount.
function Grace.Spend(src, ref, note, pts)
  local def = R.SOURCES[src]
  local n = pts or -def.pts
  local ok, why = Grace.CanSpend(ns.PlayerName(), n)
  if not ok then return false, why end
  ok = ns.Data.Put("grace", ns.NewId(), { who = ns.PlayerName(), src = src, at = ns.Now(), ref = ref, note = ns.Clean(note or "", 120), pts = pts and -pts or nil })
  if not ok then return false, "The shard would not write it." end
  return true
end

-- What Grace unlocks (needed, not spent). Officers have it all.
function Grace.Unlocked(name, key)
  if ns.IsOfficer(name) then return true end
  local u = R.UNLOCK[key]
  if ns.Vows.IsPenitent(name) then return false, "Not while under penance." end
  if Grace.BelowRank(name) then return false, "Not while your light wavers." end
  local have = Grace.Compute(name).total
  if have < u.grace then return false, "That takes " .. u.grace .. " Grace." end
  return true
end

-- Grace as it would stand at a later moment, were nothing more done.
function Grace.At(name, when) return compute(name, favorNow(), when) end

function Grace.StandingTier(key)
  for _, tier in ipairs(R.STANDINGS) do if tier.key == key then return tier end end
end

Grace.STANDING_TEXT = {
  penitent = "|cffb04a3aPenitent|r",
  good = "|cffd8c79aIn good standing|r",
}
for _, tier in ipairs(R.STANDINGS) do Grace.STANDING_TEXT[tier.key] = tier.color .. tier.name .. "|r" end

-- The next rank and what it needs. Returns nil for officers and the top of the ladder.
-- { rank, ready, frozen, lines = { { text, met } } }
function Grace.NextRank(name, g)
  local step = ns.RankStep(name)
  if step == 0 then return nil end
  local cur = R.RANKS[step]
  if cur.officer then return nil end
  local nxt = R.RANKS[step + 1]
  if cur.key == "confrater" then nxt = R.RANKS[R.RANK_STEP.companion] end
  if not nxt or nxt.officer then return nil end
  g = g or Grace.Compute(name)
  local lines, ready = {}, true
  local function need(text, met)
    lines[#lines + 1] = { text = text, met = met and true or false }
    if not met then ready = false end
  end
  need("Grace enough for " .. nxt.name, g.total >= (nxt.grace or 0))
  for _, rite in ipairs(nxt.rites or {}) do
    local met = ns.Data.HasRite(name, rite)
    if not met and rite == "firstblood" and ns.Witness and ns.Witness.FirstBloodOf(name) then met = true end
    if not met and rite == "marks" and ns.Fellowship and ns.Fellowship.HasAllMarks(name) then met = true end
    need(R.RITE[rite].name .. " (" .. R.RITE[rite].desc .. ")", met)
  end
  if nxt.needsVow then need("Holds at least one vow", ns.Vows.HeldCount(name) > 0) end
  local frozen = ns.Vows.IsPenitent(name)
  if frozen then ready = false end
  return { rank = nxt, ready = ready, frozen = frozen, lines = lines }
end

----------------------------------------------------------------------
-- Writing Grace
----------------------------------------------------------------------
-- An officer records a deed (or a sin) for a member.
function Grace.Record(who, src, note)
  local def = R.SOURCES[src]
  if not def or def.by ~= "officer" then return false end
  if not ns.IAmOfficer() then return false end
  local ok = ns.Data.Put("grace", ns.NewId(), { who = ns.Name(who), src = src, at = ns.Now(), note = ns.Clean(note or "", 120) })
  if ok and def.pts > 0 and src == "commend" then
    ns.Data.Chronicle("commend", ns.Name(who) .. " was commended by " .. ns.PlayerName() .. (note and note ~= "" and (": " .. note) or "."))
  end
  return ok
end

-- Attendance credited at a call (officers, or the chapter's Preceptor for its own calls).
function Grace.RecordForCall(who, src, note, callKey)
  local def = R.SOURCES[src]
  if not def or def.by ~= "officer" then return false end
  local d = { who = ns.Name(who), src = src, at = ns.Now(), note = ns.Clean(note or "", 120), call = callKey }
  if not ns.IAmOfficer() and not ns.Data.PreceptorCredits(ns.PlayerName(), d) then return false end
  return ns.Data.Put("grace", ns.NewId(), d)
end

-- The High Clerist sets (or, with 0, lifts) a member's Grace floor.
function Grace.SetFloor(who, amount, note)
  if not ns.IsHighClerist(ns.PlayerName()) then return false, "Only the High Clerist sets a Grace floor." end
  amount = tonumber(amount)
  if not amount or amount ~= math.floor(amount) or amount < 0 or amount > R.FLOOR_MAX then
    return false, "A floor between 1 and " .. R.FLOOR_MAX .. ", or 0 to lift it."
  end
  local key = ns.NameKey(who)
  if key == "" then return false, "Name a member." end
  if amount == 0 then
    if not ns.Data.Get("floors", key) then return false, ns.Name(who) .. " has no Grace floor." end
    return ns.Data.Delete("floors", key)
  end
  return ns.Data.Put("floors", key, { who = ns.Name(who), floor = amount, at = ns.Now(), note = ns.Clean(note or "", 120) })
end

function Grace.FloorOf(name)
  local d = ns.Data.Get("floors", ns.NameKey(name))
  return d and d.floor
end

-- The High Clerist grants (or takes back, with a negative amount) Grace by their own hand.
function Grace.Grant(who, amount, note)
  if not ns.IsHighClerist(ns.PlayerName()) then return false, "Only the High Clerist grants Grace." end
  local def = R.SOURCES.grant
  amount = math.floor(tonumber(amount) or 0)
  if amount == 0 or amount < def.min or amount > def.max then
    return false, "Grant between " .. def.min .. " and " .. def.max .. " (not zero)."
  end
  return ns.Data.Put("grace", ns.NewId(), { who = ns.Name(who), src = "grant", pts = amount, at = ns.Now(), note = ns.Clean(note or "", 120) })
end

-- Give a brother or sister a Token of Favor.
function Grace.GiveFavor(who, note)
  local me = ns.PlayerName()
  if ns.SameName(who, me) then return false, "You cannot favor yourself." end
  if Grace.FavorsGivenThisWeek() >= R.FAVOR_PER_WEEK then return false, "You have given your Token of Favor this week." end
  return ns.Data.Put("grace", ns.NewId(), { who = ns.Name(who), src = "favor", at = ns.Now(), note = ns.Clean(note or "", 120) })
end

function Grace.FavorsGivenThisWeek()
  local me, wk, n = ns.PlayerName(), ns.Week(), 0
  for _, d, rec in ns.Data.Each("grace") do
    if d.src == "favor" and ns.SameName(rec.b, me) and ns.Week(d.at) == wk then n = n + 1 end
  end
  return n
end

-- How many of this deed a member has recorded this week.
function Grace.CountThisWeek(who, src)
  local wk, n = ns.Week(), 0
  for _, d in ns.Data.Each("grace") do
    if d.src == src and ns.SameName(d.who, who) and ns.Week(d.at) == wk then n = n + 1 end
  end
  return n
end

-- My own shard records a deed it witnessed. `ref` ties it to what it settles. Once a deed has reached its
-- weekly cap, more of it earns nothing, so it isn't written at all (the record stays readable).
function Grace.Earn(src, ref, note, pts)
  local def = R.SOURCES[src]
  if not def or def.by ~= "self" then return false end
  -- the Roll of Honor counts every deed, past the weekly cap too
  ns.Fire("DEED", src, ref, note)
  if def.cap and not def.always and Grace.CountThisWeek(ns.PlayerName(), src) >= def.cap then return false, "capped" end
  return ns.Data.Put("grace", ns.NewId(), { who = ns.PlayerName(), src = src, at = ns.Now(), ref = ref, note = ns.Clean(note or "", 120), pts = def.var and pts or nil,
    grail = R.GRAIL_DEEDS[src] and ns.War.IBearGrail() or nil })
end

-- Has anyone recorded Grace for this ref (a settled Blood Debt)?
function Grace.Settled(src, ref, who)
  for _, d, rec in ns.Data.Each("grace") do
    if d.src == src and d.ref == ref and (who == nil or ns.SameName(d.who, who)) then return true, d.who end
  end
  return false
end

----------------------------------------------------------------------
-- Monthly ledgers. Once every week of a month ended R.LEDGER_AFTER_DAYS ago, the High Clerist's shard
-- rolls each member's deeds for that month into one ledger line ("Pip, November: 34 Grace; war 12,
-- service 8, devotion 6"), and every shard that receives it lets the single deeds go. Totals do not
-- change: the ledger keeps the points as they were counted, caps and breadth included. Vows stay as
-- they are (they are few).
----------------------------------------------------------------------
-- Is this week's month ready to roll up? Returns the month ("2026-11") and whether it is.
function Grace.FoldableWeek(wk, now)
  local month = Grace.MonthOfWeek(wk)
  local w2 = wk + 1
  while Grace.MonthOfWeek(w2) == month do w2 = w2 + 1 end
  return month, Grace.WeekStart(w2) <= (now or ns.Now()) - R.LEDGER_AFTER_DAYS * 86400
end

function Grace.LedgerKey(who, month) return "ledger#" .. ns.NameKey(who) .. "#" .. month end

-- Build (but don't write) a member's ledger for a month from what this shard holds.
function Grace.BuildLedger(name, month)
  local g = Grace.Compute(name, true)
  local kinds, weeks, srcs, pts, n = {}, {}, {}, 0, 0
  for _, e in ipairs(g.list) do
    if (e.rowKey and not e.ledger) or e.src == "breadth" then
      local wk = ns.Week(e.at)
      if Grace.MonthOfWeek(wk) == month then
        local c = e.counted or 0
        pts = pts + c
        if c ~= 0 then kinds[e.kind] = (kinds[e.kind] or 0) + c end
        local wkey = tostring(wk)
        weeks[wkey] = (weeks[wkey] or 0) + c
        if e.rowKey then srcs[e.src] = (srcs[e.src] or 0) + 1; n = n + 1 end
      end
    end
  end
  if n == 0 then return nil end
  local first
  for wkey in pairs(weeks) do local w = tonumber(wkey); if not first or w < first then first = w end end
  return { src = "ledger", who = ns.Name(name), month = month, at = Grace.WeekStart(first), pts = pts,
    kinds = kinds, weeks = weeks, srcs = srcs, n = n }
end

-- One line for the ledger: "34 Grace; war 12, service 8, devotion 6"
function Grace.LedgerSummary(d)
  local parts = {}
  for _, k in ipairs(R.KINDS) do
    local v = d.kinds and d.kinds[k.key]
    if v and v ~= 0 then parts[#parts + 1] = k.key .. " " .. v end
  end
  return (d.pts or 0) .. " Grace" .. (#parts > 0 and ("; " .. table.concat(parts, ", ")) or "") ..
    " (" .. (d.n or 0) .. (d.n == 1 and " deed)" or " deeds)")
end

-- The High Clerist's shard rolls up every month that is ready. Returns how many ledgers it wrote.
function Grace.RollUp()
  if not ns.Data.Ready() or not ns.IsHighClerist(ns.PlayerName()) then return 0 end
  local now, todo = ns.Now(), {}
  for _, d in ns.Data.Each("grace") do
    if d.src ~= "ledger" and type(d.who) == "string" then
      local month, ready = Grace.FoldableWeek(ns.Week(d.at or now), now)
      if ready then
        local key = Grace.LedgerKey(d.who, month)
        if not ns.Data.Get("grace", key) then todo[key] = { who = d.who, month = month } end
      end
    end
  end
  local wrote = 0
  for key, j in pairs(todo) do
    local l = Grace.BuildLedger(j.who, j.month)
    if l and ns.Data.Put("grace", key, l) then wrote = wrote + 1 end
  end
  if wrote > 0 then invalidate() end
  return wrote
end

-- Wait until the shard has caught up with the Order before rolling up, then check every few hours.
ns.On("DATA_READY", function()
  if not C_Timer then return end
  C_Timer.After(15 * 60, function() ns.Try("Grace.RollUp", Grace.RollUp) end)
  C_Timer.NewTicker(4 * 3600, function() ns.Try("Grace.RollUp", Grace.RollUp) end)
end)
