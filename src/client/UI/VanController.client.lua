-- Client-only delivery van. If this player's facility model has VanSpawn and
-- VanDock Attachments and ReplicatedStorage/Vehicles/DeliveryVan exists, a van
-- drives in VAN_LEAD_SECONDS before each payout, parks, and drives off when
-- the payout arrives. Timing comes from the server (nextPayoutAt + PayoutReceived).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local ClientState = require(script.Parent.ClientState)

local DRIVE_SECONDS = Constants.VAN_LEAD_SECONDS
local player = Players.LocalPlayer

local van = nil -- current van model, if any
local vanForPayoutAt = nil -- the nextPayoutAt this van is delivering for

local function findAttachments()
	local plots = workspace:FindFirstChild("Plots")
	if not plots then return nil end
	for _, plot in ipairs(plots:GetChildren()) do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			local spawnAt = plot:FindFirstChild("VanSpawn", true)
			local dock = plot:FindFirstChild("VanDock", true)
			if spawnAt and spawnAt:IsA("Attachment") and dock and dock:IsA("Attachment") then
				return spawnAt, dock
			end
		end
	end
	return nil
end

-- Moves a model between CFrames with a tween (models can't be tweened directly)
local function drive(model, from, to, onDone)
	local value = Instance.new("CFrameValue")
	value.Value = from
	value.Changed:Connect(function(cf)
		if model.Parent then model:PivotTo(cf) end
	end)
	local tween = TweenService:Create(value, TweenInfo.new(DRIVE_SECONDS, Enum.EasingStyle.Sine), { Value = to })
	tween.Completed:Connect(function()
		value:Destroy()
		if onDone then onDone() end
	end)
	tween:Play()
end

local function arrive(payoutAt)
	local template = ReplicatedStorage:FindFirstChild("Vehicles") and ReplicatedStorage.Vehicles:FindFirstChild("DeliveryVan")
	local spawnAt, dock = findAttachments()
	if not template or not spawnAt then return end

	van = template:Clone()
	for _, part in ipairs(van:GetDescendants()) do
		if part:IsA("BasePart") then part.Anchored = true end
	end
	-- Brand name on the van's Sign part (Front face), if it has one
	local sign = van:FindFirstChild("Sign", true)
	local data = ClientState.data
	if sign and sign:IsA("BasePart") and data and data.brandName ~= "" then
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		local text = Instance.new("TextLabel")
		text.Size = UDim2.new(1, 0, 1, 0)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.GothamBlack
		text.TextScaled = true
		text.TextColor3 = Color3.new(1, 1, 1)
		text.Text = data.brandName
		text.Parent = gui
		gui.Parent = sign
	end
	van:PivotTo(spawnAt.WorldCFrame)
	van.Parent = workspace
	vanForPayoutAt = payoutAt
	drive(van, spawnAt.WorldCFrame, dock.WorldCFrame)
end

local function leave()
	if not van then return end
	local leaving = van
	van, vanForPayoutAt = nil, nil
	local spawnAt = findAttachments()
	if not spawnAt then
		leaving:Destroy()
		return
	end
	drive(leaving, leaving:GetPivot(), spawnAt.WorldCFrame, function()
		leaving:Destroy()
	end)
end

Remotes:WaitForChild("PayoutReceived").OnClientEvent:Connect(function(_amount, source)
	if source == "payout" or source == "shipNow" then
		leave()
	end
end)

RunService.Heartbeat:Connect(function()
	local data = ClientState.data
	if not data or data.nextPayoutAt == 0 then return end
	local untilPayout = data.nextPayoutAt - workspace:GetServerTimeNow()

	if not van and data.pendingBalance > 0 and untilPayout <= DRIVE_SECONDS and untilPayout > 0 then
		arrive(data.nextPayoutAt)
	elseif van and vanForPayoutAt ~= data.nextPayoutAt and untilPayout > DRIVE_SECONDS then
		-- The payout happened (or was rescheduled) without a PayoutReceived, e.g. nothing was pending
		leave()
	end
end)
