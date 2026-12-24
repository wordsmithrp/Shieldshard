-- Shieldshard: the High Clerist's calls (Rule, Section IX). An officer presides over a roll call, a vote
-- or the Oath. Members answer by targeting the officer presiding: the greatest fragment calls, and the
-- shards close enough to feel it answer.
--   * Roll call: "Present."
--   * Vote: the Sworn choose an option; the tally is written in the Book when the vote closes.
--   * The Oath: Companions swear it line by line; the Sworn renew it. The presider confirms, which records
--     the rite with everyone present as witnesses.
local ADDON, ns = ...

local Preside = {}
ns.Preside = Preside

local R = ns.Rules

function Preside.Open()
  local list, t = {}, ns.Now()
  for key, d in ns.Data.Each("sessions") do
    if d.open and t - (d.at or 0) < R.SESSION_HOURS * 3600 then list[#list + 1] = { key = key, d = d } end
  end
  table.sort(list, function(a, b) return (a.d.at or 0) > (b.d.at or 0) end)
  return list
end

function Preside.Recent(days)
  local list, t = {}, ns.Now()
  for key, d in ns.Data.Each("sessions") do
    if t - (d.at or 0) < (days or 14) * 86400 then list[#list + 1] = { key = key, d = d } end
  end
  table.sort(list, function(a, b) return (a.d.at or 0) > (b.d.at or 0) end)
  return list
end

function Preside.IsOpen(d)
  return d and d.open and ns.Now() - (d.at or 0) < R.SESSION_HOURS * 3600
end

-- { [who] = choice }
function Preside.Responses(key)
  local out = {}
  for _, d in ns.Data.Each("responses") do
    if d.session == key then out[ns.Name(d.who)] = d.choice end
  end
  return out
end

function Preside.CanVote(name)
  return ns.RankStep(name) >= R.RANK_STEP[R.VOTE_RANK]
end

-- Vote tally among those entitled to vote: { counts = { [i] = n }, total, winner (index or nil on a tie) }
function Preside.Tally(key)
  local d = ns.Data.Get("sessions", key)
  local counts, total = {}, 0
  for who, choice in pairs(Preside.Responses(key)) do
    if type(choice) == "number" and Preside.CanVote(who) then
      counts[choice] = (counts[choice] or 0) + 1
      total = total + 1
    end
  end
  local best, winner, tie = 0, nil, false
  for i = 1, #((d and d.options) or {}) do
    local n = counts[i] or 0
    if n > best then best, winner, tie = n, i, false elseif n == best and n > 0 then tie = true end
  end
  return { counts = counts, total = total, winner = (not tie) and winner or nil }
end

----------------------------------------------------------------------
-- Presiding
----------------------------------------------------------------------
function Preside.Start(kind, text, options)
  if not ns.IAmOfficer() then return false, "Only officers preside." end
  if not R.SESSION[kind] then return false, "No such call." end
  for _, s in ipairs(Preside.Open()) do
    if ns.SameName(s.d.by, ns.PlayerName()) then return false, "Close your open " .. R.SESSION[s.d.kind].name:lower() .. " first." end
  end
  text = ns.Clean(text or "", 180)
  if kind == "vote" then
    if text == "" then return false, "Ask the question." end
    if not options or #options < 2 then options = { "Aye", "Nay" } end
  end
  local key = ns.NewId()
  local ok = ns.Data.Put("sessions", key, { kind = kind, text = text, options = options, open = true, by = ns.PlayerName(), at = ns.Now() })
  if ok then
    ns.Announce("You preside: " .. R.SESSION[kind].name .. ". Members answer by targeting you.", 0.95, 0.85, 0.5, "bell")
  end
  return ok, key
end

local function update(key, changes)
  local d = ns.Data.Get("sessions", key)
  if not d then return false end
  local c = {}
  for k, v in pairs(d) do c[k] = v end
  for k, v in pairs(changes) do c[k] = v end
  return ns.Data.Put("sessions", key, c)
end

-- Close a session and write its outcome in the Book. For the Oath, `confirm` is the set of names whose
-- oath the presider accepts.
function Preside.Close(key, confirm)
  local d = ns.Data.Get("sessions", key)
  if not d or not ns.IAmOfficer() then return false end
  local resp = Preside.Responses(key)
  local present = {}
  for who in pairs(resp) do present[#present + 1] = who end
  table.sort(present)
  local result
  if d.kind == "rollcall" then
    result = #present .. " present"
    -- a roll call at a moot credits the moot to everyone present
    if ns.Herald then
      for _, c in ipairs(ns.Herald.Calls(1)) do
        if c.d.kind == "moot" and not c.d.credited and not c.d.cleared and ns.Now() - (c.d.at or 0) < 6 * 3600 then
          local set = { [ns.PlayerName()] = true }
          for _, p in ipairs(present) do set[p] = true end
          local ok, n = ns.Herald.Credit(c.key, set)
          if ok then result = result .. ", moot credited to " .. n end
          break
        end
      end
    end
    ns.Data.Chronicle("rollcall", "Roll call" .. (d.text ~= "" and (" (" .. d.text .. ")") or "") .. ": " .. #present ..
      " answered" .. (#present > 0 and (": " .. table.concat(present, ", ")) or "") .. ".")
  elseif d.kind == "vote" then
    local t = Preside.Tally(key)
    local parts = {}
    for i, o in ipairs(d.options or {}) do parts[#parts + 1] = o .. " " .. (t.counts[i] or 0) end
    result = table.concat(parts, ", ") .. (t.winner and (". Carried: " .. d.options[t.winner]) or ". No option carried")
    ns.Data.Chronicle("vote", "The Order voted: " .. d.text .. " " .. result .. ".")
  elseif d.kind == "oath" then
    local sworn, renewed = {}, {}
    for who, choice in pairs(resp) do
      if (not confirm or confirm[who]) then
        if choice == "sworn" then sworn[#sworn + 1] = who elseif choice == "renewed" then renewed[#renewed + 1] = who end
      end
    end
    table.sort(sworn); table.sort(renewed)
    for _, who in ipairs(sworn) do
      ns.Data.SetRite(who, "oath", true)
      local wit = {}
      for _, p in ipairs(present) do if p ~= who then wit[#wit + 1] = p end end
      wit[#wit + 1] = ns.PlayerName()
      ns.Data.Chronicle("oath", who .. " swore the Oath before " .. ns.PlayerName() .. ". Witnesses: " .. table.concat(wit, ", ") .. ".")
    end
    if #renewed > 0 then ns.Data.Chronicle("oath", "The Oath was renewed by " .. table.concat(renewed, ", ") .. ".") end
    result = #sworn .. " sworn, " .. #renewed .. " renewed"
  end
  update(key, { open = false, closedAt = ns.Now(), result = result })
  return true, result
end

----------------------------------------------------------------------
-- Answering
----------------------------------------------------------------------
function Preside.Respond(key, choice)
  local d = ns.Data.Get("sessions", key)
  if not Preside.IsOpen(d) then return false, "That call is closed." end
  local me = ns.PlayerName()
  if d.kind == "vote" and not Preside.CanVote(me) then return false, "Only the Sworn vote. You may still speak at moot." end
  return ns.Data.Put("responses", key .. "#" .. ns.NameKey(me), { session = key, who = me, choice = choice, at = ns.Now() })
end

-- When last did this member swear or renew the Oath? (for the Service Record)
function Preside.LastOath(name)
  local best
  for _, d in ns.Data.Each("responses") do
    if ns.SameName(d.who, name) and (d.choice == "sworn" or d.choice == "renewed") and (not best or d.at > best) then best = d.at end
  end
  return best
end

-- Targeting the officer presiding brings up their call.
local shown = {}
-- Let the answer dialog come back at once (after speaking the Oath aloud).
function Preside.ClearShown(key) shown[key] = nil end
local function onTarget()
  if not ns.Data.Ready() or not UnitExists("target") or not UnitIsPlayer("target") then return end
  local name = ns.UnitFullName("target")
  if not name or not ns.IsGuildmate(name) then return end
  local me = ns.PlayerName()
  for _, s in ipairs(Preside.Open()) do
    if ns.SameName(s.d.by, name) and not ns.SameName(name, me) then
      if Preside.Responses(s.key)[me] == nil and not (shown[s.key] and ns.Now() - shown[s.key] < 20) then
        shown[s.key] = ns.Now()
        if ns.UI and ns.UI.AnswerSession then ns.UI.AnswerSession(s.key, s.d) end
      end
      return
    end
  end
end
Preside._OnTarget = onTarget
ns.RegisterEvent("PLAYER_TARGET_CHANGED", function() ns.Try("Presiding.onTarget", onTarget) end)

-- The presider sees answers arrive.
ns.On("ROW_ARRIVED", function(coll, key)
  if coll ~= "responses" then return end
  local r = ns.Data.Get("responses", key)
  local s = r and ns.Data.Get("sessions", r.session)
  if s and ns.SameName(s.by, ns.PlayerName()) then
    local what = r.choice == "present" and "is present" or r.choice == "sworn" and "swears the Oath" or
      r.choice == "renewed" and "renews the Oath" or ("votes " .. tostring(s.options and s.options[r.choice] or r.choice))
    ns.Print(ns.Name(r.who) .. " " .. what .. ".")
    ns.Fire("SESSION_CHANGED", r.session)
  end
end)

-- A call that runs past its time closes itself (the presider's shard closes it).
ns.On("DATA_READY", function()
  if not C_Timer then return end
  C_Timer.NewTicker(60, function()
    local me, t = ns.PlayerName(), ns.Now()
    for key, d in ns.Data.Each("sessions") do
      if d.open and ns.SameName(d.by, me) and t - (d.at or 0) >= R.SESSION_HOURS * 3600 then ns.Try("Preside.Close", Preside.Close, key) end
    end
  end)
end)
