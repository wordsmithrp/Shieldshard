-- Shieldshard: arms. Every member bears a shield of their own: a color and a symbol they choose, and marks they earn.
--   * arms[member] = { who, color, sym, free, l, r, motto, at }: what they chose. `free` is the symbol they fall back to
--     while one won by a vow is locked. `l` and `r` are supporters (one alone stands on both sides).
--   * won["member#thing"] = { who, key, by, at }: what they won, kept for life. Each shard writes its own member's,
--     except the raven, the guardian and the flame, which only the High Clerist gives.
--   * mottos[member] = { who, text, by, at, refused }: the Herald's word on a motto. Only one approved is shown to the Order.
--   * Everything else on the shield (division, border, stars, band, laurel, helm, robe) is read from the record.
-- A lock is judged by whoever looks, so a row that claims more than was won shows nothing more.
local ADDON, ns = ...
local R = ns.Rules

local Arms = {}
ns.Arms = Arms

local DAY = 86400
Arms.PATH = "Interface\\AddOns\\" .. ADDON .. "\\Arms\\"
R.MOTTO_MAX = 32
R.RIDE_TOGETHER_MINUTES = 30 -- a Ride Out counts once its riders have been together this long
R.WOLF_KILLS = 250
R.VOW_SYMBOL_DAYS = 14
R.BORDER_SILVER, R.BORDER_GOLD = 3, 9 -- vows kept
R.PILGRIM_LASTS = true -- true: once won, the pilgrim stays. false: it stands only while no bell is missed.

local function hex(s) return { tonumber(s:sub(1, 2), 16) / 255, tonumber(s:sub(3, 4), 16) / 255, tonumber(s:sub(5, 6), 16) / 255 } end
Arms.COLORS = { { "blue", "Blue", "2a4f95" }, { "sky", "Sky", "3b86b8" }, { "green", "Green", "1f6b52" }, { "moss", "Moss", "5c6a2b" }, { "red", "Red", "8f2a24" },
  { "wine", "Wine", "6e2148" }, { "purple", "Purple", "5b3a80" }, { "orange", "Orange", "a85f1e" }, { "brown", "Brown", "5e4028" }, { "grey", "Grey", "5d6471" }, { "black", "Black", "22242c" } }
Arms.COLOR = {}
for _, c in ipairs(Arms.COLORS) do Arms.COLOR[c[1]] = { key = c[1], name = c[2], rgb = hex(c[3]) } end
Arms.TINT = { gold = hex("ecc862"), white = hex("e9e8e2"), dark = hex("1d1f27"), pale = hex("8d909b"), iron = hex("6f7178"), silver = hex("d9dbe0"), bright = hex("e3b545"),
  sun = hex("e9bb45"), star = hex("fffdf6") }

Arms.FREE = { { "lamp", "Lamp" }, { "candle", "Candle" }, { "bell", "Bell" }, { "horn", "Horn" }, { "book", "Book" }, { "key", "Key" }, { "harp", "Harp" }, { "sword", "Sword" },
  { "axe", "Axe" }, { "hammer", "Hammer" }, { "bow", "Bow" }, { "anvil", "Anvil" }, { "cog", "Cog" }, { "flask", "Flask" }, { "tower", "Tower" }, { "bridge", "Bridge" },
  { "ship", "Ship" }, { "anchor", "Anchor" }, { "boot", "Boot" }, { "mountain", "Mountain" }, { "moon", "Moon" }, { "oak", "Oak" }, { "rose", "Rose" }, { "thistle", "Thistle" },
  { "sheaf", "Sheaf" }, { "shell", "Shell" }, { "lion", "Lion" }, { "eagle", "Eagle" }, { "hippogryph", "Hippogryph" }, { "horse", "Horse" }, { "stag", "Stag" }, { "boar", "Boar" },
  { "fox", "Fox" }, { "hare", "Hare" }, { "swan", "Swan" }, { "fish", "Fish" }, { "serpent", "Serpent" }, { "bee", "Bee" } }
-- won by deed, or by keeping a vow fourteen days
Arms.LOCKED = { { "cup", "Grail", how = "Bring the Grail home" }, { "wolf", "Wolf's head", how = "Win " .. R.WOLF_KILLS .. " honorable kills in the world" },
  { "dragon", "Dragon's head", how = "Be there when a great dragon falls" },
  { "hand", "Open hand", vow = "mercy" }, { "wheel", "Wheel", vow = "road" }, { "tabard", "Tabard", vow = "tabard" }, { "jugs", "Two jugs", vow = "temperance" }, { "lock", "Padlock", vow = "silence" },
  { "shield", "Shield", vow = "shield" }, { "bowl", "Begging bowl", vow = "poverty" }, { "foot", "Bare foot", vow = "humility" }, { "owl", "Owl", vow = "vigilance" } }
Arms.SYMBOL, Arms.BYVOW = {}, {}
for _, s in ipairs(Arms.FREE) do Arms.SYMBOL[s[1]] = { key = s[1], name = s[2] } end
for _, s in ipairs(Arms.LOCKED) do
  Arms.SYMBOL[s[1]] = { key = s[1], name = s[2], locked = true, how = s.how or ("Keep the Vow of " .. R.VOW[s.vow].name .. " for " .. R.VOW_SYMBOL_DAYS .. " days"), vow = s.vow }
  if s.vow then Arms.BYVOW[s.vow] = s[1] end
end

-- What each says in heraldry, in a word or three. Most are the old writers' readings; sky, moss, brown, grey, the
-- flask, boot, mountain, thistle, hippogryph, tabard and bowl have none settled, so theirs are the Order's own.
Arms.MEANS = { blue = "truth, loyalty", sky = "open heaven", green = "hope, joy", moss = "patient growth", red = "courage, warrior's strength", wine = "patience in battle", purple = "justice, sovereignty", orange = "worthy ambition", brown = "honest earth", grey = "humility, penance", black = "constancy", lamp = "light, zeal", candle = "life, faith", bell = "wards off evil", horn = "the hunt", book = "learning", key = "guardianship, trust", harp = "calm, contemplation", sword = "justice, honor", axe = "duty done", hammer = "honor, craft", bow = "ready for battle", anvil = "honor, strength", cog = "industry", flask = "healing arts", tower = "strength, safety", bridge = "patient authority", ship = "voyages, adventure", anchor = "hope, steadfastness", boot = "travel, readiness", mountain = "endurance", moon = "enlightened, honored", oak = "age, strength", rose = "hope, joy", thistle = "defiance", sheaf = "harvest, plenty", shell = "pilgrim, far traveler", lion = "dauntless courage", eagle = "noble, swift", hippogryph = "valor, devotion", horse = "ready for all", stag = "peace, harmony", boar = "fearless in battle", fox = "wit, shrewd defense", hare = "a peaceful life", swan = "poetry, harmony", fish = "true friendship", serpent = "wisdom", bee = "tireless industry", cup = "faith", wolf = "hard-won perseverance", dragon = "valiant guardian", hand = "faith, sincerity", wheel = "fortune", tabard = "the herald's office", jugs = "relief under siege", lock = "prisoners freed", shield = "a defender", bowl = "humble need", foot = "found the path", owl = "vigilance, wisdom" }

Arms.DRAGONS = { "Onyxia", "Nefarian", "Azuregos", "Ysondre", "Lethon", "Emeriss", "Taerar" }
local DRAGON = {}
for _, n in ipairs(Arms.DRAGONS) do DRAGON[n:lower()] = true end

-- need: how much. given: only by the High Clerist's hand.
Arms.SUPPORTERS = {
  { key = "ram", name = "The ram", need = 20, one = "Ride Out", many = "Ride Outs", how = "See twenty Ride Outs through, half an hour together each time" },
  { key = "hound", name = "The hound", need = 30, one = "day", many = "days", how = "Spend thirty days under a vow. They need not be in a row" },
  { key = "raven", name = "The raven", given = true, how = "Given by the High Clerist to one who carries our story forward" },
  { key = "bear", name = "The bear", need = 20, one = "writ", many = "writs", how = "Lend your hand to twenty writs" },
  { key = "pilgrim", name = "The pilgrim", need = 5, one = "bell", many = "bells in a row", how = "Keep every Vespers and Compline, five in a row, wherever you are" },
  { key = "winged", name = "The winged guardian", given = true, how = "Given by the High Clerist, and seldom" },
}
Arms.SUPPORTER = {}
for _, s in ipairs(Arms.SUPPORTERS) do Arms.SUPPORTER[s.key] = s end
-- also given by hand: a flame on the band, for a great deed the Order saw
Arms.GIFTS = { raven = "The raven", winged = "The winged guardian", deed = "The flame, for a great deed" }

-- band color for each office
local OFFICE = { chaplain = { "inquisitor", "1d1f27" }, hospitaller = { "confessor", "5f3d80" }, almoner = { "almoner", "6b4426" }, herald = { "herald", "ecc862" }, marshal = { "marshal", "b8362c" },
  loremaster = { "loremaster", "4a8fc4" }, relickeeper = { "grailkeeper", "f1eee4" }, deed = { "deed", "f1eee4" } }
for _, o in pairs(OFFICE) do o[2] = hex(o[2]) end
local DIVISION = { companion = "fess", sworn = "pale", shieldbearer = "bend", knight = "quarterly", banneret = "chevron", preceptor = "saltire", seneschal = "gyronny" }
local HELM = { shieldbearer = "kettle", knight = "plume", banneret = "officer", preceptor = "officer", seneschal = "officer", high = "high" }

local function wonThing(k)
  if Arms.SUPPORTER[k] or k == "deed" or k == "cup" or k == "wolf" or k == "dragon" then return true end
  local v = type(k) == "string" and k:match("^vow:(.+)$")
  return v ~= nil and Arms.BYVOW[v] ~= nil
end

----------------------------------------------------------------------
-- Who may write what (Data.lua asks)
----------------------------------------------------------------------
function Arms.Valid(b, d, key)
  if ns.NameKey(b) ~= ns.NameKey(d.who) or key ~= ns.NameKey(b) then return false end
  if not Arms.COLOR[d.color] or not Arms.SYMBOL[d.sym] or not Arms.SYMBOL[d.free] or Arms.SYMBOL[d.free].locked then return false end
  if d.l ~= nil and not Arms.SUPPORTER[d.l] or d.r ~= nil and not Arms.SUPPORTER[d.r] then return false end
  return d.motto == nil or (type(d.motto) == "string" and #d.motto <= R.MOTTO_MAX * 3)
end
function Arms.MayApprove(name) return ns.IsHighClerist(name) or ns.Data.HoldsOffice(name, "herald") end
function Arms.ValidMotto(b, d, key) return Arms.MayApprove(b) and key == ns.NameKey(d.who) and d.text ~= "" and #d.text <= R.MOTTO_MAX * 3 end
function Arms.ValidWon(b, d, key)
  if not wonThing(d.key) or key ~= ns.NameKey(d.who) .. "#" .. d.key then return false end
  if ns.IsHighClerist(b) then return true end
  return ns.NameKey(b) == ns.NameKey(d.who) and not Arms.GIFTS[d.key]
end

----------------------------------------------------------------------
-- What is won, and what may be borne now
----------------------------------------------------------------------
function Arms.Won(name, k) return ns.Data.Get("won", ns.NameKey(name) .. "#" .. k) ~= nil end

-- Does this member hold the vow now? A vow kept to its end leaves a day to take it again.
local function holds(name, vow)
  local t = ns.Now()
  for _, v in ipairs(ns.Vows.Of(name)) do
    if v.d.vow == vow and not v.d.implicit then
      local s = ns.Vows.Status(v)
      if (s == "held" and v.d.from <= t and t < v.d.till + DAY) or (s == "kept" and t - v.d.till < DAY and v.d.till <= t) then return true end
    end
  end
  return false
end

-- May they bear this symbol? true, or false and why ("won": won, but the vow has lapsed).
function Arms.MayBear(name, sym)
  local s = Arms.SYMBOL[sym]
  if not s then return false end
  if not s.locked then return true end
  if s.vow then
    if not Arms.Won(name, "vow:" .. s.vow) then return false, "locked" end
    if not holds(name, s.vow) then return false, "won" end
    return true
  end
  if Arms.Won(name, sym) then return true end
  return false, "locked"
end

function Arms.HasSupporter(name, k)
  if not Arms.SUPPORTER[k] or not Arms.Won(name, k) then return false end
  if k == "pilgrim" and not R.PILGRIM_LASTS and ns.SameName(name, ns.PlayerName()) then return Arms.Progress("pilgrim") >= Arms.SUPPORTER.pilgrim.need end
  return true
end
function Arms.SupportersOf(name)
  local out = {}
  for _, s in ipairs(Arms.SUPPORTERS) do if Arms.HasSupporter(name, s.key) then out[#out + 1] = s.key end end
  return out
end

local function keptCount(name)
  local n = 0
  for _, v in ipairs(ns.Vows.Of(name)) do if not v.d.implicit and ns.Vows.Status(v) == "kept" then n = n + 1 end end
  return n
end

-- What this member chose, or a plain shield in a color drawn from their name.
function Arms.Choice(name)
  local d = ns.Data.Get("arms", ns.NameKey(name))
  if d then return d, true end
  return { who = name, color = Arms.COLORS[ns.Hash(ns.NameKey(name)) % #Arms.COLORS + 1][1], sym = "lamp", free = "lamp" }, false
end

-- "approved", "refused" or "waiting"; nil with no motto.
function Arms.MottoState(name)
  local d = ns.Data.Get("arms", ns.NameKey(name))
  if not d or not d.motto or d.motto == "" then return nil end
  local w = ns.Data.Get("mottos", ns.NameKey(name))
  if not w or w.text ~= d.motto then return "waiting" end
  return w.refused and "refused" or "approved"
end
-- Mottos waiting on the Herald: { { who, text } }
function Arms.MottosWaiting()
  local out = {}
  for _, d in ns.Data.Each("arms") do if ns.IsGuildmate(d.who) and Arms.MottoState(d.who) == "waiting" then out[#out + 1] = { who = ns.Name(d.who), text = d.motto } end end
  table.sort(out, function(a, b) return a.who < b.who end)
  return out
end
function Arms.JudgeMotto(name, yes)
  local me, d = ns.PlayerName(), ns.Data.Get("arms", ns.NameKey(name))
  if not Arms.MayApprove(me) then return false, "The Herald approves mottos." end
  if not d or not d.motto then return false, "They have no motto now." end
  if not ns.Data.Put("mottos", ns.NameKey(name), { who = ns.Name(name), text = d.motto, by = me, at = ns.Now(), refused = not yes or nil }) then return false, "The shard would not write it." end
  if yes then
    ns.Data.Chronicle("arms", ns.Name(name) .. " takes a motto: \"" .. d.motto .. "\"")
    ns.Print("|cffe8d27a" .. ns.Name(name) .. " takes a motto:|r \"" .. d.motto .. "\"")
  end
  return true
end

-- Everything there is to draw. `try` (optional) holds choices not yet made, for the arms maker.
function Arms.Of(name, try)
  local d = try or Arms.Choice(name)
  local rank = ns.RankKey(name) or "pilgrim"
  local a = { name = name, high = rank == "high", color = d.color, division = DIVISION[rank], helm = HELM[rank], motto = d.motto ~= "" and (try or Arms.MottoState(name) == "approved") and d.motto or nil }
  a.robe = a.helm == "officer" or a.helm == "high"
  local ok, why = Arms.MayBear(name, d.sym)
  a.sym, a.lapsed = ok and d.sym or d.free or "lamp", why == "won"
  local kept = keptCount(name)
  a.border = kept >= R.BORDER_GOLD and "bright" or kept >= R.BORDER_SILVER and "silver" or "iron"
  a.stars = math.min(6, ns.Fellowship.MarkCount(name))
  a.band = {}
  if not a.high then
    for _, o in ipairs(R.OFFICES) do
      if OFFICE[o.key] and #a.band < 3 and ns.Data.HoldsOffice(name, o.key) then a.band[#a.band + 1] = { mark = OFFICE[o.key][1], rgb = OFFICE[o.key][2] } end
    end
    if #a.band < 3 and Arms.Won(name, "deed") then a.band[#a.band + 1] = { mark = "deed", rgb = OFFICE.deed[2], tint = true } end
  end
  for _, h in ipairs(ns.Honor.Of(name)) do
    if h.kind == "laurel" and not (R.LAUREL[h.key] and R.LAUREL[h.key].wry) then a.laurel = "bright" elseif not a.laurel and not (R.HONOR[h.key] and R.HONOR[h.key].wry) and h.kind ~= "laurel" then a.laurel = "silver" end
  end
  local l, r = d.l and Arms.HasSupporter(name, d.l) and d.l or nil, d.r and Arms.HasSupporter(name, d.r) and d.r or nil
  a.left, a.right = l or r, r or l
  a.veiled = ns.Vows.IsPenitent(name)
  return a
end

-- choice = { color, sym, l, r, motto }
function Arms.Bear(c)
  local me = ns.PlayerName()
  if not Arms.COLOR[c.color or ""] then return false, "Choose a color." end
  local ok, why = Arms.MayBear(me, c.sym)
  if not ok then return false, why == "won" and "Its vow has lapsed. Take the vow again and the symbol is yours." or "That symbol is not yet won." end
  for _, k in ipairs({ "l", "r" }) do if c[k] and not Arms.HasSupporter(me, c[k]) then return false, "That supporter is not yet won." end end
  local free = c.sym
  if Arms.SYMBOL[c.sym].locked then free = Arms.Choice(me).free or "lamp" end
  local motto = ns.Clean((c.motto or ""):gsub("[\r\n]+", " "), R.MOTTO_MAX * 3)
  if c.l == nil and c.r then c.l, c.r = c.r, nil end
  local had = select(2, Arms.Choice(me))
  if not ns.Data.Put("arms", ns.NameKey(me), { who = me, color = c.color, sym = c.sym, free = free, l = c.l, r = c.r ~= c.l and c.r or nil, motto = motto ~= "" and motto or nil, at = ns.Now() }) then
    return false, "The shard would not take them."
  end
  if motto ~= "" and Arms.MottoState(me) == "waiting" then
    if Arms.MayApprove(me) then Arms.JudgeMotto(me, true)
    else ns.Print("Your motto goes to the Herald. The Order will see it once it is approved.") end
  end
  if not had then ns.Data.Chronicle("arms", me .. " took arms: " .. Arms.SYMBOL[c.sym].name:lower() .. " on " .. Arms.COLOR[c.color].name:lower() .. ".") end
  return true
end

----------------------------------------------------------------------
-- Winning
----------------------------------------------------------------------
local WORDS = { cup = "the Grail upon a shield, for bringing it home", wolf = "the wolf's head", dragon = "the dragon's head" }
function Arms.Name(k)
  if Arms.SUPPORTER[k] then return Arms.SUPPORTER[k].name:gsub("^T", "t") .. "" end
  local v = k:match("^vow:(.+)$")
  if v then return "the " .. Arms.SYMBOL[Arms.BYVOW[v]].name:lower() end
  return WORDS[k] or (k == "deed" and "the flame") or k
end

function Arms.Win(k)
  local me = ns.PlayerName()
  if not ns.Data.Ready() or not wonThing(k) or Arms.GIFTS[k] or Arms.Won(me, k) then return false end
  if not ns.Data.Put("won", ns.NameKey(me) .. "#" .. k, { who = me, key = k, by = me, at = ns.Now() }) then return false end
  ns.Announce(Arms.SUPPORTER[k] and (Arms.SUPPORTER[k].name .. " comes to stand beside your shield.") or ("You have won " .. Arms.Name(k) .. " for your arms."), 1, 0.88, 0.5, "holy")
  ns.Data.Chronicle("arms", me .. (Arms.SUPPORTER[k] and " is joined by " or " has won ") .. Arms.Name(k) .. (Arms.SUPPORTER[k] and ", who will stand beside their shield." or "."))
  return true
end

-- The High Clerist's gift: the raven, the winged guardian, or the flame. The reason goes into the Book.
function Arms.Give(name, k, why)
  if not ns.IsHighClerist(ns.PlayerName()) then return false, "Only the High Clerist gives this." end
  if not Arms.GIFTS[k] or not ns.IsGuildmate(name) then return false, "Choose what to give, and to whom." end
  if Arms.Won(name, k) then return false, ns.Short(name) .. " has it already." end
  why = ns.Clean((why or ""):gsub("[\r\n]+", " "), 120)
  if why == "" then return false, "Say why. It is written in the Book." end
  if not ns.Data.Put("won", ns.NameKey(name) .. "#" .. k, { who = ns.Name(name), key = k, by = ns.PlayerName(), at = ns.Now() }) then return false, "The shard would not write it." end
  ns.Data.Chronicle("arms", ns.Name(name) .. " is given " .. Arms.Name(k) .. " by the High Clerist: " .. why)
  return true
end
function Arms.TakeBack(name, k)
  if not ns.IsHighClerist(ns.PlayerName()) then return false, "Only the High Clerist may." end
  return ns.Data.Delete("won", ns.NameKey(name) .. "#" .. k)
end

ns.On("ROW_ARRIVED", function(coll, key)
  if coll == "mottos" then
    local d = ns.Data.Get("mottos", key)
    if not d or ns.Now() - d.at > 600 then return end
    local mine = ns.SameName(d.who, ns.PlayerName())
    if d.refused then if mine then ns.Print("The Herald asks you for another motto. (Service Record, Arms)") end
    else ns.Print("|cffe8d27a" .. ns.Name(d.who) .. " takes a motto:|r \"" .. d.text .. "\"") end
    return
  end
  if coll == "arms" and Arms.MayApprove(ns.PlayerName()) then
    local d = ns.Data.Get("arms", key)
    if d and ns.Now() - d.at < 600 and Arms.MottoState(d.who) == "waiting" then ns.Print(ns.Name(d.who) .. " asks the Herald for a motto: \"" .. d.motto .. "\" (Officer, Needs you)") end
  end
  if coll ~= "won" then return end
  local d = ns.Data.Get("won", key)
  if not d or ns.Now() - (d.at or 0) > 600 then return end
  local mine = ns.SameName(d.who, ns.PlayerName())
  if Arms.SUPPORTER[d.key] or Arms.GIFTS[d.key] then
    ns.Announce(mine and ("The High Clerist gives you " .. Arms.Name(d.key) .. ". Bear it well.") or (ns.Name(d.who) .. " is joined by " .. Arms.Name(d.key) .. "."), 1, 0.88, 0.5, "chime")
  end
end)

----------------------------------------------------------------------
-- Counting toward them. Kept by my own shard: { rides = { [ride] = minutes, n }, bells = { run, last, best } }
----------------------------------------------------------------------
local function toward()
  ns.char.toward = ns.char.toward or {}
  local t = ns.char.toward
  t.rides = t.rides or { n = 0, had = {} }
  t.bells = t.bells or { run = 0, best = 0 }
  return t
end

-- Days under at least one vow, whichever and however many at once. A broken vow gives none.
function Arms.VowDays(name)
  local spans, t = {}, ns.Now()
  for _, v in ipairs(ns.Vows.Of(name)) do
    local s = ns.Vows.Status(v)
    if not v.d.implicit and (s == "held" or s == "kept" or s == "cleared") then
      spans[#spans + 1] = { v.d.from, math.min(t, v.d.till) }
    end
  end
  table.sort(spans, function(a, b) return a[1] < b[1] end)
  local sum, upto = 0, 0
  for _, s in ipairs(spans) do
    local from = math.max(s[1], upto)
    if s[2] > from then sum = sum + s[2] - from; upto = s[2] end
  end
  return math.floor(sum / DAY + 0.001)
end

-- How far I have come. Given ones have no count.
function Arms.Progress(k)
  local me = ns.PlayerName()
  if k == "ram" then return toward().rides.n
  elseif k == "hound" then return Arms.VowDays(me)
  elseif k == "bear" then return ns.Tally.Count(ns.Tally.Gather()[ns.NameKey(me)] or { months = {}, grace = {} }, "answered", "all")
  elseif k == "pilgrim" then
    -- once the bell after the last I kept has rung out unkept, the run is over
    local b = toward().bells
    if not b.last then return 0 end
    return ns.Deeds.LastBell() > b.last and 0 or b.run
  elseif k == "wolf" then return ns.Tally.WorldKills(me) end
  return 0
end
function Arms.ProgressText(k)
  local s = Arms.SUPPORTER[k]
  if s and s.need then local n = math.min(s.need, Arms.Progress(k)); return n .. " of " .. s.need .. " " .. s.many end
  if k == "wolf" then return math.min(R.WOLF_KILLS, Arms.Progress(k)) .. " of " .. R.WOLF_KILLS .. " kills" end
end

function Arms.Check()
  if not ns.Data.Ready() or not ns.char or not ns.IsGuildmate(ns.PlayerName()) then return end
  local me = ns.PlayerName()
  for _, s in ipairs(Arms.SUPPORTERS) do
    if s.need and not Arms.Won(me, s.key) and Arms.Progress(s.key) >= s.need then Arms.Win(s.key) end
  end
  if not Arms.Won(me, "wolf") and Arms.Progress("wolf") >= R.WOLF_KILLS then Arms.Win("wolf") end
  if not Arms.Won(me, "cup") and ns.Data.Get("laurels", ns.NameKey(me) .. "#grailfinder") then Arms.Win("cup") end
  for _, v in ipairs(ns.Vows.Of(me)) do
    if not v.d.implicit and (v.d.days or 0) >= R.VOW_SYMBOL_DAYS and ns.Vows.Status(v) == "kept" and Arms.BYVOW[v.d.vow] then Arms.Win("vow:" .. v.d.vow) end
  end
end

-- Both bells, day upon day: a run is broken by a bell let pass.
ns.On("HOUR_KEPT", function(bell)
  local b = toward().bells
  if b.last == bell then return end
  b.run = b.last == bell - 1 and b.run + 1 or 1
  b.last, b.best = bell, math.max(b.best or 0, b.run)
  if not Arms.Won(ns.PlayerName(), "pilgrim") then
    if b.run >= Arms.SUPPORTER.pilgrim.need then Arms.Win("pilgrim")
    else ns.Print("You have kept " .. Arms.ProgressText("pilgrim") .. ".") end
  end
end)
ns.On("CREATURE_SLAIN", function(name)
  if type(name) == "string" and DRAGON[name:lower()] then Arms.Win("dragon") end
end)
ns.On("DEED", function(src)
  if src == "relic" then Arms.Win("cup") elseif src == "answered" then C_Timer.After(2, function() ns.Try("Arms.Check", Arms.Check) end) end
end)
ns.On("VOW_KEPT", function() C_Timer.After(2, function() ns.Try("Arms.Check", Arms.Check) end) end)

-- A Ride Out is seen through when I have been grouped with its leader (or, leading, with one who signed on) long enough.
function Arms.RideTick(minutes)
  if not ns.Data.Ready() or not ns.char then return end
  local w, me, t = toward().rides, ns.PlayerName(), ns.Now()
  for id, x in pairs(w.had) do if t - (x.at or 0) > 4 * DAY then w.had[id] = nil end end
  for _, x in ipairs(ns.Rides.List()) do
    local d = x.d
    if t >= d.at and t - d.at < 12 * 3600 then
      local led, with = ns.SameName(d.who, me), false
      if led then for _, r in ipairs(ns.Rides.Riders(x.key)) do if ns.Rides.InMyGroup(r.who) then with = true end end
      else with = ns.Rides.MyRole(x.key) ~= nil and ns.Rides.InMyGroup(d.who) end
      if with then
        local h = w.had[x.key] or { m = 0 }
        w.had[x.key] = h
        h.at = t
        if not h.done then
          h.m = h.m + minutes
          if h.m >= R.RIDE_TOGETHER_MINUTES then
            h.done, w.n = true, w.n + 1
            if not Arms.Won(me, "ram") then ns.Print("A Ride Out seen through: " .. Arms.ProgressText("ram") .. ".") end
            Arms.Check()
          end
        end
      end
    end
  end
end

ns.On("DATA_READY", function()
  C_Timer.NewTicker(60, function() ns.Try("Arms.RideTick", Arms.RideTick, 1) end)
  C_Timer.NewTicker(900, function() ns.Try("Arms.Check", Arms.Check) end)
  C_Timer.After(75, function() ns.Try("Arms.Check", Arms.Check) end)
end)
