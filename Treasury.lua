-- Shieldshard: what Grace buys. Offerings are honor, scenes and a say in things, never power; absolution is
-- never for sale, and no one hands Grace to another. Grace.Spend keeps everyone above what their rank asks.
--   intentions { who, shrine, text, at }      hunts { who, foe, at, till }
--   verses { who, shrine, text, at }          questions { who, text, at, asked }
local ADDON, ns = ...
local R = ns.Rules

local T = {}
ns.Treasury = T

local function me() return ns.PlayerName() end

function T.Intend(key, text)
  local st = ns.Shrines.State(key)
  if not st.def or not st.active then return false, "That shrine rests this season." end
  text = ns.Clean(text or "", 100)
  if text == "" then return false, "Say what the light is for: \"Lit for Gadrick, who held the bridge.\"" end
  local ok, why = ns.Grace.Spend("intention", key, st.def.name)
  if not ok then return false, why end
  ns.Data.Put("intentions", key .. "#" .. ns.NameKey(me()), { who = me(), shrine = key, text = text, at = ns.Now() })
  ns.Data.Chronicle("offering", me() .. " set an intention at " .. st.def.name .. ": \"" .. text .. "\"")
  return true
end

-- Those under penance I could vouch for: { { key = vow key, who } }
function T.Penitents()
  local out = {}
  for key, d in ns.Data.Each("vows") do
    local v = { key = key, d = d, ruling = ns.Data.Get("rulings", key) }
    if ns.Vows.Darkens(v) and not ns.SameName(d.owner, me()) then out[#out + 1] = { key = key, who = ns.Name(d.owner), vow = d.vow } end
  end
  table.sort(out, function(a, b) return a.who < b.who end)
  return out
end
function T.Vouch(vowKey)
  local d = ns.Data.Get("vows", vowKey)
  if not d or not ns.Vows.Darkens({ d = d, ruling = ns.Data.Get("rulings", vowKey) }) then return false, "They are not under penance." end
  if ns.SameName(d.owner, me()) then return false, "No one vouches for themselves." end
  if ns.Grace.Settled("surety", vowKey, me()) then return false, "You already stand surety for them." end
  local ok, why = ns.Grace.Spend("surety", vowKey, "for " .. ns.Name(d.owner))
  if ok then ns.Data.Chronicle("offering", me() .. " stands surety for " .. ns.Name(d.owner) .. ".") end
  return ok, why
end

function T.Hunts()
  local out, t = {}, ns.Now()
  for key, d in ns.Data.Each("hunts") do if t < d.till and not d.ended then out[#out + 1] = { key = key, d = d } end end
  table.sort(out, function(a, b) return a.d.at > b.d.at end)
  return out
end
function T.HuntFor(name)
  for _, h in ipairs(T.Hunts()) do if ns.SameName(h.d.foe, name) then return h.d, h.key end end
end
function T.CallHunt(foe)
  foe = ns.Name(ns.Clean(foe or "", 60))
  if foe == "" then return false, "Name the foe." end
  if ns.IsGuildmate(foe) then return false, "That is one of ours." end
  local f = ns.War.Foe(foe)
  if f and f.hostile == false then return false, foe .. " is of the Alliance." end
  if T.HuntFor(foe) then return false, "The Hunt is already called on " .. foe .. "." end
  local ok, why = ns.Grace.Spend("hunt", ns.NameKey(foe), foe)
  if not ok then return false, why end
  local t = ns.Now()
  ns.Data.Put("hunts", ns.NewId(), { who = me(), foe = foe, at = t, till = t + R.HUNT_HOURS * 3600 })
  ns.Announce("You call the Hunt on " .. foe .. ". It runs for a day.", 1, 0.35, 0.2, "horn")
  ns.Data.Chronicle("hunt", me() .. " called the Hunt on " .. foe .. ".")
  return true
end
local function quarry(foe, honorable, mine)
  if not (mine or (honorable and ns.War.Fought(foe))) then return end
  local d = T.HuntFor(foe)
  if not d then return end
  ns.char.hunted = ns.char.hunted or {}
  local k = ns.NameKey(foe) .. d.at
  if ns.char.hunted[k] then return end
  ns.char.hunted[k] = true
  ns.Announce("The quarry falls: " .. foe .. ".", 1, 0.85, 0.45, "horn")
  ns.Data.Chronicle("hunt", me() .. " brought down " .. foe .. " in the Hunt that " .. ns.Name(d.who) .. " called.")
end
ns.On("KILL", quarry)
ns.On("KILL_CLAIMED", function(foe) quarry(foe, true, true) end)

-- Feasts still to be credited, that no one has endowed.
function T.Feasts()
  local out = {}
  for _, c in ipairs(ns.Herald.Calls(7)) do
    if c.d.kind == "feast" and not c.d.credited and not c.d.cleared and not ns.Grace.Settled("endowed", c.key) then out[#out + 1] = c end
  end
  return out
end
function T.Endow(callKey)
  local d = ns.Data.Get("calls", callKey)
  if not d or d.kind ~= "feast" or d.credited or d.cleared then return false, "Choose a feast that hasn't been held yet." end
  if ns.Grace.Settled("endowed", callKey) then return false, "That feast already has its host." end
  local ok, why = ns.Grace.Spend("endowed", callKey, d.text)
  if ok then ns.Data.Chronicle("offering", me() .. " endows the feast (" .. (d.text or "") .. ") and is its host. Everyone who comes earns the more for it.") end
  return ok, why
end

-- Pledged on an open debt: { total (what would be paid), by = { [name] = n } }
function T.Bounty(debtKey, but)
  local by, total = {}, 0
  for _, d in ns.Data.Each("grace") do
    if d.src == "pledged" and d.ref == debtKey and type(d.pts) == "number" and not (but and ns.SameName(d.who, but)) then
      local w = ns.Name(d.who)
      by[w] = math.min(R.SOURCES.pledged.most, (by[w] or 0) - d.pts)
    end
  end
  for _, n in pairs(by) do total = total + n end
  return math.min(total, R.BOUNTY_MAX), by
end
function T.Pledge(debtKey, n)
  n = tonumber(n)
  local d = ns.Data.Get("debts", debtKey)
  if not d or ns.War.DebtEnd(debtKey, d) then return false, "That debt has ended." end
  if not d.declared then return false, "That debt was written before debts were declared, and will lapse." end
  local most = R.SOURCES.pledged.most
  local _, by = T.Bounty(debtKey)
  local given = by[ns.Name(me())] or 0
  if not n or n ~= math.floor(n) or n < 1 or n + given > most then
    return false, "Up to " .. most .. " Grace from each member" .. (given > 0 and (" (you have pledged " .. given .. ")") or "") .. "."
  end
  local ok, why = ns.Grace.Spend("pledged", debtKey, "on " .. d.slayer, n)
  if ok then ns.Data.Chronicle("offering", me() .. " put " .. n .. " Grace on the head of " .. d.slayer .. ".") end
  return ok, why
end
ns.On("DEBT_SETTLED", function(key, d, foe)
  -- a hunter doesn't collect their own pledge
  local n = T.Bounty(key, me())
  if n > 0 and ns.Grace.Earn("bounty", key, foe, n) then
    ns.Announce("You collect the bounty on " .. foe .. ": " .. n .. " Grace.", 1, 0.88, 0.5, "chime")
  end
end)

----------------------------------------------------------------------
-- The common chest: gold, tithed to the Almoner toward a goal.
--   coffers { name, need (gold), by, at, closed }
--   pledges ["coffer#member"] = { coffer, who, n (gold promised), paid (copper received), at }
-- The Almoner or the High Clerist sets the goal. A member pledges, then mails the gold; their shard sees it sent and
-- marks it paid. Gold given by hand is marked by the Almoner. A pledge unpaid is held against no one.
-- (Before 0.28.1 the chest took Grace, in `goals` and `gifts`. Those rows are kept, unseen.)
----------------------------------------------------------------------
R.COFFER_MOST = 100000
function T.KeepsChest(name) return ns.IsHighClerist(name) or ns.Data.HoldsOffice(name, "almoner") end
-- Who receives tithes: the Almoner, or the High Clerist while there is none.
function T.Almoner()
  local a = ns.Data.OfficeHolder("almoner")
  if a then return ns.Name(a) end
  for _, n in ipairs(ns.rosterList) do if ns.IsHighClerist(n) then return n end end
end

local function whole(v, lo, hi) return type(v) == "number" and v == math.floor(v) and v >= lo and v <= hi end
function T.ValidCoffer(b, d) return T.KeepsChest(b) and d.name ~= "" and #d.name <= 80 and whole(d.need, 1, R.COFFER_MOST) end
function T.ValidPledge(b, d, key)
  return key == d.coffer .. "#" .. ns.NameKey(d.who) and (ns.NameKey(b) == ns.NameKey(d.who) or T.KeepsChest(b))
    and whole(d.n, 0, R.COFFER_MOST) and whole(d.paid, 0, R.COFFER_MOST * 10000)
end

-- The goal that stands now: { key, d, got (copper), promised (gold), by = { pledges, most given first }, mine }
function T.Coffer()
  local key, d
  for k, x in ns.Data.Each("coffers") do if not x.closed and (not d or x.at > d.at) then key, d = k, x end end
  if not d then return nil end
  local c = { key = key, d = d, got = 0, promised = 0, by = {} }
  for _, p in ns.Data.Each("pledges") do
    if p.coffer == key then
      c.got = c.got + p.paid
      c.promised = c.promised + math.max(p.n, math.floor(p.paid / 10000))
      c.by[#c.by + 1] = p
      if ns.SameName(p.who, me()) then c.mine = p end
    end
  end
  table.sort(c.by, function(a, b) if a.paid ~= b.paid then return a.paid > b.paid end if a.n ~= b.n then return a.n > b.n end return a.who < b.who end)
  c.full = c.got >= d.need * 10000
  return c
end

function T.SetCoffer(name, need)
  if not T.KeepsChest(me()) then return false, "The Almoner or the High Clerist sets the goal." end
  if T.Coffer() then return false, "Close the goal that stands first." end
  name, need = ns.Clean(name or "", 80), tonumber(need)
  if name == "" then return false, "Say what the gold is for." end
  if not need or not whole(need, 1, R.COFFER_MOST) then return false, "How much gold? A whole number, " .. R.COFFER_MOST .. " at most." end
  local ok = ns.Data.Put("coffers", ns.NewId(), { name = name, need = need, by = me(), at = ns.Now() })
  if ok then ns.Data.Chronicle("chest", "The common chest is opened toward " .. name .. ": " .. need .. " gold.") end
  return ok
end
function T.CloseCoffer()
  local c = T.Coffer()
  if not c or not T.KeepsChest(me()) then return false, "The Almoner or the High Clerist closes it." end
  local d = {}
  for k, v in pairs(c.d) do d[k] = v end
  d.closed = ns.Now()
  return ns.Data.Put("coffers", c.key, d)
end

local function write(c, who, changes)
  local key = c.key .. "#" .. ns.NameKey(who)
  local have = ns.Data.Get("pledges", key) or { n = 0, paid = 0 }
  return ns.Data.Put("pledges", key, { coffer = c.key, who = ns.Name(who), n = changes.n or have.n, paid = have.paid + (changes.paid or 0), at = ns.Now() })
end
function T.PledgeTithe(n)
  local c = T.Coffer()
  n = tonumber(n)
  if not c then return false, "No goal is set." end
  if not n or not whole(n, 0, R.COFFER_MOST) then return false, "How much gold? A whole number." end
  return write(c, me(), { n = n })
end
-- Gold has reached the Almoner: mine by mail, or another's marked by their hand.
function T.PayTithe(copper, who)
  local c = T.Coffer()
  copper = math.floor(tonumber(copper) or 0)
  if not c or copper <= 0 then return false end
  who = who or me()
  if not ns.SameName(who, me()) and not T.KeepsChest(me()) then return false end
  if not write(c, who, { paid = copper }) then return false end
  if not c.full and c.got + copper >= c.d.need * 10000 then
    ns.Announce("The common chest is full: " .. c.d.name .. "!", 1, 0.9, 0.55, "holy")
    ns.Data.Chronicle("chest", "The common chest is full: " .. c.d.need .. " gold toward " .. c.d.name .. ".")
  end
  return true
end

----------------------------------------------------------------------
-- What Grace unlocks: a verse for a shrine, a question for the moot
----------------------------------------------------------------------
function T.OfferVerse(key, text)
  local ok, why = ns.Grace.Unlocked(me(), "verse")
  if not ok then return false, why end
  text = ns.Trim(text or "")
  if text == "" then return false, "Write the verse." end
  if #text > 190 then return false, "That is " .. #text .. " letters. Keep it under 190, so it fits one /say." end
  return ns.Data.Put("verses", ns.NewId(), { who = me(), shrine = key, text = ns.Clean(text), at = ns.Now() })
end
function T.Verses()
  local out = {}
  for key, d in ns.Data.Each("verses") do if R.SHRINE[d.shrine] then out[#out + 1] = { key = key, d = d } end end
  table.sort(out, function(a, b) return a.d.at < b.d.at end)
  return out
end
-- The High Clerist sets it in the rite in place of verse 1, 2 or 3, or (nil) turns it away.
function T.JudgeVerse(id, place)
  local d = ns.Data.Get("verses", id)
  if not d or not ns.IsHighClerist(me()) then return false end
  if place then
    local v = {}
    for i, l in ipairs(ns.Rites.VersesOf(d.shrine)) do v[i] = l end
    v[place] = d.text
    local ok, why = ns.Shrines.SetVerses(d.shrine, table.concat(v, "\n"))
    if not ok then return false, why end
    ns.Data.Chronicle("verse", "A verse by " .. ns.Name(d.who) .. " is spoken now at " .. R.SHRINE[d.shrine].name .. ".")
  end
  return ns.Data.Delete("verses", id)
end

function T.Ask(text)
  local ok, why = ns.Grace.Unlocked(me(), "question")
  if not ok then return false, why end
  text = ns.Clean(text or "", 180)
  if text == "" then return false, "Write the question." end
  return ns.Data.Put("questions", ns.NewId(), { who = me(), text = text, at = ns.Now() })
end
function T.Questions()
  local out = {}
  for key, d in ns.Data.Each("questions") do if not d.asked then out[#out + 1] = { key = key, d = d } end end
  table.sort(out, function(a, b) return a.d.at < b.d.at end)
  return out
end
function T.QuestionAsked(key) if ns.IAmOfficer() then return ns.Data.Delete("questions", key) end end

ns.On("ROW_ARRIVED", function(coll, key)
  if coll ~= "hunts" then return end
  local d = ns.Data.Get("hunts", key)
  if d and ns.Now() - d.at < 300 then
    ns.Announce(ns.Name(d.who) .. " calls the HUNT on " .. d.foe .. "!", 1, 0.35, 0.2, "horn")
  end
end)
