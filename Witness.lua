-- Shieldshard: shards call to one another (Rule, Section IX). The shard notices deeds done in company:
--   * First Blood: a Pilgrim's first honorable kill the shard sees (anyone nearby is named as witness).
--   * Raising a fallen brother or sister with a resurrection spell.
--   * Riding with lower-level members.
--   * Defending an Alliance traveller: slaying a Horde player who was targeting any Alliance player
--     outside the Order (War notes the hunt; see War.Learn).
-- It also shows a guildmate's rank and standing on their tooltip.
local ADDON, ns = ...

local Witness = {}
ns.Witness = Witness

local R = ns.Rules

local function groupUnits()
  local units = {}
  if IsInRaid and IsInRaid() then
    for i = 1, 40 do units[#units + 1] = "raid" .. i end
  else
    for i = 1, 4 do units[#units + 1] = "party" .. i end
  end
  return units
end

-- Guildmates in my group who are close enough to see: { name, unit, level }.
function Witness.Nearby()
  local out, me = {}, ns.PlayerName()
  for _, u in ipairs(groupUnits()) do
    if UnitExists(u) and not UnitIsUnit(u, "player") then
      local name = ns.UnitFullName(u)
      local visible = UnitIsVisible and UnitIsVisible(u)
      if ns.IsSecret(visible) then visible = true end
      if name and name ~= me and ns.IsGuildmate(name) and visible and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost(u)) then
        out[#out + 1] = { name = ns.Name(name), unit = u, level = UnitLevel(u) }
      end
    end
  end
  return out
end

----------------------------------------------------------------------
-- First Blood
----------------------------------------------------------------------
function Witness.FirstBloodOf(name)
  for _, d in ns.Data.Each("deeds") do
    if d.deed == "firstblood" and ns.SameName(d.who, name) then return d end
  end
  return nil
end

-- War calls this for each honorable kill of mine.
function Witness.OnHonorableKill(foe)
  local me = ns.PlayerName()
  local rank = ns.RankKey(me)
  if rank ~= "pilgrim" then return end
  if ns.Data.HasRite(me, "firstblood") or Witness.FirstBloodOf(me) then return end
  -- any honorable kill the shard sees counts; brothers and sisters nearby are named as witnesses
  local names = {}
  for _, w in ipairs(Witness.Nearby()) do names[#names + 1] = w.name end
  -- a kill declared at a shrine is witnessed by the whole Order
  local declared = ns.War.DeclaredWitness and ns.War.DeclaredWitness(foe)
  if declared then table.insert(names, 1, declared) end
  local where = ns.War.Zone()
  local by = #names > 0 and (", witnessed by " .. table.concat(names, ", ")) or ""
  ns.Data.Put("deeds", ns.NewId(), { who = me, deed = "firstblood", foe = foe, zone = where, witnesses = names, at = ns.Now() })
  ns.Announce("First Blood! You are ready to be raised to Companion.", 1, 0.9, 0.55, "holy")
  ns.Data.Chronicle("firstblood", me .. " drew First Blood against " .. tostring(foe) .. " in " .. where .. by .. ".")
end

----------------------------------------------------------------------
-- Raising the fallen
----------------------------------------------------------------------
local pendingRes = {}

local function isRes(spellID)
  if R.RES_SPELL_IDS[spellID] then return true end
  local name
  if C_Spell and C_Spell.GetSpellName then name = C_Spell.GetSpellName(spellID)
  elseif GetSpellInfo then name = GetSpellInfo(spellID) end
  return name ~= nil and not ns.IsSecret(name) and R.RES_SPELLS[name] == true
end

ns.RegisterEvent("UNIT_SPELLCAST_SENT", function(unit, target, castGUID, spellID)
  if unit ~= "player" or type(target) ~= "string" or ns.IsSecret(target) or not isRes(spellID) then return end
  if not ns.IsGuildmate(target) then return end
  pendingRes[castGUID or "?"] = { target = ns.Name(target), t = ns.Now() }
end)

ns.RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(unit, castGUID, spellID)
  if unit ~= "player" then return end
  local p = pendingRes[castGUID or "?"]
  pendingRes[castGUID or "?"] = nil
  if not p or ns.Now() - p.t > 30 or not ns.Data.Ready() then return end
  ns.Grace.Earn("raised", ns.NameKey(p.target), p.target)
  ns.Print("You raised " .. p.target .. ". The shard remembers.")
end)

----------------------------------------------------------------------
-- Riding with lower-level members
----------------------------------------------------------------------
function Witness.TickLowbie(minutes)
  if not ns.Data.Ready() or not ns.char then return end
  local myLevel = UnitLevel("player") or 1
  local riding, learning = false, false
  for _, w in ipairs(Witness.Nearby()) do
    if type(w.level) == "number" and w.level > 0 then
      if w.level <= myLevel - R.LOWBIE_LEVELS then riding = true elseif w.level >= myLevel + R.LOWBIE_LEVELS then learning = true end
    end
  end
  -- a writ counts the elder's minutes, and thanks the younger too
  if riding or learning then ns.Fire("RODE_TOGETHER", minutes or 5, riding) end
  if not riding then return end
  ns.char.lowbieMin = (ns.char.lowbieMin or 0) + (minutes or 5)
  if ns.char.lowbieMin >= R.LOWBIE_MINUTES then
    ns.char.lowbieMin = 0
    ns.Grace.Earn("lowbied", nil, "rode with lower-level members")
  end
end

ns.On("DATA_READY", function()
  if C_Timer then C_Timer.NewTicker(300, function() ns.Try("Witness.TickLowbie", Witness.TickLowbie, 5) end) end
end)

----------------------------------------------------------------------
-- Defending a traveller (War notes who the Horde were hunting)
----------------------------------------------------------------------
function Witness.OnSlewHunter(foe)
  if not foe.prey or not foe.huntAt or ns.Now() - foe.huntAt > 30 then return end
  ns.Grace.Earn("defended", nil, foe.prey)
  ns.Announce("You defended " .. foe.prey .. " from " .. foe.name .. ". No pilgrim shall fall upon your road.", 0.95, 0.85, 0.5, "chime")
  ns.Data.Chronicle("defended", ns.PlayerName() .. " defended " .. foe.prey .. " from " .. foe.name .. " in " .. ns.War.Zone() .. ".")
  foe.prey, foe.huntAt = nil, nil
end

----------------------------------------------------------------------
-- Guildmates' tooltips: rank and standing
----------------------------------------------------------------------
ns.RegisterEvent("PLAYER_LOGIN", function()
  local function addLine(tt)
    if not ns.settings.tooltips or not tt.GetUnit or not ns.Data.Ready() then return end
    local _, unit = tt:GetUnit()
    if not unit or not UnitIsPlayer(unit) then return end
    local name = ns.UnitFullName(unit)
    if not name or not ns.IsGuildmate(name) then return end
    tt:AddLine("Shieldshard: " .. R.RankName(ns.RankKey(name)) .. ", " .. ns.Grace.STANDING_TEXT[ns.Grace.Standing(name)], 0.91, 0.82, 0.48)
  end
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt) pcall(addLine, tt) end)
  elseif GameTooltip and GameTooltip.HookScript then
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tt) pcall(addLine, tt) end)
  end
end)

ns.On("UNNAMED_KILL", function() ns.Try("Witness.OnHonorableKill", Witness.OnHonorableKill, "one of the Horde") end)
