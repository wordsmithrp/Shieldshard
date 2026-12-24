-- Shieldshard: the shared record. Every row is { t = stamp, b = author, d = fields, x = deleted }.
-- Rows travel between guildmates; the newest stamp wins, and each collection says who may write it.
-- A row deleted is kept as a tombstone (x = true) so the deletion travels too.
local ADDON, ns = ...

local Data = {}
ns.Data = Data

Data.COLLECTIONS = { "offices", "rites", "vows", "rulings", "grace", "anathema", "debts", "book",
  "shrines", "lights", "desecrations", "worthy", "relic", "calls", "answers", "deeds",
  "profiles", "bonds", "epithets", "marks", "sessions", "responses", "penitents", "floors", "declarations", "grailquest", "chapters",
  "debtends", "tally", "falls", "regard", "honors", "laurels", "styles", "foetitles", "leaves", "intentions", "hunts", "goals", "gifts",
  "verses", "questions", "liturgies", "relics", "relichist", "signs", "crafts", "rides", "riders", "stories", "writs", "progress", "pages", "opened", "found", "picks",
  "arms", "won", "camps", "acts", "votes", "notes",
  "coffers", "pledges", "mottos" }
-- Rows that change hands: anyone the rules allow may write them, whoever wrote them last.
Data.SHARED = { relic = true, honors = true, relics = true }
-- Rows not announced as they are written, only traded when shards catch up: large, and never urgent.
Data.QUIET = { crafts = true, stories = true }
Data.VALID = {}
for _, c in ipairs(Data.COLLECTIONS) do Data.VALID[c] = true end

local store -- this guild's collections
local ready = false

function Data.Ready() return ready end

function Data.EnsureGuild()
  if ns.practice then return end
  local g = ns.GuildKey()
  if not g or not ns.db then return end
  ns.db.guilds[g] = ns.db.guilds[g] or {}
  local gs = ns.db.guilds[g]
  gs.colls = gs.colls or {}
  for _, c in ipairs(Data.COLLECTIONS) do gs.colls[c] = gs.colls[c] or {} end
  store = gs.colls
  if not ready then
    ready = true
    ns.Fire("DATA_READY")
  end
end

-- Test hook: use a given table as the store.
function Data._UseStore(colls)
  store = colls
  for _, c in ipairs(Data.COLLECTIONS) do store[c] = store[c] or {} end
  ready = true
end

-- Practice.lua: the store as it is, to put back.
function Data._Store() return store end

function Data.Raw(coll) return store and store[coll] end

-- The fields of a live row, or nil.
function Data.Get(coll, key)
  local rec = store and store[coll] and store[coll][key]
  if not rec or rec.x then return nil end
  return rec.d, rec
end

-- Iterate live rows: for key, d, rec in Data.Each("vows") do ... end
function Data.Each(coll)
  local t = store and store[coll] or {}
  local k
  return function()
    while true do
      local rec
      k, rec = next(t, k)
      if k == nil then return nil end
      if not rec.x then return k, rec.d, rec end
    end
  end
end

-- A collection's live rows by the member they are about, so one member's record doesn't mean reading everyone's.
-- `field` names the member. Returns { { key, d, rec } } for this member, in no order.
local byName = {}
ns.On("DATA_CHANGED", function(coll) if coll == nil then byName = {} else byName[coll] = nil end end)
function Data.OfMember(coll, field, name)
  local ix = byName[coll]
  if not ix or ix.store ~= store then
    ix = { store = store, of = {}, loose = {} }
    for key, d, rec in Data.Each(coll) do
      local k = ns.NameKey(d[field])
      local row = { key, d, rec }
      -- a name with no surname may stand for several: those are always looked at
      if k:find(" ", 1, true) then ix.of[k] = ix.of[k] or {}; table.insert(ix.of[k], row) else ix.loose[#ix.loose + 1] = row end
    end
    byName[coll] = ix
  end
  local k, out = ns.NameKey(name), {}
  if not k:find(" ", 1, true) then
    for _, rows in pairs(ix.of) do for _, r in ipairs(rows) do if ns.SameName(r[2][field], name) then out[#out + 1] = r end end end
  else
    for _, r in ipairs(ix.of[k] or {}) do out[#out + 1] = r end
  end
  for _, r in ipairs(ix.loose) do if ns.SameName(r[2][field], name) then out[#out + 1] = r end end
  return out
end

----------------------------------------------------------------------
-- Who may write what. `b` is the author, checked against this client's guild roster.
----------------------------------------------------------------------
local function grace(b, d)
  if d.src == "ledger" then
    return ns.IsHighClerist(b) and type(d.who) == "string" and type(d.month) == "string" and type(d.pts) == "number"
  end
  local src = ns.Rules.SOURCES[d.src or ""]
  if not src or type(d.who) ~= "string" then return false end
  if src.var then
    -- the row carries its own amount: whole, on the right side of nothing, and no more than the most
    local n = type(d.pts) == "number" and d.pts * src.var or 0
    if n ~= math.floor(n) or n < 1 or n > src.most then return false end
  end
  if src.by == "self" then return ns.SameName(b, d.who) end
  if src.by == "officer" then return ns.IsOfficer(b) or Data.PreceptorCredits(b, d) end
  if src.by == "peer" then return not ns.SameName(b, d.who) and ns.IsGuildmate(b) end
  if src.by == "high" then
    return ns.IsHighClerist(b) and type(d.pts) == "number" and d.pts == math.floor(d.pts) and d.pts ~= 0
      and d.pts >= src.min and d.pts <= src.max
  end
  return false
end

local function mine(b, d) return ns.SameName(b, d.who) end
local function str(v, most) return type(v) == "string" and v ~= "" and #v <= most end
local ALLOWED = {
  -- a member's professions and recipes: only their own shard writes them, not even an officer
  crafts = function(b, d, have, key) return ns.Crafts ~= nil and ns.Crafts.Valid(b, d, key) end,
  rides = function(b, d) return ns.Rides ~= nil and ns.Rides.ValidRide(b, d) end,
  riders = function(b, d, have, key) return ns.Rides ~= nil and ns.Rides.ValidRider(b, d, key) end,
  -- a writ bears the seal of the Marshal or the High Clerist; a member's progress is their own to report
  writs = function(b, d, have, key) return ns.Writs ~= nil and ns.Writs.Valid(b, d, key) end,
  -- hidden pages are a storyteller's; finding one, and naming the guilty, is each member's own
  pages = function(b, d, have, key) return ns.Pages ~= nil and ns.Pages.Valid(b, d, key) end,
  opened = function(b, d) return ns.Pages ~= nil and ns.Pages.ValidOpened(b, d) end,
  found = function(b, d, have, key) return ns.Pages ~= nil and ns.Pages.ValidFound(b, d, key) end,
  picks = function(b, d, have, key) return ns.Pages ~= nil and ns.Pages.ValidPick(b, d, key) end,
  -- a member's arms are their own; what they won is their own shard's word, or the High Clerist's
  arms = function(b, d, have, key) return ns.Arms ~= nil and ns.Arms.Valid(b, d, key) end,
  won = function(b, d, have, key) return ns.Arms ~= nil and ns.Arms.ValidWon(b, d, key) end,
  mottos = function(b, d, have, key) return ns.Arms ~= nil and ns.Arms.ValidMotto(b, d, key) end,
  coffers = function(b, d) return ns.Treasury ~= nil and ns.Treasury.ValidCoffer(b, d) end,
  pledges = function(b, d, have, key) return ns.Treasury ~= nil and ns.Treasury.ValidPledge(b, d, key) end,
  -- a campaign, its chapters and its notes are the storyteller's; a vote is each member's own
  camps = function(b, d, have, key) return ns.Camps ~= nil and ns.Camps.Valid(b, d, key) end,
  acts = function(b, d, have, key) return ns.Camps ~= nil and ns.Camps.ValidAct(b, d, key) end,
  notes = function(b, d) return ns.Camps ~= nil and ns.Camps.ValidNote(b, d) end,
  votes = function(b, d, have, key) return ns.Camps ~= nil and ns.Camps.ValidVote(b, d, key) end,
  progress = function(b, d, have, key) return ns.Goals ~= nil and ns.Goals.ValidProgress(b, d, key) end,
  stories = function(b, d, have, key) return ns.Rides ~= nil and ns.Rides.ValidStory(b, d, key) end,
  -- how a Blood Debt ended: settled by whoever did it, released by the Confessor, struck by the Inquisitor
  debtends = function(b, d)
    if not ns.SameName(b, d.by) or type(d.at) ~= "number" then return false end
    if d.how == "settled" then return ns.IsGuildmate(b) end
    if d.how == "released" then return ns.IsConfessor(b) or ns.IsHighClerist(b) end
    if d.how == "struck" then return Data.HoldsOffice(b, "chaplain") or ns.IsHighClerist(b) end
    return false
  end,
  tally = function(b, d, have, key) return mine(b, d) and type(key) == "string" and key:find(ns.NameKey(b) .. "#", 1, true) == 1 end,
  falls = function(b, d) return mine(b, d) and str(d.foe, 80) and type(d.at) == "number" end,
  regard = function(b, d) return mine(b, d) and str(d.foe, 80) and (d.kind == "bow" or d.kind == "spared") end,
  honors = function(b, d, have, key) return mine(b, d) and ns.Rules.HONOR[key or ""] ~= nil end,
  laurels = function(b, d, have, key) return mine(b, d) and ns.Rules.LAUREL[d.key or ""] ~= nil and key == ns.NameKey(b) .. "#" .. d.key end,
  styles = function(b, d, have, key) return mine(b, d) and key == ns.NameKey(b) end,
  foetitles = function(b, d) return ns.IsOfficer(b) and str(d.foe, 80) end,
  -- a sabbatical: the member's own, or entered by an officer. Never longer than the Rule allows.
  leaves = function(b, d)
    return type(d.who) == "string" and (mine(b, d) or ns.IsOfficer(b)) and type(d.from) == "number" and type(d.till) == "number"
      and d.till > d.from and d.till - d.from <= ns.Rules.LEAVE_DAYS * 86400
  end,
  intentions = function(b, d) return mine(b, d) and str(d.text, 120) end,
  hunts = function(b, d) return mine(b, d) and str(d.foe, 80) and type(d.till) == "number" and type(d.at) == "number"
    and d.till - d.at <= ns.Rules.HUNT_HOURS * 3600 end,
  goals = function(b, d) return ns.IsHighClerist(b) and str(d.name, 80) and type(d.need) == "number" end,
  gifts = function(b, d) return mine(b, d) and type(d.n) == "number" and d.n >= 1 and d.n <= ns.Rules.SOURCES.chest.most and d.n == math.floor(d.n) end,
  verses = function(b, d) return mine(b, d) and str(d.text, 190) end,
  questions = function(b, d) return mine(b, d) and str(d.text, 180) end,
  liturgies = function(b, d) return ns.IsHighClerist(b) and str(d.name, 60) and type(d.lines) == "table" end,
  -- a relic is made by an officer, or left to the Order by a member (offered, until an officer takes it in).
  -- Its bearer may hand it on: the row then names them as `from`.
  relics = function(b, d, have)
    if not str(d.name, 60) then return false end
    if ns.IsOfficer(b) then return true end
    local h = have and have.d
    if d.offered then return ns.SameName(b, d.by) and (h == nil or (h.offered == true and ns.SameName(h.by, b))) end
    if not ns.SameName(b, d.from) then return false end
    return h == nil or (not h.offered and ns.SameName(h.bearer, b) and h.name == d.name and h.by == d.by)
  end,
  relichist = function(b, d) return type(d.relic) == "string" and mine(b, d) and str(d.text, 220) end,
  signs = function(b, d) return mine(b, d) and str(d.text, 120) and type(d.at) == "number" and type(d.till) == "number"
    and d.till - d.at <= ns.Rules.SIGN_DAYS_LONG * 86400 end,
  offices  = function(b) return ns.IsHighClerist(b) end,
  rites    = function(b) return ns.IsOfficer(b) end,
  vows     = function(b, d) return ns.SameName(b, d.owner) end,
  -- the Confessor rules only on confessed breaches, and may absolve any penance done
  rulings  = function(b, d, have, key)
    if ns.CanJudge(b) then return true end
    if not ns.IsConfessor(b) then return false end
    local v = key and Data.Get("vows", key)
    if v and v.confessed then return true end
    return d.absolved == true and have ~= nil and have.d ~= nil and v ~= nil and v.penanceDone == true
  end,
  grace    = grace,
  anathema = function(b) return ns.IsHighClerist(b) end,
  debts    = function(b, d) return ns.SameName(b, d.victim) end,
  book     = function(b, d) return ns.SameName(b, d.who) or ns.IsOfficer(b) end,
  -- officers place shrines; making a new one or taking one down is the High Clerist's
  shrines  = function(b, d, have)
    if ns.IsHighClerist(b) then return true end
    if not ns.IsOfficer(b) or d.removed then return false end
    if not d.custom then return true end
    -- an officer may move a shrine the High Clerist made, but not rename or make one
    local h = have and have.d
    return h ~= nil and h.custom == true and h.name == d.name
  end,
  lights   = function(b, d) return ns.SameName(b, d.who) end,
  grailquest = function(b, d) return ns.SameName(b, d.who) and (d.part == "kill" or d.part == "dungeon") and type(d.at) == "number" end,
  declarations = function(b, d) return ns.SameName(b, d.who) and type(d.at) == "number" and type(d.till) == "number" end,
  desecrations = function(b, d) return ns.SameName(b, d.victim) or ns.IsOfficer(b) end,
  worthy   = function(b) return ns.IsOfficer(b) end,
  -- (only the High Clerist clears one from the board)
  calls    = function(b, d) return (not d.cleared or ns.IsHighClerist(b)) and ns.Herald ~= nil and (ns.Herald.MayCall(b, d.kind, d.chapter) or (d.credited and ns.Herald.MayCredit(b, d))) end,
  answers  = function(b, d) return ns.SameName(b, d.who) end,
  deeds    = function(b, d) return ns.SameName(b, d.who) end,
  profiles = function(b, d) return ns.SameName(b, d.who) end,
  -- chapters are assigned: by an officer, or by a Preceptor taking an unchaptered member into their
  -- own chapter or releasing one from it
  chapters = function(b, d, have)
    if type(d.who) ~= "string" or type(d.chapter) ~= "string" then return false end
    if ns.IsOfficer(b) then return true end
    local prev = have and have.d and have.d.chapter or "none"
    if d.chapter ~= "none" then
      return prev == "none" and Data.HoldsOffice(b, "preceptor:" .. d.chapter)
    end
    return prev ~= "none" and Data.HoldsOffice(b, "preceptor:" .. prev)
  end,
  sessions = function(b, d) return ns.IsOfficer(b) and (not d.cleared or ns.IsHighClerist(b)) end,
  responses = function(b, d) return ns.SameName(b, d.who) end,
  marks    = function(b, d) return ns.SameName(b, d.who) end,
  epithets = function(b) return ns.IsOfficer(b) end,
  -- a penitent's standing vow is set by the Inquisitor or an officer (Rule, Section III)
  penitents = function(b) return ns.CanShrive(b) end,
  -- a Grace floor (attrition stops there) is set by the High Clerist alone
  floors   = function(b, d)
    return ns.IsHighClerist(b) and type(d.who) == "string" and type(d.floor) == "number"
      and d.floor == math.floor(d.floor) and d.floor >= 1 and d.floor <= ns.Rules.FLOOR_MAX
  end,
  -- a sponsor writes their own sponsorship (or an officer assigns one); each member names their own shield-sibling
  bonds    = function(b, d)
    if d.kind == "sponsor" then return ns.SameName(b, d.by) or ns.IsOfficer(b) end
    if d.kind == "sibling" then return ns.SameName(b, d.who) end
    if d.kind == "squire" then return ns.SameName(b, d.by) or ns.IsOfficer(b) end -- a knight names their squire
    return false
  end,
  -- the Relic: officers and the Relic-Keeper give and take it; the bearer's shard marks it lost when
  -- the bearer falls; whoever slays the taker recovers it
  relic    = function(b, d, have)
    if ns.IsOfficer(b) or Data.HoldsOffice(b, "relickeeper") then return true end
    -- each row must speak for itself (a latecomer receives only the newest one)
    if d.state == "lost" then return ns.SameName(d.bearer, b) and ns.SameName(d.lostBy, b) end
    if d.state == "kept" then return ns.SameName(d.recoveredBy, b) and type(d.takenBy) == "string" end
    return false
  end,
}

-- What every row of a collection must hold, whoever sends it: "s" text, "n" a number, "b" true. A name may be
-- given twice for either. A row with the wrong shape is turned away, so it can't break a page.
local SHAPE = {
  vows = { owner = "s", vow = "s", at = "n", state = "s", from = "n", till = "n" }, rulings = {}, grace = { who = "s", src = "s", at = "n" },
  anathema = { at = "n" }, debts = { victim = "s", slayer = "s", at = "n" }, book = { text = "s", at = "n" }, shrines = {},
  lights = { shrine = "s", who = "s", at = "n" }, desecrations = { shrine = "s", at = "n" }, worthy = { name = "s" }, relic = { state = "s" },
  calls = { kind = "s", at = "n", by = "s" }, answers = { call = "s", who = "s" }, deeds = { who = "s", at = "n" }, profiles = { who = "s" },
  bonds = { kind = "s" }, epithets = { who = "s", text = "s" }, marks = { who = "s", shrine = "s", at = "n" },
  sessions = { kind = "s", by = "s", at = "n", text = "s" }, responses = { session = "s", who = "s" }, declarations = { shrine = "s" },
  debtends = { how = "s", by = "s", at = "n" }, tally = { who = "s" }, falls = { who = "s", foe = "s", at = "n", zone = "s" },
  regard = { who = "s", foe = "s", at = "n" }, honors = { who = "s", at = "n" }, laurels = { who = "s", key = "s", at = "n" }, styles = { who = "s" },
  leaves = { who = "s", from = "n", till = "n", by = "s" }, intentions = { shrine = "s", at = "n" }, hunts = { foe = "s", at = "n", till = "n" },
  goals = { name = "s", need = "n", at = "n" }, gifts = { who = "s", goal = "s", n = "n" }, verses = { shrine = "s", text = "s", at = "n" },
  questions = { text = "s", at = "n" }, relics = { name = "s", by = "s" }, relichist = { relic = "s", text = "s", at = "n" },
  signs = { text = "s", at = "n", till = "n", pos = "t" }, crafts = { who = "s", prof = "s", skill = "n", at = "n" },
  rides = { who = "s", text = "s", need = "n", at = "n", till = "n" }, riders = { ride = "s", who = "s", role = "s", at = "n" }, stories = { who = "s", at = "n" },
  writs = { id = "s", deed = "s", count = "n", scope = "s", at = "n", till = "n", text = "s", by = "s" }, progress = { goal = "s", who = "s", n = "n", at = "n" },
  pages = { by = "s", at = "n", title = "s", clue = "s", how = "s", seal = "s", proof = "n", locks = "t" }, opened = { page = "s", by = "s", at = "n", key = "s" },
  found = { page = "s", who = "s", at = "n" }, picks = { page = "s", who = "s", pick = "n", at = "n" },
  arms = { who = "s", color = "s", sym = "s", free = "s", at = "n" }, won = { who = "s", key = "s", by = "s", at = "n" },
  camps = { id = "s", title = "s", blurb = "s", by = "s", at = "n" },
  acts = { camp = "s", n = "n", title = "s", text = "s", need = "s", goals = "t", by = "s", at = "n" },
  votes = { act = "s", who = "s", pick = "n", at = "n" }, notes = { camp = "s", text = "s", by = "s", at = "n" },
  coffers = { name = "s", need = "n", by = "s", at = "n" }, pledges = { coffer = "s", who = "s", n = "n", paid = "n", at = "n" },
  mottos = { who = "s", text = "s", by = "s", at = "n" },
}
-- Fields that may be left out, but not be something else.
local SOMETIMES = { zone = "s", sub = "s", guild = "s", note = "s", reason = "s", evidence = "s", account = "s", penance = "s", text = "s",
  at = "n", days = "n", level = "n", fell = "n", rank = "n", rankAt = "n", absolvedAt = "n", since = "n", bearer = "s", tale = "s", name = "s",
  chapter = "s", slayer = "s", victim = "s", takenBy = "s", by = "s", ended = "n", closed = "n", month = "s", pts = "n", wk = "n", upto = "n", lore = "s",
  verses = "t", lines = "t", past = "t", named = "t", present = "t", losses = "t", options = "t", witnesses = "t", pos = "t", wear = "s" }
local TYPE = { s = "string", n = "number", b = "boolean", t = "table" }
-- The game's own numbers only: no infinity, and nothing that isn't equal to itself.
local function sane(v, deep)
  if type(v) == "number" then return v == v and v < 1e15 and v > -1e15 end
  if type(v) == "string" then return #v <= 2000 end
  if type(v) == "table" then
    if deep > 4 then return false end
    for k, x in pairs(v) do if not sane(k, deep + 1) or not sane(x, deep + 1) then return false end end
  end
  return true
end
function Data.Shaped(coll, d)
  if type(d) ~= "table" or not sane(d, 0) then return false end
  local shape = SHAPE[coll] or {}
  for f, t in pairs(shape) do if type(d[f]) ~= TYPE[t] then return false end end
  for f, t in pairs(SOMETIMES) do if d[f] ~= nil and not shape[f] and type(d[f]) ~= TYPE[t] then return false end end
  if coll == "vows" and not ns.Rules.VOW[d.vow] then return false end
  for _, l in ipairs(coll == "liturgies" and d.lines or {}) do if type(l) ~= "table" or type(l[1]) ~= "string" then return false end end
  for _, l in ipairs(type(d.verses) == "table" and d.verses or {}) do if type(l) ~= "string" then return false end end
  for _, l in ipairs(type(d.past) == "table" and d.past or {}) do if type(l) ~= "table" or type(l.who) ~= "string" or type(l.at) ~= "number" then return false end end
  return true
end

function Data.Allowed(coll, rec, have, key)
  local f = ALLOWED[coll]
  return f ~= nil and type(rec.b) == "string" and type(rec.d) == "table" and f(rec.b, rec.d, have, key) == true
end

-- Take a row from a guildmate. Returns true if it changed anything, or false and a reason.
function Data.Merge(coll, key, rec)
  if not store or not Data.VALID[coll] or type(key) ~= "string" or type(rec) ~= "table" then return false, "bad" end
  if type(rec.t) ~= "number" or not sane(rec.t, 0) then return false, "bad" end
  if not Data.Shaped(coll, rec.d) then return false, "shape" end
  local have = store[coll][key]
  if have and (have.t or 0) >= rec.t then return false, "old" end
  -- a row keeps its author: nobody may take over someone else's row
  if have and have.b and rec.b ~= have.b and not ns.IsOfficer(rec.b) and not Data.SHARED[coll]
    and not (Data.TAKEOVER[coll] and type(rec.d) == "table" and Data.TAKEOVER[coll](rec.b, rec.d, key)) then return false, "perm" end
  if not Data.Allowed(coll, rec, have, key) then return false, "perm" end
  if Data.Aged(coll, rec.d) then return false, "aged" end
  if coll == "grace" and rec.d.src ~= "ledger" and Data.Folded(rec.d) then return false, "folded" end
  store[coll][key] = { t = rec.t, b = rec.b, d = rec.d, x = rec.x and true or nil }
  byName[coll] = nil
  if coll == "grace" and rec.d.src == "ledger" and not rec.x then Data.FoldInto(rec.d) end
  return true
end

-- Rows another may rewrite besides their author and officers: a chapter's Preceptor credits its calls.
Data.TAKEOVER = {
  pages = function(b) return ns.Pages ~= nil and ns.Pages.MayWrite(b) end,
  writs = function(b) return ns.Writs ~= nil and ns.Writs.MayIssue(b) end,
  coffers = function(b) return ns.Treasury ~= nil and ns.Treasury.KeepsChest(b) end,
  -- the Almoner marks what a member gave; the member may pledge again after
  pledges = function(b, d) return ns.NameKey(b) == ns.NameKey(d.who) or ns.Treasury.KeepsChest(b) end,
  mottos = function(b) return ns.Arms ~= nil and ns.Arms.MayApprove(b) end,
  camps = function(b) return ns.Camps ~= nil and ns.Camps.MayTell(b) end,
  acts = function(b) return ns.Camps ~= nil and ns.Camps.MayTell(b) end,
  notes = function(b) return ns.Camps ~= nil and ns.Camps.MayTell(b) end,
  book = function(b, d, key) return ns.Writs ~= nil and ns.Writs.MayRewriteBook(b, key) end,
  -- a member whose story an officer struck may write another
  stories = function(b, d) return ns.NameKey(b) == ns.NameKey(d.who) end,
  rulings = function(b) return ns.CanShrive(b) end,
  penitents = function(b) return ns.CanShrive(b) end,
  calls = function(b, d) return d.credited and ns.Herald ~= nil and ns.Herald.MayCredit(b, d) end,
}

-- A grace row an officer's kind of deed, written by a chapter's Preceptor for a call of that chapter.
function Data.PreceptorCredits(b, d)
  if type(d.call) ~= "string" or not ns.Herald then return false end
  local c = Data.Get("calls", d.call)
  local def = c and ns.Rules.CALL[c.kind or ""]
  return def ~= nil and def.grace == d.src and c.chapter ~= nil and Data.HoldsOffice(b, "preceptor:" .. c.chapter)
end

----------------------------------------------------------------------
-- Keeping the record small. Every shard applies the same rules, so the copies stay alike:
--   * rows older than R.AGE_DAYS (the Book after six months, old calls) are let go;
--   * a member's deeds in a month the High Clerist's shard has rolled into a ledger are let go.
-- Neither leaves a tombstone, and neither is taken back from a guildmate who still holds it.
----------------------------------------------------------------------
function Data.Aged(coll, d)
  local days = ns.Rules.AGE_DAYS[coll]
  -- my own old tallies wait for my shard to roll them up (Tally.lua)
  if coll == "tally" and type(d) == "table" and ns.SameName(d.who, ns.PlayerName()) then return false end
  return days ~= nil and type(d) == "table" and type(d.at) == "number" and d.at < ns.Now() - days * 86400
end

local function ledgerKeyFor(d)
  if type(d) ~= "table" or type(d.who) ~= "string" or type(d.at) ~= "number" or not ns.Grace then return nil end
  return ns.Grace.LedgerKey(d.who, ns.Grace.MonthOfWeek(ns.Week(d.at)))
end

function Data.Folded(d)
  local key = ledgerKeyFor(d)
  local l = key and store and store.grace[key]
  return l ~= nil and not l.x
end

-- A ledger arrived: let go of the deeds it holds.
function Data.FoldInto(ledger)
  local want = ns.Grace and ns.Grace.LedgerKey(ledger.who, ledger.month)
  if not want then return 0 end
  local gone = {}
  for k, rec in pairs(store.grace) do
    if type(rec.d) == "table" and rec.d.src ~= "ledger" and ledgerKeyFor(rec.d) == want then gone[#gone + 1] = k end
  end
  for _, k in ipairs(gone) do store.grace[k] = nil end
  byName.grace = nil
  return #gone
end

-- Let go of aged rows. Returns how many.
function Data.Prune()
  if not store then return 0 end
  local n = 0
  for coll in pairs(ns.Rules.AGE_DAYS) do
    local gone = {}
    for k, rec in pairs(store[coll] or {}) do if Data.Aged(coll, rec.d) then gone[#gone + 1] = k end end
    for _, k in ipairs(gone) do store[coll][k] = nil end
    n = n + #gone
  end
  if n > 0 then ns.Fire("DATA_CHANGED") end
  return n
end

ns.On("DATA_READY", function()
  Data.Prune()
  if C_Timer then C_Timer.NewTicker(3600, Data.Prune) end
end)

-- Write a row of my own, then share it.
function Data.Put(coll, key, d, deleted)
  if not ready then return false end
  local rec = { t = ns.Stamp(), b = ns.PlayerName(), d = d, x = deleted or nil }
  local ok, why = Data.Merge(coll, key, rec)
  if not ok then
    if ns.debug then ns.Print("could not write " .. coll .. "/" .. key .. ": " .. tostring(why)) end
    return false
  end
  if ns.Comm and not Data.QUIET[coll] then ns.Comm.Broadcast(coll, key, rec) end
  ns.Fire("DATA_CHANGED", coll, key)
  return true
end

function Data.Delete(coll, key)
  local d = Data.Get(coll, key)
  if not d then return false end
  return Data.Put(coll, key, d, true)
end

----------------------------------------------------------------------
-- Digests and tokens for sync
----------------------------------------------------------------------
-- One number per collection that changes whenever any row does.
function Data.Digests()
  local out = {}
  for _, c in ipairs(Data.COLLECTIONS) do
    local keys = {}
    for k, rec in pairs(store and store[c] or {}) do keys[#keys + 1] = k .. ":" .. string.format("%.0f", rec.t or 0) end
    table.sort(keys)
    out[c] = ns.Hash(table.concat(keys, ",")) .. "/" .. #keys
  end
  return out
end

-- "kh:stamp,kh:stamp" for every row in the given collections (kh = hash of coll and key).
local function keyHash(coll, key) return string.format("%x", ns.Hash(coll .. "\1" .. key)) end
Data.KeyHash = keyHash

-- Rows are grouped by the week of their stamp, so two shards compare only the weeks that differ.
function Data.BucketOf(rec) return tostring(math.floor((rec.t or 0) / 1000 / 604800)) end

-- { [bucket] = "hash/count" } for one collection.
function Data.BucketDigests(coll)
  local groups = {}
  for k, rec in pairs(store and store[coll] or {}) do
    local b = Data.BucketOf(rec)
    groups[b] = groups[b] or {}
    table.insert(groups[b], k .. ":" .. string.format("%.0f", rec.t or 0))
  end
  local out = {}
  for b, keys in pairs(groups) do
    table.sort(keys)
    out[b] = ns.Hash(table.concat(keys, ",")) .. "/" .. #keys
  end
  return out
end

-- Tokens for the given collections. `buckets` (optional) limits each collection to some weeks:
-- { [coll] = { [bucket] = true } }.
function Data.Tokens(colls, buckets)
  local parts = {}
  for c in pairs(colls) do
    local only = buckets and buckets[c]
    for k, rec in pairs(store and store[c] or {}) do
      if not only or only[Data.BucketOf(rec)] then
        parts[#parts + 1] = keyHash(c, k) .. ":" .. string.format("%.0f", rec.t or 0)
      end
    end
  end
  return table.concat(parts, ",")
end

function Data.ParseTokens(s)
  local out = {}
  for kh, st in tostring(s or ""):gmatch("(%x+):(%d+)") do out[kh] = tonumber(st) end
  return out
end

----------------------------------------------------------------------
-- Offices and rites
----------------------------------------------------------------------
function Data.HoldsOffice(name, office)
  local d = Data.Get("offices", office)
  return d ~= nil and ns.SameName(d.holder, name)
end

function Data.OfficeHolder(office)
  local d = Data.Get("offices", office)
  return d and d.holder
end

function Data.SetOffice(office, holder)
  if not ns.IsHighClerist(ns.PlayerName()) then return false end
  if not holder or holder == "" then return Data.Delete("offices", office) end
  return Data.Put("offices", office, { holder = ns.Name(holder) })
end

function Data.OfficesOf(name)
  local out = {}
  for _, o in ipairs(ns.Rules.OFFICES) do
    if Data.HoldsOffice(name, o.key) then out[#out + 1] = o.name end
  end
  return out
end

function Data.HasRite(name, rite)
  return Data.Get("rites", ns.NameKey(name) .. "#" .. rite) ~= nil
end

function Data.SetRite(name, rite, on)
  if not ns.IAmOfficer() then return false end
  local key = ns.NameKey(name) .. "#" .. rite
  if on then return Data.Put("rites", key, { who = ns.Name(name), rite = rite, at = ns.Now() }) end
  return Data.Delete("rites", key)
end

----------------------------------------------------------------------
-- The Book of the Road: the chronicle
----------------------------------------------------------------------
function Data.Chronicle(kind, text, who)
  return Data.Put("book", ns.NewId(), { kind = kind, text = ns.Clean(text, 240), who = ns.Name(who or ns.PlayerName()), at = ns.Now() })
end

function Data.BookEntries(max)
  local list = {}
  for k, d in Data.Each("book") do list[#list + 1] = d end
  table.sort(list, function(a, b) return (a.at or 0) > (b.at or 0) end)
  if max then while #list > max do table.remove(list) end end
  return list
end
