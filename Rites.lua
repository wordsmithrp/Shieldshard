-- Shieldshard: rites spoken aloud. One engine carries them all:
--   * the Oath, at Vespers and Compline, before a presider, or whenever a member wishes
--   * the Rite of Lighting: one member at a dark shrine
--   * the Rite of Cleansing: two members at a desecrated shrine, line and answer
--   * call and response: one leads, everyone who joins answers
-- The rite is its own timer: each line unlocks R.RITE_GATE seconds after the last (at Vespers
-- and Compline). The game lets an addon
-- speak in the world only on the player's own press, so every line is one press, and no one speaks for another.
-- Under the Vow of Silence every line becomes an emote, so prayer never breaks the vow.
-- Shards sharing a rite tell each other only which line was spoken, never what is said in chat.
local ADDON, ns = ...
local R = ns.Rules

local Rites = {}
ns.Rites = Rites

local win
-- the rite under way: { id, kind, title, note, steps, i, nextAt, gate, role, partner, mine, theirs, shrine, idle, done }
-- a step: { who = "L" | "S" | "B" | nil, text, how = "SAY" | "YELL" | "EMOTE", kneel, stand }
local rite
local hidden = false
local lastDone -- { id, n }: a rite just finished, for a partner whose word was lost

local function clock() return GetTime and GetTime() or ns.Now() end
function Rites.Active() return rite end
function Rites.IsOpen() return rite ~= nil end
local function silent() return ns.Vows and ns.Vows.Active and ns.Vows.Active("silence") and true or false end
Rites.Silent = silent

local function say(step)
  if ns.practice then if step.text then ns.Print("|cffb9a7e0(practice)|r " .. step.text) end return end
  if step.kneel and DoEmote then pcall(DoEmote, "KNEEL") end
  if step.stand and DoEmote then pcall(DoEmote, "STAND") end
  if not SendChatMessage or not step.text then return end
  if step.how == "EMOTE" then pcall(SendChatMessage, step.text, "EMOTE")
  elseif silent() then
    pcall(SendChatMessage, (step.how == "YELL" and "raises a silent cry: \"" or "silently prays: \"") .. step.text .. "\"", "EMOTE")
  else pcall(SendChatMessage, step.text, step.how or "SAY") end
end

-- The Oath in whole sentences. If the Oath is ever rewritten and the counts no longer fit, its lines as they are.
function Rites.OathSentences()
  local out, i = {}, 0
  for _, n in ipairs(R.OATH_SENTENCES) do
    if i + n > #R.OATH then return R.OATH end
    out[#out + 1] = table.concat(R.OATH, " ", i + 1, i + n):gsub(",$", ".")
    i = i + n
  end
  return i == #R.OATH and out or R.OATH
end

-- The Oath's lines, "May it be so", and the cry. `turns`: two voices trade the lines and share the ending.
-- `old`: line by line, for a rite shared with a shard from before 0.28.1.
local function oathSteps(steps, turns, old)
  for i, l in ipairs(old and R.OATH or Rites.OathSentences()) do
    steps[#steps + 1] = { text = l, who = turns and (i % 2 == 1 and "L" or "S") or nil }
  end
  return steps
end
local function ending(steps, both)
  steps[#steps + 1] = { text = R.AMEN, who = both and "B" or nil }
  steps[#steps + 1] = { text = R.WARCRY, how = "YELL", who = both and "B" or nil }
  return steps
end


function Rites.OathScript()
  local s = oathSteps({})
  ending(s)
  s[1].kneel = true
  return s
end

function Rites.VersesOf(key)
  local d = ns.Data.Get("shrines", key)
  if d and type(d.verses) == "table" and #d.verses > 0 then return d.verses end
  return R.VERSES[key] or R.VERSES.default
end

function Rites.LightingScript(key)
  local s = {}
  for _, v in ipairs(Rites.VersesOf(key)) do s[#s + 1] = { text = v } end
  s[1].kneel = true
  s[#s + 1] = { text = R.LIGHT_TURN }
  oathSteps(s)
  s[#s + 1] = { text = R.LIGHT_EMOTE, how = "EMOTE" }
  return ending(s)
end

-- `fell`: the leader is the one who fell here
function Rites.CleansingScript(slayer, fell, old)
  local s = {}
  slayer = slayer and slayer ~= "" and slayer or "the Horde"
  for _, l in ipairs(R.CLEANSING) do
    local text = (fell and l[3]) or l[2]
    s[#s + 1] = { who = l[1], text = (text:gsub("%%s", function() return slayer end)) }
  end
  s[1].kneel, s[2].kneel, s[9].stand, s[10].stand = true, true, true, true
  return ending(oathSteps(s, true, old), true)
end

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------
local WHO = { L = "|cffe8d27a", S = "|cff9fc4e8", B = "|cffffffff" }

function Rites.NextLabel()
  if not rite then return "" end
  if rite.waiting then
    if rite.role ~= "L" then return "Waiting for " .. ns.Short(rite.partner or rite.leader or "them") .. "..." end
    if rite.kind == "chorus" then return "Begin (" .. Rites.JoinedCount() .. " joined)" end
    return clock() >= rite.nextAt and "Ask again for a second" or "Waiting for a second..."
  end
  local step = rite.steps[rite.i + 1]
  if not step then return "It is done" end
  if step.who and step.who ~= "B" and step.who ~= rite.role then return ns.Short(rite.partner or "They") .. " speaks..." end
  if step.who == "B" and rite.mine then return "Waiting for " .. ns.Short(rite.partner or "them") .. "..." end
  local left = math.ceil(rite.nextAt - clock())
  if left > 0 then return "Next line in " .. left end
  local n = " (" .. (rite.i + 1) .. " of " .. #rite.steps .. ")"
  if rite.i == 0 and step.kneel then return "Kneel and begin" end
  if step.how == "YELL" then return "Cry aloud" .. n end
  if step.text == R.AMEN then return R.AMEN:gsub("%.$", "") .. n end
  return (step.who and "Answer" or "Speak the next line") .. n
end

-- May I press now?
function Rites.Ready()
  if not rite then return false end
  if rite.waiting then
    if rite.role ~= "L" then return false end
    if rite.kind == "chorus" then return Rites.JoinedCount() > 0 end
    return clock() >= rite.nextAt
  end
  local step = rite.steps[rite.i + 1]
  if not step then return false end
  if step.who and step.who ~= "B" and step.who ~= rite.role then return false end
  if step.who == "B" and rite.mine then return false end
  return clock() >= rite.nextAt
end

local function refresh()
  if not win or not rite then return end
  local out, n = {}, #rite.steps
  -- a long rite scrolls: the last lines spoken, and those to come
  local from = math.max(1, math.min(rite.i - 2, n - 11))
  for i = from, math.min(n, from + 11) do
    local st = rite.steps[i]
    local line = st.text or ""
    if st.how == "EMOTE" then line = "|cffc8a0e0* " .. ns.Short(ns.PlayerName()) .. " " .. line .. "|r" end
    if i <= rite.i then out[#out + 1] = "|cff707070" .. line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r"
    elseif i == rite.i + 1 then out[#out + 1] = "|cffffffff> |r" .. (WHO[st.who or ""] or "|cffffffff") .. line .. "|r"
    else out[#out + 1] = (st.who and WHO[st.who] or "|cffd8d0b8") .. line .. "|r" end
  end
  if rite.i + 1 <= n and from + 11 < n then out[#out + 1] = "|cff707070...|r" end
  win.title:SetText(rite.title or "The Oath")
  win.note:SetText(rite.note or "")
  win.body:SetText(table.concat(out, "\n"))
  win.silent:SetText(silent() and "|cff8a8a8aYou hold the Vow of Silence: you will pray silently, as emotes.|r" or "")
  win.speak:SetText(Rites.NextLabel())
  win.speak:SetEnabled(Rites.Ready())
  win:SetHeight(math.max(240, 130 + (win.note:GetStringHeight() or 0) + (win.body:GetStringHeight() or 0)))
end
Rites.Refresh = refresh

local function build()
  local f = CreateFrame("Frame", "ShieldshardPrayer", UIParent, "BackdropTemplate")
  ns.UI.Backdrop(f)
  f:SetSize(540, 300)
  f:SetPoint("TOP", 0, -120)
  f:SetFrameStrata("DIALOG")
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f.title = f:CreateFontString(nil, "OVERLAY")
  ns.UI.Title(f.title, 19)
  f.title:SetPoint("TOP", 0, -18)
  f.note = ns.UI.Label(f, "", "GameFontNormalSmall", 496)
  f.note:SetPoint("TOPLEFT", 22, -46)
  f.body = ns.UI.Label(f, "", "GameFontHighlight", 496)
  f.body:SetPoint("TOPLEFT", f.note, "BOTTOMLEFT", 0, -10)
  f.body:SetSpacing(4)
  f.silent = ns.UI.Label(f, "", "GameFontDisableSmall", 496)
  f.silent:SetPoint("BOTTOMLEFT", 22, 50)
  f.speak = ns.UI.Button(f, "", 280, 26, function() Rites.Step() end)
  f.speak:SetPoint("BOTTOMLEFT", 20, 18)
  f.later = ns.UI.Button(f, "Leave the rite", 130, 26, function() Rites.Leave() end)
  f.later:SetPoint("BOTTOMRIGHT", -20, 18)
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)
  close:SetScript("OnClick", function() Rites.Leave() end)
  local since = 0
  f:SetScript("OnUpdate", function(_, e)
    since = since + (e or 0)
    if since < 0.2 or not rite then return end
    since = 0
    f.speak:SetText(Rites.NextLabel())
    f.speak:SetEnabled(Rites.Ready())
  end)
  return f
end

local function show()
  win = win or build()
  refresh()
  if InCombatLockdown and InCombatLockdown() then hidden = true; return end
  hidden = false
  win:Show()
end

----------------------------------------------------------------------
-- Running a rite
----------------------------------------------------------------------
local function begin(r)
  r.i, r.nextAt, r.idle = 0, 0, clock()
  r.gate = r.gate or R.RITE_GATE
  r.id = r.id or ns.NewId()
  rite = r
  show()
  return r
end

local function close()
  rite, hidden = nil, false
  if win then win:Hide() end
  ns.Fire("DATA_CHANGED", "rite")
end

local function tell(msg, who)
  who = who or rite and rite.partner
  if who then msg.id = msg.id or rite.id; ns.Comm.ToNames(msg, { who }) end
end

-- The rite ends unfinished.
function Rites.Break(why, quiet)
  local r = rite
  if not r then return end
  if not quiet then
    if r.partner then tell({ op = "RX", why = why }) end
    if r.kind == "chorus" and r.role == "L" then
      local names = {}
      for n in pairs(r.joined) do names[#names + 1] = n end
      ns.Comm.ToNames({ op = "RX", id = r.id, why = why }, names)
    end
  end
  close()
  if r.shrine then ns.Announce("The rite at " .. R.SHRINE[r.shrine].name .. " is broken: " .. (why or "it was left") .. ".", 1, 0.6, 0.3, "warn")
  elseif r.kind ~= "oath" then ns.Print("The rite is broken: " .. (why or "it was left") .. ".") end
end

-- "Leave the rite"
function Rites.Leave()
  if not rite then if win then win:Hide() end return end
  if rite.kind == "oath" or (rite.kind == "chorus" and rite.role == "S") then return close() end
  Rites.Break(ns.Short(ns.PlayerName()) .. " left the rite")
end

local function finish()
  local r = rite
  lastDone = { id = r.id, n = #r.steps }
  close()
  if r.done then ns.Try("rite: " .. r.kind, r.done, r) end
  ns.Fire("PRAYED", r.title, r.kind, r.shrine)
end

local function advance()
  rite.i = rite.i + 1
  rite.mine, rite.theirs = nil, nil
  rite.nextAt, rite.idle = clock() + rite.gate, clock()
  if rite.i >= #rite.steps then finish() else refresh() end
end

-- One press: one line.
function Rites.Step()
  if not rite or (InCombatLockdown and InCombatLockdown()) then return false end
  if not Rites.Ready() then return false end
  if rite.waiting then if rite.kind == "chorus" then return Rites.BeginChorus() end return Rites.AskSecond() end
  if rite.kind == "chorus" and rite.role == "S" then return Rites.AnswerCall() end
  local step = rite.steps[rite.i + 1]
  say(step)
  local n = rite.i + 1
  if rite.partner then tell({ op = "RT", n = n }) end
  if rite.kind == "chorus" then Rites.SendCall(n) end
  if step.who == "B" then
    rite.mine, rite.idle, rite.sentAt = true, clock(), clock()
    if rite.theirs then advance() else refresh() end
  else
    rite.sentAt = clock()
    advance()
  end
  return true
end

-- My partner spoke line n.
ns.Comm.NEAR.RT = function(sender, msg)
  local n = tonumber(msg.n)
  if not n then return end
  if lastDone and msg.id == lastDone.id and not (rite and rite.id == msg.id) then
    -- I have finished and they haven't: my last word was lost
    if not msg.echo then ns.Comm.ToNames({ op = "RT", id = lastDone.id, n = lastDone.n, echo = true }, { sender }) end
    return
  end
  if not rite or rite.id ~= msg.id then return end
  if rite.kind == "chorus" then return Rites.HearCall(sender, n) end
  if not rite.partner or ns.NameKey(sender) ~= ns.NameKey(rite.partner) then return end
  if n > #rite.steps or n <= rite.i then return end
  -- a line of theirs was lost on the way: they could not be here without it, nor without mine
  while rite and n > rite.i + 1 do advance() end
  if not rite then return end
  local step = rite.steps[n]
  if step.who == "B" then
    rite.theirs, rite.idle = true, clock()
    if rite.mine then advance() else refresh() end
  elseif step.who ~= rite.role then advance() end
end

ns.Comm.NEAR.RX = function(sender, msg)
  if not rite or rite.id ~= msg.id then return end
  if rite.kind == "chorus" and rite.role == "L" then rite.joined[ns.Name(sender)] = nil; return refresh() end
  if ns.NameKey(sender) ~= ns.NameKey(rite.partner or rite.leader or "") then return end
  if msg.over then return close() end
  Rites.Break(ns.Clean(tostring(msg.why or "it was left"), 80), true)
end

-- Every second: still at the shrine, still two of us?
function Rites.Tick()
  local r = rite
  if not r then return end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return Rites.Break("you fell") end
  if r.shrine then
    local d = ns.Data.Get("shrines", r.shrine)
    local dist = d and ns.Shrines.Distance(ns.Shrines.Pos(), d.pos)
    if not dist or dist > R.SHRINE_RADIUS + 5 then return Rites.Break(ns.Short(ns.PlayerName()) .. " left the shrine") end
  end
  if r.partner and not ns.Online(r.partner) then return Rites.Break(ns.Short(r.partner) .. " is gone") end
  -- a fight is not idleness
  if InCombatLockdown and InCombatLockdown() then r.idle = clock(); return end
  if clock() - r.idle > R.RITE_IDLE then return Rites.Break("it was left too long") end
  -- say my last line again if my partner seems not to have heard it
  if r.partner and r.sentAt and clock() - r.sentAt > 12 and not Rites.Ready() then
    r.sentAt = clock()
    local n = r.mine and r.i + 1 or r.i
    if n > 0 then tell({ op = "RT", n = n }) end
  end
end

----------------------------------------------------------------------
-- The Oath and the hours of prayer
----------------------------------------------------------------------
function Rites.OpenOath(title, note, hour)
  if rite and rite.kind ~= "oath" then return false, "You are already in a rite." end
  hour = hour or ns.Deeds.CurrentHour()
  begin({ kind = "oath", title = title or "The Oath", note = note or "Kneel, and speak the Oath one line at a time.",
    steps = Rites.OathScript(), done = function() if hour then ns.Deeds.KeepHour(hour) end end })
  return true
end

-- The bells: at the start of each hour of prayer (or on login during one), once a day per hour.
function Rites.Bells()
  if not (ns.settings and ns.settings.prayerPrompt) or not ns.char then return end
  local hour = ns.Deeds and ns.Deeds.CurrentHour()
  if not hour or rite then return end
  if ns.practice then ns.Practice.Stop("The bells ring for " .. hour.name .. ".") end
  ns.char.prayerPrompted = ns.char.prayerPrompted or {}
  local k = date("%Y-%m-%d") .. hour.name
  if ns.char.prayerPrompted[k] then return end
  ns.char.prayerPrompted[k] = true
  local cutoff = date("%Y-%m-%d", ns.Now() - 7 * 86400)
  for key in pairs(ns.char.prayerPrompted) do
    if key:sub(1, 10) < cutoff then ns.char.prayerPrompted[key] = nil end
  end
  ns.Sound("bell")
  if C_Timer then C_Timer.After(3, function() ns.Sound("bell") end) end
  Rites.OpenOath(hour.name, "The bells ring for " .. hour.name .. ". Kneel where you stand and speak the Oath. "
    .. "Wherever you are, it is heard.", hour)
end

----------------------------------------------------------------------
-- The Rite of Lighting
----------------------------------------------------------------------
function Rites.Light(key)
  if rite then return false, "You are already in a rite." end
  local st = ns.Shrines.State(key)
  if not st.active then return false, st.def.name .. " is not among this season's shrines." end
  if st.desecrated then return Rites.Cleanse(key) end
  local me = ns.PlayerName()
  local note = "Kneel and speak. The shrine is lit on the last cry; stay near it until then."
  if ns.War.RelicLost() then note = "|cffd09050The Grail is in Horde hands: your rite earns Grace, but no shrine lights until it's home.|r"
  elseif ns.Vows.IsPenitent(me) then note = "|cffd09050You are under penance: your rite earns Grace, but it won't light the shrine.|r" end
  begin({ kind = "light", title = st.def.name, note = note, shrine = key, steps = Rites.LightingScript(key),
    done = function() ns.Shrines.Lit(key) end })
  return true
end

----------------------------------------------------------------------
-- The Rite of Cleansing: a leader and a second
----------------------------------------------------------------------
local offers = {} -- rites offered to me: id -> { from, sh, foe, fell, t }

function Rites.Cleanse(key)
  if rite then return false, "You are already in a rite." end
  local st = ns.Shrines.State(key)
  if not st.active or not st.desecrated then return false, st.def.name .. " needs no cleansing." end
  local can, why = ns.Shrines.CanCleanse()
  if not can then return false, why end
  local me = ns.PlayerName()
  local fell = ns.SameName(st.desecratedVictim or "", me)
  begin({ kind = "cleanse", title = "The Cleansing of " .. st.def.name, shrine = key, role = "L", waiting = true, foe = st.desecratedBy, fell = fell,
    steps = Rites.CleansingScript(st.desecratedBy, fell), done = function(r) ns.Shrines.Cleansed(key, r) end })
  return Rites.AskSecond()
end

-- Ask everyone near with the shard to stand as second.
function Rites.AskSecond()
  local names = ns.Comm.PeersNear()
  rite.nextAt, rite.idle = clock() + 15, clock()
  rite.note = "It takes two. Everyone with the shard in this zone is asked to stand as your second" ..
    (#names == 0 and ". |cffd09050The shard hears no one near.|r" or " (" .. #names .. " heard near).")
  ns.Comm.ToNames({ op = "RO", id = rite.id, k = "cleanse", sh = rite.shrine, f = rite.foe, me = rite.fell or nil, s = 2 }, names)
  refresh()
  return true
end

ns.Comm.NEAR.RO = function(sender, msg)
  if type(msg.id) ~= "string" or rite or not ns.Data.Ready() then return end
  if msg.k == "cleanse" then
    if ns.Shrines.Here() ~= msg.sh or type(msg.sh) ~= "string" then
      local def = R.SHRINE[msg.sh]
      if def then ns.Print(ns.Name(sender) .. " calls for a second to cleanse " .. def.name .. ". Go there, and they can ask again.") end
      return
    end
    offers[msg.id] = { from = ns.Name(sender), sh = msg.sh, foe = type(msg.f) == "string" and ns.Clean(msg.f, 80) or nil, fell = msg.me and true, old = msg.s ~= 2, t = clock() }
    if ns.UI and ns.UI.OfferRite then
      ns.UI.OfferRite("The Rite of Cleansing", ns.Name(sender) .. " kneels at " .. R.SHRINE[msg.sh].name ..
        " to cleanse it, and it takes two. Will you stand as second? You give " .. R.CLEANSE_GRACE .. " Grace, half the offering.",
        "I will stand", function() return Rites.Second(msg.id) end)
    end
  elseif msg.k == "chorus" and type(msg.name) == "string" then
    offers[msg.id] = { from = ns.Name(sender), name = ns.Clean(msg.name, 60), t = clock() }
    if ns.UI and ns.UI.OfferRite then
      ns.UI.OfferRite(ns.Clean(msg.name, 60), ns.Name(sender) .. " leads a rite of call and response. Will you answer?",
        "I will answer", function() return Rites.Join(msg.id) end)
    end
  end
end

-- I stand as second.
function Rites.Second(id)
  local o = offers[id]
  offers[id] = nil
  if not o or clock() - o.t > 120 then return false, "They are no longer waiting." end
  if rite then return false, "You are already in a rite." end
  local can, why = ns.Shrines.CanCleanse()
  if not can then return false, why end
  if ns.Shrines.Here() ~= o.sh then return false, "Come closer to the shrine." end
  begin({ kind = "cleanse", id = id, title = "The Cleansing of " .. R.SHRINE[o.sh].name, shrine = o.sh, role = "S", partner = o.from, waiting = true,
    note = "You stand as second to " .. o.from .. ". Your lines are blue.", steps = Rites.CleansingScript(o.foe, o.fell, o.old),
    done = function(r) ns.Shrines.Cleansed(o.sh, r) end })
  tell({ op = "RJ", s = 2 })
  return true
end

ns.Comm.NEAR.RJ = function(sender, msg)
  if not rite or rite.id ~= msg.id or rite.role ~= "L" then
    if type(msg.id) == "string" then ns.Comm.ToNames({ op = "RX", id = msg.id, why = "another stands as second" }, { sender }) end
    return
  end
  if rite.kind == "chorus" then
    rite.joined[ns.Name(sender)] = rite.joined[ns.Name(sender)] or 0
    if not rite.waiting then Rites.SendLines(sender) end
    return refresh()
  end
  if rite.partner and ns.NameKey(rite.partner) ~= ns.NameKey(sender) then
    return ns.Comm.ToNames({ op = "RX", id = msg.id, why = "another stands as second" }, { sender })
  end
  if msg.s ~= 2 then rite.steps = Rites.CleansingScript(rite.foe, rite.fell, true) end
  rite.partner, rite.waiting, rite.idle, rite.nextAt = ns.Name(sender), nil, clock(), 0
  rite.note = rite.partner .. " stands as your second. Your lines are gold, theirs blue, and the last two are spoken together."
  tell({ op = "RS" })
  refresh()
end

ns.Comm.NEAR.RS = function(sender, msg)
  if not rite or rite.id ~= msg.id or rite.role ~= "S" then return end
  if ns.NameKey(sender) ~= ns.NameKey(rite.partner or rite.leader or "") then return end
  if rite.kind == "chorus" then return Rites.TakeLines(msg) end
  rite.waiting, rite.idle = nil, clock()
  refresh()
end

----------------------------------------------------------------------
-- Call and response. The leader's shard calls; each who joined presses to answer. The next call unlocks on
-- time, whether or not everyone has answered, so one idle member can't stall it.
----------------------------------------------------------------------
-- Every rite the Order has: { key, name, lines = { { call, response } }, by }
function Rites.Liturgies()
  local out, seen = {}, {}
  for key, d in ns.Data.Each("liturgies") do
    if type(d.lines) == "table" and #d.lines > 0 then out[#out + 1] = { key = key, name = d.name, lines = d.lines, by = d.by }; seen[key] = true end
  end
  for _, l in ipairs(R.LITURGIES) do
    local gone = ns.Data.Raw("liturgies") and ns.Data.Raw("liturgies")[l.key]
    if not seen[l.key] and not gone then out[#out + 1] = l end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- "Who holds the road? / We hold it!" one pair to a line -> { { c, r } }
function Rites.ParseLines(text)
  local out = {}
  for line in tostring(text or ""):gmatch("[^\n]+") do
    local c, r = line:match("^(.-)%s+/%s+(.+)$")
    c, r = ns.Clean(c or line, 190), ns.Clean(r or "", 190)
    if c ~= "" and #out < 30 then out[#out + 1] = { c, r } end
  end
  return out
end
function Rites.WriteLines(lines)
  local out = {}
  for _, l in ipairs(lines or {}) do out[#out + 1] = l[1] .. (l[2] and l[2] ~= "" and (" / " .. l[2]) or "") end
  return table.concat(out, "\n")
end

function Rites.SaveLiturgy(key, name, text)
  if not ns.IsHighClerist(ns.PlayerName()) then return false, "The High Clerist writes the Order's rites." end
  name = ns.Clean(name or "", 60)
  local lines = Rites.ParseLines(text)
  if name == "" then return false, "Name the rite." end
  if #lines == 0 then return false, "Write at least one line: the call, a space, a slash, a space, the response." end
  return ns.Data.Put("liturgies", key or ns.NewId(), { name = name, lines = lines, by = ns.PlayerName(), at = ns.Now() })
end
function Rites.DropLiturgy(key)
  if not ns.IsHighClerist(ns.PlayerName()) then return false end
  if ns.Data.Get("liturgies", key) then return ns.Data.Delete("liturgies", key) end
  return ns.Data.Put("liturgies", key, { name = "-", lines = {}, by = ns.PlayerName(), at = ns.Now() }, true)
end

function Rites.JoinedCount()
  local n = 0
  for _ in pairs(rite and rite.joined or {}) do n = n + 1 end
  return n
end

local function chorusSteps(lines)
  local s = {}
  for _, l in ipairs(lines) do s[#s + 1] = { text = ns.Clean(tostring(l[1] or ""), 190), reply = ns.Clean(tostring(l[2] or ""), 190) } end
  s[#s + 1] = { text = R.AMEN, reply = R.AMEN }
  s[#s + 1] = { text = R.WARCRY, how = "YELL", reply = R.WARCRY }
  return s
end

function Rites.Lead(key)
  if rite then return false, "You are already in a rite." end
  local ok, why = ns.Grace.Unlocked(ns.PlayerName(), "rites")
  if not ok then return false, why end
  local lit
  for _, l in ipairs(Rites.Liturgies()) do if l.key == key then lit = l end end
  if not lit then return false, "No such rite." end
  local names = ns.Comm.PeersNear()
  begin({ kind = "chorus", role = "L", title = lit.name, waiting = true, joined = {}, answered = {}, lines = lit.lines, steps = chorusSteps(lit.lines),
    note = "You lead. " .. #names .. " with the shard in this zone " .. (#names == 1 and "is" or "are") .. " asked to join. Begin when they are with you.",
    done = Rites.ChorusDone })
  ns.Comm.ToNames({ op = "RO", id = rite.id, k = "chorus", name = lit.name }, names)
  return true
end

function Rites.Join(id)
  local o = offers[id]
  offers[id] = nil
  if not o or clock() - o.t > 300 then return false, "They are no longer waiting." end
  if rite then return false, "You are already in a rite." end
  begin({ kind = "chorus", id = id, role = "S", leader = o.from, title = o.name, waiting = true, steps = {}, heard = 0,
    note = o.from .. " leads. When they call, press to answer." })
  ns.Comm.ToNames({ op = "RJ", id = id }, { o.from })
  return true
end

function Rites.SendLines(to)
  local lines = {}
  for i, l in ipairs(rite.lines) do lines[i] = { l[1], l[2] } end
  ns.Comm.ToNames({ op = "RS", id = rite.id, l = lines, n = rite.i }, { to })
end

function Rites.BeginChorus()
  rite.waiting, rite.idle = nil, clock()
  rite.note = "You lead. Each call unlocks " .. R.RITE_GATE .. " seconds after the last."
  for n in pairs(rite.joined) do Rites.SendLines(n) end
  refresh()
  return true
end

function Rites.TakeLines(msg)
  if type(msg.l) ~= "table" then return end
  local lines = {}
  for i = 1, math.min(#msg.l, 30) do if type(msg.l[i]) == "table" then lines[#lines + 1] = msg.l[i] end end
  rite.steps = {}
  for _, s in ipairs(chorusSteps(lines)) do rite.steps[#rite.steps + 1] = { text = s.reply ~= "" and s.reply or "(listen)", how = s.how, who = "S", quiet = s.reply == "", call = s.text } end
  rite.waiting, rite.idle = nil, clock()
  rite.heard, rite.i = tonumber(msg.n) or 0, math.max(0, (tonumber(msg.n) or 0))
  rite.nextAt = math.huge -- until the leader calls
  if rite.i > #rite.steps then rite.i = #rite.steps end
  refresh()
end

function Rites.SendCall(n)
  local names = {}
  for name in pairs(rite.joined) do names[#names + 1] = name end
  table.sort(names)
  ns.Comm.ToNames({ op = "RT", id = rite.id, n = n }, names)
end

-- The leader called line n: my answer to it lights up (an answer I didn't give in time is passed over).
function Rites.HearCall(sender, n)
  if rite.role ~= "S" or ns.NameKey(sender) ~= ns.NameKey(rite.leader) or not rite.steps[n] or n <= rite.heard then return end
  rite.heard, rite.i, rite.idle = n, n - 1, clock()
  rite.note = rite.leader .. ": \"" .. (rite.steps[n].call or "") .. "\""
  rite.nextAt = rite.steps[n].quiet and math.huge or 0
  refresh()
  if n == #rite.steps and C_Timer then
    local id = rite.id
    C_Timer.After(20, function() if rite and rite.id == id then close() end end)
  end
end

function Rites.AnswerCall()
  local n = rite.i + 1
  say(rite.steps[n])
  ns.Comm.ToNames({ op = "RA", id = rite.id, n = n }, { rite.leader })
  rite.i, rite.nextAt, rite.idle = n, math.huge, clock()
  if n >= #rite.steps then close(); ns.Print("The rite is ended.") else refresh() end
  return true
end

ns.Comm.NEAR.RA = function(sender, msg)
  local r = rite and rite.id == msg.id and rite or Rites.closing and Rites.closing.id == msg.id and Rites.closing
  if not r or r.role ~= "L" or not r.joined or r.joined[ns.Name(sender)] == nil then return end
  r.answered[ns.Name(sender)] = true
end

-- The Book names who led and everyone who answered. The last answers get a few seconds to arrive.
function Rites.ChorusDone(r)
  Rites.closing = r
  local function write()
    if Rites.closing ~= r then return end
    Rites.closing = nil
    local names = {}
    for n in pairs(r.answered) do names[#names + 1] = n end
    table.sort(names)
    ns.Data.Chronicle("rite", ns.PlayerName() .. " led " .. r.title .. " in " .. ns.War.Zone() ..
      (#names > 0 and (", and " .. table.concat(names, ", ") .. " answered") or ", alone") .. ".")
  end
  if C_Timer then C_Timer.After(15, write) else write() end
end

----------------------------------------------------------------------
-- A fight puts the window away and keeps the place; it comes back when the fight ends.
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function() if rite and win and win:IsShown() then hidden = true; win:Hide() end end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function() if hidden and rite then show() end end)

ns.On("DATA_READY", function()
  if not C_Timer then return end
  C_Timer.NewTicker(15, function() ns.Try("Rites.Bells", Rites.Bells) end)
  C_Timer.NewTicker(1, function() ns.Try("Rites.Tick", Rites.Tick) end)
end)
