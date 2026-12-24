-- Shieldshard: the Crafts tab. Search every recipe in the Order, or walk from profession to member to recipe.
local ADDON, ns = ...
local UI, C = ns.UI, ns.Crafts

local GREY, GOLD, GREEN = "|cff8a8a8a", "|cffe8d27a", "|cff8fd16b"
local MOST = 200 -- rows shown at once
local state = { text = "", prof = nil, who = nil, online = false }

local function dot(who) return ns.Online(who) and "|cff40ff40•|r " or "  " end
local function skill(r) return r.skill .. (r.max > 0 and ("/" .. r.max) or "") end

-- Ask one of those who can make it.
function UI.AskForWork(x)
  local opts, first, me = {}, nil, ns.NameKey(ns.PlayerName())
  for _, m in ipairs(x.makers) do
    if ns.NameKey(m.who) == me then opts[#opts + 1] = { "  " .. GREY .. "You can make this yourself|r", false }
    else
      opts[#opts + 1] = { dot(m.who) .. ns.ColorName(m.who) .. "  " .. GREY .. m.prof .. " " .. skill(m) .. "|r", m.who }
      if not first and ns.Online(m.who) then first = m.who end
    end
  end
  UI.Form({ title = x.recipe.name, width = 440, options = opts, default = first, input = "",
    text = "Who shall make it? Add a note if you like: how many, your materials, where you are. It goes to them alone; nothing is said in chat.",
    buttons = { { "Ask", function(who, note)
      if not who then ns.Print("Choose who to ask."); return true end
      local ok, why = C.Ask(who, x.recipe.name, note)
      ns.Print(ok and ("Your request is on its way to " .. ns.Name(who) .. ".") or why)
      return not ok
    end }, { "Cancel" } } })
end

local function tooltip(row)
  local x = row.data
  if type(x) ~= "table" or not x.recipe or not GameTooltip then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if not (x.recipe.id and GameTooltip.SetSpellByID and pcall(GameTooltip.SetSpellByID, GameTooltip, x.recipe.id)) then
    GameTooltip:AddLine(x.recipe.name)
  end
  for i, m in ipairs(x.makers) do
    if i > 12 then GameTooltip:AddLine("and " .. (#x.makers - 12) .. " more", 0.6, 0.6, 0.6); break end
    GameTooltip:AddLine(dot(m.who) .. ns.ColorName(m.who) .. " " .. GREY .. skill(m) .. "|r")
  end
  GameTooltip:Show()
end

local function buildCrafts(p)
  p.label = UI.Label(p, "Search", "GameFontNormal")
  p.label:SetPoint("TOPLEFT", 2, -5)
  p.box = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
  p.box:SetSize(220, 22)
  p.box:SetPoint("TOPLEFT", 58, 0)
  p.box:SetAutoFocus(false)
  p.box:SetMaxLetters(60)
  p.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  p.box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  local typed = 0
  p.box:SetScript("OnTextChanged", function(self)
    local t = ns.Trim(self:GetText() or "")
    if t == state.text then return end
    state.text = t
    typed = typed + 1
    local mine = typed
    C_Timer.After(0.2, function() if mine == typed then UI.Refresh() end end) -- once the typing pauses
  end)
  p.online = UI.Check(p, "Online only", function() return state.online end, function(v) state.online = v; UI.Refresh() end)
  p.online:SetPoint("LEFT", p.box, "RIGHT", 10, 0)
  p.back = UI.Button(p, "Back", 70, 22, function()
    if state.who then state.who = nil else state.prof = nil end
    state.text = ""
    p.box:SetText("")
    UI.Refresh()
  end)
  p.back:SetPoint("TOPRIGHT", 0, 0)
  p.info = UI.Label(p, "", "GameFontHighlightSmall", 550)
  p.info:SetPoint("TOPLEFT", 2, -30)
  local function list(columns, onClick)
    local l = UI.List(p, columns, onClick)
    l:SetPoint("TOPLEFT", 0, -48)
    l:SetPoint("BOTTOMRIGHT", 0, 22)
    return l
  end
  p.profs = list({ { "Profession", 140 }, { "Members", 80 }, { "Online", 70 }, { "Most skilled", 230 } },
    function(prof) state.prof = prof; UI.Refresh() end)
  p.members = list({ { "Name", 210 }, { "Skill", 90 }, { "Recipes", 200 } }, function(who) state.who = who; UI.Refresh() end)
  p.recipes = list({ { "Recipe", 215 }, { "Who can make it", 195 }, { "Profession", 105 } }, UI.AskForWork)
  p.note = UI.Label(p, "Open each of your profession windows once, so the Order can see what you make.", "GameFontDisableSmall")
  p.note:SetPoint("BOTTOMLEFT", 2, 4)
end

local function only(p, l) for _, x in ipairs({ p.profs, p.members, p.recipes }) do x:SetShown(x == l) end end

local function refreshCrafts(p)
  p.back:SetShown(state.prof ~= nil or state.who ~= nil)
  local rows = {}
  if state.text ~= "" or state.who then
    only(p, p.recipes)
    local found, n = C.Search(state.text, { prof = state.prof, who = state.who, online = state.online }, MOST)
    for _, x in ipairs(found) do
      local m = x.makers[1]
      rows[#rows + 1] = { data = x, cells = { x.recipe.name,
        dot(m.who) .. ns.ColorName(m.who) .. (#x.makers > 1 and (" " .. GREY .. "and " .. (#x.makers - 1) .. " more|r") or ""), x.recipe.prof } }
    end
    local where = state.who and (ns.ColorName(state.who) .. ", " .. state.prof) or state.prof
    p.info:SetText((where and (GOLD .. where .. "|r: ") or "") .. n .. (n == 1 and " recipe" or " recipes") ..
      (n > MOST and (", the first " .. MOST .. " shown") or "") .. ". Click one to ask for it.")
    p.recipes:SetRows(rows, state.text ~= "" and "No one in the Order is known to make that." or
      state.online and "They are offline, or no recipes are recorded." or "No recipes recorded. They must open this profession's window once.")
    for _, r in ipairs(p.recipes.rows) do
      if not r.tip then
        r.tip = true
        r:SetScript("OnEnter", tooltip)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
      end
    end
  elseif state.prof then
    only(p, p.members)
    for _, r in ipairs(C.Members(state.prof)) do
      if not state.online or ns.Online(r.who) then
        rows[#rows + 1] = { data = r.who, cells = { dot(r.who) .. ns.ColorName(r.who), skill(r), r.n > 0 and r.n or GREY .. "none recorded|r" } }
      end
    end
    p.info:SetText(GOLD .. state.prof .. "|r. Click a member to see what they make, or search to look only here.")
    p.members:SetRows(rows, "No one here now.")
  else
    only(p, p.profs)
    for _, x in ipairs(C.Professions()) do
      local on, best = 0, nil
      for _, r in ipairs(x.rows) do
        if ns.Online(r.who) then on = on + 1 end
        if (not state.online or ns.Online(r.who)) and (not best or r.skill > best.skill) then best = r end
      end
      if best then
        rows[#rows + 1] = { data = x.prof, cells = { x.prof, #x.rows, on > 0 and (GREEN .. on .. "|r") or GREY .. "0|r",
          ns.ColorName(best.who) .. " " .. GREY .. skill(best) .. "|r" } }
      end
    end
    p.info:SetText("Search for a recipe, or click a profession.")
    p.profs:SetRows(rows, "No crafts recorded yet. They appear as members with this shard log in.")
  end
end

-- /shard craft [recipe]
function UI.OpenCrafts(text)
  state.prof, state.who, state.text = nil, nil, ns.Trim(text or "")
  UI.Toggle(true)
  UI.SelectTab("crafts")
  local p = UI.Page("crafts")
  if p then p.box:SetText(state.text) end
end

table.insert(UI.ExtraTabs, { key = "crafts", name = "Crafts", build = buildCrafts, refresh = refreshCrafts, after = "order" })
