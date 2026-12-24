-- Shieldshard: the window. Tabs along the top, and under each its own pages.
local ADDON, ns = ...
local UI = ns.UI

local main, current, here
local tabs, subs, built, last = {}, {}, {}, {}

local function officer() return ns.ICanShrive() end
local function needed() return ns.ICanShrive() or ns.Arms.MayApprove(ns.PlayerName()) end
local function writs() return ns.Writs.MayIssue(ns.PlayerName()) end
local function tells() return ns.Camps.MayTell(ns.PlayerName()) end
local function pages() return ns.Pages.MayWrite(ns.PlayerName()) end
-- { key, name, pages = { { page, name, who may see it } } }
local TREE = {
  { key = "record", name = "Service Record", pages = { { "mine", "Overview" }, { "arms", "Arms" }, { "vows", "Vows" }, { "deeds", "Deeds" }, { "bonds", "Bonds and honors" } } },
  { key = "actions", name = "Actions", pages = { { "calls", "The board" }, { "war", "War" }, { "giving", "Giving" }, { "prayer", "Prayer" }, { "writ", "The writ", hidden = true } } },
  { key = "roster", name = "Roster", pages = { { "roll", "Members" }, { "crafts", "Crafts" }, { "honor", "Roll of Honor" } } },
  { key = "tale", name = "Story", pages = { { "story", "Our story" }, { "pages", "Hidden pages" }, { "tales", "Chapters past" } } },
  { key = "chronicles", name = "Chronicles", pages = { { "book", "Book of the Road" } } },
  { key = "officer", name = "Officer", pages = { { "needs", "Needs you", needed }, { "chaplain", "Cases", officer }, { "ocalls", "Calls", ns.IAmOfficer }, { "owar", "War", ns.IAmOfficer }, { "offices", "Offices", ns.IAmOfficer } } },
  { key = "tools", name = "Toolset", pages = { { "camps", "Campaigns", tells }, { "twrits", "Writs", writs }, { "tpages", "Pages", pages } } },
  { key = "settings", name = "Settings", corner = true, pages = { { "settings", "Alerts" }, { "practice", "Practice" } } },
}
local ALIAS = { order = "giving", shrines = "calls" } -- names from the older window
for _, x in ipairs(UI.ExtraTabs or {}) do UI.PAGES[x.key] = UI.PAGES[x.key] or { x.build, x.refresh } end

local function find(page)
  for _, t in ipairs(TREE) do for _, q in ipairs(t.pages) do if q[1] == page then return t, q end end end
end
local function maySee(q) return q[3] == nil or q[3]() == true end
local function firstOf(t) for _, q in ipairs(t.pages) do if maySee(q) then return q[1] end end end

local function page(key)
  if not built[key] then
    local p = CreateFrame("Frame", nil, main)
    p:SetPoint("TOPLEFT", 20, -114)
    p:SetPoint("BOTTOMRIGHT", -20, 20)
    built[key] = p
    p:Hide()
    UI.PAGES[key][1](p)
  end
  return built[key]
end

function UI.Page(key) return main and find(ALIAS[key] or key) and page(ALIAS[key] or key) or nil end
function UI.Current() return current end

function UI.SelectTab(key)
  key = ALIAS[key] or key
  if not main then return end
  local t, q = find(key)
  if not t or not maySee(q) then return end
  local p = page(key)
  for k, other in pairs(built) do if k ~= key then other:Hide() end end
  current, here, last[t.key] = key, t, key
  p:Show()
  UI.Refresh()
end

-- A tab: flat, gold when chosen.
local function tab(parent, small)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetHeight(small and 22 or 28)
  if not small then UI.Backdrop(b, true) end
  b.text = UI.Label(b, "", small and "GameFontHighlight" or "GameFontNormal")
  b.text:SetPoint("CENTER", 0, small and 1 or 0)
  b.line = b:CreateTexture(nil, "ARTWORK")
  b.line:SetColorTexture(0.91, 0.82, 0.48, 1)
  b.line:SetHeight(2)
  b.line:SetPoint("BOTTOMLEFT", 2, 0)
  b.line:SetPoint("BOTTOMRIGHT", -2, 0)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 0.9, 0.5, 0.1)
  function b:Draw(name, on)
    self.text:SetText(name)
    self.text:SetTextColor(on and 1 or 0.72, on and 0.93 or 0.73, on and 0.72 or 0.78)
    self.line:SetShown(on)
    if self.SetBackdropColor and not small then self:SetBackdropColor(on and 0.28 or 0.1, on and 0.25 or 0.12, on and 0.13 or 0.18, 1) end
    self:SetWidth((self.text:GetStringWidth() or 60) + (small and 22 or 30))
  end
  return b
end

local function build()
  main = CreateFrame("Frame", "ShieldshardFrame", UIParent, "BackdropTemplate")
  UI.Backdrop(main)
  main:SetSize(900, 600)
  main:SetPoint("CENTER")
  main:SetFrameStrata("HIGH")
  main:EnableMouse(true)
  main:SetMovable(true)
  main:SetClampedToScreen(true)
  main:RegisterForDrag("LeftButton")
  main:SetScript("OnDragStart", main.StartMoving)
  main:SetScript("OnDragStop", main.StopMovingOrSizing)
  tinsert(UISpecialFrames, "ShieldshardFrame")
  main.title = main:CreateFontString(nil, "OVERLAY")
  UI.Title(main.title, 22)
  main.title:SetPoint("TOP", 0, -16)
  local close = CreateFrame("Button", nil, main, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -6, -6)
  for i, t in ipairs(TREE) do
    local b = tab(main)
    b:SetScript("OnClick", function() UI.SelectTab(last[t.key] and maySee(select(2, find(last[t.key]))) and last[t.key] or firstOf(t)) end)
    tabs[i] = b
  end
  for i = 1, 5 do
    local b = tab(main, true)
    b:SetScript("OnClick", function(self) UI.SelectTab(self.page) end)
    subs[i] = b
  end
  -- the practice bar, above the window
  local bar = CreateFrame("Frame", nil, main, "BackdropTemplate")
  UI.Backdrop(bar, true)
  if bar.SetBackdropColor then bar:SetBackdropColor(0.25, 0.18, 0.42, 0.97) end
  bar:SetPoint("BOTTOMLEFT", main, "TOPLEFT", 8, -6)
  bar:SetPoint("BOTTOMRIGHT", main, "TOPRIGHT", -8, -6)
  bar:SetHeight(34)
  bar.text = UI.Label(bar, "Practice. Nothing here reaches the guild. See it as:", "GameFontHighlight")
  bar.text:SetPoint("LEFT", 12, 0)
  bar.as = UI.Button(bar, "", 130, 22, function()
    local opts = {}
    for _, r in ipairs(ns.Practice.RANKS) do opts[#opts + 1] = { r[1], r[2] } end
    UI.Form({ title = "See it as", width = 340, options = opts, default = ns.Practice.Rank(), buttons = { { "So be it", function(r) if not r then return true end ns.Practice.SeeAs(r); UI.Refresh() end }, { "Cancel" } } })
  end)
  bar.as:SetPoint("LEFT", bar.text, "RIGHT", 10, 0)
  bar.leave = UI.Button(bar, "Leave practice", 120, 22, function() ns.Practice.Stop(); UI.Refresh() end)
  bar.leave:SetPoint("RIGHT", -10, 0)
  bar.set = UI.Button(bar, "Practice tools", 110, 22, function() UI.SelectTab("practice") end)
  bar.set:SetPoint("RIGHT", bar.leave, "LEFT", -6, 0)
  main.bar = bar
  main:SetScript("OnShow", function() UI.Refresh() end)
end

-- How much waits on me: looked at again after a few seconds, or when I open the page.
local counted, countAt, countFor = 0, 0, nil
local function waiting()
  if ns.Now() - countAt >= 5 or current == "needs" or countFor ~= ns.practice then counted, countAt, countFor = #UI.Waiting(), ns.Now(), ns.practice end
  return counted
end

function UI.Refresh()
  if not main or not main:IsShown() then return end
  local t, q = find(current)
  if not maySee(q) then UI.SelectTab("mine"); return end
  main.title:SetText(ns.GuildKey() or "The Order")
  main.bar:SetShown(ns.practice == true)
  if ns.practice then for _, r in ipairs(ns.Practice.RANKS) do if r[2] == ns.Practice.Rank() then main.bar.as:SetText(r[1]) end end end
  local x = 20
  for i, tr in ipairs(TREE) do
    local b, shown = tabs[i], firstOf(tr) ~= nil
    b:SetShown(shown)
    if shown then
      local n = tr.key == "officer" and waiting() or 0
      b:Draw(tr.name .. (n > 0 and ("  |cffffb38a" .. n .. "|r") or ""), tr == here)
      b:ClearAllPoints()
      if tr.corner then b:SetPoint("TOPRIGHT", -20, -48) else b:SetPoint("TOPLEFT", x, -48); x = x + (b:GetWidth() or 90) + 4 end
    end
  end
  x = 20
  local n = 0
  if #here.pages > 1 then
    for _, s in ipairs(here.pages) do
      if maySee(s) and not s.hidden then
        n = n + 1
        local b = subs[n]
        b.page = s[1]
        b:Draw(s[1] == "chaplain" and not ns.ICanJudge() and "Confessional" or s[2], s[1] == current)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x, -82)
        b:Show()
        x = x + (b:GetWidth() or 80) + 4
      end
    end
  end
  for i = n + 1, #subs do subs[i]:Hide() end
  ns.Try("window: " .. current, UI.PAGES[current][2], built[current])
end

function UI.Toggle(forceShow)
  if not ns.Data.Ready() then ns.Print("The shard is still waking (waiting for the guild roster). Try again in a moment."); return end
  if not main then build(); current = "mine"; UI.SelectTab("mine") end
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
ns.On("ROSTER", soon)
ns.On("DATA_READY", function()
  if C_Timer then C_Timer.NewTicker(5, function() if current == "calls" then UI.Refresh() end end) end
end)
