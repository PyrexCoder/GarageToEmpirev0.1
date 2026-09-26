-- Filters player-typed text (brand names, product names) with TextService.
-- Returns ok, filteredText | errorCode ("invalid_name", "filter_failed").
local TextService = game:GetService("TextService")

local TextFilter = {}

function TextFilter.Name(player, text, maxLength)
	if type(text) ~= "string" then return false, "invalid_name" end
	text = text:gsub("^%s+", ""):gsub("%s+$", "")
	local length = utf8.len(text)
	if #text == 0 or length == nil or length > maxLength then return false, "invalid_name" end
	local ok, filtered = pcall(function()
		local result = TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not ok or type(filtered) ~= "string" then return false, "filter_failed" end
	return true, filtered
end

return TextFilter
