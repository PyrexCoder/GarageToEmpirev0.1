-- Shared client-side store: latest server snapshot + change signal
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local ClientState = { data = nil, leaderboard = {} }
ClientState.Changed = Instance.new("BindableEvent")
ClientState.LeaderboardChanged = Instance.new("BindableEvent")

Remotes:WaitForChild("DataUpdated").OnClientEvent:Connect(function(data)
	ClientState.data = data
	ClientState.Changed:Fire(data)
end)

Remotes:WaitForChild("LeaderboardUpdated").OnClientEvent:Connect(function(top)
	ClientState.leaderboard = top
	ClientState.LeaderboardChanged:Fire(top)
end)

-- The server's join-time snapshot can arrive before we connected above, so ask for one now
Remotes:WaitForChild("RequestSync"):FireServer()

return ClientState
