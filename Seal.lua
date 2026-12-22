-- Shieldshard: the Confessor's seal. What a penitent says goes by whisper to the Confessor's shard alone. The
-- record every shard holds says only that a confession was made, and the Book, "A penitent was heard."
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

-- Whisper what is still unheard to the Confessor, when they are online with the shard.
function Seal.Deliver()
  if not ns.Data.Ready() or not ns.char or not ns.char.sealed then return 0 end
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
    ns.Print("Read it on the Confessional tab. It is for you alone.")
  end
  ns.Comm.ToNames({ op = "CA", k = msg.k }, { sender })
end
ns.Comm.NEAR.CA = function(sender, msg)
  local s = ns.char.sealed and ns.char.sealed[msg.k or ""]
  if not s or s.heard or not ns.IsConfessor(sender) then return end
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
    for key in pairs(box) do
      local r, d = ns.Data.Get("rulings", key), ns.Data.Get("vows", key)
      if not d or (r and (r.absolved or r.verdict == "cleared")) then box[key] = nil end
    end
  end
end

ns.On("DATA_READY", function()
  if not C_Timer then return end
  C_Timer.NewTicker(60, function() ns.Try("Seal.Deliver", Seal.Deliver) end)
  C_Timer.After(300, function() ns.Try("Seal.Forget", Seal.Forget) end)
end)
