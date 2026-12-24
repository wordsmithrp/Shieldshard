-- Shieldshard: the board (musters, moots, rides), and the windows for rides and stories.
local ADDON, ns = ...
local UI, R, Rides = ns.UI, ns.Rules, ns.Rides

local GREY, GOLD, GREEN, RED = "|cff8a8a8a", "|cffe8d27a", "|cff8fd16b", "|cffb04a3a"
local function after(fn) C_Timer.After(0, fn) end
local function me() return ns.PlayerName() end
local function mine(d) return ns.NameKey(d.who) == ns.NameKey(me()) end

local function riderLine(key, d)
  local n = #Rides.Riders(key)
  return n .. " of " .. d.need
end

-- Everything standing on the board: { coll, key, at, open, name, text, state, who }
function UI.Board()
  local out = {}
  for _, x in ipairs(ns.Preside.Recent(14)) do
    if not x.d.cleared then
      local n, open = 0, ns.Preside.IsOpen(x.d) and true or false
      for _ in pairs(ns.Preside.Responses(x.key)) do n = n + 1 end
      out[#out + 1] = { coll = "sessions", key = x.key, at = x.d.at, open = open, name = R.SESSION[x.d.kind] and R.SESSION[x.d.kind].name or x.d.kind,
        text = x.d.text ~= "" and x.d.text or ("presided by " .. ns.Short(x.d.by)),
        state = open and (GREEN .. "open|r, " .. n) or (x.d.result or "closed"), done = not open }
    end
  end
  for _, c in ipairs(ns.Herald.Calls(14)) do
    if not c.d.cleared then
      local def, a = R.CALL[c.d.kind], ns.Herald.Answers(c.key)
      local s = Rides.CallState(c.d)
      local answers = def and def.asks and (#a.yes .. " yes, " .. #a.no .. " no") or ""
      out[#out + 1] = { coll = "calls", key = c.key, at = c.d.at, open = s == "open",
        name = def and def.name or c.d.kind,
        text = c.d.text or "", state = s == "credited" and (GREEN .. "credited|r") or answers,
        -- finished: nothing is lost by clearing it
        done = s == "credited" or (s == "past" and not (def and def.grace and #a.yes > 0)),
        owed = s ~= "credited" and def ~= nil and def.grace ~= nil and #a.yes > 0 }
    end
  end
  for _, x in ipairs(Rides.List()) do
    local open = Rides.IsOpen(x.d)
    local full = #Rides.Riders(x.key) >= x.d.need
    out[#out + 1] = { coll = "rides", key = x.key, at = x.d.at, open = open, name = "Ride Out: " .. ns.Short(x.d.who), text = x.d.text,
      state = riderLine(x.key, x.d) .. (open and (not ns.Online(x.d.who) and (GREY .. " away|r") or full and (GREY .. " full|r") or (GREEN .. " open|r")) or (GREY .. " gone|r")),
      done = not open }
  end
  table.sort(out, function(a, b)
    if a.open ~= b.open then return a.open end
    if a.at ~= b.at then return (a.at or 0) > (b.at or 0) end
    return a.key < b.key
  end)
  return out
end

function UI.OpenPosting(x)
  if x.coll == "sessions" then UI.SessionDialog(x.key) elseif x.coll == "rides" then UI.RideDialog(x.key) else UI.CallDialog(x.key) end
end

function UI.CallMoot()
    UI.Form({ title = "Call the Moot", width = 440, input = "", text = "Where and when does the Order gather?",
      buttons = { { "Call the Moot", function(_, t)
        local ok, err = ns.Herald.Call("moot", t)
        if not ok and err then ns.Print(err) end
      end }, { "Cancel" } } })
end

-- The High Clerist chooses what comes down. What is finished starts ticked.
function UI.ClearBoard()
  local opts, pre, by = {}, {}, {}
  for _, x in ipairs(UI.Board()) do
    if not (x.coll == "sessions" and x.open) then
      local id = x.coll .. ":" .. x.key
      by[id] = { x.coll, x.key }
      if x.done then pre[id] = true end
      opts[#opts + 1] = { GOLD .. x.name .. "|r " .. (x.text or "") .. (x.owed and ("  " .. RED .. "(attendance not credited)|r") or x.open and ("  " .. GREEN .. "(open)|r") or ""), id }
    end
  end
  if #opts == 0 then UI.Info("Clear the board", "Nothing to clear."); return end
  UI.Form({ title = "Clear the board", width = 580, options = opts, multi = true, default = pre,
    text = "Ticked postings come down from everyone's board, for good. Grace, attendance and the Book are untouched. Credit a call's attendance before you clear it: it can't be credited afterwards.",
    buttons = { { "Clear the ticked", function(set)
      local list = {}
      for id in pairs(set or {}) do if by[id] then list[#list + 1] = by[id] end end
      if #list == 0 then ns.Print("Tick what should come down."); return true end
      local n, why = Rides.Clear(list)
      ns.Print(why or (n .. (n == 1 and " posting" or " postings") .. " cleared from the board."))
      UI.Refresh()
    end }, { "Cancel" } } })
end

----------------------------------------------------------------------
-- Rides
----------------------------------------------------------------------
function UI.PostRide(text)
  local key = Rides.Mine()
  if key then UI.RideDialog(key); return end
  local opts = {}
  for _, n in ipairs(R.RIDE_SIZES) do
    opts[#opts + 1] = { n .. (n == 1 and " rider" or " riders") .. (n == 4 and (GREY .. "  (a full party)|r") or n > 4 and (GREY .. "  (a raid of " .. (n + 1) .. ")|r") or ""), n }
  end
  UI.Form({ title = "Ride Out", width = 460, options = opts, default = 4, input = text or "",
    text = "How many do you want beside you? Below, say where you ride and why: \"Patrol, Hillsbrad\" or \"Gnomeregan, need a key.\" It stands for " .. R.RIDE_HOURS .. " hours.",
    buttons = { { "Post it", function(n, t)
      local ok, why = Rides.Post(t, n)
      if not ok then ns.Print(why); return true end
      ns.Print("Your ride is on the board. You'll hear when someone signs on.")
      UI.Refresh()
    end }, { "Cancel" } } })
end

local function tellInvite(n, note)
  if n > 0 then ns.Print("Invited " .. n .. ".") end
  if note then ns.Print(note) elseif n == 0 then ns.Print("Everyone who signed on is already with you.") end
end

function UI.RideDialog(key)
  local d = ns.Data.Get("rides", key)
  if not d then return end
  local open, lead, my = Rides.IsOpen(d), mine(d), Rides.MyRole(key)
  local lines = { "|cffffffff" .. d.text .. "|r", GREY .. "Led by |r" .. ns.ColorName(d.who) .. GREY .. ", posted " .. ns.Ago(d.at) .. (ns.Online(d.who) and "" or ", now offline") .. "|r", "" }
  local riders = Rides.Riders(key)
  local by = {}
  for _, r in ipairs(riders) do
    by[r.role] = by[r.role] or {}
    table.insert(by[r.role], ns.ColorName(r.who) .. (not ns.Online(r.who) and (GREY .. " (offline)|r") or lead and Rides.InMyGroup(r.who) and (GREEN .. " (with you)|r") or ""))
  end
  lines[#lines + 1] = GOLD .. #riders .. " of " .. d.need .. " riders|r"
  for _, r in ipairs(R.ROLES) do lines[#lines + 1] = r.name .. ": " .. (by[r.key] and table.concat(by[r.key], ", ") or GREY .. "none yet|r") end
  if not open then lines[#lines + 1] = "\n" .. GREY .. "This ride has gone.|r" end
  local buttons = {}
  local function tell(ok, why, done)
    if not ok then ns.Print(why or "The shard would not do it.") elseif done then ns.Print(done) end
    UI.Refresh()
  end
  if open and lead then
    buttons[#buttons + 1] = { "Invite all", function() tellInvite(Rides.InviteAll(key)) return true end }
    buttons[#buttons + 1] = { "Close the ride", function() local ok, why = Rides.Close(key); tell(ok, why, "Your ride is closed.") end }
  elseif open then
    if my or #riders < d.need then
      for _, r in ipairs(R.ROLES) do
        if r.key ~= my then
          buttons[#buttons + 1] = { r.name, function()
            local ok, why = Rides.SignOn(key, r.key)
            tell(ok, why, "You ride with " .. ns.Name(d.who) .. ": " .. r.name .. ". They'll invite you.")
          end }
        end
      end
    end
    if my then
      lines[#lines + 1] = "\n" .. GREEN .. "You ride as " .. Rides.ROLE[my] .. ".|r"
      buttons[#buttons + 1] = { "Stand down", function() tell(Rides.StandDown(key), nil, "You have stood down.") end }
    elseif #riders < d.need then lines[#lines + 1] = "\nHow will you ride?"
    else lines[#lines + 1] = "\n" .. GREY .. "It is full.|r" end
    if ns.IAmOfficer() then buttons[#buttons + 1] = { "Take down", function() local ok, why = Rides.Close(key); tell(ok, why, "The ride is taken down.") end } end
  end
  buttons[#buttons + 1] = { (open and not lead and not my) and "Not now" or "Close" }
  UI.Form({ title = "Ride Out", width = 520, text = table.concat(lines, "\n"), buttons = buttons })
end

-- Someone signed on to my ride.
function UI.RiderDialog(key, who)
  local r = ns.Data.Get("riders", key .. "#" .. ns.NameKey(who))
  local d = ns.Data.Get("rides", key)
  if not r or not d then return end
  UI.Form({ title = "A rider", width = 420, text = ns.ColorName(who) .. " will ride with you as " .. Rides.ROLE[r.role] .. ".\n\n" .. GREY .. d.text .. " (" .. riderLine(key, d) .. ")|r",
    buttons = { { "Invite", function() tellInvite(Rides.Invite({ who })) end }, { "See the ride", function() after(function() UI.RideDialog(key) end) end }, { "Later" } } })
end

----------------------------------------------------------------------
-- Stories
----------------------------------------------------------------------
function UI.StoryDialog()
  UI.Editor({ title = "Before the Road", max = R.STORY_MAX, value = (Rides.StoryOf(me())) or "", label = "Save my story",
    text = "Who were you before you took up the shard? Everyone in the Order can read this on your record. Leave it empty to take it down.",
    save = function(t)
      local ok, why = Rides.SetStory(t)
      if not ok then ns.Print(why or "The shard could not save it."); return true end
      ns.Print(ns.Trim(t) == "" and "You have no story on your record." or "Your story is on your record. The Order's shards will have it within a quarter hour or so.")
    end })
end

-- The lines a record shows, for everyone.
function UI.StoryLines(name)
  local text, d = Rides.StoryOf(name)
  local own = ns.NameKey(name) == ns.NameKey(me())
  if text then return { "", GOLD .. "Before the Road|r", "|cfff0e8d0" .. text .. "|r" } end
  if own then return { "", GOLD .. "Before the Road|r", GREY .. (d and d.struck and "An officer struck your story. Speak with them, then write it anew." or "Your story isn't written yet. Press \"Write my story\" on your Service Record.") .. "|r" } end
  return { "", GOLD .. "Before the Road|r", GREY .. "They have not told their story.|r" }
end
function UI.StrikeStoryDialog(name)
  UI.Confirm("Strike " .. ns.Name(name) .. "'s story from their record? Everyone stops seeing it. They can write a new one.", function()
    local ok, why = Rides.StrikeStory(name)
    ns.Print(ok and "The story is struck." or why or "The shard would not do it.")
  end, "Strike it")
end
