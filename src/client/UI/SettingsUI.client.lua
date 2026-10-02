-- Settings: small pill top-right (the Studio DEV pill sits left of it) opening a window
-- with Sound (Master and SFX volume, 10% steps, saved with the player) and the tutorial
-- controls: Replay (from step 1) and Skip.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Tutorial = require(ReplicatedStorage.Shared.Tutorial)
local ClientState = require(script.Parent.ClientState)
local Theme = require(script.Parent.Theme)
local Toast = require(script.Parent.Toast)
local Modal = require(script.Parent.Modal)
local UIEvents = require(script.Parent.UIEvents)
local Audio = require(script.Parent.Audio)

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

local m = Modal.new("Settings", { width = 460, height = 420 })
m.setTitle("Settings")

local render -- forward

-- Volume row: name, value, − / + (10% steps). Applies right away and saves on the server.
local function volumeRow(order, title, detail, index)
	local card = m.row(order, 52)
	Theme.Label(card, title, "Title", { Size = UDim2.new(0.5, 0, 0, 20), TextSize = 15 })
	Theme.Label(card, detail, "Caption", { Position = UDim2.new(0, 0, 0, 20), Size = UDim2.new(0.5, 0, 0, 16) })
	local volumes = { Audio.Volumes() }
	local value = volumes[index]
	local controls = Theme.Group(card, 32)
	controls.AnchorPoint = Vector2.new(1, 0.5)
	controls.Position = UDim2.new(1, 0, 0.5, 0)
	controls.Size = UDim2.new(0, 170, 0, 32)
	local function step(delta)
		local v = { Audio.Volumes() }
		v[index] = math.clamp(math.round((v[index] + delta) * 10) / 10, 0, 1)
		Audio.SetLocal(v[1], v[2])
		Remotes.SetVolume:FireServer(v[1], v[2])
		Audio.Play("purchase") -- a sample at the new level
		render()
	end
	local minus = Theme.Button(controls, "−", "Secondary", UDim2.new(0, 44, 1, 0))
	minus.TextSize = 18
	minus.Activated:Connect(function() step(-0.1) end)
	Theme.Label(controls, ("%d%%"):format(math.round(value * 100)), "Title", {
		Position = UDim2.new(0, 48, 0, 0), Size = UDim2.new(0, 74, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center, TextSize = 15,
	})
	local plus = Theme.Button(controls, "+", "Secondary", UDim2.new(0, 44, 1, 0))
	plus.AnchorPoint = Vector2.new(1, 0)
	plus.Position = UDim2.new(1, 0, 0, 0)
	plus.TextSize = 18
	plus.Activated:Connect(function() step(0.1) end)
end

function render()
	if not m.isOpen() then return end
	local data = ClientState.data
	m.clear()
	m.section(-3, "SOUND")
	volumeRow(-2, "Master volume", "Everything the game plays", 1)
	volumeRow(-1, "Sound effects", "Cha-chings, dings, buzzes, fanfares", 2)
	local shakeOn = not (data and data.settings and data.settings.shake == false)
	m.actionRow(0, "Camera shake", "A short shake on a huge payout (10x your usual van)", if shakeOn then "On" else "Off",
		if shakeOn then "Primary" else "Secondary", function()
			Remotes.SetShake:FireServer(not shakeOn)
		end)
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
