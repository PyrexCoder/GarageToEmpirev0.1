-- Text formatting helpers for the UI. Money and counts use the shared
-- NumberFormat (3 significant digits + K/M/B/T/Qa/Qi/aa…).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)

local Format = {}

-- 1234 -> "$1.23K", -50 -> "-$50"
function Format.Money(n)
	if n < 0 then
		return "-$" .. NumberFormat.Short(-n)
	end
	return "$" .. NumberFormat.Short(n)
end

-- Per-second amounts: 7.68 -> "$7.68/s", 12345 -> "$12.3K/s"
function Format.Rate(n)
	if n < 0 then
		return "-$" .. NumberFormat.Short(-n, 2) .. "/s"
	end
	return "$" .. NumberFormat.Short(n, 2) .. "/s"
end

-- Plain counts (followers, units): 25400 -> "25.4K"
function Format.Count(n)
	return NumberFormat.Short(n)
end

-- 83 -> "1:23"
function Format.Duration(seconds)
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

return Format
