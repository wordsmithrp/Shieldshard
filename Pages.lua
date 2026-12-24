-- Shieldshard: hidden pages. A page of the Order's tale that opens only when something is found, done or answered.
-- Written by the High Clerist, the Loremaster or the Marshal. Row: pages[id] =
--   { by, at, title, clue, how, seal, proof, locks = { { c, k } }, when = { ... }, after, shared, pos | spots | picks, pieces, cast, closed }
--   * `seal` is the page's text, scrambled under a key of its own. Each lock holds that key scrambled under a secret:
--     a place, an answer, a name, an order of shrines. The shard tries what it sees against the locks, so the text
--     can't simply be read in the saved files. It keeps honest eyes honest; it is not a vault.
--   * `when` is what else must be true at that moment (the hour, an emote, company, what is worn or carried).
--   * found[id#member] = { page, who, at, key }: who opened it. `key` is there only when the page is shared, and
--     then it opens for everyone. opened[id] is a storyteller opening it by hand, or giving a verdict.
--   * A page written "for my eyes" stays on the storyteller's own shard until it is sent out.
local ADDON, ns = ...
local R = ns.Rules

local Pages = {}
ns.Pages = Pages

R.PAGE_TEXT, R.PAGE_CLUE, R.PAGE_TITLE = 1200, 600, 60
R.PAGE_YARDS, R.PAGE_CELL = 50, 10 -- within this far; the grid a hidden place is locked to
R.PAGE_NEAR = { { 50, "You are upon it." }, { 120, "Burning." }, { 250, "Hot." }, { 500, "Warm." }, { 1000, "Cool." } }
R.PAGE_COLD = "Cold."
R.AGE_DAYS.found, R.AGE_DAYS.opened, R.AGE_DAYS.picks = 400, 400, 200

-- How a page is opened. `ask`: what the storyteller gives. `test`: rests on something not yet proven in the game.
Pages.HOWS = {
  { key = "place", name = "Find a place", ask = "place", hint = "Something lies hidden in the world." },
  { key = "posts", name = "Stand at several places at once", ask = "places", hint = "More than one of you must stand, and at the same moment." },
  { key = "answer", name = "Answer a riddle", ask = "words", hint = "It wants an answer." },
  { key = "order", name = "Visit shrines in the right order", ask = "shrines", hint = "It wants the shrines walked in their right order." },
  { key = "accuse", name = "Name the guilty (a vote)", ask = "names", hint = "The Order must name one." },
  { key = "slay", name = "Slay a boss or a named creature", ask = "words", hint = "Something must fall.", test = true },
  { key = "speak", name = "Speak with a townsperson", ask = "words", hint = "Someone in the world knows more.", test = true },
  { key = "read", name = "Read a book or plaque", ask = "words", hint = "It is written somewhere.", test = true },
  { key = "hand", name = "Opened by the storyteller", hint = "It opens in its own time." },
}
Pages.HOW = {}
for _, h in ipairs(Pages.HOWS) do Pages.HOW[h.key] = h end
Pages.EMOTES = { "KNEEL", "SALUTE", "BOW", "PRAY", "CRY", "MOURN", "SIT", "WAVE", "ROAR", "DANCE", "LAY", "POINT" }
Pages.HOURS = {
  { key = "night", name = "By night (9 at night to 5)", from = 21, to = 5 }, { key = "dawn", name = "At dawn (5 to 7)", from = 5, to = 7 },
  { key = "day", name = "By day (7 to 6 in the evening)", from = 7, to = 18 }, { key = "vespers", name = "At Vespers (6 to 7)", from = 18, to = 19 },
  { key = "compline", name = "At Compline (9 to 10)", from = 21, to = 22 },
}
Pages.HOUR = {}
for _, h in ipairs(Pages.HOURS) do Pages.HOUR[h.key] = h end
Pages.DAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

function Pages.MayWrite(name)
  return ns.IsHighClerist(name) or ns.Data.HoldsOffice(name, "loremaster") or ns.Data.HoldsOffice(name, "marshal")
end

----------------------------------------------------------------------
-- The seal
----------------------------------------------------------------------
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local AT = {}
for i = 1, 64 do AT[B64:byte(i)] = i - 1 end
local function mask(key)
  local x, y = ns.Hash("one" .. key) % 2147483646 + 1, ns.Hash(key .. "two") % 2147483398 + 1
  return function()
    x, y = (x * 16807) % 2147483647, (y * 40692) % 2147483399
    return (x + y) % 256
  end
end
local function scramble(text, key)
  local next, out = mask(key), {}
  for i = 1, #text, 3 do
    local a, b, c = text:byte(i, i + 2)
    local n = #text - i + 1
    a = (a + next()) % 256
    b = b and (b + next()) % 256 or 0
    c = c and (c + next()) % 256 or 0
    local v = a * 65536 + b * 256 + c
    local d = { math.floor(v / 262144), math.floor(v / 4096) % 64, math.floor(v / 64) % 64, v % 64 }
    for j = 1, n == 1 and 2 or n == 2 and 3 or 4 do out[#out + 1] = B64:sub(d[j] + 1, d[j] + 1) end
  end
  return table.concat(out)
end
local function unscramble(s, key)
  if type(s) ~= "string" then return nil end
  local next, out = mask(key), {}
  for i = 1, #s, 4 do
    local v, n = 0, math.min(4, #s - i + 1)
    for j = 0, 3 do
      local x = j < n and AT[s:byte(i + j)] or 0
      if not x then return nil end
      v = v * 64 + x
    end
    local d = { math.floor(v / 65536), math.floor(v / 256) % 256, v % 256 }
    for j = 1, n - 1 do out[#out + 1] = string.char((d[j] - next()) % 256) end
  end
  return table.concat(out)
end
Pages._Scramble, Pages._Unscramble = scramble, unscramble
local function proofOf(id, key) return ns.Hash("proof" .. id .. key) end
local function lockOf(id, secret, key) return { c = ns.Hash("lock" .. id .. secret), k = scramble(key, id .. secret) } end
-- The page's key, if this secret fits one of its locks.
local function turn(id, d, secret)
  local c = ns.Hash("lock" .. id .. secret)
  for _, l in ipairs(type(d.locks) == "table" and d.locks or {}) do
    if l.c == c then
      local key = unscramble(l.k, id .. secret)
      if key and proofOf(id, key) == d.proof then return key end
    end
  end
end

-- An answer as the shard hears it: no capitals, marks or little words.
function Pages.Plain(s)
  s = " " .. tostring(s or ""):lower():gsub("[%p%c]", " "):gsub("%s+", " ") .. " "
  for _, w in ipairs({ "the", "a", "an", "of" }) do s = s:gsub(" " .. w .. " ", " ") end
  return ns.Trim(s)
end
local plain = Pages.Plain

local function cellOf(pos) return math.floor(pos.x / R.PAGE_CELL), math.floor(pos.y / R.PAGE_CELL) end
local function cellSecret(inst, cx, cy) return "place:" .. tostring(inst) .. ":" .. cx .. ":" .. cy end

----------------------------------------------------------------------
-- What a receiving shard asks (Data.lua)
----------------------------------------------------------------------
local function strings(t, most, long)
  if type(t) ~= "table" or #t < 1 or #t > most then return false end
  for _, s in ipairs(t) do if type(s) ~= "string" or s == "" or #s > long then return false end end
  return true
end
local function spot(p) return type(p) == "table" and (type(p.x) == "number" and type(p.y) == "number" or type(p.mx) == "number" and type(p.my) == "number") end
function Pages.Valid(b, d, id)
  if not Pages.MayWrite(b) or type(id) ~= "string" or #id > 40 or id:find("#", 1, true) or not Pages.HOW[d.how] then return false end
  if d.title == "" or #d.title > R.PAGE_TITLE or #d.clue > R.PAGE_CLUE or #d.seal > 1900 or type(d.proof) ~= "number" then return false end
  if type(d.locks) ~= "table" or #d.locks > 12 then return false end
  for _, l in ipairs(d.locks) do if type(l) ~= "table" or type(l.c) ~= "number" or type(l.k) ~= "string" then return false end end
  if d.when ~= nil and type(d.when) ~= "table" then return false end
  local w = d.when or {}
  for f, t in pairs({ company = "number", watch = "number", day = "number", emote = "string", hour = "string", item = "string", worn = "string", who = "string", foot = "boolean" }) do
    if w[f] ~= nil and type(w[f]) ~= t then return false end
  end
  if w.hour and not Pages.HOUR[w.hour] or w.day and not Pages.DAYS[w.day] then return false end
  if d.pos ~= nil and not spot(d.pos) then return false end
  if d.how == "posts" then
    if type(d.spots) ~= "table" or #d.spots < 2 or #d.spots > 5 then return false end
    for _, p in ipairs(d.spots) do if not spot(p) then return false end end
  end
  if d.how == "accuse" and not strings(d.picks, 8, 60) then return false end
  if d.pieces ~= nil and not strings(d.pieces, 10, 300) then return false end
  if d.cast ~= nil and type(d.cast) ~= "table" or d.after ~= nil and type(d.after) ~= "string" then return false end
  return true
end
function Pages.ValidFound(b, d, key)
  return ns.NameKey(b) == ns.NameKey(d.who) and key == d.page .. "#" .. ns.NameKey(b) and (d.key == nil or type(d.key) == "string" and #d.key <= 40)
end
function Pages.ValidPick(b, d, key)
  return ns.NameKey(b) == ns.NameKey(d.who) and key == d.page .. "#" .. ns.NameKey(b) and d.pick >= 1 and d.pick <= 8 and d.pick == math.floor(d.pick)
end
function Pages.ValidOpened(b, d) return Pages.MayWrite(b) and type(d.key) == "string" and #d.key <= 40 and (d.seal == nil or type(d.seal) == "string") end

----------------------------------------------------------------------
-- Reading
----------------------------------------------------------------------
local function drafts() ns.char.pageDrafts = ns.char.pageDrafts or {}; return ns.char.pageDrafts end
-- What only a storyteller's shard keeps: { key, text, wrong } for each page they wrote.
local function mineOnly() ns.db.pageKeys = ns.db.pageKeys or {}; return ns.db.pageKeys end
Pages.Private = function(id) return ns.db and mineOnly()[id] end

function Pages.Get(id) local d = ns.Data.Get("pages", id); if d then return d end return ns.char and drafts()[id], true end

function Pages.IsFor(d, name)
  local w = d.when and d.when.who
  if not w then return true end
  name = name or ns.PlayerName()
  if w == "penitent" then return ns.Vows.IsPenitent(name) and true or false end
  if w == "bearer" then local r = ns.War.Relic(); return r.state == "borne" and ns.SameName(r.bearer, name) end
  local rank = w:match("^rank:(.+)$")
  if rank then return ns.RankStep(name) >= (R.RANK_STEP[rank] or 99) end
  local ch = w:match("^chapter:(.+)$")
  if ch then return true end -- the chapters are no more; such a lock asks nothing
  return ns.SameName(w, name)
end

-- The key by which a page stands open to me, and how: "found", "shared" or "opened".
local function openKey(id, d)
  local function good(k) return type(k) == "string" and proofOf(id, k) == d.proof and k or nil end
  local o = ns.Data.Get("opened", id)
  if o then
    if o.seal then return o.key, "opened", o end -- a verdict carries its own page
    if good(o.key) then return o.key, "opened", o end
  end
  local mine = ns.char and ns.char.pageKeys and ns.char.pageKeys[id]
  if good(mine) then return mine, "found" end
  if d.shared and Pages.IsFor(d) then
    for _, f in ns.Data.Each("found") do if f.page == id and good(f.key) then return f.key, "shared", f end end
  end
end
Pages.OpenKey = openKey
function Pages.IsOpen(id) local d = Pages.Get(id); return d ~= nil and openKey(id, d) ~= nil end

function Pages.Text(id)
  local d = Pages.Get(id)
  if not d then return nil end
  local key, how, row = openKey(id, d)
  if not key then return nil end
  return unscramble(how == "opened" and row.seal or d.seal, key), how, row
end

-- May I follow this page's clue yet?
function Pages.Reached(d) return d.after == nil or Pages.IsOpen(d.after) end

-- The clue as I am given it: my own piece, when it is split.
function Pages.Clue(id, d)
  if not d.pieces then return d.clue end
  local i = d.cast and tonumber(d.cast[ns.NameKey(ns.PlayerName())]) or ns.Hash(ns.NameKey(ns.PlayerName()) .. id) % #d.pieces + 1
  return (d.clue ~= "" and d.clue .. "\n\n" or "") .. (d.pieces[i] or d.pieces[1])
end

function Pages.FoundBy(id)
  local out = {}
  for _, f in ns.Data.Each("found") do if f.page == id and ns.IsGuildmate(f.who) then out[#out + 1] = f end end
  table.sort(out, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.who < b.who end)
  return out
end

-- Every page I may know of: { id, d, open, draft }, the newest first. `all`: a storyteller sees the rest too.
function Pages.List(all)
  local out = {}
  local function add(id, d, draft)
    local open = openKey(id, d) ~= nil
    local see = open or (not d.closed and Pages.IsFor(d) and Pages.Reached(d))
    if see or draft or all then out[#out + 1] = { id = id, d = d, open = open, draft = draft, hidden = not see } end
  end
  for id, d in ns.Data.Each("pages") do add(id, d) end
  for id, d in pairs(ns.char and drafts() or {}) do if not ns.Data.Get("pages", id) then add(id, d, true) end end
  table.sort(out, function(a, b) if a.d.at ~= b.d.at then return a.d.at > b.d.at end return a.id < b.id end)
  return out
end

-- Pages I could open now, of one kind.
local function waiting(how)
  local out = {}
  for _, p in ipairs(Pages.List()) do if not p.open and not p.d.closed and p.d.how == how and (p.draft or Pages.IsFor(p.d)) and Pages.Reached(p.d) then out[#out + 1] = p end end
  return out
end
Pages.Waiting = waiting

----------------------------------------------------------------------
-- What else must be true. Each answers true, or false; `held` is how long I've stood there.
----------------------------------------------------------------------
local lastEmote = {}
function Pages.OnEmote(token) if type(token) == "string" then lastEmote[token:upper()] = ns.Now(); Pages.Soon() end end

local function has(item)
  local count = C_Item and C_Item.GetItemCount or GetItemCount
  if not count then return false end
  local ok, n = pcall(count, item)
  return ok and type(n) == "number" and not ns.IsSecret(n) and n > 0
end
local function wears(what)
  if what == "unarmed" then return GetInventoryItemID ~= nil and not GetInventoryItemID("player", 16) and not GetInventoryItemID("player", 17) end
  if what == "tabard" then return GetInventoryItemID ~= nil and GetInventoryItemID("player", 19) ~= nil end
  local on = C_Item and C_Item.IsEquippedItem or IsEquippedItem
  if not on then return false end
  local ok, v = pcall(on, what)
  return ok and v == true
end
local function hourNow() return GetGameTime and (GetGameTime()) or tonumber(date("%H")) end
function Pages.InHour(key, h)
  local x = Pages.HOUR[key]
  h = h or hourNow()
  if not x then return true end
  if x.from < x.to then return h >= x.from and h < x.to end
  return h >= x.from or h < x.to
end

-- What is wanting, or nil when all is as it should be.
function Pages.Wanting(d, held)
  local w = d.when
  if not w then return nil end
  if w.hour and not Pages.InHour(w.hour) then return "It is not the hour." end
  if w.day and tonumber(date("!%w", ns.Now() + ns.EasternOffset(ns.Now()))) + 1 ~= w.day then return "It is not the day." end
  if w.company and #ns.Witness.Nearby() + 1 < w.company then return "You are too few." end
  if w.item and not has(w.item) then return "You come empty-handed." end
  if w.worn and not wears(w.worn) then return "You are not dressed for it." end
  if w.foot and (ns.char.rodeAt or 0) >= math.max(ns.Now() - 86400, Pages.Since(d)) then return "You did not walk here." end
  if w.watch and (held or 0) < w.watch * 60 and not (held and held >= 30 and ns.War.InFight()) then return "Keep watch here." end
  if w.emote and ns.Now() - (lastEmote[w.emote] or 0) > 12 then return "Something should be done here." end
end
-- When the walk began: the opening of the page before, or a quarter hour ago.
function Pages.Since(d)
  if d.after then
    local at = ns.char.pageAt and ns.char.pageAt[d.after]
    local o = ns.Data.Get("opened", d.after)
    if not at and o then at = o.at end
    if not at then for _, f in ns.Data.Each("found") do if f.page == d.after then at = math.min(at or f.at, f.at) end end end
    if at then return at end
  end
  return ns.Now() - 900
end

----------------------------------------------------------------------
-- Opening
----------------------------------------------------------------------
local function open(id, d, key)
  if openKey(id, d) then return end
  ns.char.pageKeys = ns.char.pageKeys or {}
  ns.char.pageAt = ns.char.pageAt or {}
  ns.char.pageKeys[id], ns.char.pageAt[id] = key, ns.Now()
  local me, draft = ns.PlayerName(), ns.Data.Get("pages", id) == nil
  if not draft then
    local first = #Pages.FoundBy(id) == 0
    ns.Data.Put("found", id .. "#" .. ns.NameKey(me), { page = id, who = me, at = ns.Now(), key = d.shared and key or nil })
    if first and d.shared then ns.Data.Chronicle("page", me .. " found a hidden page: " .. d.title .. ".") end
  end
  ns.Announce("A page is opened: " .. d.title .. ".", 1, 0.9, 0.55, "holy")
  ns.Fire("PAGE_FOUND", id)
  ns.Fire("DATA_CHANGED", "pagekeys")
  if ns.UI and ns.UI.ReadPage then ns.UI.ReadPage(id) end
end

-- Something was seen, said or done: does it open anything? Returns "open", or what is wanting, or nil.
local function try(p, secret, held)
  local key = turn(p.id, p.d, secret)
  if not key then return nil end
  local why = Pages.Wanting(p.d, held)
  if why then return why end
  open(p.id, p.d, key)
  return "open"
end
local told = {} -- page -> { why, at }
local function murmur(p, why)
  if not why or why == "open" then return end
  local x = told[p.id]
  if x and x.why == why and ns.Now() - x.at < 60 then return end
  told[p.id] = { why = why, at = ns.Now() }
  ns.Print("|cffc8b8e8The shard stirs.|r " .. why)
end
local function named(how, secret)
  for _, p in ipairs(waiting(how)) do murmur(p, try(p, secret)) end
end

function Pages.Answer(id, text)
  local d, draft = Pages.Get(id)
  if not d or d.how ~= "answer" or not (draft or Pages.IsFor(d)) or not Pages.Reached(d) or d.closed then return false, "It asks nothing of you." end
  if plain(text) == "" then return false, "Say something." end
  ns.char.pageTries = ns.char.pageTries or {}
  local last = ns.char.pageTries[id]
  if last and ns.Now() - last < 10 then return false, "Think a moment before you answer again." end
  ns.char.pageTries[id] = ns.Now()
  local r = try({ id = id, d = d }, "answer:" .. plain(text))
  if r == "open" then return true end
  return false, r or "The page stays shut. That is not the answer."
end

----------------------------------------------------------------------
-- Watching the world
----------------------------------------------------------------------
local stood, warmth, posts = {}, {}, {}
-- Within reach of a hidden place? The lock is tried from every square of the grid about me.
local function at(p, pos)
  local d = p.d
  if d.pos then
    local yards = ns.Shrines.Distance(pos, d.pos)
    if yards and yards <= R.PAGE_YARDS then return "place:" .. p.id end
    return nil, yards
  end
  if not pos.x then return nil end
  local cx, cy = cellOf(pos)
  local reach = math.ceil(R.PAGE_YARDS / R.PAGE_CELL)
  for dx = -reach, reach do
    for dy = -reach, reach do
      if (dx * dx + dy * dy) * R.PAGE_CELL * R.PAGE_CELL <= R.PAGE_YARDS * R.PAGE_YARDS then
        local s = cellSecret(pos.inst, cx + dx, cy + dy)
        if turn(p.id, d, s) then return s end
      end
    end
  end
end
Pages._At = at

local function warm(p, yards)
  local word = R.PAGE_COLD
  if yards then for _, w in ipairs(R.PAGE_NEAR) do if yards <= w[1] then word = w[2]; break end end end
  if not yards then word = nil end
  if word ~= warmth[p.id] then
    if word and warmth[p.id] then ns.Print("|cffc8b8e8" .. p.d.title .. ":|r " .. word) end
    warmth[p.id] = word
    ns.Fire("DATA_CHANGED", "pagekeys")
  end
end
function Pages.Warmth(id) return warmth[id] end

local function rideTick()
  local up = false
  for _, f in ipairs({ IsMounted, UnitOnTaxi }) do
    local ok, v = pcall(f, "player")
    if ok and v == true then up = true end
  end
  if up then ns.char.rodeAt = ns.Now() end
end

local tellAt = 0
function Pages.Look()
  if not ns.Data.Ready() or not ns.char then return end
  rideTick()
  local places, several = waiting("place"), waiting("posts")
  if #places + #several == 0 then return end
  if UnitOnTaxi and UnitOnTaxi("player") then return end
  local pos, t = ns.Shrines.Pos(), ns.Now()
  if not pos then stood = {}; return end
  for _, p in ipairs(places) do
    local secret, yards = at(p, pos)
    if p.d.pos and p.d.warm then warm(p, secret and 0 or yards) end
    if secret then
      stood[p.id] = stood[p.id] or t
      murmur(p, try(p, secret, t - stood[p.id]))
    else stood[p.id] = nil end
  end
  for _, p in ipairs(several) do
    for i, s in ipairs(p.d.spots) do
      local yards = ns.Shrines.Distance(pos, s)
      if yards and yards <= R.PAGE_YARDS then
        Pages.AtPost(p.id, i, ns.PlayerName())
        if t - tellAt >= 10 then
          tellAt = t
          ns.Comm.ToNames({ op = "PG", g = p.id, i = i }, ns.Comm.PeersNear(true))
        end
      end
    end
  end
end

-- Someone stands at one of a page's places. When each is held by a different member at once, it opens.
function Pages.AtPost(id, i, who)
  local d = Pages.Get(id)
  if not d or d.how ~= "posts" or not d.spots[i] then return end
  posts[id] = posts[id] or {}
  posts[id][i] = posts[id][i] or {}
  posts[id][i][ns.NameKey(who)] = ns.Now()
  if openKey(id, d) or d.closed or not Pages.IsFor(d) or not Pages.Reached(d) then return end
  -- a different member for each place
  local function fill(n, used)
    if n > #d.spots then return true end
    for k, t in pairs(posts[id][n] or {}) do
      if ns.Now() - t <= 25 and not used[k] then
        used[k] = true
        if fill(n + 1, used) then return true end
        used[k] = nil
      end
    end
    return false
  end
  if not fill(1, {}) then return end
  for n = 1, #d.spots do
    local t = posts[id][n][ns.NameKey(ns.PlayerName())]
    if t and ns.Now() - t <= 25 then murmur({ id = id, d = d }, try({ id = id, d = d }, "posts:" .. id)); return end
  end
end
ns.Comm.NEAR.PG = function(sender, msg)
  if type(msg.g) == "string" and type(msg.i) == "number" then Pages.AtPost(msg.g, msg.i, sender) end
end

-- Shrines come to, in order. The last few arrivals are tried against each page's order.
function Pages.OnShrine(key)
  local walk = ns.char.shrineWalk or {}
  ns.char.shrineWalk = walk
  if walk[#walk] and walk[#walk].key == key then return end
  walk[#walk + 1] = { key = key, at = ns.Now() }
  while #walk > 12 do table.remove(walk, 1) end
  for _, p in ipairs(waiting("order")) do
    local from = p.d.after and Pages.Since(p.d) or p.d.at
    local s = ""
    for i = #walk, 1, -1 do
      if walk[i].at < from then break end
      s = walk[i].key .. (s ~= "" and ">" .. s or "")
      local r = try(p, "order:" .. s)
      if r then murmur(p, r); break end
    end
  end
end

----------------------------------------------------------------------
-- Creatures, townsfolk and books. These rest on what the game tells an addon, and want proving in the world.
----------------------------------------------------------------------
local alive, fell = {}, {} -- creature -> when I last saw it living; and falling
function Pages.OnSlain(name)
  if type(name) ~= "string" or ns.IsSecret(name) or name == "" then return end
  local k = plain(name)
  if fell[k] and ns.Now() - fell[k] < 30 then return end -- the same fall, noticed two ways
  fell[k] = ns.Now()
  ns.Fire("CREATURE_SLAIN", name)
  named("slay", "slay:" .. k)
end
local function look(unit)
  if not unit or not UnitExists(unit) then return end
  local okP, player = pcall(UnitIsPlayer, unit)
  if not okP or ns.IsSecret(player) or player then return end
  local name = UnitName(unit)
  local okD, dead = pcall(UnitIsDead or function() end, unit)
  if type(name) ~= "string" or ns.IsSecret(name) or not okD or ns.IsSecret(dead) or dead == nil then return end
  if not dead then alive[name] = ns.Now()
  elseif alive[name] and ns.Now() - alive[name] < 60 then
    alive[name] = nil
    Pages.OnSlain(name)
  end
end
Pages._LookAt = look
local function onUnit(unit)
  if unit == "target" or type(unit) == "string" and (unit:find("^party%d+target$") or unit:find("^boss%d")) then ns.Try("Pages.look", look, unit) end
end
ns.RegisterEvent("PLAYER_TARGET_CHANGED", function() onUnit("target") end)
ns.RegisterEvent("UNIT_HEALTH", onUnit)
ns.RegisterEvent("UNIT_FLAGS", onUnit)
ns.RegisterEvent("ENCOUNTER_END", function(_, name, _, _, won) if won == 1 or won == true then Pages.OnSlain(name) end end)

function Pages.OnSpeak()
  local name = UnitName and UnitName("npc")
  if type(name) == "string" and not ns.IsSecret(name) and name ~= "" then named("speak", "speak:" .. plain(name)) end
end
for _, e in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "MERCHANT_SHOW" }) do
  ns.RegisterEvent(e, function() ns.Try("Pages.OnSpeak", Pages.OnSpeak) end)
end
ns.RegisterEvent("ITEM_TEXT_READY", function()
  local name = ItemTextGetItem and ItemTextGetItem()
  if type(name) == "string" and not ns.IsSecret(name) then named("read", "read:" .. plain(name)) end
end)
ns.RegisterEvent("PLAYER_LOGIN", function()
  if not hooksecurefunc then return end
  if DoEmote then hooksecurefunc("DoEmote", function(token) ns.Try("Pages.OnEmote", Pages.OnEmote, token) end) end
  if C_ChatInfo and C_ChatInfo.PerformEmote then
    hooksecurefunc(C_ChatInfo, "PerformEmote", function(token) ns.Try("Pages.OnEmote", Pages.OnEmote, token) end)
  end
end)

function Pages.Soon() if C_Timer then C_Timer.After(0.2, function() ns.Try("Pages.Look", Pages.Look) end) end end
local atShrine
ns.On("DATA_READY", function()
  C_Timer.NewTicker(4, function() ns.Try("Pages.Look", Pages.Look) end)
  C_Timer.NewTicker(10, function()
    if UnitOnTaxi and UnitOnTaxi("player") then return end
    local here = ns.Shrines.Here()
    if here and here ~= atShrine then ns.Try("Pages.OnShrine", Pages.OnShrine, here) end
    atShrine = here
  end)
end)

----------------------------------------------------------------------
-- Writing
----------------------------------------------------------------------
local function newKey() return ns.NewId() .. ns.NewId() end
local function split(s, by) local out = {}; for x in tostring(s or ""):gmatch("[^" .. by .. "]+") do x = ns.Trim(x); if x ~= "" then out[#out + 1] = x end end return out end

-- spec = { title, clue, text, how, words, pos, spots, shrines, picks, right, wrong, when, after, warm, shared, split }
-- Returns id, or nil and a reason. `draft`: it stays on my own shard, and only I can open it.
function Pages.Write(spec, draft, id)
  local me = ns.PlayerName()
  if not Pages.MayWrite(me) then return nil, "Only the High Clerist, the Loremaster and the Marshal write hidden pages." end
  local title, text = ns.Clean(((spec.title or ""):gsub("[\r\n]+", " ")), 200), ns.Clean(((spec.text or ""):gsub("\r", "")))
  local clue = ns.Clean(((spec.clue or ""):gsub("\r", "")))
  if title == "" then return nil, "Give the page a title." end
  if #title > R.PAGE_TITLE then return nil, "The title is too long." end
  if text == "" then return nil, "Write what the page says." end
  if #text > R.PAGE_TEXT then return nil, "The page is " .. #text - R.PAGE_TEXT .. " letters too long." end
  local how = Pages.HOW[spec.how or ""]
  if not how then return nil, "Choose how it opens." end
  id = id or "p" .. ns.NewId()
  local key, secrets = newKey(), {}
  local d = { by = me, at = ns.Now(), title = title, clue = clue, how = how.key, after = spec.after, shared = spec.shared ~= false or nil, proof = proofOf(id, key) }
  if how.key == "place" then
    if not spec.pos then return nil, "Stand on the spot and mark it." end
    if spec.warm or not spec.pos.x then
      d.pos, d.warm, secrets[1] = spec.pos, spec.warm and true or nil, "place:" .. id
    else secrets[1] = cellSecret(spec.pos.inst, cellOf(spec.pos)) end
  elseif how.key == "posts" then
    if #(spec.spots or {}) < 2 then return nil, "Mark at least two places." end
    d.spots, secrets[1] = spec.spots, "posts:" .. id
  elseif how.key == "order" then
    if #(spec.shrines or {}) < 2 then return nil, "Choose at least two shrines, in their order." end
    for i = 2, #spec.shrines do if spec.shrines[i] == spec.shrines[i - 1] then return nil, "The same shrine can't follow itself." end end
    secrets[1] = "order:" .. table.concat(spec.shrines, ">")
  elseif how.key == "accuse" then
    if #(spec.picks or {}) < 2 then return nil, "Name at least two who might be guilty." end
    if not spec.picks[spec.right or 0] then return nil, "Say which of them is guilty." end
    if ns.Trim(spec.wrong or "") == "" then return nil, "Write what happens if the Order is wrong." end
    if #spec.wrong > R.PAGE_TEXT then return nil, "The page for a wrong verdict is too long." end
    d.picks = {}
    for i, x in ipairs(spec.picks) do d.picks[i] = ns.Clean(x, 60) end
  elseif how.ask == "words" then
    for _, w in ipairs(split(spec.words, ";\n")) do if plain(w) ~= "" then secrets[#secrets + 1] = how.key .. ":" .. plain(w) end end
    if #secrets == 0 then return nil, how.key == "answer" and "Give the answer." or "Give the name." end
    if #secrets > 12 then return nil, "Twelve answers at most." end
  end
  local when = {}
  for k, v in pairs(spec.when or {}) do when[k] = v end
  if next(when) then d.when = when end
  if spec.split then
    local pieces = split(clue, "\n")
    if #pieces < 2 then return nil, "To split a clue, write each piece on a line of its own." end
    if #pieces > 10 then return nil, "Ten pieces at most." end
    for _, p in ipairs(pieces) do if #p > 300 then return nil, "One of the pieces is too long." end end
    d.pieces, d.clue, d.cast = pieces, "", {}
    -- dealt round those here now, then those met lately, so every piece is in someone's hand
    local names = {}
    for _, n in ipairs(ns.rosterList) do
      local p = ns.Comm.peers[n]
      local s = (n == me or ns.Online(n) and p and not ns.Comm.IsNewer("0.27.0", p.version)) and 3 or 0 -- a shard that can show a piece
      for wk = ns.Week() - 1, ns.Week() do if ns.Data.Get("tally", ns.NameKey(n) .. "#" .. wk) then s = s + 1 end end
      if s > 0 then names[#names + 1] = { ns.NameKey(n), s } end
    end
    table.sort(names, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    for i, n in ipairs(names) do if i <= 40 then d.cast[n[1]] = (i - 1) % #pieces + 1 end end
  elseif #clue > R.PAGE_CLUE then return nil, "The clue is " .. #clue - R.PAGE_CLUE .. " letters too long." end
  d.seal, d.locks = scramble(text, key), {}
  for i, s in ipairs(secrets) do d.locks[i] = lockOf(id, s, key) end
  if not Pages.Valid(me, d, id) then return nil, "The shard can't seal that page. Look it over again." end
  mineOnly()[id] = { key = key, text = text, wrong = spec.wrong, right = spec.right, spec = spec, at = ns.Now() }
  if draft then drafts()[id] = d; ns.Fire("DATA_CHANGED", "pagekeys")
  else
    if not ns.Data.Put("pages", id, d) then return nil, "The shard could not send the page." end
    drafts()[id] = nil
    if ns.char.pageKeys then ns.char.pageKeys[id] = nil end -- what I opened while trying it doesn't count
  end
  Pages.Soon()
  return id
end
-- Send out a page I have been trying alone.
function Pages.SendOut(id)
  local x = mineOnly()[id]
  if not drafts()[id] or not x or not x.spec then return nil, "There is no such page on your shard." end
  return Pages.Write(x.spec, false, id)
end
-- Shut what I opened in trying, to try again.
function Pages.Reseal(id) if drafts()[id] and ns.char.pageKeys then ns.char.pageKeys[id] = nil; told[id], stood[id] = nil, nil; ns.Fire("DATA_CHANGED", "pagekeys") end end
function Pages.Burn(id)
  if drafts()[id] then drafts()[id] = nil; mineOnly()[id] = nil; ns.Fire("DATA_CHANGED", "pagekeys"); return true end
  local d = ns.Data.Get("pages", id)
  if not d or not Pages.MayWrite(ns.PlayerName()) then return false, "Only a storyteller takes a page away." end
  local c = {}
  for k, v in pairs(d) do c[k] = v end
  c.closed = ns.Now()
  return ns.Data.Put("pages", id, c)
end
-- Open it for everyone, by hand.
function Pages.OpenForAll(id)
  local x, d = mineOnly()[id], ns.Data.Get("pages", id)
  if not d or not Pages.MayWrite(ns.PlayerName()) then return false, "Only a storyteller opens a page." end
  if not x or proofOf(id, x.key) ~= d.proof then return false, "Only the shard that wrote this page can open it: " .. ns.Name(d.by) .. "'s." end
  if d.how == "accuse" then return false, "This one waits on a verdict." end
  if ns.Data.Get("opened", id) then return false, "It is open already." end
  return ns.Data.Put("opened", id, { page = id, by = ns.PlayerName(), at = ns.Now(), key = x.key })
end

----------------------------------------------------------------------
-- Naming the guilty
----------------------------------------------------------------------
function Pages.Pick(id, n)
  local d = ns.Data.Get("pages", id)
  if not d or d.how ~= "accuse" or not d.picks[n] or d.closed or Pages.IsOpen(id) or not Pages.IsFor(d) or not Pages.Reached(d) then return false, "There is no one to name." end
  return ns.Data.Put("picks", id .. "#" .. ns.NameKey(ns.PlayerName()), { page = id, who = ns.PlayerName(), pick = n, at = ns.Now() })
end
-- { counts = { [i] = n }, total, winner (nil on a tie), mine }
function Pages.Picks(id)
  local d, out = ns.Data.Get("pages", id), { counts = {}, total = 0 }
  if not d or not d.picks then return out end
  for _, v in ns.Data.Each("picks") do
    if v.page == id and d.picks[v.pick] and ns.IsGuildmate(v.who) and Pages.IsFor(d, v.who) then
      out.counts[v.pick] = (out.counts[v.pick] or 0) + 1
      out.total = out.total + 1
      if ns.SameName(v.who, ns.PlayerName()) then out.mine = v.pick end
    end
  end
  local best = 0
  for i = 1, #d.picks do
    local n = out.counts[i] or 0
    if n > best then best, out.winner = n, i elseif n == best then out.winner = nil end
  end
  return out
end
function Pages.Verdict(id)
  local d, x = ns.Data.Get("pages", id), mineOnly()[id]
  if not d or d.how ~= "accuse" or not Pages.MayWrite(ns.PlayerName()) then return false, "Only a storyteller gives the verdict." end
  if not x or not x.right then return false, "Only the shard that wrote this page knows who is guilty: " .. ns.Name(d.by) .. "'s." end
  if ns.Data.Get("opened", id) then return false, "The verdict is given." end
  local v = Pages.Picks(id)
  if v.total == 0 then return false, "No one has been named yet." end
  if not v.winner then return false, "The Order is divided. Let them speak again." end
  local right = v.winner == x.right
  local key = right and x.key or newKey()
  local ok = ns.Data.Put("opened", id, { page = id, by = ns.PlayerName(), at = ns.Now(), key = key, seal = scramble(right and x.text or x.wrong, key), named = { d.picks[v.winner] } })
  if ok then ns.Data.Chronicle("page", "The Order named " .. d.picks[v.winner] .. " (" .. d.title .. ").") end
  return ok, right
end

----------------------------------------------------------------------
-- Word of pages
----------------------------------------------------------------------
ns.On("ROW_ARRIVED", function(coll, key)
  if coll == "pages" then
    local d = ns.Data.Get("pages", key)
    if d and not d.closed and ns.Now() - d.at < 300 and Pages.IsFor(d) and Pages.Reached(d) then
      ns.Announce("The shard murmurs: " .. d.title .. ".", 0.85, 0.75, 1, "chime")
      ns.Print("A hidden page. /shard pages")
    end
  elseif coll == "found" then
    local f = ns.Data.Get("found", key)
    local d = f and ns.Data.Get("pages", f.page)
    if not d or ns.Now() - f.at > 300 then return end
    local _, how, row = openKey(f.page, d)
    if how == "shared" and row == f and #Pages.FoundBy(f.page) == 1 then
      ns.char.pageAt = ns.char.pageAt or {}
      ns.char.pageAt[f.page] = ns.char.pageAt[f.page] or ns.Now()
      ns.Announce(ns.Name(f.who) .. " has opened a page: " .. d.title .. ".", 1, 0.9, 0.55, "holy")
      ns.Print("Read it with /shard pages")
    end
  elseif coll == "opened" then
    local o, d = ns.Data.Get("opened", key), ns.Data.Get("pages", key)
    if o and d and ns.Now() - o.at < 300 then ns.Announce("A page is opened to all: " .. d.title .. ".", 1, 0.9, 0.55, "holy"); ns.Print("Read it with /shard pages") end
  end
end)
