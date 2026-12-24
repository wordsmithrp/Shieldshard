-- Shieldshard: the board. The day's writ, what is posted, and the wayshrines, on one page.
local ADDON, ns = ...
local UI, R, Goals, Writs = ns.UI, ns.Rules, ns.Goals, ns.Writs

local GREY, GOLD, GREEN, PALE = "|cff8a8a8a", "|cffe8d27a", "|cff8fd16b", "|cffd8d0b8"
UI.STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12|t "
local function me() return ns.PlayerName() end
local function tell(ok, why) if not ok and why then ns.Print(why) end UI.Refresh() end

-- A shrine's name, with a star if I hold its mark.
function UI.ShrineName(key, marks)
  marks = marks or ns.Fellowship.MarksOf(me())
  return (marks[key] and UI.STAR or "") .. (R.SHRINE[key] and R.SHRINE[key].name or "?")
end
-- How marks are earned, and how far I am.
function UI.MarkWords()
  return "A star marks a shrine whose pilgrim's mark you hold. Only the Oath earns one: say it at the shrine, to its end, while the lamp burns. " ..
    "The rite that lights a dark lamp holds the Oath, so it counts. You hold " .. ns.Fellowship.MarkTally(me()) .. "."
end

local function build(p)
  -- the writ
  local w = CreateFrame("Frame", nil, p, "BackdropTemplate")
  UI.Backdrop(w, true)
  w:SetPoint("TOPLEFT")
  w:SetPoint("TOPRIGHT")
  w:SetHeight(86)
  p.w = w
  w.kind = UI.Label(w, "Today's writ", "GameFontNormalSmall")
  w.kind:SetPoint("TOPLEFT", 12, -8)
  w.title = w:CreateFontString(nil, "OVERLAY")
  UI.Title(w.title, 17)
  w.title:SetPoint("TOPLEFT", 12, -21)
  w.title:SetWidth(680)
  w.title:SetJustifyH("LEFT")
  w.words = UI.Label(w, "", "GameFontHighlightSmall", 680)
  w.words:SetPoint("TOPLEFT", 12, -43)
  w.words:SetWordWrap(false)
  w.bar = CreateFrame("Frame", nil, w, "BackdropTemplate")
  UI.Backdrop(w.bar, true)
  w.bar:SetSize(420, 12)
  w.bar:SetPoint("TOPLEFT", 12, -64)
  w.fill = w.bar:CreateTexture(nil, "ARTWORK")
  w.fill:SetPoint("TOPLEFT", 2, -2)
  w.fill:SetPoint("BOTTOMLEFT", 2, 2)
  w.fill:SetColorTexture(0.72, 0.24, 0.18, 1)
  w.n = UI.Label(w, "", "GameFontHighlightSmall", 260)
  w.n:SetPoint("LEFT", w.bar, "RIGHT", 10, 0)
  w.read = UI.Button(w, "Read it", 130, 24, function() UI.SelectTab("writ") end)
  w.read:SetPoint("TOPRIGHT", -12, -14)
  w.write = UI.Button(w, "Write a writ", 130, 24, function() UI.WritMaker() end)
  w.write:SetPoint("TOPRIGHT", -12, -44)
  -- what is posted
  local l = UI.Label(p, "Musters, moots and rides", "GameFontNormal")
  l:SetPoint("TOPLEFT", 4, -96)
  p.board = UI.List(p, { { "Posted", 128 }, { "Where and when", 200 }, { "Answers", 90 } }, UI.OpenPosting, 34)
  p.board:SetPoint("TOPLEFT", 0, -114)
  p.board:SetPoint("BOTTOMLEFT", 0, 34)
  p.board:SetWidth(452)
  p.ride = UI.Button(p, "Ride Out", 96, 24, function() UI.PostRide() end)
  p.ride:SetPoint("BOTTOMLEFT", 0, 2)
  p.horn = UI.Button(p, "Sound the bell", 126, 24, function() UI.SoundDialog() end)
  p.horn:SetPoint("LEFT", p.ride, "RIGHT", 6, 0)
  p.clear = UI.Button(p, "Clear the board", 126, 24, function() UI.ClearBoard() end)
  p.clear:SetPoint("LEFT", p.horn, "RIGHT", 6, 0)
  -- the wayshrines
  local X = 464
  local s = UI.Label(p, "Wayshrines", "GameFontNormal")
  s:SetPoint("TOPLEFT", X + 4, -96)
  p.shrines = UI.List(p, { { "Shrine", 236 }, { "Its lamp", 124 } }, function(key) UI.ShrineDialog(key) end, 34)
  p.shrines:SetPoint("TOPLEFT", X, -114)
  p.shrines:SetPoint("BOTTOMRIGHT", 0, 122)
  p.marks = UI.Label(p, "", "GameFontHighlightSmall", 390)
  p.marks:SetPoint("TOPLEFT", p.shrines, "BOTTOMLEFT", 4, -6)
  p.here = UI.Label(p, "", "GameFontHighlightSmall", 390)
  p.here:SetPoint("BOTTOMLEFT", X + 4, 32)
  p.vigil = UI.Button(p, "Speak the rite", 112, 24, function() tell(ns.Shrines.Begin()) end)
  p.vigil:SetPoint("BOTTOMLEFT", X, 2)
  p.declare = UI.Button(p, "Declare", 76, 24, function() tell(ns.War.Declare()) end)
  p.declare:SetPoint("LEFT", p.vigil, "RIGHT", 5, 0)
  p.lore = UI.Button(p, "Its lore", 76, 24, function()
    local here = ns.Shrines.Here()
    if here and (ns.IAmOfficer() or ns.Shrines.State(here).active) then UI.ShrineLore(here) else ns.Print("Click a shrine to read its lore.") end
  end)
  p.lore:SetPoint("LEFT", p.declare, "RIGHT", 5, 0)
  p.new = UI.Button(p, "New shrine", 98, 24, function()
    UI.Form({ title = "Hallow a new shrine here", width = 460, input = "",
      text = "Name the shrine. It is made where you stand, active at once.\n|cff9a9a9aTo bring back one of the Rule's shrines you took down, use its exact name.|r",
      buttons = { { "Hallow", function(_, name)
        local ok, err = ns.Shrines.Create(name, ns.War.Zone())
        if not ok then ns.Print(err or "Could not make it."); return true end
        UI.Refresh()
      end }, { "Cancel" } } })
  end)
  p.new:SetPoint("LEFT", p.lore, "RIGHT", 5, 0)
end

-- Two lines to a row.
local function wrap(list) for _, r in ipairs(list.rows) do for _, c in ipairs(r.cells) do c:SetWordWrap(true) end end end

local function hereText()
  local r = ns.Rites.Active()
  if r and r.shrine then return "The rite at " .. R.SHRINE[r.shrine].name .. ": " .. r.i .. " of " .. #r.steps .. " lines spoken." end
  local here = ns.Shrines.Here()
  local st = here and ns.Shrines.State(here)
  local text = "You are not at a wayshrine."
  if st and (st.active or ns.IAmOfficer()) then
    text = "You stand at " .. R.SHRINE[here].name .. ". "
    if not st.active then text = text .. "It rests this season."
    elseif ns.War.RelicLost() and not st.desecrated then text = text .. "|cffd07060The Grail is in Horde hands: no shrine lights until it's home.|r"
    elseif st.desecrated then
      local can, why = ns.Shrines.CanCleanse()
      text = text .. (can and ("|cffd09050Desecrated.|r It takes two to cleanse it, an offering of " .. R.CLEANSE_GRACE .. " Grace from each.") or ("|cffd09050Desecrated.|r " .. why))
    elseif ns.Vows.IsPenitent(me()) then text = text .. "|cffd09050Under penance, your rite won't light it.|r"
    else text = text .. "The Rite of Lighting lights it." end
  end
  local _, dd = ns.War.ActiveDeclaration()
  if dd then text = text .. "\n" .. GOLD .. "Declared:|r " .. math.ceil((dd.till - ns.Now()) / 60) .. " minutes left for an honorable foe to fall by your hand." end
  return text
end

local function refresh(p)
  local w, writ = p.w, Writs.Now()
  if writ then
    local st = Goals.State(writ.g)
    w.title:SetText(Goals.Title(writ.g))
    w.words:SetText(writ.d.text ~= "" and writ.d.text or GREY .. "Sealed by " .. ns.Name(writ.d.by) .. ".|r")
    w.n:SetText((st.done and (GREEN .. "Answered.|r ") or "") .. Goals.Progress(writ.g, st.n) .. (st.done and "" or ("  " .. GREY .. ns.Left(writ.g.till) .. "|r")))
    w.fill:SetWidth(math.max(1, 416 * math.min(1, st.n / writ.g.count)))
    w.fill:SetShown(st.n > 0)
  else
    w.title:SetText("No writ stands today")
    w.words:SetText(GREY .. "The Marshal of the Road or the High Clerist seals one when the road needs something of us.|r")
    w.n:SetText("")
  end
  w.bar:SetShown(writ ~= nil)
  w.read:SetText(writ and "Read it" or "Writs gone by")
  w.write:SetShown(Writs.MayIssue(me()) and Writs.Blocked() == nil)

  local rows = {}
  for _, x in ipairs(UI.Board()) do
    local c = x.open and PALE or GREY
    rows[#rows + 1] = { data = x, cells = { (x.open and GOLD or GREY) .. x.name .. "|r\n" .. GREY .. ns.FormatDateTime(x.at) .. "|r", c .. x.text .. "|r", x.state } }
  end
  p.board:SetRows(rows, "The board is bare. Post a ride, or wait for the bell.")
  wrap(p.board)
  p.horn:SetShown(ns.Herald.MayCall(me(), "muster"))
  p.clear:SetShown(ns.IsHighClerist(me()))

  -- shrines at rest are for those who place them
  local officer, marks, list = ns.IAmOfficer(), ns.Fellowship.MarksOf(me()), {}
  for _, st in ipairs(ns.Shrines.All()) do
    if st.active or officer then
      list[#list + 1] = { data = st.key, on = st.active, cells = { (st.active and GOLD or GREY) .. UI.ShrineName(st.key, marks) .. "|r\n" .. GREY .. st.def.place .. "|r", UI.ShrineState(st) } }
    end
  end
  for i, r in ipairs(list) do r.i = i end
  table.sort(list, function(a, b) if a.on ~= b.on then return a.on end return a.i < b.i end)
  p.shrines:SetRows(list, "No shrine stands open this season.")
  wrap(p.shrines)
  p.marks:SetText(PALE .. UI.MarkWords() .. "|r")
  p.here:SetText(hereText())
  p.new:SetShown(ns.IsHighClerist(me()))
end
UI.PAGES.calls = { build, refresh }

----------------------------------------------------------------------
-- The common chest
----------------------------------------------------------------------
local function after(fn) C_Timer.After(0, fn) end
local T = ns.Treasury
local function gold(copper) return math.floor(copper / 10000) end
-- One line on how the chest stands, and one on what I have promised.
function UI.ChestWords()
  local c = T.Coffer()
  if not c then return GREY .. "No goal is set. The Almoner or the High Clerist sets one.|r" end
  local a, m = T.Almoner(), c.mine
  local s = "Toward " .. c.d.name .. ": " .. (c.full and GREEN or "") .. gold(c.got) .. " of " .. c.d.need .. " gold received" .. (c.full and "|r" or "") .. ", " .. c.promised .. " pledged."
  if m and gold(m.paid) >= m.n and m.paid > 0 then s = s .. "\n" .. GREEN .. "You have given " .. gold(m.paid) .. " gold. Well given.|r"
  elseif m and m.n > 0 then s = s .. "\n" .. PALE .. "You have pledged " .. m.n .. " gold and sent " .. gold(m.paid) .. ". Mail the rest to " .. (a or "the Almoner") .. ".|r"
  else s = s .. "\n" .. GREY .. "Pledge what you can, then mail it to " .. (a or "the Almoner") .. ". Your shard sees it sent.|r" end
  return s
end
function UI.ChestDialog()
  local c = T.Coffer()
  if not c then
    if T.KeepsChest(me()) then UI.NewCoffer() else UI.Info("The common chest", "No goal is set. The Almoner or the High Clerist sets one.") end
    return
  end
  local l = { UI.ChestWords(), "" }
  for i, p in ipairs(c.by) do
    if i <= 10 then l[#l + 1] = ns.ColorName(p.who) .. ": " .. gold(p.paid) .. " given" .. (p.n > gold(p.paid) and (GREY .. ", " .. p.n .. " pledged|r") or "") end
  end
  if #c.by > 10 then l[#l + 1] = GREY .. "and " .. (#c.by - 10) .. " more|r" end
  if #c.by == 0 then l[#l + 1] = GREY .. "No one has pledged yet.|r" end
  l[#l + 1] = "\nHow much gold do you pledge?"
  local buttons = { { "Pledge it", function(_, n) local ok, why = T.PledgeTithe(n); if not ok then ns.Print(why or "The shard would not write it."); return true end ns.Print("Pledged. Mail it to " .. (T.Almoner() or "the Almoner") .. " when you can."); UI.Refresh() end } }
  if T.KeepsChest(me()) then
    buttons[#buttons + 1] = { "Mark gold received", function() after(function()
      UI.Form({ title = "Gold received", width = 440, options = UI.MemberOptions(false), input = "", text = "For gold given by hand. Mailed gold marks itself.\nWho gave it, and how much?",
        buttons = { { "Mark it", function(who, n)
          n = tonumber(n)
          if not who or not n or n < 1 or n ~= math.floor(n) or n > R.COFFER_MOST then ns.Print("Choose who gave it, and a whole number of gold."); return true end
          T.PayTithe(n * 10000, who); UI.Refresh()
        end }, { "Cancel" } } })
    end) end }
    buttons[#buttons + 1] = { "Close the goal", function() after(function()
      UI.Confirm("Close \"" .. c.d.name .. "\"? What was given stays with the Almoner, and you may then set another.", function() T.CloseCoffer(); UI.Refresh() end, "Close it")
    end) end }
  end
  buttons[#buttons + 1] = { "Cancel" }
  UI.Form({ title = "The common chest", width = 560, input = tostring(c.mine and c.mine.n > 0 and c.mine.n or 5), text = table.concat(l, "\n"), buttons = buttons })
end
function UI.NewCoffer()
  UI.Form({ title = "A goal for the chest", width = 440, input = "", text = "What is the gold for? \"Tabards for our Wayfarers\"", buttons = { { "Next", function(_, name)
    if ns.Trim(name or "") == "" then return true end
    after(function()
      UI.Form({ title = name, width = 400, input = "50", text = "How much gold will it take?", buttons = { { "Open the chest", function(_, n)
        local ok, why = T.SetCoffer(name, n); if not ok then ns.Print(why); return true end UI.Refresh() end }, { "Cancel" } } })
    end)
  end }, { "Cancel" } } })
end

----------------------------------------------------------------------
-- Confession: a subject and what weighs on you
----------------------------------------------------------------------
function UI.Confession()
  local ear = ns.Seal.Ear()
  if not ear then UI.Info("Confession", "There is no one to hear you yet. The High Clerist appoints a Confessor."); return end
  UI.Editor({ title = "Confession", max = R.CONFESSION_MAX, label = "Confess", subject = "", text = "It goes under the seal, by whisper, to " .. ns.Name(ear) ..
    " alone. The Book says only that a penitent was heard. To confess a broken vow, choose it under Vows.",
    save = function(t, subject)
      local ok, why = ns.Seal.Confess(subject, t)
      if not ok then ns.Print(why); return true end
      ns.Print(ns.Online(why) and "You have confessed." or "You have confessed. " .. ns.Short(why) .. " will hear it when you are both in the world.")
      UI.Refresh()
    end })
end
function UI.HearConfession(key)
  local h = ns.char.heard and ns.char.heard[key]
  if not h then return end
  UI.Form({ title = h.subject, width = 560, input = "", text = GOLD .. h.who .. "|r  " .. GREY .. ns.Ago(h.at) .. "|r\n\n" .. h.text .. "\n\n" .. GREY .. "Absolve them, with a word if you have one. It is then let go, here and with them.|r",
    buttons = { { "Absolve", function(_, word) local ok, why = ns.Seal.Absolve(key, word); if not ok then ns.Print(why or "It is gone already."); return true end UI.Refresh() end }, { "Later" } } })
end
function UI.MottoDialog(x)
  UI.Form({ title = "A motto", width = 440, text = ns.ColorName(x.who) .. " asks to bear:\n\n" .. GOLD .. "\"" .. x.text .. "\"|r\n\nOnce approved it stands on their arms, and goes into the Book.",
    buttons = { { "Approve", function() local ok, why = ns.Arms.JudgeMotto(x.who, true); if not ok then ns.Print(why) end UI.Refresh() end },
      { "Ask for another", function() ns.Arms.JudgeMotto(x.who, false); UI.Refresh() end }, { "Later" } } })
end
