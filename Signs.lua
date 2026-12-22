-- Shieldshard: road signs. A short note left where I stand; guildmates see it when they come near, and it
-- fades after a day (three, for those with the Grace).
--   signs { who, text, pos, zone, at, till }
local ADDON, ns = ...
local R = ns.Rules

local Signs = {}
ns.Signs = Signs

function Signs.All()
  local out, t = {}, ns.Now()
  for key, d in ns.Data.Each("signs") do if t < d.till then out[#out + 1] = { key = key, d = d } end end
  table.sort(out, function(a, b) return a.d.at > b.d.at end)
  return out
end

function Signs.Leave(text)
  local me = ns.PlayerName()
  text = ns.Clean(text or "", 100)
  if text == "" then return false, "Write the sign: /shard sign Horde camp at the bridge" end
  if ns.Vows.IsPenitent(me) then return false, "Those under penance leave no signs." end
  if not ns.War.InWorld() then return false, "Signs are left on the open road." end
  local pos = ns.Shrines.Pos()
  if not pos then return false, "The game won't give your position here." end
  local mine = 0
  for _, s in ipairs(Signs.All()) do if ns.SameName(s.d.who, me) then mine = mine + 1 end end
  if mine >= R.SIGNS_EACH then return false, "You have " .. mine .. " signs standing. Take one down first." end
  local days = ns.Grace.Unlocked(me, "signs") and R.SIGN_DAYS_LONG or R.SIGN_DAYS
  local t, key = ns.Now(), ns.NewId()
  if not ns.Data.Put("signs", key, { who = me, text = text, pos = pos, zone = ns.War.Zone(), at = t, till = t + days * 86400 }) then
    return false, "The shard would not write it."
  end
  Signs.seen[key] = true
  return true, days
end

function Signs.Remove(key)
  local d = ns.Data.Get("signs", key)
  if not d or not (ns.SameName(d.who, ns.PlayerName()) or ns.IAmOfficer()) then return false end
  return ns.Data.Delete("signs", key)
end

Signs.seen = {} -- shown this session
function Signs.Look()
  if not ns.Data.Ready() or not ns.settings or (InCombatLockdown and InCombatLockdown()) then return end
  local list = Signs.All()
  if #list == 0 then return end
  local pos = ns.Shrines.Pos()
  if not pos then return end
  for _, s in ipairs(list) do
    if not Signs.seen[s.key] then
      local dist = ns.Shrines.Distance(pos, s.d.pos)
      if dist and dist <= R.SIGN_YARDS then
        Signs.seen[s.key] = true
        ns.Announce("A sign by the road: \"" .. s.d.text .. "\"", 0.85, 0.9, 0.7, "chime")
        ns.Print("|cff8a8a8aLeft by " .. ns.Name(s.d.who) .. ", " .. ns.Ago(s.d.at) .. ".|r")
        return -- one at a time
      end
    end
  end
end

ns.On("DATA_READY", function()
  if C_Timer then C_Timer.NewTicker(4, function() ns.Try("Signs.Look", Signs.Look) end) end
end)
