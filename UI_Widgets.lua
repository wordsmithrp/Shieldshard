-- Shieldshard: widget kit. Cathedral look: dark slate, pale gold trim, Morpheus headings.
local ADDON, ns = ...

local UI = {}
ns.UI = UI

UI.GOLD = { 0.91, 0.82, 0.48 }
UI.TITLE_FONT = "Fonts\\MORPHEUS.TTF"

local WINDOW_BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8X8",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
  tile = false, edgeSize = 28,
  insets = { left = 8, right = 8, top = 8, bottom = 8 },
}
local PANEL_BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8X8",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = false, edgeSize = 12,
  insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

function UI.Backdrop(f, panel)
  if not f.SetBackdrop then return end
  if panel then
    f:SetBackdrop(PANEL_BACKDROP)
    f:SetBackdropColor(0.05, 0.06, 0.09, 0.85)
    f:SetBackdropBorderColor(0.55, 0.5, 0.35, 1)
  else
    f:SetBackdrop(WINDOW_BACKDROP)
    f:SetBackdropColor(0.07, 0.08, 0.12, 0.96)
    f:SetBackdropBorderColor(1, 0.9, 0.6, 1)
  end
end

function UI.Title(fs, size)
  if not (fs.SetFont and fs:SetFont(UI.TITLE_FONT, size or 18, "")) then fs:SetFontObject("GameFontNormalLarge") end
  fs:SetTextColor(UI.GOLD[1], UI.GOLD[2], UI.GOLD[3])
end

function UI.Label(parent, text, font, width)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
  fs:SetJustifyH("LEFT")
  if width then fs:SetWidth(width); fs:SetWordWrap(true) end
  fs:SetText(text or "")
  return fs
end

function UI.Button(parent, text, w, h, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w or 110, h or 22)
  b:SetText(text)
  if onClick then b:SetScript("OnClick", onClick) end
  return b
end

function UI.Check(parent, text, get, set)
  local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  c:SetSize(24, 24)
  local l = UI.Label(c, text, "GameFontHighlight")
  l:SetPoint("LEFT", c, "RIGHT", 2, 0)
  c:SetScript("OnShow", function(self) self:SetChecked(get()) end)
  c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
  return c
end

----------------------------------------------------------------------
-- Scrolling list. columns = { { title, width }, ... }; each row is { cells = {...}, data = any }
----------------------------------------------------------------------
function UI.List(parent, columns, onClick, rowH)
  rowH = rowH or 20
  local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  UI.Backdrop(box, true)
  local header = CreateFrame("Frame", nil, box)
  header:SetPoint("TOPLEFT", 6, -4)
  header:SetPoint("TOPRIGHT", -26, -4)
  header:SetHeight(18)
  local x = 0
  for _, c in ipairs(columns) do
    local fs = UI.Label(header, c[1], "GameFontNormalSmall")
    fs:SetPoint("LEFT", x, 0)
    fs:SetWidth(c[2])
    x = x + c[2]
  end
  local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 6, -24)
  scroll:SetPoint("BOTTOMRIGHT", -26, 6)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(x, 1)
  scroll:SetScrollChild(content)
  box.columns = columns
  box.rows, box.empty = {}, UI.Label(content, "", "GameFontDisable")
  box.empty:SetPoint("TOPLEFT", 4, -6)

  function box:SetRows(rows, emptyText)
    for i, r in ipairs(rows) do
      local row = self.rows[i]
      if not row then
        row = CreateFrame("Button", nil, content)
        row:SetHeight(rowH)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("RIGHT", content, "RIGHT")
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 0.9, 0.5, 0.12)
        row.cells = {}
        local cx = 0
        for ci, c in ipairs(columns) do
          local fs = UI.Label(row, "", "GameFontHighlightSmall")
          fs:SetPoint("LEFT", cx + 2, 0)
          fs:SetWidth(c[2] - 4)
          fs:SetWordWrap(false)
          row.cells[ci] = fs
          cx = cx + c[2]
        end
        row:SetScript("OnClick", function(self) if onClick and self.data ~= nil then onClick(self.data) end end)
        self.rows[i] = row
      end
      local cx = 0
      for ci = 1, #columns do
        local cell = row.cells[ci]
        cell:ClearAllPoints()
        cell:SetPoint("LEFT", cx + 2, 0)
        cell:SetWidth(columns[ci][2] - 4)
        cell:SetText(r.cells[ci] or "")
        cx = cx + columns[ci][2]
      end
      row.data = r.data
      row:Show()
    end
    for i = #rows + 1, #self.rows do self.rows[i]:Hide() end
    content:SetHeight(math.max(1, #rows * rowH))
    local total = 0
    for _, c in ipairs(columns) do total = total + c[2] end
    content:SetWidth(math.max(total, scroll:GetWidth() or 0))
    self.empty:SetText(#rows == 0 and (emptyText or "") or "")
  end
  return box
end

----------------------------------------------------------------------
-- A scrolling block of text (the Book, service records)
----------------------------------------------------------------------
function UI.TextBox(parent)
  local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  UI.Backdrop(box, true)
  local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 8, -8)
  scroll:SetPoint("BOTTOMRIGHT", -28, 8)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(400, 1)
  scroll:SetScrollChild(content)
  local fs = UI.Label(content, "", "GameFontHighlight")
  fs:SetPoint("TOPLEFT")
  fs:SetSpacing(2)
  function box:SetText(t)
    local w = (scroll:GetWidth() or 0) - 4
    if w < 100 then w = math.max(100, (box:GetWidth() or 540) - 40) end
    content:SetWidth(w)
    fs:SetWidth(w)
    fs:SetWordWrap(true)
    fs:SetText(t or "")
    content:SetHeight(math.max(1, (fs:GetStringHeight() or 0) + 8))
  end
  return box
end

----------------------------------------------------------------------
-- One dialog for every question.
-- spec = { title, text, input = default text or nil, multi = bool, options = { {text, value} },
--          buttons = { { text, fn(value, inputText) } }, width }
----------------------------------------------------------------------
local dialog

local function buildDialog()
  local d = CreateFrame("Frame", "ShieldshardDialog", UIParent, "BackdropTemplate")
  UI.Backdrop(d)
  d:SetFrameStrata("DIALOG")
  d:SetPoint("CENTER", 0, 80)
  d:EnableMouse(true)
  d:SetMovable(true)
  d:RegisterForDrag("LeftButton")
  d:SetScript("OnDragStart", d.StartMoving)
  d:SetScript("OnDragStop", d.StopMovingOrSizing)
  d.title = d:CreateFontString(nil, "OVERLAY")
  UI.Title(d.title, 17)
  d.title:SetPoint("TOP", 0, -18)
  d.text = UI.Label(d, "", "GameFontHighlight")
  d.text:SetPoint("TOPLEFT", 22, -44)
  d.text:SetWordWrap(true)
  d.input = CreateFrame("EditBox", nil, d, "InputBoxTemplate")
  d.input:SetHeight(22)
  d.input:SetAutoFocus(false)
  d.input:SetMaxLetters(200)
  d.input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  d.list = UI.List(d, { { "", 300 } }, function(value)
    if d.multi then d.choice[value] = not d.choice[value] or nil else d.choice = value end
    d:Mark()
  end, 18)
  d.buttons = {}
  local close = CreateFrame("Button", nil, d, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)
  function d:Mark()
    for i, row in ipairs(self.list.rows) do
      local on
      if self.multi then
        on = self.choice[row.data] == true
        row.cells[1]:SetText((on and "|cff8fd16b[x]|r " or "|cff8a8a8a[  ]|r ") .. ((self.labels and self.labels[i]) or ""))
      else
        on = row.data == self.choice
      end
      row.cells[1]:SetTextColor(on and 1 or 0.85, on and 0.82 or 0.85, on and 0.3 or 0.85)
    end
  end
  tinsert(UISpecialFrames, "ShieldshardDialog")
  return d
end

function UI.Form(spec)
  dialog = dialog or buildDialog()
  local d = dialog
  local w = spec.width or 380
  d:SetWidth(w)
  d.title:SetText(spec.title or "")
  d.text:SetWidth(w - 44)
  d.text:SetText(spec.text or "")
  local y = 50 + (d.text:GetStringHeight() or 14)
  d.choice = nil
  if spec.options then
    d.list:ClearAllPoints()
    d.list:SetPoint("TOPLEFT", 18, -y - 4)
    d.list:SetSize(w - 36, math.min(220, 30 + #spec.options * 18))
    d.list.columns[1][2] = w - 70
    local rows = {}
    for _, o in ipairs(spec.options) do rows[#rows + 1] = { cells = { o[1] }, data = o[2] } end
    d.list:SetRows(rows)
    d.labels = {}
    for i, r in ipairs(rows) do d.labels[i] = r.cells[1] end
    d.list:Show()
    d.multi = spec.multi and true or false
    if d.multi then
      d.choice = {}
      for k, v in pairs(spec.default or {}) do d.choice[k] = v end
    elseif spec.default ~= nil then d.choice = spec.default end
    d:Mark()
    y = y + 10 + d.list:GetHeight()
  else
    d.list:SetRows({}) -- nothing left over from the last question
    d.list:Hide()
  end
  if spec.input ~= nil then
    d.input:ClearAllPoints()
    d.input:SetPoint("TOPLEFT", 26, -y - 6)
    d.input:SetWidth(w - 52)
    d.input:SetText(spec.input or "")
    d.input:Show()
    d.input:SetFocus()
    y = y + 34
  else
    d.input:Hide()
  end
  for _, b in ipairs(d.buttons) do b:Hide() end
  local n = #(spec.buttons or {})
  local bw = math.min(200, (w - 40 - (n - 1) * 8) / math.max(1, n))
  for i, bs in ipairs(spec.buttons or {}) do
    local b = d.buttons[i]
    if not b then b = UI.Button(d, "", bw, 24); d.buttons[i] = b end
    b:SetWidth(bw)
    b:SetText(bs[1])
    b:ClearAllPoints()
    b:SetPoint("BOTTOMLEFT", 20 + (i - 1) * (bw + 8), 18)
    b:SetScript("OnClick", function()
      local keep = bs[2] and bs[2](d.choice, d.input:IsShown() and ns.Trim(d.input:GetText()) or nil)
      if keep ~= true then d:Hide() end
    end)
    b:Show()
  end
  d:SetHeight(y + 56)
  d:Show()
end

function UI.Confirm(text, onYes, yes)
  UI.Form({ title = "Shieldshard", text = text, buttons = { { yes or "Yes", onYes }, { "Cancel" } } })
end

function UI.Info(title, text)
  UI.Form({ title = title, text = text, width = 440, buttons = { { "Close" } } })
end

-- Pick a guildmate (online first).
function UI.MemberOptions(skipMe)
  local me = ns.PlayerName()
  local list = {}
  for _, n in ipairs(ns.rosterList) do
    if not (skipMe and n == me) then list[#list + 1] = n end
  end
  table.sort(list, function(a, b)
    local oa, ob = ns.Online(a) and 1 or 0, ns.Online(b) and 1 or 0
    if oa ~= ob then return oa > ob end
    return a < b
  end)
  local opts = {}
  for _, n in ipairs(list) do opts[#opts + 1] = { (ns.Online(n) and "|cff40ff40•|r " or "  ") .. ns.ColorName(n), n } end
  return opts
end

----------------------------------------------------------------------
-- A box of text to copy (Ctrl+C), for Discord
----------------------------------------------------------------------
local copyBox
function UI.CopyBox(title, text)
  if not copyBox then
    local f = CreateFrame("Frame", "ShieldshardCopyBox", UIParent, "BackdropTemplate")
    UI.Backdrop(f)
    f:SetSize(560, 420)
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
    f.hint = UI.Label(f, "The text is selected: press Ctrl+C to copy, then paste it into Discord.", "GameFontDisableSmall")
    f.hint:SetPoint("BOTTOMLEFT", 22, 22)
    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 22, -44)
    scroll:SetPoint("BOTTOMRIGHT", -40, 44)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetFontObject("ChatFontNormal")
    edit:SetWidth(490)
    edit:SetAutoFocus(false)
    edit:SetScript("OnEscapePressed", function() f:Hide() end)
    scroll:SetScrollChild(edit)
    f.edit = edit
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    tinsert(UISpecialFrames, "ShieldshardCopyBox")
    copyBox = f
  end
  copyBox.title:SetText(title)
  copyBox.edit:SetText(text)
  copyBox:Show()
  copyBox.edit:SetFocus()
  copyBox.edit:HighlightText()
end
