-- Shieldshard: the Roll of Honor. Titles held by whoever leads in a deed this season, laurels earned once and
-- kept, wry ones for those who ask for them, and the names the Order gives its enemies. Honor only: none of
-- it earns Grace or opens a door.
--   honors   key = title: { who, n, at, past = { { who, at } } }, written by the shard of the one who takes it
--   laurels  key = "<name>#<laurel>": { who, key, at }
--   styles   key = name: { who, wear, wry, named = { [title] = text } }
local ADDON, ns = ...
local R = ns.Rules

local Honor = {}
ns.Honor = Honor

function Honor.Style(name) return ns.Data.Get("styles", ns.NameKey(name)) or {} end

local function restyle(changes)
  local me, c = ns.PlayerName(), {}
  for k, v in pairs(Honor.Style(me)) do c[k] = v end
  for k, v in pairs(changes) do if v == false then c[k] = nil else c[k] = v end end
  c.who, c.at = me, ns.Now()
  return ns.Data.Put("styles", ns.NameKey(me), c)
end

-- Everyone in the running for a title: { { name, n } }, most first.
function Honor.Board(h, when)
  local list = ns.Tally.Board(h.src, when)
  if not h.wry then return list end
  local out = {}
  for _, x in ipairs(list) do if Honor.Style(x.name).wry then out[#out + 1] = x end end
  return out
end

local cache
ns.On("DATA_CHANGED", function(coll)
  if coll == nil or coll == "tally" or coll == "grace" or coll == "honors" or coll == "styles" or coll == "falls"
    or coll == "laurels" or coll == "epithets" or coll == "foetitles" or coll == "regard" or coll == "debts" or coll == "debtends" then cache = nil end
end)
local function memo(k, fn)
  if not cache or ns.Now() - cache.at > 60 then cache = { at = ns.Now(), v = {} } end
  if cache.v[k] == nil then cache.v[k] = fn() end
  return cache.v[k]
end

-- { [title key] = { name, n, second, h } }: who holds each title now. A tie leaves it where it was.
function Honor.Holders()
  return memo("holders", function()
    local out = {}
    for _, h in ipairs(R.HONORS) do
      local b = Honor.Board(h, "season")
      if b[1] and b[1].n >= h.min then
        local who, row = b[1], ns.Data.Get("honors", h.key)
        for _, x in ipairs(b) do
          if x.n < b[1].n then break end
          if row and ns.NameKey(row.who) == ns.NameKey(x.name) then who = x end
        end
        local second
        for _, x in ipairs(b) do if x.name ~= who.name then second = x; break end end
        out[h.key] = { name = who.name, n = who.n, second = second, h = h }
      end
    end
    return out
  end)
end

function Honor.TitleText(key, name)
  local s = Honor.Style(name)
  local own = type(s.named) == "table" and s.named[key]
  local def = R.HONOR[key] or R.LAUREL[key]
  -- only an ending may be a member's own ("the Lamplighter of Menethil")
  if own and def and type(own) == "string" and own:find(def.text .. " of ", 1, true) == 1 and #own <= 60 then return own end
  return def and def.text or key
end

-- { { text, key, kind = "awarded" | "title" | "laurel", id } }: everything a member may be called
function Honor.Of(name)
  return memo("of#" .. ns.NameKey(name), function()
    local out = {}
    for id, d in ns.Data.Each("epithets") do
      if ns.SameName(d.who, name) and type(d.text) == "string" then out[#out + 1] = { text = d.text, key = "a:" .. id, id = id, kind = "awarded" } end
    end
    for key, x in pairs(Honor.Holders()) do
      if ns.NameKey(x.name) == ns.NameKey(name) then out[#out + 1] = { text = Honor.TitleText(key, name), key = key, kind = "title" } end
    end
    local wry = Honor.Style(name).wry
    for _, d in ns.Data.Each("laurels") do
      local def = R.LAUREL[d.key or ""]
      if def and ns.NameKey(d.who) == ns.NameKey(name) and (not def.wry or wry) then
        out[#out + 1] = { text = Honor.TitleText(d.key, name), key = d.key, kind = "laurel" }
      end
    end
    table.sort(out, function(a, b) return a.text < b.text end)
    return out
  end)
end

-- The one they wear, or the first they have.
function Honor.Worn(name)
  local list, wear = Honor.Of(name), Honor.Style(name).wear
  if wear == "none" then return nil end
  for _, e in ipairs(list) do if e.key == wear then return e.text end end
  return list[1] and list[1].text
end

function Honor.Wear(key) return restyle({ wear = key or false }) end
function Honor.SetWry(on) return restyle({ wry = on and true or false }) end

-- An offering: make a title you hold your own, by saying where or what it is of.
function Honor.Rename(key, of)
  local me, held = ns.PlayerName(), nil
  for _, e in ipairs(Honor.Of(me)) do if e.key == key and e.kind ~= "awarded" then held = e end end
  if not held then return false, "You don't hold that epithet." end
  of = ns.Clean((of or ""):gsub("^%s*[Oo]f%s+", ""), 30)
  if of == "" then return false, "Say what it is of: \"Menethil\"." end
  local def = R.HONOR[key] or R.LAUREL[key]
  local text = def.text .. " of " .. of
  local ok, why = ns.Grace.Spend("renamed", key, text)
  if not ok then return false, why end
  local named = {}
  for k, v in pairs(Honor.Style(me).named or {}) do named[k] = v end
  named[key] = text
  restyle({ named = named, wear = key })
  ns.Data.Chronicle("epithet", me .. " is now called " .. text .. ".")
  return true, text
end

----------------------------------------------------------------------
-- Taking a title. The shard of the one who leads writes it, and the Order hears when it changes hands.
----------------------------------------------------------------------
function Honor.Check()
  if not ns.Data.Ready() then return 0 end
  local me, n = ns.PlayerName(), 0
  for key, x in pairs(Honor.Holders()) do
    local row = ns.Data.Get("honors", key)
    if ns.NameKey(x.name) == ns.NameKey(me) and not (row and ns.NameKey(row.who) == ns.NameKey(me)) then
      local past = {}
      if row then
        past[1] = { who = row.who, at = row.at }
        for i, p in ipairs(type(row.past) == "table" and row.past or {}) do if i < 10 then past[#past + 1] = p end end
      end
      if ns.Data.Put("honors", key, { who = me, n = x.n, at = ns.Now(), past = past }) then
        n = n + 1
        if row then
          ns.Announce("You take the title " .. x.h.text .. " from " .. ns.Name(row.who) .. ".", 1, 0.88, 0.5, "chime")
          ns.Data.Chronicle("epithet", me .. " took the title " .. x.h.text .. " from " .. ns.Name(row.who) .. " (" .. x.n .. " " .. x.h.desc .. ").")
        else ns.Print("You are the first to be called " .. x.h.text .. " (" .. x.h.desc .. ").") end
      end
    end
  end
  return n
end

ns.On("ROW_ARRIVED", function(coll, key)
  if coll ~= "honors" and coll ~= "laurels" then return end
  local d = ns.Data.Get(coll, key)
  if not d or ns.Now() - (d.at or 0) > 600 then return end
  if coll == "honors" then
    local prev = type(d.past) == "table" and d.past[1]
    local h = R.HONOR[key]
    if prev and h then
      ns.Announce(ns.Name(d.who) .. " has taken the title " .. h.text .. " from " .. ns.Name(prev.who) .. ".", 1, 0.88, 0.5, "chime")
    end
  elseif R.LAUREL[d.key or ""] and not R.LAUREL[d.key].wry then
    ns.Announce(ns.Name(d.who) .. " is named " .. R.LAUREL[d.key].text .. ".", 1, 0.88, 0.5, "chime")
  end
end)

----------------------------------------------------------------------
-- Laurels
----------------------------------------------------------------------
function Honor.Earn(key)
  local def, me = R.LAUREL[key], ns.PlayerName()
  if not def or not ns.Data.Ready() then return false end
  local k = ns.NameKey(me) .. "#" .. key
  if ns.Data.Get("laurels", k) then return false end
  if not ns.Data.Put("laurels", k, { who = me, key = key, at = ns.Now() }) then return false end
  if def.wry and not Honor.Style(me).wry then return true end -- kept quietly, unless they ask for the wry ones
  ns.Announce("You are named " .. def.text .. ": " .. def.desc .. ".", 1, 0.88, 0.5, "holy")
  ns.Data.Chronicle("epithet", me .. " is named " .. def.text .. ": " .. def.desc .. ".")
  return true
end
ns.On("LAUREL", Honor.Earn)

ns.On("DEED", function(src)
  if src == "relic" then Honor.Earn("grailfinder") elseif src == "anathema" then Honor.Earn("anathemasend") end
end)
ns.On("DEBT_SETTLED", function(_, d)
  if type(d.fell) == "number" and ns.Now() - d.fell <= 600 then Honor.Earn("swift") end
end)
ns.On("VOW_KEPT", function(d)
  if (d.days or 0) >= 14 and d.vow == "silence" then Honor.Earn("silent") end
  if (d.days or 0) >= 14 and d.vow == "humility" then Honor.Earn("barefoot") end
end)

-- The Last Standing: an honorable kill while every guildmate in my group lies dead.
ns.On("HONORABLE_KILL", function(foe)
  if not ns.War.InWorld() or not ns.War.Fought(foe) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then return end
  local fallen = 0
  for i = 1, (IsInRaid and IsInRaid()) and 40 or 4 do
    local u = ((IsInRaid and IsInRaid()) and "raid" or "party") .. i
    if UnitExists(u) and not UnitIsUnit(u, "player") and ns.IsGuildmate(ns.UnitFullName(u)) then
      if UnitIsDeadOrGhost(u) then fallen = fallen + 1 else return end
    end
  end
  if fallen > 0 then Honor.Earn("laststanding") end
end)

-- Those worked out from the record, looked at now and then.
function Honor.CheckLaurels()
  if not ns.Data.Ready() or not ns.char then return end
  local me = ns.PlayerName()
  if ns.Fellowship.HasAllMarks(me) then Honor.Earn("pilgrimtrue") end
  local kept, all = {}, true
  for _, v in ipairs(ns.Vows.Of(me)) do if v.d.state == "kept" and not v.d.implicit then kept[v.d.vow] = true end end
  for _, v in ipairs(R.VOWS) do if not kept[v.key] then all = false end end
  if all then Honor.Earn("ninesworn") end
  local standing = ns.Grace.Standing(me)
  if standing == "penitent" then ns.char.wasPenitent = true
  elseif standing == "exemplary" and ns.char.wasPenitent then Honor.Earn("redeemed") end
  local risen, n = {}, 0
  for _, d in ns.Data.Each("grace") do
    if d.src == "sponsorrise" and ns.SameName(d.who, me) and d.note and not risen[d.note] then risen[d.note] = true; n = n + 1 end
  end
  if n >= 3 then Honor.Earn("godparent") end
end

----------------------------------------------------------------------
-- Titles for the Horde: worked out from what they have done to the Order, for the guild's eyes only.
----------------------------------------------------------------------
-- A foe who bows or salutes, and lets me live two minutes.
ns.On("FOE_SALUTES", function(foe)
  if not ns.char then return end
  ns.char.saluted = ns.char.saluted or {}
  local k, t = ns.NameKey(foe), ns.Now()
  if ns.char.saluted[k] and t - ns.char.saluted[k] < 86400 then return end
  ns.char.saluted[k] = t
  local function kept()
    for _, d in ns.Data.Each("falls") do
      if ns.SameName(d.who, ns.PlayerName()) and ns.SameName(d.foe, foe) and d.at >= t then return end
    end
    ns.Data.Put("regard", ns.NewId(), { who = ns.PlayerName(), foe = foe, kind = "bow", at = t })
    ns.Print(foe .. " saluted you and let you pass. The Order remembers courtesy.")
  end
  if C_Timer then C_Timer.After(120, kept) else kept() end
end)

-- { [foe key] = { name, titles = { text }, facts = {} } }
function Honor.Foes()
  return memo("foes", function()
    local foes = {}
    local function of(name)
      local k = ns.NameKey(name)
      if k == "" then return { n = {}, vict = {}, zones = {}, mk = {}, md = {} } end
      foes[k] = foes[k] or { name = ns.Name(name), n = {}, vict = {}, zones = {}, mk = {}, md = {}, titles = {} }
      return foes[k]
    end
    local function up(x, what, by) x.n[what] = (x.n[what] or 0) + (by or 1) end
    local thisMonth = ns.Tally.MonthsBack(1)
    for _, d in ns.Data.Each("falls") do
      local x, mo = of(d.foe), ns.Grace.MonthOfWeek(ns.Week(d.at))
      up(x, "slew")
      x.md[mo] = true
      if d.grail then up(x, "grail") end
      if d.feast then up(x, "uninvited") end
      if tostring(d.sub):lower():find("thandol", 1, true) then up(x, "bridge") end
      if d.rank and d.rank <= R.RANK_STEP.pilgrim then up(x, "pilgrims") end
      if d.rank and d.rank >= R.RANK_STEP.knight then up(x, "knights") end
      local v = ns.Name(d.who)
      x.vict[v] = (x.vict[v] or 0) + 1
      if thisMonth[mo] and type(d.zone) == "string" and d.zone ~= "" then x.zones[d.zone] = (x.zones[d.zone] or 0) + 1 end
    end
    for _, d in ns.Data.Each("desecrations") do if type(d.slayer) == "string" then up(of(d.slayer), "shrines") end end
    for _, e in ipairs(ns.War.OpenDebts()) do up(of(e.d.slayer), "unpaid") end
    for _, d in ns.Data.Each("regard") do up(of(d.foe), d.kind == "bow" and "honorable" or "spared") end
    for _, x in pairs(ns.Tally.Gather()) do
      for wk, w in pairs(x.weeks) do
        for name, n in pairs(w.f or {}) do local f = of(name); up(f, "met", n); f.mk[ns.Grace.MonthOfWeek(wk)] = true end
      end
    end
    for _, x in pairs(foes) do
      for mo in pairs(x.md) do if x.mk[mo] then up(x, "oldenemy") end end
    end
    -- hand out the titles: some to the one who did most, some to all who did enough
    for _, t in ipairs(R.FOE_TITLES) do
      local best = 0
      if t.top then for _, x in pairs(foes) do best = math.max(best, x.n[t.key] or 0) end end
      for _, x in pairs(foes) do
        local n = x.n[t.key] or 0
        if n >= t.min and (not t.top or n == best) then x.titles[#x.titles + 1] = t.text end
      end
    end
    local butcher = {}
    for _, x in pairs(foes) do for z, n in pairs(x.zones) do if n >= R.BUTCHER_MIN and n > (butcher[z] or 0) then butcher[z] = n end end end
    for _, x in pairs(foes) do
      local mine = {}
      for z, n in pairs(x.zones) do if butcher[z] == n then mine[#mine + 1] = "the Butcher of " .. z end end
      for v, n in pairs(x.vict) do if n >= R.SHADOW_MIN then mine[#mine + 1] = ns.Short(v) .. "'s Shadow" end end
      table.sort(mine)
      for _, s in ipairs(mine) do x.titles[#x.titles + 1] = s end
    end
    for k, d in ns.Data.Each("foetitles") do
      local x = of(d.foe)
      if x.titles then x.titles = (d.struck or type(d.text) ~= "string") and {} or { d.text } end
    end
    return foes
  end)
end

function Honor.FoeTitle(name)
  local x = Honor.Foes()[ns.NameKey(name)]
  return x and x.titles[1]
end

-- An officer names a foe themselves, strikes their titles (text = ""), or lets the shard decide again (nil).
function Honor.NameFoe(foe, text)
  if not ns.IAmOfficer() then return false, "Officers name the Order's enemies." end
  foe = ns.Name(ns.Clean(foe or "", 60))
  if foe == "" then return false, "Name the foe." end
  if ns.IsGuildmate(foe) then return false, "That is one of ours." end
  local k = ns.NameKey(foe)
  if text == nil then return ns.Data.Delete("foetitles", k) end
  text = ns.Clean(text, 40)
  return ns.Data.Put("foetitles", k, { foe = foe, text = text ~= "" and text or nil, struck = text == "" or nil, by = ns.PlayerName(), at = ns.Now() })
end

ns.On("DATA_READY", function()
  if not C_Timer then return end
  -- wait for the first catch-up, so an old holder isn't robbed by a shard that hasn't heard of them
  C_Timer.After(150, function() ns.Try("Honor.Check", Honor.Check); ns.Try("Honor.CheckLaurels", Honor.CheckLaurels) end)
  C_Timer.NewTicker(300, function() ns.Try("Honor.Check", Honor.Check); ns.Try("Honor.CheckLaurels", Honor.CheckLaurels) end)
end)
