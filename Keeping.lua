-- Shieldshard: keeping one's place. Sabbaticals, promotions noted, and a word before Grace fades below
-- what a rank asks. Absence is never punished: only drifting off without a word can make a member waver.
--   leaves  { who, from, till, ended, by, at }
local ADDON, ns = ...
local R = ns.Rules
local Grace = ns.Grace

local Keeping = {}
ns.Keeping = Keeping

----------------------------------------------------------------------
-- Leave
----------------------------------------------------------------------
local cache = {}
ns.On("DATA_CHANGED", function(coll) if coll == nil or coll == "leaves" then cache = {} end end)

-- Every leave of a member as { from, till, key }, till being when it really ended. Overlaps count once.
function Grace.LeavesOf(name)
  local k = ns.NameKey(name)
  if cache[k] then return cache[k] end
  local list, out = {}, {}
  for key, d in ns.Data.Each("leaves") do
    if ns.NameKey(d.who) == k then
      local till = math.min(d.till, type(d.ended) == "number" and d.ended or d.till)
      if till > d.from then list[#list + 1] = { from = d.from, till = till, key = key, by = d.by } end
    end
  end
  table.sort(list, function(a, b) return a.from < b.from end)
  for _, l in ipairs(list) do
    local last = out[#out]
    if last and l.from < last.till then
      if l.till > last.till then last.till, last.key = l.till, l.key end
    else out[#out + 1] = l end
  end
  cache[k] = out
  return out
end

-- The leave a member is on now, or nil.
function Grace.OnLeave(name, when)
  local t = when or ns.Now()
  for _, l in ipairs(Grace.LeavesOf(name)) do if l.from <= t and t < l.till then return l end end
end

-- Weeks spent mostly away: { [week] = true }
function Grace.AwayWeeks(leaves)
  if #leaves == 0 then return nil end
  local out, days = {}, {}
  for _, l in ipairs(leaves) do
    for wk = ns.Week(l.from), ns.Week(l.till) do
      local s = ns.WeekStart(wk)
      days[wk] = (days[wk] or 0) + math.max(0, math.min(l.till, s + 604800) - math.max(l.from, s))
    end
  end
  for wk, secs in pairs(days) do if secs >= 3.5 * 86400 then out[wk] = true end end
  return out
end

-- weeks: 1 to 4. An officer may enter one for another member, or grant one sooner than the Rule allows.
function Keeping.Leave(weeks, name)
  local me = ns.PlayerName()
  name = name and ns.Name(name) or me
  weeks = tonumber(weeks)
  if not weeks or weeks < 1 or weeks > R.LEAVE_DAYS / 7 or weeks ~= math.floor(weeks) then return false, "One to four weeks." end
  local own = ns.NameKey(name) == ns.NameKey(me)
  if not own and not ns.IAmOfficer() then return false, "Only an officer can enter another member's leave." end
  if not ns.IsGuildmate(name) then return false, "They aren't on the roster." end
  if Grace.OnLeave(name) then return false, (own and "You are" or ns.Name(name) .. " is") .. " already on sabbatical." end
  local rel = ns.War.Relic()
  if rel.state == "borne" and ns.SameName(rel.bearer, name) then return false, "The Grail must pass to another first." end
  if not ns.IAmOfficer() then
    for _, l in ipairs(Grace.LeavesOf(name)) do
      if ns.Now() - l.from < R.LEAVE_EVERY * 86400 then
        return false, "One leave every three months. Your last began " .. ns.FormatDate(l.from) .. ". An officer can grant another."
      end
    end
  end
  local t = ns.Now()
  if not ns.Data.Put("leaves", ns.NewId(), { who = name, from = t, till = t + weeks * 7 * 86400, by = me, at = t }) then return false, "The shard would not write it." end
  ns.Data.Chronicle("sabbatical", ns.Name(name) .. " takes a sabbatical until " .. ns.FormatDate(t + weeks * 7 * 86400) .. ".")
  return true
end

function Keeping.Return(quiet)
  local me = ns.PlayerName()
  local l = Grace.OnLeave(me)
  if not l then return false, "You aren't on sabbatical." end
  local d = ns.Data.Get("leaves", l.key)
  local c = {}
  for k, v in pairs(d) do c[k] = v end
  c.ended = ns.Now()
  local ok = ns.Data.Put("leaves", l.key, c) -- the member may always end their own leave (Data.TAKEOVER)
  if ok then
    ns.Announce("Welcome back to the road.", 1, 0.9, 0.6, "bell")
    ns.Data.Chronicle("sabbatical", me .. " has returned from sabbatical. The Order welcomes them home.")
  end
  return ok
end
ns.Data.TAKEOVER.leaves = function(b, d) return ns.SameName(b, d.who) end

-- Earning Grace means I am back. (A small mark or an offering doesn't; neither does what an officer writes.)
ns.On("DEED", function(src)
  local def = R.SOURCES[src]
  if def and def.by == "self" and (def.pts or 0) > 0 and ns.Data.Ready() and Grace.OnLeave(ns.PlayerName()) then Keeping.Return() end
end)
ns.On("ROW_ARRIVED", function(coll, key)
  if coll ~= "leaves" then return end
  local d = ns.Data.Get("leaves", key)
  if d and type(d.ended) == "number" and ns.Now() - d.ended < 600 then
    ns.Announce(ns.Name(d.who) .. " has returned from sabbatical.", 1, 0.9, 0.6, "bell")
  end
end)

----------------------------------------------------------------------
-- Warnings
----------------------------------------------------------------------
local function first(name, need, from, to, peaceEnds)
  for day = from, to do
    local t = ns.Now() + day * 86400
    if (not peaceEnds or t >= peaceEnds) and Grace.At(name, t).total < need then return day end
  end
end

-- Days until a member wavers if they do nothing more: 0 = now, nil = not within `within` days, or can't.
function Keeping.DaysLeft(name, within)
  local cur = R.RANKS[ns.RankStep(name) or 0]
  if not cur or cur.officer or not cur.grace then return nil end
  if Grace.BelowRank(name) then return 0 end
  local p = ns.Data.Get("profiles", ns.NameKey(name))
  local peace = p and type(p.rankAt) == "number" and p.rank == ns.RankStep(name) and p.rankAt + R.PEACE_DAYS * 86400 or nil
  -- by weeks, then by the day
  within = within or 180
  for d = 7, within + 6, 7 do
    if first(name, cur.grace, d, d, peace) then return first(name, cur.grace, math.max(1, d - 6), d, peace) or d end
  end
end

function Keeping.Warn()
  if not ns.Data.Ready() or not ns.char then return end
  local me = ns.PlayerName()
  local need = Grace.RankNeed(me)
  local w = ns.char.warned
  if not w or w.rank ~= ns.RankStep(me) then w = { rank = ns.RankStep(me) }; ns.char.warned = w end
  if ns.IsOfficer(me) or Grace.OnLeave(me) then return end
  local left = Keeping.DaysLeft(me, R.WARN_DAYS)
  if left == nil then w.dim, w.waver = nil, nil; return end
  local g = Grace.Compute(me)
  local rank = R.RankName(ns.RankKey(me))
  if left == 0 then
    if w.waver then return end
    w.waver, w.dim = true, true
    ns.Announce("Your light wavers.", 1, 0.7, 0.35, "warn")
    ns.Print("Your Grace has faded below what a " .. rank .. " keeps. You hold your rank, but can't spend Grace, stand sponsor or bear the Grail until you climb back. " ..
      (need - g.total) .. " more Grace restores it.")
    return "waver"
  end
  if w.dim and left <= R.WARN_DAYS then return end
  w.dim, w.waver = true, nil
  local short = math.max(1, need - Grace.At(me, ns.Now() + R.WARN_DAYS * 86400).total)
  ns.Announce("Your light is dimming.", 1, 0.8, 0.45, "chime")
  ns.Print("In about " .. left .. (left == 1 and " day" or " days") .. " your Grace will fade below what a " .. rank .. " keeps. " .. short ..
    " Grace in the next two weeks holds it. Going away? Take a sabbatical on your Service Record, and it won't fade.")
  return "dim"
end

----------------------------------------------------------------------
-- Promotions: each shard notes when its owner's rank changed, for the month's peace.
----------------------------------------------------------------------
function Keeping.NoteRank(row, old)
  local step = ns.RankStep(ns.PlayerName())
  row.rank, row.rankAt = step, old and old.rankAt
  if old and old.rank and old.rank ~= step then
    row.rankAt = (step > old.rank and step > R.RANK_STEP.pilgrim) and ns.Now() or nil
  end
  return row
end

ns.On("DATA_READY", function()
  if not C_Timer then return end
  C_Timer.After(180, function() ns.Try("Keeping.Warn", Keeping.Warn) end)
  C_Timer.NewTicker(1800, function() ns.Try("Keeping.Warn", Keeping.Warn) end)
end)
