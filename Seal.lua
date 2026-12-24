-- Shieldshard: the Confessor's seal. What a penitent says goes by whisper to the Confessor's shard alone. The
-- record every shard holds says only that a confession was made, and the Book, "A penitent was heard."
-- A member may also confess anything at all, with a subject and no vow behind it (`free`).
--   on the penitent's shard:  char.sealed = { [vow key] = { text, at, heard } }
--   on the Confessor's:       char.heard  = { [vow key] = { who, text, at } }
local ADDON, ns = ...
local R = ns.Rules

local Seal = {}
ns.Seal = Seal

function Seal.Send(key, text)
  ns.char.sealed = ns.char.sealed or {}
  ns.char.sealed[key] = { text = text, at = ns.Now() }
  Seal.Deliver()
end

-- Who hears me: the Confessor, or the High Clerist if there is none (or if I am the Confessor).
local function hears(name, from)
  local c = ns.Data.OfficeHolder("hospitaller")
  if c and not ns.SameName(c, from) then return ns.SameName(c, name) end
  return ns.IsHighClerist(name) and not ns.SameName(name, from)
end
function Seal.Ear()
  local me = ns.PlayerName()
  for _, n in ipairs(ns.rosterList) do if hears(n, me) then return n end end
end

R.CONFESSION_MAX = 1000
function Seal.Confess(subject, text)
  subject = ns.Clean(subject or "", 80)
  text = ns.Camps._Para(text, R.CONFESSION_MAX)
  if subject == "" then return false, "Give it a subject, in a word or two." end
  if text == "" then return false, "Write what weighs on you." end
  local ear = Seal.Ear()
  if not ear then return false, "There is no one to hear you yet. The High Clerist appoints a Confessor." end
  ns.char.sealed = ns.char.sealed or {}
  ns.char.sealed["free" .. ns.NewId()] = { subject = subject, text = text, at = ns.Now(), free = true }
  Seal.Deliver()
  return true, ear
end
-- Mine, newest first; and those I hear.
local function free(box)
  local out = {}
  for k, s in pairs(box or {}) do if s.free then out[#out + 1] = { key = k, s = s } end end
  table.sort(out, function(a, b) return a.s.at > b.s.at end)
  return out
end
function Seal.Mine() return free(ns.char and ns.char.sealed) end
function Seal.Heard() return free(ns.char and ns.char.heard) end

local function deliverFree()
  local ear, n = Seal.Ear(), 0
  if not ear or not ns.Online(ear) then return 0 end
  local p = ns.Comm.peers[ear]
  if not p or ns.Comm.IsNewer("0.28.1", p.version) then return 0 end -- their shard can't hear it yet
  for key, s in pairs(ns.char.sealed) do
    if s.free and not s.heard and ns.Now() - (s.tried or 0) >= 60 then
      s.tried = ns.Now()
      ns.Comm.ToNames({ op = "CF", k = key, s = s.subject, t = s.text }, { ear })
      n = n + 1
    end
  end
  return n
end
ns.Comm.NEAR.CF = function(sender, msg)
  if type(msg.k) ~= "string" or #msg.k > 40 or not msg.k:find("^free") or type(msg.t) ~= "string" or not hears(ns.PlayerName(), sender) then return end
  ns.char.heard = ns.char.heard or {}
  local h = ns.char.heard[msg.k]
  if h and not ns.SameName(h.who, sender) then return end
  if not h then
    ns.char.heard[msg.k] = { who = ns.Name(sender), subject = ns.Clean(tostring(msg.s or ""), 80), text = ns.Camps._Para(msg.t, R.CONFESSION_MAX), at = ns.Now(), free = true }
    ns.Data.Chronicle("confession", "A penitent was heard.")
    ns.Announce("A confession is given under the seal.", 0.9, 0.8, 0.6, "bell")
    ns.Print("Read it under Officer, Cases. It is for you alone.")
    ns.Fire("DATA_CHANGED", "confession")
  end
  ns.Comm.ToNames({ op = "CA", k = msg.k }, { sender })
end
-- Absolution, with a word if there is one. Both shards then let it go.
function Seal.Absolve(key, word)
  local h = ns.char.heard and ns.char.heard[key]
  if not h or not h.free then return false end
  if not ns.Online(h.who) then return false, ns.Short(h.who) .. " is away. Absolve them when they return." end
  ns.Comm.ToNames({ op = "CZ", k = key, w = ns.Clean(word or "", 200) }, { h.who })
  ns.char.heard[key] = nil
  ns.Fire("DATA_CHANGED", "confession")
  return true
end
ns.Comm.NEAR.CZ = function(sender, msg)
  local s = ns.char.sealed and ns.char.sealed[msg.k or ""]
  if not s or not s.free or not hears(sender, ns.PlayerName()) then return end
  ns.char.sealed[msg.k] = nil
  ns.Announce("You are absolved. Go in the Light.", 1, 0.9, 0.6, "holy")
  if type(msg.w) == "string" and msg.w ~= "" then ns.Print("|cffe8d27a" .. ns.Short(sender) .. ":|r " .. ns.Clean(msg.w, 200)) end
  ns.Fire("DATA_CHANGED", "confession")
end

-- Whisper what is still unheard to the Confessor, when they are online with the shard.
function Seal.Deliver()
  if not ns.Data.Ready() or not ns.char or not ns.char.sealed then return 0 end
  deliverFree()
  local who = ns.Data.OfficeHolder("hospitaller")
  if not who or ns.SameName(who, ns.PlayerName()) or not ns.Online(who) then return 0 end
  local near = false
  for _, n in ipairs(ns.Comm.PeersNear(true)) do if ns.NameKey(n) == ns.NameKey(who) then near = true end end
  if not near then return 0 end
  local n = 0
  for key, s in pairs(ns.char.sealed) do
    if not s.heard and ns.Data.Get("vows", key) and ns.Now() - (s.tried or 0) >= 60 then
      s.tried = ns.Now()
      ns.Comm.ToNames({ op = "C", k = key, t = s.text }, { who })
      n = n + 1
    end
  end
  return n
end

ns.Comm.NEAR.C = function(sender, msg)
  if type(msg.k) ~= "string" or type(msg.t) ~= "string" or not ns.IsConfessor(ns.PlayerName()) then return end
  local d = ns.Data.Get("vows", msg.k)
  if not d then return end -- the record hasn't reached me: they will send again
  if ns.NameKey(d.owner) ~= ns.NameKey(sender) then return end
  ns.char.heard = ns.char.heard or {}
  if not ns.char.heard[msg.k] then
    ns.char.heard[msg.k] = { who = ns.Name(sender), text = ns.Clean(msg.t, 200), at = ns.Now() }
    ns.Data.Chronicle("confession", "A penitent was heard.")
    ns.Announce("A confession is given under the seal.", 0.9, 0.8, 0.6, "bell")
    ns.Print("Read it under Officer, Cases. It is for you alone.")
  end
  ns.Comm.ToNames({ op = "CA", k = msg.k }, { sender })
end
ns.Comm.NEAR.CA = function(sender, msg)
  local s = ns.char.sealed and ns.char.sealed[msg.k or ""]
  if not s or s.heard or not hears(sender, ns.PlayerName()) then return end
  s.heard = ns.Now()
  ns.Print("The Confessor has heard you.")
end

-- What I may read of a confession: my own words, or what I heard as Confessor.
function Seal.Words(key)
  local h = ns.char.heard and ns.char.heard[key]
  if h and ns.IsConfessor(ns.PlayerName()) then return h.text end
  local s = ns.char.sealed and ns.char.sealed[key]
  return s and s.text, s and s.heard
end

-- Once absolved, the words are let go on both sides.
function Seal.Forget()
  if not ns.Data.Ready() or not ns.char then return end
  for _, box in ipairs({ ns.char.sealed or {}, ns.char.heard or {} }) do
    for key, s in pairs(box) do
      if s.free then if ns.Now() - s.at > 60 * 86400 then box[key] = nil end end
      local r, d = ns.Data.Get("rulings", key), ns.Data.Get("vows", key)
      if not s.free and (not d or (r and (r.absolved or r.verdict == "cleared"))) then box[key] = nil end
    end
  end
end

ns.On("DATA_READY", function()
  if not C_Timer then return end
  C_Timer.NewTicker(60, function() ns.Try("Seal.Deliver", Seal.Deliver) end)
  C_Timer.After(300, function() ns.Try("Seal.Forget", Seal.Forget) end)
end)
