-- Shieldshard: Ride Out, and the stories members tell of themselves.
--   * Any member posts a ride: where to, and how many riders they want. It stands two hours, or until they close it.
--     Guildmates sign on as tank, healer or damage. Who leads invites them. Rides carry no Grace and no penalty.
--   * A member's story is their own to write and everyone's to read, on their Service Record.
--   * The High Clerist clears the board. A cleared call is only hidden: attendance, Grace and broken words
--     are still reckoned from it.
local ADDON, ns = ...
local R = ns.Rules

local Rides = {}
ns.Rides = Rides

R.RIDE_HOURS = 2
R.RIDE_SIZES = { 1, 2, 3, 4, 9, 19, 39 } -- riders wanted besides the leader
R.ROLES = { { key = "T", name = "Tank" }, { key = "H", name = "Healer" }, { key = "D", name = "Damage" } }
R.STORY_MAX = 1800 -- bytes; a string in a row may hold 2000 (Data.Shaped)
R.AGE_DAYS.rides, R.AGE_DAYS.riders = 3, 3
-- how long an uncredited call stands on the board as open, in hours
R.BOARD_HOURS = { muster = 6, vigilnight = 168, feast = 168, moot = 168, news = 72 }

local ROLE = {}
for _, r in ipairs(R.ROLES) do ROLE[r.key] = r.name end
Rides.ROLE = ROLE

local function me() return ns.PlayerName() end
local function same(a, b) return ns.NameKey(a) ~= "" and ns.NameKey(a) == ns.NameKey(b) end

----------------------------------------------------------------------
-- Who may write what (Data.lua asks)
----------------------------------------------------------------------
function Rides.ValidRide(b, d)
  if type(d.text) ~= "string" or d.text == "" or #d.text > 140 then return false end
  if d.need < 1 or d.need > 39 or d.need ~= math.floor(d.need) then return false end
  if d.till <= d.at or d.till - d.at > R.RIDE_HOURS * 3600 or d.at > ns.Now() + 3600 then return false end
  if d.cleared and not ns.IsHighClerist(b) then return false end
  return same(b, d.who) or (type(d.closed) == "number" and ns.IsOfficer(b)) -- an officer may only take one down
end
function Rides.ValidRider(b, d, key)
  return same(b, d.who) and ROLE[d.role] ~= nil and key == d.ride .. "#" .. ns.NameKey(b)
end
function Rides.ValidStory(b, d, key)
  if key ~= ns.NameKey(d.who) then return false end
  if d.struck then return ns.IsOfficer(b) and d.text == nil end -- an officer may strike a story, never write one
  return same(b, d.who) and type(d.text) == "string" and d.text ~= "" and #d.text <= R.STORY_MAX
end

----------------------------------------------------------------------
-- Rides
----------------------------------------------------------------------
function Rides.IsOpen(d) return d ~= nil and not d.closed and not d.cleared and ns.Now() < d.till and ns.IsGuildmate(d.who) end

function Rides.List()
  local out = {}
  for key, d in ns.Data.Each("rides") do
    if not d.cleared and ns.Now() - d.at < 86400 then out[#out + 1] = { key = key, d = d } end
  end
  table.sort(out, function(a, b) return a.d.at > b.d.at end)
  return out
end

-- { { who, role } } in the order they signed on
function Rides.Riders(key)
  local out = {}
  for _, d in ns.Data.Each("riders") do if d.ride == key and ns.IsGuildmate(d.who) then out[#out + 1] = d end end
  table.sort(out, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.who < b.who end)
  return out
end

function Rides.Mine()
  for _, x in ipairs(Rides.List()) do if Rides.IsOpen(x.d) and same(x.d.who, me()) then return x.key, x.d end end
end

local lastPost = 0
function Rides.Post(text, need)
  text = ns.Clean((text or ""):gsub("[\r\n]+", " "), 140)
  if text == "" then return false, "Say where you ride." end
  need = math.floor(tonumber(need) or 0)
  if need < 1 or need > 39 then return false, "Choose how many riders you want." end
  if Rides.Mine() then return false, "You already have a ride on the board. Close it first." end
  local t = ns.Now()
  if t - lastPost < 30 then return false, "Wait a moment before posting again." end
  local key = ns.NewId()
  if not ns.Data.Put("rides", key, { who = me(), text = text, need = need, at = t, till = t + R.RIDE_HOURS * 3600 }) then
    return false, "The shard could not post it."
  end
  lastPost = t
  return true, key
end

local function rewrite(key, changes)
  local d = ns.Data.Get("rides", key)
  if not d then return false end
  local c = {}
  for k, v in pairs(d) do c[k] = v end
  for k, v in pairs(changes) do c[k] = v end
  return ns.Data.Put("rides", key, c)
end
function Rides.Close(key)
  local d = ns.Data.Get("rides", key)
  if not d or d.closed then return false, "That ride is already closed." end
  if not same(d.who, me()) and not ns.IAmOfficer() then return false, "Only its leader or an officer closes a ride." end
  return rewrite(key, { closed = ns.Now() })
end

function Rides.SignOn(key, role)
  local d = ns.Data.Get("rides", key)
  if not Rides.IsOpen(d) then return false, "That ride has gone." end
  if same(d.who, me()) then return false, "You lead this ride." end
  if not ROLE[role] then return false, "Choose how you ride." end
  local others = 0
  for _, r in ipairs(Rides.Riders(key)) do if not same(r.who, me()) then others = others + 1 end end
  if others >= d.need then return false, "That ride is full." end
  return ns.Data.Put("riders", key .. "#" .. ns.NameKey(me()), { ride = key, who = me(), role = role, at = ns.Now() })
end
function Rides.StandDown(key) return ns.Data.Delete("riders", key .. "#" .. ns.NameKey(me())) end
function Rides.MyRole(key)
  local d = ns.Data.Get("riders", key .. "#" .. ns.NameKey(me()))
  return d and d.role
end

----------------------------------------------------------------------
-- Inviting
----------------------------------------------------------------------
local function grouped()
  local with, raid = {}, IsInRaid and IsInRaid()
  for i = 1, raid and 40 or 4 do
    local u = (raid and "raid" or "party") .. i
    if UnitExists(u) then with[ns.NameKey(ns.UnitFullName(u))] = true end
  end
  return with, raid, IsInGroup and IsInGroup() or false
end
function Rides.InMyGroup(name) return grouped()[ns.NameKey(name)] == true end

-- Invite these members. Returns how many were asked, and a word on what's left to do.
function Rides.Invite(names)
  if ns.practice then return 0, "In practice, no one is truly invited." end
  local with, raid, group = grouped()
  if group and not (UnitIsGroupLeader and UnitIsGroupLeader("player")) and not (raid and UnitIsGroupAssistant and UnitIsGroupAssistant("player")) then
    return 0, "Only the group's leader can invite. Ask them, or leave the group first."
  end
  local want, away = {}, {}
  for _, n in ipairs(names) do
    if not with[ns.NameKey(n)] then table.insert(ns.Online(n) and want or away, ns.Name(n)) end
  end
  local size = 1
  for _ in pairs(with) do size = size + 1 end
  if raid then size = GetNumGroupMembers and GetNumGroupMembers() or size end
  if group and not raid and size + #want > 5 and C_PartyInfo and C_PartyInfo.ConvertToRaid then
    pcall(C_PartyInfo.ConvertToRaid)
    raid = true
  end
  local room, n, note = (raid and 40 or 5) - size, 0, nil
  for _, name in ipairs(want) do
    if n >= room then note = "The party is full. Once someone has joined, press Invite all again and it becomes a raid."; break end
    local ok
    if C_PartyInfo and C_PartyInfo.InviteUnit then ok = pcall(C_PartyInfo.InviteUnit, name)
    elseif InviteUnit then ok = pcall(InviteUnit, name) end
    if ok then n = n + 1 end
  end
  if #away > 0 then note = (note and note .. " " or "") .. "Offline: " .. table.concat(away, ", ") .. "." end
  return n, note
end
function Rides.InviteAll(key)
  local names = {}
  for _, r in ipairs(Rides.Riders(key)) do names[#names + 1] = r.who end
  if #names == 0 then return 0, "No one has signed on yet." end
  return Rides.Invite(names)
end

----------------------------------------------------------------------
-- Word of rides. A window waits until the fight is over and nothing else is being asked.
----------------------------------------------------------------------
local waiting, pumping = {}, false
local function pump()
  pumping = false
  local t = ns.Now()
  while waiting[1] and (waiting[1].till < t or not waiting[1].still()) do table.remove(waiting, 1) end
  local w = waiting[1]
  if not w then return end
  if not (InCombatLockdown and InCombatLockdown()) and not (ns.UI and ns.UI.DialogOpen()) then
    table.remove(waiting, 1)
    ns.Try("rides: window", w.fn)
  end
  if #waiting > 0 then pumping = true; C_Timer.After(3, pump) end
end
local function whenFree(fn, still)
  waiting[#waiting + 1] = { fn = fn, still = still, till = ns.Now() + 180 }
  if not pumping then pumping = true; C_Timer.After(0.1, pump) end
end

local heard = {}
ns.On("ROW_ARRIVED", function(coll, key)
  if coll == "rides" then
    local d = ns.Data.Get("rides", key)
    if heard[key] or not Rides.IsOpen(d) or ns.Now() - d.at > 300 then return end
    heard[key] = true
    ns.Print("|cffe8d27a" .. ns.Name(d.who) .. " rides out:|r " .. d.text .. " |cff8a8a8a(" .. d.need .. " wanted; see the board)|r")
    if ns.settings.ridePrompt then
      ns.Sound("bell")
      whenFree(function() ns.UI.RideDialog(key) end, function() return Rides.IsOpen(ns.Data.Get("rides", key)) and not Rides.MyRole(key) end)
    end
  elseif coll == "riders" then
    local rec = ns.Data.Raw("riders")[key]
    local r = rec and rec.d
    local d = r and ns.Data.Get("rides", r.ride)
    if not d or not same(d.who, me()) or not Rides.IsOpen(d) then return end
    if rec.x then ns.Print(ns.Name(r.who) .. " can't ride with you after all."); return end
    ns.Print("|cffe8d27a" .. ns.Name(r.who) .. "|r will ride with you: " .. ROLE[r.role] .. ".")
    whenFree(function() ns.UI.RiderDialog(r.ride, r.who) end, function()
      return ns.Data.Get("riders", key) ~= nil and Rides.IsOpen(ns.Data.Get("rides", r.ride)) and not Rides.InMyGroup(r.who)
    end)
  end
end)

ns.On("DATA_READY", function()
  C_Timer.After(50, function()
    local n = 0
    for _, x in ipairs(Rides.List()) do
      if Rides.IsOpen(x.d) and ns.Online(x.d.who) and not same(x.d.who, me()) then n = n + 1 end
    end
    if n > 0 then ns.Print(n == 1 and "A ride is gathering. See the board." or (n .. " rides are gathering. See the board.")) end
  end)
end)

----------------------------------------------------------------------
-- The board
----------------------------------------------------------------------
-- A call's state on the board: "open", "past" (its time went by) or "credited".
function Rides.CallState(d)
  if d.credited then return "credited" end
  return ns.Now() - d.at < (R.BOARD_HOURS[d.kind] or 168) * 3600 and "open" or "past"
end

-- Take postings off everyone's board. list = { { coll, key } }; returns how many.
function Rides.Clear(list)
  if not ns.IsHighClerist(me()) then return 0, "Only the High Clerist clears the board." end
  local n = 0
  for _, x in ipairs(list) do
    local coll, key = x[1], x[2]
    local d = ns.Data.Get(coll, key)
    if d and not d.cleared and not (coll == "sessions" and ns.Preside.IsOpen(d)) then
      local c = {}
      for k, v in pairs(d) do c[k] = v end
      c.cleared = true
      if coll == "rides" then c.closed = c.closed or ns.Now() end
      if coll == "sessions" then c.open = nil end
      if ns.Data.Put(coll, key, c) then n = n + 1 end
    end
  end
  return n
end

----------------------------------------------------------------------
-- Stories
----------------------------------------------------------------------
function Rides.StoryOf(name)
  local d = ns.Data.Get("stories", ns.NameKey(name))
  return d and not d.struck and d.text or nil, d
end
function Rides.SetStory(text)
  text = ns.Clean(((text or ""):gsub("\r", ""):gsub("\n\n\n+", "\n\n")))
  local key = ns.NameKey(me())
  if text == "" then
    if Rides.StoryOf(me()) then ns.Data.Delete("stories", key) end
    return true
  end
  if #text > R.STORY_MAX then return false, "That is " .. (#text - R.STORY_MAX) .. " letters too long." end
  return ns.Data.Put("stories", key, { who = me(), text = text, at = ns.Now() })
end
function Rides.StrikeStory(name)
  if not ns.IAmOfficer() then return false, "Only an officer strikes a story." end
  return ns.Data.Put("stories", ns.NameKey(name), { who = ns.Name(name), struck = true, at = ns.Now() })
end
