-- Renders top 20 by lifetime revenue.
-- TODO (Phase 4): styled list.
local ClientState = require(script.Parent.ClientState)

ClientState.LeaderboardChanged.Event:Connect(function(top)
	for _, entry in ipairs(top) do
		-- entry = { rank, userId, name, revenue }
	end
end)
