-- Shieldshard: namespace, utilities, names, guild roster, the Order's ranks, events, slash commands.
local ADDON, ns = ...
_G.Shieldshard = ns

-- The version comes from the .toc, so there is one place to bump it.
do
  local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  ns.VERSION = (meta and meta(ADDON, "Version")) or "0.0.0"
end
-- Bump when the wire format or data model changes; other numbers are ignored.
ns.PROTOCOL = 1
ns.PREFIX = "SHIELDSHARD"
ns.COLOR = "ffe8d27a"

----------------------------------------------------------------------
-- Utilities
----------------------------------------------------------------------
function ns.Print(msg)
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|c" .. ns.COLOR .. "Shieldshard|r: " .. tostring(msg))
  end
end

function ns.Trim(s)
  if type(s) ~= "string" then return "" end
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Text safe for addon messages and saved files.
function ns.Clean(s, maxLen)
  s = ns.Trim(s or ""):gsub("%z", ""):gsub("|", "/")
  if maxLen and #s > maxLen then s = s:sub(1, maxLen) end
  return s
end

function ns.Now()
  if GetServerTime then return GetServerTime() end
  return time()
end

local lastStamp = 0
-- Revision stamps: server milliseconds, always increasing on this client.
function ns.Stamp()
  local t = ns.Now() * 1000
  if t <= lastStamp then t = lastStamp + 1 end
  lastStamp = t
  return t
end

function ns.Hash(s)
  local h = 5381
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
  return h
end

function ns.NewId()
  return string.format("%x%05x", ns.Now() % 0xFFFFFF, math.random(0, 0xFFFFF))
end

function ns.IsSecret(v) return issecretvalue and issecretvalue(v) or false end

-- Week number counted from a Monday, server time: Grace caps reset each Monday.
local MONDAY = 345600 -- 1970-01-05 00:00 (counted here in Eastern time)

-- Eastern time (US rules): daylight time from the second Sunday of March, 2:00, to the first Sunday
-- of November, 2:00. Worked out by arithmetic, so it doesn't depend on the player's own clock.
local function daysFromCivil(y, m, d)
  y = m <= 2 and y - 1 or y
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local mp = (m + 9) % 12
  local doy = math.floor((153 * mp + 2) / 5) + d - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return era * 146097 + doe - 719468
end
local function nthSunday(y, m, n) -- day of month
  local wd = (daysFromCivil(y, m, 1) + 4) % 7 -- 0 = Sunday
  return 1 + (7 - wd) % 7 + (n - 1) * 7
end
local dstCache = {}
function ns.EasternDST(ts)
  local y = tonumber(date("!%Y", ts))
  local c = dstCache[y]
  if not c then
    c = { from = daysFromCivil(y, 3, nthSunday(y, 3, 2)) * 86400 + 7 * 3600,   -- 2:00 EST = 07:00 UTC
          to = daysFromCivil(y, 11, nthSunday(y, 11, 1)) * 86400 + 6 * 3600 }  -- 2:00 EDT = 06:00 UTC
    dstCache[y] = c
  end
  return ts >= c.from and ts < c.to
end
function ns.EasternOffset(ts) return ns.EasternDST(ts) and -4 * 3600 or -5 * 3600 end

-- The week runs from Monday midnight Eastern.
function ns.Week(ts)
  ts = ts or ns.Now()
  return math.floor((ts + ns.EasternOffset(ts) - MONDAY) / 604800)
end
-- When a week begins (a server timestamp).
function ns.WeekStart(wk)
  local t = wk * 604800 + MONDAY + 5 * 3600
  if ns.EasternDST(t - 3600) then t = t - 3600 end
  return t
end

function ns.FormatMoney(copper)
  copper = math.floor(tonumber(copper) or 0)
  local g, s, c = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. "g" end
  if s > 0 then parts[#parts + 1] = s .. "s" end
  if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
  return table.concat(parts, " ")
end

function ns.FormatDate(ts) return ts and date("%b %d", ts) or "" end
function ns.FormatDateTime(ts) return ts and date("%b %d, %H:%M", ts) or "" end

function ns.Ago(ts)
  if not ts then return "" end
  local d = ns.Now() - ts
  if d < 90 then return "just now" end
  if d < 5400 then return math.floor(d / 60) .. "m ago" end
  if d < 129600 then return math.floor(d / 3600) .. "h ago" end
  return math.floor(d / 86400) .. "d ago"
end

function ns.Left(ts)
  local d = (ts or 0) - ns.Now()
  if d <= 0 then return "ended" end
  if d < 5400 then return math.ceil(d / 60) .. "m left" end
  if d < 129600 then return math.floor(d / 3600) .. "h left" end
  return math.floor(d / 86400) .. "d left"
end

----------------------------------------------------------------------
-- Names. Forever gives characters a first name and a surname. Every name this addon keeps is
-- "First Surname" with no realm, whatever form the game handed us.
----------------------------------------------------------------------
local function realmSuffix()
  local ok, r = pcall(function() return GetNormalizedRealmName and GetNormalizedRealmName() end)
  if ok and type(r) == "string" and r ~= "" and not ns.IsSecret(r) then return r end
  return nil
end

local function normalize(name)
  if type(name) ~= "string" or ns.IsSecret(name) then return nil end
  name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  local suffix = name:match("%-([^%s%-]+)$")
  if suffix and (name:find(" ", 1, true) or suffix == realmSuffix() or (ns.knownRealms and ns.knownRealms[suffix])) then
    name = name:sub(1, -#suffix - 2)
  end
  name = ns.Trim((name:gsub("%-", " "):gsub("%s+", " ")))
  if name == "" then return nil end
  return name
end

ns.rosterByKey = {}

-- "Gorm Anvilmar-Forever" -> "Gorm Anvilmar", spelled as the guild roster spells it. "" if not a name.
function ns.Name(name)
  local n = normalize(name)
  if not n then return "" end
  return ns.rosterByKey[n:lower()] or n
end

-- Worked out once per spelling: the record asks for the same few names thousands of times.
local keys, keyCount = {}, 0
function ns.ForgetNames() keys, keyCount = {}, 0 end
function ns.NameKey(name)
  if type(name) ~= "string" or ns.IsSecret(name) then return "" end
  local k = keys[name]
  if k then return k end
  local n = normalize(name)
  k = n and n:lower() or ""
  if keyCount > 5000 then ns.ForgetNames() end
  keys[name], keyCount = k, keyCount + 1
  return k
end

-- Does a name from a chat line (sometimes only the first name) match a full name?
function ns.SameName(a, b)
  local ka, kb = ns.NameKey(a), ns.NameKey(b)
  if ka == "" or kb == "" then return false end
  if ka == kb then return true end
  if not ka:find(" ", 1, true) then return kb:match("^(%S+)") == ka end
  if not kb:find(" ", 1, true) then return ka:match("^(%S+)") == kb end
  return false
end

function ns.UnitFullName(unit)
  local full
  if GetUnitName then
    local ok, n = pcall(GetUnitName, unit, false)
    if ok and not ns.IsSecret(n) then full = n end
  end
  local first, second = UnitName(unit)
  if ns.IsSecret(first) or ns.IsSecret(second) then return full end
  if type(full) == "string" and full ~= "" and full ~= first then return ns.Name(full) end
  if first and second and second ~= "" then return ns.Name(first .. " " .. second) end
  return ns.Name(full or first)
end

function ns.PlayerName()
  local guid = UnitGUID and UnitGUID("player")
  if guid and ns.rosterByGUID and ns.rosterByGUID[guid] then return ns.rosterByGUID[guid] end
  return ns.UnitFullName("player")
end

function ns.Short(name) return (tostring(name or ""):match("^(%S+)")) or "" end

----------------------------------------------------------------------
-- Pub/sub so the window can refresh
----------------------------------------------------------------------
-- Something in the shard failed. Every guarded call reports here, so nothing breaks in silence: each
-- fault is kept for /shard errors, and chat says so once a session.
local told = false
ns.errors = {}
function ns.Report(where, err)
  err = ns.IsSecret(err) and "(hidden by the game)" or tostring(err)
  local line = tostring(where) .. ": " .. err
  local list = ns.char and ns.char.errors or ns.errors
  for i, e in ipairs(list) do
    if e.text == line and e.version == ns.VERSION then
      e.n, e.at = (e.n or 1) + 1, ns.Now()
      table.insert(list, 1, table.remove(list, i))
      line = nil
      break
    end
  end
  if line then table.insert(list, 1, { text = line, at = ns.Now(), n = 1, version = ns.VERSION }) end
  while #list > 20 do table.remove(list) end
  local text = list[1].text
  if ns.debug or not told then
    -- what the game hides from addons is its own business: kept in the list, not told
    if ns.debug or not text:lower():find("secret", 1, true) then
      told = true
      ns.Print("|cffff6050Something in the shard failed.|r Type /shard errors and send what it shows to the High Clerist.")
    end
  end
end

-- pcall that reports a failure instead of hiding it.
function ns.Try(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then ns.Report(where, err) end
  return ok, err
end

local listeners = {}
function ns.On(event, fn)
  listeners[event] = listeners[event] or {}
  table.insert(listeners[event], fn)
end
function ns.Fire(event, ...)
  for _, fn in ipairs(listeners[event] or {}) do
    local ok, err = pcall(fn, ...)
    if not ok then ns.Report(event, err) end
  end
end

----------------------------------------------------------------------
-- Saved variables
----------------------------------------------------------------------
local SETTINGS = {
  minimapHidden = false,
  minimapAngle = 200,
  anathemaAlerts = true,
  debtAlerts = true,
  sounds = true,
  tooltips = true,
  prayerPrompt = true,
  ridePrompt = true,
}

function ns.InitDB()
  ShieldshardDB = ShieldshardDB or {}
  ShieldshardDB.guilds = ShieldshardDB.guilds or {}
  ShieldshardDB.settings = ShieldshardDB.settings or {}
  for k, v in pairs(SETTINGS) do
    if ShieldshardDB.settings[k] == nil then ShieldshardDB.settings[k] = v end
  end
  ShieldshardCharDB = ShieldshardCharDB or {}
  ns.db, ns.settings, ns.char = ShieldshardDB, ShieldshardDB.settings, ShieldshardCharDB
  ns.char.errors = ns.char.errors or {}
  for _, e in ipairs(ns.errors) do table.insert(ns.char.errors, 1, e) end -- faults from before the saved data loaded
  ns.errors = {}
end

----------------------------------------------------------------------
-- Guild roster
----------------------------------------------------------------------
ns.roster, ns.rosterList, ns.ranks = {}, {}, {}

function ns.GuildKey()
  local g = GetGuildInfo and GetGuildInfo("player")
  return g
end

function ns.RefreshRoster()
  if ns.practice then return end -- the made-up Order stands until practice ends
  if not (IsInGuild and IsInGuild()) then
    ns.roster, ns.rosterList, ns.ranks, ns.rosterByKey, ns.rosterByGUID = {}, {}, {}, {}, {}
    ns.Fire("ROSTER")
    return
  end
  local n = GetNumGuildMembers and GetNumGuildMembers() or 0
  local realms = {}
  for i = 1, n do
    local raw = GetGuildRosterInfo(i)
    local r = type(raw) == "string" and raw:find(" ", 1, true) and raw:match("%-([^%s%-]+)$")
    if r then realms[r] = true end
  end
  ns.knownRealms = realms
  ns.ForgetNames() -- a realm newly known changes how a name reads
  local roster, list, ranks, byKey, byGUID = {}, {}, {}, {}, {}
  for i = 1, n do
    local name, rankName, rankIndex, level, className, zone, _, _, online, _, classFile,
      _, _, _, _, _, guid = GetGuildRosterInfo(i)
    local full = normalize(name)
    if full then
      roster[full] = { name = full, rankName = rankName, rankIndex = rankIndex, level = level,
        className = className, classFile = classFile, zone = zone, online = online and true or false, guid = guid }
      list[#list + 1] = full
      byKey[full:lower()] = full
      if guid then byGUID[guid] = full end
      if rankIndex and rankName then ranks[rankIndex] = rankName end
    end
  end
  table.sort(list)
  ns.roster, ns.rosterList, ns.ranks, ns.rosterByKey, ns.rosterByGUID = roster, list, ranks, byKey, byGUID
  ns.Fire("ROSTER")
end

function ns.IsGuildmate(name)
  local k = ns.NameKey(name)
  return k ~= "" and ns.rosterByKey[k] ~= nil
end

function ns.Online(name)
  local info = ns.roster[ns.Name(name)]
  return info and info.online
end

function ns.ClassColor(name)
  local info = ns.roster[ns.Name(name)]
  local c = info and RAID_CLASS_COLORS and RAID_CLASS_COLORS[info.classFile or ""]
  return c and c.colorStr or "ffd0d0d0"
end

function ns.ColorName(name)
  return "|c" .. ns.ClassColor(name) .. ns.Name(name) .. "|r"
end

----------------------------------------------------------------------
-- The Order's ranks, read from in-game guild rank names (see Rules.lua for the ladder).
----------------------------------------------------------------------
-- The ladder key for a member ("pilgrim" ... "high"). The guild master is always the High Clerist.
function ns.RankKey(name)
  local info = ns.roster[ns.Name(name)]
  if not info then return nil end
  if info.rankIndex == 0 then return "high" end
  return ns.Rules.RankKeyFromName(info.rankName) or "pilgrim"
end

function ns.RankStep(name)
  local key = ns.RankKey(name)
  return key and ns.Rules.RANK_STEP[key] or 0
end

function ns.IsHighClerist(name)
  local info = ns.roster[ns.Name(name)]
  return info ~= nil and info.rankIndex == 0
end

-- Officers: High Clerist, Seneschal, Preceptors, Bannerets.
function ns.IsOfficer(name)
  local key = ns.RankKey(name)
  return key ~= nil and ns.Rules.RANKS[ns.Rules.RANK_STEP[key]].officer == true
end

-- May rule on vows and set penance: officers and the Inquisitor.
function ns.CanJudge(name)
  if ns.IsOfficer(name) then return true end
  return ns.Data and ns.Data.HoldsOffice(name, "chaplain") or false
end

-- The Confessor (office key "hospitaller") receives confessions and guides the penitent: rules on
-- confessed breaches, absolves those whose penance is done, and sets a penitent's standing vow.
function ns.IsConfessor(name)
  return ns.Data and ns.Data.HoldsOffice(name, "hospitaller") or false
end
-- May hear confessions and absolve: judges and the Confessor.
function ns.CanShrive(name) return ns.CanJudge(name) or ns.IsConfessor(name) end

function ns.IAmOfficer() return ns.IsOfficer(ns.PlayerName()) end
function ns.ICanShrive() return ns.CanShrive(ns.PlayerName()) end
function ns.ICanJudge() return ns.CanJudge(ns.PlayerName()) end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local frame = CreateFrame("Frame")
local handlers = {}

function ns.RegisterEvent(event, fn)
  if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid(event) then return false end
  if not pcall(frame.RegisterEvent, frame, event) then return false end
  handlers[event] = handlers[event] or {}
  table.insert(handlers[event], fn)
  return true
end

frame:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event] or {}) do
    local ok, err = pcall(fn, ...)
    if not ok then ns.Report(event, err) end
  end
end)

local function requestRoster()
  if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
  elseif GuildRoster then GuildRoster() end
end
ns.RequestRoster = requestRoster

ns.RegisterEvent("ADDON_LOADED", function(name)
  if name == ADDON then ns.InitDB() end
end)

ns.RegisterEvent("PLAYER_LOGIN", function()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(ns.PREFIX) end
  requestRoster()
  if C_Timer then C_Timer.NewTicker(60, requestRoster) end
end)

local rosterPending = false
ns.RegisterEvent("GUILD_ROSTER_UPDATE", function()
  if rosterPending then return end
  rosterPending = true
  local function run()
    rosterPending = false
    ns.RefreshRoster()
    if ns.Data then ns.Data.EnsureGuild() end
  end
  if C_Timer then C_Timer.After(0.5, run) else run() end
end)
ns.RegisterEvent("PLAYER_GUILD_UPDATE", requestRoster)

----------------------------------------------------------------------
-- Raid-warning style notice in the middle of the screen
----------------------------------------------------------------------
-- Play one of the Order's sounds (Rules.SOUNDS), trying each file until the game accepts one.
function ns.Sound(kind, force)
  if not force and not (ns.settings and ns.settings.sounds) then return end
  local def = ns.Rules and ns.Rules.SOUNDS[kind]
  if not def then return end
  for _, id in ipairs(def.ids or {}) do
    if PlaySoundFile then
      local ok, willPlay, handle = pcall(PlaySoundFile, id, "Master")
      if ok and willPlay then
        if def.secs and handle and StopSound and C_Timer then
          C_Timer.After(def.secs, function() pcall(StopSound, handle, 1500) end)
        end
        return true
      end
    end
  end
  if def.kit and SOUNDKIT and SOUNDKIT[def.kit] and PlaySound then pcall(PlaySound, SOUNDKIT[def.kit], "Master") end
end

function ns.Announce(text, r, g, b, sound)
  if RaidNotice_AddMessage and RaidWarningFrame then
    RaidNotice_AddMessage(RaidWarningFrame, text, { r = r or 1, g = g or 0.82, b = b or 0.45 })
  end
  ns.Print(text)
  if sound then ns.Sound(sound) end
end

----------------------------------------------------------------------
-- Slash commands
----------------------------------------------------------------------
SLASH_SHIELDSHARD1 = "/shard"
SLASH_SHIELDSHARD2 = "/shieldshard"
SLASH_SHIELDSHARD3 = "/kotr"
SlashCmdList.SHIELDSHARD = function(msg)
  msg = ns.Trim(msg or "")
  local cmd, rest = msg:match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  if cmd == "" or cmd == "show" then
    if ns.UI then ns.UI.Toggle() end
  elseif cmd == "vows" then
    if ns.Vows then ns.Vows.PrintMine() end
  elseif cmd == "confess" then
    if ns.Data.Ready() then ns.UI.Confession() else ns.UI.Toggle() end
  elseif cmd == "debt" then
    local ok, err = ns.War.DeclareDebtByHand(rest)
    if not ok and err then ns.Print(err) end
  elseif cmd == "sync" then
    ns.Comm.FullSync()
    ns.Print("Asking the Order for every record. Anything missing arrives within a minute or two.")
  elseif cmd == "status" then
    local me = ns.PlayerName()
    local info = ns.roster[me]
    ns.Print("You are " .. tostring(me) .. ", " .. (info and (tostring(info.rankName) .. " (" .. tostring(ns.RankKey(me)) .. ")") or "not found on the roster")
      .. ". Officer: " .. (ns.IAmOfficer() and "yes" or "no") .. ". May judge: " .. (ns.ICanJudge() and "yes" or "no") .. ".")
    ns.Print("Data " .. (ns.Data.Ready() and "ready" or "NOT ready") .. ", " .. #ns.rosterList .. " on the roster, "
      .. ns.Comm.PeerCount() .. " brothers and sisters heard from with the shard.")
  elseif cmd == "pins" then
    ns.Shrines.PinReport()
  elseif cmd == "declare" then
    local ok, err = ns.War.Declare()
    if not ok and err then ns.Print(err) end
  elseif cmd == "vigil" then
    if rest:lower() == "stop" then ns.Rites.Leave()
    else
      local ok, err = ns.Shrines.Begin()
      if not ok and err then ns.Print(err) end
    end
  elseif cmd == "sign" then
    if rest == "" then ns.UI.SignsDialog()
    else
      local ok, days = ns.Signs.Leave(rest)
      ns.Print(ok and ("Your sign stands for " .. days .. (days == 1 and " day." or " days.")) or days)
    end
  elseif cmd == "craft" or cmd == "crafts" then
    if ns.Data.Ready() then ns.UI.OpenCrafts(rest) else ns.UI.Toggle() end
  elseif cmd == "writ" then
    if ns.Data.Ready() then ns.UI.OpenWrit() else ns.UI.Toggle() end
  elseif cmd == "pages" or cmd == "page" then
    if ns.Data.Ready() then ns.UI.OpenPages() else ns.UI.Toggle() end
  elseif cmd == "ride" then
    if ns.Data.Ready() then ns.UI.PostRide(rest) else ns.UI.Toggle() end
  elseif cmd == "story" then
    if ns.Data.Ready() then ns.UI.OpenStory() else ns.UI.Toggle() end
  elseif cmd == "mystory" then
    if ns.Data.Ready() then ns.UI.StoryDialog() else ns.UI.Toggle() end
  elseif cmd == "arms" then
    ns.UI.Toggle(true); ns.UI.SelectTab("arms")
  elseif cmd == "practice" then
    if ns.practice then ns.Practice.Stop() else ns.UI.Toggle(true); ns.UI.SelectTab("practice") end
  elseif cmd == "honor" then
    for key, x in pairs(ns.Honor.Holders()) do ns.Print(x.h.text .. ": " .. x.name .. " (" .. x.n .. " " .. x.h.desc .. ")") end
  elseif cmd == "sounds" then
    local list = {}
    for k, d in pairs(ns.Rules.SOUNDS) do list[#list + 1] = { k = k, d = d } end
    table.sort(list, function(a, b) return a.k < b.k end)
    for i, e in ipairs(list) do
      C_Timer.After((i - 1) * 5, function() ns.Print("Playing " .. e.d.name); ns.Sound(e.k, true) end)
    end
  elseif cmd == "grant" then
    local amount, who = rest:match("^(%-?%d+)%s*(.-)$")
    who = (who and who ~= "") and who or ns.PlayerName()
    local ok, err = ns.Grace.Grant(who, amount, "by /shard grant")
    ns.Print(ok and ("Granted " .. amount .. " Grace to " .. ns.Name(who) .. ".") or (err or "Usage: /shard grant 100 [First Surname]"))
  elseif cmd == "floor" then
    local amount, who = rest:match("^(%d+)%s*(.-)$")
    who = (who and who ~= "") and who or ns.PlayerName()
    local ok, err = ns.Grace.SetFloor(who, amount, "by /shard floor")
    if ok then
      ns.Print(tonumber(amount) == 0 and ("Lifted " .. ns.Name(who) .. "'s Grace floor.") or
        ("Set " .. ns.Name(who) .. "'s Grace floor at " .. amount .. "."))
    else ns.Print(err or "Usage: /shard floor 40 [First Surname]  (0 lifts it)") end
  elseif cmd == "record" then
    local who = rest ~= "" and rest or (UnitExists("target") and UnitIsPlayer("target") and GetUnitName("target", true)) or nil
    if not who then ns.UI.ServiceRecord(ns.PlayerName())
    else
      local found
      for _, n in ipairs(ns.rosterList) do
        if ns.SameName(n, who) or ns.Short(n):lower() == who:lower() then found = n; break end
      end
      if not found then ns.Print(who .. " is not on the roster.")
      else ns.UI.ServiceRecord(found) end -- members who aren't officers see only the public part
    end
  elseif cmd == "pray" then
    local ok, err = ns.Rites.OpenOath()
    if not ok and err then ns.Print(err) end
  elseif cmd == "sync" then
    local h, st = ns.Comm.health, ns.Comm.stats
    ns.Print("Sync: " .. st.sent .. " messages sent, " .. st.received .. " received, " .. ns.Comm.QueueLength() .. " waiting. " ..
      ns.Comm.PeerCount() .. " brothers and sisters heard from.")
    ns.Print("Guild messages heard back from the server: " .. h.echoes .. (h.lastEcho and (", the last " .. math.floor(GetTime() - h.lastEcho) .. " s ago") or "") ..
      ". " .. (h.lost and "|cffd09050Not getting through: sending slowly.|r" or (h.misses > 0 and (h.misses .. " not yet heard back.") or "Getting through.")))
  elseif cmd == "kills" then
    local d = ns.War.Diag()
    ns.Print("Honor messages: " .. d.honorMsgs .. " (" .. d.named .. " naming the victim). \"You have slain\" lines: " .. d.slainMsgs ..
      ". Kill-count rises: " .. d.counts .. " (" .. d.matched .. " matched to a foe seen dying, " .. d.fromTarget ..
      " to your last Horde target). Horde players seen dying: " .. d.seenDying .. ". Your killing blows: " .. (d.blows or 0) ..
      ". Counted without a name: " .. (d.unnamed or 0) .. ". Kills you were only near (no credit): " .. (d.bystander or 0) ..
      ". In a battleground or dungeon, unnamed: " .. (d.inside or 0) .. ".")
    if d.honorText then ns.Print("The last honor message: \"" .. d.honorText .. "\"") end
    if d.honorHidden then ns.Print("Honor messages the game hid: " .. d.honorHidden .. ".") end
    local HOW = { matched = "seen to fall", fromTarget = "your last target", blow = "your killing blow", unnamed = "counted, no name",
      near = "you weren't fighting: no credit", inside = "in a battleground or dungeon, no name" }
    for i, k in ipairs(ns.char.killLog or {}) do
      if i <= 8 then ns.Print("Honorable kill, " .. ns.Ago(k.at) .. ": " .. (k.name and (k.name .. ", ") or "") .. (HOW[k.how] or k.how) .. ".") end
    end
    for _, k in ipairs(ns.char.lastKills or {}) do
      ns.Print(k.name .. (k.level and (" (level " .. k.level .. ")") or "") .. (k.honorable and ", honorable" or "") ..
        (k.mine and ", by your hand" or "") .. ", " .. ns.Ago(k.at))
    end
  elseif cmd == "errors" then
    local list = ns.char and ns.char.errors or ns.errors
    if rest:lower() == "clear" then
      if ns.char then ns.char.errors = {} end
      ns.Print("The list of faults is cleared.")
    elseif #list == 0 then ns.Print("No faults recorded.")
    else
      for _, e in ipairs(list) do
        ns.Print(e.text .. "  (" .. tostring(e.version) .. ", " .. (e.n or 1) .. "x, " .. ns.Ago(e.at) .. ")")
      end
      ns.Print("/shard errors clear empties the list.")
    end
  elseif cmd == "debug" then
    ns.debug = not ns.debug
    ns.Print("debug " .. (ns.debug and "on" or "off"))
  else
    ns.Print("/shard  - open the Shieldshard")
    ns.Print("/shard vows  - your vows in chat")
    ns.Print("/shard confess  - confess, under the seal")
    ns.Print("/shard debt First Surname  - declare a Blood Debt on the Horde player who slew you")
    ns.Print("/shard sign Horde at the bridge  - leave a road sign where you stand")
    ns.Print("/shard craft bronze axe  - who in the Order can make it")
    ns.Print("/shard writ  - the writ that stands today")
    ns.Print("/shard pages  - the hidden pages of our story")
    ns.Print("/shard ride Patrol, Hillsbrad  - post a ride for others to join")
    ns.Print("/shard story  - the story the Order is living now")
    ns.Print("/shard mystory  - write who you were before the road")
    ns.Print("/shard arms  - choose your arms")
    ns.Print("/shard practice  - try everything among made-up members")
    ns.Print("/shard honor  - who holds each title")
    ns.Print("/shard sync  - ask the Order for every record")
    ns.Print("/shard status  - who the shard thinks you are")
    ns.Print("/shard kills  - your last kills and how the shard noticed them")
    ns.Print("/shard sync  - whether your shard's messages are getting through")
    ns.Print("/shard errors  - anything in the shard that failed")
    ns.Print("/shard pins  - with the world map open: what the shrine pins see")
    ns.Print("/shard declare  - at a consecrated shrine, swear an honorable foe falls by your hand within " .. ns.Rules.DECLARE_MINUTES .. " minutes")
    ns.Print("/shard sounds  - hear each of the Order's sounds")
    ns.Print("/shard pray  - kneel and speak the Oath, line by line")
    ns.Print("/shard record [name]  - a Service Record (your target's, a member's, or your own); officers see the full record and promotion checklist")
    if ns.IsHighClerist(ns.PlayerName()) then ns.Print("/shard grant 100 [First Surname]  - High Clerist: grant Grace (yourself if no name)") end
    if ns.IsHighClerist(ns.PlayerName()) then ns.Print("/shard floor 40 [First Surname]  - High Clerist: Grace won't fade below this (0 lifts it)") end
    ns.Print("/shard vigil  - begin the rite of the wayshrine you stand at (/shard vigil stop to leave it)")
  end
end
