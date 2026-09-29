-- Settings: small pill top-right (the Studio DEV pill sits left of it) opening a window
-- with the tutorial controls: Replay (from step 1) and Skip.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Tutorial = require(ReplicatedStorage.Shared.Tutorial)
local ClientState = require(script.Parent.ClientState)
local Theme = require(script.Parent.Theme)
local Toast = require(script.Parent.Toast)
local Modal = require(script.Parent.Modal)
local UIEvents = require(script.Parent.UIEvents)

local PILL_WIDTH = 84

local gui = Theme.Screen("SettingsButton", Players.LocalPlayer:WaitForChild("PlayerGui"), 20)
local pill = Theme.Button(gui, "Settings", "Secondary", UDim2.new(0, PILL_WIDTH, 0, 28))
pill.AnchorPoint = Vector2.new(1, 0)
pill.Position = UDim2.new(1, -Theme.Margin, 0, Theme.Margin)
pill.TextSize = 13
Theme.Corner(pill, 999)
local stroke = Instance.new("UIStroke")
stroke.Color = Theme.Colors.Stroke
stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
stroke.Parent = pill

local m = Modal.new("Settings", { width = 460, height = 300 })
m.setTitle("Settings")

local function render()
	if not m.isOpen() then return end
	local data = ClientState.data
	m.clear()
	m.section(1, "TUTORIAL")
	local active = Tutorial.Active(data)
	local status = if active then ("On step %d of %d"):format(data.tutorialStep, #Tutorial.Steps) else "Finished or skipped"
	m.actionRow(2, "Getting started", status, if active then "Restart from step 1" else "Replay tutorial", "Primary", function()
		Remotes.TutorialCommand:FireServer("replay")
		m.setOpen(false)
		Toast.Show("Tutorial restarted. Follow the gold arrow.")
	end)
	if active then
		m.actionRow(3, "Skip the tutorial", "You can replay it here any time", "Skip tutorial", "Secondary", function()
			m.setOpen(false)
			UIEvents.SkipTutorial:Fire()
		end)
	end
end

pill.Activated:Connect(function()
	m.setOpen(not m.isOpen())
	render()
end)
ClientState.Changed.Event:Connect(render)
