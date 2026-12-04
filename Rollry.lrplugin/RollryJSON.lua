--[[----------------------------------------------------------------------------
RollryJSON.lua — Minimal zero-dependency JSON encoder/decoder for Lightroom Lua
------------------------------------------------------------------------------]]

local RollryJSON = {}

local escapeMap = {
	["\\"] = "\\\\",
	['"'] = '\\"',
	["\b"] = "\\b",
	["\f"] = "\\f",
	["\n"] = "\\n",
	["\r"] = "\\r",
	["\t"] = "\\t",
}

local function escapeString(str)
	return '"' .. tostring(str):gsub('[\\"\b\f\n\r\t]', escapeMap):gsub("[%z\1-\31]", function(c)
		return string.format("\\u%04x", c:byte())
	end) .. '"'
end

local function isArray(tbl)
	local maxIdx = 0
	local count = 0
	for k, _ in pairs(tbl) do
		if type(k) ~= "number" or k <= 0 or math.floor(k) ~= k then
			return false
		end
		if k > maxIdx then
			maxIdx = k
		end
		count = count + 1
	end
	return count == maxIdx
end

function RollryJSON.encode(val)
	local t = type(val)
	if val == nil then
		return "null"
	elseif t == "boolean" then
		return val and "true" or "false"
	elseif t == "number" then
		if val ~= val or val == math.huge or val == -math.huge then
			return "null"
		end
		return tostring(val)
	elseif t == "string" then
		return escapeString(val)
	elseif t == "table" then
		local parts = {}
		if isArray(val) then
			for i = 1, #val do
				parts[i] = RollryJSON.encode(val[i])
			end
			return "[" .. table.concat(parts, ",") .. "]"
		else
			for k, v in pairs(val) do
				if type(k) == "string" and v ~= nil then
					parts[#parts + 1] = escapeString(k) .. ":" .. RollryJSON.encode(v)
				end
			end
			return "{" .. table.concat(parts, ",") .. "}"
		end
	end
	return "null"
end

local function skipWs(str, pos)
	local _, nextPos = str:find("^[ \t\r\n]*", pos)
	return (nextPos or (pos - 1)) + 1
end

local parseValue

local function parseString(str, pos)
	pos = pos + 1 -- skip opening quote
	local out = {}
	while pos <= #str do
		local c = str:sub(pos, pos)
		if c == '"' then
			return table.concat(out), pos + 1
		elseif c == "\\" then
			local nextChar = str:sub(pos + 1, pos + 1)
			if nextChar == '"' or nextChar == "\\" or nextChar == "/" then
				out[#out + 1] = nextChar
				pos = pos + 2
			elseif nextChar == "b" then
				out[#out + 1] = "\b"
				pos = pos + 2
			elseif nextChar == "f" then
				out[#out + 1] = "\f"
				pos = pos + 2
			elseif nextChar == "n" then
				out[#out + 1] = "\n"
				pos = pos + 2
			elseif nextChar == "r" then
				out[#out + 1] = "\r"
				pos = pos + 2
			elseif nextChar == "t" then
				out[#out + 1] = "\t"
				pos = pos + 2
			elseif nextChar == "u" then
				local hex = str:sub(pos + 2, pos + 5)
				local code = tonumber(hex, 16)
				if code and code < 128 then
					out[#out + 1] = string.char(code)
				else
					out[#out + 1] = "?"
				end
				pos = pos + 6
			else
				out[#out + 1] = nextChar
				pos = pos + 2
			end
		else
			out[#out + 1] = c
			pos = pos + 1
		end
	end
	return nil, pos
end

local function parseNumber(str, pos)
	local s, e = str:find("^%-?%d+%.?%d*[eE]?[%+%-]?%d*", pos)
	if not s then
		return nil, pos
	end
	return tonumber(str:sub(s, e)), e + 1
end

local function parseArray(str, pos)
	local arr = {}
	pos = skipWs(str, pos + 1)
	if str:sub(pos, pos) == "]" then
		return arr, pos + 1
	end
	while pos <= #str do
		local val
		val, pos = parseValue(str, pos)
		arr[#arr + 1] = val
		pos = skipWs(str, pos)
		local sep = str:sub(pos, pos)
		if sep == "]" then
			return arr, pos + 1
		elseif sep == "," then
			pos = skipWs(str, pos + 1)
		else
			return nil, pos
		end
	end
	return nil, pos
end

local function parseObject(str, pos)
	local obj = {}
	pos = skipWs(str, pos + 1)
	if str:sub(pos, pos) == "}" then
		return obj, pos + 1
	end
	while pos <= #str do
		if str:sub(pos, pos) ~= '"' then
			return nil, pos
		end
		local key
		key, pos = parseString(str, pos)
		pos = skipWs(str, pos)
		if str:sub(pos, pos) ~= ":" then
			return nil, pos
		end
		pos = skipWs(str, pos + 1)
		local val
		val, pos = parseValue(str, pos)
		obj[key] = val
		pos = skipWs(str, pos)
		local sep = str:sub(pos, pos)
		if sep == "}" then
			return obj, pos + 1
		elseif sep == "," then
			pos = skipWs(str, pos + 1)
		else
			return nil, pos
		end
	end
	return nil, pos
end

parseValue = function(str, pos)
	pos = skipWs(str, pos)
	local c = str:sub(pos, pos)
	if c == '"' then
		return parseString(str, pos)
	elseif c == "{" then
		return parseObject(str, pos)
	elseif c == "[" then
		return parseArray(str, pos)
	elseif str:sub(pos, pos + 3) == "true" then
		return true, pos + 4
	elseif str:sub(pos, pos + 4) == "false" then
		return false, pos + 5
	elseif str:sub(pos, pos + 3) == "null" then
		return nil, pos + 4
	else
		return parseNumber(str, pos)
	end
end

function RollryJSON.decode(str)
	if type(str) ~= "string" or str == "" then
		return nil
	end
	local ok, result = pcall(function()
		local val = parseValue(str, 1)
		return val
	end)
	if ok then
		return result
	end
	return nil
end

return RollryJSON
