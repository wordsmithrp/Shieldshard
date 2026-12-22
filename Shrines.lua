-- Shieldshard: the wayshrines of Mara's road (Rule, Section VII).
--   * An officer places each shrine by standing on the spot; the High Clerist chooses which are
--     active this season.
--   * A member keeps a vigil by staying at an active shrine for R.VIGIL_MINUTES. Any member not under
--     penance lights the shrine with it; its light fades over R.LIGHT_DAYS.
--   * A kept vigil lights nothing on its own: the member must then speak the Oath at the shrine,
--     line by line, within R.OATH_MINUTES. Only at "May it be so" does the shrine light (or reconsecrate).
--   * A member slain by the Horde at a shrine desecrates it. It stays dark until reconsecrated: by a
--     vigil there, or an officer's rite. Either way it is an offering of R.CONSECRATE_GRACE Grace.
--     (A reconsecration is a light marked `reconsecrated`; older shards wait for an officer's rite.)
local ADDON, ns = ...

local Shrines = {}
ns.Shrines = Shrines

local R = ns.Rules

----------------------------------------------------------------------
-- Where am I?
----------------------------------------------------------------------
-- { inst, x, y } in world yards where the game gives them, plus { map, mx, my } map coordinates.
function Shrines.Pos()
  local pos = {}
  if UnitPosition then
    local ok, y, x, _, inst = pcall(UnitPosition, "player")
    if ok and type(x) == "number" and type(y) == "number" and not ns.IsSecret(x) and not ns.IsSecret(y) then
      pos.inst, pos.x, pos.y = inst, x, y
    end
  end
  if C_Map and C_Map.GetBestMapForUnit then
    local okM, map = pcall(C_Map.GetBestMapForUnit, "player")
    if okM and type(map) == "number" then
      local okP, v = pcall(C_Map.GetPlayerMapPosition, map, "player")
      if okP and v then
        local mx, my = v.x, v.y
        if v.GetXY then mx, my = v:GetXY() end
        if type(mx) == "number" and not ns.IsSecret(mx) then pos.map, pos.mx, pos.my = map, mx, my end
      end
    end
  end
  if not pos.x and not pos.mx then return nil end
  return pos
end

-- Yards between two positions, or nil if they can't be compared.
function Shrines.Distance(a, b)
  if not a or not b then return nil end
  if a.x and b.x and a.inst == b.inst then
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
  end
  if a.mx and b.mx and a.map == b.map then
    local w, h
    if C_Map and C_Map.GetMapWorldSize then
      local ok, ww, hh = pcall(C_Map.GetMapWorldSize, a.map)
      if ok and type(ww) == "number" and ww > 0 then w, h = ww, hh end
    end
    if w then return math.sqrt(((a.mx - b.mx) * w) ^ 2 + ((a.my - b.my) * h) ^ 2) end
    -- no map size: about 1000 yards across a zone map is close enough for "here or not"
    return math.sqrt((a.mx - b.mx) ^ 2 + (a.my - b.my) ^ 2) * 1000
  end
  return nil
end

----------------------------------------------------------------------
-- Reading
----------------------------------------------------------------------
-- { def, placed, active, pos, lit, litBy, litAt, fades, desecrated, desecratedBy, desecratedAt }
function Shrines.State(key)
  local def = R.SHRINE[key]
  local d = ns.Data.Get("shrines", key)
  local st = { def = def, key = key, placed = d ~= nil and d.pos ~= nil, active = d ~= nil and d.active == true, pos = d and d.pos }
  local t = ns.Now()
  for _, ld in ns.Data.Each("lights") do
    if ld.shrine == key and t - (ld.at or 0) < R.LIGHT_DAYS * 86400 and (not st.litAt or ld.at > st.litAt) then
      st.lit, st.litBy, st.litAt = true, ld.who, ld.at
    end
  end
  if st.litAt then st.fades = st.litAt + R.LIGHT_DAYS * 86400 end
  local cleansedAt = 0
  for _, ld in ns.Data.Each("lights") do
    if ld.shrine == key and ld.reconsecrated and (ld.at or 0) > cleansedAt then cleansedAt = ld.at end
  end
  for _, dd in ns.Data.Each("desecrations") do
    if dd.shrine == key and (dd.at or 0) > cleansedAt and (not st.desecratedAt or dd.at > st.desecratedAt) then
      st.desecrated, st.desecratedBy, st.desecratedAt, st.desecratedVictim = true, dd.slayer, dd.at, dd.victim
    end
  end
  if st.desecrated then st.lit = false end
  -- the Relic lost: every shrine went dark with it, and none lights until it's home
  local lossStart = ns.War and ns.War.LastLossStart and ns.War.LastLossStart()
  if st.lit and lossStart and st.litAt <= lossStart then st.lit, st.darkened = false, true end
  if ns.War and ns.War.RelicLost and ns.War.RelicLost() then st.lit, st.darkened = false, true end
  return st
end

-- Every shrine of the Order: the Rule's (unless the High Clerist removed one), then those made in game.
function Shrines.Keys()
  local keys = {}
  for _, def in ipairs(R.SHRINES) do
    local d = ns.Data.Get("shrines", def.key)
    if not (d and d.removed) then keys[#keys + 1] = def.key end
  end
  local custom = {}
  for key, d in ns.Data.Each("shrines") do
    if d.custom and not d.removed and type(d.name) == "string" then custom[#custom + 1] = { key = key, name = d.name } end
  end
  table.sort(custom, function(a, b) return a.name < b.name end)
  for _, c in ipairs(custom) do keys[#keys + 1] = c.key end
  return keys
end

function Shrines.All()
  local out = {}
  for _, key in ipairs(Shrines.Keys()) do out[#out + 1] = Shrines.State(key) end
  return out
end

-- The placed shrine I'm standing at, or nil.
function Shrines.Here(pos)
  pos = pos or Shrines.Pos()
  if not pos then return nil end
  local best, bestD
  for _, key in ipairs(Shrines.Keys()) do
    local d = ns.Data.Get("shrines", key)
    if d and d.pos then
      local dist = Shrines.Distance(pos, d.pos)
      if dist and dist <= R.SHRINE_RADIUS and (not bestD or dist < bestD) then best, bestD = key, dist end
    end
  end
  return best, bestD
end

----------------------------------------------------------------------
-- Officers
----------------------------------------------------------------------
function Shrines.PlaceHere(key)
  if not ns.IAmOfficer() then return false, "Only officers place shrines." end
  local pos = Shrines.Pos()
  if not pos then return false, "The game won't give your position here." end
  local old = ns.Data.Get("shrines", key)
  local row = {}
  for k, v in pairs(old or {}) do row[k] = v end
  row.pos, row.active, row.by, row.at, row.removed = pos, old and old.active or false, ns.PlayerName(), ns.Now(), nil
  local ok = ns.Data.Put("shrines", key, row)
  if ok then ns.Print(R.SHRINE[key].name .. " is placed where you stand.") end
  return ok
end

-- The High Clerist makes a new shrine where they stand (active at once), or removes one.
function Shrines.Create(name, place)
  if not ns.IsHighClerist(ns.PlayerName()) then return false, "Only the High Clerist makes shrines." end
  name = ns.Clean(name or "", 50)
  if name == "" then return false, "Name the shrine." end
  -- one of the Rule's shrines taken down earlier comes back by its own name, placed here
  for _, def in ipairs(Shrines.Removed()) do
    if def.name:lower() == name:lower() then
      local ok = Shrines.PlaceHere(def.key)
      if ok then
        Shrines.SetActive(def.key, true)
        ns.Data.Chronicle("shrine", def.name .. " was raised again by the High Clerist.")
      end
      return ok
    end
  end
  for _, k in ipairs(Shrines.Keys()) do
    if R.SHRINE[k] and R.SHRINE[k].name:lower() == name:lower() then return false, "There is already a shrine called " .. name .. "." end
  end
  local pos = Shrines.Pos()
  if not pos then return false, "The game won't give your position here." end
  local key = "c" .. ns.NewId()
  local ok = ns.Data.Put("shrines", key, { custom = true, name = name, place = ns.Clean(place or "", 60), pos = pos, active = true,
    by = ns.PlayerName(), at = ns.Now() })
  if ok then
    ns.Announce(name .. " is hallowed where you stand.", 1, 0.9, 0.55, "holy")
    ns.Data.Chronicle("shrine", ns.PlayerName() .. " hallowed a new wayshrine: " .. name .. (place and place ~= "" and (", " .. place) or "") .. ".")
  end
  return ok
end

function Shrines.Remove(key)
  if not ns.IsHighClerist(ns.PlayerName()) then return false, "Only the High Clerist removes shrines." end
  local def = R.SHRINE[key]
  if not def then return false, "No such shrine." end
  local d = ns.Data.Get("shrines", key)
  local ok
  if d and d.custom then
    ok = ns.Data.Delete("shrines", key)
  else
    -- one of the Rule's shrines: marked removed (placing it again brings it back)
    local row = {}
    for k, v in pairs(d or {}) do row[k] = v end
    row.removed, row.active, row.by, row.at = true, false, ns.PlayerName(), ns.Now()
    ok = ns.Data.Put("shrines", key, row)
  end
  if ok then ns.Data.Chronicle("shrine", def.name .. " was taken down by the High Clerist.") end
  return ok
end

-- The Rule's shrines the High Clerist has removed (to bring back by placing them again).
function Shrines.Removed()
  local out = {}
  for _, def in ipairs(R.SHRINES) do
    local d = ns.Data.Get("shrines", def.key)
    if d and d.removed then out[#out + 1] = def end
  end
  return out
end

function Shrines.SetActive(key, on)
  if not ns.IsHighClerist(ns.PlayerName()) then return false, "The High Clerist chooses the season's shrines." end
  local d = ns.Data.Get("shrines", key)
  if not d then return false, "Place the shrine first." end
  local c = {}
  for k, v in pairs(d) do c[k] = v end
  c.active = on and true or false
  return ns.Data.Put("shrines", key, c)
end

-- Can I make the offering that reconsecrates a shrine? true, or false and why not.
function Shrines.CanConsecrate()
  local me = ns.PlayerName()
  if ns.Vows.IsPenitent(me) then return false, "A Penitent can't make the offering. Seek absolution first." end
  local g = ns.Grace.Compute(me)
  if g.total < R.CONSECRATE_GRACE then
    return false, "Reconsecrating is an offering of " .. R.CONSECRATE_GRACE .. " Grace; you have " .. g.total .. "."
  end
  if g.floor and g.total - R.CONSECRATE_GRACE < g.floor then
    return false, "The offering is " .. R.CONSECRATE_GRACE .. " Grace, and would take you below your floor of " .. g.floor .. "."
  end
  return true
end

local function offer(key)
  ns.Data.Put("grace", ns.NewId(), { who = ns.PlayerName(), src = "consecrate", at = ns.Now(), ref = key, note = R.SHRINE[key].name })
  ns.Data.Put("lights", ns.NewId(), { shrine = key, who = ns.PlayerName(), at = ns.Now(), reconsecrated = true })
end

function Shrines.Reconsecrate(key)
  if not ns.IAmOfficer() then return false end
  if not Shrines.State(key).desecrated then return false end
  local can, why = Shrines.CanConsecrate()
  if not can then ns.Print(why); return false end
  offer(key)
  ns.Announce(R.SHRINE[key].name .. " is reconsecrated, and lit.", 1, 0.9, 0.55, "holy")
  local keys = {}
  for k, dd in ns.Data.Each("desecrations") do if dd.shrine == key then keys[#keys + 1] = k end end
  for _, k in ipairs(keys) do ns.Data.Delete("desecrations", k) end
  if #keys > 0 then ns.Data.Chronicle("shrine", R.SHRINE[key].name .. " was reconsecrated by " .. ns.PlayerName() .. ".") end
  return #keys > 0
end

----------------------------------------------------------------------
-- Vigils
----------------------------------------------------------------------
Shrines.vigil = nil -- { key, started, warned }

function Shrines.StartVigil()
  if Shrines.vigil then return false, "You already keep a vigil." end
  local key = Shrines.Here()
  if key and Shrines.OathPending(key) then
    ns.Prayer.Open(R.SHRINE[key].name, "Your vigil is kept. Speak the Oath here to 'May it be so', and the shrine is lit.")
    return true
  end
  if not key then return false, "You must stand at a placed wayshrine (within " .. R.SHRINE_RADIUS .. " yards)." end
  local st = Shrines.State(key)
  if not st.active then return false, st.def.name .. " is not among this season's shrines." end
  local me = ns.PlayerName()
  local consecrate = false
  if st.desecrated then
    local can, why = Shrines.CanConsecrate()
    if not can then return false, st.def.name .. " is desecrated. " .. why end
    consecrate = true
  end
  local minutes = R.VIGIL_MINUTES
  local rel = ns.War and ns.War.Relic and ns.War.Relic()
  local bearer = rel and rel.state == "borne" and ns.SameName(rel.bearer or "", me)
  if bearer and not consecrate then minutes = R.VIGIL_MINUTES * R.RELIC_VIGIL_FACTOR end
  Shrines.vigil = { key = key, started = ns.Now(), marks = 0, consecrate = consecrate, minutes = minutes }
  local what
  if consecrate then
    what = " Your vigil will reconsecrate it, an offering of " .. R.CONSECRATE_GRACE .. " Grace when it is kept."
  elseif ns.War and ns.War.RelicLost and ns.War.RelicLost() then
    what = " |cffd09050The Grail is in Horde hands: your vigil earns Grace, but no shrine lights until it's home.|r"
  elseif ns.Vows.IsPenitent(me) then
    what = " |cffd09050You are under penance: your vigil earns Grace, but it won't light the shrine.|r"
  else
    what = " Your vigil will light it." .. (bearer and " You bear the Grail: the vigil is half as long." or "")
  end
  ns.Announce("You kneel at " .. st.def.name .. ". Keep vigil for " .. math.ceil(minutes) .. " minutes; do not leave the shrine.", 0.95, 0.85, 0.5, "chime")
  ns.Print(st.def.name .. ":" .. what)
  return true
end

function Shrines.StopVigil(reason)
  local v = Shrines.vigil
  if not v then return end
  Shrines.vigil = nil
  ns.Announce("Your vigil at " .. R.SHRINE[v.key].name .. " is broken" .. (reason and (": " .. reason) or "") .. ".", 1, 0.6, 0.3, "warn")
  ns.Fire("DATA_CHANGED", "vigil")
end

-- What a kept vigil and a spoken Oath do together: light the shrine, or reconsecrate it.
local function lightShrine(o)
  local me = ns.PlayerName()
  local def = R.SHRINE[o.key]
  if o.consecrate then
    local can, why = Shrines.CanConsecrate()
    if Shrines.State(o.key).desecrated and can then
      offer(o.key)
      ns.Announce("The Oath is spoken. " .. def.name .. " is reconsecrated, and lit.", 1, 0.9, 0.55, "holy")
      ns.Data.Chronicle("shrine", me .. " kept vigil, swore the Oath, made the offering and reconsecrated " .. def.name .. ".")
    elseif not Shrines.State(o.key).desecrated then
      ns.Announce("The Oath is spoken. " .. def.name .. " was already reconsecrated.", 0.95, 0.85, 0.5, "chime")
    else
      ns.Announce("The Oath is spoken, but " .. def.name .. " stays desecrated. " .. (why or ""), 0.95, 0.6, 0.4, "warn")
    end
  elseif ns.War and ns.War.RelicLost and ns.War.RelicLost() then
    ns.Announce("The Oath is spoken, but no shrine lights while the Grail is in Horde hands.", 0.95, 0.6, 0.4, "warn")
  elseif ns.Vows.IsPenitent(me) then
    ns.Announce("The Oath is spoken. A Penitent's Oath doesn't light the shrine.", 0.95, 0.85, 0.5, "chime")
  else
    ns.Data.Put("lights", ns.NewId(), { shrine = o.key, who = me, at = ns.Now() })
    ns.Announce("The Oath is spoken. " .. def.name .. " is lit.", 1, 0.9, 0.55, "holy")
    ns.Data.Chronicle("shrine", me .. " kept vigil, swore the Oath and lit " .. def.name .. ".")
  end
end

-- After a kept vigil: the Oath still owed at that shrine. { key, consecrate, at }
Shrines.oath = nil

function Shrines.OathPending(key)
  local o = Shrines.oath
  if not o then return false end
  if ns.Now() - o.at > R.OATH_MINUTES * 60 then Shrines.oath = nil; return false end
  return key == nil or o.key == key
end

local function completeVigil(v)
  Shrines.vigil = nil
  local me = ns.PlayerName()
  local def = R.SHRINE[v.key]
  ns.Grace.Earn("vigilkept", v.key, def.name)
  if not v.consecrate and ns.War and ns.War.RelicLost and ns.War.RelicLost() then
    ns.Announce("Your vigil is kept, but no shrine lights while the Grail is in Horde hands.", 0.95, 0.6, 0.4, "warn")
    ns.Data.Chronicle("shrine", me .. " kept vigil at " .. def.name .. " in the dark.")
  elseif not v.consecrate and ns.Vows.IsPenitent(me) then
    ns.Announce("Your vigil is kept. A Penitent's vigil doesn't light the shrine.", 0.95, 0.85, 0.5, "chime")
    ns.Data.Chronicle("shrine", me .. " kept vigil at " .. def.name .. ".")
  else
    Shrines.oath = { key = v.key, consecrate = v.consecrate, at = ns.Now() }
    local what = v.consecrate and "reconsecrated" or "lit"
    ns.Announce("Your vigil is kept. Speak the Oath at " .. def.name .. " and it is " .. what .. ".", 1, 0.9, 0.55, "chime")
    ns.Print("Speak the Oath to 'May it be so' within " .. R.OATH_MINUTES .. " minutes, without leaving the shrine. "
      .. "Closed the window? /shard vigil here opens it again.")
    ns.Prayer.Open(def.name, "Your vigil is kept. Speak the Oath here to 'May it be so', and " .. def.name .. " is " .. what .. ".")
  end
end

-- "May it be so": if the Oath was owed here, the shrine lights.
ns.On("PRAYED", function()
  local o = Shrines.oath
  if not o or not Shrines.OathPending() then
    return
  end
  local d = ns.Data.Get("shrines", o.key)
  local dist = d and Shrines.Distance(Shrines.Pos(), d.pos)
  if not dist or dist > R.SHRINE_RADIUS + 5 then
    ns.Print("You spoke the Oath away from " .. R.SHRINE[o.key].name .. ". Return there and speak it again.")
    return
  end
  Shrines.oath = nil
  lightShrine(o)
  ns.Fire("DATA_CHANGED", "vigil")
end)

function Shrines.TickVigil()
  local v = Shrines.vigil
  if not v then return end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return Shrines.StopVigil("you fell") end
  local d = ns.Data.Get("shrines", v.key)
  local dist = d and Shrines.Distance(Shrines.Pos(), d.pos)
  if not dist or dist > R.SHRINE_RADIUS + 5 then return Shrines.StopVigil("you left the shrine") end
  local elapsed = ns.Now() - v.started
  if elapsed >= (v.minutes or R.VIGIL_MINUTES) * 60 then return completeVigil(v) end
  local mark = math.floor(elapsed / 600)
  if mark > v.marks then
    v.marks = mark
    ns.Print("Vigil: " .. math.ceil(((v.minutes or R.VIGIL_MINUTES) * 60 - elapsed) / 60) .. " minutes remain.")
  end
end

function Shrines.VigilLeft()
  local v = Shrines.vigil
  if not v then return nil end
  return math.max(0, (v.minutes or R.VIGIL_MINUTES) * 60 - (ns.Now() - v.started))
end

----------------------------------------------------------------------
-- Desecration: called by War when a Horde player slays me
----------------------------------------------------------------------
function Shrines.OnSlain(slayer)
  if Shrines.vigil then Shrines.StopVigil("you were slain") end
  if Shrines.oath then
    Shrines.oath = nil
    ns.Print("You fell before the Oath was spoken. The shrine is not lit; keep vigil again.")
  end
  local key = Shrines.Here()
  if not key then return end
  local st = Shrines.State(key)
  if not st.active or st.desecrated then return end
  local me = ns.PlayerName()
  ns.Data.Put("desecrations", ns.NewId(), { shrine = key, victim = me, slayer = slayer, at = ns.Now() })
  ns.Announce(st.def.name .. " is desecrated! It stays dark until reconsecrated.", 1, 0.3, 0.2, "bell")
  ns.Data.Chronicle("shrine", (slayer or "The Horde") .. " slew " .. me .. " at " .. st.def.name .. " and desecrated it.")
end

ns.On("DATA_READY", function()
  if C_Timer then C_Timer.NewTicker(5, Shrines.TickVigil) end
end)

ns.On("ROW_ARRIVED", function(coll, key)
  if coll == "desecrations" then
    local d = ns.Data.Get("desecrations", key)
    if d and ns.Now() - (d.at or 0) < 300 then
      ns.Announce(R.SHRINE[d.shrine].name .. " is desecrated! " .. ns.Name(d.victim) .. " fell there.", 1, 0.35, 0.25, "bell")
    end
  end
end)

----------------------------------------------------------------------
-- Map markers: the season's shrines on the world map (lit gold, dark grey, desecrated red; officers
-- also see resting ones, faintly), and where the Grail fell while it's lost. Clicking one sets a
-- TomTom waypoint when TomTom is installed.
-- The pins live in a layer of our own over the map's canvas, at the canvas's own strata and a few
-- levels above it (a pin forced to another strata can end up behind the map). While the map is
-- open, a light driver redraws them when the shown map, its size or its zoom changes.
----------------------------------------------------------------------
local pins, layer, grailPin = {}, nil, nil
local PIN_ICON = "Interface\\Icons\\Spell_Holy_HolyBolt"
local GRAIL_ICON = "Interface\\Icons\\INV_Misc_Cup_01"

local function canvasOf()
  local wm = WorldMapFrame
  return wm and wm.ScrollContainer and wm.ScrollContainer.Child
end

-- Where a position falls on the map being viewed: x, y in 0..1, or nil.
function Shrines.MapXY(pos, viewed)
  if not (pos and pos.map and pos.mx and viewed) then return nil end
  if pos.map == viewed then return pos.mx, pos.my end
  -- the zone's rectangle on the viewed map (a continent, say)
  if C_Map and C_Map.GetMapRectOnMap then
    local ok, minX, maxX, minY, maxY = pcall(C_Map.GetMapRectOnMap, pos.map, viewed)
    if ok and minX and maxX and minY and maxY and maxX > minX and maxY > minY then
      local x, y = minX + (maxX - minX) * pos.mx, minY + (maxY - minY) * pos.my
      if x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
    end
  end
  -- else through world coordinates
  if C_Map and C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D then
    local ok, cont, world = pcall(C_Map.GetWorldPosFromMapPos, pos.map, CreateVector2D(pos.mx, pos.my))
    if ok and cont and world then
      local ok2, _, v = pcall(C_Map.GetMapPosFromWorldPos, cont, world, viewed)
      if ok2 and v then
        local x, y = v.x, v.y
        if v.GetXY then x, y = v:GetXY() end
        if type(x) == "number" and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
      end
    end
  end
  return nil
end

local function ensureLayer(canvas)
  if not layer then layer = CreateFrame("Frame", nil, canvas) end
  if layer:GetParent() ~= canvas then layer:SetParent(canvas) end
  layer:ClearAllPoints()
  layer:SetAllPoints(canvas)
  layer:SetFrameStrata(canvas:GetFrameStrata())
  layer:SetFrameLevel((canvas:GetFrameLevel() or 0) + 30)
  layer:Show()
  return layer
end

local function newPin(icon, size)
  local p = CreateFrame("Button", nil, layer)
  p:SetSize(size, size)
  p.ring = p:CreateTexture(nil, "BACKGROUND")
  p.ring:SetPoint("CENTER")
  p.ring:SetSize(size + 6, size + 6)
  p.ring:SetTexture("Interface\\Buttons\\WHITE8x8")
  p.icon = p:CreateTexture(nil, "ARTWORK")
  p.icon:SetAllPoints()
  p.icon:SetTexture(icon)
  p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  p:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return p
end

local function shrinePin(i)
  if pins[i] then return pins[i] end
  local p = newPin(PIN_ICON, 18)
  p:SetScript("OnEnter", function(self)
    if not self.st then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.st.def.name, 1, 0.85, 0.5)
    if self.st.def.place and self.st.def.place ~= "" then GameTooltip:AddLine(self.st.def.place, 0.8, 0.8, 0.8) end
    local state = not self.st.active and "Resting this season" or self.st.desecrated and "Desecrated" or self.st.lit and
      ("Lit by " .. ns.Short(self.st.litBy) .. ", fades " .. ns.Left(self.st.fades)) or "Dark"
    GameTooltip:AddLine(state, 1, 1, 1)
    if TomTom and TomTom.AddWaypoint then GameTooltip:AddLine("Click for a TomTom waypoint.", 0.6, 0.6, 0.6) end
    GameTooltip:Show()
  end)
  p:SetScript("OnClick", function(self)
    local pos = self.st and self.st.pos
    if pos and pos.map and TomTom and TomTom.AddWaypoint then
      pcall(TomTom.AddWaypoint, TomTom, pos.map, pos.mx, pos.my, { title = self.st.def.name, from = "Shieldshard" })
    end
  end)
  pins[i] = p
  return p
end

local function place(p, x, y, w, h, scale)
  p:SetScale(1 / math.max(scale, 0.05))
  p:ClearAllPoints()
  -- the pin is scaled, so its offset is in its own (scaled) units
  local s = p:GetScale()
  p:SetPoint("CENTER", layer, "TOPLEFT", x * w / s, -y * h / s)
  p:SetFrameLevel(layer:GetFrameLevel() + 2)
  p:Show()
end

Shrines.mapDiag = {}
function Shrines.RefreshMap()
  local wm, canvas = WorldMapFrame, canvasOf()
  if not (wm and canvas and wm:IsShown() and wm.GetMapID) then return end
  local viewed = wm:GetMapID()
  local w, h = canvas:GetWidth(), canvas:GetHeight()
  local diag = { map = viewed, w = w, h = h, shown = 0, placed = 0 }
  Shrines.mapDiag = diag
  if not viewed or not w or w <= 0 then return end
  ensureLayer(canvas)
  local scale = canvas:GetScale() or 1
  local officer = ns.IAmOfficer and ns.IAmOfficer()
  local n = 0
  for _, st in ipairs(Shrines.All()) do
    if st.placed then diag.placed = diag.placed + 1 end
    if st.placed and (st.active or officer) then
      local x, y = Shrines.MapXY(st.pos, viewed)
      if x then
        n = n + 1
        local p = shrinePin(n)
        p.st = st
        place(p, x, y, w, h, scale)
        local a = st.active and 1 or 0.4
        if st.desecrated then
          p.icon:SetDesaturated(true); p.icon:SetVertexColor(1, 0.35, 0.3, a); p.ring:SetVertexColor(0.6, 0.1, 0.1, 0.9 * a)
        elseif st.lit then
          p.icon:SetDesaturated(false); p.icon:SetVertexColor(1, 1, 1, a); p.ring:SetVertexColor(1, 0.85, 0.4, 0.95 * a)
        else
          p.icon:SetDesaturated(true); p.icon:SetVertexColor(0.8, 0.8, 0.8, a); p.ring:SetVertexColor(0.25, 0.25, 0.25, 0.9 * a)
        end
      end
    end
  end
  diag.shown = n
  for i = n + 1, #pins do pins[i]:Hide() end
  -- where the Grail fell, while it's lost
  local rel = ns.War and ns.War.Relic and ns.War.Relic()
  local x, y
  if rel and rel.state == "lost" and rel.fellAt then x, y = Shrines.MapXY(rel.fellAt, viewed) end
  if x then
    if not grailPin then
      grailPin = newPin(GRAIL_ICON, 22)
      grailPin.ring:SetVertexColor(0.7, 0.1, 0.1, 0.95)
      grailPin:SetScript("OnEnter", function(self)
        local r = ns.War.Relic()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("The Grail fell here", 1, 0.4, 0.35)
        GameTooltip:AddLine("Taken by " .. tostring(r.takenBy) .. ", " .. ns.Ago(r.at), 1, 1, 1)
        GameTooltip:AddLine("Slay the taker, or seek it in this zone and its nearest dungeon.", 0.8, 0.8, 0.8, true)
        if TomTom and TomTom.AddWaypoint then GameTooltip:AddLine("Click for a TomTom waypoint.", 0.6, 0.6, 0.6) end
        GameTooltip:Show()
      end)
      grailPin:SetScript("OnClick", function()
        local fp = ns.War.Relic().fellAt
        if fp and fp.map and TomTom and TomTom.AddWaypoint then
          pcall(TomTom.AddWaypoint, TomTom, fp.map, fp.mx, fp.my, { title = "Where the Grail fell", from = "Shieldshard" })
        end
      end)
    end
    place(grailPin, x, y, w, h, scale)
  elseif grailPin then
    grailPin:Hide()
  end
end

-- While the map is open: redraw when the shown map, the canvas size or the zoom changes.
local driver = CreateFrame("Frame")
driver:Hide()
local lastKey, since = nil, 0
driver:SetScript("OnUpdate", function(_, elapsed)
  since = since + (elapsed or 0)
  if since < 0.2 then return end
  since = 0
  local wm, canvas = WorldMapFrame, canvasOf()
  if not (wm and canvas and wm:IsShown()) then driver:Hide(); return end
  local okM, id = pcall(wm.GetMapID, wm)
  local key = tostring(okM and id) .. ":" .. math.floor(canvas:GetWidth() or 0) .. ":" .. string.format("%.3f", canvas:GetScale() or 1)
  if key ~= lastKey then
    lastKey = key
    ns.Try("Shrines.RefreshMap", Shrines.RefreshMap)
  end
end)

function Shrines.HookMap()
  if Shrines.mapHooked or not WorldMapFrame then return false end
  Shrines.mapHooked = true
  WorldMapFrame:HookScript("OnShow", function() lastKey = nil; driver:Show() end)
  WorldMapFrame:HookScript("OnHide", function() driver:Hide() end)
  if WorldMapFrame:IsShown() then driver:Show() end
  return true
end

ns.On("DATA_READY", function()
  if not ns.Try("Shrines.HookMap", Shrines.HookMap) or not Shrines.mapHooked then
    -- the map may load later: try again when it does
    ns.RegisterEvent("ADDON_LOADED", function(name)
      if name == "Blizzard_WorldMap" then ns.Try("Shrines.HookMap", Shrines.HookMap) end
    end)
  end
end)
ns.On("DATA_CHANGED", function(coll)
  if coll == "shrines" or coll == "lights" or coll == "desecrations" or coll == "relic" then lastKey = nil end
end)

-- /shard pins: what the map pins see, to tell what's wrong when none show
function Shrines.PinReport()
  local wm, canvas = WorldMapFrame, canvasOf()
  ns.Print("Map: " .. (wm and "found" or "|cffff5040not found|r") .. ", canvas: " .. (canvas and "found" or "|cffff5040not found|r") ..
    ", hooked: " .. tostring(Shrines.mapHooked) .. ", open: " .. tostring(wm and wm:IsShown()))
  local viewed = wm and wm.GetMapID and wm:GetMapID()
  ns.Print("Shown map: " .. tostring(viewed) .. (canvas and (", canvas " .. math.floor(canvas:GetWidth() or 0) .. "x" ..
    math.floor(canvas:GetHeight() or 0) .. " at scale " .. string.format("%.2f", canvas:GetScale() or 1)) or ""))
  for _, st in ipairs(Shrines.All()) do
    if st.placed then
      local x, y = Shrines.MapXY(st.pos, viewed)
      ns.Print("  " .. st.def.name .. ": zone map " .. tostring(st.pos and st.pos.map) .. (st.active and "" or " (resting)") ..
        (x and string.format(", on this map at %.2f, %.2f", x, y) or ", not on this map"))
    end
  end
  local d = Shrines.mapDiag or {}
  ns.Print("Last draw: map " .. tostring(d.map) .. ", " .. tostring(d.shown or 0) .. " pin(s) of " .. tostring(d.placed or 0) .. " placed.")
end
