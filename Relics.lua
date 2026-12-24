-- Shieldshard: the Order's relics, each with a history of its own. An officer makes one, or a member leaves one
-- to the Order; whoever bears it adds to its story by what they do. The Grail is apart from these: relics are
-- never lost to the Horde. A bearer who falls leaves a scar on theirs.
--   relics    { name, tale, by, at, bearer, from, since, offered }
--   relichist { relic, who, kind, text, at }   never let go
local ADDON, ns = ...
local R = ns.Rules

local Relics = {}
ns.Relics = Relics

local function me() return ns.PlayerName() end

-- Put away for now: the Grail is the only relic the Order keeps. What was written is kept, unseen.
R.RELICS = false
function Relics.All(offered)
  local out = {}
  if not R.RELICS then return out end
  for key, d in ns.Data.Each("relics") do
    if (d.offered == true) == (offered == true) then out[#out + 1] = { key = key, d = d } end
  end
  table.sort(out, function(a, b) return a.d.name < b.d.name end)
  return out
end

function Relics.Borne(name)
  local out = {}
  for _, r in ipairs(Relics.All()) do if r.d.bearer and ns.NameKey(r.d.bearer) == ns.NameKey(name) then out[#out + 1] = r end end
  return out
end

-- Its story, the first page first.
function Relics.History(key)
  local out = {}
  for id, d in ns.Data.Each("relichist") do if d.relic == key then out[#out + 1] = { id = id, d = d } end end
  table.sort(out, function(a, b) if a.d.at ~= b.d.at then return a.d.at < b.d.at end
    if a.d.seq ~= b.d.seq then return (a.d.seq or 0) < (b.d.seq or 0) end return a.id < b.id end)
  return out
end

local function tell(key, kind, text)
  return ns.Data.Put("relichist", ns.NewId(), { relic = key, who = me(), kind = kind, text = ns.Clean(text, 200), at = ns.Now(), seq = ns.Stamp() })
end

local function change(key, changes)
  local d = ns.Data.Get("relics", key)
  local c = {}
  for k, v in pairs(d) do c[k] = v end
  for k, v in pairs(changes) do if v == false then c[k] = nil else c[k] = v end end
  c.at = ns.Now()
  return ns.Data.Put("relics", key, c)
end

local function checkName(name)
  name = ns.Clean(name or "", 50)
  if name == "" then return nil, "Name the relic." end
  for _, r in ipairs(Relics.All()) do if r.d.name:lower() == name:lower() then return nil, "There is already a relic called " .. name .. "." end end
  return name
end

function Relics.Make(name, tale)
  if not ns.IAmOfficer() then return false, "Officers enter relics in the Order's keeping." end
  local why
  name, why = checkName(name)
  if not name then return false, why end
  local key = ns.NewId()
  tale = ns.Clean(tale or "", 200)
  if not ns.Data.Put("relics", key, { name = name, tale = tale, by = me(), made = ns.Now(), at = ns.Now() }) then return false, "The shard would not write it." end
  tell(key, "made", "Entered in the Order's keeping by " .. me() .. (tale ~= "" and (". " .. tale) or "."))
  ns.Data.Chronicle("relic", name .. " is entered among the relics of the Order.")
  return true, key
end

-- A member leaves something of theirs to the Order. An officer takes it in.
function Relics.Leave(name, tale)
  local why
  name, why = checkName(name)
  if not name then return false, why end
  return ns.Data.Put("relics", ns.NewId(), { name = name, tale = ns.Clean(tale or "", 200), by = me(), offered = true, at = ns.Now(), made = ns.Now() })
end
function Relics.Accept(key, yes)
  local d = ns.Data.Get("relics", key)
  if not d or not d.offered then return false, "No such gift." end
  if not ns.IAmOfficer() then return false, "Officers take in what is left to the Order." end
  if not yes then return ns.Data.Delete("relics", key) end
  if not change(key, { offered = false }) then return false, "The shard would not write it." end
  tell(key, "made", "Left to the Order by " .. ns.Name(d.by) .. (d.tale ~= "" and (". " .. d.tale) or "."))
  ns.Data.Chronicle("relic", ns.Name(d.by) .. " left " .. d.name .. " to the Order.")
  return true
end

-- An officer gives a relic to a bearer, or lays it up (nil). A bearer may hand theirs on, with a word for the next.
function Relics.Give(key, to, words)
  local d = ns.Data.Get("relics", key)
  if not d or d.offered then return false, "No such relic." end
  local mine = d.bearer and ns.NameKey(d.bearer) == ns.NameKey(me())
  if not mine and not ns.IAmOfficer() then return false, "Only its bearer or an officer can pass it on." end
  if to then
    to = ns.Name(to)
    if not ns.IsGuildmate(to) then return false, "They aren't on the roster." end
    if d.bearer and ns.NameKey(d.bearer) == ns.NameKey(to) then return false, to .. " already bears it." end
    if ns.Vows.IsPenitent(to) then return false, to .. " is under penance." end
  elseif not d.bearer then return false, "It is already in keeping." end
  Relics.Flush()
  local was = d.bearer
  if not change(key, { bearer = to or false, from = me(), since = ns.Now() }) then return false, "The shard would not write it." end
  words = ns.Clean(words or "", 120)
  local said = words ~= "" and (" \"" .. words .. "\"") or ""
  if mine and to then tell(key, "passed", me() .. " passed it to " .. to .. "." .. said)
  elseif to then tell(key, "borne", (was and (ns.Name(was) .. " gave it up. ") or "") .. to .. " took it up, from the hand of " .. me() .. "." .. said)
  else tell(key, "laid", "Laid up in keeping" .. (was and (" after " .. ns.Name(was) .. " bore it") or "") .. "." .. said) end
  ns.Data.Chronicle("relic", to and (to .. " now bears " .. d.name .. ".") or (d.name .. " is laid up in keeping."))
  return true
end

function Relics.Unmake(key)
  if not ns.IAmOfficer() then return false end
  return ns.Data.Delete("relics", key)
end

----------------------------------------------------------------------
-- The story writes itself: what I do while I bear one
----------------------------------------------------------------------
local function each(kind, text)
  if not ns.Data.Ready() then return end
  for _, r in ipairs(Relics.Borne(me())) do tell(r.key, kind, text) end
end

ns.On("DEBT_SETTLED", function(_, d, foe) each("deed", me() .. " slew " .. foe .. " with it, and paid the Blood Debt of " .. ns.Name(d.victim) .. ".") end)
ns.On("DEED", function(src, ref, note)
  if src == "anathema" then each("deed", me() .. " struck down the Anathema " .. tostring(note) .. ".")
  elseif src == "worthy" then each("deed", me() .. " defeated the Worthy Foe " .. tostring(note) .. ".")
  elseif src == "relic" then each("deed", me() .. " brought the Grail home.")
  elseif src == "declared" then each("deed", me() .. " kept a declaration: " .. tostring(note) .. " fell.")
  elseif src == "restored" then each("deed", me() .. " helped cleanse " .. (R.SHRINE[ref] and R.SHRINE[ref].name or "a shrine") .. ".") end
end)
ns.On("SLAIN", function(foe, o)
  each("scar", "Scarred at " .. tostring(o.zone or "?") .. ", where " .. foe .. " slew " .. me() .. ".")
  if o.grail then each("loss", "It was there when the Grail was lost.") end
end)
-- kills are counted, not told one by one: a line when it passes on, or each week
local function victory()
  if not ns.char then return end
  local list = Relics.Borne(me())
  if #list == 0 then return end
  ns.char.relicKills = ns.char.relicKills or {}
  for _, r in ipairs(list) do
    local c = ns.char.relicKills[r.key] or { n = 0, wk = ns.Week() }
    c.n = c.n + 1
    ns.char.relicKills[r.key] = c
  end
end
ns.On("HONORABLE_KILL", function(foe) if ns.War.InWorld() and ns.War.Fought(foe) then victory() end end)
ns.On("UNNAMED_KILL", victory)
function Relics.Flush(onlyOld)
  if not ns.char or not ns.char.relicKills or not ns.Data.Ready() then return end
  for key, c in pairs(ns.char.relicKills) do
    if ns.Data.Get("relics", key) and c.n > 0 and (not onlyOld or c.wk ~= ns.Week()) then
      tell(key, "deed", me() .. " bore it through " .. c.n .. (c.n == 1 and " victory" or " victories") .. " in the field.")
      ns.char.relicKills[key] = nil
    elseif not ns.Data.Get("relics", key) then ns.char.relicKills[key] = nil end
  end
end
ns.On("DATA_READY", function()
  if C_Timer then C_Timer.NewTicker(600, function() ns.Try("Relics.Flush", Relics.Flush, true) end) end
end)
ns.On("ROW_ARRIVED", function(coll, key)
  if coll ~= "relics" then return end
  local d = ns.Data.Get("relics", key)
  if not d or ns.Now() - (d.at or 0) > 300 then return end
  if d.offered then
    if ns.IAmOfficer() then ns.Print(ns.Name(d.by) .. " offers a relic to the Order: " .. d.name .. " (The Order, Relics).") end
  elseif d.bearer and ns.NameKey(d.bearer) == ns.NameKey(me()) and ns.Now() - (d.since or 0) < 300 then
    ns.Announce("You bear " .. d.name .. ". Add to its story.", 1, 0.9, 0.55, "holy")
  end
end)
