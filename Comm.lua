-- Shieldshard: guild sync over hidden addon messages.
--   P   a row someone just wrote, to the whole guild
--   H   "here I am": one digest per collection, at login and every 15 minutes
--   HN  up to two guildmates whose digests differ whisper back which collections differ, with a
--       digest per week of each (rows are grouped by the week of their stamp)
--   HT  the requester whispers a token (key hash + stamp) for every row it holds in the weeks that
--       differ, split into several messages when there are many
--   B   the answerer whispers back the rows the requester lacks or holds in an older version,
--       and asks the same way for any rows it lacks itself (HT with back = true)
--   S   a sighting of an Anathema (not stored)
-- Messages are cut into 220-byte chunks and rate limited, and wait out combat.
local ADDON, ns = ...

local Comm = {}
ns.Comm = Comm

local Ser = ns.Ser
local CHUNK, BATCH, MAX_PARTS = 220, 15, 400
local PEER_TTL = 30 * 60

local queue, urgent, bulk, buffers = {}, {}, {}, {} -- bulk: catch-up rows, sent after live news
local tokens, TOKEN_CAP, TOKEN_RATE = 6, 6, 1.4
local backoffUntil, counter = 0, 0
-- Guild messages have an allowance of their own. Forever reports success even when it quietly
-- drops a heavy sender's guild messages, so the guild lane is kept slow, and its health is judged
-- by our own messages coming back from the server (each guild message echoes to its sender).
local G_CAP, G_EVERY, G_EVERY_LOST = 5, 6, 60 -- burst; seconds per message; and while echoes are lost
local gTokens = G_CAP
local pendingEcho = {}  -- { text, t } guild messages sent and not yet heard back
Comm.health = { echoes = 0, misses = 0, lastEcho = nil, lost = false }

Comm.peers = {}
Comm.stats = { sent = 0, received = 0 }

local function now() return GetTime and GetTime() or 0 end

local function lockdown()
  if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
    local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
    if ok and locked then return true end
  end
  return false
end

local function rawSend(item)
  if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return "drop" end
  if item.channel == "WHISPER" and not ns.Online(item.target) then return "drop" end
  local ok, res = pcall(C_ChatInfo.SendAddonMessage, ns.PREFIX, item.text, item.channel, item.target)
  if not ok or res == false then return "drop" end
  if res == nil or res == true or res == 0 then return "ok" end
  local E = Enum and Enum.SendAddonMessageResult
  if E then
    if res == E.Success then return "ok" end
    if res == E.AddonMessageThrottle or res == E.ChannelThrottle then return "retry" end
  end
  return "drop"
end

-- Send what the allowances permit, in order; a guild message waiting for the guild allowance
-- doesn't hold up the whispers behind it.
local function drain(q)
  local i = 1
  while i <= #q and tokens >= 1 do
    local item = q[i]
    if item.channel == "GUILD" and gTokens < 1 then
      i = i + 1
    else
      local res = rawSend(item)
      if res == "retry" then backoffUntil = now() + 2; return false end
      table.remove(q, i)
      if res == "ok" then
        tokens = tokens - 1
        Comm.stats.sent = Comm.stats.sent + 1
        if item.channel == "GUILD" then
          gTokens = gTokens - 1
          pendingEcho[#pendingEcho + 1] = { text = item.text, t = now() }
          while #pendingEcho > 30 do table.remove(pendingEcho, 1) end
        end
      end
    end
  end
  return true
end

-- Guild messages not heard back within 15 s count as lost; three in a row with none heard back
-- means the server is dropping ours: the guild lane slows to one message a minute until one returns.
local function checkEchoes()
  local t, h = now(), Comm.health
  while pendingEcho[1] and t - pendingEcho[1].t > 15 do
    table.remove(pendingEcho, 1)
    h.misses = h.misses + 1
    if h.misses >= 3 and not h.lost then
      h.lost = true
      ns.Print("|cffd09050Your shard's guild messages aren't getting through.|r The server may be dropping them; " ..
        "the shard will send less until they do. (/shard sync for the state)")
    end
  end
end

local function onEcho(text)
  for i, p in ipairs(pendingEcho) do
    if p.text == text then table.remove(pendingEcho, i); break end
  end
  local h = Comm.health
  h.echoes, h.misses, h.lastEcho = h.echoes + 1, 0, now()
  if h.lost then h.lost = false; ns.Print("Your shard's guild messages are getting through again.") end
end
Comm._OnEcho, Comm._CheckEchoes = onEcho, checkEchoes

local function pump(elapsed)
  tokens = math.min(TOKEN_CAP, tokens + elapsed * TOKEN_RATE)
  gTokens = math.min(G_CAP, gTokens + elapsed / (Comm.health.lost and G_EVERY_LOST or G_EVERY))
  checkEchoes()
  if now() < backoffUntil or lockdown() then return end
  if not drain(urgent) then return end
  if InCombatLockdown and InCombatLockdown() then return end
  if not drain(queue) then return end
  -- catch-up rows (whispers) go once live news is out, or while what's left waits on the guild allowance
  local guildOnly = true
  for _, it in ipairs(queue) do if it.channel ~= "GUILD" then guildOnly = false; break end end
  if #queue == 0 or (guildOnly and gTokens < 1) then drain(bulk) end
end
Comm._Pump = pump

local pumpFrame = CreateFrame("Frame")
pumpFrame:SetScript("OnUpdate", function(_, elapsed) pump(elapsed) end)

-- priority: true = urgent (battle news, even in combat), "bulk" = catch-up rows, nil = live edits
function Comm.Send(payload, channel, target, isUrgent)
  if ns.practice then return end -- nothing made up ever reaches the guild
  if not (IsInGuild and IsInGuild()) then return end
  payload.p = ns.PROTOCOL
  payload.v = ns.VERSION
  local ok, packed = pcall(Ser.Pack, payload)
  if not ok then return end
  counter = (counter + 1) % 4096
  local id = string.format("%x", counter)
  local n = math.max(1, math.ceil(#packed / CHUNK))
  local q = (isUrgent == "bulk" and bulk) or (isUrgent and urgent) or queue
  for i = 1, n do
    q[#q + 1] = { text = id .. "\t" .. i .. "\t" .. n .. "\t" .. packed:sub((i - 1) * CHUNK + 1, i * CHUNK),
      channel = channel, target = target }
  end
end

function Comm.QueueLength() return #queue + #urgent + #bulk end

function Comm.PeerCount()
  local n, t = 0, now()
  for _, p in pairs(Comm.peers) do if t - p.seen < PEER_TTL then n = n + 1 end end
  return n
end

----------------------------------------------------------------------
-- Outgoing
----------------------------------------------------------------------
-- Battle news jumps the queue (and goes out even in combat): a guildmate fighting nearby needs it now.
local URGENT = { debts = true, anathema = true, relic = true, desecrations = true, calls = true, answers = true, sessions = true, responses = true, debtends = true, hunts = true, signs = true, rides = true, riders = true }
function Comm.Broadcast(coll, key, rec)
  Comm.Send({ op = "P", c = coll, k = key, r = rec }, "GUILD", nil, URGENT[coll])
end

function Comm.Sighting(foe, zone)
  Comm.Send({ op = "S", n = foe, z = zone }, "GUILD", nil, true)
end

-- Word to those near me (a shared rite, a shared kill, a sealed confession). Never the guild lane, which is
-- slow: the group's own channel when everyone meant is in my group, whispers otherwise.
Comm.NEAR = {} -- op -> fn(sender, msg)
local function groupChannel(names)
  if IsInInstance then local ok, inst = pcall(IsInInstance); if ok and inst == true then return nil end end
  local raid = IsInRaid and IsInRaid()
  if not raid and not (IsInGroup and IsInGroup()) then return nil end
  local with = {}
  for i = 1, raid and 40 or 4 do
    local u = (raid and "raid" or "party") .. i
    if UnitExists(u) then with[ns.NameKey(ns.UnitFullName(u))] = true end
  end
  for _, n in ipairs(names) do if not with[ns.NameKey(n)] then return nil end end
  return raid and "RAID" or "PARTY"
end
function Comm.ToNames(payload, names)
  if #names == 0 then return end
  local ch = #names > 1 and groupChannel(names)
  if ch then return Comm.Send(payload, ch, nil, true) end
  for _, n in ipairs(names) do
    local c = {}
    for k, v in pairs(payload) do c[k] = v end
    Comm.Send(c, "WHISPER", n, true)
  end
end

-- Online guildmates heard from with this shard or a newer one, in my zone (or all of them).
function Comm.PeersNear(anywhere)
  local out, t, me = {}, now(), ns.PlayerName()
  local z = GetRealZoneText and GetRealZoneText() or ""
  for name, p in pairs(Comm.peers) do
    local info = ns.roster[name]
    if name ~= me and info and info.online and t - p.seen < PEER_TTL and not Comm.IsNewer("0.23.0", p.version)
      and (anywhere or info.zone == z) then out[#out + 1] = name end
  end
  table.sort(out)
  return out
end

local session -- my current catch-up: { chosen = {}, count = n }

function Comm.Hello()
  if not ns.Data.Ready() then return end
  session = { chosen = {}, count = 0 }
  Comm.Send({ op = "H", dg = ns.Data.Digests(), n = math.random(1, 999999) }, "GUILD")
end

function Comm.FullSync() Comm.Hello() end

-- Am I one of the `count` online shard-bearers chosen to answer this requester? Every client
-- makes the same choice from the peers it has heard from.
local function elected(sender, count, nonce)
  local me = ns.PlayerName()
  local list, t = { me }, now()
  for name, p in pairs(Comm.peers) do
    if name ~= sender and name ~= me and t - p.seen < PEER_TTL and ns.Online(name) then list[#list + 1] = name end
  end
  table.sort(list)
  local start = ns.Hash(sender .. tostring(nonce or "")) % #list
  for i = 0, math.min(count, #list) - 1 do
    if list[(start + i) % #list + 1] == me then return true end
  end
  return false
end

local function sendRows(target, coll, rows)
  local batch, n = {}, 0
  for key, rec in pairs(rows) do
    batch[key] = rec
    n = n + 1
    if n >= BATCH then
      Comm.Send({ op = "B", c = coll, recs = batch }, "WHISPER", target, "bulk")
      batch, n = {}, 0
    end
  end
  if n > 0 then Comm.Send({ op = "B", c = coll, recs = batch }, "WHISPER", target, "bulk") end
end

----------------------------------------------------------------------
-- Incoming
----------------------------------------------------------------------
-- The game vouches for who sent a message, not for the author written in a row. So:
--   * a row fresh from its writer (P) must come from the author it names;
--   * a row passed on by another (B) that carries an officer's authority is taken only from its author
--     or an officer. If a member offers one, the shard asks an officer for it instead.
-- A member's own rows (vows, deeds, debts) passed on by another can't be checked, only the rank.
local AUTHORITY = { offices = true, rites = true, rulings = true, anathema = true, floors = true, relic = true,
  chapters = true, epithets = true, penitents = true, worthy = true, shrines = true, sessions = true, calls = true,
  goals = true, liturgies = true, foetitles = true, writs = true, pages = true, opened = true,
  camps = true, acts = true, notes = true, coffers = true, mottos = true }

local function needsOfficer(coll, rec)
  if AUTHORITY[coll] then return true end
  if type(rec) ~= "table" or type(rec.d) ~= "table" then return false end
  if coll == "grace" then
    if rec.d.src == "ledger" then return true end
    local src = ns.Rules.SOURCES[rec.d.src or ""]
    return src ~= nil and (src.by == "officer" or src.by == "high")
  end
  -- someone else's row, written or rewritten by an officer
  local own = rec.d.who or rec.d.owner or rec.d.victim
  if coll == "bonds" and (rec.d.kind == "sponsor" or rec.d.kind == "squire") then own = rec.d.by end
  if coll == "debtends" then return rec.d.how ~= "settled" end
  if coll == "relics" then return ns.IsOfficer(rec.b) or not ns.SameName(rec.d.offered and rec.d.by or rec.d.from or "", rec.b) end
  return own ~= nil and not ns.SameName(own, rec.b)
end

-- true when this sender may bring this row
function Comm.Vouched(sender, coll, rec, passedOn)
  if type(rec) ~= "table" or type(rec.b) ~= "string" then return false end
  if ns.NameKey(rec.b) == ns.NameKey(sender) then return true end
  if not passedOn then return false end
  if coll == "writs" and ns.Writs and ns.Writs.MayIssue(sender) then return true end
  if (coll == "pages" or coll == "opened") and ns.Pages and ns.Pages.MayWrite(sender) then return true end
  if (coll == "coffers" or coll == "pledges") and ns.Treasury and ns.Treasury.KeepsChest(sender) then return true end
  if coll == "mottos" and ns.Arms and ns.Arms.MayApprove(sender) then return true end
  if (coll == "camps" or coll == "acts" or coll == "notes") and ns.Camps and ns.Camps.MayTell(sender) then return true end
  return ns.IsOfficer(sender) or not needsOfficer(coll, rec)
end

local function onHello(sender, msg)
  if type(msg.dg) ~= "table" then return end
  if not elected(sender, 2, msg.n) then return end
  local mine, differs, bd = ns.Data.Digests(), {}, {}
  for _, c in ipairs(ns.Data.COLLECTIONS) do
    if msg.dg[c] ~= mine[c] then differs[#differs + 1] = c; bd[c] = ns.Data.BucketDigests(c) end
  end
  Comm.Send({ op = "HN", c = differs, bd = bd }, "WHISPER", sender)
end

-- The weeks of a collection where my rows and theirs differ: { [bucket] = true }, or nil if none.
local function differingBuckets(c, theirs)
  local mine, out, any = ns.Data.BucketDigests(c), {}, false
  for b, dg in pairs(mine) do if theirs[b] ~= dg then out[b] = true; any = true end end
  for b, dg in pairs(theirs) do if type(b) == "string" and mine[b] ~= dg then out[b] = true; any = true end end
  return any and out or nil
end
Comm._DifferingBuckets = differingBuckets

local TOKENS_PER_MSG = 20000 -- bytes of tokens in one HT (about 90 parts)

-- Send HT for these collections and weeks, cut into messages of at most TOKENS_PER_MSG.
local function sendTokens(target, list, buckets, back)
  if not buckets then
    local only = {}
    for _, c in ipairs(list) do only[c] = true end
    Comm.Send({ op = "HT", c = list, h = ns.Data.Tokens(only), back = back }, "WHISPER", target)
    return 1
  end
  local sent, cur, curBk, curLen = 0, {}, {}, 0
  local function flush()
    if curLen == 0 and not next(curBk) then return end
    local cl = {}
    for c in pairs(curBk) do cl[#cl + 1] = c end
    table.sort(cl)
    Comm.Send({ op = "HT", c = cl, h = table.concat(cur, ","), bk = curBk, back = back }, "WHISPER", target)
    sent = sent + 1
    cur, curBk, curLen = {}, {}, 0
  end
  for _, c in ipairs(list) do
    local bs = {}
    for b in pairs(buckets[c] or {}) do bs[#bs + 1] = b end
    table.sort(bs)
    for _, b in ipairs(bs) do
      local h = ns.Data.Tokens({ [c] = true }, { [c] = { [b] = true } })
      if curLen > 0 and curLen + #h > TOKENS_PER_MSG then flush() end
      curBk[c] = curBk[c] or {}
      table.insert(curBk[c], b)
      if h ~= "" then cur[#cur + 1] = h; curLen = curLen + #h + 1 end
    end
  end
  flush()
  return sent
end
Comm._SendTokens = sendTokens

-- The first guildmate to answer sends me what I lack; the others wait as backups, used only if the
-- first goes quiet, so the same rows don't arrive twice.
local function askFor(target, list, buckets)
  session.chosen[target] = true
  session.count = session.count + 1
  session.asked = ns.Now()
  sendTokens(target, list, buckets)
end

local function onNeed(sender, msg)
  if not session or type(msg.c) ~= "table" then return end
  session.answered = true
  if #msg.c == 0 or session.chosen[sender] then return end
  local seen, list, buckets = {}, {}, nil
  if type(msg.bd) == "table" then buckets = {} end
  for _, c in ipairs(msg.c) do
    if ns.Data.VALID[c] and not seen[c] then
      seen[c] = true
      if buckets then
        local theirs = type(msg.bd[c]) == "table" and msg.bd[c] or {}
        local diff = differingBuckets(c, theirs)
        if diff then buckets[c] = diff; list[#list + 1] = c end
      else
        list[#list + 1] = c
      end
    end
  end
  if #list == 0 then return end
  if session.count >= 1 then
    session.backups = session.backups or {}
    table.insert(session.backups, { name = sender, list = list, buckets = buckets })
    return
  end
  askFor(sender, list, buckets)
  local s = session
  if C_Timer then
    C_Timer.After(45, function()
      if session ~= s or s.gotRows or not s.backups then return end
      local b = table.remove(s.backups, 1)
      if b then askFor(b.name, b.list, b.buckets) end
    end)
  end
end

local function onTokens(sender, msg)
  if type(msg.c) ~= "table" or type(msg.h) ~= "string" then return end
  local only = {}
  for _, c in ipairs(msg.c) do if ns.Data.VALID[c] then only[c] = true end end
  -- the weeks this message covers (a newer shard); without them, the whole collection
  local bk
  if type(msg.bk) == "table" then
    bk = {}
    for c, list in pairs(msg.bk) do
      if only[c] and type(list) == "table" then
        bk[c] = {}
        for _, b in ipairs(list) do bk[c][tostring(b)] = true end
      end
    end
  end
  local theirs = ns.Data.ParseTokens(msg.h)
  local behind = false
  local mineTokens = {}
  -- in the Order's own sequence, so a newcomer learns who holds each office before what they sealed
  for _, c in ipairs(ns.Data.COLLECTIONS) do if only[c] then
    local rows = {}
    local weeks = bk and bk[c]
    for key, rec in pairs(ns.Data.Raw(c) or {}) do
      if not weeks or weeks[ns.Data.BucketOf(rec)] then
        local kh = ns.Data.KeyHash(c, key)
        mineTokens[kh] = rec.t or 0
        if not theirs[kh] or theirs[kh] < (rec.t or 0) then rows[key] = rec end
      end
    end
    if next(rows) then sendRows(sender, c, rows) end
  end end
  for kh, st in pairs(theirs) do
    if not mineTokens[kh] or mineTokens[kh] < st then behind = true; break end
  end
  if behind and not msg.back then
    local list = {}
    for c in pairs(only) do list[#list + 1] = c end
    table.sort(list)
    sendTokens(sender, list, bk, true)
  end
end

-- Ask an officer who is online with the shard for these weeks of a collection, a week once a session.
function Comm.AskOfficer(coll, weeks)
  if not session then return false end
  session.officer = session.officer or {}
  local want
  for b in pairs(weeks) do
    if not session.officer[coll .. b] then want = want or {}; want[b] = true end
  end
  if not want then return false end
  local t, names = now(), {}
  for name, p in pairs(Comm.peers) do
    if t - p.seen < PEER_TTL and ns.Online(name) and ns.IsOfficer(name) then names[#names + 1] = name end
  end
  if #names == 0 then return false end -- none online: asked again at the next catch-up
  table.sort(names)
  for b in pairs(want) do session.officer[coll .. b] = true end
  sendTokens(names[1], { coll }, { [coll] = want })
  return true
end

local function onBatch(sender, msg)
  if not ns.Data.VALID[msg.c] or type(msg.recs) ~= "table" then return end
  if session then session.gotRows = true end
  local changed, refused = false, nil
  for key, rec in pairs(msg.recs) do
    if type(key) == "string" and type(rec) == "table" then
      if Comm.Vouched(sender, msg.c, rec, true) then
        if ns.Data.Merge(msg.c, key, rec) then changed = true end
      else
        local have = (ns.Data.Raw(msg.c) or {})[key]
        if type(rec.t) == "number" and (not have or (have.t or 0) < rec.t) then
          refused = refused or {}
          refused[ns.Data.BucketOf(rec)] = true
        end
      end
    end
  end
  if refused then Comm.AskOfficer(msg.c, refused) end
  if changed then ns.Fire("DATA_CHANGED", msg.c) end
end

-- Is version string a newer than b? ("0.21.0" > "0.20.3"; anything unreadable is not newer)
function Comm.IsNewer(a, b)
  if type(a) ~= "string" or type(b) ~= "string" then return false end
  local pa, pb = {}, {}
  for n in a:gmatch("%d+") do pa[#pa + 1] = tonumber(n) end
  for n in b:gmatch("%d+") do pb[#pb + 1] = tonumber(n) end
  if #pa == 0 or #pb == 0 then return false end
  for i = 1, math.max(#pa, #pb) do
    local x, y = pa[i] or 0, pb[i] or 0
    if x ~= y then return x > y end
  end
  return false
end

local function dispatch(sender, msg, channel)
  if type(msg) ~= "table" then return end
  if not ns.roster[sender] then return end
  if msg.p ~= ns.PROTOCOL then
    if type(msg.p) == "number" and msg.p > ns.PROTOCOL and not Comm.warned then
      Comm.warned = true
      ns.Print("A brother or sister carries a newer Shieldshard. Update yours so your records keep syncing.")
    end
    return
  end
  Comm.peers[sender] = { seen = now(), version = tostring(msg.v or "?") }
  if not Comm.toldNewer and Comm.IsNewer(msg.v, ns.VERSION) then
    Comm.toldNewer = true
    ns.Print("A brother or sister carries Shieldshard " .. tostring(msg.v) .. " (you have " .. ns.VERSION .. "). Update when you can.")
  end
  Comm.stats.received = Comm.stats.received + 1
  local op = msg.op
  if op == "P" then
    if ns.Data.VALID[msg.c] and type(msg.k) == "string" and Comm.Vouched(sender, msg.c, msg.r) and ns.Data.Merge(msg.c, msg.k, msg.r) then
      ns.Fire("DATA_CHANGED", msg.c, msg.k)
      ns.Fire("ROW_ARRIVED", msg.c, msg.k, sender)
    end
  elseif op == "H" then onHello(sender, msg)
  elseif op == "HN" and channel == "WHISPER" then onNeed(sender, msg)
  elseif op == "HT" and channel == "WHISPER" then onTokens(sender, msg)
  elseif op == "B" and channel == "WHISPER" then onBatch(sender, msg)
  elseif Comm.NEAR[op] and channel ~= "GUILD" then ns.Try("word " .. op, Comm.NEAR[op], sender, msg)
  elseif op == "S" and type(msg.n) == "string" then ns.Fire("SIGHTING", sender, msg.n, tostring(msg.z or ""))
  end
end

function Comm.OnAddonMessage(prefix, text, channel, sender)
  if prefix ~= ns.PREFIX or (channel ~= "GUILD" and channel ~= "WHISPER" and channel ~= "PARTY" and channel ~= "RAID") then return end
  if type(text) ~= "string" or ns.IsSecret(text) then return end
  sender = ns.Name(sender)
  if sender ~= "" and sender == ns.PlayerName() and channel == "GUILD" then onEcho(text) end
  if ns.practice then return end -- it will be asked for again when practice ends
  if sender == "" or (sender == ns.PlayerName() and not Comm.allowSelf) then return end
  if not ns.Data.Ready() then return end
  local id, i, n, part = text:match("^(%x+)\t(%d+)\t(%d+)\t(.*)$")
  i, n = tonumber(i), tonumber(n)
  if not id or not i or not n or n < 1 or n > MAX_PARTS or i > n then return end
  local msg
  if n == 1 then
    msg = Ser.Unpack(part)
  else
    local bkey = sender .. ":" .. id
    local buf = buffers[bkey]
    if not buf or buf.n ~= n then buf = { n = n, parts = {}, got = 0 }; buffers[bkey] = buf end
    buf.time = now()
    if not buf.parts[i] then buf.parts[i] = part; buf.got = buf.got + 1 end
    if buf.got < n then return end
    buffers[bkey] = nil
    msg = Ser.Unpack(table.concat(buf.parts))
  end
  -- the group's channel carries only word between those near each other, never records
  if msg and (channel == "PARTY" or channel == "RAID") and not (type(msg) == "table" and Comm.NEAR[msg.op]) then return end
  if msg then dispatch(sender, msg, channel) end
end

ns.RegisterEvent("CHAT_MSG_ADDON", function(...) Comm.OnAddonMessage(...) end)

local started = false
ns.On("DATA_READY", function()
  if started or not C_Timer then return end
  started = true
  C_Timer.After(5 + math.random() * 5, Comm.Hello)
  C_Timer.NewTicker(15 * 60, Comm.Hello)
  C_Timer.NewTicker(60, function()
    local t = now()
    for k, buf in pairs(buffers) do if t - (buf.time or 0) > 120 then buffers[k] = nil end end
  end)
end)
