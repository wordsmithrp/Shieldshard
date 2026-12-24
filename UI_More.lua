-- Shieldshard: the Roll of Honor and The Order tabs, the shrine's own page, and the dialogs for debts, rites,
-- offerings, relics, signs and sabbaticals.
local ADDON, ns = ...
local UI, R = ns.UI, ns.Rules

local GREY, GOLD, RED, GREEN = "|cff8a8a8a", "|cffe8d27a", "|cffd07060", "|cff8fd16b"
local function me() return ns.PlayerName() end
-- A dialog closes when its button returns, so the next one opens a moment later.
local function after(fn) C_Timer.After(0, fn) end
-- Print why something failed and keep the dialog up; or say it's done.
local function tell(ok, why, done)
  if ok then if done then ns.Print(done) end UI.Refresh(); return end
  ns.Print(why or "The shard would not do it.")
  return true
end

function UI.DialogOpen() local d = _G.ShieldshardDialog; return d ~= nil and d:IsShown() and true or false end

----------------------------------------------------------------------
-- A page to write on: more than one line. spec = { title, text, value, max, save(text), label }
----------------------------------------------------------------------
local editor
function UI.Editor(spec)
  if not editor then
    local f = CreateFrame("Frame", "ShieldshardEditor", UIParent, "BackdropTemplate")
    UI.Backdrop(f)
    f:SetSize(560, 400)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.title = f:CreateFontString(nil, "OVERLAY")
    UI.Title(f.title, 17)
    f.title:SetPoint("TOP", 0, -18)
    f.text = UI.Label(f, "", "GameFontHighlightSmall", 516)
    f.text:SetPoint("TOPLEFT", 22, -44)
    f.subjectLabel = UI.Label(f, "Subject", "GameFontNormal")
    f.subjectLabel:SetPoint("TOPLEFT", f.text, "BOTTOMLEFT", 0, -14)
    f.subject = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.subject:SetSize(430, 22)
    f.subject:SetPoint("TOPLEFT", f.text, "BOTTOMLEFT", 74, -9)
    f.subject:SetAutoFocus(false)
    f.subject:SetMaxLetters(80)
    f.subject:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
    f.box = box
    UI.Backdrop(box, true)
    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    local e = CreateFrame("EditBox", nil, scroll)
    e:SetMultiLine(true)
    e:SetFontObject("GameFontHighlight")
    e:SetWidth(470)
    e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(e)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() e:SetFocus() end)
    f.edit = e
    f.save = UI.Button(f, "Save", 140, 24)
    f.save:SetPoint("BOTTOMLEFT", 20, 18)
    f.cancel = UI.Button(f, "Cancel", 100, 24, function() f:Hide() end)
    f.cancel:SetPoint("BOTTOMRIGHT", -20, 18)
    tinsert(UISpecialFrames, "ShieldshardEditor")
    editor = f
  end
  local f = editor
  f.title:SetText(spec.title or "")
  f.text:SetText(spec.text or "")
  f.subject:SetShown(spec.subject ~= nil)
  f.subjectLabel:SetShown(spec.subject ~= nil)
  f.subject:SetText(spec.subject or "")
  f.box:ClearAllPoints()
  f.box:SetPoint("TOPLEFT", f.text, "BOTTOMLEFT", -4, spec.subject and -38 or -8)
  f.box:SetPoint("BOTTOMRIGHT", -18, 50)
  f.edit:SetMaxLetters(spec.max or 1200)
  f.edit:SetText(spec.value or "")
  f.save:SetText(spec.label or "Save")
  f.save:SetScript("OnClick", function() if spec.save(f.edit:GetText() or "", f.subject:GetText() or "") ~= true then f:Hide() end end)
  f:Show()
  if spec.subject then f.subject:SetFocus() else f.edit:SetFocus() end
end

----------------------------------------------------------------------
-- Blood Debts
----------------------------------------------------------------------
function UI.OfferDebt(o)
  if UI.DialogOpen() then
    ns.Print("Slain by " .. tostring(o.slayer) .. ". Declare a Blood Debt under Actions, War, or type /shard debt, within a day.")
    return
  end
  UI.DeclareDebt(o)
end

function UI.DeclareDebt(o)
  o = o or ns.War.DebtOffer()
  local f = not (o and o.slayer) and ns.War.LastAttacker(300)
  UI.Form({ title = "A Blood Debt", width = 440, input = o and o.slayer or f and f.name or "",
    text = (o and o.slayer and (o.slayer .. " slew you in " .. tostring(o.zone) .. ". ") or "Who slew you? ") ..
      "Declare a Blood Debt, and it stands a month, or until a brother or sister pays it.\n" .. GREY .. "Check the name (First Surname). You have a day to decide.|r",
    buttons = {
      { "Declare a Blood Debt", function(_, name)
        if ns.Trim(name or "") == "" then ns.Print("Name your slayer."); return true end
        return tell(ns.War.DeclareDebtByHand(name))
      end },
      { "Let it go", function() ns.War.DeclineDebt() end },
      { "Later" } } })
end

local function debtLine(e)
  local d = e.d
  local n = ns.Treasury.Bounty(e.key)
  return "|cffff7050" .. ns.Name(d.slayer) .. "|r for " .. ns.Name(d.victim) ..
    "  " .. GREY .. ns.Ago(d.at) .. (d.declared and ", " .. ns.Left(d.at + R.DEBT_DAYS * 86400) or "") .. "|r" .. (n > 0 and ("  " .. GOLD .. "bounty " .. n .. "|r") or "") .. (d.ask and ("  " .. GREEN .. "release asked|r") or "")
end
UI.DebtLine = debtLine

function UI.DebtsDialog()
  local opts = {}
  for _, e in ipairs(ns.War.OpenDebts()) do opts[#opts + 1] = { debtLine(e), e.key } end
  if #opts == 0 then UI.Info("Blood Debts", "No Blood Debt stands. The Order owes no one an answer."); return end
  UI.Form({ title = "Blood Debts", width = 520, options = opts, text = "The oldest first. One kill pays one debt. Choose one to see what can be done.",
    buttons = { { "Choose", function(key)
      if not key then return true end
      after(function() UI.DebtDialog(key) end)
    end }, { "Close" } } })
end

function UI.DebtDialog(key)
  local d = ns.Data.Get("debts", key)
  if not d then return end
  local how, by, e = ns.War.DebtEnd(key, d)
  local total, pledges = ns.Treasury.Bounty(key)
  local lines = { ns.Name(d.slayer) .. " slew " .. ns.Name(d.victim) .. " in " .. tostring(d.zone or "?") .. ", " .. ns.Ago(d.at) .. "." }
  if total > 0 then
    local p = {}
    for w, n in pairs(pledges) do p[#p + 1] = ns.Short(w) .. " " .. n end
    table.sort(p)
    lines[#lines + 1] = GOLD .. "Bounty: " .. total .. " Grace|r (" .. table.concat(p, ", ") .. ")"
  end
  if d.ask then lines[#lines + 1] = GREEN .. ns.Short(d.victim) .. " has asked the Confessor to release it.|r" end
  local buttons = {}
  if how then lines[#lines + 1] = "Ended: " .. how .. (by and (" by " .. ns.Name(by)) or "") .. (e and e.reason and (": " .. e.reason) or "") .. "."
  else
    if d.declared then
      buttons[#buttons + 1] = { "Pledge a bounty", function()
        after(function()
          UI.Form({ title = "A bounty on " .. ns.Short(d.slayer), width = 420, input = "3",
            text = "Up to " .. R.SOURCES.pledged.most .. " Grace from you. Whoever pays the debt collects it (" .. R.BOUNTY_MAX ..
              " at most in all). If the debt is released, it comes back to you.",
            buttons = { { "Pledge it", function(_, n) return tell(ns.Treasury.Pledge(key, n)) end }, { "Cancel" } } })
        end)
      end }
    end
    if ns.SameName(d.victim, me()) and not d.ask and d.declared then
      buttons[#buttons + 1] = { "Lay it down", function() return tell(ns.War.AskRelease(key), nil, "You ask the Confessor to release the debt.") end }
    end
    if ns.War.MayRelease(d) then
      buttons[#buttons + 1] = { "Release it", function() return tell(ns.War.ReleaseDebt(key)) end }
    end
    if ns.War.MayStrike() then
      buttons[#buttons + 1] = { "Strike as false", function()
        after(function()
          UI.Form({ title = "Strike a false debt", width = 440, input = "", text = "A wrong name, or a staged kill. Say why; it is written in the Book.",
            buttons = { { "Strike it", function(_, why) return tell(ns.War.StrikeDebt(key, why)) end }, { "Cancel" } } })
        end)
      end }
    end
  end
  buttons[#buttons + 1] = { "Close" }
  UI.Form({ title = "Blood Debt", width = 540, text = table.concat(lines, "\n"), buttons = buttons })
end

----------------------------------------------------------------------
-- Rites
----------------------------------------------------------------------
function UI.OfferRite(title, text, yes, accept)
  if InCombatLockdown and InCombatLockdown() then ns.Print(text); return end
  UI.Form({ title = title, width = 440, text = text, buttons = {
    { yes, function()
      local ok, why = accept()
      if not ok and why then ns.Print(why) end
    end }, { "Not now" } } })
end

function UI.RitesDialog()
  local opts = {}
  for _, l in ipairs(ns.Rites.Liturgies()) do opts[#opts + 1] = { l.name .. "  " .. GREY .. #l.lines .. " calls|r", l.key } end
  local hc = ns.IsHighClerist(me())
  local buttons = { { "Lead it", function(key)
    if not key then return true end
    return tell(ns.Rites.Lead(key))
  end } }
  if hc then
    local function edit(key)
      local lit
      for _, l in ipairs(ns.Rites.Liturgies()) do if l.key == key then lit = l end end
      after(function()
        UI.Form({ title = "A rite", width = 420, input = lit and lit.name or "", text = "The rite's name:", buttons = { { "Next", function(_, name)
          after(function()
            UI.Editor({ title = name ~= "" and name or "A rite", max = 6000, value = lit and ns.Rites.WriteLines(lit.lines) or "Who holds the road? / We hold it!",
              text = "One call to a line, a slash between the call and the response. A line with no response is only the leader's. \"" ..
                R.AMEN .. "\" and the cry are added at the end.",
              save = function(text) return tell(ns.Rites.SaveLiturgy(key, name, text), nil, "The rite is written.") end })
          end)
        end }, { "Cancel" } } })
      end)
    end
    buttons[#buttons + 1] = { "Write a new one", function() edit(nil) end }
    buttons[#buttons + 1] = { "Edit", function(key) if not key then return true end edit(key) end }
    buttons[#buttons + 1] = { "Drop", function(key) if not key then return true end ns.Rites.DropLiturgy(key) end }
  end
  buttons[#buttons + 1] = { "Close" }
  UI.Form({ title = "Call and response", width = 560, options = opts,
    text = "Lead a rite, and everyone near you with the shard is asked to answer. It takes " .. R.UNLOCK.rites.grace .. " Grace, or an officer.", buttons = buttons })
end

----------------------------------------------------------------------
-- A shrine speaks: its lore, the intentions set there, and the rite it needs
----------------------------------------------------------------------
function UI.ShrineLore(key)
  local st = ns.Shrines.State(key)
  if not st.def or st.def.gone then return end
  local lore = ns.Shrines.Lore(key)
  local lines = { lore ~= "" and ("|cfff0e6c8" .. lore .. "|r") or (GREY .. "No tale of this place is written yet.|r"), "" }
  for i, d in ipairs(ns.Shrines.Intentions(key)) do
    if i <= 4 then lines[#lines + 1] = GOLD .. "\"" .. d.text .. "\"|r  " .. GREY .. ns.Short(d.who) .. "|r" end
  end
  lines[#lines + 1] = st.desecrated and (RED .. "Desecrated by " .. tostring(st.desecratedBy) .. ". It takes two to cleanse it.|r")
    or st.lit and (GOLD .. "Lit by " .. ns.Name(st.litBy) .. ". It fades in " .. (ns.Left(st.fades):gsub(" left", "")) .. ".|r")
    or "The lamp is dark."
  local me = ns.PlayerName()
  if st.active then
    if ns.Fellowship.MarksOf(me)[key] then lines[#lines + 1] = UI.STAR .. GREY .. "You hold its pilgrim's mark (" .. ns.Fellowship.MarkTally(me) .. ").|r"
    else
      lines[#lines + 1] = "\n" .. GOLD .. "You hold no mark from this shrine yet.|r Say the Oath here, to its end, " .. (st.lit and "while the lamp burns" or "once the lamp is lit (the rite that lights it holds the Oath, so it counts)") ..
        ", and the shard gives you its pilgrim's mark: a star beside its name, and one on your arms. " .. R.MARKS_NEEDED .. " complete the pilgrimage. You hold " .. ns.Fellowship.MarkTally(me) .. "."
    end
  end
  local near = ns.Shrines.Here() == key
  local buttons = {}
  if near and st.active and st.lit then
    buttons[#buttons + 1] = { "Pray here", function()
      return tell(ns.Rites.OpenOath(st.def.name, "Kneel, and speak the Oath one line at a time. Stay near the shrine until the end."))
    end }
  end
  if near and st.active then
    buttons[#buttons + 1] = { st.desecrated and "Begin the Cleansing" or (st.lit and "Speak the rite" or "Light the lamp"), function() return tell(ns.Rites.Light(key)) end }
  end
  if st.active then buttons[#buttons + 1] = { "Set an intention", function() after(function() UI.IntentionDialog(key) end) end } end
  buttons[#buttons + 1] = { "Walk on" }
  UI.Form({ title = st.def.name, width = 520, text = table.concat(lines, "\n"), buttons = buttons })
end

function UI.IntentionDialog(key)
  UI.Form({ title = "An intention", width = 460, input = "", text = "For " .. R.INTENTION_DAYS .. " days, everyone who comes to " .. R.SHRINE[key].name ..
    " sees your words. An offering of " .. -R.SOURCES.intention.pts .. " Grace.\n" .. GREY .. "\"Lit for Gadrick, who held the bridge.\"|r",
    buttons = { { "Set it", function(_, t) return tell(ns.Treasury.Intend(key, t)) end }, { "Cancel" } } })
end

function UI.EditLore(key)
  UI.Editor({ title = "The lore of " .. R.SHRINE[key].name, max = 1200, value = ns.Shrines.Lore(key),
    text = "Shown to each member the first time they come near each day.",
    save = function(t) return tell(ns.Shrines.SetLore(key, t), nil, "The lore is written.") end })
end
function UI.EditVerses(key)
  UI.Editor({ title = "The verses of " .. R.SHRINE[key].name, max = 640, value = table.concat(ns.Rites.VersesOf(key), "\n"),
    text = "Three verses, one to a line, each under 190 letters. They are spoken aloud to light the shrine. Leave it empty for the first ones.",
    save = function(t) return tell(ns.Shrines.SetVerses(key, t), nil, "The verses are written.") end })
end

function UI.OfferVerse(key)
  UI.Editor({ title = "A verse for " .. R.SHRINE[key].name, max = 190, value = "", label = "Offer it",
    text = "One verse, under 190 letters. The High Clerist reads it, and may set it in the shrine's rite.",
    save = function(t) return tell(ns.Treasury.OfferVerse(key, t), nil, "Your verse is offered.") end })
end

----------------------------------------------------------------------
-- Offerings
----------------------------------------------------------------------
local function pickShrine(title, text, fn)
  local opts = {}
  for _, st in ipairs(ns.Shrines.All()) do if st.active then opts[#opts + 1] = { st.def.name, st.key } end end
  if #opts == 0 then UI.Info(title, "No shrine is active this season."); return end
  UI.Form({ title = title, width = 440, options = opts, text = text, default = ns.Shrines.Here(), buttons = { { "Next", function(k)
    if not k then return true end
    after(function() fn(k) end)
  end }, { "Cancel" } } })
end

local OFFER = {}
function OFFER.intention() pickShrine("An intention", "At which shrine?", UI.IntentionDialog) end
function OFFER.surety()
  local opts = {}
  for _, p in ipairs(ns.Treasury.Penitents()) do opts[#opts + 1] = { p.who .. "  " .. GREY .. "Vow of " .. R.VOW[p.vow].name .. "|r", p.key } end
  if #opts == 0 then UI.Info("Surety", "No one is under penance."); return end
  UI.Form({ title = "Stand surety", width = 460, options = opts, text = "Vouch for a penitent with " .. -R.SOURCES.surety.pts ..
    " Grace. It comes back to you when they are absolved.", buttons = { { "Stand for them", function(k)
      if not k then return true end
      return tell(ns.Treasury.Vouch(k))
    end }, { "Cancel" } } })
end
function OFFER.hunt()
  local name = ""
  if UnitExists("target") and UnitIsPlayer("target") then local f = ns.War.Learn("target"); if f and f.hostile then name = f.name end end
  UI.Form({ title = "Call the Hunt", width = 440, input = name, text = "Name a foe (First Surname). For a day every shard cries out when they are seen. " ..
    -R.SOURCES.hunt.pts .. " Grace.", buttons = { { "Call it", function(_, n) return tell(ns.Treasury.CallHunt(n)) end }, { "Cancel" } } })
end
function OFFER.feast()
  local opts = {}
  for _, c in ipairs(ns.Treasury.Feasts()) do opts[#opts + 1] = { (c.d.text or "A feast") .. "  " .. GREY .. ns.FormatDateTime(c.d.at) .. "|r", c.key } end
  if #opts == 0 then UI.Info("Endow a feast", "No feast is called. When one is, you can be its host."); return end
  UI.Form({ title = "Endow a feast", width = 480, options = opts, text = "Everyone credited with coming earns 1 more Grace, and the Book names you its host. " ..
    -R.SOURCES.endowed.pts .. " Grace.", buttons = { { "Be its host", function(k)
      if not k then return true end
      return tell(ns.Treasury.Endow(k))
    end }, { "Cancel" } } })
end
function OFFER.rename() UI.MyTitles() end
function OFFER.bounty() UI.DebtsDialog() end
function UI.OfferingsDialog()
  local function cost(s) return "  " .. GOLD .. -R.SOURCES[s].pts .. "|r" end
  UI.Form({ title = "Offerings", width = 480, text = "Grace buys honor, scenes and a say in things. You can only give what is above what your rank keeps.",
    options = {
      { "Set an intention at a shrine" .. cost("intention"), "intention" },
      { "Stand surety for a penitent" .. cost("surety") .. GREY .. "  (returned)|r", "surety" },
      { "Call the Hunt on a foe" .. cost("hunt"), "hunt" },
      { "Endow a feast" .. cost("endowed"), "feast" },
      { "Make an epithet your own" .. cost("renamed"), "rename" },
      { "Pledge a bounty on a Blood Debt" .. GREY .. "  up to " .. R.SOURCES.pledged.most .. "|r", "bounty" } },
    buttons = { { "Next", function(k)
      if not k then return true end
      after(OFFER[k])
    end }, { "Close" } } })
end

function UI.UnlocksDialog()
  local opts = {}
  for _, u in ipairs(R.UNLOCKS) do
    local ok = ns.Grace.Unlocked(me(), u.key)
    opts[#opts + 1] = { (ok and GREEN .. "open|r  " or GREY .. u.grace .. " Grace|r  ") .. u.name, u.key }
  end
  UI.Form({ title = "What Grace opens", width = 500, options = opts, text = "These need Grace, but don't spend it.", buttons = { { "Use it", function(k)
    if not k then return true end
    local ok, why = ns.Grace.Unlocked(me(), k)
    if k == "signs" then ok = true end -- anyone may leave a sign; the Grace only makes it last
    if not ok then ns.Print(why); return true end
    after(function()
      if k == "rites" then UI.RitesDialog() elseif k == "signs" then UI.SignsDialog()
      elseif k == "verse" then pickShrine("A verse", "For which shrine?", UI.OfferVerse)
      else
        UI.Form({ title = "A question for the Moot", width = 460, input = "", text = "The officer who presides at the next vote will see it.",
          buttons = { { "Propose it", function(_, t) return tell(ns.Treasury.Ask(t), nil, "Your question is laid before the Order.") end }, { "Cancel" } } })
      end
    end)
  end }, { "Close" } } })
end

function UI.SquireDialog()
  local cur = ns.Fellowship.SquireOf(me())
  local opts = {}
  for _, o in ipairs(UI.MemberOptions(true)) do
    local s = ns.RankStep(o[2])
    if s > 0 and s <= R.RANK_STEP.companion then opts[#opts + 1] = o end
  end
  UI.Form({ title = "Your squire", width = 420, options = opts, text = (cur and ("Now: " .. ns.Name(cur) .. ". ") or "") ..
    "A Wayfarer or Companion to ride at your side. You earn a little Grace for each fight you win together.", buttons = {
      { "Take as squire", function(w) if not w then return true end return tell(ns.Fellowship.TakeSquire(w)) end },
      { "Release", function() ns.Fellowship.TakeSquire(nil) end }, { "Cancel" } } })
end

----------------------------------------------------------------------
-- Road signs and sabbaticals
----------------------------------------------------------------------
function UI.SignsDialog()
  local opts = {}
  for _, s in ipairs(ns.Signs.All()) do
    opts[#opts + 1] = { "\"" .. s.d.text .. "\"  " .. GREY .. tostring(s.d.zone) .. ", " .. ns.Short(s.d.who) .. ", " .. ns.Left(s.d.till) .. "|r", s.key }
  end
  UI.Form({ title = "Road signs", width = 560, options = #opts > 0 and opts or nil, input = "",
    text = "Leave a sign where you stand. Guildmates see it when they ride near. It fades after " .. (ns.Grace.Unlocked(me(), "signs") and "three days." or "a day."),
    buttons = { { "Leave a sign here", function(_, t)
      local ok, days = ns.Signs.Leave(t)
      return tell(ok, days, "Your sign stands for " .. tostring(days) .. (days == 1 and " day." or " days."))
    end }, { "Take one down", function(k)
      if not k then return true end
      if not ns.Signs.Remove(k) then ns.Print("Only the one who left it, or an officer, takes a sign down."); return true end
    end }, { "Close" } } })
end

function UI.LeaveDialog(name)
  local own = not name or ns.SameName(name, me())
  local l = ns.Grace.OnLeave(name or me())
  if l and own then
    UI.Form({ title = "On sabbatical", width = 420, text = "You are away until " .. ns.FormatDate(l.till) .. ". Your Grace doesn't fade.",
      buttons = { { "I have returned", function() return tell(ns.Keeping.Return()) end }, { "Not yet" } } })
    return
  end
  UI.Form({ title = own and "Take a sabbatical" or ("Leave for " .. ns.Short(name)), width = 460, default = 2,
    options = { { "One week", 1 }, { "Two weeks", 2 }, { "Three weeks", 3 }, { "Four weeks", 4 } },
    text = (own and "Your" or "Their") .. " Grace won't fade, and those weeks don't count against " .. (own and "your" or "their") ..
      " standing. The Roster shows only that " .. (own and "you are" or "they are") .. " away, and until when. It ends early when " ..
      (own and "you return" or "they return") .. ", or next earn" .. (own and "" or "") .. " Grace.",
    buttons = { { own and "Set out" or "Enter it", function(w) return tell(ns.Keeping.Leave(w, not own and name or nil)) end }, { "Cancel" } } })
end

----------------------------------------------------------------------
-- The Roll of Honor
----------------------------------------------------------------------
local when, view = "season", "titles"
local WHEN = { season = "This season", month = "This month", all = "All time" }
local NEXT = { season = "month", month = "all", all = "season" }
local VIEWS = { titles = "Titles", laurels = "Laurels", horde = "The Horde" }
local NEXTV = { titles = "laurels", laurels = "horde", horde = "titles" }

local function buildHonor(p)
  p.list = UI.List(p, { { "Title", 170 }, { "Held by", 180 }, { "", 190 } }, function(x) UI.HonorDialog(x) end)
  p.list:SetPoint("TOPLEFT")
  p.list:SetPoint("BOTTOMRIGHT", 0, 34)
  p.view = UI.Button(p, "", 110, 24, function() view = NEXTV[view]; UI.Refresh() end)
  p.view:SetPoint("BOTTOMLEFT", 0, 2)
  p.when = UI.Button(p, "", 110, 24, function() when = NEXT[when]; UI.Refresh() end)
  p.when:SetPoint("LEFT", p.view, "RIGHT", 8, 0)
  p.mine = UI.Button(p, "My titles", 100, 24, function() UI.MyTitles() end)
  p.mine:SetPoint("LEFT", p.when, "RIGHT", 8, 0)
  p.foe = UI.Button(p, "Name a foe", 110, 24, function() UI.NameFoeDialog() end)
  p.foe:SetPoint("LEFT", p.mine, "RIGHT", 8, 0)
end

local function refreshHonor(p)
  p.view:SetText(VIEWS[view])
  p.when:SetText(WHEN[when])
  p.when:SetShown(view == "titles")
  p.foe:SetShown(view == "horde" and ns.IAmOfficer())
  local rows = {}
  if view == "titles" then
    local held = ns.Honor.Holders()
    for _, h in ipairs(R.HONORS) do
      local lead, second
      if when == "season" then
        local x = held[h.key]
        lead, second = x and { name = x.name, n = x.n }, x and x.second
      else
        local b = ns.Honor.Board(h, when)
        lead, second = b[1] and b[1].n >= h.min and b[1] or nil, b[2]
      end
      if lead or not h.wry then
        rows[#rows + 1] = { data = { h = h }, cells = { (h.wry and GREY or GOLD) .. h.text .. "|r",
          lead and (ns.ColorName(lead.name) .. "  " .. lead.n) or GREY .. "no one yet (" .. h.min .. " to hold it)|r",
          second and (GREY .. "then|r " .. ns.Short(second.name) .. " " .. second.n) or "" } }
      end
    end
  elseif view == "laurels" then
    local by = {}
    for _, d in ns.Data.Each("laurels") do
      local def = R.LAUREL[d.key or ""]
      if def and ns.IsGuildmate(d.who) and (not def.wry or ns.Honor.Style(d.who).wry) then by[d.key] = by[d.key] or {}; table.insert(by[d.key], ns.Short(d.who)) end
    end
    for _, l in ipairs(R.LAURELS) do
      if by[l.key] or not l.wry then
        if by[l.key] then table.sort(by[l.key]) end
        rows[#rows + 1] = { data = { l = l, who = by[l.key] }, cells = { GOLD .. l.text .. "|r", by[l.key] and table.concat(by[l.key], ", ") or GREY .. "no one yet|r", GREY .. l.desc .. "|r" } }
      end
    end
  else
    for _, x in pairs(ns.Honor.Foes()) do
      if x.titles[1] then
        rows[#rows + 1] = { n = (x.n.slew or 0) + (x.n.met or 0), data = { foe = x }, cells = { "|cffff7050" .. x.titles[1] .. "|r", x.name,
          "slew " .. (x.n.slew or 0) .. ", fell " .. (x.n.met or 0) } }
      end
    end
    table.sort(rows, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.cells[2] < b.cells[2] end)
  end
  p.list:SetRows(rows, view == "horde" and "No foe has earned a name yet." or "No title is held yet.")
end

function UI.HonorDialog(x)
  if x.h then
    local lines = { "Most " .. x.h.desc .. ". " .. (x.h.wry and "Only those who ask to be counted for wry titles are listed." or "Held by whoever leads this season."), "" }
    for _, w in ipairs({ "season", "month", "all" }) do
      local b, t = ns.Honor.Board(x.h, w), {}
      for i = 1, math.min(3, #b) do t[i] = ns.Short(b[i].name) .. " " .. b[i].n end
      lines[#lines + 1] = GOLD .. WHEN[w] .. ":|r " .. (#t > 0 and table.concat(t, ", ") or GREY .. "no one|r")
    end
    local row = ns.Data.Get("honors", x.h.key)
    local held = ns.Honor.Holders()[x.h.key]
    if held and x.h.pair then lines[#lines + 1] = "Held together with " .. (ns.Fellowship.SiblingOf(held.name) or "their shield-sibling") .. "." end
    if row and type(row.past) == "table" and #row.past > 0 then
      local past = {}
      for i, q in ipairs(row.past) do if i <= 6 then past[#past + 1] = ns.Short(q.who) .. " (" .. ns.FormatDate(q.at) .. ")" end end
      lines[#lines + 1] = "\nBefore them: " .. table.concat(past, ", ")
    end
    UI.Info(x.h.text, table.concat(lines, "\n"))
  elseif x.l then UI.Info(x.l.text, "For one who " .. x.l.desc .. ". Earned once, and kept.\n\n" .. (x.who and table.concat(x.who, ", ") or "No one yet."))
  elseif x.foe then
    local f, v = x.foe, {}
    for w, n in pairs(f.vict) do v[#v + 1] = { w, n } end
    table.sort(v, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    for i, q in ipairs(v) do v[i] = ns.Short(q[1]) .. " " .. q[2] end
    UI.Info(f.name, table.concat(f.titles, ", ") .. "\n\nSlew " .. (f.n.slew or 0) .. " of ours" .. (#v > 0 and (" (" .. table.concat(v, ", ", 1, math.min(#v, 8)) .. ")") or "") ..
      ". Fell to us " .. (f.n.met or 0) .. " times.")
  end
end

function UI.MyTitles()
  local s, opts = ns.Honor.Style(me()), {}
  for _, e in ipairs(ns.Honor.Of(me())) do opts[#opts + 1] = { e.text .. (s.wear == e.key and ("  " .. GREEN .. "worn|r") or ""), e.key } end
  UI.Form({ title = "My titles", width = 560, options = #opts > 0 and opts or nil,
    text = (#opts > 0 and "Choose the one you go by." or "You hold no titles yet.") .. "\nWry titles: " .. (s.wry and (GREEN .. "count me in|r") or (GREY .. "leave me out|r")), buttons = {
      { "Wear it", function(k) if not k then return true end return tell(ns.Honor.Wear(k)) end },
      { "Go without", function() return tell(ns.Honor.Wear("none")) end },
      { "Make it my own", function(k)
        if not (R.HONOR[k or ""] or R.LAUREL[k or ""]) then ns.Print("Choose a title or laurel you hold."); return true end
        after(function()
          UI.Form({ title = (R.HONOR[k] or R.LAUREL[k]).text .. " of...", width = 420, input = "", text = "\"Menethil\", \"the North Road\". An offering of " .. -R.SOURCES.renamed.pts .. " Grace.",
            buttons = { { "Make the offering", function(_, t) return tell(ns.Honor.Rename(k, t)) end }, { "Cancel" } } })
        end)
      end },
      { s.wry and "No wry titles" or "Count me for wry ones", function() ns.Honor.SetWry(not s.wry); after(UI.MyTitles) end },
      { "Close" } } })
end

function UI.NameFoeDialog()
  local name = ""
  if UnitExists("target") and UnitIsPlayer("target") then local f = ns.War.Learn("target"); if f and f.hostile then name = f.name end end
  UI.Form({ title = "Name a foe", width = 440, input = name, text = "The foe (First Surname). Your target fills it in.", buttons = {
    { "Name them", function(_, foe)
      after(function()
        UI.Form({ title = foe, width = 420, input = ns.Honor.FoeTitle(foe) or "", text = "What does the Order call them?", buttons = {
          { "So be it", function(_, t) if ns.Trim(t or "") == "" then return true end return tell(ns.Honor.NameFoe(foe, t)) end }, { "Cancel" } } })
      end)
    end },
    { "Strike their titles", function(_, foe) return tell(ns.Honor.NameFoe(foe, "")) end },
    { "Let the shard decide", function(_, foe) ns.Honor.NameFoe(foe, nil) end }, { "Cancel" } } })
end

function UI.VersesDialog()
  local opts = {}
  for _, v in ipairs(ns.Treasury.Verses()) do opts[#opts + 1] = { R.SHRINE[v.d.shrine].name .. ", " .. ns.Short(v.d.who) .. ": " .. v.d.text, v.key } end
  if #opts == 0 then UI.Info("Verses offered", "None are waiting."); return end
  local function set(n) return function(k) if not k then return true end return tell(ns.Treasury.JudgeVerse(k, n), nil, n and "It will be spoken there." or "Turned away.") end end
  UI.Form({ title = "Verses offered", width = 620, options = opts, text = "Set it in the shrine's rite in place of a verse, or turn it away.",
    buttons = { { "As the first", set(1) }, { "The second", set(2) }, { "The third", set(3) }, { "Turn away", set(nil) }, { "Close" } } })
end

UI.ExtraTabs = {
  { key = "honor", name = "The Roll of Honor", build = buildHonor, refresh = refreshHonor, after = "roll" },
}
