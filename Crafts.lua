-- Shieldshard: the crafts of the Order. Who has which profession, and who can make what.
--   * Each member's own shard records their professions and skill, and the recipes in a profession window
--     when they open it. Nobody else may write a member's crafts.
--   * One row per member and profession: { who, prof, skill, max, at, r = { "id;id;=name;..." } }.
--     A recipe is its spell id in base 36, or "=" and its name where the game gives no id.
--   * Crafts are quiet rows (Data.QUIET): never announced on the guild lane, only traded at catch-up.
--   * A request for work goes straight to the crafter's shard. Nothing goes to chat.
-- Reading the profession window follows Ironforged's Professions.lua, by Firebird Bronze, with permission.
local ADDON, ns = ...

local Crafts = {}
ns.Crafts = Crafts

Crafts.NAMES = { "Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Leatherworking", "Tailoring",
  "Jewelcrafting", "Inscription", "Herbalism", "Mining", "Skinning", "Cooking", "First Aid", "Fishing" }
local KNOWN = {}
for _, n in ipairs(Crafts.NAMES) do KNOWN[n] = true end
-- Never unlearned, and some clients leave them out of the profession list: absence proves nothing.
local SECONDARY = { Cooking = true, ["First Aid"] = true, Fishing = true }
local CHUNK, MAX_CHUNKS = 1800, 12 -- a string in a row may hold 2000 (Data.Shaped)
local SKILL_STEP = 5               -- skill gained before the row is written again in one sitting
local REFRESH_DAYS, KEEP_DAYS = 30, 120
local ASK_EVERY = 30               -- seconds between requests to one crafter, sent or heard

ns.Rules.AGE_DAYS.crafts = KEEP_DAYS -- one who hasn't played in this long drops out of the directory

local function key(who, prof) return ns.NameKey(who) .. "#" .. prof end

-- May this author write this row? (Data.lua asks.)
function Crafts.Valid(b, d, k)
  if ns.NameKey(b) == "" or ns.NameKey(b) ~= ns.NameKey(d.who) or not KNOWN[d.prof] or k ~= key(d.who, d.prof) then return false end
  if d.skill < 0 or d.skill > 1000 or (d.max ~= nil and type(d.max) ~= "number") or d.at > ns.Now() + 86400 then return false end
  if d.r == nil then return true end
  if type(d.r) ~= "table" or #d.r > MAX_CHUNKS then return false end
  local n = 0
  for _, s in pairs(d.r) do n = n + 1; if type(s) ~= "string" then return false end end
  return n == #d.r
end

----------------------------------------------------------------------
-- Recipes, packed small
----------------------------------------------------------------------
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function base36(n)
  local s = ""
  repeat local r = n % 36; s = DIGITS:sub(r + 1, r + 1) .. s; n = (n - r) / 36 until n == 0
  return s
end

-- set = { [token] = true } -> chunks, sorted, so the same recipes always make the same row
local function pack(set)
  local list, out, cur, len = {}, {}, {}, 0
  for t in pairs(set) do list[#list + 1] = t end
  table.sort(list)
  for _, t in ipairs(list) do
    if len + #t + 1 > CHUNK then out[#out + 1] = table.concat(cur, ";"); cur, len = {}, 0 end
    cur[#cur + 1] = t
    len = len + #t + 1
  end
  if #cur > 0 then out[#out + 1] = table.concat(cur, ";") end
  while #out > MAX_CHUNKS do table.remove(out) end
  return #out > 0 and out or nil
end
local function unpackSet(r)
  local set, n = {}, 0
  for _, s in ipairs(type(r) == "table" and r or {}) do
    for t in s:gmatch("[^;]+") do if not set[t] then set[t] = true; n = n + 1 end end
  end
  return set, n
end
Crafts._Pack, Crafts._Unpack = pack, unpackSet

function Crafts.Count(d) return select(2, unpackSet(d.r)) end

local names = {}
-- token -> name, spell id. The name is nil while this client can't tell.
function Crafts.Recipe(token)
  if token:sub(1, 1) == "=" then return (token:sub(2, 100):gsub("|", "/")) end
  local id = #token <= 6 and tonumber(token, 36)
  if not id then return nil end
  if names[id] then return names[id], id end
  local n = ns.db and ns.db.recipeNames and ns.db.recipeNames[id]
  if not n and C_Spell and C_Spell.GetSpellName then
    local ok, v = pcall(C_Spell.GetSpellName, id)
    if ok then n = v end
  end
  if not n and GetSpellInfo then
    local ok, v = pcall(GetSpellInfo, id)
    if ok then n = v end
  end
  if ns.IsSecret(n) or type(n) ~= "string" or n == "" then return nil, id end
  names[id] = n
  return n, id
end

----------------------------------------------------------------------
-- My own crafts
----------------------------------------------------------------------
-- { [profession] = { skill, max } }, or nil when the game isn't telling yet
local function myProfessions()
  local out, any = {}, false
  if GetProfessions and GetProfessionInfo then
    local ok, a, b, c, d, e, f = pcall(GetProfessions)
    if ok then
      for _, i in pairs({ a, b, c, d, e, f }) do
        local fine, name, _, skill, max = pcall(GetProfessionInfo, i)
        if fine and type(name) == "string" then
          any = true
          if KNOWN[name] then out[name] = { skill or 0, max or 0 } end
        end
      end
    end
  end
  if not any and GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() do
      local ok, name, header, _, skill, _, _, max = pcall(GetSkillLineInfo, i)
      if ok and type(name) == "string" and not header then
        any = true
        if KNOWN[name] then out[name] = { skill or 0, max or 0 } end
      end
    end
  end
  return any and out or nil
end

local function ready() return ns.Data.Ready() and ns.IsGuildmate(ns.PlayerName()) end

local function same(a, b)
  if #(a or {}) ~= #(b or {}) then return false end
  for i, s in ipairs(a or {}) do if s ~= b[i] then return false end end
  return true
end

-- found: a set of recipe tokens just read, or nil. They join those known: a filtered window shows fewer.
local function save(prof, skill, max, found, force)
  local me = ns.PlayerName()
  local old = ns.Data.Get("crafts", key(me, prof))
  local r = old and old.r
  if found then
    local set = unpackSet(r)
    for t in pairs(found) do set[t] = true end
    r = pack(set)
  end
  skill, max = tonumber(skill) or old and old.skill or 0, tonumber(max) or old and old.max or 0
  if old and same(old.r, r) and ns.Now() - old.at < REFRESH_DAYS * 86400 then
    if old.skill == skill and old.max == max then return false end
    if not force and old.max == max and math.abs(skill - old.skill) < SKILL_STEP then return false end
  end
  return ns.Data.Put("crafts", key(me, prof), { who = me, prof = prof, skill = skill, max = max, at = ns.Now(), r = r })
end

-- `login`: write every change, however small. In play a point of skill waits for a few more.
function Crafts.ScanSkills(login)
  if not ready() then return end
  local mine = myProfessions()
  if not mine then return end
  for prof, s in pairs(mine) do save(prof, s[1], s[2], nil, login) end
  -- a profession given up
  local me = ns.NameKey(ns.PlayerName())
  local gone = {}
  for k, d in ns.Data.Each("crafts") do
    if ns.NameKey(d.who) == me and not mine[d.prof] and not SECONDARY[d.prof] then gone[#gone + 1] = k end
  end
  for _, k in ipairs(gone) do ns.Data.Delete("crafts", k) end
end

-- The profession window I have open, if it is my own.
function Crafts.ScanWindow()
  if not ready() then return end
  local T = C_TradeSkillUI
  if T and T.GetAllRecipeIDs then
    for _, f in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting", "IsRuneforging" }) do
      if T[f] then
        local ok, v = pcall(T[f])
        if ok and v then return end
      end
    end
    local prof, skill, max
    if T.GetBaseProfessionInfo then
      local ok, i = pcall(T.GetBaseProfessionInfo)
      if ok and type(i) == "table" then prof, skill, max = i.parentProfessionName or i.professionName, i.skillLevel, i.maxSkillLevel end
    end
    if not KNOWN[prof or ""] and T.GetTradeSkillLine then
      local ok, _, name, rank, most = pcall(T.GetTradeSkillLine)
      if ok then prof, skill, max = name, rank, most end
    end
    if not KNOWN[prof or ""] then return end
    if skill == 0 then skill, max = nil, nil end
    local ok, ids = pcall(T.GetAllRecipeIDs)
    if not ok or type(ids) ~= "table" then return end
    local found = {}
    ns.db.recipeNames = ns.db.recipeNames or {}
    for _, id in ipairs(ids) do
      local fine, info = pcall(T.GetRecipeInfo, id)
      if fine and type(info) == "table" and info.learned then
        found[base36(id)] = true
        if type(info.name) == "string" and info.name ~= "" then ns.db.recipeNames[id] = info.name end
      end
    end
    if next(found) then return save(prof, skill, max, found) end
    return
  end
  -- the older window gives names only
  if not (GetTradeSkillLine and GetNumTradeSkills and GetTradeSkillInfo) then return end
  if IsTradeSkillLinked then
    local ok, v = pcall(IsTradeSkillLinked)
    if ok and v then return end
  end
  local ok, prof, skill, max = pcall(GetTradeSkillLine)
  if not ok or not KNOWN[prof or ""] then return end
  local found = {}
  for i = 1, GetNumTradeSkills() do
    local fine, name, kind = pcall(GetTradeSkillInfo, i)
    if fine and type(name) == "string" and kind ~= "header" and kind ~= "subheader" then
      found["=" .. ns.Clean(name:gsub(";", ","), 99)] = true
    end
  end
  if next(found) then return save(prof, skill, max, found) end
end

local waiting = {}
local function soon(what, secs, fn)
  if waiting[what] then return end
  waiting[what] = true
  C_Timer.After(secs, function() waiting[what] = nil; ns.Try("crafts: " .. what, fn) end)
end
local started = false
ns.On("DATA_READY", function() soon("skills", 10, function() started = true; Crafts.ScanSkills(true) end) end)
-- not before the login look: the game may still be counting
ns.RegisterEvent("SKILL_LINES_CHANGED", function() if started then soon("skills", 3, Crafts.ScanSkills) end end)
for _, ev in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED" }) do
  ns.RegisterEvent(ev, function() soon("window", 1.5, Crafts.ScanWindow) end)
end

----------------------------------------------------------------------
-- The directory
----------------------------------------------------------------------
-- Every row of a member still in the guild: { who, prof, skill, max, n, d }
local index
ns.On("DATA_CHANGED", function(coll) if coll == nil or coll == "crafts" then index = nil end end)
ns.On("DATA_READY", function() index = nil end)

-- { rows, recipes }: recipes = { { name, low, id, prof, makers = { row, ... } } }, one for each recipe however
-- many can make it. Worked out once, and again only when a craft changes.
local function directory()
  if index then return index end
  local rows, recipes, by, unread = {}, {}, {}, 0
  for _, d in ns.Data.Each("crafts") do
    local row = { who = d.who, prof = d.prof, skill = d.skill, max = d.max or 0, d = d }
    local set
    set, row.n = unpackSet(d.r)
    rows[#rows + 1] = row
    for t in pairs(set) do
      local name, id = Crafts.Recipe(t)
      if name then
        local k = d.prof .. "#" .. name:lower()
        local r = by[k]
        if not r then
          r = { name = name, low = name:lower(), prof = d.prof, makers = {} }
          by[k] = r
          recipes[#recipes + 1] = r
        end
        r.id = r.id or id
        if r.makers[#r.makers] ~= row then r.makers[#r.makers + 1] = row end
      else unread = unread + 1 end
    end
  end
  table.sort(recipes, function(a, b) if a.low ~= b.low then return a.low < b.low end return a.prof < b.prof end)
  index = { rows = rows, recipes = recipes, unread = unread }
  return index
end

local function present(list)
  local out = {}
  for _, r in ipairs(list) do if ns.IsGuildmate(r.who) then out[#out + 1] = r end end
  return out
end
local function ranked(out)
  table.sort(out, function(a, b)
    local oa, ob = ns.Online(a.who) and 1 or 0, ns.Online(b.who) and 1 or 0
    if oa ~= ob then return oa > ob end
    if a.skill ~= b.skill then return a.skill > b.skill end
    return a.who < b.who
  end)
  return out
end

-- Members with a profession, online first, then the most skilled.
function Crafts.Members(prof)
  local list = {}
  for _, r in ipairs(directory().rows) do if r.prof == prof then list[#list + 1] = r end end
  return ranked(present(list))
end

-- { { prof, rows } } for each profession someone has
function Crafts.Professions()
  local out = {}
  for _, prof in ipairs(Crafts.NAMES) do
    local rows = Crafts.Members(prof)
    if #rows > 0 then out[#out + 1] = { prof = prof, rows = rows } end
  end
  return out
end

-- Recipes holding every word of `text`, in any order ("axe bronze" finds Bronze Axe). opts: prof, who, online.
-- Returns { { recipe, makers } } and how many there are in all.
function Crafts.Search(text, opts, most)
  opts = opts or {}
  local words, out, n = {}, {}, 0
  for w in tostring(text or ""):lower():gmatch("%S+") do words[#words + 1] = w end
  local whoKey = opts.who and ns.NameKey(opts.who)
  local phrase = table.concat(words, " ")
  for _, r in ipairs(directory().recipes) do
    local hit = not opts.prof or r.prof == opts.prof
    for _, w in ipairs(words) do hit = hit and r.low:find(w, 1, true) ~= nil end
    if hit then
      local makers = {}
      for _, m in ipairs(present(r.makers)) do
        if (not whoKey or ns.NameKey(m.who) == whoKey) and (not opts.online or ns.Online(m.who)) then makers[#makers + 1] = m end
      end
      if #makers > 0 then
        n = n + 1
        -- those that begin with what was typed come first
        out[#out + 1] = { recipe = r, makers = makers, first = phrase ~= "" and r.low:find(phrase, 1, true) == 1 and 0 or 1, i = n }
      end
    end
  end
  table.sort(out, function(a, b) if a.first ~= b.first then return a.first < b.first end return a.i < b.i end)
  while most and #out > most do table.remove(out) end
  for _, x in ipairs(out) do ranked(x.makers) end
  return out, n
end

function Crafts.Unread() return directory().unread end

----------------------------------------------------------------------
-- Asking for work
----------------------------------------------------------------------
local asked, heard = {}, {}
function Crafts.Ask(who, recipe, note)
  who = ns.Name(who)
  if ns.NameKey(who) == ns.NameKey(ns.PlayerName()) then return false, "That is your own work." end
  if not ns.Online(who) then return false, ns.Short(who) .. " is offline. Ask again when they are on the road, or send a letter." end
  local t, k = ns.Now(), ns.NameKey(who)
  if asked[k] and t - asked[k] < ASK_EVERY then return false, "You asked " .. ns.Short(who) .. " a moment ago. Give them time to answer." end
  asked[k] = t
  ns.Comm.ToNames({ op = "W", n = ns.Clean(recipe, 100), t = ns.Clean(note or "", 120) }, { who })
  return true
end

ns.Comm.NEAR.W = function(sender, msg)
  if type(msg.n) ~= "string" or ns.IsSecret(msg.n) then return end
  local recipe, note = ns.Clean(msg.n, 100), type(msg.t) == "string" and ns.Clean(msg.t, 120) or ""
  if recipe == "" then return end
  local t, k = ns.Now(), ns.NameKey(sender)
  if heard[k] and t - heard[k] < ASK_EVERY - 5 then return end
  heard[k] = t
  ns.Announce(ns.Short(sender) .. " asks for the work of your hands: " .. recipe, 0.9, 0.8, 0.5, "bell")
  ns.Print(ns.Name(sender) .. " would have you make |cffffd040" .. recipe .. "|r." .. (note ~= "" and (" \"" .. note .. "\"") or "") .. " Whisper them to answer.")
  ns.Comm.ToNames({ op = "WA", n = recipe }, { sender })
end
ns.Comm.NEAR.WA = function(sender, msg)
  local k = ns.NameKey(sender)
  if not asked[k] or type(msg.n) ~= "string" then return end
  ns.Print(ns.Short(sender) .. "'s shard has your request for " .. ns.Clean(msg.n, 100) .. ".")
end
