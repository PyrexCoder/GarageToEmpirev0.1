-- Short number text: 3 significant digits + suffix.
-- K, M, B, T, Qa, Qi, then aa, ab … az, ba … (no upper limit).
--   999 -> "999", 1234 -> "1.23K", 45600 -> "45.6K", 7.89e18 -> "7.89Qi", 1e21 -> "1aa"
-- Values are plain Luau numbers (doubles); this is display only.
local NumberFormat = {}

local NAMED = { "K", "M", "B", "T", "Qa", "Qi" }

-- Suffix for thousands-power `tier` (1 = K)
local function suffix(tier)
	if tier <= #NAMED then return NAMED[tier] end
	local k = tier - #NAMED - 1 -- 0 = "aa"
	local letters = ""
	repeat
		letters = string.char(97 + k % 26) .. letters
		k = k // 26
	until k == 0
	if #letters < 2 then letters = "a" .. letters end
	return letters
end

-- `decimals` only applies below 1,000 (e.g. 2 for per-second rates)
function NumberFormat.Short(value, decimals)
	if value ~= value then return "0" end -- NaN
	if value == math.huge then return "∞" end
	if value == -math.huge then return "-∞" end
	local sign = if value < 0 then "-" else ""
	value = math.abs(value)

	if value < 1000 then
		if decimals and decimals > 0 and value ~= math.floor(value) then
			local text = string.format("%." .. decimals .. "f", value):gsub("%.?0+$", "")
			return sign .. text
		end
		return sign .. tostring(math.floor(value))
	end

	local tier = math.floor(math.log10(value) / 3)
	local scaled = value / 10 ^ (tier * 3)
	-- 3 significant digits
	local places = if scaled >= 100 then 0 elseif scaled >= 10 then 1 else 2
	local text = string.format("%." .. places .. "f", scaled)
	if tonumber(text) >= 1000 then -- 999.95K rounds up to 1.00M
		tier += 1
		text = string.format("%.2f", scaled / 1000)
	end
	text = text:gsub("%.?0+$", "")
	return sign .. text .. suffix(tier)
end

return NumberFormat
