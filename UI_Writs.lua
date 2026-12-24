-- Shieldshard: the Writ tab, and the window where a writ is made.
local ADDON, ns = ...
local UI, R, Goals, Writs = ns.UI, ns.Rules, ns.Goals, ns.Writs

local GREY, GOLD, GREEN, WARM = "|cff8a8a8a", "|cffe8d27a", "|cff8fd16b", "|cfff0e8d0"

local function left(secs)
  if secs <= 0 then return "The hour has passed" end
  if secs < 3600 then local m = math.max(1, math.floor(secs / 60)); return m .. (m == 1 and " minute left" or " minutes left") end
  local h = math.floor(secs / 3600)
  return h .. (h == 1 and " hour left" or " hours left")
end

local function share(g, x)
  local def = Goals.DEED[g.deed]
  if def.minutes then return (x.n + x.h) .. " minutes" end
  if def.peak then return "in a company of " .. x.n end
  if g.scope == "each" then return tostring(x.n + x.h) end
  if x.n == 0 then return "lent a hand" end
  return x.n .. (x.h > 0 and (GREY .. ", and lent a hand in " .. x.h .. "|r") or "")
end

local function buildWrit(p)
  p.title = p:CreateFontString(nil, "OVERLAY")
  UI.Title(p.title, 20)
  p.title:SetPoint("TOPLEFT", 4, -2)
  p.title:SetWidth(540)
  p.title:SetJustifyH("LEFT")
  p.words = UI.Label(p, "", "GameFontHighlight", 540)
  p.words:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -8)
  p.count = UI.Label(p, "", "GameFontNormal", 540)
  p.count:SetPoint("TOPLEFT", p.words, "BOTTOMLEFT", 0, -10)
  p.bar = CreateFrame("Frame", nil, p, "BackdropTemplate")
  UI.Backdrop(p.bar, true)
  p.bar:SetSize(540, 18)
  p.bar:SetPoint("TOPLEFT", p.count, "BOTTOMLEFT", 0, -6)
  p.fill = p.bar:CreateTexture(nil, "ARTWORK")
  p.fill:SetPoint("TOPLEFT", 3, -3)
  p.fill:SetPoint("BOTTOMLEFT", 3, 3)
  p.fill:SetColorTexture(0.72, 0.24, 0.18, 1)
  p.who = UI.Label(p, "", "GameFontHighlightSmall", 540)
  p.who:SetPoint("TOPLEFT", p.bar, "BOTTOMLEFT", 0, -8)
  p.past = UI.List(p, { { "Issued", 100 }, { "Writs gone by", 260 }, { "How it went", 164 } }, function(key) UI.WritDialog(key) end)
  p.past:SetPoint("TOPLEFT", 0, -218)
  p.past:SetPoint("BOTTOMRIGHT", 0, 34)
  p.issue = UI.Button(p, "Issue a writ", 130, 24, function() UI.WritMaker() end)
  p.issue:SetPoint("BOTTOMLEFT", 0, 2)
  p.withdraw = UI.Button(p, "Withdraw it", 110, 24, function()
    local w = Writs.Now()
    if not w then return end
    UI.Confirm("Withdraw today's writ? No one is given Grace for it, and no one loses any. You may then seal another.", function()
      local ok, why = Writs.Withdraw(w.key)
      ns.Print(ok and "The writ is withdrawn." or why or "The shard would not do it.")
      UI.Refresh()
    end, "Withdraw it")
  end)
  p.withdraw:SetPoint("LEFT", p.issue, "RIGHT", 8, 0)
  p.note = UI.Label(p, "", "GameFontDisableSmall", 270)
  p.note:SetPoint("BOTTOMRIGHT", -2, 6)
end

local function answeredBy(g, st)
  local out = {}
  for i, x in ipairs(st.by) do
    if i > 8 then out[#out + 1] = GREY .. "and " .. (#st.by - 8) .. " more|r"; break end
    out[#out + 1] = ns.ColorName(x.who) .. " (" .. share(g, x) .. ")"
  end
  return #out > 0 and table.concat(out, ", ") or GREY .. "no one yet|r"
end

local function refreshWrit(p)
  local me = ns.PlayerName()
  local w = Writs.Now()
  if w then
    local st = Goals.State(w.g)
    p.title:SetText(Goals.Title(w.g))
    p.words:SetText((w.d.text ~= "" and (WARM .. w.d.text .. "|r\n") or "") .. GREY .. "Sealed by " .. ns.Name(w.d.by) .. "." ..
      (w.g.scope == "each" and " Each member answers it alone." or " The whole Order answers it together.") .. "|r")
    p.count:SetText(st.done and (GREEN .. "Answered.|r " .. Goals.Progress(w.g, st.n)) or (Goals.Progress(w.g, st.n) .. ".  " .. GREY .. left(w.g.till - ns.Now()) .. "|r"))
    p.bar:Show()
    p.fill:SetWidth(math.max(1, 534 * math.min(1, st.n / w.g.count)))
    p.fill:SetShown(st.n > 0)
    p.who:SetText(GOLD .. "Who has answered:|r " .. answeredBy(w.g, st))
  else
    p.title:SetText("No writ stands today")
    p.words:SetText(GREY .. "When the road needs something of us, the Marshal of the Road or the High Clerist seals a writ, and it is read here.|r")
    p.count:SetText("")
    p.bar:Hide()
    p.who:SetText("")
  end
  local rows = {}
  for _, x in ipairs(Writs.Past(30)) do
    local st = Goals.State(x.g)
    local how
    if x.g.scope == "each" then how = #st.met > 0 and (GREEN .. "Answered by " .. #st.met .. "|r") or GREY .. "The day turned|r"
    elseif st.done then how = GREEN .. "Answered by " .. #st.by .. "|r"
    else how = GREY .. "The day turned|r" end
    rows[#rows + 1] = { data = x.key, cells = { ns.FormatDate(x.d.at), Goals.Title(x.g), how } }
  end
  p.past:SetRows(rows, "No writs yet.")
  local may, blocked = Writs.MayIssue(me), Writs.Blocked()
  p.issue:SetShown(may)
  p.issue:SetEnabled(blocked == nil)
  p.withdraw:SetShown(w ~= nil and not Goals.State(w.g).done and (ns.IsHighClerist(me) or (may and ns.SameName(w.d.by, me))))
  p.note:SetText(may and blocked and blocked or (R.SOURCES.answered.pts .. " Grace to each who lends a hand, once it is answered. No one is marked for missing one."))
end

function UI.WritDialog(key)
  local d = ns.Data.Get("writs", key)
  if not d then return end
  local g = Writs.Goal(d)
  local st = Goals.State(g)
  local met = g.scope == "each" and #st.met > 0 or st.done
  UI.Info("The writ of " .. ns.FormatDate(d.at), WARM .. Goals.Title(g) .. "|r\n" .. (d.text ~= "" and ("\n" .. d.text .. "\n") or "") ..
    "\n" .. GREY .. "Sealed by " .. ns.Name(d.by) .. ".|r\n" ..
    (met and (GREEN .. "Answered.|r") or "The day turned before it was answered. No one is marked for it.") ..
    (g.scope == "order" and ("\n" .. Goals.Progress(g, st.n) .. ".") or "") .. "\n\n" .. GOLD .. "Who answered:|r " .. answeredBy(g, st))
end

----------------------------------------------------------------------
-- The maker
----------------------------------------------------------------------
local maker
local spec = { deed = "light", count = 1, hours = 24, scope = "order", text = "" }

local function take(from)
  spec = { deed = from.deed, place = from.place, count = from.count, hours = from.hours or 24, scope = "order", text = from.text or "" }
end

local function drawMaker()
  local f = maker
  local def = Goals.DEED[spec.deed]
  f.deed:SetText(def.name)
  f.place:SetShown(def.place ~= nil)
  f.placeLabel:SetShown(def.place ~= nil)
  f.placeLabel:SetText(def.place == "name" and "Its name" or "The place")
  f.place:SetText(Goals.PlaceName(spec) or (def.place == "shrine" and "Any shrine" or def.place == "dungeon" and "Any dungeon" or def.place == "name" and "Give its name" or "Any road"))
  local one = def.single and spec.place ~= nil
  if one then spec.count = 1 end
  f.less:SetEnabled(not one and spec.count > def.least)
  f.more:SetEnabled(not one and spec.count < def.most)
  f.count:SetText(spec.count .. (def.minutes and " minutes" or ""))
  f.hours:SetText(spec.hours .. " hours")
  f.scope:SetText(spec.scope == "order" and "The Order together" or "Each member alone")
  f.reads:SetText(GOLD .. Goals.Title(spec) .. "|r\n" .. GREY .. (spec.scope == "order" and (def.peak and "One company must reach it together." or "Everyone's deeds are added together.") or "Each member must do all of it.") ..
    " It stands " .. spec.hours .. " hours. " .. R.SOURCES.answered.pts .. " Grace to each who answers.|r")
end

local function buildMaker()
  local f = CreateFrame("Frame", "ShieldshardWritMaker", UIParent, "BackdropTemplate")
  UI.Backdrop(f)
  f:SetSize(720, 440)
  f:SetPoint("CENTER", 0, 10)
  f:SetFrameStrata("HIGH")
  if f.SetToplevel then f:SetToplevel(true) end
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  tinsert(UISpecialFrames, "ShieldshardWritMaker")
  local title = f:CreateFontString(nil, "OVERLAY")
  UI.Title(title, 20)
  title:SetPoint("TOP", 0, -18)
  title:SetText("Seal a writ")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)

  f.ideas = UI.List(f, { { "What the road needs", 284 } }, function(s)
    take(s)
    f.words:SetText(spec.text)
    drawMaker()
  end, 34)
  f.ideas:SetPoint("TOPLEFT", 20, -50)
  f.ideas:SetSize(322, 316)
  local hint = UI.Label(f, "Drawn from the Order's own record. Choose one, then change what you like.", "GameFontDisableSmall", 310)
  hint:SetPoint("TOPLEFT", 24, -372)

  local X = 360
  local function label(text, y) local l = UI.Label(f, text, "GameFontNormalSmall"); l:SetPoint("TOPLEFT", X, y); return l end
  label("The deed", -52)
  f.deed = UI.Button(f, "", 210, 24, function()
    local opts = {}
    for _, group in ipairs(Goals.GROUPS) do
      for _, d in ipairs(Goals.DEEDS) do if d.group == group then opts[#opts + 1] = { GREY .. group .. ":|r  " .. d.name, d.key } end end
    end
    UI.Form({ title = "The deed", width = 420, options = opts, default = spec.deed, text = "What shall be asked of the Order?",
      buttons = { { "Choose", function(k)
        if not k then return true end
        if k ~= spec.deed then spec.deed, spec.place, spec.count = k, nil, Goals.DEED[k].start end
        drawMaker()
      end }, { "Cancel" } } })
  end)
  f.deed:SetPoint("TOPLEFT", X - 2, -68)
  f.placeLabel = label("The place", -102)
  f.place = UI.Button(f, "", 210, 24, function()
    if Goals.DEED[spec.deed].place == "name" then
      UI.Form({ title = "What shall be slain?", width = 420, input = spec.place or "", text = "The exact name the game gives it.",
        buttons = { { "Set it", function(_, t) t = ns.Clean(t or "", 60); if t == "" then return true end spec.place = t; drawMaker() end }, { "Cancel" } } })
      return
    end
    UI.Form({ title = "The place", width = 420, options = Writs.Places(spec.deed), default = spec.place or "", text = "Where shall it be done?",
      buttons = { { "Choose", function(v)
        if v == nil then return true end
        spec.place = v ~= "" and v or nil
        drawMaker()
      end }, { "Cancel" } } })
  end)
  f.place:SetPoint("TOPLEFT", X - 2, -118)
  label("How many", -152)
  local function step(by)
    local def = Goals.DEED[spec.deed]
    spec.count = math.max(def.least, math.min(def.most, spec.count + by * def.step))
    drawMaker()
  end
  f.less = UI.Button(f, "-", 26, 24, function() step(-1) end)
  f.less:SetPoint("TOPLEFT", X - 2, -168)
  f.count = UI.Label(f, "", "GameFontHighlight", 84)
  f.count:SetJustifyH("CENTER")
  f.count:SetPoint("LEFT", f.less, "RIGHT", 2, 0)
  f.more = UI.Button(f, "+", 26, 24, function() step(1) end)
  f.more:SetPoint("LEFT", f.count, "RIGHT", 2, 0)
  local until_ = label("It stands", -152)
  until_:ClearAllPoints()
  until_:SetPoint("TOPLEFT", X + 156, -152)
  f.hours = UI.Button(f, "", 80, 24, function()
    for i, h in ipairs(R.WRIT_HOURS) do if h == spec.hours then spec.hours = R.WRIT_HOURS[i % #R.WRIT_HOURS + 1]; break end end
    drawMaker()
  end)
  f.hours:SetPoint("TOPLEFT", X + 154, -168)
  label("Who answers it", -202)
  f.scope = UI.Button(f, "", 170, 24, function() spec.scope = spec.scope == "order" and "each" or "order"; drawMaker() end)
  f.scope:SetPoint("TOPLEFT", X - 2, -218)
  label("In your own words", -252)
  f.words = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
  f.words:SetSize(328, 22)
  f.words:SetPoint("TOPLEFT", X + 4, -268)
  f.words:SetAutoFocus(false)
  f.words:SetMaxLetters(R.WRIT_TEXT)
  f.words:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  f.words:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  f.words:SetScript("OnTextChanged", function(self) spec.text = self:GetText() or "" end)
  f.reads = UI.Label(f, "", "GameFontHighlight", 334)
  f.reads:SetPoint("TOPLEFT", X, -302)
  f.seal = UI.Button(f, "Seal and issue", 150, 26, function()
    local ok, why = Writs.Issue(spec)
    if not ok then ns.Print(why); return end
    f:Hide()
    UI.Refresh()
  end)
  f.seal:SetPoint("BOTTOMLEFT", X - 2, 20)
  local cancel = UI.Button(f, "Cancel", 90, 26, function() f:Hide() end)
  cancel:SetPoint("LEFT", f.seal, "RIGHT", 8, 0)
  f:Hide()
  return f
end

function UI.WritMaker(from)
  local why = Writs.Blocked()
  if why then ns.Print(why); return end
  maker = maker or buildMaker()
  local ideas, rows = Writs.Suggest(), {}
  for _, s in ipairs(ideas) do rows[#rows + 1] = { data = s.spec, cells = { GOLD .. s.title .. "|r\n" .. GREY .. s.why .. "|r" } } end
  maker.ideas:SetRows(rows, "")
  for _, r in ipairs(maker.ideas.rows) do r.cells[1]:SetWordWrap(true) end
  take(from or ideas[1].spec)
  maker.words:SetText(spec.text)
  drawMaker()
  maker:Show()
  if maker.Raise then maker:Raise() end
end

function UI.OpenWrit() UI.Toggle(true); if UI.Page("writ") then UI.SelectTab("writ") end end

UI.PAGES.writ = { buildWrit, refreshWrit }
