-- Shieldshard: table <-> string for addon messages. Strings carry their length, so nothing needs escaping.
local ADDON, ns = ...

local Ser = {}
ns.Ser = Ser

local fmt, sub, find, concat = string.format, string.sub, string.find, table.concat

local function num(n)
  if n == math.floor(n) and n > -1e15 and n < 1e15 then return fmt("%.0f", n) end
  return fmt("%.17g", n)
end

local function put(v, out, depth)
  if depth > 10 then error("too deep") end
  local t = type(v)
  if t == "string" then out[#out + 1] = "s" .. #v .. ":" .. v
  elseif t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then error("bad number") end
    out[#out + 1] = "n" .. num(v) .. ";"
  elseif t == "boolean" then out[#out + 1] = v and "T" or "F"
  elseif t == "table" then
    out[#out + 1] = "{"
    for k, val in pairs(v) do
      local kt, vt = type(k), type(val)
      if (kt == "string" or kt == "number") and vt ~= "function" and vt ~= "userdata" then
        put(k, out, depth + 1); put(val, out, depth + 1)
      end
    end
    out[#out + 1] = "}"
  else error("cannot encode " .. t) end
end

local function get(s, pos, depth)
  if depth > 10 then error("too deep") end
  local c = sub(s, pos, pos)
  if c == "s" then
    local colon = find(s, ":", pos + 1, true)
    local len = colon and tonumber(sub(s, pos + 1, colon - 1))
    if not len or len < 0 or colon + len > #s then error("bad string") end
    return sub(s, colon + 1, colon + len), colon + len + 1
  elseif c == "n" then
    local semi = find(s, ";", pos + 1, true)
    local n = semi and tonumber(sub(s, pos + 1, semi - 1))
    if not n then error("bad number") end
    return n, semi + 1
  elseif c == "T" then return true, pos + 1
  elseif c == "F" then return false, pos + 1
  elseif c == "{" then
    local t = {}
    pos = pos + 1
    while true do
      if pos > #s then error("open table") end
      if sub(s, pos, pos) == "}" then return t, pos + 1 end
      local k, v
      k, pos = get(s, pos, depth + 1)
      v, pos = get(s, pos, depth + 1)
      if type(k) == "table" then error("table key") end
      t[k] = v
    end
  end
  error("unexpected " .. tostring(c))
end

function Ser.Encode(v)
  local out = {}
  put(v, out, 0)
  return concat(out)
end

-- Never throws: returns the value, or nil and a reason.
function Ser.Decode(s)
  if type(s) ~= "string" or s == "" then return nil, "empty" end
  local ok, v, pos = pcall(get, s, 1, 0)
  if not ok then return nil, v end
  if pos ~= #s + 1 then return nil, "trailing" end
  return v
end

-- Long messages are deflated when the client offers it.
local function codec()
  local E = _G.C_EncodingUtil
  return E and E.CompressString and E.DecompressString and E.EncodeBase64 and E.DecodeBase64 and E
end

function Ser.Pack(v)
  local raw = Ser.Encode(v)
  local E = #raw > 300 and codec()
  if E then
    local ok, packed = pcall(function()
      return E.EncodeBase64(E.CompressString(raw, Enum and Enum.CompressionMethod and Enum.CompressionMethod.Deflate))
    end)
    if ok and type(packed) == "string" and #packed + 1 < #raw then return "Z" .. packed end
  end
  return "R" .. raw
end

function Ser.Unpack(s)
  if type(s) ~= "string" or #s < 2 then return nil end
  local flag, body = sub(s, 1, 1), sub(s, 2)
  if flag == "R" then return Ser.Decode(body) end
  if flag == "Z" then
    local E = codec()
    if not E then return nil end
    local ok, raw = pcall(function()
      return E.DecompressString(E.DecodeBase64(body), Enum and Enum.CompressionMethod and Enum.CompressionMethod.Deflate)
    end)
    if ok and type(raw) == "string" then return Ser.Decode(raw) end
  end
  return nil
end
