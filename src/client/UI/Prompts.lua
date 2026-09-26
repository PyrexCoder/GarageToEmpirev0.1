-- In-world ProximityPrompts carry an OwnerUserId attribute (server-set). Only your own
-- are shown. Prompts.On(name, fn) calls fn(prompt) when you trigger one of yours.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local player = Players.LocalPlayer
local Prompts = {}
local handlers = {}

local function claim(prompt)
	if prompt:IsA("ProximityPrompt") and prompt:GetAttribute("OwnerUserId") ~= nil then
		prompt.Enabled = prompt:GetAttribute("OwnerUserId") == player.UserId
	end
end
for _, d in ipairs(workspace:GetDescendants()) do claim(d) end
workspace.DescendantAdded:Connect(claim)

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt:GetAttribute("OwnerUserId") ~= player.UserId then return end
	local fn = handlers[prompt.Name]
	if fn then fn(prompt) end
end)

function Prompts.On(name, fn)
	handlers[name] = fn
end

return Prompts
