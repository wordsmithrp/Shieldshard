-- Shieldshard: the Hidden Pages tab, the window that reads one, and the desk where one is written.
local ADDON, ns = ...
local UI, R, Pages = ns.UI, ns.Rules, ns.Pages

local GREY, GOLD, GREEN, WARM, PALE = "|cff8a8a8a", "|cffe8d27a", "|cff8fd16b", "|cfff0e8d0", "|cffc8b8e8"
local function after(fn) C_Timer.After(0, fn) end
local function me() return ns.PlayerName() end
local function writer() return Pages.MayWrite(me()) end

----------------------------------------------------------------------
-- Reading
----------------------------------------------------------------------
local reader
function UI.ReadPage(id)
  local d = Pages.Get(id)
  local text, how, row = Pages.Text(id)
  if not d or not text then return end
  if not reader then
    local f = CreateFrame("Frame", "ShieldshardPage", UIParent, "BackdropTemplate")
    UI.Backdrop(f)
    f:SetSize(520, 400)
    f:SetPoint("CENTER", 0, 30)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.title = f:CreateFontString(nil, "OVERLAY")
    UI.Title(f.title, 20)
    f.title:SetPoint("TOP", 0, -20)
    f.text = UI.TextBox(f)
    f.text:SetPoint("TOPLEFT", 20, -52)
    f.text:SetPoint("BOTTOMRIGHT", -20, 48)
    f.foot = UI.Label(f, "", "GameFontDisableSmall", 360)
    f.foot:SetPoint("BOTTOMLEFT", 22, 20)
    f.shut = UI.Button(f, "Close", 90, 24, function() f:Hide() end)
    f.shut:SetPoint("BOTTOMRIGHT", -20, 16)
    tinsert(UISpecialFrames, "ShieldshardPage")
    reader = f
  end
  reader.title:SetText(d.title)
  local verdict = how == "opened" and row.seal and type(row.named) == "table" and row.named[1]
  reader.foot:SetText(verdict and ("The Order named " .. verdict .. ".") or how == "opened" and "Opened to all by the storyteller." or
    how == "shared" and ("Opened by " .. ns.Name(row.who) .. ", " .. ns.FormatDate(row.at) .. ".") or d.shared and "Opened by your own hand, for all the Order." or "Opened by your own hand. No one else sees it.")
  reader:Show()
  reader.text:SetText(WARM .. text .. "|r")
end

-- A page still shut: its clue, and whatever I can do about it.
function UI.PageDialog(id)
  local d, draft = Pages.Get(id)
  if not d then return end
  if Pages.IsOpen(id) then
    if not (writer() and draft) then UI.ReadPage(id) end
    if not writer() then return end
  end
  local open, how = Pages.IsOpen(id), Pages.HOW[d.how]
  local lines, buttons, form = {}, {}, { title = d.title, width = 540 }
  local clue = Pages.Clue(id, d)
  lines[#lines + 1] = clue ~= "" and (WARM .. clue .. "|r") or PALE .. how.hint .. "|r"
  if d.pieces then lines[#lines + 1] = "\n" .. PALE .. "This is one piece of " .. #d.pieces .. ". Others hold the rest.|r" end
  if clue ~= "" then lines[#lines + 1] = "\n" .. GREY .. how.hint .. "|r" end
  if d.warm then lines[#lines + 1] = "\n" .. PALE .. (Pages.Warmth(id) or "You are in the wrong land altogether.") .. "|r" end
  if writer() then
    local x = Pages.Private(id)
    lines[#lines + 1] = "\n" .. GOLD .. (draft and "For your eyes only. Try it, then send it out.|r" or d.closed and "Taken away.|r" or "Sent out " .. ns.Ago(d.at) .. " by " .. ns.Name(d.by) .. ".|r")
    if x and x.text and not open then lines[#lines + 1] = GREY .. "It says: " .. x.text:sub(1, 220):gsub("\n", " ") .. (#x.text > 220 and "..." or "") .. "|r" end
    local by = {}
    for _, f in ipairs(Pages.FoundBy(id)) do by[#by + 1] = ns.Short(f.who) end
    if #by > 0 then lines[#lines + 1] = GREY .. "Opened by " .. table.concat(by, ", ") .. ".|r" end
  end
  if d.how == "answer" and not open and not d.closed then
    form.input = ""
    buttons[#buttons + 1] = { "Answer", function(_, t)
      local ok, why = Pages.Answer(id, t)
      if not ok then ns.Print(why); return true end
    end }
  elseif d.how == "accuse" and not open and not draft and not d.closed then
    local v = Pages.Picks(id)
    form.options, form.default = {}, v.mine
    for i, p in ipairs(d.picks) do form.options[i] = { p .. "  " .. GREY .. (v.counts[i] or 0) .. "|r", i } end
    if Pages.IsFor(d) and Pages.Reached(d) then
      buttons[#buttons + 1] = { "Name them", function(n)
        if not n then ns.Print("Choose whom you name."); return true end
        local ok, why = Pages.Pick(id, n)
        ns.Print(ok and "You have named " .. d.picks[n] .. "." or why)
        UI.Refresh()
      end }
    end
    if writer() and Pages.Private(id) then
      buttons[#buttons + 1] = { "Give the verdict", function()
        local ok, right = Pages.Verdict(id)
        ns.Print(ok and (right and "They named the guilty." or "They named the wrong one.") or right)
        UI.Refresh()
      end }
    end
  end
  if writer() then
    if draft then
      buttons[#buttons + 1] = { "Send it out", function()
        local ok, why = Pages.SendOut(id)
        ns.Print(ok and "The page is hidden for the Order to find." or why)
        UI.Refresh()
      end }
      if open then buttons[#buttons + 1] = { "Seal it again", function() Pages.Reseal(id); ns.Print("Sealed. Try it again."); UI.Refresh() end } end
      local x = Pages.Private(id)
      if x and x.spec then buttons[#buttons + 1] = { "Rewrite", function() after(function() UI.PageDesk(x.spec, id) end) end } end
    elseif not d.closed and not open and d.how ~= "accuse" and Pages.Private(id) then
      buttons[#buttons + 1] = { "Open it for all", function() local ok, why = Pages.OpenForAll(id); if not ok then ns.Print(why) end UI.Refresh() end }
    end
    if draft or not d.closed then
      buttons[#buttons + 1] = { draft and "Burn it" or "Take it away", function()
        after(function() UI.Confirm(draft and "Burn this page? It exists nowhere else." or "Take this page away? Those who opened it can still read it. No one else will find it.", function()
          local ok, why = Pages.Burn(id)
          if not ok then ns.Print(why) end
          UI.Refresh()
        end, draft and "Burn it" or "Take it away") end)
      end }
    end
  end
  buttons[#buttons + 1] = { "Close" }
  form.text, form.buttons = table.concat(lines, "\n"), buttons
  UI.Form(form)
end

----------------------------------------------------------------------
-- The tab
----------------------------------------------------------------------
local function buildPages(p)
  p.note = UI.Label(p, "", "GameFontHighlightSmall", 540)
  p.note:SetPoint("TOPLEFT", 2, -2)
  p.list = UI.List(p, { { "Page", 210 }, { "How it stands", 200 }, { "When", 110 } }, function(id) UI.PageDialog(id) end)
  p.list:SetPoint("TOPLEFT", 0, -34)
  p.list:SetPoint("BOTTOMRIGHT", 0, 34)
  p.write = UI.Button(p, "Write a page", 130, 24, function() UI.PageDesk() end)
  p.write:SetPoint("BOTTOMLEFT", 0, 2)
end
local function refreshPages(p)
  local w = writer()
  p.write:SetShown(w)
  p.note:SetText("Some pages of our story are hidden in the world. Follow the clue, and the shard will open them when you find what they want.")
  local rows = {}
  for _, x in ipairs(Pages.List(w)) do
    local d = x.d
    local s
    if x.draft then s = GOLD .. "for your eyes only|r" .. (x.open and GREEN .. ", opened|r" or "")
    elseif x.open then s = GREEN .. "open: read it|r"
    elseif d.closed then s = GREY .. "taken away|r"
    elseif x.hidden then s = GREY .. (Pages.IsFor(d) and "waits on another page" or "not for you to find") .. "|r"
    elseif d.how == "answer" then s = PALE .. "wants an answer|r"
    elseif d.how == "accuse" then s = PALE .. "wants a name|r"
    else s = PALE .. (d.warm and Pages.Warmth(x.id) or "hidden") .. "|r" end
    rows[#rows + 1] = { data = x.id, cells = { (x.open and WARM or PALE) .. d.title .. "|r", s, ns.FormatDate(d.at) } }
  end
  p.list:SetRows(rows, "Nothing stirs. Not yet.")
end
function UI.OpenPages() UI.Toggle(true); if UI.Page("pages") then UI.SelectTab("pages") end end
table.insert(UI.ExtraTabs, 2, { key = "pages", name = "Hidden Pages", build = buildPages, refresh = refreshPages, after = "writ" })

----------------------------------------------------------------------
-- The desk
----------------------------------------------------------------------
local desk, spec, editing
local function fresh() return { title = "", clue = "", text = "", how = "place", when = {}, shared = true } end

local function shrineNames(list) local o = {}; for i, k in ipairs(list or {}) do o[i] = R.SHRINE[k] and R.SHRINE[k].name or k end return table.concat(o, ", then ") end
local WHO = { { "Anyone in the Order", false }, { "A penitent", "penitent" }, { "Whoever bears the Grail", "bearer" } }
local function whoName(w)
  if not w then return "anyone" end
  for _, x in ipairs(WHO) do if x[2] == w then return x[1]:lower() end end
  local r = w:match("^rank:(.+)$")
  if r then return R.RANKS[R.RANK_STEP[r]].name .. " and above" end
  local c = w:match("^chapter:(.+)$")
  return c and "anyone" or w
end
-- The storyteller's own reading of a page's conditions.
function UI.PageWhen(w)
  local out = {}
  if w.hour then out[#out + 1] = Pages.HOUR[w.hour].name:lower() end
  if w.day then out[#out + 1] = "on a " .. Pages.DAYS[w.day] end
  if w.emote then out[#out + 1] = "after /" .. w.emote:lower() end
  if w.company then out[#out + 1] = "with " .. w.company .. " together" end
  if w.watch then out[#out + 1] = "after a watch of " .. w.watch .. (w.watch == 1 and " minute" or " minutes") .. ", or until the Horde come" end
  if w.item then out[#out + 1] = "carrying " .. w.item end
  if w.worn then out[#out + 1] = w.worn == "unarmed" and "unarmed" or w.worn == "tabard" and "in a tabard" or "wearing " .. w.worn end
  if w.foot then out[#out + 1] = "come on foot" end
  if w.who then out[#out + 1] = "only for " .. whoName(w.who) end
  return out
end
local function target()
  local h = Pages.HOW[spec.how]
  if h.ask == "place" then return spec.pos and GREEN .. "marked at " .. (spec.at or "a place") .. "|r" or GREY .. "not marked yet|r" end
  if h.ask == "places" then return spec.spots and GREEN .. #spec.spots .. " marked|r" or GREY .. "none marked yet|r" end
  if h.ask == "words" then return spec.words and GREEN .. spec.words .. "|r" or GREY .. "not given yet|r" end
  if h.ask == "shrines" then return spec.shrines and #spec.shrines > 0 and GREEN .. shrineNames(spec.shrines) .. "|r" or GREY .. "none chosen yet|r" end
  if h.ask == "names" then return spec.picks and #spec.picks > 0 and GREEN .. table.concat(spec.picks, ", ") .. (spec.right and "; guilty: " .. spec.picks[spec.right] or "") .. "|r" or GREY .. "no one named yet|r" end
  return GREY .. "you open it yourself, when the tale is ready|r"
end
local TARGET = { place = "Mark where I stand", places = "Mark another place", words = "Write the name", shrines = "Choose the order", names = "Name the suspects" }

local function draw()
  local f, h = desk, Pages.HOW[spec.how]
  f.how:SetText(h.name)
  f.target:SetShown(h.ask ~= nil)
  f.target:SetText(spec.how == "answer" and "Write the answer" or TARGET[h.ask or ""] or "")
  f.warm:SetShown(spec.how == "place")
  f.warm:SetText(spec.warm and "Hot and cold: yes" or "Hot and cold: no")
  f.shared:SetText(spec.shared and "Opens for: all" or "Opens for: finder")
  f.split:SetText(spec.split and "Split the clue: yes" or "Split the clue: no")
  local d = spec.after and Pages.Get(spec.after)
  local w = UI.PageWhen(spec.when)
  f.reads:SetText(GOLD .. "The clue:|r " .. (spec.clue ~= "" and spec.clue or GREY .. "none; only the title shows|r") ..
    "\n\n" .. GOLD .. "Opens by:|r " .. h.name .. ", " .. target() .. (h.test and "\n" .. PALE .. "Not yet proven in the game. Try it alone first.|r" or "") ..
    "\n\n" .. GOLD .. "And only:|r " .. (#w > 0 and table.concat(w, "; ") or GREY .. "no more is asked|r") ..
    "\n\n" .. GOLD .. "After:|r " .. (d and d.title or GREY .. "it can be found at once|r") ..
    "\n\n" .. GOLD .. "The page:|r " .. (spec.text ~= "" and WARM .. spec.text .. "|r" or GREY .. "not written yet|r") ..
    (spec.how == "accuse" and "\n\n" .. GOLD .. "If they are wrong:|r " .. (spec.wrong and WARM .. spec.wrong .. "|r" or GREY .. "not written yet|r") or ""))
end

local ASK = {}
function ASK.place()
  local pos = ns.Shrines.Pos()
  if not pos then ns.Print("The shard can't tell where you stand. Inside a dungeon it never can."); return end
  spec.pos, spec.at = pos, ns.War.Zone()
  ns.Print("Marked. The page opens within about " .. R.PAGE_YARDS .. " yards of here.")
  draw()
end
function ASK.places()
  local pos = ns.Shrines.Pos()
  if not pos then ns.Print("The shard can't tell where you stand. Inside a dungeon it never can."); return end
  spec.spots = spec.spots or {}
  if #spec.spots >= 5 then spec.spots = {}; ns.Print("Five at most: beginning again.") end
  for _, s in ipairs(spec.spots) do
    local y = ns.Shrines.Distance(pos, s)
    if y and y < R.PAGE_YARDS * 2 then ns.Print("That is too near a place already marked."); return end
  end
  spec.spots[#spec.spots + 1] = pos
  ns.Print("Place " .. #spec.spots .. " is marked. Each needs a member of its own.")
  draw()
end
function ASK.words()
  local answer = spec.how == "answer"
  UI.Form({ title = Pages.HOW[spec.how].name, width = 480, input = spec.words or "",
    text = answer and "The answer. Capitals, marks and small words don't matter. Give several with a semicolon between: Southpoint; Southpoint Tower." or
      "The exact name the game gives it. Several can be given with a semicolon between.",
    buttons = { { "Set it", function(_, t) if ns.Trim(t or "") == "" then return true end spec.words = ns.Clean(t, 200); draw() end }, { "Cancel" } } })
end
function ASK.shrines()
  local opts = {}
  for _, st in ipairs(ns.Shrines.All()) do if st.placed then opts[#opts + 1] = { st.def.name, st.key } end end
  local function again()
    UI.Form({ title = "The right order", width = 460, options = opts, text = "So far: " .. (spec.shrines and #spec.shrines > 0 and shrineNames(spec.shrines) or "none") .. ".",
      buttons = { { "Add it", function(k)
        if not k then return true end
        spec.shrines = spec.shrines or {}
        if #spec.shrines < 6 and spec.shrines[#spec.shrines] ~= k then spec.shrines[#spec.shrines + 1] = k end
        draw(); after(again)
      end }, { "Begin again", function() spec.shrines = nil; draw(); after(again) end }, { "Done" } } })
  end
  again()
end
function ASK.names()
  UI.Editor({ title = "The suspects", max = 480, value = table.concat(spec.picks or {}, "\n"), label = "Next",
    text = "One name to a line, two to eight. Everyone sees these.",
    save = function(t)
      local list = {}
      for l in t:gmatch("[^\r\n]+") do l = ns.Clean(l, 60); if l ~= "" and #list < 8 then list[#list + 1] = l end end
      if #list < 2 then ns.Print("Name at least two."); return true end
      spec.picks, spec.right = list, nil
      local opts = {}
      for i, n in ipairs(list) do opts[i] = { n, i } end
      after(function()
        UI.Form({ title = "Who is guilty?", width = 420, options = opts, text = "Only your shard keeps this.", buttons = { { "This one", function(i)
          if not i then return true end
          spec.right = i
          draw()
          after(function()
            UI.Editor({ title = "If they are wrong", max = R.PAGE_TEXT, value = spec.wrong or "", label = "Keep it", text = "What the page says when the Order names an innocent.",
              save = function(w) spec.wrong = ns.Clean(w); draw() end })
          end)
        end } } })
      end)
    end })
end

local WHEN = {
  { "hour", "The hour" }, { "day", "The day" }, { "emote", "Something done there" }, { "company", "How many together" }, { "watch", "A watch kept" },
  { "item", "Something carried" }, { "worn", "Something worn" }, { "foot", "Come on foot" }, { "who", "Who may open it" },
}
local function setWhen(k, v) spec.when[k] = v or nil; draw() end
local function askWhen(k)
  local w, opts, input = spec.when, nil, nil
  local text = "Choose, or lift it."
  local function each(list, name, key) opts = {}; for i, x in ipairs(list) do opts[i] = { name(x, i), key(x, i) } end end
  if k == "hour" then each(Pages.HOURS, function(x) return x.name end, function(x) return x.key end)
  elseif k == "day" then each(Pages.DAYS, function(x) return x end, function(_, i) return i end)
  elseif k == "emote" then each(Pages.EMOTES, function(x) return "/" .. x:lower() end, function(x) return x end); text = "They must do this on the spot."
  elseif k == "company" then each({ 2, 3, 4, 5, 8, 10 }, function(x) return x .. " together" end, function(x) return x end); text = "Grouped, and near one another."
  elseif k == "watch" then each({ 1, 3, 5, 10, 15 }, function(x) return x .. (x == 1 and " minute" or " minutes") end, function(x) return x end); text = "They must stay by the place. A fight with the Horde there ends the watch."
  elseif k == "foot" then opts = { { "No mount and no flight since the page before (or for a quarter hour)", true } }
  elseif k == "item" then input = w.item or ""; text = "The exact name of the item. It must be in their bags. To have it handed over, say also who may open the page."
  elseif k == "worn" then opts = { { "The Order's tabard, or any other", "tabard" }, { "No weapon in hand", "unarmed" } }; input = (w.worn ~= "tabard" and w.worn ~= "unarmed") and w.worn or ""; text = "Choose, or give the exact name of a piece they must wear or hold."
  elseif k == "who" then
    opts = {}
    for _, x in ipairs(WHO) do if x[2] then opts[#opts + 1] = { x[1], x[2] } end end
    for _, r in ipairs(R.RANKS) do if r.key ~= "confrater" then opts[#opts + 1] = { r.name .. " and above", "rank:" .. r.key } end end
    for _, m in ipairs(UI.MemberOptions(false)) do opts[#opts + 1] = m end
    text = "No one else will know the page is there."
  end
  UI.Form({ title = "And only", width = 460, options = opts, default = w[k], input = input, text = text, buttons = {
    { "Set it", function(v, t)
      if input then t = ns.Clean(t or "", 60); if t ~= "" then v = t end end
      if v == nil then return true end
      setWhen(k, v)
    end }, { "Lift it", function() setWhen(k, nil) end }, { "Cancel" } } })
end

local function buildDesk()
  local f = CreateFrame("Frame", "ShieldshardPageDesk", UIParent, "BackdropTemplate")
  UI.Backdrop(f)
  f:SetSize(740, 470)
  f:SetPoint("CENTER", 0, 10)
  f:SetFrameStrata("HIGH")
  if f.SetToplevel then f:SetToplevel(true) end
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  tinsert(UISpecialFrames, "ShieldshardPageDesk")
  local title = f:CreateFontString(nil, "OVERLAY")
  UI.Title(title, 20)
  title:SetPoint("TOP", 0, -18)
  title:SetText("Write a hidden page")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)
  local l = UI.Label(f, "Its title (everyone sees this)", "GameFontNormalSmall")
  l:SetPoint("TOPLEFT", 24, -50)
  f.title = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
  f.title:SetSize(216, 22)
  f.title:SetPoint("TOPLEFT", 30, -66)
  f.title:SetAutoFocus(false)
  f.title:SetMaxLetters(R.PAGE_TITLE)
  f.title:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  f.title:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  f.title:SetScript("OnTextChanged", function(self) if spec then spec.title = self:GetText() or "" end end)
  local y = -98
  local function add(text, fn) local b = UI.Button(f, text, 224, 26, fn); b:SetPoint("TOPLEFT", 22, y); y = y - 30; return b end
  add("Write the clue", function()
    UI.Editor({ title = "The clue", max = 1500, value = spec.clue, label = "Keep it", text = "What members are told. To split it among them, write each piece on a line of its own.", save = function(t) spec.clue = ns.Clean(t); draw() end })
  end)
  add("Write the page", function()
    UI.Editor({ title = "The page", max = R.PAGE_TEXT, value = spec.text, label = "Keep it", text = "What it says when it opens.", save = function(t) spec.text = ns.Clean(t); draw() end })
  end)
  f.how = add("", function()
    local opts = {}
    for _, h in ipairs(Pages.HOWS) do opts[#opts + 1] = { h.name .. (h.test and "  " .. GREY .. "(untested)|r" or ""), h.key } end
    UI.Form({ title = "How it opens", width = 440, options = opts, default = spec.how, text = "What must be found, done or answered?", buttons = { { "Choose", function(k)
      if not k then return true end
      if k ~= spec.how then spec.how, spec.words = k, nil end
      draw()
    end }, { "Cancel" } } })
  end)
  f.target = add("", function() local a = ASK[Pages.HOW[spec.how].ask or ""]; if a then a() end end)
  add("And only when...", function()
    local opts = {}
    for _, x in ipairs(WHEN) do opts[#opts + 1] = { x[2] .. (spec.when[x[1]] ~= nil and "  " .. GREEN .. "(set)|r" or ""), x[1] } end
    UI.Form({ title = "And only when", width = 420, options = opts, text = "What else must be true at that moment? Members are not told; the shard only murmurs that something is wanting.",
      buttons = { { "Set this", function(k) if not k then return true end after(function() askWhen(k) end) end }, { "Done" } } })
  end)
  add("After another page...", function()
    local opts = { { "It can be found at once", false } }
    for _, x in ipairs(Pages.List(true)) do if x.id ~= editing and not x.d.closed then opts[#opts + 1] = { x.d.title .. (x.draft and "  " .. GREY .. "(for your eyes only)|r" or ""), x.id } end end
    UI.Form({ title = "After another page", width = 460, options = opts, default = spec.after or false, text = "Its clue shows only once the other is open. Send that one out first.", buttons = { { "Choose", function(v)
      if v == nil then return true end
      spec.after = v or nil
      draw()
    end }, { "Cancel" } } })
  end)
  f.warm = add("", function() spec.warm = not spec.warm or nil; draw() end)
  f.shared = add("", function() spec.shared = not spec.shared; draw() end)
  f.split = add("", function() spec.split = not spec.split or nil; draw() end)
  f.reads = UI.TextBox(f)
  f.reads:SetPoint("TOPLEFT", 260, -50)
  f.reads:SetPoint("BOTTOMRIGHT", -20, 54)
  local function finish(draft)
    local id, why = Pages.Write(spec, draft, editing)
    if not id then ns.Print(why); return end
    spec, editing = nil, nil
    ns.Print(draft and "Kept for your eyes only. Go and try it." or "The page is hidden for the Order to find.")
    f:Hide()
    UI.Refresh()
  end
  f.keep = UI.Button(f, "Try it alone", 130, 26, function() finish(true) end)
  f.keep:SetPoint("BOTTOMLEFT", 260, 18)
  f.send = UI.Button(f, "Send it out", 130, 26, function() finish(false) end)
  f.send:SetPoint("LEFT", f.keep, "RIGHT", 8, 0)
  local cancel = UI.Button(f, "Cancel", 90, 26, function() f:Hide() end)
  cancel:SetPoint("LEFT", f.send, "RIGHT", 8, 0)
  f:Hide()
  return f
end

function UI.PageDesk(from, id)
  if not writer() then ns.Print("Only the High Clerist, the Loremaster and the Marshal write hidden pages."); return end
  -- closing the desk loses nothing until another page is begun
  if from then spec, editing = {}, id; for k, v in pairs(from) do spec[k] = v end; spec.when = {}; for k, v in pairs(from.when or {}) do spec.when[k] = v end
  elseif not spec or editing or ns.Trim(spec.title) == "" then spec, editing = fresh(), nil end
  desk = desk or buildDesk()
  desk.title:SetText(spec.title)
  draw()
  desk:Show()
  if desk.Raise then desk:Raise() end
end
