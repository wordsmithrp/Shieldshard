-- Shieldshard: arms drawn, and the page where a member chooses them. The art is ours (the Arms folder), drawn in layers:
-- white parts are tinted here. Everything is placed on a canvas 590 wide, as the drawings were.
local ADDON, ns = ...
local UI, R, Arms = ns.UI, ns.Rules, ns.Arms

local GREY, GOLD, GREEN, PALE = "|cff8a8a8a", "|cffe8d27a", "|cff8fd16b", "|cffd8d0b8"
local TOP = 190 -- room above the shield for a plume
local STARS = { { 50, 86 }, { 206, 86 }, { 50, 114 }, { 206, 114 }, { 56, 142 }, { 200, 142 } }
local ROUND = {}
for i, deg in ipairs({ 250, 200, 300, 150, 350, 100 }) do ROUND[i] = { 128 + 109.5 * math.cos(math.rad(deg)), 128 + 109.5 * math.sin(math.rad(deg)) } end
local MARKS = { { { 78, 128, 178 } }, { { 61, 104 }, { 152, 195 } }, { { 65 }, { 128 }, { 191 } } }

UI.ARMS_W, UI.ARMS_H = 590, 516

-- A frame that draws arms at this scale. view:Set(Arms.Of(name))
function UI.ArmsView(parent, s)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(590 * s, 516 * s)
  local tex, used = {}, 0
  local grey
  local function put(file, layer, sub, x, y, w, h, rgb, flip, u0, u1)
    used = used + 1
    local t = tex[used]
    if not t then t = f:CreateTexture(nil, "ARTWORK"); tex[used] = t end
    t:SetDrawLayer(layer, sub)
    t:SetTexture(Arms.PATH .. file .. ".tga")
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", f, "TOPLEFT", x * s, -(y + TOP) * s)
    t:SetSize(w * s, h * s)
    if flip then t:SetTexCoord(1, 0, 0, 1) else t:SetTexCoord(u0 or 0, u1 or 1, 0, 1) end
    if rgb then t:SetVertexColor(rgb[1], rgb[2], rgb[3]) else t:SetVertexColor(1, 1, 1) end
    t:SetDesaturated(grey)
    t:Show()
  end
  local motto = f:CreateFontString(nil, "OVERLAY")
  motto:SetPoint("CENTER", f, "TOPLEFT", 295 * s, -(284 + TOP) * s)
  UI.Title(motto, 14) -- a font first: text without one is an error
  motto:SetTextColor(0.16, 0.11, 0.06)

  function f:Set(a)
    used, grey = 0, a.veiled and true or false
    local T, color = Arms.TINT, Arms.COLOR[a.color].rgb
    local two = a.left ~= nil
    -- the robe, behind everything
    if a.robe then
      if a.high then put("robe_high", "BACKGROUND", -8, 55, -150, 480, 480)
      else
        put("robe_officer_lining", "BACKGROUND", -8, 55, -150, 480, 480)
        put("robe_officer_cloth", "BACKGROUND", -7, 55, -150, 480, 480, color)
        put("robe_officer_trim", "BACKGROUND", -6, 55, -150, 480, 480)
      end
    end
    if a.motto then put("ribbon", "BACKGROUND", -2, 15, 258, 560, 70) elseif two then put("mound", "BACKGROUND", -2, 15, 250, 560, 70) end
    -- the shield
    local X, Y = 167, a.high and 6 or 8
    if a.high then
      put("roundel", "BORDER", -8, X, Y, 256, 256)
      if a.laurel then put("laurel", "BORDER", -6, X, Y, 256, 256, a.laurel == "bright" and T.bright or T.star) end
      put("sym_" .. a.sym, "BORDER", -5, X + 128 - 34.1, Y + 128 - 34.1, 68.2, 68.2, T.sun)
      for i = 1, a.stars do put("star", "BORDER", -4, X + ROUND[i][1] - 12.8, Y + ROUND[i][2] - 12.8, 25.6, 25.6, T.star) end
      put("roundel_outline", "BORDER", 0, X, Y, 256, 256)
    else
      local n = #a.band
      put("field", "BORDER", -8, X, Y, 256, 256, color)
      if a.division then put("div_" .. a.division, "BORDER", -7, X, Y, 256, 256, a.color == "black" and T.pale or T.dark) end
      local cy, k = n > 0 and 150 or 128, n > 0 and 0.5 or 0.56
      if a.laurel then
        cy, k = n > 0 and 151 or 128, n > 0 and 0.4 or 0.44
        local w = n > 0 and 238 or 256
        put("laurel", "BORDER", -6, X + 128 - w / 2, Y + cy - w / 2, w, w, T[a.laurel])
      end
      put("sym_" .. a.sym, "BORDER", -5, X + 128 - 110 * k, Y + cy - 110 * k, 220 * k, 220 * k, T.gold)
      for i = 1, a.stars do put("star", "BORDER", -4, X + STARS[i][1] - 13.4, Y + STARS[i][2] + (n > 0 and 8 or 0) - 13.4, 26.9, 26.9, T.white) end
      for i, b in ipairs(a.band) do
        local x0, w = 28 + (i - 1) * 200 / n, 200 / n
        put("chief", "BORDER", -3, X + x0, Y, w, 256, b.rgb, nil, x0 / 256, (x0 + w) / 256)
        for _, mx in ipairs(MARKS[n][i]) do put("mark_" .. b.mark, "BORDER", -2, X + mx - 17.2, Y + 43.5 - 17.2, 34.4, 34.4, b.tint and color or nil) end
      end
      put("shade", "BORDER", -1, X, Y, 256, 256)
      put("outline", "BORDER", 0, X, Y, 256, 256)
      put("border", "BORDER", 1, X, Y, 256, 256, T[a.border])
    end
    -- the supporters: drawn facing right, turned about for the right-hand side
    if two then
      local dx = a.high and 14 or 29
      put("sup_" .. a.left, "ARTWORK", 0, dx - 41.84, 14, 261.2, 261.2)
      put("sup_" .. a.right, "ARTWORK", 0, 590 - dx - 219.4, 14, 261.2, 261.2, nil, true)
    end
    if a.helm then
      local y = (a.high and 23 or 26) - 217.3
      if a.helm == "plume" then
        put("helm_plume_white", "ARTWORK", 2, 181, y, 228, 228)
        put("helm_plume_tint", "ARTWORK", 3, 181, y, 228, 228, color)
      end
      put("helm_" .. a.helm, "ARTWORK", 4, 181, y, 228, 228)
    end
    for i = used + 1, #tex do tex[i]:Hide() end
    motto:SetText("")
    if a.motto then
      local size = 27 * s
      if not motto:SetFont(UI.TITLE_FONT, size, "") then motto:SetFontObject("GameFontNormalSmall") end
      motto:SetText(a.motto)
      local w = motto:GetStringWidth() or 0
      if w > 420 * s then motto:SetFont(UI.TITLE_FONT, size * 420 * s / w, "") end
    end
  end
  return f
end

----------------------------------------------------------------------
-- Choosing arms (Service Record, Arms)
----------------------------------------------------------------------
local try -- choices not yet made

local function tip(b, title, lines)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, UI.GOLD[1], UI.GOLD[2], UI.GOLD[3])
    for _, l in ipairs(lines()) do GameTooltip:AddLine(l, 0.9, 0.88, 0.82, true) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function square(p, size, file, rgb, onClick)
  local b = CreateFrame("Button", nil, p, "BackdropTemplate")
  b:SetSize(size, size)
  UI.Backdrop(b, true)
  if file then
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 3, -3)
    b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    b.icon:SetTexture(Arms.PATH .. file .. ".tga")
    if rgb then b.icon:SetVertexColor(rgb[1], rgb[2], rgb[3]) end
  end
  b:SetScript("OnClick", onClick)
  function b:Mark(on, dim)
    if self.SetBackdropBorderColor then
      if on then self:SetBackdropBorderColor(1, 0.95, 0.7, 1) else self:SetBackdropBorderColor(0.35, 0.36, 0.42, 1) end
      if not self.solid then self:SetBackdropColor(on and 0.3 or 0.1, on and 0.27 or 0.12, on and 0.15 or 0.17, 1) end
    end
    if self.icon then self.icon:SetAlpha(dim and 0.35 or 1) end
  end
  return b
end

local function means(k) local m = Arms.MEANS[k]; return m:sub(1, 1):upper() .. m:sub(2) .. "." end

local function lockLines(sym)
  local me = ns.PlayerName()
  local s = Arms.SYMBOL[sym]
  local ok, why = Arms.MayBear(me, sym)
  local out = {}
  if ok then out[1] = s.vow and "Yours for as long as you hold the vow." or "Won, and yours for life."
  elseif why == "won" then out[1] = "Won, but the vow has lapsed. Take the Vow of " .. R.VOW[s.vow].name .. " again, for any length, and it is yours."
  else
    out[1] = s.how .. "."
    out[2] = sym == "wolf" and Arms.ProgressText("wolf") or nil
    if sym == "dragon" then out[2] = table.concat(Arms.DRAGONS, ", ") end
  end
  return out
end

function UI.BuildArms(p)
  p.view = UI.ArmsView(p, 0.6)
  p.view:SetPoint("TOPLEFT", -4, 6)
  p.say = UI.Label(p, "", "GameFontHighlightSmall", 344)
  p.say:SetPoint("TOPLEFT", 4, -312)
  p.bear = UI.Button(p, "Bear these arms", 150, 26, function()
    try.motto = p.motto:GetText()
    local ok, why = Arms.Bear(try)
    if ok then ns.Announce("You take these arms. Bear them well.", 1, 0.88, 0.5, "chime"); try = nil else ns.Print(why) end
    UI.Refresh()
  end)
  p.bear:SetPoint("BOTTOMLEFT", 0, 2)
  p.undo = UI.Button(p, "As they were", 110, 26, function() try = nil; UI.Refresh() end)
  p.undo:SetPoint("LEFT", p.bear, "RIGHT", 8, 0)
  p.how = UI.Button(p, "How arms are won", 140, 26, function() UI.ReadText("How arms are won", UI.ArmsWords()) end)
  p.how:SetPoint("LEFT", p.undo, "RIGHT", 8, 0)
  local X = 372
  local function label(text, y) local l = UI.Label(p, text, "GameFontNormalSmall", 480); l:SetPoint("TOPLEFT", X, y); return l end
  p.colorLabel = label("Color", 0)
  p.colors, p.symbols, p.supporters = {}, {}, {}
  for i, c in ipairs(Arms.COLORS) do
    local b = square(p, 30, nil, nil, function() try.color = c[1]; UI.Refresh() end)
    b.solid = true
    if b.SetBackdropColor then local k = Arms.COLOR[c[1]].rgb; b:SetBackdropColor(k[1], k[2], k[3], 1) end
    b:SetPoint("TOPLEFT", X + (i - 1) * 34, -14)
    tip(b, c[2], function() return { means(c[1]) } end)
    p.colors[c[1]] = b
  end
  p.symbolLabel = label("", -52)
  local function sym(i, s, y)
    local b = square(p, 37, "sym_" .. s[1], Arms.TINT.gold, function()
      if not Arms.MayBear(ns.PlayerName(), s[1]) then ns.Print(s[2] .. ": " .. lockLines(s[1])[1]); return end
      try.sym = s[1]; UI.Refresh()
    end)
    b:SetPoint("TOPLEFT", X + ((i - 1) % 12) * 40, y - math.floor((i - 1) / 12) * 40)
    tip(b, s[2], function() local l = Arms.SYMBOL[s[1]].locked and lockLines(s[1]) or {}; table.insert(l, 1, means(s[1])); return l end)
    p.symbols[s[1]] = b
  end
  for i, s in ipairs(Arms.FREE) do sym(i, s, -66) end
  label("Won by deed, or by a vow kept " .. R.VOW_SYMBOL_DAYS .. " days", -230)
  for i, s in ipairs(Arms.LOCKED) do sym(i, s, -244) end
  label("Supporters: one stands on both sides; with more won, choose two", -288)
  for i, s in ipairs(Arms.SUPPORTERS) do
    local b = square(p, 62, "sup_" .. s.key, nil, function()
      if not Arms.HasSupporter(ns.PlayerName(), s.key) then ns.Print(s.name .. ": " .. s.how .. "." .. (s.need and (" " .. Arms.ProgressText(s.key) .. ".") or "")); return end
      if try.l == s.key then try.l, try.r = try.r, nil elseif try.r == s.key then try.r = nil
      elseif not try.l then try.l = s.key elseif not try.r then try.r = s.key else try.l, try.r = try.r, s.key end
      UI.Refresh()
    end)
    b:SetPoint("TOPLEFT", X + (i - 1) * 80, -302)
    b.count = UI.Label(p, "", "GameFontDisableSmall", 78)
    b.count:SetJustifyH("CENTER")
    b.count:SetPoint("TOP", b, "BOTTOM", 0, -1)
    tip(b, s.name, function()
      if Arms.HasSupporter(ns.PlayerName(), s.key) then return { "Yours, for life." } end
      return { s.how .. ".", s.need and Arms.ProgressText(s.key) or nil }
    end)
    p.supporters[s.key] = b
  end
  label("Motto, up to " .. R.MOTTO_MAX .. " letters. The Herald approves it before the Order sees it", -386)
  p.motto = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
  p.motto:SetSize(330, 22)
  p.motto:SetPoint("TOPLEFT", X + 6, -400)
  p.motto:SetAutoFocus(false)
  p.motto:SetMaxLetters(R.MOTTO_MAX)
  p.motto:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  p.motto:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  p.motto:SetScript("OnTextChanged", function(self, typed)
    if typed and try then try.motto = ns.Clean(self:GetText() or ""); p.view:Set(Arms.Of(ns.PlayerName(), try)) end
  end)
end

function UI.RefreshArms(p)
  local me = ns.PlayerName()
  if not try or not ns.SameName(try.who, me) or try.practice ~= ns.practice then
    local d = Arms.Choice(me)
    try = { who = me, practice = ns.practice, color = d.color, sym = Arms.MayBear(me, d.sym) and d.sym or d.free, free = d.free, motto = d.motto,
      l = d.l and Arms.HasSupporter(me, d.l) and d.l or nil, r = d.r and Arms.HasSupporter(me, d.r) and d.r or nil }
    if not try.l then try.l, try.r = try.r, nil end
    p.motto:SetText(d.motto or "")
  end
  local a = Arms.Of(me, try)
  p.view:Set(a)
  for k, b in pairs(p.colors) do b:Mark(try.color == k); b:SetShown(not a.high) end
  p.colorLabel:SetText(a.high and "Color: white and gold, for peace and generosity. The High Clerist's alone" or "Color: " .. Arms.COLOR[try.color].name .. PALE .. "  " .. Arms.MEANS[try.color] .. "|r")
  p.symbolLabel:SetText("Symbol: " .. Arms.SYMBOL[try.sym].name .. PALE .. "  " .. Arms.MEANS[try.sym] .. "|r")
  for k, b in pairs(p.symbols) do b:Mark(try.sym == k, not Arms.MayBear(me, k)) end
  for _, s in ipairs(Arms.SUPPORTERS) do
    local b, has = p.supporters[s.key], Arms.HasSupporter(me, s.key)
    b:Mark(try.l == s.key or try.r == s.key, not has)
    b.count:SetText(has and (GREEN .. "won|r") or s.need and (math.min(s.need, Arms.Progress(s.key)) .. " of " .. s.need) or "a gift")
  end
  local d, chosen = Arms.Choice(me)
  local lines = {}
  if not chosen then lines[1] = "You bear a plain shield until you choose." end
  local _, why = Arms.MayBear(me, d.sym)
  if chosen and why == "won" then lines[#lines + 1] = "|cffd09050Your " .. Arms.SYMBOL[d.sym].name:lower() .. " waits until you take the Vow of " .. R.VOW[Arms.SYMBOL[d.sym].vow].name .. " again.|r" end
  if a.veiled then lines[#lines + 1] = "|cffd09050Your arms stand gray until you are absolved.|r" end
  local m = Arms.MottoState(me)
  if m == "waiting" then lines[#lines + 1] = PALE .. "Your motto waits on the Herald. Until then only you see it here.|r"
  elseif m == "refused" then lines[#lines + 1] = "|cffd09050The Herald asks you for another motto.|r" end
  for _, s in ipairs(Arms.SUPPORTERS) do
    lines[#lines + 1] = GOLD .. s.name:gsub("^The %l", function(x) return x:sub(5):upper() end) .. "|r  " .. (Arms.HasSupporter(me, s.key) and GREEN .. "won, for life|r" or PALE .. s.how .. "|r")
  end
  p.say:SetText(table.concat(lines, "\n"))
end

function UI.ArmsWords()
  local l = { "You choose the color, the symbol, the motto and any supporters you have won. The rest is earned, and changes as you do.", "",
    GOLD .. "Division, helm and robe|r  by rank.", GOLD .. "Stars|r  one for each pilgrim's mark, six at most. Only the Oath, said at a shrine while its lamp burns, earns one.",
    GOLD .. "Border|r  silver at " .. R.BORDER_SILVER .. " vows kept, gold at " .. R.BORDER_GOLD .. ".", GOLD .. "Laurel|r  silver for a title held or an epithet awarded, gold for a laurel, which is for life.",
    GOLD .. "Band|r  one for each office held, and a flame for a great deed, given by the High Clerist.", GOLD .. "Motto|r  yours to write and the Herald's to approve. Once approved it is written in the Book.", "", GOLD .. "Supporters|r, kept for life" }
  for _, s in ipairs(Arms.SUPPORTERS) do l[#l + 1] = "  " .. s.name .. ": " .. s.how .. "." end
  l[#l + 1] = ""; l[#l + 1] = GOLD .. "Symbols that are won|r"
  for _, s in ipairs(Arms.LOCKED) do l[#l + 1] = "  " .. s[2] .. ": " .. Arms.SYMBOL[s[1]].how .. "." end
  l[#l + 1] = "  A vow's symbol is borne while you hold that vow. If it lapses, take it again for any length and the symbol returns."
  return table.concat(l, "\n")
end

-- The High Clerist gives the raven, the winged guardian, or the flame.
function UI.GiveArmsDialog(name)
  local opts = {}
  for _, k in ipairs({ "raven", "winged", "deed" }) do
    opts[#opts + 1] = { Arms.GIFTS[k] .. (Arms.Won(name, k) and (GREEN .. "  (given)|r") or k == "raven" and (GREY .. "  for carrying our story forward|r") or ""), k }
  end
  UI.Form({ title = "An honor for " .. ns.Short(name), width = 460, options = opts, input = "",
    text = "It stands by their arms for life. Say why: the reason is written in the Book of the Road.",
    buttons = { { "Give it", function(k, why)
      if not k then return true end
      local ok, err = Arms.Give(name, k, why)
      if not ok then ns.Print(err); return true end
      ns.Print("Given. The Order will know of it."); UI.Refresh()
    end }, { "Take it back", function(k)
      if not k or not Arms.Won(name, k) then return true end
      Arms.TakeBack(name, k); UI.Refresh()
    end }, { "Cancel" } } })
end
