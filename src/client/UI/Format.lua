-- Text formatting helpers for the dashboard UI
local Format = {}

-- 12345.6 -> "$12,345"
function Format.Money(n)
	local digits = string.format("%d", math.floor(n))
	local sign = ""
	if digits:sub(1, 1) == "-" then
		sign, digits = "-", digits:sub(2)
	end
	return sign .. "$" .. digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end

-- 83 -> "1:23"
function Format.Duration(seconds)
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

return Format
