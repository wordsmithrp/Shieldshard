-- Shieldshard: campaigns. A story told in chapters, each with work for the whole Order.
--   * camps[id] = { id, title, blurb, by, at, ended }: a campaign begun.
--   * acts["id#n"] = { camp, n, idx, title, text, need, goals, choice, by, at, ended, close, chosen, sum, hands }: a chapter
--     opened, n in the order they were opened. need: "all" or "any" of its goals, or "hand" (the storyteller says when).
--   * votes["id#n#member"] = { act, who, pick, at }; notes[id] = { camp, text, by, at }: word from the storyteller.
--   * What is still to come is never sent. The whole tale (ns.db.tales) stays on the storyteller's own computer, and only
--     their shard opens the next chapter: by their hand, or by itself once the work is done, while they are in the world.
--   * Once a chapter's work is done, each member who lent a hand is given a little Grace by their own shard. No one is
--     marked for a chapter they missed, and every chapter past can still be read.
local ADDON, ns = ...
local R, Goals = ns.Rules, ns.Goals

local Camps = {}
ns.Camps = Camps

R.CHAPTER_DAYS = 28 -- the longest a chapter's goals stay open
R.CHAPTER_TEXT, R.CHAPTER_CLOSE, R.NOTE_TEXT, R.BLURB_TEXT = 1600, 800, 400, 400
R.TALE_CHAPTERS = 40
R.AGE_DAYS.votes, R.AGE_DAYS.notes = 120, 120

local function str(v, most) return type(v) == "string" and #v <= most end
local function whole(v, lo, hi) return type(v) == "number" and v == math.floor(v) and v >= lo and v <= hi end
local function para(s, most) -- a page of writing: lines kept, everything else made safe
  s = ns.Trim((s or ""):gsub("\r", ""):gsub("%z", ""):gsub("|", "/"))
  if #s > most then
    s = s:sub(1, most)
    while #s > 0 and s:byte(-1) >= 128 do s = s:sub(1, -2) end -- never half a letter
  end
  return s
end
Camps._Para = para

-- The High Clerist and the Loremaster tell the Order's story.
function Camps.MayTell(name) return ns.IsHighClerist(name) or ns.Data.HoldsOffice(name, "loremaster") end

----------------------------------------------------------------------
-- What a receiving shard asks (Data.lua)
----------------------------------------------------------------------
function Camps.Valid(b, d, key)
  return Camps.MayTell(b) and key == d.id and #key <= 24 and not key:find("#", 1, true) and d.title ~= "" and #d.title <= 80 and #d.blurb <= R.BLURB_TEXT
    and d.at <= ns.Now() + 3600
end
local function goalOf(d, i)
  local g = d.goals[i]
  return { id = d.camp .. "-" .. d.n .. "-" .. i, deed = g.deed, place = g.place, count = g.count, scope = "order", from = d.at,
    till = math.min(d.ended or math.huge, d.at + R.CHAPTER_DAYS * 86400) }
end
function Camps.ValidAct(b, d, key)
  if not Camps.MayTell(b) or not whole(d.n, 1, 99) or key ~= d.camp .. "#" .. d.n or #d.camp > 24 then return false end
  if d.title == "" or #d.title > 80 or #d.text > R.CHAPTER_TEXT or d.at > ns.Now() + 3600 then return false end
  if d.need ~= "all" and d.need ~= "any" and d.need ~= "hand" then return false end
  if d.close ~= nil and not str(d.close, R.CHAPTER_CLOSE) or d.hands ~= nil and not str(d.hands, 400) then return false end
  if #d.goals > 3 or (#d.goals == 0 and d.need ~= "hand") then return false end
  for k in pairs(d.goals) do if not whole(k, 1, 3) then return false end end
  if d.ended and d.ended <= d.at then return false end
  for i = 1, #d.goals do if type(d.goals[i]) ~= "table" or not Goals.Valid(goalOf(d, i)) then return false end end
  if d.sum ~= nil then
    if type(d.sum) ~= "table" then return false end
    for i = 1, #d.goals do if not whole(d.sum[i], 0, 1e6) then return false end end
  end
  if d.choice ~= nil then
    local c = d.choice
    if type(c) ~= "table" or not str(c.q, 120) or type(c.opts) ~= "table" or #c.opts < 2 or #c.opts > 4 then return false end
    for i = 1, #c.opts do if not str(c.opts[i], 80) then return false end end
    if d.chosen ~= nil and not whole(d.chosen, 1, #c.opts) then return false end
  end
  return true
end
function Camps.ValidNote(b, d) return Camps.MayTell(b) and d.text ~= "" and #d.text <= R.NOTE_TEXT end
function Camps.ValidVote(b, d, key) return ns.NameKey(b) == ns.NameKey(d.who) and key == d.act .. "#" .. ns.NameKey(b) and whole(d.pick, 1, 4) end

----------------------------------------------------------------------
-- Reading
----------------------------------------------------------------------
-- Every campaign, newest first: { id, d }
function Camps.List()
  local out = {}
  for id, d in ns.Data.Each("camps") do out[#out + 1] = { id = id, d = d } end
  table.sort(out, function(a, b) return a.d.at > b.d.at end)
  return out
end
-- The campaign being told now, or nil.
function Camps.Now()
  for _, c in ipairs(Camps.List()) do if not c.d.ended then return c end end
end
-- A campaign's chapters in the order they were opened: { key, d }
function Camps.Acts(id)
  local out = {}
  for key, d in ns.Data.Each("acts") do if d.camp == id then out[#out + 1] = { key = key, d = d } end end
  table.sort(out, function(a, b) return a.d.n < b.d.n end)
  return out
end
function Camps.Current(id)
  local list = Camps.Acts(id)
  local a = list[#list]
  return a and not a.d.ended and a or nil
end

-- How a chapter stands: { goals = { { g, n, done } }, met, done, by = { names }, mine }
function Camps.State(d)
  local st = { goals = {}, met = false, done = 0, by = {}, mine = false }
  local had = {}
  for i = 1, #d.goals do
    local g = goalOf(d, i)
    local s = Goals.State(g)
    local n = math.max(s.n, d.sum and d.sum[i] or 0) -- progress from long ago is let go; the sum stays
    local done = n >= g.count
    st.goals[i] = { g = g, n = n, done = done }
    if done then st.done = st.done + 1 end
    for _, x in ipairs(s.by) do
      local k = ns.NameKey(x.who)
      if not had[k] then had[k] = true; st.by[#st.by + 1] = x end
      if k == ns.NameKey(ns.PlayerName()) then st.mine = true end
    end
  end
  table.sort(st.by, function(a, b) return a.who < b.who end)
  if #d.goals > 0 then
    if d.need == "all" then st.met = st.done == #d.goals elseif d.need == "any" then st.met = st.done > 0 end
  end
  return st
end

-- { counts = { n, n, .. }, total, mine, lead (nil when level or empty) }
function Camps.Votes(key, d)
  local out = { counts = {}, total = 0 }
  if not d.choice then return out end
  for i = 1, #d.choice.opts do out.counts[i] = 0 end
  for _, v in ns.Data.Each("votes") do
    if v.act == key and out.counts[v.pick] and ns.IsGuildmate(v.who) and v.at <= (d.ended or math.huge) then
      out.counts[v.pick] = out.counts[v.pick] + 1
      out.total = out.total + 1
      if ns.SameName(v.who, ns.PlayerName()) then out.mine = v.pick end
    end
  end
  local best = 0
  for i, n in ipairs(out.counts) do if n > best then best, out.lead = n, i elseif n == best then out.lead = nil end end
  return out
end
function Camps.Vote(key, pick)
  local d = ns.Data.Get("acts", key)
  if not d or not d.choice or d.ended then return false, "That choice has been made." end
  if not d.choice.opts[pick or 0] then return false, "Choose one." end
  return ns.Data.Put("votes", key .. "#" .. ns.NameKey(ns.PlayerName()), { act = key, who = ns.PlayerName(), pick = pick, at = ns.Now() })
end

-- The storyteller's notes on a campaign, newest first.
function Camps.Notes(id)
  local out = {}
  for key, d in ns.Data.Each("notes") do if d.camp == id then out[#out + 1] = { key = key, d = d } end end
  table.sort(out, function(a, b) return a.d.at > b.d.at end)
  return out
end
function Camps.Note(text)
  local c = Camps.Now()
  if not Camps.MayTell(ns.PlayerName()) then return false, "Only the High Clerist and the Loremaster leave notes." end
  if not c then return false, "No campaign is being told." end
  text = para(text, R.NOTE_TEXT)
  if text == "" then return false, "Write something first." end
  return ns.Data.Put("notes", ns.NewId(), { camp = c.id, text = text, by = ns.PlayerName(), at = ns.Now() })
end
function Camps.StrikeNote(key) return Camps.MayTell(ns.PlayerName()) and ns.Data.Delete("notes", key) end

----------------------------------------------------------------------
-- The tale as written: only on this computer.
-- tale = { id, title, blurb, chapters = { { title, text, close, need, auto, goals, choice = { q, opts = { { text, to } } }, to } }, camp, idx }
--   to: which chapter follows (nil: the next one; 0: the end). camp, idx: the campaign it is being told as, and where it is.
----------------------------------------------------------------------
function Camps.Tales()
  local g = ns.GuildKey() or "?"
  ns.db.tales = ns.db.tales or {}
  ns.db.tales[g] = ns.db.tales[g] or {}
  return ns.db.tales[g]
end
function Camps.NewChapter(title) return { title = title or "A new chapter", text = "", close = "", need = "all", auto = true, goals = {} } end
function Camps.NewTale(title)
  local t = { id = ns.NewId(), title = title or "A new tale", blurb = "", chapters = { Camps.NewChapter("The first chapter") }, at = ns.Now() }
  Camps.Tales()[t.id] = t
  return t
end
-- The tale on this computer that a campaign is being told from.
function Camps.TaleOf(campId)
  for _, t in pairs(Camps.Tales()) do if t.camp == campId then return t end end
end

-- What is wrong with a tale, or nil. Also where: the chapter's number.
function Camps.Faults(t)
  if ns.Trim(t.title or "") == "" then return "The tale needs a title." end
  if #t.chapters == 0 then return "The tale needs a chapter." end
  for i, c in ipairs(t.chapters) do
    local at = "Chapter " .. i .. ": "
    if ns.Trim(c.title or "") == "" then return at .. "it needs a title.", i end
    if ns.Trim(c.text or "") == "" then return at .. "it needs its words.", i end
    if #para(c.text, 1e6) > R.CHAPTER_TEXT then return at .. "its words run too long, by " .. (#para(c.text, 1e6) - R.CHAPTER_TEXT) .. " letters.", i end
    if #para(c.close, 1e6) > R.CHAPTER_CLOSE then return at .. "its closing words run too long.", i end
    if #c.goals > 3 then return at .. "three goals at most.", i end
    if #c.goals == 0 and c.need ~= "hand" then return at .. "give it a goal, or let the storyteller say when it ends.", i end
    for j, g in ipairs(c.goals) do
      if not Goals.Valid({ id = "x", deed = g.deed, place = g.place, count = g.count, scope = "order", from = 1, till = 2 }) then return at .. "goal " .. j .. " asks something the shard can't count.", i end
    end
    local function leads(to) return to == nil or to == 0 or (whole(to, 1, #t.chapters) and to ~= i) end
    if not leads(c.to) then return at .. "it leads to a chapter that isn't there.", i end
    if c.choice then
      if ns.Trim(c.choice.q or "") == "" or #c.choice.q > 120 then return at .. "the choice needs a question.", i end
      if #c.choice.opts < 2 or #c.choice.opts > 4 then return at .. "a choice has two to four answers.", i end
      for _, o in ipairs(c.choice.opts) do
        if ns.Trim(o.text or "") == "" or #o.text > 80 then return at .. "an answer is empty, or too long.", i end
        if not leads(o.to) then return at .. "an answer leads to a chapter that isn't there.", i end
      end
    end
  end
end

----------------------------------------------------------------------
-- Telling it
----------------------------------------------------------------------
local function openChapter(t, idx)
  local c, n = t.chapters[idx], 1
  for _, a in ipairs(Camps.Acts(t.camp)) do n = math.max(n, a.d.n + 1) end
  local goals = {}
  for i, g in ipairs(c.goals) do goals[i] = { deed = g.deed, place = g.place, count = g.count } end
  local choice
  if c.choice then
    choice = { q = ns.Clean(c.choice.q, 120), opts = {} }
    for i, o in ipairs(c.choice.opts) do choice.opts[i] = ns.Clean(o.text, 80) end
  end
  local d = { camp = t.camp, n = n, idx = idx, title = ns.Clean(c.title, 80), text = para(c.text, R.CHAPTER_TEXT), need = c.need, goals = goals, choice = choice, by = ns.PlayerName(), at = ns.Now() }
  if not ns.Data.Put("acts", t.camp .. "#" .. n, d) then return false end
  t.idx = idx
  ns.Data.Chronicle("campaign", "A chapter opens in " .. t.title .. ": " .. d.title .. ".")
  Goals.Soon(1)
  return true
end

function Camps.Begin(t)
  if not Camps.MayTell(ns.PlayerName()) then return false, "Only the High Clerist and the Loremaster tell the Order's story." end
  if Camps.Now() then return false, "A campaign is already being told. Let it end first." end
  local why = Camps.Faults(t)
  if why then return false, why end
  local id = "c" .. ns.NewId()
  if not ns.Data.Put("camps", id, { id = id, title = ns.Clean(t.title, 80), blurb = para(t.blurb, R.BLURB_TEXT), by = ns.PlayerName(), at = ns.Now() }) then return false, "The shard would not begin it." end
  t.camp, t.idx = id, nil
  ns.Data.Chronicle("campaign", "A tale begins: " .. t.title .. ".")
  if not openChapter(t, 1) then return false, "The first chapter would not open." end
  return true
end

local function copy(d) local c = {}; for k, v in pairs(d) do c[k] = v end; return c end

-- Where a chapter leads, given the answer chosen: a chapter number, or 0 for the end.
function Camps.Leads(t, idx, pick)
  local c = t.chapters[idx]
  if not c then return 0 end
  local to
  if c.choice and pick and c.choice.opts[pick] then to = c.choice.opts[pick].to end
  to = to or c.to or idx + 1
  return t.chapters[to] and to or 0
end

-- Close the chapter that stands and open what follows. `pick`: the answer chosen, when the chapter asks one.
function Camps.Advance(pick)
  if not Camps.MayTell(ns.PlayerName()) then return false, "Only the storyteller may." end
  local c = Camps.Now()
  if not c then return false, "No campaign is being told." end
  local t = Camps.TaleOf(c.id)
  if not t then return false, "The rest of this tale is on another computer. Bring it here with \"Read in a tale\"." end
  local a = Camps.Current(c.id)
  if a then
    local d = copy(a.d)
    if d.choice and not d.choice.opts[pick or 0] then return false, "Choose which way the Order goes." end
    if ns.Now() <= d.at then return false, "Wait a moment." end
    local st, names = Camps.State(d), {}
    for _, x in ipairs(st.by) do names[#names + 1] = { who = x.who } end
    d.sum = {}
    for i, g in ipairs(st.goals) do d.sum[i] = math.min(g.n, 1e6) end
    d.ended, d.chosen = ns.Now(), d.choice and pick or nil
    d.hands = #names > 0 and ns.Clean(ns.Writs._Names(names), 400) or nil
    local src = t.chapters[d.idx or t.idx or 0]
    local words = src and para(src.close, R.CHAPTER_CLOSE) or ""
    d.close = words ~= "" and words or nil
    if not ns.Data.Put("acts", a.key, d) then return false, "The shard would not close the chapter." end
    ns.Data.Chronicle("campaign", "A chapter closes in " .. t.title .. ": " .. d.title .. "." .. (d.chosen and (" The Order chose: " .. d.choice.opts[d.chosen] .. ".") or "")
      .. (d.hands and (" By the hand of " .. d.hands .. ".") or ""))
  end
  local to = Camps.Leads(t, t.idx or 0, pick)
  if t.idx == nil then to = 1 end
  if to == 0 then return Camps.End() end
  if not openChapter(t, to) then return false, "The next chapter would not open. Try again in a moment." end
  return true
end

function Camps.End()
  if not Camps.MayTell(ns.PlayerName()) then return false, "Only the storyteller may." end
  local c = Camps.Now()
  if not c then return false, "No campaign is being told." end
  local a = Camps.Current(c.id)
  if a then local d = copy(a.d); d.ended = math.max(ns.Now(), d.at + 1); ns.Data.Put("acts", a.key, d) end
  local d = copy(c.d)
  d.ended = ns.Now()
  if not ns.Data.Put("camps", c.id, d) then return false, "The shard would not end it." end
  local t = Camps.TaleOf(c.id)
  if t then t.camp, t.idx = nil, nil end
  ns.Data.Chronicle("campaign", "The tale is told: " .. d.title .. ".")
  return true, "ended"
end

-- The storyteller's shard turns the page by itself when the work is done and nothing is left to choose.
local turning
function Camps.Look()
  if turning or not ns.Data.Ready() or not Camps.MayTell(ns.PlayerName()) then return end
  local c = Camps.Now()
  local t = c and Camps.TaleOf(c.id)
  local a = t and Camps.Current(c.id)
  if not a or a.d.choice or not Camps.State(a.d).met then return end
  local src = t.chapters[a.d.idx or 0]
  if not src or not src.auto then return end
  turning = a.key
  C_Timer.After(45, function() -- long enough for late word of who lent a hand
    turning = nil
    local now = Camps.Current(c.id)
    if now and now.key == a.key and Camps.State(now.d).met then ns.Try("Camps.Advance", Camps.Advance) end
  end)
end

----------------------------------------------------------------------
-- Goals, and thanks to those who lent a hand
----------------------------------------------------------------------
local function memory(key)
  ns.char.camps = ns.char.camps or {}
  local m = ns.char.camps[key]
  if not m then m = { at = ns.Now() }; ns.char.camps[key] = m end
  return m
end
local function recent()
  local out, t = {}, ns.Now()
  for key, d in ns.Data.Each("acts") do if t - (d.ended or d.at) < 45 * 86400 then out[#out + 1] = { key = key, d = d } end end
  return out
end
Goals.Source("campaign", {
  each = function()
    local out = {}
    for _, a in ipairs(recent()) do for i = 1, #a.d.goals do out[#out + 1] = goalOf(a.d, i) end end
    return out
  end,
  done = function(g)
    local m = memory(g.id)
    if not m.met then
      m.met = true
      if Goals.Open(g) then ns.Announce("Done, for our story: " .. Goals.Title(g) .. ".", 1, 0.9, 0.55, "chime") end
    end
    Camps.Settle()
    Camps.Look()
  end,
  moved = function(g, st)
    if not st.mine or not Goals.Open(g) then return end
    local m, n = memory(g.id), st.mine.n + st.mine.h
    if n > (m.told or 0) then m.told = n; ns.Print("Our story: " .. Goals.Progress(g, st.n) .. ".") end
  end,
})

function Camps.Settle()
  if not ns.Data.Ready() or not ns.char or not ns.IsGuildmate(ns.PlayerName()) then return end
  for _, a in ipairs(recent()) do
    local m = memory(a.key)
    if not m.paid and #a.d.goals > 0 then
      local st = Camps.State(a.d)
      if st.mine and (st.met or a.d.ended) then
        m.paid = true
        local ref = a.d.camp .. "-" .. a.d.n
        if not ns.Grace.Settled("chapter", ref, ns.PlayerName()) then
          if ns.Grace.Earn("chapter", ref, a.d.title) then ns.Print("You lent your hand to our story. The shard remembers.") end
        end
      end
    end
  end
end

----------------------------------------------------------------------
-- Word of it
----------------------------------------------------------------------
ns.On("ROW_ARRIVED", function(coll, key)
  if coll ~= "camps" and coll ~= "acts" and coll ~= "notes" then return end
  local d = ns.Data.Get(coll, key)
  if not d then return end
  if coll == "acts" and d.ended then C_Timer.After(5, function() ns.Try("Camps.Settle", Camps.Settle) end) end
  if ns.Now() - (d.ended or d.at) > 600 then return end
  local m = memory(coll .. ":" .. key .. (d.ended and ":end" or ""))
  if m.heard then return end
  m.heard = true
  if coll == "camps" then
    ns.Announce(d.ended and ("The tale is told: " .. d.title .. ".") or ("A tale begins: " .. d.title .. "."), 0.95, 0.85, 0.5, "bell")
  elseif coll == "acts" then
    if d.ended then ns.Print("The chapter closes: " .. d.title .. ".")
    else ns.Announce("A new chapter: " .. d.title .. ".", 0.95, 0.85, 0.5, "bell"); ns.Print("Read it in the shard, under Story.") end
  else ns.Print("|cffe8d27aA note from " .. ns.Short(d.by) .. ":|r " .. d.text:gsub("\n+", " ")) end
end)
ns.On("DATA_READY", function()
  C_Timer.NewTicker(120, function() ns.Try("Camps.Look", Camps.Look) end)
  C_Timer.After(60, function()
    for k, m in pairs(ns.char.camps or {}) do if ns.Now() - (m.at or 0) > 120 * 86400 then ns.char.camps[k] = nil end end
    ns.Try("Camps.Settle", Camps.Settle)
    local c = Camps.Now()
    local a = c and Camps.Current(c.id)
    if a then
      local m = memory("acts:" .. a.key)
      if not m.heard then m.heard = true; ns.Print("|cffe8d27aA new chapter in " .. c.d.title .. ":|r " .. a.d.title .. ". (/shard story)") end
    end
  end)
end)

----------------------------------------------------------------------
-- A tale as plain text, to write elsewhere, keep, or pass to another storyteller.
----------------------------------------------------------------------
Camps.SAMPLE = [[TALE: The Drowned Bell
ABOUT: Something is ringing under Baradin Bay.

CHAPTER: One stroke at midnight
GOAL: gather | Wetlands | 3
GOAL: light | any | 2
TEXT:
The harbor folk heard it first. One stroke, far out, where no bell has hung in forty years.
Go to the shore together, and keep the lamps burning.
CLOSING:
It rang again as the lamps caught. Two strokes this time. It is counting.

CHAPTER: What the tide gave back
NEED: any
GOAL: kills | Wetlands | 5
GOAL: hours | any | 4
TEXT:
A rope came ashore, still wet, tied in a knot no living sailor uses.
CHOICE: What shall we do with the bell?
- Raise it -> 3
- Leave it to the sea -> end

CHAPTER: The bell comes home
NEED: storyteller
TEXT:
We hauled until dawn.
NEXT: end
]]

function Camps.Write(t)
  local o = { "TALE: " .. (t.title or ""), "ABOUT: " .. ((t.blurb or ""):gsub("%s*\n%s*", " ")) }
  local function to(v) return v == 0 and "end" or tostring(v) end
  for _, c in ipairs(t.chapters) do
    o[#o + 1] = ""
    o[#o + 1] = "CHAPTER: " .. (c.title or "")
    o[#o + 1] = "NEED: " .. (c.need == "hand" and "storyteller" or c.need)
    if not c.auto then o[#o + 1] = "TURN: by hand" end
    for _, g in ipairs(c.goals) do o[#o + 1] = "GOAL: " .. g.deed .. " | " .. (g.place or "any") .. " | " .. g.count end
    if c.to then o[#o + 1] = "NEXT: " .. to(c.to) end
    if c.choice then
      o[#o + 1] = "CHOICE: " .. c.choice.q
      for _, a in ipairs(c.choice.opts) do o[#o + 1] = "- " .. a.text .. (a.to and (" -> " .. to(a.to)) or "") end
    end
    o[#o + 1] = "TEXT:"
    o[#o + 1] = c.text or ""
    if ns.Trim(c.close or "") ~= "" then o[#o + 1] = "CLOSING:"; o[#o + 1] = c.close end
  end
  return table.concat(o, "\n") .. "\n"
end

-- Returns a tale (not yet kept), or nil and what is wrong with which line.
function Camps.Read(text)
  local t, c, into = nil, nil, nil
  local n = 0
  local function lead(v) v = ns.Trim(v):lower(); if v == "end" then return 0 end return tonumber(v) end
  for line in ((text or ""):gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
    n = n + 1
    local key, rest = line:match("^%s*(%u+):%s*(.-)%s*$")
    local known = key and ({ TALE = 1, ABOUT = 1, CHAPTER = 1, NEED = 1, TURN = 1, GOAL = 1, NEXT = 1, CHOICE = 1, TEXT = 1, CLOSING = 1 })[key]
    if known then
      into = nil
      if key == "TALE" then
        if t then return nil, "Line " .. n .. ": one tale at a time." end
        t = { id = ns.NewId(), title = ns.Clean(rest, 80), blurb = "", chapters = {}, at = ns.Now() }
      elseif not t then return nil, "It should begin with TALE: and its title."
      elseif key == "ABOUT" then t.blurb = para(rest, R.BLURB_TEXT)
      elseif key == "CHAPTER" then
        if #t.chapters >= R.TALE_CHAPTERS then return nil, "Line " .. n .. ": too many chapters." end
        c = Camps.NewChapter(ns.Clean(rest, 80))
        t.chapters[#t.chapters + 1] = c
      elseif not c then return nil, "Line " .. n .. ": " .. key .. " belongs inside a chapter."
      elseif key == "NEED" then
        local v = rest:lower()
        c.need = v == "any" and "any" or (v == "storyteller" or v == "hand") and "hand" or v == "all" and "all" or nil
        if not c.need then return nil, "Line " .. n .. ": NEED is all, any or storyteller." end
      elseif key == "TURN" then c.auto = not rest:lower():find("hand", 1, true)
      elseif key == "NEXT" then
        c.to = lead(rest)
        if not c.to then return nil, "Line " .. n .. ": NEXT is a chapter's number, or end." end
      elseif key == "CHOICE" then c.choice = { q = ns.Clean(rest, 120), opts = {} }; into = "opts"
      elseif key == "TEXT" or key == "CLOSING" then into = key == "TEXT" and "text" or "close"; c[into] = rest
      elseif key == "GOAL" then
        local deed, place, count = rest:match("^(.-)%s*|%s*(.-)%s*|%s*(%d+)$")
        local def = Goals.DEED[(deed or ""):lower()]
        if not def then return nil, "Line " .. n .. ": a goal is written: deed | place or any | how many. The deeds are listed in the toolset." end
        place = place:lower() ~= "any" and place ~= "" and ns.Clean(place, 60) or nil
        if place and def.place == "shrine" and not R.SHRINE[place] then
          local found
          for k, s in pairs(R.SHRINE) do if s.name:lower() == place:lower() or k == place:lower() then found = k end end
          if not found then return nil, "Line " .. n .. ": no shrine is called \"" .. place .. "\"." end
          place = found
        end
        if #c.goals >= 3 then return nil, "Line " .. n .. ": three goals at most to a chapter." end
        c.goals[#c.goals + 1] = { deed = def.key, place = place, count = tonumber(count) }
      end
    elseif into == "opts" then
      local a = line:match("^%s*%-%s*(.-)%s*$")
      if a then
        local words, to = a:match("^(.-)%s*%->%s*(%w+)$")
        local v = to and lead(to)
        if to and not v then return nil, "Line " .. n .. ": an answer leads to a chapter's number, or end." end
        c.choice.opts[#c.choice.opts + 1] = { text = ns.Clean(words or a, 80), to = v }
      elseif ns.Trim(line) ~= "" then return nil, "Line " .. n .. ": an answer begins with a dash." end
    elseif into then c[into] = c[into] .. (c[into] ~= "" and "\n" or "") .. line
    elseif ns.Trim(line) ~= "" then return nil, "Line " .. n .. ": I don't know what this is. Story goes under TEXT:." end
  end
  if not t then return nil, "There is no tale here." end
  for _, x in ipairs(t.chapters) do x.text, x.close = para(x.text, 1e6), para(x.close, 1e6); if #x.goals == 0 then x.need = "hand" end end
  local why = Camps.Faults(t)
  if why then return nil, why end
  return t
end

-- Keep a tale that was read in. If it is the one being told now, the telling goes on from here.
function Camps.Keep(t)
  Camps.Tales()[t.id] = t
  local c = Camps.Now()
  if c and c.d.title == ns.Clean(t.title, 80) and not Camps.TaleOf(c.id) then
    local acts = Camps.Acts(c.id)
    local last = acts[#acts]
    t.camp, t.idx = c.id, last and last.d.idx or nil
    return true, "The telling goes on from this computer."
  end
  return true
end
