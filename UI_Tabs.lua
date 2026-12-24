-- Shieldshard: the pages of the window that are lists of things and what can be done about them.
local ADDON, ns = ...
local UI, R, Arms = ns.UI, ns.Rules, ns.Arms

local GREY, GOLD, GREEN, RED, PALE, WARM = "|cff8a8a8a", "|cffe8d27a", "|cff8fd16b", "|cffd07060", "|cffd8d0b8", "|cffd09050"
local function me() return ns.PlayerName() end
local function after(fn) C_Timer.After(0, fn) end
local function tell(ok, why) if not ok and why then ns.Print(why) end UI.Refresh() end
local function rows(key, view) UI.PAGES[key] = { UI.BuildRows, function(p) p:Draw(view()) end } end
local function s(n, one, many) return n .. " " .. (n == 1 and one or many) end

----------------------------------------------------------------------
-- Service Record: overview
----------------------------------------------------------------------
-- What stands between a member and their next rank, and how their light holds.
local function ahead(name)
  local g = ns.Grace.Compute(name)
  local out = {}
  local floor = ns.Grace.BelowRank(name, g)
  if floor then out[#out + 1] = WARM .. "Your light wavers: " .. g.total .. " of the " .. floor .. " Grace a " .. R.RankName(ns.RankKey(name)) ..
    " keeps. You hold your rank, but can't spend Grace, stand sponsor or bear the Grail until you climb back.|r" end
  local leave = ns.Grace.OnLeave(name)
  local days = not floor and not leave and ns.Keeping.DaysLeft(name, 63)
  if leave then out[#out + 1] = "|cff9fc4e8On sabbatical until " .. ns.FormatDate(leave.till) .. ". Your Grace doesn't fade.|r"
  elseif days then out[#out + 1] = (days <= R.WARN_DAYS and WARM or GREY) .. "Were you to do nothing more, your light would waver in about " ..
    (days < 14 and s(days, "day", "days") or math.floor(days / 7) .. " weeks") .. ".|r" end
  local nr = ns.Grace.NextRank(name, g)
  if nr then
    out[#out + 1] = GOLD .. "Toward " .. nr.rank.name .. "|r" .. (nr.frozen and ("  " .. RED .. "(frozen while under penance)|r") or nr.ready and ("  " .. GREEN .. "ready: ask an officer|r") or "")
    for _, l in ipairs(nr.lines) do out[#out + 1] = (l.met and GREEN .. "+|r " or GREY .. "-|r ") .. l.text end
  elseif ns.IsOfficer(name) then out[#out + 1] = GREY .. "Officers are chosen; Grace is counsel only.|r" end
  local st = ns.Grace.NextStanding(name, g)
  if st then
    out[#out + 1] = GOLD .. "Toward " .. st.tier.name .. "|r"
    for _, l in ipairs(st.lines) do out[#out + 1] = (l.met and GREEN .. "+|r " or GREY .. "-|r ") .. l.text end
  end
  return out, g
end

UI.PAGES.mine = { function(p)
  p.arms = UI.ArmsView(p, 0.62)
  p.arms:SetPoint("TOPLEFT", -6, 4)
  p.change = UI.Button(p, "Change my arms", 150, 24, function() UI.SelectTab("arms") end)
  p.change:SetPoint("TOPLEFT", 108, -324)
  p.name = p:CreateFontString(nil, "OVERLAY")
  UI.Title(p.name, 21)
  p.name:SetPoint("TOPLEFT", 384, -2)
  p.name:SetWidth(470)
  p.name:SetJustifyH("LEFT")
  p.sub = UI.Label(p, "", "GameFontHighlight", 470)
  p.sub:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -4)
  p.text = UI.TextBox(p)
  p.text:SetPoint("TOPLEFT", 380, -64)
  p.text:SetPoint("BOTTOMRIGHT", 0, 34)
  local last
  for _, d in ipairs({ { "Take a vow", 96, function() UI.TakeVowDialog() end },
    { "Token of Favor", 122, function() UI.FavorDialog() end }, { "Write my story", 120, function() UI.StoryDialog() end }, { "Sabbatical", 96, function() UI.LeaveDialog() end },
    { "My full record", 118, function() UI.ServiceRecord(me()) end } }) do
    local b = UI.Button(p, d[1], d[2], 24, d[3])
    if last then b:SetPoint("LEFT", last, "RIGHT", 7, 0) else b:SetPoint("BOTTOMLEFT", 0, 2) end
    last = b
  end
end, function(p)
  local who = me()
  p.arms:Set(Arms.Of(who))
  p.name:SetText(ns.Fellowship.Styled(who))
  local out, g = ahead(who)
  local offices = ns.Data.OfficesOf(who)
  p.sub:SetText(R.RankName(ns.RankKey(who)) .. (#offices > 0 and (", " .. table.concat(offices, ", ")) or "") .. ".  " .. ns.Grace.STANDING_TEXT[ns.Grace.Standing(who, g)] ..
    (ns.IAmOfficer() and ("  " .. GREY .. "(Grace " .. g.total .. ", " .. g.earned .. " earned in all)|r") or ""))
  out[#out + 1] = ""
  out[#out + 1] = GOLD .. "Your vows|r"
  local any
  for _, v in ipairs(ns.Vows.Standing(who)) do any = true; out[#out + 1] = UI.VowLine(v) end
  if not any then out[#out + 1] = GREY .. "You hold no vows. A Sworn member holds at least one.|r" end
  out[#out + 1] = ""
  out[#out + 1] = GOLD .. "Lately|r"
  for _, l in ipairs(UI.DeedLines(who, g, false, 6)) do out[#out + 1] = (l:gsub("^  ", "")) end
  p.text:SetText(table.concat(out, "\n"))
end }

UI.PAGES.arms = { UI.BuildArms, UI.RefreshArms }

rows("vows", function()
  local list, waits = {}, {}
  for _, v in ipairs(ns.Vows.Standing(me())) do
    local st = ns.Vows.Status(v)
    local sym = Arms.BYVOW[v.d.vow]
    list[#list + 1] = { R.VOW[v.d.vow].name, UI.VowLine(v):gsub("^Vow of [^:]+: ", "") .. "\n" .. GREY .. R.VOW[v.d.vow].promise ..
      ((st == "held" and sym and not Arms.Won(me(), "vow:" .. v.d.vow) and (v.d.days or 0) >= R.VOW_SYMBOL_DAYS) and (" Kept to its end, it wins you the " .. Arms.SYMBOL[sym].name:lower() .. ".") or "") .. "|r",
      "Choices", function() UI.VowChoices(v) end, st ~= "held" }
  end
  for _, d in ipairs(R.VOWS) do
    local _, why = Arms.MayBear(me(), Arms.BYVOW[d.key])
    if why == "won" then waits[#waits + 1] = Arms.SYMBOL[Arms.BYVOW[d.key]].name:lower() .. " (" .. d.name .. ")" end
  end
  return { lead = "A vow is a promise before the Light, for a set time. Days under a vow so far: " .. Arms.VowDays(me()) .. "." .. (#waits > 0 and ("\n" .. PALE .. "Waiting until you take the vow again: " .. table.concat(waits, ", ") .. ".|r") or ""),
    rows = list, empty = "You hold no vow. A Sworn member holds at least one.", acts = { { "Take a vow", function() UI.TakeVowDialog() end } } }
end)

UI.PAGES.deeds = { function(p)
  p.text = UI.TextBox(p)
  p.text:SetPoint("TOPLEFT")
  p.text:SetPoint("BOTTOMRIGHT", 0, 34)
  p.copy = UI.Button(p, "Copy my record", 140, 24, function() UI.CopyBox("My deeds", (table.concat(UI.DeedLines(me(), ns.Grace.Compute(me()), false, 200), "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end)
  p.copy:SetPoint("BOTTOMLEFT", 0, 2)
end, function(p) p.text:SetText(GOLD .. "What the shard has witnessed of you|r\n" .. table.concat(UI.DeedLines(me(), ns.Grace.Compute(me()), ns.IAmOfficer(), 200), "\n")) end }

rows("bonds", function()
  local F, who, list = ns.Fellowship, me(), {}
  for _, h in ipairs(ns.Honor.Of(who)) do
    list[#list + 1] = { h.text, h.kind == "laurel" and "A laurel for life. Gold leaves on your arms." or h.kind == "title" and "A title held, until another surpasses you. Silver leaves on your arms." or "Awarded by the Order. Silver leaves on your arms.",
      "My titles", function() UI.MyTitles() end }
  end
  local sp, sib = F.SponsorOf(who), F.SiblingOf(who)
  list[#list + 1] = { "Sponsor", sp and ns.ColorName(sp) or GREY .. "none|r", "Bonds", function() UI.BondsDialog() end }
  list[#list + 1] = { "Shield-sibling", sib and ns.ColorName(sib) or GREY .. "none|r", "Bonds", function() UI.BondsDialog() end }
  local sq, kn = F.SquireOf(who), F.KnightOf(who)
  if kn then list[#list + 1] = { "Squire to", ns.ColorName(kn) } end
  if F.MayTakeSquire(who) then list[#list + 1] = { "Squire", sq and ns.ColorName(sq) or GREY .. "none|r", "Squire", function() UI.SquireDialog() end } end
  local marks = {}
  for key in pairs(F.MarksOf(who)) do if R.SHRINE[key] then marks[#marks + 1] = R.SHRINE[key].name end end
  table.sort(marks)
  list[#list + 1] = { "Pilgrim's marks", F.MarkTally(who) .. (#marks > 0 and ("\n" .. GREY .. table.concat(marks, ", ") .. "|r") or ""), "The board", function() UI.SelectTab("calls") end }
  return { lead = "Who stands with you, and what you are called.", rows = list, acts = { { "My titles", function() UI.MyTitles() end }, { "Bonds", function() UI.BondsDialog() end } } }
end)

----------------------------------------------------------------------
-- Actions: war, giving, prayer
----------------------------------------------------------------------
rows("war", function()
  local list, officer, hc = {}, ns.IAmOfficer(), ns.IsHighClerist(me())
  local rel = ns.War.Relic()
  local keeper = officer or ns.Data.HoldsOffice(me(), "relickeeper")
  local text = rel.state == "borne" and ("Borne by " .. ns.ColorName(rel.bearer) .. ". Each Grace they earn against the Horde falls on every other member too, " .. R.GRAIL_SHARE .. " a week at most. This week it has given you " .. ns.War.MyGrailLight() .. ".") or rel.state == "lost" and (RED .. "LOST|r, taken by " .. tostring(rel.takenBy) ..
    (rel.zone and (" in " .. rel.zone) or "") .. ". Slay them, or seek it where it fell.") or "Laid up in keeping. It gives nothing until someone bears it."
  local q = ns.War.GrailQuest()
  if q and q.zone then
    local function mark(row) return row and (GREEN .. "done|r by " .. ns.Short(row.who)) or GREY .. "not yet|r" end
    text = text .. "\nAn honorable kill in " .. q.zone .. ": " .. mark(q.kill) .. ".\nA run of " .. table.concat(q.dungeons or { "the nearest dungeon" }, " or ") .. " (" .. R.GRAIL_DUNGEON_MINUTES .. " minutes inside): " .. mark(q.dungeon) .. "."
  end
  list[1] = { "The Grail", text, keeper and "Pass it on" or nil, function() UI.OfficerAct("give") end, rel.state == "lost" }
  for _, d in ns.Data.Each("anathema") do
    list[#list + 1] = { "Anathema", RED .. (d.name or ("<" .. tostring(d.guild) .. ">")) .. "|r" .. (d.name and d.guild and (" <" .. d.guild .. ">") or "") .. (d.reason and d.reason ~= "" and (": " .. d.reason) or "") ..
      "  " .. GREY .. ns.FormatDate(d.at) .. "|r", nil, nil, true }
  end
  for _, e in ipairs(ns.War.OpenDebts()) do list[#list + 1] = { "Blood Debt", UI.DebtLine(e) .. " in " .. (e.d.zone or "?"), "Open", function() UI.DebtDialog(e.key) end, true } end
  for _, h in ipairs(ns.Treasury.Hunts()) do list[#list + 1] = { "The Hunt", "|cffff7050" .. h.d.foe .. "|r, called by " .. ns.Name(h.d.who) .. ", " .. ns.Left(h.d.till), nil, nil, true } end
  local road, worst = ns.Tally.Road()
  if #road > 0 then
    local l = {}
    for i, z in ipairs(road) do if i <= 6 then l[#l + 1] = z.zone .. " (" .. GREEN .. z.kills .. " slain|r, " .. RED .. z.falls .. " fallen|r)" end end
    list[#list + 1] = { "The road this week", table.concat(l, ", ") .. "." .. (worst and (" Worst in " .. worst.zone .. ".") or "") }
  end
  local ended = {}
  for _, e in ipairs(ns.War.RecentDebts(7)) do if e.how and #ended < 5 then ended[#ended + 1] = ns.Name(e.d.slayer) .. " for " .. ns.Name(e.d.victim) .. ": " .. e.how end end
  if #ended > 0 then list[#list + 1] = { "Debts ended", GREY .. table.concat(ended, "\n") .. "|r" } end
  return { lead = "What is owed, whom we hunt, and where the Grail rests.", rows = list,
    acts = { { "Declare a debt", function() UI.DeclareDebt() end }, { "Blood Debts", function() UI.DebtsDialog() end }, { "Road signs", function() UI.SignsDialog() end } } }
end)

rows("giving", function()
  local g = ns.Grace.Compute(me())
  local keep = math.max(ns.IAmOfficer() and ns.Grace.AutoFloor(me()) or ns.Grace.RankNeed(me()), g.hand or 0)
  local list = {}
  local coffer = ns.Treasury.Coffer()
  list[1] = { "The common chest", UI.ChestWords(), coffer and "Pledge a tithe" or ns.Treasury.KeepsChest(me()) and "Set a goal" or nil, function() UI.ChestDialog() end }
  list[#list + 1] = { "Offerings", "Set an intention, stand surety, call the Hunt, endow a feast, pledge a bounty.", "Choose", function() UI.OfferingsDialog() end }
  list[#list + 1] = { "Token of Favor", ns.Grace.FavorsGivenThisWeek() >= R.FAVOR_PER_WEEK and GREY .. "Given this week.|r" or "One to give this week, for a fine deed or scene.", "Give it", function() UI.FavorDialog() end }
  local open, nxt = 0, nil
  for _, u in ipairs(R.UNLOCKS) do if ns.Grace.Unlocked(me(), u.key) then open = open + 1 elseif not nxt or u.grace < nxt.grace then nxt = u end end
  list[#list + 1] = { "What Grace opens", open .. " of " .. #R.UNLOCKS .. " open to you." .. (nxt and (" Next: " .. nxt.name .. ", at " .. nxt.grace .. ".") or ""), "See all", function() UI.UnlocksDialog() end }
  local away = {}
  for _, n in ipairs(ns.rosterList) do local l = ns.Grace.OnLeave(n); if l then away[#away + 1] = ns.ColorName(n) .. ", until " .. ns.FormatDate(l.till) end end
  list[#list + 1] = { "On sabbatical", #away > 0 and table.concat(away, "\n") or GREY .. "Everyone is on the road.|r", "Take one", function() UI.LeaveDialog() end }
  return { lead = "Yours to give: " .. math.max(0, g.total - keep) .. " Grace above what your rank keeps.", rows = list, acts = { { "Make an offering", function() UI.OfferingsDialog() end } } }
end)

rows("prayer", function()
  local hour = ns.Deeds.CurrentHour()
  local next_
  if hour then next_ = GREEN .. hour.name .. " is ringing now.|r Kneel where you stand."
  else
    local h = GetGameTime and GetGameTime() or 12
    for _, x in ipairs(R.HOURS) do if h < x.hour and not next_ then next_ = x.name .. " rings in " .. s(x.hour - h, "hour", "hours") .. " or less." end end
    next_ = next_ or (R.HOURS[1].name .. " rings tomorrow.")
  end
  local confess = "Anything that weighs on you, broken vow or none. It goes under the seal to one person alone."
  for i, c in ipairs(ns.Seal.Mine()) do if i <= 3 then confess = confess .. "\n" .. GREY .. c.s.subject .. ", " .. ns.Ago(c.s.at) .. ": " .. (c.s.heard and "heard" or "waiting to be heard") .. "|r" end end
  local list = { { "Vespers and Compline", next_ .. "\n" .. GREY .. "Six and nine in the evening, by the server's clock, an hour each. Prayed anywhere in the world, they are heard.|r", hour and "Pray" or nil, function()
      local ok, why = ns.Rites.OpenOath(hour and hour.name, nil, hour); tell(ok, why) end, hour ~= nil },
    { "Confess", confess, "Confess", function() UI.Confession() end },
    { "The Oath", "Kneel and speak it, line by line, at any hour.", "Speak it", function() local ok, why = ns.Rites.OpenOath(); tell(ok, why) end },
    { "Call and response", s(#ns.Rites.Liturgies(), "rite", "rites") .. " to lead, with everyone near you to answer.", "Lead one", function() UI.RitesDialog() end } }
  return { lead = "The hours, the Oath, confession and the rites.", rows = list }
end)

----------------------------------------------------------------------
-- Roster: members
----------------------------------------------------------------------
local shown
UI.PAGES.roll = { function(p)
  p.list = UI.List(p, { { "Name", 150 }, { "Rank", 90 }, { "Standing", 100 }, { "Next rank", 110 } }, function(name) shown = name; UI.Refresh() end)
  p.list:SetPoint("TOPLEFT")
  p.list:SetPoint("BOTTOMLEFT", 0, 34)
  p.list:SetWidth(500)
  p.head = UI.Label(p, "", "GameFontHighlightSmall", 490)
  p.head:SetPoint("BOTTOMLEFT", 4, 8)
  p.arms = UI.ArmsView(p, 0.46)
  p.arms:SetPoint("TOPLEFT", 540, 0)
  p.name = p:CreateFontString(nil, "OVERLAY")
  UI.Title(p.name, 17)
  p.name:SetPoint("TOPLEFT", 512, -240)
  p.name:SetWidth(340)
  p.about = UI.TextBox(p)
  p.about:SetPoint("TOPLEFT", 508, -266)
  p.about:SetPoint("BOTTOMRIGHT", 0, 34)
  p.full = UI.Button(p, "Full record", 104, 24, function() if shown then UI.ServiceRecord(shown) end end)
  p.full:SetPoint("BOTTOMLEFT", 508, 2)
  p.whisper = UI.Button(p, "Whisper", 90, 24, function() if shown and ChatFrame_SendTell then pcall(ChatFrame_SendTell, shown) end end)
  p.whisper:SetPoint("LEFT", p.full, "RIGHT", 6, 0)
  p.honor = UI.Button(p, "Honor them", 110, 24, function() if shown then UI.GiveArmsDialog(shown) end end)
  p.honor:SetPoint("LEFT", p.whisper, "RIGHT", 6, 0)
end, function(p)
  local officer, list, ready = ns.IAmOfficer(), {}, 0
  if not shown or not ns.IsGuildmate(shown) then shown = me() end
  for _, n in ipairs(ns.rosterList) do
    local g = ns.Grace.Compute(n)
    local nr, away = ns.Grace.NextRank(n, g), ns.Grace.OnLeave(n)
    local good = officer and ns.Grace.LastGoodWeek(g)
    local ago = good and ns.Week() - good
    if nr and nr.ready then ready = ready + 1 end
    list[#list + 1] = { data = n, cells = { (ns.Online(n) and "|cff40ff40•|r " or "  ") .. ns.ColorName(n), R.RankName(ns.RankKey(n)), ns.Grace.STANDING_TEXT[ns.Grace.Standing(n, g)],
      away and ("|cff9fc4e8away to " .. ns.FormatDate(away.till) .. "|r") or officer and ns.Grace.BelowRank(n, g) and (WARM .. "wavering" .. (ago and (", good " .. ago .. "w ago") or "") .. "|r") or
        (nr and (nr.ready and (GREEN .. "ready|r") or nr.frozen and (RED .. "frozen|r") or GREY .. "not yet|r") or "") } }
  end
  p.list:SetRows(list, "Loading the roster...")
  p.head:SetText(officer and ready > 0 and (GREEN .. ready .. " ready for promotion.|r") or (#list .. " in the Order."))
  p.honor:SetShown(ns.IsHighClerist(me()))
  if not ns.IsGuildmate(shown) then return end
  p.whisper:SetShown(not ns.SameName(shown, me()) and not ns.practice)
  p.arms:Set(Arms.Of(shown))
  p.name:SetText(ns.Fellowship.Styled(shown))
  local out = { R.RankName(ns.RankKey(shown)) .. ".  " .. ns.Grace.STANDING_TEXT[ns.Grace.Standing(shown)] }
  local offices = ns.Data.OfficesOf(shown)
  if #offices > 0 then out[#out + 1] = GOLD .. table.concat(offices, ", ") .. "|r" end
  out[#out + 1] = UI.RecordLine(shown)
  for _, l in ipairs(UI.StoryLines(shown)) do out[#out + 1] = l end
  p.about:SetText(table.concat(out, "\n"))
end }

----------------------------------------------------------------------
-- Chronicles
----------------------------------------------------------------------
UI.PAGES.book = { function(p)
  p.text = UI.TextBox(p)
  p.text:SetPoint("TOPLEFT")
  p.text:SetPoint("BOTTOMRIGHT", 0, 34)
  p.discord = UI.Button(p, "Copy the week for Discord", 200, 24, function() UI.CopyBox("The Book of the Road", ns.Herald.DiscordText(7)) end)
  p.discord:SetPoint("BOTTOMLEFT", 0, 2)
end, function(p)
  local out, day = {}, nil
  for _, e in ipairs(ns.Data.BookEntries(250)) do
    local d = date("%B %d", e.at)
    if d ~= day then day = d; out[#out + 1] = (#out > 0 and "\n" or "") .. GOLD .. d:gsub(" 0", " ") .. "|r" end
    out[#out + 1] = GREY .. date("%H:%M", e.at) .. "|r  " .. (e.text or "")
  end
  if #out == 0 then out[1] = GREY .. "The Book of the Road is still blank. What the Order does will be written here.|r" end
  p.text:SetText(table.concat(out, "\n"))
end }

----------------------------------------------------------------------
-- Officer
----------------------------------------------------------------------
-- Everything waiting on me. Each is a row.
function UI.Waiting()
  local list, who = {}, me()
  local hc, officer, judge = ns.IsHighClerist(who), ns.IAmOfficer(), ns.ICanJudge()
  if ns.ICanShrive() then
    for _, v in ipairs(ns.Vows.Docket()) do
      local st = ns.Vows.Status(v)
      if judge or v.d.confessed or st == "penance" then
        list[#list + 1] = { st == "penance" and "Penance done" or v.d.confessed and "A confession" or "A vow in doubt", ns.ColorName(v.d.owner) .. ", the Vow of " .. R.VOW[v.d.vow].name, "Hear it", function() UI.CaseDialog(v) end, true }
      end
    end
  end
  for _, x in ipairs(ns.Seal.Heard()) do list[#list + 1] = { "A confession", ns.ColorName(x.s.who) .. ": " .. x.s.subject, "Hear it", function() UI.HearConfession(x.key) end, true } end
  if Arms.MayApprove(who) then for _, x in ipairs(Arms.MottosWaiting()) do list[#list + 1] = { "A motto", ns.ColorName(x.who) .. ": \"" .. x.text .. "\"", "Judge it", function() UI.MottoDialog(x) end, true } end end
  if ns.IsConfessor(who) or hc then
    for _, e in ipairs(ns.War.OpenDebts()) do if e.d.ask then list[#list + 1] = { "Release asked", ns.ColorName(e.d.victim) .. " would lay down the debt on " .. e.d.slayer, "Open", function() UI.DebtDialog(e.key) end, true } end end
  end
  if officer then
    for _, n in ipairs(ns.rosterList) do
      local nr = ns.Grace.NextRank(n)
      if nr and nr.ready then list[#list + 1] = { "Ready to rise", ns.ColorName(n) .. " has met what " .. nr.rank.name .. " asks. Promote them in the guild window.", "Their record", function() UI.ServiceRecord(n) end, true } end
    end
    for _, x in ipairs(UI.Board()) do if x.owed and not x.open then list[#list + 1] = { "Attendance owed", x.name .. ": " .. x.text, "Credit it", function() UI.OpenPosting(x) end, true } end end
    for _, q in ipairs(ns.Treasury.Questions()) do list[#list + 1] = { "A question for the Moot", q.d.text .. "  " .. GREY .. ns.Short(q.d.who or "") .. "|r", "Preside", function() UI.PresideDialog() end } end
  end
  if hc then
    for _, v in ipairs(ns.Treasury.Verses()) do list[#list + 1] = { "A verse offered", R.SHRINE[v.d.shrine].name .. ", by " .. ns.Short(v.d.who) .. ": " .. v.d.text, "Read it", function() UI.VersesDialog() end, true } end
    local n = 0
    for _, x in ipairs(UI.Board()) do if x.done then n = n + 1 end end
    if n > 0 then list[#list + 1] = { "The board", s(n, "posting is", "postings are") .. " finished", "Clear them", function() UI.ClearBoard() end } end
  end
  return list
end

rows("needs", function() return { lead = "What waits on you.", rows = UI.Waiting(), empty = "Nothing waits. The Order is at peace." } end)

rows("ocalls", function()
  local list, H = {}, ns.Herald
  if H.MayCall(me(), "muster") then list[#list + 1] = { "Sound the bell", "A muster, a Vigil Night, a feast or news. Everyone with the shard is told.", "Sound it", function() UI.SoundDialog() end } end
  if H.MayCall(me(), "moot") then list[#list + 1] = { "The Moot", "Gather the Order to talk.", "Call it", function() UI.CallMoot() end } end
  if ns.IAmOfficer() then list[#list + 1] = { "Preside", "A roll call, a vote or the Oath. Members answer from their own shard.", "Begin", function() UI.PresideDialog() end } end
  if ns.IsHighClerist(me()) then list[#list + 1] = { "The board", "Take down what is finished.", "Clear", function() UI.ClearBoard() end } end
  return { lead = "Call the Order together.", rows = list }
end)

rows("owar", function()
  local list, hc = {}, ns.IsHighClerist(me())
  if hc then
    list[1] = { "Declare Anathema", "A person or a whole guild, hunted by every shard.", "Declare", function() UI.OfficerAct("declare") end }
    list[2] = { "Lift an Anathema", "Mercy, or justice done.", "Lift", function() UI.OfficerAct("lift") end }
  end
  list[#list + 1] = { "The Grail", "Give it to a bearer.", "Give it", function() UI.OfficerAct("give") end }
  list[#list + 1] = { "The Grail", "Lay it up in keeping.", "Lay it up", function() UI.OfficerAct("keep"); UI.Refresh() end }
  list[#list + 1] = { "Wayshrines", "Place them, move them, choose which stand open.", "The board", function() UI.SelectTab("calls") end }
  return { lead = "Names, foes and the Grail.", rows = list }
end)

rows("offices", function()
  local list, hc = {}, ns.IsHighClerist(me())
  for _, o in ipairs(R.OFFICES) do
    local h = ns.Data.OfficeHolder(o.key)
    list[#list + 1] = { o.name, h and ns.ColorName(h) or GREY .. "vacant|r", hc and (h and "Change" or "Appoint") or nil, function() UI.OfficeDialog(o.key) end }
  end
  return { lead = "Whoever holds an office bears its band on their arms." .. (hc and "" or " The High Clerist appoints."), rows = list }
end)

----------------------------------------------------------------------
-- Settings and practice
----------------------------------------------------------------------
UI.PAGES.settings = { function(p)
  local y = -4
  local function check(text, key)
    local c = UI.Check(p, text, function() return ns.settings[key] end, function(v) ns.settings[key] = v
      if key == "minimapHidden" and ns.Minimap then ns.Minimap.Update() end end)
    c:SetPoint("TOPLEFT", 0, y)
    y = y - 25
  end
  check("Alert me when an Anathema is near or sighted", "anathemaAlerts")
  check("Alert me about Blood Debts", "debtAlerts")
  check("Play sounds with alerts", "sounds")
  check("Show Anathema and Blood Debts on tooltips", "tooltips")
  check("Hide the minimap button", "minimapHidden")
  check("Ring the bells for Vespers and Compline (a prayer window)", "prayerPrompt")
  check("Ask me when a guildmate posts a Ride Out", "ridePrompt")
  p.sounds = UI.Button(p, "Hear the sounds", 140, 24, function() SlashCmdList.SHIELDSHARD("sounds") end)
  p.sounds:SetPoint("TOPLEFT", 0, y - 12)
  p.about = UI.Label(p, "", "GameFontDisableSmall", 820)
  p.about:SetPoint("BOTTOMLEFT", 2, 6)
end, function(p)
  p.about:SetText("Shieldshard " .. ns.VERSION .. ". The shard records only game events tied to the Rule. It never reads or keeps your chat or whispers.")
end }

rows("practice", function()
  local P = ns.Practice
  if not P.On() then
    return { lead = "Try everything, as any rank, among made-up members. Your true record is set aside untouched, and nothing reaches the guild.", rows = {
      { "Practice", "The shard fills with a made-up Order: a campaign under way, a writ, rides, vows and cases. Your own unfinished tales come with you, as copies. It ends when a fight begins, or when you say.", "Begin", function()
        local ok, why = P.Start(); if not ok then ns.Print(why) else UI.SelectTab("mine") end end } } }
  end
  return { lead = "Practice. Nothing here is real, and nothing reaches the guild.", rows = {
    { "What is won", "Win or lose any supporter, symbol, flame or laurel, to see it on your arms.", "Choose", function()
      local opts, have = P.Unlocks()
      UI.Form({ title = "What is won", width = 460, options = opts, multi = true, default = have, text = "Tick what you would have won.", buttons = { { "So be it", function(set) P.SetUnlocks(set or {}); UI.Refresh() end }, { "Cancel" } } })
    end },
    { "Lend a hand", "A made-up member does a little of whatever the writ and the chapter ask.", "They lend a hand", function() P.LendHand(false) end },
    { "Lend a hand", "You do.", "I lend a hand", function() P.LendHand(true) end },
    { "Start over", "The made-up Order goes back to how it began.", "Start over", function() P.Reset() end },
    { "Leave", "Back to your true record.", "Leave practice", function() P.Stop() end } } }
end)
