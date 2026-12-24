-- Shieldshard: the story as members read it, and the storyteller's desk.
local ADDON, ns = ...
local UI, R, Camps, Goals = ns.UI, ns.Rules, ns.Camps, ns.Goals

local GREY, GOLD, GREEN, RED, PALE, WARM = "|cff8a8a8a", "|cffe8d27a", "|cff8fd16b", "|cffd07060", "|cffd8d0b8", "|cfff0e8d0"
local function me() return ns.PlayerName() end
local function after(fn) C_Timer.After(0, fn) end
local function s(n, one, many) return n .. " " .. (n == 1 and one or many) end
local NEED = { all = "All of this", any = "Any one of these", hand = "When the storyteller says" }

----------------------------------------------------------------------
-- Story, today: notes first, then the chapter, then the writ
----------------------------------------------------------------------
local function buildStory(p)
  local box = CreateFrame("Frame", nil, p, "BackdropTemplate")
  UI.Backdrop(box, true)
  box:SetPoint("TOPLEFT")
  box:SetPoint("BOTTOMRIGHT", 0, 34)
  local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 8, -8)
  scroll:SetPoint("BOTTOMRIGHT", -28, 8)
  local c = CreateFrame("Frame", nil, scroll)
  c:SetSize(810, 1)
  scroll:SetScrollChild(c)
  p.c, p.scroll = c, scroll
  local W = 800
  p.note = CreateFrame("Frame", nil, c, "BackdropTemplate")
  UI.Backdrop(p.note, true)
  if p.note.SetBackdropColor then p.note:SetBackdropColor(0.26, 0.22, 0.10, 0.9) end
  p.note.text = UI.Label(p.note, "", "GameFontHighlight", W - 24)
  p.note.text:SetPoint("TOPLEFT", 12, -9)
  p.tale = UI.Label(c, "", "GameFontNormalSmall", W)
  p.title = c:CreateFontString(nil, "OVERLAY")
  UI.Title(p.title, 23)
  p.title:SetWidth(W)
  p.title:SetJustifyH("LEFT")
  p.body = UI.Label(c, "", "GameFontHighlight", W - 60)
  if p.body.SetSpacing then p.body:SetSpacing(3) end
  p.asks = UI.Label(c, "", "GameFontNormal", W)
  p.goals = {}
  for i = 1, 3 do
    local g = CreateFrame("Frame", nil, c)
    g:SetSize(W, 34)
    g.text = UI.Label(g, "", "GameFontHighlight", 560)
    g.text:SetPoint("TOPLEFT", 0, 0)
    g.bar = CreateFrame("Frame", nil, g, "BackdropTemplate")
    UI.Backdrop(g.bar, true)
    g.bar:SetSize(560, 12)
    g.bar:SetPoint("TOPLEFT", 0, -17)
    g.fill = g.bar:CreateTexture(nil, "ARTWORK")
    g.fill:SetPoint("TOPLEFT", 2, -2)
    g.fill:SetPoint("BOTTOMLEFT", 2, 2)
    g.n = UI.Label(g, "", "GameFontHighlightSmall", 210)
    g.n:SetPoint("LEFT", g.bar, "RIGHT", 10, 0)
    p.goals[i] = g
  end
  p.who = UI.Label(c, "", "GameFontHighlightSmall", W)
  p.q = UI.Label(c, "", "GameFontNormal", W)
  p.opts = {}
  for i = 1, 4 do
    p.opts[i] = UI.Button(c, "", 460, 24)
    p.opts[i].n = UI.Label(p.opts[i], "", "GameFontHighlightSmall", 180)
    p.opts[i].n:SetPoint("LEFT", p.opts[i], "RIGHT", 10, 0)
  end
  p.writ = UI.Label(c, "", "GameFontHighlight", W)
  p.past = UI.Button(p, "Earlier chapters", 140, 24, function() UI.SelectTab("tales") end)
  p.past:SetPoint("BOTTOMLEFT", 0, 2)
  p.read = UI.Button(p, "Today's writ", 110, 24, function() UI.SelectTab("writ") end)
  p.read:SetPoint("LEFT", p.past, "RIGHT", 8, 0)
  p.leave = UI.Button(p, "Leave a note", 120, 24, function() UI.NoteDialog() end)
  p.leave:SetPoint("LEFT", p.read, "RIGHT", 8, 0)
end

local function refreshStory(p)
  local y = 4
  local function at(f, gap, h) f:ClearAllPoints(); f:SetPoint("TOPLEFT", p.c, "TOPLEFT", 6, -y); f:Show(); y = y + (h or f:GetStringHeight() or 14) + (gap or 8) end
  local function text(f, t, gap) if t and t ~= "" then f:SetText(t); at(f, gap) else f:SetText(""); f:Hide() end end
  local c = Camps.Now()
  local notes = c and Camps.Notes(c.id) or {}
  if #notes > 0 then
    local l = { GOLD .. (#notes == 1 and "A note from the storyteller" or "Notes from the storyteller") .. "|r" }
    for i, n in ipairs(notes) do if i <= 3 then l[#l + 1] = n.d.text .. "  " .. GREY .. ns.Short(n.d.by) .. ", " .. ns.Ago(n.d.at) .. "|r" end end
    p.note.text:SetText(table.concat(l, "\n"))
    local h = (p.note.text:GetStringHeight() or 30) + 20
    p.note:SetSize(796, h)
    at(p.note, 12, h)
  else p.note:Hide() end
  local a = c and Camps.Current(c.id)
  local st = a and Camps.State(a.d)
  text(p.tale, c and (c.d.title .. (a and (", chapter " .. a.d.n) or "")) or nil, 2)
  text(p.title, a and a.d.title or c and "Between chapters" or "No tale is being told", 6)
  text(p.body, a and a.d.text or c and (PALE .. "The next chapter is not yet written in the stars. Watch this page.|r") or
    (GREY .. "When the Order's next story begins, it is told here, chapter by chapter, and each asks something of us all.|r"), 14)
  text(p.asks, a and #a.d.goals > 0 and (a.d.need == "any" and #a.d.goals > 1 and "Any one of these turns the page" or a.d.need == "hand" and "What the chapter asks" or "What the chapter asks of us all") or nil, 6)
  for i, g in ipairs(p.goals) do
    local x = st and st.goals[i]
    if x then
      g.text:SetText((x.done and GREEN or WARM) .. Goals.Title(x.g) .. "|r")
      g.n:SetText(x.done and GREEN .. "Done|r" or Goals.Progress(x.g, x.n))
      g.fill:SetWidth(math.max(1, 556 * math.min(1, x.n / x.g.count)))
      g.fill:SetColorTexture(x.done and 0.45 or 0.72, x.done and 0.62 or 0.24, x.done and 0.3 or 0.18, 1)
      g.fill:SetShown(x.n > 0)
      at(g, 6, 32)
    else g:Hide() end
  end
  local who = {}
  for i, x in ipairs(st and st.by or {}) do if i <= 10 then who[i] = ns.ColorName(x.who) end end
  if st and #st.by > 10 then who[#who + 1] = "and " .. (#st.by - 10) .. " more" end
  local ends = a and #a.d.goals > 0 and a.d.at + R.CHAPTER_DAYS * 86400 or nil
  text(p.who, st and ((#who > 0 and (GOLD .. "Who has lent a hand:|r " .. table.concat(who, ", ")) or #a.d.goals > 0 and GREY .. "No one has lent a hand yet.|r" or "") ..
    (st.met and ("\n" .. GREEN .. "The work of this chapter is done.|r " .. (a.d.choice and "Now choose." or "The page will turn when the storyteller is in the world.")) or
      ends and ends - ns.Now() < 7 * 86400 and ("\n" .. GREY .. ns.Left(ends) .. " to do it.|r") or "")) or nil, 14)
  local v = a and a.d.choice and Camps.Votes(a.key, a.d)
  text(p.q, v and a.d.choice.q or nil, 6)
  for i, b in ipairs(p.opts) do
    local o = v and a.d.choice.opts[i]
    if o then
      b:SetText(o)
      b.n:SetText(s(v.counts[i], "voice", "voices") .. (v.mine == i and ("  " .. GREEN .. "yours|r") or ""))
      b:SetEnabled(v.mine ~= i)
      b:SetScript("OnClick", function() local ok, why = Camps.Vote(a.key, i); if not ok and why then ns.Print(why) end UI.Refresh() end)
      at(b, 4, 24)
    else b:Hide() end
  end
  if v then y = y + 10 end
  local w = ns.Writs.Now()
  local ws = w and Goals.State(w.g)
  text(p.writ, GOLD .. "Today's writ|r\n" .. (w and (Goals.Title(w.g) .. ". " .. (ws.done and GREEN .. "Answered.|r" or Goals.Progress(w.g, ws.n) .. ".") .. (w.d.text ~= "" and ("\n" .. PALE .. w.d.text .. "|r") or "")) or
    GREY .. "None stands.|r"), 8)
  p.c:SetHeight(y + 10)
  p.leave:SetShown(c ~= nil and Camps.MayTell(me()))
end
UI.PAGES.story = { buildStory, refreshStory }
function UI.OpenStory() UI.Toggle(true); UI.SelectTab("story") end

function UI.NoteDialog()
  UI.Editor({ title = "A note from the storyteller", max = R.NOTE_TEXT, label = "Leave it", text = "It stands at the top of everyone's Story page, and the Order is told.",
    save = function(t) local ok, why = Camps.Note(t); if not ok then ns.Print(why or "The shard would not take it."); return true end UI.Refresh() end })
end

----------------------------------------------------------------------
-- Tales told: every chapter opened, to read again
----------------------------------------------------------------------
function UI.ReadChapter(key)
  local d = ns.Data.Get("acts", key)
  if not d then return end
  local st, l = Camps.State(d), { WARM .. d.text .. "|r" }
  if #d.goals > 0 then
    l[#l + 1] = ""
    for _, x in ipairs(st.goals) do l[#l + 1] = (x.done and GREEN .. "+ " or GREY .. "- ") .. Goals.Title(x.g) .. ": " .. Goals.Progress(x.g, x.n) .. "|r" end
  end
  if d.hands or #st.by > 0 then
    local n = {}
    for i, x in ipairs(st.by) do n[i] = x.who end
    l[#l + 1] = GOLD .. "By the hand of:|r " .. (d.hands or table.concat(n, ", "))
  end
  if d.choice then l[#l + 1] = ""; l[#l + 1] = GOLD .. d.choice.q .. "|r " .. (d.chosen and d.choice.opts[d.chosen] .. "." or GREY .. "Not yet chosen.|r") end
  if d.close then l[#l + 1] = ""; l[#l + 1] = WARM .. d.close .. "|r" end
  UI.ReadText(d.title, table.concat(l, "\n"))
end
UI.PAGES.tales = { UI.BuildRows, function(p)
  local list = {}
  for _, c in ipairs(Camps.List()) do
    list[#list + 1] = { c.d.title, (c.d.blurb ~= "" and (c.d.blurb .. "\n") or "") .. GREY .. (c.d.ended and ("Told " .. ns.FormatDate(c.d.at) .. " to " .. ns.FormatDate(c.d.ended)) or ("Begun " .. ns.FormatDate(c.d.at))) .. ".|r" }
    for _, a in ipairs(Camps.Acts(c.id)) do
      list[#list + 1] = { "     " .. PALE .. "Chapter " .. a.d.n .. "|r", a.d.title .. (a.d.ended and "" or ("  " .. GREEN .. "being told|r")), "Read", function() UI.ReadChapter(a.key) end }
    end
  end
  p:Draw({ lead = "Every chapter the Order has lived.", rows = list, empty = "No tale has been told yet." })
end }

----------------------------------------------------------------------
-- A page to read
----------------------------------------------------------------------
local reader
function UI.ReadText(title, text)
  if not reader then
    local f = CreateFrame("Frame", "ShieldshardReader", UIParent, "BackdropTemplate")
    UI.Backdrop(f)
    f:SetSize(620, 480)
    f:SetPoint("CENTER", 30, -10)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.title = f:CreateFontString(nil, "OVERLAY")
    UI.Title(f.title, 20)
    f.title:SetPoint("TOP", 0, -18)
    f.text = UI.TextBox(f)
    f.text:SetPoint("TOPLEFT", 18, -46)
    f.text:SetPoint("BOTTOMRIGHT", -18, 18)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    tinsert(UISpecialFrames, "ShieldshardReader")
    reader = f
  end
  reader.title:SetText(title)
  reader:Show()
  reader.text:SetText(text)
end

----------------------------------------------------------------------
-- Toolset: campaigns
----------------------------------------------------------------------
function UI.TurnPage()
  local c = Camps.Now()
  local a = c and Camps.Current(c.id)
  local t = c and Camps.TaleOf(c.id)
  if not c then return end
  if not t then ns.Print("The rest of this tale is on another computer. Bring it here with \"Read in a tale\"."); return end
  local function go(pick)
    local ok, why = Camps.Advance(pick)
    if not ok then ns.Print(why) elseif why == "ended" then ns.Print("The tale is told.") end
    UI.Refresh()
  end
  if not a then go(); return end
  local st = Camps.State(a.d)
  local function follows(pick) local to = Camps.Leads(t, t.idx or 0, pick); return to == 0 and "the end" or t.chapters[to].title end
  if a.d.choice then
    local v, opts = Camps.Votes(a.key, a.d), {}
    for i, o in ipairs(a.d.choice.opts) do opts[i] = { o .. "  " .. GOLD .. s(v.counts[i], "voice", "voices") .. "|r  " .. GREY .. "leads to " .. follows(i) .. "|r", i } end
    UI.Form({ title = a.d.choice.q, width = 580, options = opts, default = v.lead,
      text = (v.total == 0 and "No one has spoken yet." or not v.lead and "The voices are level. The storyteller decides." or "The Order leans one way. It is chosen for you below.") .. (#a.d.goals > 0 and not st.met and ("\n" .. RED .. "The work of this chapter is not done yet.|r") or ""),
      buttons = { { "Turn the page", function(k) if not k then return true end go(k) end }, { "Not yet" } } })
  else
    UI.Confirm("Close \"" .. a.d.title .. "\" and go on to " .. follows() .. "?" .. (#a.d.goals > 0 and not st.met and ("\n\n" .. RED .. "The work of this chapter is not done yet.|r") or ""), function() go() end, "Turn the page")
  end
end

function UI.ReadInTale()
  UI.Editor({ title = "Read in a tale", max = 60000, label = "Read it in", text = "Paste a tale written as text. To see how one is written, open any tale and press \"Write it out\", or press \"See an example\" in the toolset.",
    save = function(text)
      local t, why = Camps.Read(text)
      if not t then ns.Print(why); return true end
      local _, on = Camps.Keep(t)
      ns.Print("\"" .. t.title .. "\" is on your desk: " .. s(#t.chapters, "chapter", "chapters") .. ". " .. (on or "Only you can see it."))
      UI.Refresh()
    end })
end

UI.PAGES.camps = { UI.BuildRows, function(p)
  local list, c = {}, Camps.Now()
  if c then
    local t, a = Camps.TaleOf(c.id), Camps.Current(c.id)
    local st = a and Camps.State(a.d)
    list[1] = { c.d.title, (a and ("Chapter " .. a.d.n .. ", " .. a.d.title .. ". " .. (#a.d.goals > 0 and (st.done .. " of " .. #a.d.goals .. " done. ") or "") .. (st.met and (GREEN .. "Its work is done.|r") or "")) or "Between chapters.") ..
      "\n" .. GREY .. (t and "The rest is on this computer." or "The rest is on another computer: only that shard can turn the page.") .. "|r", t and "Turn the page" or nil, UI.TurnPage, st and st.met or not a }
    for _, n in ipairs(Camps.Notes(c.id)) do
      list[#list + 1] = { "A note", n.d.text .. "\n" .. GREY .. ns.Short(n.d.by) .. ", " .. ns.Ago(n.d.at) .. "|r", "Take it down", function() Camps.StrikeNote(n.key); UI.Refresh() end }
    end
  end
  local tales = {}
  for _, t in pairs(Camps.Tales()) do tales[#tales + 1] = t end
  table.sort(tales, function(x, y) return (x.at or 0) > (y.at or 0) end)
  for _, t in ipairs(tales) do
    local why = Camps.Faults(t)
    list[#list + 1] = { t.title, s(#t.chapters, "chapter", "chapters") .. ". " .. (t.camp and (GREEN .. "Being told.|r") or why and (RED .. "Unfinished:|r " .. why) or "Ready to be told.") .. "\n" .. GREY .. "Only you can see this.|r", "Open the desk", function() UI.TaleDesk(t.id) end }
  end
  local acts = { { "New tale", function() local t = Camps.NewTale(); UI.TaleDesk(t.id); UI.Refresh() end }, { "Read in a tale", UI.ReadInTale, 130 },
    { "See an example", function() UI.CopyBox("How a tale is written", Camps.SAMPLE) end, 130 } }
  if c then acts[#acts + 1] = { "Leave a note", UI.NoteDialog, 120 }
    acts[#acts + 1] = { "End the tale", function() UI.Confirm("End " .. c.d.title .. " here? Its chapters can still be read.", function() local ok, why = Camps.End(); if not ok then ns.Print(why) end UI.Refresh() end, "End it") end, 120 } end
  p:Draw({ lead = "A story in chapters, each with work for the whole Order. What is still to come stays on this computer until you open it.", rows = list, acts = acts, empty = "Your desk is clear. Begin a new tale, or read one in." })
end }

----------------------------------------------------------------------
-- Toolset: writs and pages
----------------------------------------------------------------------
UI.PAGES.twrits = { UI.BuildRows, function(p)
  local list, w, blocked = {}, ns.Writs.Now(), ns.Writs.Blocked()
  if w then
    local st = Goals.State(w.g)
    list[1] = { "Today's writ", Goals.Title(w.g) .. ". " .. Goals.Progress(w.g, st.n) .. ".", "Read it", function() UI.SelectTab("writ") end }
  end
  if not blocked then for _, i in ipairs(ns.Writs.Suggest()) do list[#list + 1] = { i.title, i.why .. " " .. GREY .. Goals.Title({ deed = i.spec.deed, place = i.spec.place, count = i.spec.count }) .. ".|r", "Use it", function() UI.WritMaker(i.spec) end } end end
  p:Draw({ lead = blocked or "One writ a day. The shard suggests what the road needs.", rows = list, acts = not blocked and { { "Write a writ", function() UI.WritMaker() end } } or nil, empty = "Nothing stands today." })
end }
UI.PAGES.tpages = { UI.BuildRows, function(p)
  local list = {}
  for _, x in ipairs(ns.Pages.List(true)) do
    local found = 0
    for _, d in ns.Data.Each("found") do if d.page == x.id then found = found + 1 end end
    list[#list + 1] = { x.d.title, (x.draft and (GOLD .. "Only you can see this.|r ") or "") .. (x.d.closed and "Taken away." or found > 0 and ("Found by " .. found .. ".") or "Not yet found.") .. "\n" .. GREY .. x.d.clue .. "|r", "Open", function() UI.PageDialog(x.id) end }
  end
  p:Draw({ lead = "Pages hidden in the world, and who has found them.", rows = list, acts = { { "Hide a page", function() UI.PageDesk() end } }, empty = "No pages are hidden." })
end }

----------------------------------------------------------------------
-- The desk
----------------------------------------------------------------------
local desk, tale, at_

function UI.PickDeed(cur, cb)
  local opts = {}
  for _, group in ipairs(Goals.GROUPS) do for _, d in ipairs(Goals.DEEDS) do if d.group == group then opts[#opts + 1] = { GREY .. group .. ":|r  " .. d.name, d.key } end end end
  UI.Form({ title = "The deed", width = 420, options = opts, default = cur, text = "What shall be asked of the Order?", buttons = { { "Choose", function(k) if not k then return true end after(function() cb(k) end) end }, { "Cancel" } } })
end
function UI.PickPlace(deed, cur, cb)
  if Goals.DEED[deed].place == "name" then
    UI.Form({ title = "What shall be slain?", width = 420, input = cur or "", text = "The exact name the game gives it.",
      buttons = { { "Set it", function(_, t) t = ns.Clean(t or "", 60); if t == "" then return true end after(function() cb(t) end) end }, { "Cancel" } } })
  else
    UI.Form({ title = "The place", width = 420, options = ns.Writs.Places(deed), default = cur or "", text = "Where shall it be done?",
      buttons = { { "Choose", function(v) if v == nil then return true end after(function() cb(v ~= "" and v or nil) end) end }, { "Cancel" } } })
  end
end

local function leadName(to) return to == 0 and "the end" or to and tale.chapters[to] and (to .. ", " .. tale.chapters[to].title) or "the next chapter" end
local draw

local function scrollEdit(parent, w, h, most, set)
  local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  UI.Backdrop(box, true)
  box:SetSize(w, h)
  local sc = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
  sc:SetPoint("TOPLEFT", 8, -7)
  sc:SetPoint("BOTTOMRIGHT", -28, 7)
  local e = CreateFrame("EditBox", nil, sc)
  e:SetMultiLine(true)
  e:SetFontObject("GameFontHighlight")
  e:SetWidth(w - 40)
  e:SetAutoFocus(false)
  e:SetMaxLetters(most)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnTextChanged", function(self) set(self:GetText() or "") end)
  sc:SetScrollChild(e)
  box:EnableMouse(true)
  box:SetScript("OnMouseDown", function() e:SetFocus() end)
  box.edit = e
  return box
end

local filling = false
local function chapter() return tale and tale.chapters[at_] end

local function buildDesk()
  local f = CreateFrame("Frame", "ShieldshardTaleDesk", UIParent, "BackdropTemplate")
  UI.Backdrop(f)
  f:SetSize(900, 610)
  f:SetPoint("CENTER", 0, 10)
  f:SetFrameStrata("HIGH")
  if f.SetToplevel then f:SetToplevel(true) end
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  tinsert(UISpecialFrames, "ShieldshardTaleDesk")
  local title = f:CreateFontString(nil, "OVERLAY")
  UI.Title(title, 20)
  title:SetPoint("TOP", 0, -18)
  title:SetText("The storyteller's desk")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)
  f:SetScript("OnHide", function() UI.Refresh() end)
  local function label(t, x, y) local l = UI.Label(f, t, "GameFontNormalSmall"); l:SetPoint("TOPLEFT", x, y); return l end
  local function line(x, y, w, most, set)
    local e = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    e:SetSize(w, 22)
    e:SetPoint("TOPLEFT", x + 6, y)
    e:SetAutoFocus(false)
    e:SetMaxLetters(most)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e:SetScript("OnTextChanged", function(self) if not filling then set(self:GetText() or "") end end)
    return e
  end
  -- the tale
  label("The tale", 22, -48)
  f.tale = line(22, -62, 236, 80, function(t) tale.title = t end)
  label("What it is about, in a line or two", 22, -90)
  f.blurb = scrollEdit(f, 250, 64, R.BLURB_TEXT, function(t) if not filling and tale then tale.blurb = t end end)
  f.blurb:SetPoint("TOPLEFT", 20, -104)
  f.list = UI.List(f, { { "Chapters", 210 } }, function(i) at_ = i; draw() end)
  f.list:SetPoint("TOPLEFT", 20, -176)
  f.list:SetSize(250, 330)
  f.add = UI.Button(f, "Add", 58, 22, function() table.insert(tale.chapters, at_ + 1, Camps.NewChapter()); UI.ShiftLeads(tale, at_ + 1, 1); at_ = at_ + 1; draw() end)
  f.add:SetPoint("TOPLEFT", 20, -512)
  f.up = UI.Button(f, "Up", 58, 22, function() if at_ > 1 then UI.SwapChapters(tale, at_, at_ - 1); at_ = at_ - 1; draw() end end)
  f.up:SetPoint("LEFT", f.add, "RIGHT", 6, 0)
  f.down = UI.Button(f, "Down", 58, 22, function() if at_ < #tale.chapters then UI.SwapChapters(tale, at_, at_ + 1); at_ = at_ + 1; draw() end end)
  f.down:SetPoint("LEFT", f.up, "RIGHT", 6, 0)
  f.drop = UI.Button(f, "Drop", 58, 22, function()
    if #tale.chapters < 2 then return end
    local n = at_
    UI.Confirm("Drop \"" .. tale.chapters[n].title .. "\"?", function() table.remove(tale.chapters, n); UI.ShiftLeads(tale, n, -1); at_ = math.min(n, #tale.chapters); draw() end, "Drop it")
  end)
  f.drop:SetPoint("LEFT", f.down, "RIGHT", 6, 0)
  -- the chapter
  local X = 290
  label("The chapter's title", X, -48)
  f.title = line(X, -62, 560, 80, function(t) if chapter() then chapter().title = t; f.dirty = true end end)
  f.left = label("", X, -90)
  f.text = scrollEdit(f, 586, 170, 4000, function(t)
    local c = chapter()
    if c and not filling then c.text = t end
    f.left:SetText("What everyone reads  " .. (#t > R.CHAPTER_TEXT and RED or GREY) .. #t .. " of " .. R.CHAPTER_TEXT .. "|r")
  end)
  f.text:SetPoint("TOPLEFT", X, -104)
  label("Read when the chapter closes (if you like)", X, -280)
  f.close = scrollEdit(f, 586, 62, R.CHAPTER_CLOSE, function(t) local c = chapter(); if c and not filling then c.close = t end end)
  f.close:SetPoint("TOPLEFT", X, -294)
  label("What it asks of the Order", X, -362)
  f.goals = {}
  for i = 1, 3 do
    local y = -376 - (i - 1) * 27
    local g = {}
    g.deed = UI.Button(f, "", 196, 24, function()
      local c = chapter()
      UI.PickDeed(c.goals[i] and c.goals[i].deed, function(k)
        if not (c.goals[i] and c.goals[i].deed == k) then
          local n = i > #c.goals and #c.goals + 1 or i
          c.goals[n] = { deed = k, count = Goals.DEED[k].start }
          if c.need == "hand" and #c.goals == 1 then c.need = "all" end
        end
        draw()
      end)
    end)
    g.deed:SetPoint("TOPLEFT", X - 2, y)
    g.place = UI.Button(f, "", 196, 24, function() local x = chapter().goals[i]; UI.PickPlace(x.deed, x.place, function(v) x.place = v; if Goals.DEED[x.deed].single and v then x.count = 1 end draw() end) end)
    g.place:SetPoint("LEFT", g.deed, "RIGHT", 4, 0)
    local function step(by) local x = chapter().goals[i]; local def = Goals.DEED[x.deed]; x.count = math.max(def.least, math.min(def.most, x.count + by * def.step)); if def.single and x.place then x.count = 1 end draw() end
    g.less = UI.Button(f, "-", 24, 24, function() step(-1) end)
    g.less:SetPoint("LEFT", g.place, "RIGHT", 4, 0)
    g.count = UI.Label(f, "", "GameFontHighlight", 44)
    g.count:SetJustifyH("CENTER")
    g.count:SetPoint("LEFT", g.less, "RIGHT", 1, 0)
    g.more = UI.Button(f, "+", 24, 24, function() step(1) end)
    g.more:SetPoint("LEFT", g.count, "RIGHT", 1, 0)
    g.no = UI.Button(f, "Remove", 74, 24, function() table.remove(chapter().goals, i); if #chapter().goals == 0 then chapter().need = "hand" end draw() end)
    g.no:SetPoint("LEFT", g.more, "RIGHT", 6, 0)
    f.goals[i] = g
  end
  label("The page turns", X, -462)
  f.need = UI.Button(f, "", 196, 24, function()
    local c = chapter()
    c.need = c.need == "all" and "any" or c.need == "any" and "hand" or (#c.goals > 0 and "all" or "hand")
    draw()
  end)
  f.need:SetPoint("TOPLEFT", X - 2, -476)
  f.auto = UI.Check(f, "by itself, while I am in the world", function() return chapter() and chapter().auto end, function(v) chapter().auto = v end)
  f.auto:SetPoint("LEFT", f.need, "RIGHT", 6, 0)
  label("Then comes", X, -504)
  f.to = UI.Button(f, "", 290, 24, function()
    local c, opts = chapter(), { { "The next chapter", "next" }, { "The end", 0 } }
    for i, x in ipairs(tale.chapters) do if i ~= at_ then opts[#opts + 1] = { i .. ". " .. x.title, i } end end
    UI.Form({ title = "Then comes", width = 440, options = opts, default = c.to or "next", buttons = { { "Choose", function(v) if v == nil then return true end if v == "next" then c.to = nil else c.to = v end draw() end }, { "Cancel" } } })
  end)
  f.to:SetPoint("TOPLEFT", X - 2, -518)
  f.choice = UI.Button(f, "", 286, 24, function() UI.ChoiceEditor(chapter(), draw) end)
  f.choice:SetPoint("LEFT", f.to, "RIGHT", 8, 0)
  -- below
  f.say = UI.Label(f, "", "GameFontHighlightSmall", 330)
  f.say:SetPoint("BOTTOMLEFT", 24, 24)
  f.begin = UI.Button(f, "Begin the tale", 130, 26, function()
    local why, n = Camps.Faults(tale)
    if why then ns.Print(why); if n then at_ = n end draw(); return end
    UI.Confirm("Begin \"" .. tale.title .. "\"? The first chapter opens to the whole Order.", function()
      local ok, err = Camps.Begin(tale)
      if ok then f:Hide(); ns.Announce("The tale begins.", 0.95, 0.85, 0.5, "bell"); UI.SelectTab("story") else ns.Print(err) end
    end, "Begin it")
  end)
  f.begin:SetPoint("BOTTOMRIGHT", -20, 18)
  f.out = UI.Button(f, "Write it out", 110, 26, function() UI.CopyBox(tale.title, Camps.Write(tale)) end)
  f.out:SetPoint("RIGHT", f.begin, "LEFT", -8, 0)
  f.burn = UI.Button(f, "Burn it", 90, 26, function()
    local t = tale
    UI.Confirm("Burn \"" .. t.title .. "\"? It is only on this computer, and can't be brought back.", function() Camps.Tales()[t.id] = nil; f:Hide() end, "Burn it")
  end)
  f.burn:SetPoint("RIGHT", f.out, "LEFT", -8, 0)
  f:Hide()
  return f
end

draw = function()
  local f, c = desk, chapter()
  if not f or not c then return end
  filling = true
  f.tale:SetText(tale.title or "")
  f.blurb.edit:SetText(tale.blurb or "")
  f.title:SetText(c.title or "")
  f.text.edit:SetText(c.text or "")
  f.close.edit:SetText(c.close or "")
  filling = false
  f.left:SetText("What everyone reads  " .. (#(c.text or "") > R.CHAPTER_TEXT and RED or GREY) .. #(c.text or "") .. " of " .. R.CHAPTER_TEXT .. "|r")
  local rows, told = {}, {}
  if tale.camp then for _, a in ipairs(Camps.Acts(tale.camp)) do if a.d.idx then told[a.d.idx] = a.d.ended and GREY .. "(told)|r" or GREEN .. "(now)|r" end end end
  for i, x in ipairs(tale.chapters) do rows[i] = { data = i, cells = { (i == at_ and GOLD or PALE) .. i .. ". " .. x.title .. "|r " .. (told[i] or x.choice and GREY .. "(choice)|r" or "") } } end
  f.list:SetRows(rows)
  for i, g in ipairs(f.goals) do
    local x = c.goals[i]
    local def = x and Goals.DEED[x.deed]
    g.deed:SetShown(i <= #c.goals + 1)
    g.deed:SetText(def and def.name or "Ask something")
    g.place:SetShown(def ~= nil and def.place ~= nil)
    if def then g.place:SetText(Goals.PlaceName(x) or def.place == "shrine" and "Any shrine" or def.place == "dungeon" and "Any dungeon" or def.place == "name" and "Give its name" or "Any road") end
    for _, k in ipairs({ "less", "more", "no", "count" }) do g[k]:SetShown(def ~= nil) end
    if def then g.count:SetText(x.count); g.less:SetEnabled(x.count > def.least); g.more:SetEnabled(x.count < def.most and not (def.single and x.place)) end
  end
  f.need:SetText(c.need == "hand" and NEED.hand or #c.goals < 2 and "When it is done" or c.need == "all" and "When all are done" or "When any one is done")
  f.auto:SetShown(c.need ~= "hand" and not c.choice)
  f.auto:SetChecked(c.auto)
  f.to:SetText(c.choice and "What the Order chooses" or leadName(c.to):gsub("^t", "T"))
  f.to:SetEnabled(not c.choice)
  f.choice:SetText(c.choice and ("Choice: " .. #c.choice.opts .. " ways") or "Let the Order choose")
  local why = Camps.Faults(tale)
  f.say:SetText(tale.camp and (GREEN .. "Being told.|r " .. GREY .. "Changes to chapters not yet opened still count.|r") or why and (GREY .. why .. "|r") or (GREEN .. "Ready to be told.|r"))
  f.begin:SetShown(not tale.camp)
  f.burn:SetShown(not tale.camp)
  f.add:SetEnabled(#tale.chapters < R.TALE_CHAPTERS)
  f.drop:SetEnabled(#tale.chapters > 1 and not told[at_])
end

function UI.TaleDesk(id)
  tale = Camps.Tales()[id]
  if not tale then return end
  at_ = math.min(tale.idx or 1, #tale.chapters)
  desk = desk or buildDesk()
  desk:Show()
  if desk.Raise then desk:Raise() end
  draw()
end

-- Chapters are pointed to by number: when one is added, dropped or moved, what points past it follows.
local function eachLead(t, fn)
  for _, c in ipairs(t.chapters) do
    if c.to and c.to > 0 then c.to = fn(c.to) end
    for _, o in ipairs(c.choice and c.choice.opts or {}) do if o.to and o.to > 0 then o.to = fn(o.to) end end
  end
  if t.idx then t.idx = fn(t.idx) or t.idx end
end
function UI.ShiftLeads(t, n, by)
  eachLead(t, function(to) if by > 0 then return to >= n and to + 1 or to end if to == n then return nil end return to > n and to - 1 or to end)
end
function UI.SwapChapters(t, a, b)
  t.chapters[a], t.chapters[b] = t.chapters[b], t.chapters[a]
  eachLead(t, function(to) return to == a and b or to == b and a or to end)
end

function UI.ChoiceEditor(c, done)
  local l = {}
  if c.choice then
    l[1] = c.choice.q
    for _, o in ipairs(c.choice.opts) do l[#l + 1] = "- " .. o.text .. (o.to and (" -> " .. (o.to == 0 and "end" or o.to)) or "") end
  else l = { "What shall we do?", "- The first way -> 3", "- The second way -> end" } end
  UI.Editor({ title = "Let the Order choose", max = 800, value = table.concat(l, "\n"),
    text = "The question on the first line, then two to four answers, each with a dash. After an arrow, the number of the chapter it leads to, or \"end\". Leave the page empty for no choice.",
    save = function(text)
      if ns.Trim(text) == "" then c.choice = nil; done(); return end
      local choice
      for x in (text .. "\n"):gmatch("(.-)\r?\n") do
        x = ns.Trim(x)
        if x ~= "" then
          if not choice then choice = { q = ns.Clean(x, 120), opts = {} }
          else
            local words, to = x:gsub("^%-%s*", ""), nil
            local w, a = words:match("^(.-)%s*%->%s*(%w+)$")
            if w then
              words, to = w, a:lower() == "end" and 0 or tonumber(a)
              if not to then ns.Print("\"" .. a .. "\" is not a chapter's number."); return true end
            end
            choice.opts[#choice.opts + 1] = { text = ns.Clean(words, 80), to = to }
          end
        end
      end
      if #choice.opts < 2 or #choice.opts > 4 then ns.Print("Give two to four answers, each on its own line."); return true end
      c.choice = choice
      done()
    end })
end
