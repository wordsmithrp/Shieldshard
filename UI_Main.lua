-- Shieldshard: the main window. Tabs: My Shard, The Book of the Road, The Roll, Inquisitor, Settings.
local ADDON, ns = ...

local UI = ns.UI
local R = ns.Rules
local main, current
local tabs, pages = {}, {}

local STATUS = {
  held = "|cffd8c79aheld|r", kept = "|cff8fd16bkept|r", awaiting = "|cffe0a040before the Inquisitor|r",
  penance = "|cffb04a3apenance|r", absolved = "|cff8fd16babsolved|r", cleared = "|cff8fd16bcleared|r",
}

local function vowLine(v)
  local def = R.VOW[v.d.vow]
  local s = ns.Vows.Status(v)
  local extra = ""
  if s == "held" then extra = v.d.standing and " (a penitent's standing vow, until Knight-Clerist)" or (" (" .. ns.Left(v.d.till) .. ")")
  elseif s == "penance" then extra = v.d.penanceDone and " (done, awaiting absolution)" or (v.ruling.penance and v.ruling.penance ~= "" and (": " .. v.ruling.penance) or "")
  elseif s == "awaiting" then extra = v.d.confessed and " (confessed)" or "" end
  return "Vow of " .. def.name .. (v.d.implicit and " (the Oath)" or "") .. ": " .. STATUS[s] .. extra
end

----------------------------------------------------------------------
-- My Shard
----------------------------------------------------------------------
local function shardColor(standing)
  if standing == "penitent" then return 0.25, 0.22, 0.22 end
  local tier = ns.Grace.StandingTier(standing)
  if tier then return tier.r, tier.g, tier.b end
  return 0.85, 0.8, 0.65
end

local function buildMine(p)
  p.icon = p:CreateTexture(nil, "ARTWORK")
  p.icon:SetSize(56, 56)
  p.icon:SetPoint("TOPLEFT", 6, -4)
  p.icon:SetTexture("Interface\\Icons\\INV_Shield_06")
  p.name = p:CreateFontString(nil, "OVERLAY")
  UI.Title(p.name, 20)
  p.name:SetPoint("TOPLEFT", p.icon, "TOPRIGHT", 12, -2)
  p.sub = UI.Label(p, "", "GameFontHighlight")
  p.sub:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -4)
  p.record = UI.Label(p, "", "GameFontHighlightSmall", 460)
  p.record:SetPoint("TOPLEFT", p.sub, "BOTTOMLEFT", 0, -3)
  p.next = UI.Label(p, "", "GameFontHighlightSmall", 500)
  p.next:SetPoint("TOPLEFT", p.icon, "BOTTOMLEFT", 0, -16)
  p.vows = UI.List(p, { { "Your vows (click one for its choices)", 520 } }, function(v) UI.VowChoices(v) end)
  p.vows:SetPoint("TOPLEFT", p.next, "BOTTOMLEFT", 0, -10)
  p.vows:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 34)
  local last
  for _, d in ipairs({ { "Take a vow", 92, function() UI.TakeVowDialog() end }, { "Confess", 72, function() UI.ConfessDialog() end },
    { "Token of Favor", 116, function() UI.FavorDialog() end }, { "Bonds", 64, function() UI.BondsDialog() end },
    { "My record", 82, function() UI.ServiceRecord(ns.PlayerName()) end }, { "Pilgrimage", 88, function() UI.LeaveDialog() end } }) do
    local b = UI.Button(p, d[1], d[2], 24, d[3])
    if last then b:SetPoint("LEFT", last, "RIGHT", 7, 0) else b:SetPoint("BOTTOMLEFT", 0, 2) end
    last = b
  end
end

local function refreshMine(p)
  local me = ns.PlayerName()
  local g = ns.Grace.Compute(me)
  local standing = ns.Grace.Standing(me, g)
  local r, gg, b = shardColor(standing)
  p.icon:SetVertexColor(r, gg, b)
  p.icon:SetDesaturated(standing == "penitent")
  p.name:SetText(ns.Fellowship.Styled(me))
  p.record:SetText(UI.RecordLine(me))
  local offices = ns.Data.OfficesOf(me)
  p.sub:SetText(R.RankName(ns.RankKey(me)) .. (#offices > 0 and (", " .. table.concat(offices, ", ")) or "") ..
    "    " .. ns.Grace.STANDING_TEXT[standing] .. (ns.IAmOfficer() and ("    |cff9a9a9a(Grace " .. g.total .. ", " .. g.earned .. " earned in all)|r") or ""))
  local nr = ns.Grace.NextRank(me, g)
  if nr then
    local lines = { "|cffe8d27aToward " .. nr.rank.name .. ":|r" .. (nr.frozen and "  |cffb04a3a(frozen while under penance)|r" or
      (nr.ready and "  |cff8fd16bready: ask an officer|r" or "")) }
    for _, l in ipairs(nr.lines) do lines[#lines + 1] = (l.met and "|cff8fd16b+|r " or "|cff8a8a8a-|r ") .. l.text end
    p.next:SetText(table.concat(lines, "\n"))
  else
    p.next:SetText(ns.IAmOfficer() and "Officers are chosen; Grace is counsel only." or "")
  end
  local floor = ns.Grace.BelowRank(me, g)
  if floor then
    local cur = p.next:GetText() or ""
    p.next:SetText("|cffd09050Your light wavers: " .. g.total .. " of the " .. floor .. " Grace a " .. R.RankName(ns.RankKey(me)) ..
      " keeps. You hold your rank, but can't spend Grace, stand sponsor or bear the Grail until you climb back.|r" .. (cur ~= "" and ("\n\n" .. cur) or ""))
  end
  local leave = ns.Grace.OnLeave(me)
  local days = not floor and not leave and ns.Keeping.DaysLeft(me, 63)
  if leave or days then
    local cur = p.next:GetText() or ""
    p.next:SetText((leave and ("|cff9fc4e8On pilgrimage until " .. ns.FormatDate(leave.till) .. ". Your Grace doesn't fade.|r")
      or ((days <= R.WARN_DAYS and "|cffd09050" or "|cff9a9a9a") .. "Were you to do nothing more, your light would waver in about " ..
        (days < 14 and (days .. (days == 1 and " day" or " days")) or (math.floor(days / 7) .. " weeks")) .. ".|r")) .. (cur ~= "" and ("\n\n" .. cur) or ""))
  end
  local ns_ = ns.Grace.NextStanding(me, g)
  if ns_ then
    local lines = { "|cffe8d27aToward " .. ns_.tier.name .. ":|r" }
    for _, l in ipairs(ns_.lines) do lines[#lines + 1] = (l.met and "|cff8fd16b+|r " or "|cff8a8a8a-|r ") .. l.text end
    local cur = p.next:GetText() or ""
    p.next:SetText((cur ~= "" and (cur .. "\n\n") or "") .. table.concat(lines, "\n"))
  end
  local rows = {}
  for _, v in ipairs(ns.Vows.Of(me)) do
    if not (v.d.implicit and ns.Vows.Status(v) == "kept") then rows[#rows + 1] = { cells = { vowLine(v) }, data = v } end
  end
  p.vows:SetRows(rows, "You hold no vows. A Sworn member holds at least one.")
end

----------------------------------------------------------------------
-- The Book of the Road
----------------------------------------------------------------------
local function buildBook(p)
  p.text = UI.TextBox(p)
  p.text:SetPoint("TOPLEFT")
  p.text:SetPoint("BOTTOMRIGHT", 0, 34)
  p.officer = UI.Button(p, "Officer actions", 140, 24, function() UI.BookActions() end)
  p.officer:SetPoint("BOTTOMLEFT", 0, 2)
  p.discord = UI.Button(p, "Copy for Discord", 130, 24, function() UI.CopyBox("The Book of the Road", ns.Herald.DiscordText(7)) end)
  p.discord:SetPoint("LEFT", p.officer, "RIGHT", 8, 0)
  p.debt = UI.Button(p, "Declare a debt", 120, 24, function() UI.DeclareDebt() end)
  p.debt:SetPoint("BOTTOMRIGHT", 0, 2)
  p.debts = UI.Button(p, "Blood Debts", 110, 24, function() UI.DebtsDialog() end)
  p.debts:SetPoint("RIGHT", p.debt, "LEFT", -8, 0)
end

local function refreshBook(p)
  local me = ns.PlayerName()
  p.officer:SetShown(ns.IsOfficer(me) or ns.Data.HoldsOffice(me, "relickeeper"))
  local out = {}
  local rel = ns.War.Relic()
  out[#out + 1] = "|cffe8d27aThe Grail|r  " .. (rel.state == "borne" and ("carried by " .. ns.ColorName(rel.bearer))
    or rel.state == "lost" and ("|cffff5040LOST|r, taken by " .. tostring(rel.takenBy) .. (rel.zone and (" in " .. rel.zone) or "") .. ". Slay them, or seek it where it fell.")
    or "in keeping")
  local q = ns.War.GrailQuest()
  if q and q.zone then
    local function mark(row) return row and ("|cff8fd16bdone|r by " .. ns.Short(row.who)) or "|cff8a8a8anot yet|r" end
    out[#out + 1] = "    An honorable kill in " .. q.zone .. ": " .. mark(q.kill)
    out[#out + 1] = "    A run of " .. table.concat(q.dungeons or { "the nearest dungeon" }, " or ") .. " (" .. ns.Rules.GRAIL_DUNGEON_MINUTES .. " minutes inside): " .. mark(q.dungeon)
  end
  out[#out + 1] = ""
  out[#out + 1] = "|cffe8d27aAnathema|r"
  local any = false
  for key, d in ns.Data.Each("anathema") do
    any = true
    out[#out + 1] = "  |cffff5040" .. (d.name or ("<" .. tostring(d.guild) .. ">")) .. "|r" ..
      (d.name and d.guild and (" <" .. d.guild .. ">") or "") .. (d.reason and d.reason ~= "" and (": " .. d.reason) or "") ..
      "  |cff8a8a8a(" .. ns.FormatDate(d.at) .. ")|r"
  end
  if not any then out[#out + 1] = "  |cff8a8a8aNone declared.|r" end
  local road, worst = ns.Tally.Road()
  out[#out + 1] = ""
  out[#out + 1] = "|cffe8d27aThe road this week|r"
  for _, z in ipairs(road) do
    out[#out + 1] = "  " .. z.zone .. ": |cff8fd16b" .. z.kills .. " slain|r, |cffd07060" .. z.falls .. " fallen|r"
  end
  if #road == 0 then out[#out + 1] = "  |cff8a8a8aNo blood on the road yet.|r"
  elseif worst then out[#out + 1] = "  |cffd09050The road is worst in " .. worst.zone .. ".|r" end
  out[#out + 1] = ""
  out[#out + 1] = "|cffe8d27aThe Roll of Worthy Foes|r"
  local anyW = false
  for _, d in ns.Data.Each("worthy") do
    anyW = true
    out[#out + 1] = "  |cfff0d890" .. d.name .. "|r" .. (d.guild and (" <" .. d.guild .. ">") or "") .. (d.note and d.note ~= "" and (": " .. d.note) or "")
  end
  if not anyW then out[#out + 1] = "  |cff8a8a8aNo names on the Roll.|r" end
  out[#out + 1] = ""
  out[#out + 1] = "|cffe8d27aBlood Debts|r"
  local debts = ns.War.RecentDebts(7)
  for _, e in ipairs(ns.War.OpenDebts()) do out[#out + 1] = "  " .. UI.DebtLine(e) .. " in " .. (e.d.zone or "?") end
  for _, e in ipairs(debts) do
    if e.how then
      out[#out + 1] = "  |cff8a8a8a" .. ns.Name(e.d.slayer) .. " for " .. ns.Name(e.d.victim) .. ": " .. e.how .. (e.by and (" by " .. ns.Name(e.by)) or "") ..
        (e.reason and (", " .. e.reason) or "") .. "|r"
    end
  end
  if #debts == 0 then out[#out + 1] = "  |cff8a8a8aNo debt stands.|r" end
  out[#out + 1] = ""
  out[#out + 1] = "|cffe8d27aThe Chronicle|r"
  local entries = ns.Data.BookEntries(80)
  for _, e in ipairs(entries) do
    out[#out + 1] = "  |cff8a8a8a" .. ns.FormatDateTime(e.at) .. "|r  " .. (e.text or "")
  end
  if #entries == 0 then out[#out + 1] = "  |cff8a8a8aThe Book is still blank.|r" end
  p.text:SetText(table.concat(out, "\n"))
end

----------------------------------------------------------------------
-- Wayshrines
----------------------------------------------------------------------
local function shrineState(st)
  if not st.placed then return "|cff8a8a8anot yet placed|r" end
  if st.desecrated then return "|cffff5040desecrated|r" end
  if not st.active then return "|cff8a8a8aresting this season|r" end
  if st.lit then return "|cfff5d36blit|r by " .. ns.Short(st.litBy) .. ", fades in " .. ns.Left(st.fades):gsub(" left", "") end
  if st.darkened and ns.War.RelicLost() then return "|cffd07060dark: the Grail is lost|r" end
  return "|cffd8c79adark|r"
end

local function buildShrines(p)
  p.list = UI.List(p, { { "Shrine", 170 }, { "Place", 190 }, { "State", 200 } }, function(key) UI.ShrineDialog(key) end)
  p.list:SetPoint("TOPLEFT")
  p.list:SetPoint("BOTTOMRIGHT", 0, 60)
  p.here = UI.Label(p, "", "GameFontHighlight", 540)
  p.here:SetPoint("BOTTOMLEFT", 2, 36)
  p.vigil = UI.Button(p, "Speak the rite", 120, 24, function()
    local ok, err = ns.Shrines.Begin()
    if not ok and err then ns.Print(err) end
    UI.Refresh()
  end)
  p.vigil:SetPoint("BOTTOMLEFT", 0, 2)
  p.declare = UI.Button(p, "Declare", 90, 24, function()
    local ok, err = ns.War.Declare()
    if not ok and err then ns.Print(err) end
    UI.Refresh()
  end)
  p.declare:SetPoint("LEFT", p.vigil, "RIGHT", 6, 0)
  p.lore = UI.Button(p, "Its lore", 80, 24, function()
    local here = ns.Shrines.Here()
    if here then UI.ShrineLore(here) else ns.Print("Click a shrine to read its lore.") end
  end)
  p.lore:SetPoint("LEFT", p.declare, "RIGHT", 6, 0)
  p.newShrine = UI.Button(p, "New shrine", 100, 24, function()
    UI.Form({ title = "Hallow a new shrine here", width = 460, input = "",
      text = "Name the shrine. It is made where you stand, active at once.\n|cff9a9a9aTo bring back one of the Rule's shrines you took down, use its exact name.|r",
      buttons = { { "Hallow", function(_, name)
        local ok, err = ns.Shrines.Create(name, ns.War.Zone())
        if not ok then ns.Print(err or "Could not make it."); return true end
        UI.Refresh()
      end }, { "Cancel" } } })
  end)
  p.newShrine:SetPoint("LEFT", p.lore, "RIGHT", 6, 0)
  p.note = UI.Label(p, "Officers: click a shrine to place it.", "GameFontDisableSmall")
  p.note:SetPoint("LEFT", p.newShrine, "RIGHT", 12, 0)
end

local function refreshShrines(p)
  local rows = {}
  for _, st in ipairs(ns.Shrines.All()) do
    rows[#rows + 1] = { data = st.key, cells = { (st.active and "|cffe8d27a" or "") .. st.def.name .. (st.active and "|r" or ""), st.def.place, shrineState(st) } }
  end
  p.list:SetRows(rows)
  local here, dist = ns.Shrines.Here()
  local r = ns.Rites.Active()
  if r and r.shrine then
    p.here:SetText("The rite at " .. ns.Rules.SHRINE[r.shrine].name .. ": " .. r.i .. " of " .. #r.steps .. " lines spoken.")
  else
    local text = "You are not at a wayshrine."
    if here then
      local st = ns.Shrines.State(here)
      text = "You stand at " .. ns.Rules.SHRINE[here].name .. ". "
      if not st.active then text = text .. "It rests this season."
      elseif ns.War.RelicLost() and not st.desecrated then
        text = text .. "|cffd07060The Grail is in Horde hands: no shrine lights until it's home.|r"
      elseif st.desecrated then
        local can, why = ns.Shrines.CanCleanse()
        text = text .. (can and ("|cffd09050Desecrated.|r It takes two to cleanse it, an offering of " .. ns.Rules.CLEANSE_GRACE .. " Grace from each.")
          or ("|cffd09050Desecrated.|r " .. why))
      elseif ns.Vows.IsPenitent(ns.PlayerName()) then text = text .. "|cffd09050Under penance, your rite won't light it.|r"
      else text = text .. "The Rite of Lighting lights it." end
    end
    local _, dd = ns.War.ActiveDeclaration()
    if dd then text = text .. "\n|cffe8d27aDeclared:|r " .. math.ceil((dd.till - ns.Now()) / 60) .. " minutes left for an honorable foe to fall by your hand." end
    p.here:SetText(text)
  end
  p.note:SetShown(ns.IAmOfficer())
  p.newShrine:SetShown(ns.IsHighClerist(ns.PlayerName()))
end

----------------------------------------------------------------------
-- Musters & Moots
----------------------------------------------------------------------
local function buildCalls(p)
  p.list = UI.List(p, { { "When", 110 }, { "Call", 120 }, { "Where and when", 220 }, { "Answers", 100 } },
    function(row) if row.t == "session" then UI.SessionDialog(row.k) else UI.CallDialog(row.k) end end)
  p.list:SetPoint("TOPLEFT")
  p.list:SetPoint("BOTTOMRIGHT", 0, 34)
  p.horn = UI.Button(p, "Sound the bell", 140, 24, function() UI.SoundDialog() end)
  p.horn:SetPoint("BOTTOMLEFT", 0, 2)
  p.moot = UI.Button(p, "Call the Moot", 130, 24, function()
    UI.Form({ title = "Call the Moot", width = 440, input = "", text = "Where and when does the Order gather?",
      buttons = { { "Call the Moot", function(_, t)
        local ok, err = ns.Herald.Call("moot", t)
        if not ok and err then ns.Print(err) end
      end }, { "Cancel" } } })
  end)
  p.moot:SetPoint("LEFT", p.horn, "RIGHT", 8, 0)
  p.preside = UI.Button(p, "Preside", 90, 24, function() UI.PresideDialog() end)
  p.preside:SetPoint("LEFT", p.moot, "RIGHT", 8, 0)
  p.note = UI.Label(p, "Click a call to answer it or see who answered.", "GameFontDisableSmall")
  p.note:SetPoint("BOTTOMRIGHT", -2, 10)
end

local function refreshCalls(p)
  local me = ns.PlayerName()
  p.horn:SetShown(ns.Herald.MayCall(me, "muster") or #ns.Fellowship.Heads(me) > 0)
  p.moot:SetShown(ns.Herald.MayCall(me, "moot"))
  p.preside:SetShown(ns.IAmOfficer())
  local rows = {}
  for _, x in ipairs(ns.Preside.Recent(14)) do
    local n = 0
    for _ in pairs(ns.Preside.Responses(x.key)) do n = n + 1 end
    rows[#rows + 1] = { data = { t = "session", k = x.key }, at = x.d.at, cells = {
      ns.FormatDateTime(x.d.at), "|cffe8d27a" .. R.SESSION[x.d.kind].name .. "|r",
      (x.d.text ~= "" and x.d.text or ("presided by " .. ns.Short(x.d.by))),
      ns.Preside.IsOpen(x.d) and ("|cff8fd16bopen|r, " .. n) or (x.d.result or "closed"),
    } }
  end
  for _, c in ipairs(ns.Herald.Calls(14)) do
    local def = R.CALL[c.d.kind]
    local a = ns.Herald.Answers(c.key)
    rows[#rows + 1] = { data = { t = "call", k = c.key }, at = c.d.at, cells = {
      ns.FormatDateTime(c.d.at), (def and def.name or c.d.kind) .. (c.d.chapter and (" |cff8a8a8a(" .. ns.Fellowship.ChapterName(c.d.chapter):gsub(" Chapter", "") .. ")|r") or ""), c.d.text or "",
      def and def.asks and (#a.yes .. " yes, " .. #a.no .. " no" .. (c.d.credited and " |cff8fd16b(credited)|r" or "")) or "",
    } }
  end
  table.sort(rows, function(a, b) return (a.at or 0) > (b.at or 0) end)
  p.list:SetRows(rows, "No calls in the last two weeks.")
end

----------------------------------------------------------------------
-- The Roll
----------------------------------------------------------------------
local rollFilter -- nil = everyone, or a chapter key, or "none"
local function buildRoll(p)
  p.list = UI.List(p, { { "Name", 145 }, { "Rank", 85 }, { "Chapter", 80 }, { "Standing", 100 }, { "Next rank", 150 } },
    function(name) UI.ServiceRecord(name) end)
  p.list:SetPoint("TOPLEFT")
  p.list:SetPoint("BOTTOMRIGHT", 0, 34)
  p.filter = UI.Button(p, "Whole Order", 170, 24, function()
    local order = { false }
    for _, c in ipairs(R.CHAPTERS) do order[#order + 1] = c.key end
    order[#order + 1] = "none"
    local i = 1
    for j, k in ipairs(order) do if (k or nil) == rollFilter then i = j end end
    rollFilter = order[i % #order + 1] or nil
    UI.Refresh()
  end)
  p.filter:SetPoint("BOTTOMLEFT", 0, 2)
  p.head = UI.Label(p, "", "GameFontHighlightSmall", 370)
  p.head:SetPoint("LEFT", p.filter, "RIGHT", 10, 0)
end

local function refreshRoll(p)
  local F = ns.Fellowship
  local short = { menethil = "Menethil", anvilmar = "Anvilmar", mother = "Mother", missionary = "Missionary" }
  p.filter:SetText(rollFilter == nil and "Whole Order" or rollFilter == "none" and "Unchaptered" or F.ChapterName(rollFilter))
  if rollFilter and rollFilter ~= "none" then
    local pre = F.PreceptorOf(rollFilter)
    p.head:SetText("Castellan: " .. (pre and ns.ColorName(pre) or "|cff8a8a8avacant|r") .. "   " .. #F.Members(rollFilter) .. " members")
  else
    p.head:SetText("")
  end
  if ns.IAmOfficer() then
    local ready = 0
    for _, n in ipairs(ns.rosterList) do
      local nr = ns.Grace.NextRank(n)
      if nr and nr.ready then ready = ready + 1 end
    end
    if ready > 0 then
      p.head:SetText((p.head:GetText() or "") .. ((p.head:GetText() or "") ~= "" and "   " or "") ..
        "|cff8fd16b" .. ready .. " ready for promotion|r (click a name for the checklist)")
    end
  end
  local rows = {}
  for _, n in ipairs(ns.rosterList) do
    local ch = F.ChapterOf(n)
    local keep = rollFilter == nil or (rollFilter == "none" and ch == nil) or ch == rollFilter
    if keep then
    local g = ns.Grace.Compute(n)
    local nr = ns.Grace.NextRank(n, g)
    local away = ns.Grace.OnLeave(n)
    local good = ns.IAmOfficer() and ns.Grace.LastGoodWeek(g)
    local ago = good and ns.Week() - good
    rows[#rows + 1] = { data = n, cells = {
      (ns.Online(n) and "|cff40ff40•|r " or "  ") .. ns.ColorName(n),
      R.RankName(ns.RankKey(n)),
      ch and short[ch] or "|cff8a8a8a-|r",
      ns.Grace.STANDING_TEXT[ns.Grace.Standing(n, g)],
      away and ("|cff9fc4e8on pilgrimage to " .. ns.FormatDate(away.till) .. "|r") or
      (ns.IAmOfficer() and ns.Grace.BelowRank(n, g)) and ("|cffd09050wavering" .. (ago and (", good " .. ago .. "w ago") or "") .. "|r") or
        (nr and (nr.ready and ("|cff8fd16bready|r") or (nr.frozen and "|cffb04a3afrozen|r" or "|cff8a8a8anot yet|r")) or "") ..
        (good and ago > 1 and ("|cff8a8a8a, good " .. ago .. "w ago|r") or ""),
    } }
    end
  end
  p.list:SetRows(rows, rollFilter and "No one in this chapter yet." or "Loading the roster...")
end

----------------------------------------------------------------------
-- Inquisitor
----------------------------------------------------------------------
local function buildInquisitor(p)
  p.list = UI.List(p, { { "Member", 150 }, { "Vow", 100 }, { "Case", 310 } }, function(v) if v.debt then UI.DebtDialog(v.debt) else UI.CaseDialog(v) end end)
  p.list:SetPoint("TOPLEFT")
  p.list:SetPoint("BOTTOMRIGHT", 0, 34)
  p.note = UI.Label(p, "The shard witnesses; it does not judge. Click a case to rule on it.", "GameFontDisableSmall")
  p.note:SetPoint("BOTTOMLEFT", 2, 10)
end

local function refreshInquisitor(p)
  local rows = {}
  local judge = ns.ICanJudge()
  p.note:SetText(judge and "The shard witnesses; it does not judge. Click a case to rule on it."
    or "Confessions, and penances done that await absolution. Click one to set a penance or absolve.")
  for _, v in ipairs(ns.Vows.Docket()) do
    local s = ns.Vows.Status(v)
    if judge or v.d.confessed or s == "penance" then
    local what
    if s == "penance" then what = "Penance done; awaiting absolution"
    elseif v.d.confessed then
      local words = ns.IsConfessor(ns.PlayerName()) and ns.Seal.Words(v.key) or v.d.account
      what = "Confessed" .. (words and words ~= "" and (": " .. words) or v.d.sealed and " |cff8a8a8a(under the seal)|r" or "")
    elseif v.d.state == "doubt" then what = "Doubt: " .. (v.d.evidence or "")
    else what = "Seen broken: " .. (v.d.evidence or "") end
    rows[#rows + 1] = { data = v, cells = { ns.ColorName(v.d.owner), R.VOW[v.d.vow].name, what } }
    end
  end
  -- those who ask to lay down a Blood Debt
  if ns.IsConfessor(ns.PlayerName()) or ns.IsHighClerist(ns.PlayerName()) then
    for _, e in ipairs(ns.War.OpenDebts()) do
      if e.d.ask then rows[#rows + 1] = { data = { debt = e.key }, cells = { ns.ColorName(e.d.victim), "Blood Debt", "Asks release from the debt on " .. e.d.slayer } } end
    end
  end
  p.list:SetRows(rows, judge and "No cases before the Inquisitor." or "No confessions waiting.")
end

----------------------------------------------------------------------
-- Settings
----------------------------------------------------------------------
local function buildSettings(p)
  local y = -4
  local function check(text, key)
    local c = UI.Check(p, text, function() return ns.settings[key] end, function(v) ns.settings[key] = v
      if key == "minimapHidden" and ns.Minimap then ns.Minimap.Update() end end)
    c:SetPoint("TOPLEFT", 0, y)
    y = y - 28
  end
  check("Alert me when an Anathema is near or sighted", "anathemaAlerts")
  check("Alert me about Blood Debts", "debtAlerts")
  check("Play sounds with alerts", "sounds")
  check("Show Anathema and Blood Debts on tooltips", "tooltips")
  check("Hide the minimap button", "minimapHidden")
  check("Ring the bells for Vespers and Compline (a prayer window)", "prayerPrompt")
  p.offices = UI.Button(p, "Appoint to an office", 170, 24, function() UI.OfficeDialog() end)
  p.offices:SetPoint("TOPLEFT", 0, y - 12)
  p.sounds = UI.Button(p, "Hear the sounds", 140, 24, function() SlashCmdList.SHIELDSHARD("sounds") end)
  p.sounds:SetPoint("TOPLEFT", 180, y - 12)
  p.about = UI.Label(p, "", "GameFontDisableSmall", 520)
  p.about:SetPoint("TOPLEFT", 0, y - 52)
end

local function refreshSettings(p)
  p.offices:SetShown(ns.IsHighClerist(ns.PlayerName()))
  local held = {}
  for _, o in ipairs(R.OFFICES) do
    local h = ns.Data.OfficeHolder(o.key)
    held[#held + 1] = o.name .. ": " .. (h and ns.Name(h) or "|cff8a8a8avacant|r")
  end
  held[#held + 1] = ""
  for _, c in ipairs(R.CHAPTERS) do
    local pr = ns.Fellowship.PreceptorOf(c.key)
    held[#held + 1] = "Castellan of the " .. c.name .. ": " .. (pr and ns.Name(pr) or "|cff8a8a8avacant|r")
  end
  p.about:SetText("Offices\n" .. table.concat(held, "\n") .. "\n\nShieldshard " .. ns.VERSION ..
    ". The shard records only game events tied to the Rule. It never reads or keeps your chat or whispers.")
end

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
local TABS = {
  { key = "mine", name = "My Shard", build = buildMine, refresh = refreshMine },
  { key = "book", name = "The Book of the Road", build = buildBook, refresh = refreshBook },
  { key = "shrines", name = "Wayshrines", build = buildShrines, refresh = refreshShrines },
  { key = "calls", name = "Musters & Moots", build = buildCalls, refresh = refreshCalls },
  { key = "roll", name = "The Roll", build = buildRoll, refresh = refreshRoll },
  { key = "chaplain", name = "Inquisitor", build = buildInquisitor, refresh = refreshInquisitor, judges = true },
  { key = "settings", name = "Settings", build = buildSettings, refresh = refreshSettings },
}

for _, x in ipairs(UI.ExtraTabs or {}) do
  for i, t in ipairs(TABS) do if t.key == x.after then table.insert(TABS, i + 1, x); break end end
end

local function selectTab(key)
  current = key
  for _, t in ipairs(TABS) do
    if pages[t.key] then pages[t.key]:SetShown(t.key == key) end
    if tabs[t.key] then tabs[t.key]:SetEnabled(t.key ~= key) end
  end
  UI.Refresh()
end

local function build()
  main = CreateFrame("Frame", "ShieldshardFrame", UIParent, "BackdropTemplate")
  UI.Backdrop(main)
  main:SetSize(780, 500)
  main:SetPoint("CENTER")
  main:SetFrameStrata("HIGH")
  main:EnableMouse(true)
  main:SetMovable(true)
  main:SetClampedToScreen(true)
  main:RegisterForDrag("LeftButton")
  main:SetScript("OnDragStart", main.StartMoving)
  main:SetScript("OnDragStop", main.StopMovingOrSizing)
  tinsert(UISpecialFrames, "ShieldshardFrame")
  local title = main:CreateFontString(nil, "OVERLAY")
  UI.Title(title, 22)
  title:SetPoint("TOP", 0, -18)
  main.title = title
  local close = CreateFrame("Button", nil, main, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -6, -6)
  for i, t in ipairs(TABS) do
    local b = UI.Button(main, t.name, 170, 26, function() selectTab(t.key) end)
    b:SetPoint("TOPLEFT", 20, -56 - (i - 1) * 30)
    tabs[t.key] = b
    local p = CreateFrame("Frame", nil, main)
    p:SetPoint("TOPLEFT", 204, -56)
    p:SetPoint("BOTTOMRIGHT", -20, 20)
    t.build(p)
    p:Hide()
    pages[t.key] = p
  end
  main.motto = UI.Label(main, "\"No pilgrim shall fall upon my road while I stand.\"", "GameFontDisableSmall", 170)
  main.motto:SetPoint("BOTTOMLEFT", 22, 24)
  main:SetScript("OnShow", function() UI.Refresh() end)
end

function UI.Refresh()
  if not main or not main:IsShown() then return end
  main.title:SetText((ns.GuildKey() or "The Order") .. " - Shieldshard")
  local judge = ns.ICanShrive()
  tabs.chaplain:SetShown(judge)
  tabs.chaplain:SetText(ns.ICanJudge() and "Inquisitor" or "Confessional")
  if current == "chaplain" and not judge then current = "mine" end
  for _, t in ipairs(TABS) do
    if t.key == current and pages[t.key]:IsShown() then ns.Try("window: " .. t.key, t.refresh, pages[t.key]) end
  end
end

function UI.Toggle(forceShow)
  if not ns.Data.Ready() then ns.Print("The shard is still waking (waiting for the guild roster). Try again in a moment."); return end
  if not main then build(); selectTab("mine") end
  if main:IsShown() and not forceShow then main:Hide() else main:Show() end
end

local pending = false
local function soon()
  if pending then return end
  pending = true
  local function run() pending = false; UI.Refresh() end
  if C_Timer then C_Timer.After(0.2, run) else run() end
end
ns.On("DATA_CHANGED", soon)
ns.On("DATA_READY", function()
  if C_Timer then C_Timer.NewTicker(5, function() if current == "shrines" then UI.Refresh() end end) end
end)
ns.On("ROSTER", soon)

----------------------------------------------------------------------
-- Dialogs
----------------------------------------------------------------------
function UI.TakeVowDialog()
  local opts = {}
  for _, v in ipairs(R.VOWS) do
    if not ns.Vows.Active(v.key) then opts[#opts + 1] = { "|cffe8d27a" .. v.name .. "|r  " .. v.promise, v.key } end
  end
  if #opts == 0 then ns.Print("You hold every vow already."); return end
  UI.Form({ title = "Take a vow", width = 560, options = opts,
    text = "A vow is a promise made before the Light for a set time. Choose one; the shard will bear witness.",
    buttons = { { "Next", function(vow)
      if not vow then ns.Print("Choose a vow first."); return true end
      local def = R.VOW[vow]
      local dopts = {}
      for _, n in ipairs(R.VOW_DAYS) do dopts[#dopts + 1] = { n .. (n == 1 and " day" or " days"), n } end
      if C_Timer then C_Timer.After(0, function()
        UI.Form({ title = "The Vow of " .. def.name, width = 460, options = dopts, default = 7,
          text = def.promise .. "\n\n|cff9a9a9aHow it is broken: " .. def.breach .. "|r\n\nFor how long?",
          buttons = { { "I so vow", function(days)
            local ok, err = ns.Vows.Take(vow, days or 7)
            if ok then ns.Announce("You take the Vow of " .. def.name .. ". The shard remembers.", 0.95, 0.85, 0.5, "chime")
            elseif err then ns.Print(err) end
          end }, { "Cancel" } } })
      end) end
    end }, { "Cancel" } } })
end

function UI.ConfessDialog()
  local opts = {}
  for _, v in ipairs(ns.Vows.Of(ns.PlayerName())) do
    if v.d.state == "held" or v.d.state == "doubt" then opts[#opts + 1] = { vowLine(v), v.key } end
  end
  if #opts == 0 then UI.Info("Confession", "You hold no vow you could confess."); return end
  UI.Form({ title = "Confession", width = 500, options = opts, input = "",
    text = "Confess a broken vow before it is discovered and your penance is lighter. Choose the vow, and say what happened (optional).\n|cff9a9a9aYour words go to the Confessor alone. The record says only that you confessed.|r",
    buttons = { { "Confess", function(key, words)
      if not key then ns.Print("Choose the vow."); return true end
      if ns.Vows.Confess(key, words) then ns.Announce("You have confessed. " .. (ns.Data.OfficeHolder("hospitaller") and "The Confessor" or "The Inquisitor") .. " will set your penance.", 0.9, 0.8, 0.6, "bell") end
    end }, { "Cancel" } } })
end

function UI.VowChoices(v)
  local s = ns.Vows.Status(v)
  local def = R.VOW[v.d.vow]
  local lines = { def.promise, "" }
  if v.d.evidence then lines[#lines + 1] = "The shard saw: " .. v.d.evidence end
  if v.d.account and v.d.account ~= "" then lines[#lines + 1] = "Your account: " .. v.d.account end
  if v.d.sealed then
    local words, heard = ns.Seal.Words(v.key)
    if words then lines[#lines + 1] = "You confessed, under the seal: " .. words .. (heard and "\n|cff8fd16bThe Confessor has heard you.|r" or
      "\n|cff8a8a8a" .. (ns.Data.OfficeHolder("hospitaller") and "Waiting for the Confessor to be online." or "The Order has no Confessor yet. It waits with you.") .. "|r") end
  end
  if v.ruling then
    lines[#lines + 1] = "Ruling by " .. ns.Name(v.ruling.by) .. ": " .. (v.ruling.verdict == "cleared" and "cleared" or "broken") ..
      (v.ruling.penance and v.ruling.penance ~= "" and ("\nPenance: " .. v.ruling.penance) or "")
  end
  local buttons = {}
  if s == "held" then buttons[#buttons + 1] = { "Confess a breach", function() C_Timer.After(0, UI.ConfessDialog) end } end
  if s == "awaiting" and v.d.state == "doubt" then
    buttons[#buttons + 1] = { "Give my account", function()
      C_Timer.After(0, function()
        UI.Form({ title = "Your account", text = "Tell the Inquisitor what happened.", input = v.d.account or "",
          buttons = { { "Send", function(_, words) ns.Vows.GiveAccount(v.key, words) end }, { "Cancel" } } })
      end)
    end }
    buttons[#buttons + 1] = { "I broke it", function() ns.Vows.Confess(v.key, "") end }
  end
  if s == "penance" and not v.d.penanceDone then
    buttons[#buttons + 1] = { "My penance is done", function() ns.Vows.MarkPenanceDone(v.key) end }
  end
  buttons[#buttons + 1] = { "Close" }
  UI.Form({ title = "The Vow of " .. def.name, width = 460, text = table.concat(lines, "\n"), buttons = buttons })
end

function UI.FavorDialog()
  if ns.Grace.FavorsGivenThisWeek() >= R.FAVOR_PER_WEEK then UI.Info("Token of Favor", "You have given your Token of Favor this week."); return end
  UI.Form({ title = "Token of Favor", width = 420, options = UI.MemberOptions(true), input = "",
    text = "Once a week you may honor a brother or sister for a fine deed or scene. Choose them, and say why (optional).",
    buttons = { { "Give", function(who, note)
      if not who then ns.Print("Choose a brother or sister."); return true end
      local ok, err = ns.Grace.GiveFavor(who, note)
      if ok then ns.Print("You gave " .. ns.Name(who) .. " your Token of Favor.") elseif err then ns.Print(err) end
    end }, { "Cancel" } } })
end

-- One line per deed: date, what, note, who recorded it (points for officers only).
local function deedLines(name, g, officer, max)
  local out = {}
  for i, e in ipairs(g.list) do
    if max and i > max then out[#out + 1] = "  |cff8a8a8a... and " .. (#g.list - max) .. " earlier.|r"; break end
    local who = e.by and not ns.SameName(e.by, name) and (" |cff8a8a8a(" .. (e.src == "favor" and "from " or "recorded by ") .. ns.Short(e.by) .. ")|r") or ""
    local note = e.note and e.note ~= "" and (": |cffd8d8d8" .. e.note .. "|r") or ""
    local pts = ""
    if officer then
      local c = e.counted or 0
      local shown = (c == math.floor(c)) and tostring(c) or string.format("%.1f", c)
      pts = string.format("|cff%s%s%s|r  ", c >= 0 and "8fd16b" or "b04a3a", c >= 0 and "+" or "", shown)
      if e.halved then who = who .. " |cffd07060(half: the Grail was in Horde hands)|r"
      elseif e.counted ~= e.pts then who = who .. " |cff8a8a8a(over the weekly cap)|r" end
    end
    local color = e.kind == "sin" and "|cffd07060" or "|cfff0e0b0"
    out[#out + 1] = "  |cff8a8a8a" .. ns.FormatDate(e.at) .. "|r  " .. pts .. color .. e.name .. "|r" .. note .. who
  end
  if #g.list == 0 then out[#out + 1] = "  |cff8a8a8aNo deeds yet.|r" end
  return out
end

-- The Service Record. A member's full record (vows, rites, deeds) is for themselves and the officers
-- (Rule, Section X); everyone else sees rank, standing, chapter, bonds, epithets and offices.
local recordWin
function UI.ServiceRecord(name)
  local me = ns.PlayerName()
  local g = ns.Grace.Compute(name)
  local officer = ns.IAmOfficer()
  local full = officer or ns.SameName(name, me)
  local lines = {
    "|cffe8d27a" .. R.RankName(ns.RankKey(name)) .. "|r   " .. ns.Grace.STANDING_TEXT[ns.Grace.Standing(name, g)] ..
      (officer and ("   |cff9a9a9aGrace " .. g.total .. " now" .. (g.floor and (g.floored and (" (held at its floor of " .. g.floor .. ")") or (", floor " .. g.floor)) or "") ..
        ", " .. g.earned .. " earned in all (" .. g.month .. " in four weeks; " ..
        ns.Grace.GoodWeeks(g, 8) .. " of the last 8 weeks good)|r") or ""),
    UI.RecordLine(name),
  }
  -- The road to the next rank, near the top where it can't be missed (for the member and the officers).
  if full then
    lines[#lines + 1] = ""
    local below = ns.Grace.BelowRank(name, g)
    if below then
      lines[#lines + 1] = "|cffd09050Wavering: Grace " .. (officer and (g.total .. " of the " .. below .. " a ") or "under what a ") ..
        R.RankName(ns.RankKey(name)) .. " keeps.|r"
    end
    local nr = ns.Grace.NextRank(name, g)
    if nr then
      local met, total = 0, #nr.lines
      for _, l in ipairs(nr.lines) do if l.met then met = met + 1 end end
      local status = nr.frozen and "|cffb04a3afrozen while under penance|r" or
        (nr.ready and ("|cff8fd16bREADY" .. (officer and ": promote when the officers agree" or ": ask an officer") .. "|r") or
        ("|cff9a9a9a" .. met .. " of " .. total .. " met|r"))
      lines[#lines + 1] = "|cffe8d27aPromotion to " .. nr.rank.name .. "|r   " .. status
      for _, l in ipairs(nr.lines) do
        local text = l.text
        if officer and text:find("^Grace enough") then
          text = text .. " |cff9a9a9a(" .. g.total .. " of " .. (nr.rank.grace or 0) .. ")|r"
        end
        lines[#lines + 1] = (l.met and "  |cff8fd16b[x]|r " or "  |cffd09050[ ]|r ") .. (l.met and text or ("|cffd8d0b8" .. text .. "|r"))
      end
    elseif ns.RankStep(name) > 0 and R.RANKS[ns.RankStep(name)] and R.RANKS[ns.RankStep(name)].officer then
      lines[#lines + 1] = "|cffe8d27aPromotion|r   |cff9a9a9aOfficers are chosen by the High Clerist.|r"
    end
  end
  local away = ns.Grace.OnLeave(name)
  if away then lines[#lines + 1] = "|cff9fc4e8On pilgrimage until " .. ns.FormatDate(away.till) .. ".|r" end
  if officer then
    local good = ns.Grace.LastGoodWeek(g)
    lines[#lines + 1] = "|cff9a9a9aLast good week: " .. (good and (good == ns.Week() and "this week" or good == ns.Week() - 1 and "last week" or (ns.Week() - good .. " weeks ago")) or "none yet") .. "|r"
  end
  for _, rel in ipairs(ns.Relics.Borne(name)) do lines[#lines + 1] = "Bears " .. rel.d.name .. ", since " .. ns.FormatDate(rel.d.since) end
  local squire, knight = ns.Fellowship.SquireOf(name), ns.Fellowship.KnightOf(name)
  if squire then lines[#lines + 1] = "Squire: " .. ns.Name(squire) end
  if knight then lines[#lines + 1] = "Squire to " .. ns.Name(knight) end
  local eps = {}
  for _, e in ipairs(ns.Fellowship.EpithetsOf(name)) do eps[#eps + 1] = e.text end
  if #eps > 0 then lines[#lines + 1] = "Epithets: " .. table.concat(eps, ", ") end
  local offices = ns.Data.OfficesOf(name)
  if #offices > 0 then lines[#lines + 1] = "Offices: " .. table.concat(offices, ", ") end
  if full then
    local rites = {}
    for _, r in ipairs(R.RITES) do
      local d = ns.Data.Get("rites", ns.NameKey(name) .. "#" .. r.key)
      if d then rites[#rites + 1] = r.name .. " |cff8a8a8a(" .. ns.FormatDate(d.at) .. ")|r" end
    end
    local fb = ns.Witness.FirstBloodOf(name)
    if fb and not ns.Data.HasRite(name, "firstblood") then
      rites[#rites + 1] = "First Blood |cff8a8a8a(" .. ns.FormatDate(fb.at) .. ", against " .. tostring(fb.foe) ..
        ((fb.witnesses and #fb.witnesses > 0) and (", witnessed by " .. table.concat(fb.witnesses, ", ")) or "") .. ")|r"
    end
    lines[#lines + 1] = "Rites: " .. (#rites > 0 and table.concat(rites, ", ") or "none yet")
    local oathAt = ns.Preside.LastOath(name)
    if oathAt then lines[#lines + 1] = "The Oath last sworn or renewed: " .. ns.FormatDate(oathAt) .. ", " .. date("%Y", oathAt) end
    local marks = {}
    for key, at in pairs(ns.Fellowship.MarksOf(name)) do if R.SHRINE[key] then marks[#marks + 1] = R.SHRINE[key].name end end
    table.sort(marks)
    if #marks > 0 then lines[#lines + 1] = "Pilgrim's marks: " .. table.concat(marks, ", ") end
    local pv, pd = ns.Vows.PenitentVow(name)
    if pv then
      lines[#lines + 1] = "|cffd07060Penitent|r under the Confessor's guidance: the standing Vow of " .. R.VOW[pv].name ..
        " until made Knight-Clerist |cff8a8a8a(set by " .. ns.Short(pd.by) .. ")|r"
    end
    local vows = {}
    for _, v in ipairs(ns.Vows.Of(name)) do
      if not (v.d.implicit and ns.Vows.Status(v) == "kept") then vows[#vows + 1] = "  " .. vowLine(v) end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "|cffe8d27aVows|r"
    lines[#lines + 1] = #vows > 0 and table.concat(vows, "\n") or "  |cff8a8a8aNone.|r"
    lines[#lines + 1] = ""
    lines[#lines + 1] = "|cffe8d27aDeeds|r" .. (officer and "" or "  |cff8a8a8a(Grace itself is kept by the officers)|r")
    for _, l in ipairs(deedLines(name, g, officer, 60)) do lines[#lines + 1] = l end
  else
    lines[#lines + 1] = ""
    lines[#lines + 1] = "|cff8a8a8aA member's vows and deeds are for them and the officers to see.|r"
  end

  if not recordWin then
    local f = CreateFrame("Frame", "ShieldshardRecord", UIParent, "BackdropTemplate")
    UI.Backdrop(f)
    f:SetSize(600, 480)
    f:SetPoint("CENTER", 40, -20)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.title = f:CreateFontString(nil, "OVERLAY")
    UI.Title(f.title, 19)
    f.title:SetPoint("TOP", 0, -18)
    f.text = UI.TextBox(f)
    f.text:SetPoint("TOPLEFT", 18, -44)
    f.text:SetPoint("BOTTOMRIGHT", -18, 50)
    f.buttons = {}
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    tinsert(UISpecialFrames, "ShieldshardRecord")
    recordWin = f
  end
  local f = recordWin
  f.name = name
  f.title:SetText(ns.Fellowship.Styled(name))
  local buttons = {}
  if officer then
    buttons[#buttons + 1] = { "Record a deed", function() UI.DeedDialog(name) end }
    buttons[#buttons + 1] = { "Rites", function() UI.RiteDialog(name) end }
    buttons[#buttons + 1] = { "Epithets", function() UI.EpithetDialog(name) end }
  end
  if officer and not ns.SameName(name, me) then
    buttons[#buttons + 1] = { "Pilgrimage", function() UI.LeaveDialog(name) end }
  end
  if ns.Fellowship.CanAssignAny() then
    buttons[#buttons + 1] = { "Chapter", function() UI.ChapterDialog(name) end }
  end
  if officer and ns.RankStep(name) < R.RANK_STEP.companion then
    buttons[#buttons + 1] = { "Assign a sponsor", function() UI.SponsorDialog(name) end }
  end
  if ns.ICanShrive() and not ns.SameName(name, me) then
    buttons[#buttons + 1] = { "Penitent's vow", function() UI.PenitentDialog(name) end }
  end
  if ns.IsHighClerist(me) then
    buttons[#buttons + 1] = { "Grant Grace", function()
      UI.Form({ title = "Grant Grace to " .. ns.Short(name), width = 420, input = "100",
        text = "The amount (negative takes Grace back). It shows in their ledger as granted by the High Clerist.",
        buttons = { { "Grant", function(_, amt)
          local ok, err = ns.Grace.Grant(name, amt, "")
          if not ok and err then ns.Print(err); return true end
          ns.Print("Granted " .. amt .. " Grace to " .. ns.Name(name) .. ".")
        end }, { "Cancel" } } })
    end }
    buttons[#buttons + 1] = { "Grace floor", function()
      local cur = ns.Grace.FloorOf(name)
      UI.Form({ title = "Grace floor for " .. ns.Short(name), width = 440, input = tostring(cur or 40),
        text = "Their Grace won't fade below this. It never gives Grace they haven't earned, and new sins still count. " ..
          (cur and ("Now: " .. cur .. ". Enter 0 to lift it.") or "They have no floor now."),
        buttons = { { "Set", function(_, amt)
          local ok, err = ns.Grace.SetFloor(name, amt, "")
          if not ok then ns.Print(err or "Could not set it."); return true end
          ns.Print(tonumber(amt) == 0 and ("Lifted " .. ns.Name(name) .. "'s Grace floor.") or
            ("Set " .. ns.Name(name) .. "'s Grace floor at " .. amt .. "."))
        end }, { "Cancel" } } })
    end }
  end
  if not ns.SameName(name, me) and ns.Grace.FavorsGivenThisWeek() < R.FAVOR_PER_WEEK then
    buttons[#buttons + 1] = { "Token of Favor", function()
      local ok, err = ns.Grace.GiveFavor(name)
      ns.Print(ok and ("You gave " .. ns.Name(name) .. " your Token of Favor.") or err or "Could not give it.")
    end }
  end
  for _, b in ipairs(f.buttons) do b:Hide() end
  local perRow = 4
  local rows = math.max(1, math.ceil(#buttons / perRow))
  for i, bs in ipairs(buttons) do
    local b = f.buttons[i] or UI.Button(f, "", 130, 24)
    f.buttons[i] = b
    b:SetText(bs[1])
    b:ClearAllPoints()
    local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
    b:SetPoint("BOTTOMLEFT", 18 + col * 138, 18 + (rows - 1 - row) * 30)
    b:SetScript("OnClick", bs[2])
    b:Show()
  end
  f.text:SetPoint("BOTTOMRIGHT", -18, 50 + (rows - 1) * 30)
  f:Show()
  f.text:SetText(table.concat(lines, "\n"))
end

-- Keep an open record current as deeds arrive.
ns.On("DATA_CHANGED", function()
  if recordWin and recordWin:IsShown() and recordWin.name and C_Timer then
    C_Timer.After(0.3, function() if recordWin:IsShown() then UI.ServiceRecord(recordWin.name) end end)
  end
end)

-- An officer (or a Castellan, for their own chapter) assigns a member's chapter.
function UI.ChapterDialog(name)
  local F = ns.Fellowship
  local cur = F.ChapterOf(name)
  local opts = {}
  for _, c in ipairs(R.CHAPTERS) do
    if F.MayAssign(name, c.key) then opts[#opts + 1] = { c.name, c.key } end
  end
  if cur and F.MayAssign(name, "none") then opts[#opts + 1] = { "Release (unchaptered)", "none" } end
  if #opts == 0 then
    local _, why = F.MayAssign(name, cur and "none" or (R.CHAPTERS[1] and R.CHAPTERS[1].key))
    ns.Print(why or "You can't change this member's chapter."); return
  end
  UI.Form({ title = "Chapter for " .. ns.Short(name), width = 420, options = opts, default = cur,
    text = "Now: " .. F.ChapterName(cur) .. ". Choose the chapter " .. ns.Short(name) .. " is assigned to.",
    buttons = { { "Assign", function(choice)
      if not choice then ns.Print("Choose a chapter."); return true end
      local ok, err = F.Assign(name, choice)
      if not ok then ns.Print(err or "Could not assign the chapter."); return true end
      ns.Print(choice == "none" and (ns.Name(name) .. " is released from their chapter.") or
        (ns.Name(name) .. " is assigned to the " .. F.ChapterName(choice) .. "."))
    end }, { "Cancel" } } })
end

-- An officer names a sponsor for a Pilgrim.
function UI.SponsorDialog(name)
  -- those who may stand first; the rest below in grey, with what they lack
  local opts, cannot, why = {}, {}, {}
  for _, o in ipairs(UI.MemberOptions(false)) do
    local who = o[2]
    if ns.NameKey(who) ~= ns.NameKey(name) then
      local ok, reason = ns.Fellowship.CanSponsor(who)
      if ok then opts[#opts + 1] = o
      else
        why[who] = ns.Name(who) .. " can't stand sponsor: " .. reason .. "."
        cannot[#cannot + 1] = { "|cff808080  " .. ns.Name(who) .. "  (" .. reason .. ")|r", who }
      end
    end
  end
  local none = #opts == 0
  for _, o in ipairs(cannot) do opts[#opts + 1] = o end
  local cur = ns.Fellowship.SponsorOf(name)
  UI.Form({ title = "A sponsor for " .. ns.Short(name), width = 420, options = opts,
    text = (cur and ("Now: " .. ns.Name(cur) .. ". ") or "") .. "Choose a Sworn member or higher to stand sponsor. They need " .. R.SPONSOR_GRACE .. " Grace and must not be under penance." ..
      (none and "\n\n|cffd09050No one can stand sponsor yet. What each member lacks is shown beside their name.|r" or ""),
    buttons = { { "Assign", function(who)
      if not who then ns.Print("Choose a sponsor."); return true end
      if why[who] then ns.Print(why[who]); return true end
      local ok, err = ns.Fellowship.Sponsor(name, who)
      ns.Print(ok and (ns.Name(who) .. " now stands sponsor for " .. ns.Name(name) .. ".") or (err or "Could not assign the sponsor."))
      if not ok then return true end
    end }, { "Cancel" } } })
end

-- The Inquisitor sets the standing vow a penitent keeps until made Knight-Clerist (Rule, Section III).
function UI.PenitentDialog(name)
  local opts = {}
  for _, v in ipairs(R.VOWS) do opts[#opts + 1] = { "Vow of " .. v.name .. "  |cff8a8a8a" .. v.promise .. "|r", v.key } end
  opts[#opts + 1] = { "|cff8fd16bRelease them from the penitent's vow|r", "release" }
  local cur = ns.Vows.PenitentVow(name)
  UI.Form({ title = ns.Short(name) .. " as a penitent", width = 560, options = opts, default = cur,
    text = "A warlock, or any member whose craft is suspect to the Church, keeps one standing vow of your choosing until made Knight-Clerist. Their shard takes it up and keeps watch.",
    buttons = { { "Set it", function(v)
      if not v then ns.Print("Choose a vow."); return true end
      local ok, err = ns.Vows.SetPenitent(name, v ~= "release" and v or nil)
      ns.Print(ok and (v == "release" and (ns.Name(name) .. " is released.") or (ns.Name(name) .. " keeps the Vow of " .. R.VOW[v].name .. " as a penitent.")) or (err or "Could not set it."))
    end }, { "Cancel" } } })
end

function UI.DeedDialog(name)
  local opts = {}
  for _, k in ipairs(R.SOURCE_ORDER) do
    local s = R.SOURCES[k]
    opts[#opts + 1] = { (s.pts > 0 and "|cff8fd16b+" or "|cffb04a3a") .. s.pts .. "|r  " .. s.name, k }
  end
  UI.Form({ title = "Record a deed for " .. ns.Short(name), width = 480, options = opts, input = "",
    text = "Choose the deed or sin. A note is optional (it shows in the ledger).",
    buttons = { { "Record", function(src, note)
      if not src then ns.Print("Choose a deed."); return true end
      if ns.Grace.Record(name, src, note) then ns.Print("Recorded for " .. ns.Name(name) .. ": " .. R.SOURCES[src].name .. ".") end
    end }, { "Cancel" } } })
end

function UI.RiteDialog(name)
  local opts = {}
  for _, r in ipairs(R.RITES) do
    opts[#opts + 1] = { (ns.Data.HasRite(name, r.key) and "|cff8fd16b[done]|r " or "|cff8a8a8a[ ]|r ") .. r.name .. " - " .. r.desc, r.key }
  end
  UI.Form({ title = "Rites of " .. ns.Short(name), width = 500, options = opts,
    text = "Mark a rite the member has passed (or unmark one recorded by mistake).",
    buttons = { { "Mark passed", function(rite)
      if not rite then return true end
      ns.Data.SetRite(name, rite, true)
      if rite == "firstblood" or rite == "accolade" or rite == "oath" then
        ns.Data.Chronicle("rite", ns.Name(name) .. " passed " .. R.RITE[rite].name .. ".")
      end
    end }, { "Unmark", function(rite) if rite then ns.Data.SetRite(name, rite, false) end end }, { "Close" } } })
end

function UI.CaseDialog(v)
  local def = R.VOW[v.d.vow]
  local s = ns.Vows.Status(v)
  local lines = { ns.Name(v.d.owner) .. ", Vow of " .. def.name .. (v.d.implicit and " (bound by the Oath)" or "") }
  if v.d.evidence then lines[#lines + 1] = "The shard saw: " .. v.d.evidence end
  if v.d.confessed then lines[#lines + 1] = "|cff8fd16bConfessed|r: the lighter penance is due." end
  if v.d.account and v.d.account ~= "" then lines[#lines + 1] = "Their account: " .. v.d.account end
  if v.d.sealed then
    local words = ns.IsConfessor(ns.PlayerName()) and ns.Seal.Words(v.key)
    lines[#lines + 1] = words and ("|cffc8a0e0Under the seal:|r " .. words) or "|cff8a8a8aWhat they said is under the Confessor's seal.|r"
  end
  if s == "penance" then
    lines[#lines + 1] = "Penance set: " .. (v.ruling.penance or "") .. "\nThey say it is done."
    UI.Form({ title = "Absolution", width = 480, text = table.concat(lines, "\n"),
      buttons = { { "Absolve", function() ns.Vows.Absolve(v.key) end }, { "Not yet" } } })
    return
  end
  local opts = {}
  for _, p in ipairs(R.PENANCES) do opts[#opts + 1] = { p.name .. ": " .. p.text, p.text } end
  lines[#lines + 1] = "\nTo rule it broken, choose a penance (and adjust the words below), then Broken. To find no sin, Clear."
  UI.Form({ title = v.d.confessed and "A confession" or "A case before the Inquisitor", width = 560, options = opts, input = "", text = table.concat(lines, "\n"),
    buttons = {
      { "Broken", function(choice, words)
        local pen = (words and words ~= "") and words or choice
        if not pen then ns.Print("Choose or write a penance."); return true end
        ns.Vows.Rule(v.key, "broken", pen)
      end },
      { "Clear", function() ns.Vows.Rule(v.key, "cleared") end },
      { "Cancel" } } })
end

function UI.DeclareDialog()
  local tname, tguild = "", ""
  if UnitExists("target") and UnitIsPlayer("target") then
    local f = ns.War.Learn("target")
    if f and f.hostile then tname, tguild = f.name, f.guild or "" end
  end
  UI.Form({ title = "Declare Anathema", width = 440, input = tname,
    text = "Name the foe (First Surname), or leave it blank and give a guild below. Your target fills it in." ..
      (tguild ~= "" and ("\nTheir guild: <" .. tguild .. ">") or ""),
    buttons = { { "Next", function(_, name)
      C_Timer.After(0, function()
        UI.Form({ title = "Anathema", width = 440, input = "",
          text = (name ~= "" and ("Anathema on " .. name .. ". Their guild, to declare the whole guild instead (blank for just them):")
            or "The guild to declare Anathema:"),
          buttons = { { "Next", function(_, guild)
            C_Timer.After(0, function()
              UI.Form({ title = "Anathema", width = 440, input = "", text = "The reason, as it will be read at moot:",
                buttons = { { "Declare", function(_, reason)
                  local ok, err = ns.War.DeclareAnathema(guild ~= "" and "" or name, guild, reason)
                  if not ok and err then ns.Print(err) end
                end }, { "Cancel" } } })
            end)
          end }, { "Cancel" } } })
      end)
    end }, { "Cancel" } } })
end

function UI.LiftDialog()
  local opts = {}
  for key, d in ns.Data.Each("anathema") do opts[#opts + 1] = { (d.name or ("<" .. tostring(d.guild) .. ">")) .. (d.reason and (": " .. d.reason) or ""), key } end
  if #opts == 0 then UI.Info("Anathema", "No Anathema stands."); return end
  UI.Form({ title = "Lift an Anathema", width = 460, options = opts, text = "Choose the Anathema to lift.",
    buttons = { { "Lift", function(key) if key then ns.War.Lift(key) end end }, { "Cancel" } } })
end

function UI.OfficeDialog()
  local opts = {}
  for _, o in ipairs(R.OFFICES) do
    local h = ns.Data.OfficeHolder(o.key)
    opts[#opts + 1] = { o.name .. "  |cff8a8a8a(" .. (h and ns.Name(h) or "vacant") .. ")|r", o.key }
  end
  for _, c in ipairs(R.CHAPTERS) do
    local h = ns.Fellowship.PreceptorOf(c.key)
    opts[#opts + 1] = { "Castellan of the " .. c.name .. "  |cff8a8a8a(" .. (h and ns.Name(h) or "vacant") .. ")|r", "preceptor:" .. c.key }
  end
  UI.Form({ title = "Offices", width = 420, options = opts, text = "Choose an office.",
    buttons = { { "Appoint", function(office)
      if not office then return true end
      C_Timer.After(0, function()
        UI.Form({ title = "Appoint", width = 420, options = UI.MemberOptions(false), text = "Who holds it?",
          buttons = { { "Appoint", function(who)
            if not who then return true end
            if office:find("^preceptor:") then ns.Fellowship.SetPreceptor(office:sub(11), who) else ns.Data.SetOffice(office, who) end
          end }, { "Cancel" } } })
      end)
    end }, { "Make vacant", function(office) if office then ns.Data.SetOffice(office, nil) end end }, { "Cancel" } } })
end

-- The Vow of the Shield: asked after a fight in which a brother or sister fell nearby.
function UI.AskShield(key, names)
  UI.Form({ title = "The Vow of the Shield", width = 440,
    text = names .. " fell near you. Did you stand with them to the end?\n\n|cff9a9a9aAnswer on your honor. The shard cannot see it.|r",
    buttons = { { "I stood", function() ns.Print("The shard is satisfied.") end },
      { "I fled", function() ns.Vows.Confess(key, "Fled while " .. names .. " fell.") end } } })
end

function UI.ShrineDialog(key)
  local st = ns.Shrines.State(key)
  if not st.def or st.def.gone then return UI.Refresh() end
  local me = ns.PlayerName()
  local lines = { st.def.place, "", "State: " .. shrineState(st) }
  if st.desecrated then lines[#lines + 1] = ns.Name(st.desecratedVictim or "?") .. " fell here to " .. tostring(st.desecratedBy) .. ", " .. ns.Ago(st.desecratedAt) .. "." end
  if st.placed then
    local d = ns.Data.Get("shrines", key)
    local dist = ns.Shrines.Distance(ns.Shrines.Pos(), d.pos)
    lines[#lines + 1] = dist and (dist < 1000 and ("You are " .. math.floor(dist) .. " yards away.") or "You are far from it.") or "You are far from it."
  end
  local buttons = { { "Its lore", function() C_Timer.After(0, function() UI.ShrineLore(key) end) end } }
  if ns.IsHighClerist(me) then
    buttons[#buttons + 1] = { "Write lore", function() UI.EditLore(key) end }
    buttons[#buttons + 1] = { "Write verses", function() UI.EditVerses(key) end }
  end
  if ns.IAmOfficer() then
    buttons[#buttons + 1] = { st.placed and "Move it here" or "Place it here", function()
      local ok, err = ns.Shrines.PlaceHere(key)
      if not ok and err then ns.Print(err) end
    end }
  end
  if ns.IsHighClerist(me) and st.placed then
    buttons[#buttons + 1] = { st.active and "Rest it" or "Make active", function() ns.Shrines.SetActive(key, not st.active) end }
  end
  if ns.IsHighClerist(me) then
    buttons[#buttons + 1] = { "Take down", function()
      C_Timer.After(0, function()
        UI.Form({ title = "Take down " .. st.def.name .. "?", width = 420,
          text = st.def.custom and "It will be gone from the Order's shrines." or
            "One of the Rule's shrines. You can raise it again with New shrine and its exact name.",
          buttons = { { "Take it down", function() ns.Shrines.Remove(key); UI.Refresh() end }, { "Cancel" } } })
      end)
    end }
  end
  buttons[#buttons + 1] = { "Close" }
  UI.Form({ title = st.def.name, width = #buttons > 4 and 720 or 480, text = table.concat(lines, "\n"), buttons = buttons })
end

function UI.BookActions()
  local me = ns.PlayerName()
  local opts = {}
  if ns.IsHighClerist(me) then
    opts[#opts + 1] = { "Declare Anathema", "declare" }
    opts[#opts + 1] = { "Lift an Anathema", "lift" }
  end
  if ns.IsOfficer(me) then
    opts[#opts + 1] = { "Enter a Worthy Foe on the Roll", "worthy" }
    opts[#opts + 1] = { "Strike a name from the Roll of Worthy Foes", "strike" }
  end
  if ns.IsOfficer(me) or ns.Data.HoldsOffice(me, "relickeeper") then
    opts[#opts + 1] = { "Give the Grail to a bearer", "give" }
    opts[#opts + 1] = { "Lay the Grail up in keeping", "keep" }
  end
  UI.Form({ title = "Officer actions", width = 420, options = opts, text = "Choose what to do.",
    buttons = { { "Next", function(act)
      if not act then return true end
      C_Timer.After(0, function()
        if act == "declare" then UI.DeclareDialog()
        elseif act == "lift" then UI.LiftDialog()
        elseif act == "worthy" then
          local tname = ""
          if UnitExists("target") and UnitIsPlayer("target") then
            local f = ns.War.Learn("target")
            if f and f.hostile then tname = f.name end
          end
          UI.Form({ title = "Worthy Foe", width = 440, input = tname, text = "The foe's name (First Surname). Your target fills it in.",
            buttons = { { "Next", function(_, name)
              C_Timer.After(0, function()
                UI.Form({ title = "Worthy Foe", width = 440, input = "", text = "Why are they worthy? (read at moot)",
                  buttons = { { "Enter on the Roll", function(_, note)
                    local ok, err = ns.War.AddWorthy(name, note)
                    if not ok and err then ns.Print(err) end
                  end }, { "Cancel" } } })
              end)
            end }, { "Cancel" } } })
        elseif act == "strike" then
          local wopts = {}
          for k, d in ns.Data.Each("worthy") do wopts[#wopts + 1] = { d.name, k } end
          if #wopts == 0 then UI.Info("Worthy Foes", "No names on the Roll."); return end
          UI.Form({ title = "Strike from the Roll", width = 420, options = wopts, text = "A Worthy Foe who breaks the code is struck from the Roll.",
            buttons = { { "Strike", function(k) if k then ns.War.StrikeWorthy(k) end end }, { "Cancel" } } })
        elseif act == "give" then
          UI.Form({ title = "The Grail", width = 420, options = UI.MemberOptions(false),
            text = "Who carries the Grail? They need " .. ns.Rules.RELIC_GRACE .. " Grace and must not be under penance.",
            buttons = { { "Give", function(who)
              if not who then return true end
              local ok, err = ns.War.GiveRelic(who)
              if not ok and err then ns.Print(err) end
            end }, { "Cancel" } } })
        elseif act == "keep" then
          ns.War.KeepRelic()
        end
      end)
    end }, { "Cancel" } } })
end

function UI.SoundDialog()
  local opts = {}
  for _, c in ipairs(R.CALLS) do
    if c.key ~= "moot" then opts[#opts + 1] = { "|cffe8d27a" .. c.name .. "|r  " .. c.desc, c.key } end
  end
  UI.Form({ title = "Sound the bell", width = 440, options = opts, default = "muster", input = "",
    text = "Choose the call, then say where and when (everyone with the shard is told, with the bells).",
    buttons = { { "Next", function(kind, text)
      if not kind then return true end
      local me = ns.PlayerName()
      local aud = {}
      if ns.Herald.MayCall(me, kind) then aud[#aud + 1] = { "|cffe8d27aThe whole Order|r", "all" } end
      for _, c in ipairs(R.CHAPTERS) do
        if ns.Herald.MayCall(me, kind, c.key) then aud[#aud + 1] = { c.name .. " only (" .. c.region .. ")", c.key } end
      end
      C_Timer.After(0, function()
        UI.Form({ title = "Who is called?", width = 420, options = aud, default = aud[1] and aud[1][2],
          text = "A chapter call reaches only that chapter's members.",
          buttons = { { "Sound it", function(who)
            if not who then return true end
            local ok, err = ns.Herald.Call(kind, text, who ~= "all" and who or nil)
            if not ok and err then ns.Print(err) end
          end }, { "Cancel" } } })
      end)
    end }, { "Cancel" } } })
end

function UI.AskCall(key, d, def)
  UI.Form({ title = def.name, width = 420,
    text = ns.Name(d.by) .. " calls the Order:\n\n|cffffffff" .. (d.text or "") .. "|r\n\nWill you answer?",
    buttons = { { def.asks[1], function() ns.Herald.Answer(key, true); ns.Print("You answered: " .. def.asks[1] .. ".") end },
      { def.asks[2], function() ns.Herald.Answer(key, false); ns.Print("You sent word: " .. def.asks[2] .. ".") end } } })
end

function UI.CallDialog(key)
  local d = ns.Data.Get("calls", key)
  if not d then return end
  local def = R.CALL[d.kind]
  local a = ns.Herald.Answers(key)
  local lines = { (d.text or ""), "|cff8a8a8aCalled by " .. ns.Name(d.by) .. ", " .. ns.FormatDateTime(d.at) .. "|r" }
  local buttons = {}
  if def.asks then
    lines[#lines + 1] = ""
    lines[#lines + 1] = "|cff8fd16bComing (" .. #a.yes .. "):|r " .. (#a.yes > 0 and table.concat(a.yes, ", ") or "no one yet")
    lines[#lines + 1] = "|cffb04a3aCannot come (" .. #a.no .. "):|r " .. (#a.no > 0 and table.concat(a.no, ", ") or "no one")
    if d.credited then lines[#lines + 1] = "\nAttendance credited by " .. ns.Name(d.creditedBy) .. " (" .. (d.attended or 0) .. " members)." end
    if not a.mine then
      buttons[#buttons + 1] = { def.asks[1], function() ns.Herald.Answer(key, true) end }
      buttons[#buttons + 1] = { def.asks[2], function() ns.Herald.Answer(key, false) end }
    end
    if ns.Herald.MayCredit(ns.PlayerName(), d) and def.grace and not d.credited then
      buttons[#buttons + 1] = { "Credit attendance", function() C_Timer.After(0, function() UI.CreditDialog(key) end) end }
    end
  end
  buttons[#buttons + 1] = { "Close" }
  UI.Form({ title = def.name, width = 500, text = table.concat(lines, "\n"), buttons = buttons })
end

-- Tick everyone who came. Those who answered yes, or who are in your group now, start ticked.
function UI.CreditDialog(key)
  local d = ns.Data.Get("calls", key)
  local def = R.CALL[d.kind]
  local a = ns.Herald.Answers(key)
  local pre = {}
  for _, n in ipairs(a.yes) do pre[n] = true end
  for _, w in ipairs(ns.Witness.Nearby()) do pre[w.name] = true end
  local opts = {}
  for _, o in ipairs(UI.MemberOptions(false)) do opts[#opts + 1] = o end
  UI.Form({ title = "Who came to " .. def.name .. "?", width = 440, options = opts, multi = true, default = pre,
    text = "Tick everyone who came. Each earns Grace: " .. R.SOURCES[def.grace].name .. ".",
    buttons = { { "Credit them", function(set)
      local ok, n = ns.Herald.Credit(key, set or {})
      if ok then ns.Print("Credited " .. n .. " for " .. def.name .. ".") elseif n then ns.Print(n) end
    end }, { "Cancel" } } })
end

-- "Chapter of Southshore  ·  sponsor Hilda  ·  shield-sibling Pip  ·  marks 2/6"
function UI.RecordLine(name)
  local F = ns.Fellowship
  local prof = F.Profile(name)
  local parts = { "|cffe8d27a" .. F.ChapterName(prof and prof.chapter) .. "|r" }
  local sp = F.SponsorOf(name)
  if sp then parts[#parts + 1] = "sponsor " .. ns.Name(sp) end
  local sib = F.SiblingOf(name)
  if sib then parts[#parts + 1] = "shield-sibling " .. sib end
  local n = 0
  for _ in pairs(F.MarksOf(name)) do n = n + 1 end
  parts[#parts + 1] = "marks " .. n .. "/" .. #R.MARK_SHRINES
  return table.concat(parts, "   |cff8a8a8a-|r   ")
end

function UI.BondsDialog()
  local me = ns.PlayerName()
  local F = ns.Fellowship
  local named = F.NamedSibling(me)
  local sib = F.SiblingOf(me)
  local lines = {
    "|cffe8d27aShield-sibling:|r " .. (sib and sib or (named and (ns.Name(named) .. " (waiting for them to name you)") or "none")),
    "|cffe8d27aYour sponsor:|r " .. (F.SponsorOf(me) and ns.Name(F.SponsorOf(me)) or "none"),
    "|cffe8d27aYou sponsor:|r " .. (#F.Sponsored(me) > 0 and table.concat(F.Sponsored(me), ", ") or "no one"),
    "",
    "A shield-sibling bond holds when both name each other. Sponsoring a Pilgrim takes " .. R.SPONSOR_GRACE .. " Grace.",
  }
  UI.Form({ title = "Bonds", width = 480, text = table.concat(lines, "\n"), buttons = {
    { "Shield-sibling", function()
      C_Timer.After(0, function()
        UI.Form({ title = "Shield-sibling", width = 420, options = UI.MemberOptions(true), text = "Who stands at your side?",
          buttons = { { "Name them", function(who)
            if not who then return true end
            local ok, err = F.NameSibling(who)
            if not ok and err then ns.Print(err) end
          end }, { "Release", function() F.NameSibling(nil) end }, { "Cancel" } } })
      end)
    end },
    { "Sponsor a Pilgrim", function()
      C_Timer.After(0, function()
        local opts = {}
        for _, n in ipairs(ns.rosterList) do
          local k = ns.RankKey(n)
          if (k == "pilgrim" or k == "confrater") and not F.SponsorOf(n) and n ~= me then opts[#opts + 1] = { ns.ColorName(n), n } end
        end
        if #opts == 0 then UI.Info("Sponsor", "Every Pilgrim already has a sponsor."); return end
        UI.Form({ title = "Sponsor a Pilgrim", width = 420, options = opts, text = "Which Pilgrim will you stand for?",
          buttons = { { "Stand sponsor", function(who)
            if not who then return true end
            local ok, err = F.Sponsor(who)
            if not ok and err then ns.Print(err) end
          end }, { "Cancel" } } })
      end)
    end },
    { "Close" } } })
end

function UI.EpithetDialog(name)
  local F = ns.Fellowship
  local opts = {}
  for _, e in ipairs(F.EpithetsOf(name)) do
    if e.key then opts[#opts + 1] = { e.text, e.key } end
  end
  UI.Form({ title = "Epithets of " .. ns.Short(name), width = 420, input = "", options = #opts > 0 and opts or nil,
    text = "Write a new epithet to award (\"the Unbroken\"), or choose one to strip.",
    buttons = { { "Award", function(_, text)
      local ok, err = F.AwardEpithet(name, text)
      if not ok and err then ns.Print(err) end
    end }, { "Strip", function(key) if key then F.StripEpithet(key) end end }, { "Close" } } })
end

----------------------------------------------------------------------
-- The High Clerist's calls
----------------------------------------------------------------------
function UI.PresideDialog()
  local opts = {}
  for _, x in ipairs(R.SESSIONS) do opts[#opts + 1] = { "|cffe8d27a" .. x.name .. "|r  " .. x.desc, x.key } end
  UI.Form({ title = "Preside", width = 440, options = opts, default = "rollcall",
    text = "Members who target you will be asked to answer. Stand where they can find you.",
    buttons = { { "Next", function(kind)
      if not kind then return true end
      C_Timer.After(0, function()
        if kind == "oath" then
          local ok, key = ns.Preside.Start("oath", "")
          if ok then UI.PresideWindow(key) elseif key then ns.Print(key) end
        elseif kind == "rollcall" then
          UI.Form({ title = "Roll call", width = 420, input = "", text = "The occasion (optional), e.g. \"Moot at the Cathedral\":",
            buttons = { { "Begin", function(_, text)
              local ok, key = ns.Preside.Start("rollcall", text)
              if ok then UI.PresideWindow(key) elseif key then ns.Print(key) end
            end }, { "Cancel" } } })
        else
          local qs = {}
          for _, x in ipairs(ns.Treasury.Questions()) do qs[#qs + 1] = { x.d.text .. "  |cff8a8a8a(" .. ns.Short(x.d.who) .. ")|r", x.key } end
          UI.Form({ title = "Vote", width = 520, input = "", options = #qs > 0 and qs or nil,
            text = "The question put to the Sworn:" .. (#qs > 0 and "\n|cff9a9a9aWrite one, or choose one the Order has proposed.|r" or ""),
            buttons = { { "Next", function(picked, q)
              local from = picked and ns.Data.Get("questions", picked)
              if from then q = from.text end
              C_Timer.After(0, function()
                UI.Form({ title = "Vote", width = 460, input = "Aye, Nay", text = "The choices, separated by commas:",
                  buttons = { { "Put it to the vote", function(_, optText)
                    local options = {}
                    for o in tostring(optText or ""):gmatch("[^,]+") do
                      o = ns.Clean(o, 40)
                      if o ~= "" and #options < 6 then options[#options + 1] = o end
                    end
                    local ok, key = ns.Preside.Start("vote", q, options)
                    if ok and from then ns.Treasury.QuestionAsked(picked) end
                    if ok then UI.PresideWindow(key) elseif key then ns.Print(key) end
                  end }, { "Cancel" } } })
              end)
            end }, { "Cancel" } } })
        end
      end)
    end }, { "Cancel" } } })
end

local presideWin
function UI.PresideWindow(key)
  local d = ns.Data.Get("sessions", key)
  if not d then return end
  if not presideWin then
    local f = CreateFrame("Frame", "ShieldshardPreside", UIParent, "BackdropTemplate")
    UI.Backdrop(f)
    f:SetSize(380, 340)
    f:SetPoint("RIGHT", -60, 40)
    f:SetFrameStrata("HIGH")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.title = f:CreateFontString(nil, "OVERLAY")
    UI.Title(f.title, 17)
    f.title:SetPoint("TOP", 0, -18)
    f.text = UI.TextBox(f)
    f.text:SetPoint("TOPLEFT", 16, -42)
    f.text:SetPoint("BOTTOMRIGHT", -16, 48)
    f.closeBtn = UI.Button(f, "Close the call", 140, 24)
    f.closeBtn:SetPoint("BOTTOMLEFT", 16, 16)
    local x = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    x:SetPoint("TOPRIGHT", -4, -4)
    presideWin = f
  end
  local f = presideWin
  f.key = key
  f.title:SetText(R.SESSION[d.kind].name)
  local resp = ns.Preside.Responses(key)
  local lines = { d.text ~= "" and ("|cffffffff" .. d.text .. "|r") or nil }
  if d.kind == "vote" then
    local t = ns.Preside.Tally(key)
    for i, o in ipairs(d.options or {}) do lines[#lines + 1] = string.format("|cffe8d27a%s|r  %d", o, t.counts[i] or 0) end
    lines[#lines + 1] = ""
  end
  local names = {}
  for who, choice in pairs(resp) do
    local what = choice == "present" and "present" or choice == "sworn" and "|cff8fd16bswears|r" or choice == "renewed" and "renews"
      or (d.options and d.options[choice]) or tostring(choice)
    if d.kind == "vote" and not ns.Preside.CanVote(who) then what = what .. " |cff8a8a8a(not counted)|r" end
    names[#names + 1] = who .. ": " .. what
  end
  table.sort(names)
  lines[#lines + 1] = #names .. " answered" .. (ns.Preside.IsOpen(d) and "" or " |cff8a8a8a(closed)|r")
  for _, n in ipairs(names) do lines[#lines + 1] = "  " .. n end
  f.text:SetText(table.concat(lines, "\n"))
  f.closeBtn:SetShown(ns.Preside.IsOpen(d) and ns.SameName(d.by, ns.PlayerName()))
  f.closeBtn:SetText(d.kind == "oath" and "Confirm and close" or "Close the call")
  f.closeBtn:SetScript("OnClick", function()
    if d.kind == "oath" then
      local opts, pre = {}, {}
      for who, choice in pairs(resp) do
        if choice == "sworn" or choice == "renewed" then opts[#opts + 1] = { who .. " (" .. choice .. ")", who }; pre[who] = true end
      end
      table.sort(opts, function(a, b) return a[2] < b[2] end)
      if #opts == 0 then ns.Preside.Close(key, {}); UI.PresideWindow(key); return end
      UI.Form({ title = "Confirm the oaths", width = 420, options = opts, multi = true, default = pre,
        text = "Untick anyone whose oath you do not accept. The rest are recorded, with all present as witnesses.",
        buttons = { { "Confirm", function(set) ns.Preside.Close(key, set or {}); UI.PresideWindow(key) end }, { "Cancel" } } })
    else
      local ok, result = ns.Preside.Close(key)
      if ok then ns.Print(R.SESSION[d.kind].name .. " closed: " .. result .. ".") end
      UI.PresideWindow(key)
    end
  end)
  f:Show()
end

ns.On("SESSION_CHANGED", function(key)
  if presideWin and presideWin:IsShown() and presideWin.key == key then UI.PresideWindow(key) end
end)

function UI.SessionDialog(key)
  local d = ns.Data.Get("sessions", key)
  if not d then return end
  if ns.SameName(d.by, ns.PlayerName()) or ns.IAmOfficer() then UI.PresideWindow(key); return end
  local lines = { R.SESSION[d.kind].name .. ", presided by " .. ns.Name(d.by) .. (d.text ~= "" and (": " .. d.text) or "") }
  if ns.Preside.IsOpen(d) then
    lines[#lines + 1] = "\nTarget " .. ns.Name(d.by) .. " to answer."
  else
    lines[#lines + 1] = "\nClosed" .. (d.result and (": " .. d.result) or "") .. "."
  end
  UI.Info(R.SESSION[d.kind].name, table.concat(lines, "\n"))
end

function UI.AnswerSession(key, d)
  local me = ns.PlayerName()
  local by = ns.Name(d.by)
  if d.kind == "rollcall" then
    UI.Form({ title = "Roll call", width = 380, text = by .. " calls the roll" .. (d.text ~= "" and (": " .. d.text) or "") .. ".",
      buttons = { { "Present", function() ns.Preside.Respond(key, "present") end }, { "Not now" } } })
  elseif d.kind == "vote" then
    if not ns.Preside.CanVote(me) then
      UI.Info("A vote", by .. " puts a question to the Sworn: " .. d.text .. "\n\nOnly the Sworn vote. You may still speak at moot.")
      return
    end
    local opts = {}
    for i, o in ipairs(d.options or {}) do opts[#opts + 1] = { o, i } end
    UI.Form({ title = "A vote", width = 420, options = opts, text = by .. " puts the question to the Sworn:\n\n|cffffffff" .. d.text .. "|r",
      buttons = { { "Cast my vote", function(choice)
        if not choice then return true end
        local ok, err = ns.Preside.Respond(key, choice)
        if not ok and err then ns.Print(err) end
      end }, { "Abstain" } } })
  elseif d.kind == "oath" then
    local step = ns.RankStep(me)
    local text = "|cffffffff" .. table.concat(R.OATH, "\n") .. "|r"
    if step >= R.RANK_STEP.sworn then
      UI.Form({ title = "Renew the Oath", width = 560, text = by .. " receives the Oath.\n\n" .. text,
        buttons = { { "Speak it aloud", function()
          ns.Preside.ClearShown(key)
          ns.Rites.OpenOath("The Oath", "Kneel before " .. by .. " and speak each line. Then target them again to renew it.")
        end }, { "I renew it", function() ns.Preside.Respond(key, "renewed") end }, { "Not now" } } })
    elseif step >= R.RANK_STEP.companion then
      UI.Form({ title = "The Oath", width = 600, text = by .. " receives your Oath. Speak it aloud, then swear.\n\n" .. text,
        buttons = { { "Speak it aloud", function()
          ns.Preside.ClearShown(key)
          ns.Rites.OpenOath("The Oath", "Kneel before " .. by .. " and speak each line. Then target them again to swear.")
        end }, { "By Light and shield, I swear", function() ns.Preside.Respond(key, "sworn") end }, { "Not yet" } } })
    else
      UI.Info("The Oath", "Pilgrims learn the Oath; they do not yet swear it.\n\n" .. text)
    end
  end
end
