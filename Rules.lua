-- Shieldshard: the Rule in numbers. Everything tunable lives here: ranks, vows, penances and the
-- Grace table. Point values, caps and thresholds are placeholders to be tuned (Rule, Section IV).
local ADDON, ns = ...

local R = {}
ns.Rules = R

----------------------------------------------------------------------
-- Ranks (Rule, Section III), lowest first. `match` lists lowercase words found in the in-game rank
-- name, so the shard also works with older rank names (Wayfarer, Huscarl, Banner Knight...).
-- `grace` is the Grace floor to rise INTO that rank; `rites` are the other requirements.
----------------------------------------------------------------------
R.RANKS = {
  { key = "confrater", name = "Confrater", match = { "confrater", "associate", "alt" } },
  { key = "pilgrim", name = "Pilgrim", match = { "pilgrim", "wayfarer", "initiate", "recruit" } },
  { key = "companion", name = "Companion", match = { "companion", "fellow" }, grace = 5, rites = { "firstblood" } },
  { key = "sworn", name = "Sworn", match = { "sworn" }, grace = 15, rites = { "oath" }, needsVow = true },
  { key = "shieldbearer", name = "Reeve", match = { "reeve", "shieldbearer", "shield bearer", "huscarl" }, grace = 40, rites = { "vigil", "catechism" } },
  { key = "knight", name = "Knight-Clerist", match = { "knight-clerist", "knight clerist" }, grace = 80, rites = { "marks", "accolade" } },
  { key = "banneret", name = "Banneret", match = { "banneret", "banner knight", "banner" }, officer = true },
  { key = "preceptor", name = "Preceptor", match = { "preceptor", "warden" }, officer = true },
  { key = "seneschal", name = "Seneschal", match = { "seneschal" }, officer = true },
  { key = "high", name = "High Clerist", match = { "high clerist", "lord preceptor", "grand master" }, officer = true },
}
R.RANK_STEP = {}
for i, r in ipairs(R.RANKS) do R.RANK_STEP[r.key] = i end

-- Checked from the highest rank down, so "Lord Preceptor" is the High Clerist, not a Preceptor,
-- and "Banner Knight" is a Banneret, not a Knight-Clerist.
function R.RankKeyFromName(rankName)
  if type(rankName) ~= "string" then return nil end
  local n = rankName:lower()
  for i = #R.RANKS, 1, -1 do
    for _, m in ipairs(R.RANKS[i].match) do
      if n:find(m, 1, true) then return R.RANKS[i].key end
    end
  end
  if n:find("knight", 1, true) then return "knight" end
  return nil
end

function R.RankName(key)
  local step = R.RANK_STEP[key or ""]
  return step and R.RANKS[step].name or "Unranked"
end

-- Rites of passage an officer records (Rule, Section VIII).
R.RITES = {
  { key = "firstblood", name = "First Blood", desc = "a first honorable victory" },
  { key = "oath", name = "The Oath", desc = "sworn before the High Clerist or a Preceptor and two witnesses" },
  { key = "vigil", name = "Vigil of Arms", desc = "a completed vigil" },
  { key = "catechism", name = "The Catechism", desc = "examination on the Rule, the vows and Saint Mara" },
  { key = "marks", name = "Pilgrim's marks", desc = "prayer at six lit shrines" },
  { key = "accolade", name = "The Accolade", desc = "knighted before the High Clerist" },
}
R.RITE = {}
for _, r in ipairs(R.RITES) do R.RITE[r.key] = r end

-- Offices held beside a rank (Rule, Section III). The High Clerist appoints.
R.OFFICES = {
  { key = "chaplain", name = "Inquisitor" },
  { key = "hospitaller", name = "Confessor" }, -- guides the penitent, receives confessions
  { key = "almoner", name = "Almoner" },
  { key = "herald", name = "Herald" },
  { key = "marshal", name = "Marshal of the Road" },
  { key = "relickeeper", name = "Grail-Keeper" },
}

----------------------------------------------------------------------
-- Vows (Rule, Section V). `watch` says how the shard bears witness:
--   "auto"   the shard sees the breach itself
--   "doubt"  the shard sees something it cannot judge; the case goes to the Inquisitor
--   "honor"  the shard asks, and the member answers on their honor
----------------------------------------------------------------------
R.VOWS = {
  { key = "mercy", name = "Mercy", promise = "Never slay a foe far beneath you in strength (grey level).",
    breach = "Killing a grey-level player who did not strike first.", watch = "doubt" },
  { key = "road", name = "The Road", promise = "Walk or ride; take no flight path.",
    breach = "Taking a flight. The shard closes the flight map for you.", watch = "auto" },
  { key = "tabard", name = "The Tabard", promise = "Never be seen without the Order's tabard.",
    breach = "Going a minute without the tabard on.", watch = "auto" },
  { key = "temperance", name = "Temperance", promise = "Take no drink.",
    breach = "Becoming drunk (tipsy is forgiven).", watch = "auto" },
  { key = "silence", name = "Silence", promise = "Speak no word aloud.",
    breach = "Speaking in /say or /yell. Emotes are allowed.", watch = "auto" },
  { key = "shield", name = "The Shield", promise = "Never flee while a brother or sister fights nearby.",
    breach = "When a brother or sister falls near you, the shard asks whether you stood.", watch = "honor" },
  { key = "poverty", name = "Poverty", promise = "Trade nothing at the auction house.",
    breach = "Using the auction house. The shard closes it for you.", watch = "auto" },
  { key = "humility", name = "Humility", promise = "Walk as Mara's refugees walked; ride no mount.",
    breach = "Mounting.", watch = "auto" },
  { key = "vigilance", name = "Vigilance", promise = "Rest only at an inn or a wayshrine.",
    breach = "Logging out anywhere you are not resting.", watch = "auto" },
}
R.VOW = {}
for _, v in ipairs(R.VOWS) do R.VOW[v.key] = v end
-- The code of war binds everyone; it is never "taken", so it isn't in the list above.
R.VOW.code = { key = "code", name = "the Code (Yielding)", promise = "Spare any foe who yields.",
  breach = "Slaying a foe who knelt or surrendered before you.", watch = "doubt" }
-- Cases the shard brings before the Inquisitor on its own (Conduct.lua). Like the Code, these bind everyone.
R.VOW.camp = { key = "camp", name = "the Code (no ganking for sport)", promise = "The Order does not gank for sport.",
  breach = "Slaying the same Horde player three times or more in fifteen minutes (not in battlegrounds).", watch = "doubt" }
R.VOW.holyground = { key = "holyground", name = "Holy Ground", promise = "Strike no one first on holy ground.",
  breach = "An honorable kill at Light's Hope Chapel when the foe was not seen attacking first.", watch = "doubt" }
R.VOW.abandon = { key = "abandon", name = "the Code (no one falls alone)", promise = "Leave no brother or sister to fall alone.",
  breach = "A grouped brother or sister died near you, you never joined the fight, and no one raised them.", watch = "doubt" }
R.VOW.desert = { key = "desert", name = "the Code (no deserting)", promise = "Never desert your company in battle.",
  breach = "Leaving a group of guildmates in a dungeon or raid mid-fight, or taking the Deserter mark in a battleground.", watch = "doubt" }

R.VOW_DAYS = { 1, 3, 7, 14 }
-- The Order's tabard: the Guild Tabard. Add other item IDs here if the Order adopts one.
R.TABARD_ITEMS = { [5976] = true }

-- Penances the Inquisitor may set (Rule, Section V).
R.PENANCES = {
  { key = "road", name = "The road penance", text = "Escort a Pilgrim safely through Hillsbrad or Arathi." },
  { key = "alms", name = "The alms penance", text = "Give alms to the Almoner for the Order's Pilgrims." },
  { key = "blood", name = "The blood penance", text = "Slay honorable foes of the Horde on the north road." },
  { key = "vigil", name = "The vigil penance", text = "Keep a full vigil at a wayshrine alone." },
  { key = "silent", name = "The silent penance", text = "Take the Vow of Silence for a set time." },
}

----------------------------------------------------------------------
-- Grace (Rule, Section IV)
--   pts  Grace for one deed
--   cap  most deeds of this source that count in one week
--   by   who may write it: "self" (the shard of the member who did it), "officer", "peer"
----------------------------------------------------------------------
R.KINDS = {
  { key = "war", name = "In war" },
  { key = "service", name = "In service" },
  { key = "devotion", name = "In devotion" },
  { key = "fellowship", name = "In fellowship" },
  { key = "vows", name = "In keeping vows" },
  { key = "recognition", name = "By recognition" },
  { key = "sin", name = "Sins" },
}

R.SOURCES = {
  -- in war
  debt      = { kind = "war", name = "Settled a Blood Debt", pts = 3, cap = 5, by = "self", always = true }, -- the row also marks the debt settled
  anathema  = { kind = "war", name = "Slew an Anathema", pts = 5, cap = 3, by = "self" },
  defend    = { kind = "war", name = "Defended a lower-level traveller", pts = 2, cap = 3, by = "officer" },
  shrine    = { kind = "war", name = "Held a shrine while outnumbered", pts = 3, cap = 2, by = "officer" },
  worthy    = { kind = "war", name = "Defeated a Worthy Foe", pts = 4, cap = 2, by = "self" },
  relic     = { kind = "war", name = "Recovered the Grail", pts = 5, cap = 1, by = "self" },
  spared    = { kind = "war", name = "Spared a foe who yielded", pts = 2, cap = 3, by = "officer" },
  -- in service
  raise     = { kind = "service", name = "Raised a fallen brother or sister", pts = 1, cap = 5, by = "officer" },
  heal      = { kind = "service", name = "Healed or blessed Alliance travellers", pts = 1, cap = 3, by = "officer" },
  equip     = { kind = "service", name = "Equipped a Pilgrim", pts = 2, cap = 2, by = "officer" },
  lowbie    = { kind = "service", name = "Grouped with lower-level members", pts = 1, cap = 3, by = "officer" },
  writ      = { kind = "service", name = "Completed a writ", pts = 3, cap = 2, by = "officer" },
  -- in devotion
  vigil     = { kind = "devotion", name = "Kept a vigil (recorded by an officer)", pts = 3, cap = 2, by = "officer" },
  vigilkept = { kind = "devotion", name = "Kept a vigil at a wayshrine", pts = 3, cap = 2, by = "self" },
  -- an offering: Grace given up, not a sin (it never darkens a week's standing)
  declared  = { kind = "war", name = "Kept a declaration", pts = 2, cap = 2, by = "self" },
  grailsought = { kind = "war", name = "Sought the Grail where it fell", pts = 2, cap = 2, by = "self" },
  relicborne = { kind = "war", name = "Bore the Grail an hour in the field", pts = 1, cap = 3, by = "self" },
  consecrate = { kind = "offering", name = "Reconsecrated a wayshrine (an offering)", pts = -10, by = "self" }, -- before 0.23.0
  cleansed   = { kind = "offering", name = "Cleansed a wayshrine (half the offering)", pts = -5, by = "self" },
  intention  = { kind = "offering", name = "Set an intention at a shrine", pts = -5, by = "self" },
  surety     = { kind = "offering", name = "Stood surety for a penitent", pts = -5, by = "self" }, -- returned when they are absolved
  hunt       = { kind = "offering", name = "Called a Hunt", pts = -10, by = "self" },
  endowed    = { kind = "offering", name = "Endowed a feast", pts = -10, by = "self" },
  renamed    = { kind = "offering", name = "Had an epithet made their own", pts = -15, by = "self" },
  -- `var`: the row carries its own amount, between 1 and `most`
  pledged    = { kind = "offering", name = "Pledged a bounty on a Blood Debt", pts = 0, by = "self", var = -1, most = 5 }, -- returned if the debt is released or struck
  chest      = { kind = "offering", name = "Gave to the common chest", pts = 0, by = "self", var = -1, most = 100 },
  bounty     = { kind = "war", name = "Collected a bounty", pts = 0, cap = 5, by = "self", var = 1, most = 15 },
  squired    = { kind = "fellowship", name = "Fought beside your squire", pts = 1, cap = 3, by = "self" },
  hours     = { kind = "devotion", name = "Attended the hours of prayer", pts = 1, cap = 5, by = "officer" },
  feast     = { kind = "devotion", name = "Attended a feast or the Mass for the Fallen", pts = 2, cap = 2, by = "officer" },
  mark      = { kind = "devotion", name = "Earned a pilgrim's mark", pts = 2, cap = 3, by = "officer" },
  tithe     = { kind = "devotion", name = "Tithed", pts = 1, cap = 2, by = "officer" },
  -- in fellowship
  muster    = { kind = "fellowship", name = "Answered the muster horn", pts = 2, cap = 2, by = "officer" },
  moot      = { kind = "fellowship", name = "Attended a moot", pts = 1, cap = 2, by = "officer" },
  sortie    = { kind = "fellowship", name = "Survived a sortie with a shield-sibling", pts = 1, cap = 3, by = "officer" },
  sponsor   = { kind = "fellowship", name = "Sponsored Pilgrim promoted", pts = 3, cap = 1, by = "officer" },
  -- by recognition
  raised    = { kind = "service", name = "Raised a fallen brother or sister (seen by the shard)", pts = 1, cap = 5, by = "self" },
  lowbied   = { kind = "service", name = "Rode with lower-level members", pts = 1, cap = 3, by = "self" },
  defended  = { kind = "war", name = "Defended an Alliance traveller outside the Order", pts = 2, cap = 3, by = "self" },
  marked    = { kind = "devotion", name = "Earned a pilgrim's mark", pts = 2, cap = 3, by = "self" },
  sortied   = { kind = "fellowship", name = "Survived a sortie with a shield-sibling", pts = 1, cap = 3, by = "self" },
  sponsorrise = { kind = "fellowship", name = "A Pilgrim you sponsored rose in rank", pts = 3, cap = 1, by = "self" },
  yielded   = { kind = "war", name = "Spared a foe who yielded", pts = 2, cap = 3, by = "self" },
  shrineheld = { kind = "war", name = "Held a wayshrine against the Horde", pts = 2, cap = 2, by = "self" },
  outnumbered = { kind = "war", name = "Won a fight while outnumbered", pts = 2, cap = 2, by = "self" },
  road      = { kind = "war", name = "Kept the road", pts = 1, cap = 5, by = "self" },
  healed    = { kind = "service", name = "Healed or blessed a traveller outside the Order", pts = 1, cap = 2, by = "self" },
  equipped  = { kind = "service", name = "Equipped a Pilgrim", pts = 2, cap = 2, by = "self" },
  tithed    = { kind = "devotion", name = "Tithed to the Almoner", pts = 1, cap = 2, by = "self" },
  prayed    = { kind = "devotion", name = "Kept the hours of prayer", pts = 1, cap = 5, by = "self" },
  commend   = { kind = "recognition", name = "Commended by an officer", pts = 2, cap = 3, by = "officer" },
  favor     = { kind = "recognition", name = "Token of Favor", pts = 1, cap = 3, by = "peer" },
  witness   = { kind = "recognition", name = "Named witness to a Deed or Accolade", pts = 1, cap = 3, by = "officer" },
  -- the High Clerist's own hand: any amount, never capped, shown plainly in the ledger
  grant     = { kind = "recognition", name = "Granted by the High Clerist", pts = 0, by = "high", min = -500, max = 500 },
  -- sins an officer records (negative; never capped)
  struck    = { kind = "sin", name = "Struck a foe who had yielded", pts = -8, by = "officer" },
  truce     = { kind = "sin", name = "Broke a truce or struck first on holy ground", pts = -8, by = "officer" },
  abandoned = { kind = "sin", name = "Abandoned a brother or sister to die", pts = -5, by = "officer" },
  spirit    = { kind = "sin", name = "Took the Spirit Healer when a brother could raise you", pts = -1, by = "officer" },
  -- sins the shard writes itself (Conduct.lua)
  spirited  = { kind = "sin", name = "Took the Spirit Healer when a brother could raise you", pts = -1, by = "self" },
  brokenword = { kind = "sin", name = "Promised to come, and did not", pts = -1, by = "self" },
  -- a month of deeds rolled into one line by the High Clerist's shard (Grace.lua); its points are its own
  ledger     = { kind = "ledger", name = "Monthly ledger", pts = 0, by = "ledger" },
}

-- Order shown in the "Record a deed" menu.
R.SOURCE_ORDER = { "defend", "shrine", "spared", "raise", "heal", "equip", "lowbie", "writ",
  "vigil", "hours", "feast", "mark", "tithe", "muster", "moot", "sortie", "sponsor", "commend", "witness",
  "struck", "truce", "abandoned", "spirit" }

R.FAVOR_PER_WEEK = 1       -- Tokens of Favor each member may give a week
R.BREADTH_KINDS = 3        -- earning Grace in this many kinds in one week...
R.BREADTH_BONUS = 3        -- ...brings this bonus
R.VOW_KEPT = { [1] = 1, [3] = 3, [7] = 6, [14] = 10 } -- Grace for a vow kept to its end, by days
R.VOW_KEPT_CAP = 2         -- vows kept that count in one week
R.VOW_BROKEN = -10         -- held against a member until absolved
-- After absolution the -10 lifts, but a small mark stays for good, so breaking a vow and doing penance
-- never leaves a member ahead of one who never broke it.
R.MARK_CONFESSED = -1      -- confessed before the shard caught it
R.MARK_CAUGHT = -3         -- the shard caught it (or the Inquisitor ruled a doubt broken)
R.HABITUAL_DAYS = 30       -- breaking the same vow again within this many days...
R.HABITUAL_FACTOR = 2      -- ...costs this many times as much
R.LEDGER_AFTER_DAYS = 28   -- weeks that ended this long ago are rolled into monthly ledgers
R.BOOK_DAYS = 183          -- the Book keeps about six months in game; older history lives in Discord
R.AGE_DAYS = { book = 183, calls = 90, answers = 90, lights = 90, falls = 200, regard = 200, tally = 200, signs = 5, hunts = 5,
  intentions = 10, leaves = 400, questions = 90 } -- rows older than this are let go
R.CAMP_KILLS = 3           -- the same foe slain this many times...
R.CAMP_MINUTES = 15        -- ...within this many minutes is brought before the Inquisitor
R.ABANDON_MINUTES = 3      -- a fallen brother left unraised this long
R.HOLY_GROUND = { "light's hope chapel" }
R.RAISE_CLASSES = { PRIEST = true, PALADIN = true, SHAMAN = true }
-- Standing (Rule, Section IV). One good night can't carry anyone up: standing is earned in good weeks,
-- counted over a window of recent weeks (this week included).
R.GOOD_WEEK = 8            -- Grace (after sins) in one week for it to count as a good week
-- The tiers above "In good standing", lowest first. A member holds the highest tier whose needs are all met.
--   weeks/of  good weeks needed among the last `of` weeks
--   total     lifetime Grace
--   kinds     different kinds of Grace (war, service, devotion, fellowship, vows) earned within the window
--   clean     no vow broken or absolved within this many weeks
R.STANDINGS = {
  { key = "faithful", name = "Faithful", weeks = 2, of = 4,
    color = "|cffe0d0a0", r = 0.9, g = 0.85, b = 0.7 },
  { key = "steadfast", name = "Steadfast", weeks = 5, of = 6, total = 50, kinds = 2,
    color = "|cffecd27c", r = 0.95, g = 0.87, b = 0.6 },
  { key = "exemplary", name = "Exemplary", weeks = 7, of = 8, total = 100, kinds = 3, clean = 8,
    color = "|cfff5d36b", r = 1, g = 0.9, b = 0.55 },
}
R.STANDING_KINDS = { war = true, service = true, devotion = true, fellowship = true, vows = true }

-- Attrition (Rule, Section IV): Grace is kept, not banked. A deed counts in full for this many weeks...
-- Kills (Rule, Section V). On Forever every player near a kill gets its honorable kill, so it proves
-- nothing alone. A deed (Blood Debt, Anathema, Worthy Foe, the Relic) is credited for:
--   "fight"  my killing blow, or a foe I was fighting (my target, or targeting me) within FOUGHT_SECONDS
--   "blow"   my killing blow only
R.KILL_CREDIT = "fight"
R.FOUGHT_SECONDS = 20
R.PAIR_SECONDS = 2.5   -- a killing blow and its honorable kill arrive within this of each other

R.FADE_AFTER_WEEKS = 4
-- ...then loses this share of what is left each week. At 10%, Grace earned two months ago is worth
-- about 60%, and Grace from six months ago about 10%. Marks left by broken vows never fade.
R.FADE_RATE = 0.10
-- The High Clerist may set a member's Grace floor: attrition stops there. It never raises Grace the
-- member hasn't earned (in all, after sins), and fresh sins and broken vows still count against them.
R.FLOOR_MAX = 500

R.DEBT_HOURS = 24          -- how long a fallen member has to declare a Blood Debt (once declared it stands until ended)
R.OLD_DEBT_DAYS = 30       -- an open debt this old is an Old Debt

----------------------------------------------------------------------
-- Wayshrines (Rule, Section VII). Officers place each one by standing on the spot in game.
----------------------------------------------------------------------
R.SHRINES = {
  { key = "mother", name = "The Mother Shrine", place = "Mara's statue, Royal Gallery of Stormwind Keep", kind = "mother" },
  { key = "northshire", name = "Northshire Abbey", place = "Elwynn Forest", kind = "road" },
  { key = "cathedral", name = "The Cathedral of Light", place = "Stormwind", kind = "road" },
  { key = "menethil", name = "Menethil Harbor", place = "Wetlands", kind = "road" },
  { key = "thandol", name = "The Thandol Span", place = "Wetlands and Arathi", kind = "road" },
  { key = "refuge", name = "Refuge Pointe", place = "Arathi Highlands", kind = "frontier" },
  { key = "thoradin", name = "Thoradin's Wall", place = "Arathi and Hillsbrad", kind = "frontier" },
  { key = "southshore", name = "Southshore", place = "Hillsbrad Foothills", kind = "frontier" },
  { key = "strahnbrad", name = "Strahnbrad", place = "Alterac Mountains", kind = "frontier" },
  { key = "chillwind", name = "Chillwind Camp", place = "Western Plaguelands", kind = "pilgrimage" },
  { key = "uther", name = "Uther's Tomb", place = "Western Plaguelands", kind = "pilgrimage" },
}
R.SHRINE = {}
for _, sh in ipairs(R.SHRINES) do R.SHRINE[sh.key] = sh end
-- Shrines the High Clerist makes in game live in their "shrines" row (custom = true): the lookup falls
-- through to it, so every R.SHRINE[key] works for them too.
setmetatable(R.SHRINE, { __index = function(_, key)
  local d = ns.Data and ns.Data.Get and ns.Data.Get("shrines", key)
  if d and d.custom and type(d.name) == "string" then
    return { key = key, name = d.name, place = d.place or "", kind = "custom", custom = true }
  end
  -- one that was taken down: old records still speak of it by name
  local rows = ns.Data and ns.Data.Raw and ns.Data.Raw("shrines")
  local gone = rows and rows[key]
  if gone and type(gone.d) == "table" and gone.d.custom and type(gone.d.name) == "string" then
    return { key = key, name = gone.d.name, place = gone.d.place or "", kind = "custom", custom = true, gone = true }
  end
end })

R.SHRINE_RADIUS = 40   -- yards: how close counts as "at the shrine" (a rite breaks past this + 5)
R.LIGHT_DAYS = 7       -- a lit shrine fades over this many days
-- The Oath is the vigil: each line of a rite unlocks this many seconds after the last.
R.RITE_GATE = 10
R.RITE_GATE_BEARER = 5 -- for the Grail's bearer, lighting a shrine
R.RITE_IDLE = 300      -- a rite left this long with nothing spoken is broken
R.AMEN = "May it be so."
R.WARCRY = "For the Knights of the Road!"
-- Lighting a shrine is free to any member not under penance. Cleansing a desecrated one takes two, and is an
-- offering split between them: each gives this much Grace.
R.CLEANSE_GRACE = 5

-- The Rite of Lighting: three verses of the shrine's own (the High Clerist writes them in game; these are
-- the first ones), a turn, the Oath, the lamp, "May it be so", and the cry. Keep every line under 190 letters.
R.VERSES = {
  thandol = {
    "Now the Span was broken in the days of war, and the two shores called to one another across the water.",
    "And one who kept the road stood upon it and said: While I stand here, it is not broken.",
    "Therefore keep the Span, you who pass over; for a bridge is a promise that the far shore is still there.",
  },
  default = {
    "Now the road was dark, and those who walked it had no lamp but the one they carried for each other.",
    "And one knelt by the wayside and set down a light, and said: Let whoever comes after me see this and take heart.",
    "Therefore keep the lamp, you who pass by; for the night is long, and you are not the last upon the road.",
  },
}
R.LIGHT_TURN = "So it is written, and so I have found it. Hear now what I have sworn."
R.LIGHT_EMOTE = "lights the lamp, and shelters the flame with one hand until it holds."
-- The Rite of Cleansing: { who, line }. L leads, S is the second. %s is the slayer's name.
R.CLEANSING = {
  { "L", "Here the enemy struck, and here the light went out. We have come to kindle it again." },
  { "S", "We have come, and we will not be moved." },
  { "L", "Shadow that lies upon this stone, hear the Order of Saint Mara. You were not invited, and you shall not stay." },
  { "S", "Go out from it." },
  { "L", "By the shield that was shattered and shelters us still, by the cup that was poured out and is not empty, depart." },
  { "S", "Go out from it, and do not return." },
  { "L", "A brother of the Order fell on this ground, by the hand of %s. The stone remembers, and so do we.",
    "I fell on this ground, by the hand of %s. I have come back to stand where I fell." }, -- the third is for a leader who is the one who fell
  { "S", "Where one of us falls, two shall stand.", "Then stand, and I will stand with you." },
  { "L", "The ground is clean. Let it hear again what we have sworn." },
  { "S", "Let it hear us both." },
}
-- Rites of call and response the Order starts with: { call, response }. The High Clerist writes more in game.
R.LITURGIES = {
  { key = "battle", name = "Before Battle", lines = {
    { "Who holds the road?", "We hold it!" },
    { "Who stands when the lamps go out?", "We stand!" },
    { "What do we owe the one who falls beside us?", "To stand where they stood!" },
    { "What do we owe the foe who yields?", "Mercy, and the road home!" },
    { "Then who will walk it with me?", "We will walk it!" },
  } },
  { key = "remember", name = "The Remembrance", lines = {
    { "For those who fell upon the road this week.", "We remember them." },
    { "For those who stood over them until they rose.", "We thank them." },
    { "For those whose names we never learned.", "The road knows them." },
    { "Saint Mara, who walked it first, walk it with us now.", "Walk with us." },
  } },
}

-- Declarations (Gadrick's): standing at a consecrated shrine (active, not desecrated), a member swears
-- before the Order that an honorable foe will fall by their hand within R.DECLARE_MINUTES. Kept, it is
-- written in the Book, earns Grace, and stands as a witnessed kill. Broken, no new declaration until the
-- next day.
R.DECLARE_MINUTES = 30

-- The Relic (Rule, Section VI)
R.RELIC_NAME = "the Grail"
R.RELIC_GRACE = 40     -- Grace needed to carry it
-- Bearing it pays a little: each hour carried in the open world (not in an instance, a city or an inn,
-- and not dead) earns R.SOURCES.relicborne, a few times a week at most.
R.RELIC_BEAR_MINUTES = 60
-- a bearer slain by someone the shard didn't see has this long to name them; the Grail goes with the name
R.GRAIL_NAME_MINUTES = 60
-- The bearer relights a shrine in half the time (lighting only, not reconsecrating).
R.RELIC_VIGIL_FACTOR = 0.5
-- While the Horde holds it, the whole Order suffers:
--   * every deed's Grace counts for this share (recovering the Relic itself excepted)
--   * every shrine goes dark, and none can be lit until it's home
--   * no declarations
R.RELIC_LOST_FACTOR = 0.5
-- Bringing it home: slay the one who took it, or seek it where it fell. Seeking takes both, by any
-- members: an honorable kill in the zone where it fell, and a run of that zone's nearest dungeon
-- (inside for R.GRAIL_DUNGEON_MINUTES). Each part earns its doer R.SOURCES.grailsought.
R.GRAIL_DUNGEON_MINUTES = 20
-- Each zone's nearest dungeon (names as the game gives them; a zone may list more than one, as
-- Blackrock Mountain does). Edit freely.
R.GRAIL_DUNGEON = {
  ["Elwynn Forest"] = { "The Stockade" },
  ["Stormwind City"] = { "The Stockade" },
  ["Westfall"] = { "The Deadmines" },
  ["Duskwood"] = { "The Deadmines" },
  ["Stranglethorn Vale"] = { "The Deadmines" },
  ["Redridge Mountains"] = { "Blackrock Depths", "Blackrock Spire" },
  ["Burning Steppes"] = { "Blackrock Depths", "Blackrock Spire" },
  ["Searing Gorge"] = { "Blackrock Depths", "Blackrock Spire" },
  ["Swamp of Sorrows"] = { "The Temple of Atal'Hakkar", "Sunken Temple" },
  ["Blasted Lands"] = { "The Temple of Atal'Hakkar", "Sunken Temple" },
  ["Deadwind Pass"] = { "The Temple of Atal'Hakkar", "Sunken Temple" },
  ["Badlands"] = { "Uldaman" },
  ["Loch Modan"] = { "Uldaman" },
  ["Wetlands"] = { "Uldaman" },
  ["Dun Morogh"] = { "Gnomeregan" },
  ["Ironforge"] = { "Gnomeregan" },
  ["Arathi Highlands"] = { "Shadowfang Keep" },
  ["Hillsbrad Foothills"] = { "Shadowfang Keep" },
  ["Alterac Mountains"] = { "Shadowfang Keep" },
  ["Silverpine Forest"] = { "Shadowfang Keep" },
  ["Tirisfal Glades"] = { "Scarlet Monastery" },
  ["Undercity"] = { "Scarlet Monastery" },
  ["Western Plaguelands"] = { "Scholomance" },
  ["Eastern Plaguelands"] = { "Stratholme" },
  ["The Hinterlands"] = { "Stratholme" },
  ["Durotar"] = { "Ragefire Chasm" },
  ["Orgrimmar"] = { "Ragefire Chasm" },
  ["The Barrens"] = { "Wailing Caverns" },
  ["Mulgore"] = { "Wailing Caverns" },
  ["Thunder Bluff"] = { "Wailing Caverns" },
  ["Dustwallow Marsh"] = { "Razorfen Kraul" },
  ["Thousand Needles"] = { "Razorfen Downs" },
  ["Ashenvale"] = { "Blackfathom Deeps" },
  ["Darkshore"] = { "Blackfathom Deeps" },
  ["Teldrassil"] = { "Blackfathom Deeps" },
  ["Darnassus"] = { "Blackfathom Deeps" },
  ["Stonetalon Mountains"] = { "Blackfathom Deeps" },
  ["Felwood"] = { "Blackfathom Deeps" },
  ["Azshara"] = { "Blackfathom Deeps" },
  ["Winterspring"] = { "Dire Maul" },
  ["Moonglade"] = { "Blackfathom Deeps" },
  ["Desolace"] = { "Maraudon" },
  ["Feralas"] = { "Dire Maul" },
  ["Tanaris"] = { "Zul'Farrak" },
  ["Un'Goro Crater"] = { "Zul'Farrak" },
  ["Silithus"] = { "Zul'Farrak" },
}

----------------------------------------------------------------------
-- Sounds: game FileDataIDs, tried in order until one plays (Forever may not ship every file; the
-- naaru arrived with The Burning Crusade). A SOUNDKIT name at the end is the last resort.
-- `secs` stops long loops after that many seconds. /shard sounds plays each one.
----------------------------------------------------------------------
R.SOUNDS = {
  bell   = { name = "Church bell (musters, moots, Blood Debts)", ids = { 566564, 566558 }, kit = "RAID_WARNING" },
  horn   = { name = "Call to arms (Anathema, the Grail)", ids = { 568213, 569738 }, kit = "RAID_WARNING" },
  chime  = { name = "Holy chime (vows taken and kept, vigils)", ids = { 569408, 569300 }, kit = "READY_CHECK" },
  holy   = { name = "The Light (absolution, shrines lit, the Grail recovered)", ids = { 569245, 568667, 569300 }, kit = "READY_CHECK" },
  dark   = { name = "The shard goes dark (a vow broken)", ids = { 560786 }, kit = "RAID_WARNING", secs = 4 },
  warn   = { name = "Warning (a vow in danger)", ids = { 569679 }, kit = "RAID_WARNING" },
}

----------------------------------------------------------------------
-- Calls (from Holdfast's Herald). `who`: "officer" (officers, the Marshal of the Road and the Herald)
-- or "moot" (the High Clerist and the Seneschal). `asks` puts an answer popup in front of everyone.
-- `grace` is what an officer credits to those who came.
----------------------------------------------------------------------
R.CALLS = {
  { key = "muster", name = "The Muster", title = "THE MUSTER", desc = "call the Order to ride", sound = "bell", twice = true,
    who = "officer", asks = { "I ride", "I cannot come" }, grace = "muster", r = 1, g = 0.45, b = 0.3 },
  { key = "vigilnight", name = "Vigil Night", title = "VIGIL NIGHT", desc = "a standing vigil at a shrine", sound = "chime",
    who = "officer", asks = { "I will keep watch", "I cannot come" }, grace = "vigil", r = 0.95, g = 0.85, b = 0.55 },
  { key = "feast", name = "A Feast or Mass", title = "THE ORDER GATHERS", desc = "a feast, Mass or rite", sound = "holy",
    who = "officer", asks = { "I will come", "I cannot come" }, grace = "feast", r = 1, g = 0.9, b = 0.6 },
  { key = "news", name = "News of the Order", title = "NEWS OF THE ORDER", desc = "word for every member", sound = "bell",
    who = "officer", r = 0.8, g = 0.85, b = 0.95 },
  { key = "moot", name = "The Moot", title = "THE MOOT IS CALLED", desc = "the Order's gathering", sound = "bell", twice = true,
    who = "moot", asks = { "I will attend", "I cannot come" }, grace = "moot", r = 0.95, g = 0.85, b = 0.45 },
}
R.CALL = {}
for _, c in ipairs(R.CALLS) do R.CALL[c.key] = c end
R.CALL_POPUP_MINUTES = 15 -- at login, a call still asks for an answer if it was made this recently

-- Resurrection spells (any rank), for raising a fallen brother or sister
R.RES_SPELLS = { ["Resurrection"] = true, ["Redemption"] = true, ["Rebirth"] = true, ["Ancestral Spirit"] = true }
R.RES_SPELL_IDS = { [2006] = true, [2010] = true, [10880] = true, [10881] = true, [20770] = true,
  [7328] = true, [10322] = true, [10324] = true, [20772] = true, [20773] = true,
  [20484] = true, [20739] = true, [20742] = true, [20747] = true, [20748] = true,
  [2008] = true, [20609] = true, [20610] = true, [20776] = true, [20777] = true }
R.LOWBIE_LEVELS = 5      -- "lower-level" means this many levels below you
R.LOWBIE_MINUTES = 30    -- time riding together for one deed

----------------------------------------------------------------------
-- Chapters (Rule, Section XI): members belong to the chapter where their hearthstone is bound.
-- `binds` are lowercase words found in the hearthstone location.
----------------------------------------------------------------------
R.CHAPTERS = {
  { key = "menethil", name = "Menethil Chapter", region = "Lordaeron",
    binds = { "menethil harbor", "southshore", "hillsbrad", "refuge pointe", "arathi", "aerie peak", "hinterlands",
      "chillwind", "light's hope", "plaguelands", "alterac", "strahnbrad", "tirisfal", "silverpine", "lordaeron" } },
  { key = "anvilmar", name = "Anvilmar Chapter", region = "Khaz Modan",
    binds = { "ironforge", "kharanos", "thunderbrew", "dun morogh", "anvilmar", "coldridge", "thelsamar", "loch modan",
      "wetlands", "dun modr", "thorium point", "searing gorge", "morgan's vigil", "burning steppes", "badlands" } },
  { key = "mother", name = "Mother Chapter", region = "Stormwind",
    binds = { "stormwind", "goldshire", "lion's pride", "elwynn", "northshire", "lakeshire", "redridge", "sentinel hill",
      "westfall", "darkshire", "duskwood", "nethergarde", "blasted lands", "booty bay", "stranglethorn", "rebel camp" } },
  { key = "missionary", name = "Missionary Chapter", region = "Kalimdor",
    binds = { "darnassus", "dolanaar", "teldrassil", "rut'theran", "auberdine", "darkshore", "astranaar", "ashenvale",
      "theramore", "dustwallow", "nijel's point", "desolace", "feathermoon", "feralas", "talrendis", "everlook",
      "winterspring", "gadgetzan", "tanaris", "ratchet", "barrens", "cenarion hold", "silithus", "thalanaar",
      "stonetalon", "azshara", "un'goro", "marshal's refuge", "moonglade", "nighthaven" } },
}
R.NO_CHAPTER = "Unchaptered"

-- Pilgrim's marks (Rule, Section VIII): one for each shrine a member has prayed at while it was active and
-- lit. Any shrines will do, each counted once; this many complete the pilgrimage.
R.MARKS_NEEDED = 6

R.SPONSOR_GRACE = 15     -- Grace needed to sponsor a Pilgrim

-- Epithets held by whoever leads in a deed (at least `min`), recalculated as the record changes.
R.AUTO_EPITHETS = {
  { src = "debt", text = "the Avenger", min = 3, desc = "most Blood Debts settled" },
  { src = "vigilkept", text = "the Watchful", min = 3, desc = "most vigils kept" },
  { src = "defended", text = "Shield of the Road", min = 3, desc = "most travellers defended" },
  { src = "worthy", text = "the Worthy", min = 2, desc = "most Worthy Foes defeated" },
}

-- The Roll of Honor (Honor.lua). Honor only: a title earns nothing.
--   src    the deed counted, or a list of them; "zone:<name>" counts kills there; "fallen" counts deaths to the Horde
--   min    the least that can hold the title
R.HONORS = {
  { key = "avenger", text = "the Avenger", src = "debt", min = 3, desc = "Blood Debts settled" },
  { key = "watchful", text = "the Watchful", src = "vigilkept", min = 3, desc = "vigils kept" },
  { key = "shield", text = "Shield of the Road", src = "defended", min = 3, desc = "travellers defended" },
  { key = "worthy", text = "the Worthy", src = "worthy", min = 2, desc = "Worthy Foes defeated" },
  { key = "merciful", text = "the Merciful", src = "yielded", min = 2, desc = "yielded foes spared" },
  { key = "lamplighter", text = "the Lamplighter", src = "lit", min = 3, desc = "shrines lit" },
  { key = "restorer", text = "the Restorer", src = "restored", min = 2, desc = "shrines cleansed" },
  { key = "raiser", text = "the Raiser", src = "raised", min = 3, desc = "fallen guildmates raised" },
  { key = "openhand", text = "the Open Hand", src = "equipped", min = 2, desc = "Pilgrims equipped" },
  { key = "shepherd", text = "the Shepherd", src = "lowbied", min = 3, desc = "half hours riding with lower-level members" },
  { key = "oathkeeper", text = "Oathkeeper", src = "vowdays", min = 7, desc = "days under a kept vow" },
  { key = "outnumbered", text = "the Outnumbered", src = "outnumbered", min = 3, desc = "fights won against the odds" },
  { key = "truespoken", text = "True-Spoken", src = "declared", min = 2, desc = "declarations kept" },
  { key = "bellanswerer", text = "Bell-Answerer", src = { "muster", "moot", "feast", "vigil" }, min = 3, desc = "calls attended" },
  { key = "samaritan", text = "the Samaritan", src = "healed", min = 5, desc = "travellers healed or blessed" },
  { key = "prayerful", text = "the Prayerful", src = "prayed", min = 3, desc = "hours of prayer kept" },
  { key = "tither", text = "the Tither", src = "tithed", min = 2, desc = "tithes given" },
  { key = "span", text = "Warden of the Span", src = "zone:Wetlands", min = 5, desc = "kills in the Wetlands" },
  { key = "hillsbrad", text = "Hammer of Hillsbrad", src = "zone:Hillsbrad Foothills", min = 5, desc = "kills in Hillsbrad" },
  { key = "inseparable", text = "the Inseparable", src = "sortied", min = 3, desc = "fights survived beside a shield-sibling", pair = true },
  -- wry ones: held only by members who ask to be counted (The Roll of Honor, My titles)
  { key = "buried", text = "the Often-Buried", src = "fallen", min = 3, desc = "deaths to the Horde", wry = true },
  { key = "thirsty", text = "the Thirsty", src = "broke:temperance", min = 1, desc = "broken Vows of Temperance", wry = true },
  { key = "tardy", text = "the Tardy", src = "brokenword", min = 1, desc = "calls answered, then missed", wry = true },
  { key = "overconfident", text = "the Overconfident", src = "undeclared", min = 2, desc = "declarations failed", wry = true },
  { key = "naked", text = "the Naked", src = "broke:tabard", min = 1, desc = "broken Vows of the Tabard", wry = true },
  { key = "flightless", text = "Flightless", src = "broke:road", min = 1, desc = "flights taken under the Vow of the Road", wry = true },
  { key = "spiritfriend", text = "Friend of the Spirit Healer", src = "spirited", min = 2, desc = "Spirit Healer visits with a healer near", wry = true },
}
R.HONOR = {}
for _, h in ipairs(R.HONORS) do R.HONOR[h.key] = h end
-- Earned once, kept for life.
R.LAURELS = {
  { key = "grailfinder", text = "Grail-Finder", desc = "brought the Grail home" },
  { key = "pilgrimtrue", text = "the Pilgrim-True", desc = "earned every pilgrim's mark" },
  { key = "silent", text = "the Silent", desc = "kept a 14-day Vow of Silence" },
  { key = "barefoot", text = "the Barefoot", desc = "kept a 14-day Vow of Humility" },
  { key = "redeemed", text = "the Redeemed", desc = "rose from Penitent to Exemplary" },
  { key = "anathemasend", text = "Anathema's End", desc = "struck down an Anathema" },
  { key = "ninesworn", text = "Nine-Sworn", desc = "kept each of the nine vows" },
  { key = "swift", text = "the Swift Answer", desc = "settled a Blood Debt within ten minutes of the death" },
  { key = "laststanding", text = "the Last Standing", desc = "won a fight after every grouped guildmate fell" },
  { key = "godparent", text = "Godparent", desc = "sponsored three Pilgrims who rose in rank" },
  { key = "firstlight", text = "the First Light", desc = "first to light a new shrine" },
  { key = "twiceslain", text = "the Twice-Slain", desc = "slain twice by the same foe within an hour", wry = true },
}
R.LAUREL = {}
for _, h in ipairs(R.LAURELS) do R.LAUREL[h.key] = h end
R.SEASON_MONTHS = 3        -- "this season" on the Roll of Honor
R.TALLY_WEEKS = 26         -- weekly tallies older than this are rolled into one

-- Titles for the Horde (Honor.lua): given by what they do to the Order.
R.FOE_TITLES = {
  { key = "grail", text = "the Grail-Thief", min = 1, desc = "took the Grail" },
  { key = "bridge", text = "the Bridge Troll", min = 3, top = true, desc = "slew the most members at the Thandol Span" },
  { key = "pilgrims", text = "the Pilgrim-Eater", min = 3, top = true, desc = "slew the most Pilgrims" },
  { key = "knights", text = "Knight's Bane", min = 3, top = true, desc = "slew the most Knights and officers" },
  { key = "shrines", text = "the Shrine-Breaker", min = 2, top = true, desc = "desecrated the most shrines" },
  { key = "unpaid", text = "the Unpaid", min = 2, top = true, desc = "owes the most Blood Debts" },
  { key = "uninvited", text = "the Uninvited", min = 1, desc = "slew a member during a rite or a gathering" },
  { key = "oldenemy", text = "the Old Enemy", min = 3, desc = "traded kills with the Order in three separate months" },
  { key = "met", text = "the Often-Met", min = 5, top = true, desc = "slain by the Order most often" },
  { key = "spared", text = "the Twice-Spared", min = 2, desc = "yielded and was spared twice" },
  { key = "honorable", text = "the Honorable", min = 1, desc = "saluted a member and left them alive" },
}
R.BUTCHER_MIN = 3          -- "the Butcher of <zone>": most members slain there this month
R.SHADOW_MIN = 5           -- "<name>'s Shadow": slew the same member this many times

-- Grace is needed (not spent) for these. Officers have them all.
R.UNLOCKS = {
  { key = "rites", grace = 25, name = "Lead rites of call and response" },
  { key = "signs", grace = 30, name = "Place road signs that last three days" },
  { key = "verse", grace = 50, name = "Write a verse for a shrine (the High Clerist approves it)" },
  { key = "squire", grace = 75, name = "Take a squire" },
  { key = "question", grace = 100, name = "Propose a question for the next Moot" },
}
R.UNLOCK = {}
for _, u in ipairs(R.UNLOCKS) do R.UNLOCK[u.key] = u end
R.INTENTION_DAYS = 7
R.HUNT_HOURS = 24
R.BOUNTY_MAX = 15          -- the most a settled debt pays, whatever was pledged

-- Floors: Grace fades no lower than this share of what a member's rank asks. Below the rank's own number
-- they are wavering: no spending, sponsoring or bearing the Grail until they climb back.
R.FLOOR_SHARE = 0.8
R.PEACE_DAYS = 28          -- no one wavers this soon after a promotion
R.WARN_DAYS = 14           -- "your light is dimming" this long before wavering
R.LEAVE_DAYS = 28          -- the longest pilgrimage leave
R.LEAVE_EVERY = 90         -- days between leaves (an officer may grant another)

R.SIGN_DAYS = 1
R.SIGN_DAYS_LONG = 3
R.SIGN_YARDS = 60
R.SIGNS_EACH = 3

----------------------------------------------------------------------
-- The High Clerist's calls (Rule, Section IX): an officer presides, and members who target them answer.
----------------------------------------------------------------------
R.SESSIONS = {
  { key = "rollcall", name = "Roll call", desc = "who stands present" },
  { key = "vote", name = "Vote", desc = "a question for the Sworn" },
  { key = "oath", name = "The Oath", desc = "Companions swear; the Sworn renew" },
}
R.SESSION = {}
for _, x in ipairs(R.SESSIONS) do R.SESSION[x.key] = x end
R.SESSION_HOURS = 3          -- a session closes itself after this long
R.VOTE_RANK = "sworn"        -- the lowest rank that votes

-- The Oath (Rule, Section II)
R.OATH = {
  "I am of the Order of the Knights of the Road,",
  "a bearer of the shattered shield of Saint Mara Fordragon,",
  "and a companion in her burden.",
  "I will stand between the defenseless and those who would do them harm.",
  "I will give succor to my fellows, and my shield to my people,",
  "I will not strike the one who cannot fight, nor refuse the one who yields.",
  "Where I am set to hold the road, I will hold it,",
  "and give no ground to the enemies of the Light.",
  "Where I fall short of this oath, I will confess it, make my penance,",
  "and take up the road again.",
  "I walk the roads, and tarry not long in any place,",
  "and I will walk on, to the last.",
}

----------------------------------------------------------------------
-- Deeds the shard notices on its own (Deeds.lua)
----------------------------------------------------------------------
R.YIELD_SECONDS = 120     -- a foe who yields and lives this long has been spared
R.ROAD_ZONES = { ["Wetlands"] = true, ["Arathi Highlands"] = true, ["Hillsbrad Foothills"] = true,
  ["Alterac Mountains"] = true, ["Western Plaguelands"] = true }
R.HOURS = { { name = "Vespers", hour = 18 }, { name = "Compline", hour = 21 } } -- server time; each lasts an hour
R.PRAYER_PLACES = { "cathedral of light", "cathedral square", "hall of mysteries", "northshire abbey", "light's hope" }
R.AUTO_CREDIT_MINUTES = 30 -- after a call, the caller's shard credits whoever is with them
R.HELP_SPELLS = { "Heal", "Lesser Heal", "Greater Heal", "Flash Heal", "Renew", "Power Word: Shield", "Power Word: Fortitude",
  "Divine Spirit", "Holy Light", "Flash of Light", "Lay on Hands", "Blessing of", "Healing Touch", "Rejuvenation", "Regrowth",
  "Mark of the Wild", "Thorns", "Healing Wave", "Lesser Healing Wave", "Chain Heal", "Arcane Intellect", "Prayer of Healing" }
