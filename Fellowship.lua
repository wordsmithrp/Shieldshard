-- Shieldshard: the Service Record (Rule, Section IX). Chapter, sponsor, shield-sibling, epithets and
-- pilgrim's marks. The shard fills in what it can see for itself:
--   * the chapter, assigned by an officer (or a Castellan, into or out of their own chapter)
--   * pilgrim's marks, by praying at a shrine that is active and lit
--   * sorties survived with a shield-sibling
--   * a sponsored Pilgrim rising in rank
local ADDON, ns = ...

local Fellow = {}
ns.Fellowship = Fellow

local R = ns.Rules

----------------------------------------------------------------------
-- Chapters
----------------------------------------------------------------------
function Fellow.ChapterFor(bind)
  if type(bind) ~= "string" or bind == "" then return nil end
  local b = bind:lower()
  for _, c in ipairs(R.CHAPTERS) do
    for _, w in ipairs(c.binds) do
      if b:find(w, 1, true) then return c.key end
    end
  end
  return nil
end

function Fellow.ChapterName(key)
  for _, c in ipairs(R.CHAPTERS) do if c.key == key then return c.name end end
  return R.NO_CHAPTER
end

-- A member's chapter key, or nil when unchaptered. Chapters are assigned, not chosen.
function Fellow.ChapterOf(name)
  local d = ns.Data.Get("chapters", ns.NameKey(name))
  if d and d.chapter and d.chapter ~= "none" then return d.chapter end
  return nil
end

-- May I assign this member to this chapter ("none" to release them)? true, or false and why not.
function Fellow.MayAssign(name, chapter)
  if ns.IAmOfficer() then return true end
  local me = ns.PlayerName()
  local cur = Fellow.ChapterOf(name)
  if chapter ~= "none" then
    if not ns.Data.HoldsOffice(me, "preceptor:" .. chapter) then return false, "Officers assign chapters; a Castellan only to their own." end
    if cur then return false, ns.Short(name) .. " already belongs to the " .. Fellow.ChapterName(cur) .. ". An officer must move them." end
    return true
  end
  if cur and ns.Data.HoldsOffice(me, "preceptor:" .. cur) then return true end
  return false, "Only an officer, or the Castellan of their chapter, can release a member."
end

-- Can I assign anyone at all? (officers, and any Castellan)
function Fellow.CanAssignAny()
  return ns.IAmOfficer() or #Fellow.Heads(ns.PlayerName()) > 0
end

function Fellow.Assign(name, chapter)
  chapter = chapter or "none"
  local ok, why = Fellow.MayAssign(name, chapter)
  if not ok then return false, why end
  if (Fellow.ChapterOf(name) or "none") == chapter then return true end
  local me = ns.PlayerName()
  local put = ns.Data.Put("chapters", ns.NameKey(name), { who = name, chapter = chapter, by = me, at = ns.Now() })
  if not put then return false, "The shard would not write it." end
  if chapter == "none" then
    ns.Data.Chronicle("chapter", ns.Name(name) .. " was released from their chapter by " .. ns.Name(me) .. ".")
  else
    ns.Data.Chronicle("chapter", ns.Name(name) .. " was assigned to the " .. Fellow.ChapterName(chapter) .. " by " .. ns.Name(me) .. ".")
  end
  return true
end

function Fellow.Members(chapter)
  local out = {}
  for _, n in ipairs(ns.rosterList) do
    if Fellow.ChapterOf(n) == chapter then out[#out + 1] = n end
  end
  return out
end

-- Each chapter's Castellan is an office the High Clerist appoints ("preceptor:<chapter>").
function Fellow.PreceptorOf(chapter)
  return ns.Data.OfficeHolder("preceptor:" .. tostring(chapter))
end

function Fellow.SetPreceptor(chapter, name)
  if not ns.IsHighClerist(ns.PlayerName()) then return false, "The High Clerist appoints the Castellans." end
  local ok = ns.Data.SetOffice("preceptor:" .. chapter, name)
  if ok and name then ns.Data.Chronicle("office", ns.Name(name) .. " is made Castellan of the " .. Fellow.ChapterName(chapter) .. ".") end
  return ok
end

-- Chapters this member heads.
function Fellow.Heads(name)
  local out = {}
  for _, c in ipairs(R.CHAPTERS) do
    if ns.Data.HoldsOffice(name, "preceptor:" .. c.key) then out[#out + 1] = c.key end
  end
  return out
end

function Fellow.Profile(name)
  return ns.Data.Get("profiles", ns.NameKey(name))
end

-- Write my profile when it changes.
function Fellow.UpdateProfile()
  if not ns.Data.Ready() then return end
  local me = ns.PlayerName()
  local bind = GetBindLocation and GetBindLocation() or nil
  if ns.IsSecret(bind) then bind = nil end
  -- the profile carries the assigned chapter, so shards older than 0.19.0 show it too
  local chapter = Fellow.ChapterOf(me)
  local old = Fellow.Profile(me)
  if ns.RankStep(me) == 0 then return end -- the roster isn't here yet
  local row = ns.Keeping.NoteRank({ who = me, bind = bind, chapter = chapter, at = ns.Now() }, old)
  if old and old.bind == bind and old.chapter == chapter and old.rank == row.rank then return end
  ns.Data.Put("profiles", ns.NameKey(me), row)
  if old and old.chapter ~= chapter then
    ns.Print(chapter and ("You are assigned to the " .. Fellow.ChapterName(chapter) .. ".") or "You are released from your chapter.")
  end
end

----------------------------------------------------------------------
-- Sponsors and shield-siblings
----------------------------------------------------------------------
function Fellow.SponsorOf(name)
  local d = ns.Data.Get("bonds", "sponsor#" .. ns.NameKey(name))
  return d and d.by
end

function Fellow.Sponsored(name)
  local out = {}
  for _, d in ns.Data.Each("bonds") do
    if d.kind == "sponsor" and ns.SameName(d.by, name) then out[#out + 1] = d.who end
  end
  table.sort(out)
  return out
end

-- May an officer choose this member as a sponsor? true, or false and what they lack.
function Fellow.CanSponsor(name)
  if ns.RankStep(name) < R.RANK_STEP.sworn then return false, "not yet Sworn" end
  if ns.Vows.IsPenitent(name) then return false, "under penance" end
  if ns.Grace.BelowRank(name) then return false, "wavering" end
  local have = ns.Grace.Compute(name).total
  if have < R.SPONSOR_GRACE then return false, have .. " of " .. R.SPONSOR_GRACE .. " Grace" end
  return true
end

-- I sponsor a Pilgrim (Grace gated), or an officer assigns a sponsor.
function Fellow.Sponsor(pilgrim, sponsor)
  local me = ns.PlayerName()
  sponsor = sponsor and ns.Name(sponsor) or me
  if not ns.SameName(sponsor, me) and not ns.IAmOfficer() then return false, "Only officers assign sponsors." end
  if ns.SameName(sponsor, pilgrim) then return false, "No one sponsors themselves." end
  if Fellow.SponsorOf(pilgrim) and not ns.IAmOfficer() then return false, ns.Name(pilgrim) .. " already has a sponsor." end
  if ns.Vows.IsPenitent(sponsor) then return false, ns.Name(sponsor) .. " is under penance." end
  if ns.Grace.BelowRank(sponsor) then return false, ns.Name(sponsor) .. "'s light wavers." end
  if ns.Grace.Compute(sponsor).total < R.SPONSOR_GRACE then return false, ns.Name(sponsor) .. " lacks the Grace to sponsor." end
  local ok = ns.Data.Put("bonds", "sponsor#" .. ns.NameKey(pilgrim), { kind = "sponsor", who = ns.Name(pilgrim), by = sponsor, at = ns.Now() })
  if ok then ns.Data.Chronicle("sponsor", sponsor .. " stands sponsor for " .. ns.Name(pilgrim) .. ".") end
  return ok
end

-- A shield-sibling bond holds only when both have named each other.
function Fellow.NamedSibling(name)
  local d = ns.Data.Get("bonds", "sib#" .. ns.NameKey(name))
  return d and d.with
end

function Fellow.SiblingOf(name)
  local other = Fellow.NamedSibling(name)
  if other and ns.SameName(Fellow.NamedSibling(other), name) then return ns.Name(other) end
  return nil
end

function Fellow.NameSibling(other)
  local me = ns.PlayerName()
  if other and ns.SameName(other, me) then return false, "Choose someone else." end
  if not other then return ns.Data.Delete("bonds", "sib#" .. ns.NameKey(me)) end
  local ok = ns.Data.Put("bonds", "sib#" .. ns.NameKey(me), { kind = "sibling", who = me, with = ns.Name(other), at = ns.Now() })
  if ok and ns.SameName(Fellow.NamedSibling(other), me) then
    ns.Announce("You and " .. ns.Name(other) .. " are shield-siblings.", 1, 0.9, 0.6, "holy")
    ns.Data.Chronicle("sibling", me .. " and " .. ns.Name(other) .. " swore themselves shield-siblings.")
  elseif ok then
    ns.Print("You named " .. ns.Name(other) .. " your shield-sibling. The bond holds once they name you too.")
  end
  return ok
end

-- Someone named me: tell me.
ns.On("ROW_ARRIVED", function(coll, key)
  if coll ~= "bonds" then return end
  local d = ns.Data.Get("bonds", key)
  local me = ns.PlayerName()
  if not d or ns.Now() - (d.at or 0) > 600 then return end
  if d.kind == "sibling" and ns.SameName(d.with, me) then
    if ns.SameName(Fellow.NamedSibling(me), d.who) then
      ns.Announce("You and " .. ns.Name(d.who) .. " are shield-siblings.", 1, 0.9, 0.6, "holy")
    else
      ns.Print(ns.Name(d.who) .. " named you their shield-sibling. Name them in return (My Shard, Bonds) to seal it.")
    end
  elseif d.kind == "sponsor" and ns.SameName(d.who, me) then
    ns.Print(ns.Name(d.by) .. " stands sponsor for you. You will not walk alone.")
  end
end)

----------------------------------------------------------------------
-- Epithets: awarded by officers, or held by whoever leads in a deed
----------------------------------------------------------------------
function Fellow.AwardEpithet(name, text)
  if not ns.IAmOfficer() then return false, "Officers award epithets." end
  text = ns.Clean(text, 40)
  if text == "" then return false, "Write the epithet." end
  local ok = ns.Data.Put("epithets", ns.NewId(), { who = ns.Name(name), text = text, by = ns.PlayerName(), at = ns.Now() })
  if ok then ns.Data.Chronicle("epithet", ns.Name(name) .. " is named " .. text .. ".") end
  return ok
end

function Fellow.StripEpithet(key)
  if not ns.IAmOfficer() then return false end
  return ns.Data.Delete("epithets", key)
end

-- { { text, key (awarded ones only), auto } }: awarded, held and earned (Honor.lua)
function Fellow.EpithetsOf(name)
  local out = {}
  for _, e in ipairs(ns.Honor.Of(name)) do out[#out + 1] = { text = e.text, key = e.id, auto = e.kind ~= "awarded" } end
  return out
end

function Fellow.Styled(name)
  local worn = ns.Honor.Worn(name)
  return ns.Name(name) .. (worn and (", " .. worn) or "")
end

----------------------------------------------------------------------
-- Knight and squire: the knight names them, and earns a little for fighting beside them.
----------------------------------------------------------------------
function Fellow.SquireOf(knight)
  local d = ns.Data.Get("bonds", "squire#" .. ns.NameKey(knight))
  return d and d.squire
end
function Fellow.KnightOf(name)
  for _, d in ns.Data.Each("bonds") do if d.kind == "squire" and ns.SameName(d.squire, name) then return d.by end end
end
function Fellow.TakeSquire(name)
  local me = ns.PlayerName()
  if not name then return ns.Data.Delete("bonds", "squire#" .. ns.NameKey(me)) end
  local ok, why = ns.Grace.Unlocked(me, "squire")
  if not ok then return false, why end
  if ns.SameName(name, me) then return false, "Choose someone else." end
  local step = ns.RankStep(name)
  if step == 0 or step > R.RANK_STEP.companion then return false, "A squire is a Pilgrim or a Companion." end
  if Fellow.KnightOf(name) then return false, ns.Name(name) .. " already serves " .. ns.Name(Fellow.KnightOf(name)) .. "." end
  ok = ns.Data.Put("bonds", "squire#" .. ns.NameKey(me), { kind = "squire", by = me, squire = ns.Name(name), at = ns.Now() })
  if ok then ns.Data.Chronicle("squire", ns.Name(name) .. " is taken as squire by " .. me .. ".") end
  return ok
end
ns.On("HONORABLE_KILL", function(foe)
  local sq = ns.War.Fought(foe) and Fellow.SquireOf(ns.PlayerName())
  if not sq then return end
  for _, w in ipairs(ns.Witness.Nearby()) do if ns.SameName(w.name, sq) then return ns.Grace.Earn("squired", ns.NameKey(sq), sq) end end
end)

----------------------------------------------------------------------
-- Pilgrim's marks
----------------------------------------------------------------------
function Fellow.MarksOf(name)
  local out = {}
  for _, d in ns.Data.Each("marks") do
    if ns.SameName(d.who, name) then out[d.shrine] = d.at end
  end
  return out
end

function Fellow.MarkCount(name)
  local n = 0
  for _ in pairs(Fellow.MarksOf(name)) do n = n + 1 end
  return n
end
function Fellow.HasAllMarks(name) return Fellow.MarkCount(name) >= R.MARKS_NEEDED end

-- "2 of 6", or "7" once the pilgrimage is complete
function Fellow.MarkTally(name)
  local n = Fellow.MarkCount(name)
  return n <= R.MARKS_NEEDED and (n .. " of " .. R.MARKS_NEEDED) or tostring(n)
end

-- I have prayed at this shrine. `lit`: known to be lit (a second at a Cleansing may finish a moment before
-- the leader's light reaches them).
function Fellow.EarnMark(key, lit)
  if not key or not ns.Data.Ready() then return false end
  local me, def, st = ns.PlayerName(), R.SHRINE[key], ns.Shrines.State(key)
  if not def or not st.active or Fellow.MarksOf(me)[key] then return false end
  if not (lit or st.lit) then
    ns.Print("The lamp at " .. def.name .. " is dark. Pray here while it's lit, and you earn a pilgrim's mark.")
    return false
  end
  if not ns.Data.Put("marks", ns.NameKey(me) .. "#" .. key, { who = me, shrine = key, at = ns.Now() }) then return false end
  ns.Grace.Earn("marked", key, def.name)
  ns.Announce("A pilgrim's mark: " .. def.name .. " (" .. Fellow.MarkTally(me) .. ").", 1, 0.9, 0.6, "chime")
  if Fellow.MarkCount(me) == R.MARKS_NEEDED then
    ns.Data.Chronicle("pilgrimage", me .. " completed the pilgrimage of the shrines.")
  end
  return true
end

-- The Oath, the Lighting or the Cleansing, spoken to the end at a shrine, is a prayer there. Call and
-- response isn't: a rite can be written two lines long.
ns.On("PRAYED", function(_, kind, shrine)
  if kind == "chorus" then return end
  Fellow.EarnMark(shrine or ns.Shrines.Here())
end)

----------------------------------------------------------------------
-- Sorties with a shield-sibling, and sponsored Pilgrims rising
----------------------------------------------------------------------
local fight = nil -- { kills = n }

ns.RegisterEvent("PLAYER_REGEN_DISABLED", function() fight = { kills = 0 } end)
ns.On("HONORABLE_KILL", function() if fight then fight.kills = fight.kills + 1 end end)
ns.On("UNNAMED_KILL", function() if fight then fight.kills = fight.kills + 1 end end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
  local f = fight
  fight = nil
  if not f or f.kills == 0 or not ns.Data.Ready() then return end
  if UnitIsDeadOrGhost("player") then return end
  local sib = Fellow.SiblingOf(ns.PlayerName())
  if not sib then return end
  for _, w in ipairs(ns.Witness.Nearby()) do
    if ns.SameName(w.name, sib) then
      ns.Grace.Earn("sortied", ns.NameKey(sib), sib)
      ns.Print("You and " .. sib .. " came through the fight together.")
      return
    end
  end
end)

function Fellow.CheckSponsees()
  if not ns.Data.Ready() or not ns.char then return end
  ns.char.sponsee = ns.char.sponsee or {}
  local me = ns.PlayerName()
  for _, who in ipairs(Fellow.Sponsored(me)) do
    local step = ns.RankStep(who)
    local k = ns.NameKey(who)
    local was = ns.char.sponsee[k]
    if step > 0 then
      if was and step > was and step >= R.RANK_STEP.companion then
        ns.Grace.Earn("sponsorrise", k .. "#" .. step, who)
        ns.Print(who .. ", whom you sponsor, has risen to " .. R.RankName(ns.RankKey(who)) .. ".")
      end
      ns.char.sponsee[k] = step
    end
  end
end

ns.On("ROSTER", function()
  ns.Try("Fellow.CheckSponsees", Fellow.CheckSponsees)
  ns.Try("Fellow.UpdateProfile", Fellow.UpdateProfile)
end)
ns.On("DATA_READY", function()
  ns.Try("Fellow.UpdateProfile", Fellow.UpdateProfile)
  if C_Timer then
    C_Timer.NewTicker(300, function() ns.Try("Fellow.UpdateProfile", Fellow.UpdateProfile) end)
  end
end)
ns.On("DATA_CHANGED", function(what)
  if what == "chapters" and C_Timer then C_Timer.After(1, function() ns.Try("Fellow.UpdateProfile", Fellow.UpdateProfile) end) end
end)
ns.RegisterEvent("HEARTHSTONE_BOUND", function() if C_Timer then C_Timer.After(1, Fellow.UpdateProfile) end end)
