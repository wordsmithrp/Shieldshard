-- Shieldshard: practice. A made-up Order, to try every rank and every door in. The true record is set aside untouched:
--   * the store, the roster, and what this character's shard remembers are swapped for made-up ones, never written over;
--   * nothing is sent to the guild, spoken aloud, or invited, and nothing that arrives is taken in;
--   * what the game itself tells of (a vow broken, a flight taken) is still judged by the true record;
--   * it ends when a fight begins, at a death, on a trade, when the bells ring, or at a loading screen.
local ADDON, ns = ...

local Practice = {}
ns.Practice = Practice

local true_, made -- the true record while practicing; the made-up one
local lastFight = 0

local DAY = 86400
local COMPANY = { { "Aldous Merrin", 0, "PALADIN" }, { "Edda Marsk", 3, "WARRIOR" }, { "Maren Holloway", 5, "PRIEST" }, { "Hald Brennick", 6, "WARRIOR" }, { "Wren Castor", 6, "HUNTER" },
  { "Isolde Penrow", 7, "MAGE" }, { "Osric Vane", 7, "ROGUE" }, { "Lysa Thornby", 8, "DRUID" }, { "Tobin Ashgrove", 9, "PALADIN" }, { "Pell Underhay", 9, "WARLOCK" } }
-- rank index -> rank, highest first
local LADDER = { [0] = "high", "seneschal", "preceptor", "preceptor", "banneret", "knight", "shieldbearer", "sworn", "companion", "pilgrim" }
Practice.RANKS = { { "Wayfarer", 9 }, { "Companion", 8 }, { "Sworn", 7 }, { "Reeve", 6 }, { "Knight", 5 }, { "Banneret", 4 }, { "Preceptor", 2 }, { "High Clerist", 0 } }

local function roster(meAs)
  local m = made
  m.roster, m.list, m.byKey, m.byGUID, m.ranks = {}, {}, {}, {}, {}
  for i, k in pairs(LADDER) do m.ranks[i] = ns.Rules.RankName(k) end
  local function add(name, idx, class, online, guid)
    m.roster[name] = { name = name, rankName = m.ranks[idx], rankIndex = idx, level = 60 - (idx == 9 and 22 or 0), classFile = class, className = class, zone = "Wetlands", online = online, guid = guid }
    m.list[#m.list + 1] = name
    m.byKey[name:lower()] = name
    if guid then m.byGUID[guid] = name end
  end
  for i, c in ipairs(COMPANY) do
    if not (i == 1 and meAs == 0) and c[1]:lower() ~= m.me:lower() then add(c[1], c[2], c[3], i % 3 ~= 0) end
  end
  local _, class = UnitClass("player")
  add(m.me, meAs, class or "PALADIN", true, UnitGUID and UnitGUID("player"))
  table.sort(m.list)
  m.rank = meAs
end

local function seed()
  local t, me, raw = ns.Now(), made.me, made.colls
  local function put(coll, key, by, d, at) raw[coll][key] = { t = (at or d.at or t) * 1000, b = by, d = d } end
  local function key(n, x) return n:lower() .. (x and ("#" .. x) or "") end
  local hc = "Aldous Merrin"
  for office, who in pairs({ marshal = "Edda Marsk", hospitaller = "Maren Holloway", loremaster = "Edda Marsk", herald = "Hald Brennick", almoner = "Isolde Penrow" }) do put("offices", office, hc, { holder = who }, t - 40 * DAY) end
  local n = 0
  local function vow(who, v, from, days, state) n = n + 1
    put("vows", key(who, "practice" .. n), who, { owner = who, vow = v, days = days, from = t - from * DAY, till = t - from * DAY + days * DAY, state = state or "held", at = t - from * DAY }) end
  vow(me, "road", 9, 14); vow(me, "temperance", 30, 14, "kept"); vow("Maren Holloway", "mercy", 3, 14); vow("Hald Brennick", "shield", 5, 14); vow("Maren Holloway", "poverty", 20, 14, "kept")
  vow("Tobin Ashgrove", "road", 4, 7, "broken"); vow("Isolde Penrow", "silence", 2, 7); vow("Edda Marsk", "vigilance", 40, 14, "kept")
  raw.vows[key("Tobin Ashgrove", "practice6")].d.confessed = true
  local function grace(who, src, ago) n = n + 1; put("grace", "practice" .. n, who, { who = who, src = src, at = t - ago * DAY }) end
  for i, x in ipairs(COMPANY) do for j = 1, 11 - i do grace(x[1], ({ "answered", "prayed", "raised", "yielded" })[j % 4 + 1], j * 2) end end
  for j = 1, 2 do grace("Edda Marsk", "defended", j - 1); raw.grace["practice" .. n].d.grail = true end
  for j = 1, 8 do grace(me, ({ "answered", "prayed", "raised" })[j % 3 + 1], j) end
  local function book(text, ago, kind) n = n + 1; put("book", "practice" .. n, hc, { kind = kind or "chronicle", text = text, who = hc, at = t - ago }) end
  book("Hald Brennick lit the shrine at Refuge Pointe.", 7200); book("Edda Marsk answered the muster in the Wetlands with four others.", DAY); book("Tobin Ashgrove was received as a Wayfarer.", 3 * DAY)
  put("calls", "practicemuster", "Hald Brennick", { kind = "muster", text = "The Thandol Span, now. The Horde hold the south end.", by = "Hald Brennick", at = t - 900 })
  put("rides", "practiceride", "Isolde Penrow", { who = "Isolde Penrow", text = "Patrol through the Wetlands, then to Menethil", need = 4, at = t - 600, till = t + 6000 })
  put("riders", "practiceride#osric vane", "Osric Vane", { ride = "practiceride", who = "Osric Vane", role = "D", at = t - 300 })
  put("writs", ns.Writs.Day(t), "Edda Marsk", { id = "wpractice", deed = "kills", place = "Wetlands", count = 5, scope = "order", at = t - 3600, till = t + 12 * 3600, by = "Edda Marsk",
    text = "Our own have fallen on this road. Ride there together, and hold it." })
  put("progress", "wpractice#hald brennick", "Hald Brennick", { goal = "wpractice", who = "Hald Brennick", n = 2, at = t - 1200 })
  local tale = ns.Camps.Read(ns.Camps.SAMPLE)
  tale.camp, tale.idx = "cpractice", 1
  made.db.tales = { [ns.GuildKey() or "?"] = made.db.tales }
  made.db.tales[ns.GuildKey() or "?"][tale.id] = tale
  local c = tale.chapters[1]
  put("camps", "cpractice", hc, { id = "cpractice", title = tale.title, blurb = tale.blurb, by = hc, at = t - 2 * DAY })
  put("acts", "cpractice#1", hc, { camp = "cpractice", n = 1, idx = 1, title = c.title, text = c.text, need = c.need, goals = c.goals, by = hc, at = t - 2 * DAY })
  put("notes", "practicenote", hc, { camp = "cpractice", text = "We gather on the Menethil docks tonight at eight. Bring a lantern, if you own one.", by = hc, at = t - 5000 })
  put("progress", "cpractice-1-1#maren holloway", "Maren Holloway", { goal = "cpractice-1-1", who = "Maren Holloway", n = 2, at = t - 4000 })
  local function arms(who, color, sym, free, l, r, motto) put("arms", key(who), who, { who = who, color = color, sym = sym, free = free, l = l, r = r, motto = motto, at = t - 5 * DAY }) end
  local function won(who, k, by) put("won", key(who, k), by or who, { who = who, key = k, by = by or who, at = t - 6 * DAY }) end
  won(hc, "winged", hc); won(hc, "pilgrim"); won("Edda Marsk", "ram"); won("Edda Marsk", "bear"); won("Maren Holloway", "vow:mercy"); won("Hald Brennick", "vow:shield"); won("Hald Brennick", "hound"); won(me, "vow:temperance")
  arms(hc, "blue", "lamp", "lamp", "winged", "pilgrim", "Carry what is broken"); arms("Edda Marsk", "red", "hammer", "hammer", "ram", "bear", "Mend and march on"); arms("Maren Holloway", "green", "hand", "candle")
  arms("Hald Brennick", "orange", "shield", "anvil", "hound"); arms("Wren Castor", "sky", "bow", "bow"); arms("Isolde Penrow", "purple", "harp", "harp", nil, nil, "Sing it true"); arms("Tobin Ashgrove", "moss", "boot", "boot")
  for _, x in ipairs({ { hc, "Carry what is broken" }, { "Edda Marsk", "Mend and march on" } }) do put("mottos", key(x[1]), "Hald Brennick", { who = x[1], text = x[2], by = "Hald Brennick", at = t - 4 * DAY }) end
  put("coffers", "practicechest", "Isolde Penrow", { name = "tabards for our Wayfarers", need = 60, by = "Isolde Penrow", at = t - 6 * DAY })
  put("pledges", key("practicechest", "edda marsk"), "Edda Marsk", { coffer = "practicechest", who = "Edda Marsk", n = 20, paid = 200000, at = t - 2 * DAY })
  put("pledges", key("practicechest", "hald brennick"), "Hald Brennick", { coffer = "practicechest", who = "Hald Brennick", n = 10, paid = 30000, at = t - DAY })
  put("relic", "relic", hc, { state = "borne", bearer = "Edda Marsk", by = hc, at = t - 9 * DAY })
  made.char.heard = { freepractice = { who = "Tobin Ashgrove", subject = "The bridge", text = "I heard them call for help at the Span, and I took the long way round.", at = t - 7000, free = true } }
  local real = true_.colls.arms[key(me)]
  if real and not real.x then raw.arms[key(me)] = real end
  local s = 0
  for k in pairs(ns.Rules.SHRINE) do
    s = s + 1
    put("shrines", k, hc, { active = s <= 4, pos = { m = 1, x = s / 10, y = 0.5 } }, t - 30 * DAY)
    if s <= 3 then for _, w in ipairs({ me, "Edda Marsk", "Maren Holloway" }) do put("marks", key(w, k), w, { who = w, shrine = k, at = t - 8 * DAY }) end end
  end
end

local function changed()
  ns.ForgetNames()
  ns.Fire("DATA_CHANGED")
  ns.Fire("ROSTER")
end

local function putOn(x)
  ns.Data._UseStore(x.colls)
  ns.db, ns.char = x.db, x.char
  ns.roster, ns.rosterList, ns.rosterByKey, ns.rosterByGUID, ns.ranks = x.roster, x.list, x.byKey, x.byGUID, x.ranks
end
local function hold()
  return { colls = ns.Data._Store(), db = ns.db, char = ns.char, roster = ns.roster, list = ns.rosterList, byKey = ns.rosterByKey, byGUID = ns.rosterByGUID, ranks = ns.ranks }
end

local function copyTales()
  local out = {}
  local function deep(v) if type(v) ~= "table" then return v end local c = {}; for k, x in pairs(v) do c[k] = deep(x) end return c end
  for id, t in pairs((true_.db.tales or {})[ns.GuildKey() or "?"] or {}) do local c = deep(t); c.camp, c.idx = nil, nil; out[id] = c end
  return out
end

local function make(rank)
  made = { me = ns.PlayerName(), colls = {}, db = { guilds = {}, settings = true_.db.settings, recipeNames = true_.db.recipeNames, tales = copyTales() }, char = { errors = true_.char.errors } }
  roster(rank)
  putOn(made)
  seed()
  changed()
end

function Practice.On() return ns.practice == true end
function Practice.Rank() return made and made.rank end

function Practice.Start(rank)
  if ns.practice then return true end
  if not ns.Data.Ready() then return false, "The shard is still waking." end
  if InCombatLockdown and InCombatLockdown() or ns.Now() - lastFight < 15 then return false, "Not with a fight at hand." end
  if ns.Rites.IsOpen() then return false, "Finish the rite first." end
  if ns.Tally.Flush then ns.Try("Tally.Flush", ns.Tally.Flush) end
  true_ = hold()
  ns.practice = true
  local ok, err = pcall(make, rank or 5)
  if not ok then Practice.Stop(); ns.Report("Practice.Start", err); return false, "Practice would not begin. Your record is untouched." end
  ns.Print("|cffb9a7e0Practice has begun.|r Nothing you do here is real, and nothing reaches the guild.")
  return true
end

function Practice.Stop(why)
  if not ns.practice then return end
  if ns.Rites.IsOpen() then ns.Try("Rites.Leave", ns.Rites.Leave) end
  if _G.ShieldshardDialog then _G.ShieldshardDialog:Hide() end -- a question from the made-up Order must not be answered in the true one
  for _, f in ipairs({ "ShieldshardEditor", "ShieldshardRecord", "ShieldshardWritMaker", "ShieldshardPageDesk", "ShieldshardTaleDesk", "ShieldshardPreside", "ShieldshardPage", "ShieldshardReader" }) do if _G[f] then _G[f]:Hide() end end
  putOn(true_)
  ns.practice, true_, made = nil, nil, nil
  changed()
  ns.Print("|cffb9a7e0" .. (why and (why .. " Practice ends.") or "Practice ends.") .. "|r Your true record stands as you left it.")
  ns.RequestRoster()
  if C_Timer then C_Timer.After(3, function() if not ns.practice then ns.Comm.FullSync(); ns.Goals.Soon(1) end end) end
end

-- Do something by the true record, then go back to practicing.
function Practice.Real(fn, ...)
  if not ns.practice then return fn(...) end
  putOn(true_)
  ns.practice = nil
  changed()
  local ok, err = pcall(fn, ...)
  if made then
    true_ = hold()
    putOn(made)
    ns.practice = true
    changed()
  end
  if not ok then ns.Report("Practice.Real", err) end
end

function Practice.SeeAs(rank)
  if not ns.practice then return end
  roster(rank)
  putOn(made)
  changed()
end
function Practice.Reset()
  if ns.practice then make(made.rank) end
end

-- Everything that can be won: { { text, key } }, and what is won now.
function Practice.Unlocks()
  local A, me = ns.Arms, ns.PlayerName()
  local opts, have = {}, {}
  local function add(text, k) opts[#opts + 1] = { text, k }; have[k] = A.Won(me, k) or nil end
  for _, s in ipairs(A.SUPPORTERS) do add("Supporter: " .. s.name:gsub("^The ", ""), s.key) end
  for _, s in ipairs(A.LOCKED) do add("Symbol: " .. s[2], s.vow and "vow:" .. s.vow or s[1]) end
  add("Flame: a great deed", "deed")
  opts[#opts + 1] = { "Laurel: gold", "laurel" }
  have.laurel = ns.Data.Get("laurels", ns.NameKey(me) .. "#pilgrimtrue") ~= nil or nil
  return opts, have
end
function Practice.SetUnlocks(set)
  if not ns.practice then return end
  local me, t = made.me, ns.Now()
  local k = ns.NameKey(me)
  local function put(coll, key, on, d) made.colls[coll][key] = on and { t = t * 1000, b = me, d = d } or nil end
  for _, o in ipairs((Practice.Unlocks())) do
    local what, on = o[2], set[o[2]]
    if what == "laurel" then put("laurels", k .. "#pilgrimtrue", on, { who = me, key = "pilgrimtrue", at = t })
    else put("won", k .. "#" .. what, on, { who = me, key = what, by = me, at = t }) end
    local v = what:match("^vow:(.+)$")
    if v and v ~= "road" then put("vows", k .. "#hold" .. v, on, { owner = me, vow = v, days = 14, from = t - DAY, till = t + 13 * DAY, state = "held", at = t - DAY }) end
  end
  changed()
end

-- Someone does a little of whatever is asked now. `mine`: I do.
function Practice.LendHand(mine)
  if not ns.practice then return end
  local t, n = ns.Now(), 0
  local who = made.me
  if not mine then
    local list = {}
    for _, c in ipairs(COMPANY) do if made.roster[c[1]] and c[1] ~= made.me then list[#list + 1] = c[1] end end
    who = list[math.random(#list)]
  end
  local goals = {}
  local w = ns.Writs.Now()
  if w then goals[1] = w.g end
  local c = ns.Camps.Now()
  local a = c and ns.Camps.Current(c.id)
  if a then for _, x in ipairs(ns.Camps.State(a.d).goals) do goals[#goals + 1] = x.g end end
  for _, g in ipairs(goals) do
    local def, st = ns.Goals.DEED[g.deed], ns.Goals.State(g)
    if not st.done then
      n = n + 1
      if def.read == "lights" then
        local lit = {}
        for _, d in ns.Data.Each("lights") do lit[d.shrine] = true end
        local shrine = g.place
        for k in pairs(ns.Rules.SHRINE) do if not shrine and not lit[k] then shrine = k end end
        made.colls.lights["practice" .. t .. n] = { t = t * 1000, b = who, d = { shrine = shrine or next(ns.Rules.SHRINE), who = who, at = t, reconsecrated = g.deed == "cleanse" or nil } }
      elseif def.read == "debts" then
        made.colls.debtends["practice" .. t .. n] = { t = t * 1000, b = who, d = { how = "settled", by = who, at = t } }
      else
        local key = g.id .. "#" .. ns.NameKey(who)
        local have = ns.Data.Get("progress", key)
        local step = def.peak and g.count or math.max(def.step, math.ceil(g.count / 4))
        made.colls.progress[key] = { t = t * 1000, b = who, d = { goal = g.id, who = who, n = math.min(g.count, (have and have.n or 0) + step), at = t } }
      end
    end
  end
  changed()
  ns.Print(n > 0 and ("|cffb9a7e0(practice)|r " .. (mine and "You lend" or who .. " lends") .. " a hand.") or "|cffb9a7e0(practice)|r Nothing is asked of anyone just now.")
  ns.Goals.Soon(1)
end

local function over(why) return function() if ns.practice then Practice.Stop(why) end end end
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function() lastFight = ns.Now(); over("A fight begins.")() end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function() lastFight = ns.Now() end)
ns.RegisterEvent("PLAYER_DEAD", over("You have fallen."))
ns.RegisterEvent("TRADE_SHOW", over("A trade begins."))
ns.RegisterEvent("MAIL_SHOW", over("The mail waits."))
ns.RegisterEvent("PLAYER_ENTERING_WORLD", over("The road turns."))
ns.RegisterEvent("GROUP_ROSTER_UPDATE", over("Your company changes."))
