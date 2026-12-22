-- Shieldshard: the Herald. Musters, Vigil Nights, feasts, news and the moot (brought over from Truesilver
-- Holdfast). A call is a synced row, so a member who logs in after it was made still sees it and is
-- still asked to answer. Officers credit those who came, which records their Grace.
local ADDON, ns = ...

local Herald = {}
ns.Herald = Herald

local R = ns.Rules

-- Who may make a call of this kind.
-- `chapter` (optional) limits the call to one chapter: that chapter's Preceptor may make it too.
function Herald.MayCall(name, kind, chapter)
  local def = R.CALL[kind or ""]
  if not def then return false end
  if def.who == "moot" then
    return ns.IsHighClerist(name) or ns.RankKey(name) == "seneschal"
  end
  if ns.IsOfficer(name) or ns.Data.HoldsOffice(name, "marshal") or ns.Data.HoldsOffice(name, "herald") then return true end
  return chapter ~= nil and ns.Data.HoldsOffice(name, "preceptor:" .. chapter)
end

-- Who may credit attendance at a call: officers, and a chapter's own Preceptor for that chapter's calls.
function Herald.MayCredit(name, d)
  if ns.IsOfficer(name) then return true end
  return type(d) == "table" and d.chapter ~= nil and ns.Data.HoldsOffice(name, "preceptor:" .. d.chapter)
end

-- Is this call meant for me? (a chapter call reaches only that chapter, and whoever made it)
function Herald.ForMe(d)
  if not d.chapter then return true end
  local me = ns.PlayerName()
  return ns.SameName(d.by, me) or ns.Fellowship.ChapterOf(me) == d.chapter
end

function Herald.Calls(days)
  local list, t = {}, ns.Now()
  for key, d in ns.Data.Each("calls") do
    if t - (d.at or 0) < (days or 14) * 86400 then list[#list + 1] = { key = key, d = d } end
  end
  table.sort(list, function(a, b) return (a.d.at or 0) > (b.d.at or 0) end)
  return list
end

-- { yes = { names }, no = { names }, mine = "Y" | "N" | nil }
function Herald.Answers(callKey)
  local out = { yes = {}, no = {} }
  local me = ns.PlayerName()
  for _, d in ns.Data.Each("answers") do
    if d.call == callKey then
      table.insert(d.ans == "Y" and out.yes or out.no, ns.Name(d.who))
      if ns.SameName(d.who, me) then out.mine = d.ans end
    end
  end
  table.sort(out.yes); table.sort(out.no)
  return out
end

----------------------------------------------------------------------
-- Alerts
----------------------------------------------------------------------
local function showAlert(d)
  local def = R.CALL[d.kind]
  if not def then return end
  local title = d.chapter and (def.title .. " (" .. ns.Fellowship.ChapterName(d.chapter):upper() .. ")") or def.title
  local line = title .. ": " .. (d.text or "")
  if RaidNotice_AddMessage and RaidWarningFrame then
    pcall(RaidNotice_AddMessage, RaidWarningFrame, line, { r = def.r, g = def.g, b = def.b })
  end
  ns.Print(string.format("|cff%02x%02x%02x%s|r %s |cff808080(%s)|r", math.floor(def.r * 255), math.floor(def.g * 255),
    math.floor(def.b * 255), title, d.text or "", ns.Short(d.by)))
  ns.Sound(def.sound)
  if def.twice and C_Timer then C_Timer.After(2.5, function() ns.Sound(def.sound) end) end
  if FlashClientIcon then pcall(FlashClientIcon) end
end
Herald._ShowAlert = showAlert

function Herald.Answer(callKey, yes)
  local d = ns.Data.Get("calls", callKey)
  if not d then return false end
  local me = ns.PlayerName()
  return ns.Data.Put("answers", callKey .. "#" .. ns.NameKey(me), { call = callKey, who = me, ans = yes and "Y" or "N", at = ns.Now() })
end

local asked = {}
local function ask(callKey, d)
  local def = R.CALL[d.kind]
  if not def or not def.asks or asked[callKey] then return end
  if Herald.Answers(callKey).mine then return end
  asked[callKey] = true
  if ns.UI and ns.UI.AskCall then ns.UI.AskCall(callKey, d, def) end
end

local lastCall = 0
function Herald.Call(kind, text, chapter)
  local me = ns.PlayerName()
  local def = R.CALL[kind]
  if not def then return false, "No such call." end
  if kind == "moot" then chapter = nil end
  if not Herald.MayCall(me, kind, chapter) then
    return false, def.who == "moot" and "Only the High Clerist or the Seneschal calls the moot." or
      "Only officers, the Marshal, the Herald and a chapter's own Castellan make calls."
  end
  text = ns.Clean(text, 180)
  if text == "" then return false, "Say where and when." end
  if GetTime() - lastCall < 10 then return false, "Wait a few seconds between calls." end
  lastCall = GetTime()
  local key = ns.NewId()
  local d = { kind = kind, text = text, by = me, at = ns.Now(), chapter = chapter }
  local ok = ns.Data.Put("calls", key, d)
  if ok then
    showAlert(d)
    ns.Data.Chronicle("call", def.name .. (chapter and (" of the " .. ns.Fellowship.ChapterName(chapter)) or "") .. " called by " .. me .. ": " .. text)
  end
  return ok
end

-- Officers credit those who came. `names` is a set { [name] = true }.
function Herald.Credit(callKey, names)
  local d = ns.Data.Get("calls", callKey)
  if not d then return false end
  if not Herald.MayCredit(ns.PlayerName(), d) then return false, "Officers, and a chapter's Castellan for its own calls, credit attendance." end
  local def = R.CALL[d.kind]
  if not def or not def.grace then return false, "This call carries no Grace." end
  if d.credited then return false, "Attendance for this call was already credited." end
  local n, present = 0, {}
  for name, on in pairs(names) do
    if on and ns.Grace.RecordForCall(name, def.grace, def.name .. ", " .. ns.FormatDate(d.at), callKey) then
      n = n + 1
      present[#present + 1] = ns.Name(name)
    end
  end
  table.sort(present)
  local c = {}
  for k, v in pairs(d) do c[k] = v end
  c.credited, c.creditedBy, c.attended, c.present = true, ns.PlayerName(), n, present
  ns.Data.Put("calls", callKey, c)
  return true, n
end

-- A call reaches me: sound it, and ask.
ns.On("ROW_ARRIVED", function(coll, key)
  if coll ~= "calls" then return end
  local d = ns.Data.Get("calls", key)
  if not d or d.credited or ns.Now() - (d.at or 0) > 300 or not Herald.ForMe(d) then return end
  showAlert(d)
  ask(key, d)
end)

-- At login, ask about calls still open that I haven't answered.
ns.On("DATA_READY", function()
  if not C_Timer then return end
  C_Timer.After(45, function()
    for _, c in ipairs(Herald.Calls(1)) do
      if ns.Now() - (c.d.at or 0) < R.CALL_POPUP_MINUTES * 60 and not c.d.credited and Herald.ForMe(c.d) then
        ask(c.key, c.d)
        break
      end
    end
  end)
end)

----------------------------------------------------------------------
-- The Book of the Road for Discord: the week as Markdown, ready to paste.
----------------------------------------------------------------------
function Herald.DiscordText(days)
  days = days or 7
  local t = ns.Now()
  local out = { "**The Book of the Road**, " .. ns.FormatDate(t - days * 86400) .. " to " .. ns.FormatDate(t), "" }
  local rel = ns.War.Relic()
  if rel.state == "borne" then out[#out + 1] = "**The Grail** is carried by " .. ns.Name(rel.bearer) .. "."
  elseif rel.state == "lost" then out[#out + 1] = "**The Grail is lost.** " .. tostring(rel.takenBy) .. " holds it." end
  local an = {}
  for _, d in ns.Data.Each("anathema") do an[#an + 1] = "- " .. (d.name or ("<" .. tostring(d.guild) .. ">")) .. (d.reason and d.reason ~= "" and (": " .. d.reason) or "") end
  if #an > 0 then out[#out + 1] = ""; out[#out + 1] = "**Anathema**"; for _, l in ipairs(an) do out[#out + 1] = l end end
  local road = {}
  for _, z in ipairs((ns.Tally.Road())) do road[#road + 1] = "- " .. z.zone .. ": " .. z.kills .. " slain, " .. z.falls .. " fallen" end
  if #road > 0 then out[#out + 1] = ""; out[#out + 1] = "**The Road This Week**"; for _, l in ipairs(road) do out[#out + 1] = l end end
  local lit = {}
  for _, st in ipairs(ns.Shrines.All()) do
    if st.active then lit[#lit + 1] = "- " .. st.def.name .. ": " .. (st.desecrated and "desecrated" or (st.lit and ("lit by " .. ns.Name(st.litBy)) or "dark")) end
  end
  if #lit > 0 then out[#out + 1] = ""; out[#out + 1] = "**The Shrines**"; for _, l in ipairs(lit) do out[#out + 1] = l end end
  local titles = {}
  for _, h in ipairs(R.HONORS) do
    local x = ns.Honor.Holders()[h.key]
    if x then titles[#titles + 1] = "- " .. h.text .. ": " .. x.name .. " (" .. x.n .. ")" end
  end
  if #titles > 0 then out[#out + 1] = ""; out[#out + 1] = "**The Roll of Honor**"; for _, l in ipairs(titles) do out[#out + 1] = l end end
  local entries = {}
  for _, e in ipairs(ns.Data.BookEntries()) do
    if t - (e.at or 0) < days * 86400 then entries[#entries + 1] = e end
  end
  table.sort(entries, function(a, b) return (a.at or 0) < (b.at or 0) end)
  if #entries > 0 then
    out[#out + 1] = ""
    out[#out + 1] = "**The Chronicle**"
    for _, e in ipairs(entries) do out[#out + 1] = "- *" .. date("%a %b %d", e.at) .. ":* " .. (e.text or "") end
  end
  return table.concat(out, "\n")
end
