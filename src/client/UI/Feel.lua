-- Visual juice shared by the HUD and FeelController. Every effect is throttled per key to
-- once per 0.2s, like sounds.
--   Feel.Pop(label, "+12", color, key)   -- a number floats up from the label and fades
--   Feel.Bump(label)                      -- quick scale bump
--   Feel.Shake(strength, seconds)         -- camera shake
--   Feel.Celebrate(title, subtitle)       -- confetti + banner
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Theme = require(script.Parent.Theme)

local MIN_GAP = 0.2
local CONFETTI_PIECES = 90
local CONFETTI_COLORS = {
	Color3.fromRGB(37, 99, 235), Color3.fromRGB(22, 163, 74), Color3.fromRGB(250, 204, 21),
	Color3.fromRGB(236, 72, 153), Color3.fromRGB(234, 88, 12), Color3.fromRGB(124, 58, 237),
}

local Feel = {}
local last = {}
local rng = Random.new()

local function allowed(key)
	local now = os.clock()
	if now - (last[key] or 0) < MIN_GAP then return false end
	last[key] = now
	return true
end

function Feel.Bump(label)
	if not allowed("bump" .. label:GetFullName()) then return end
	local scale = label:FindFirstChild("BumpScale") or Instance.new("UIScale")
	scale.Name = "BumpScale"
	scale.Parent = label
	scale.Scale = 1.18
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- Floats `text` up from the right end of `label` (same parent, so it scales with the HUD)
function Feel.Pop(label, text, color, key)
	if not label.Parent or not allowed("pop" .. (key or label:GetFullName())) then return end
	local pop = Instance.new("TextLabel")
	pop.BackgroundTransparency = 1
	pop.Font = Theme.Fonts.Bold
	pop.TextSize = math.max(13, label.TextSize * 0.8)
	pop.TextColor3 = color
	pop.TextStrokeTransparency = 0.6
	pop.TextStrokeColor3 = Color3.new(1, 1, 1)
	pop.Text = text
	pop.AnchorPoint = Vector2.new(1, 1)
	pop.Size = UDim2.new(0, 120, 0, 20)
	pop.TextXAlignment = Enum.TextXAlignment.Right
	pop.ZIndex = label.ZIndex + 2
	pop.Position = UDim2.new(1, 0, 0, 4)
	pop.Parent = label
	local tween = TweenService:Create(pop, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(1, 0, 0, -18), TextTransparency = 1, TextStrokeTransparency = 1,
	})
	tween.Completed:Connect(function() pop:Destroy() end)
	tween:Play()
end

-- Camera shake: small random rotation on top of the normal camera, fading out
local shakeUntil, shakeStrength, shakeLength = 0, 0, 1
RunService:BindToRenderStep("FeelShake", Enum.RenderPriority.Camera.Value + 1, function()
	local left = shakeUntil - os.clock()
	if left <= 0 then return end
	local k = shakeStrength * (left / shakeLength)
	local camera = workspace.CurrentCamera
	camera.CFrame *= CFrame.Angles(math.rad(rng:NextNumber(-1, 1) * k), math.rad(rng:NextNumber(-1, 1) * k), 0)
end)

function Feel.Shake(strength, seconds)
	if not allowed("shake") then return end
	shakeStrength, shakeLength = strength or 1.2, seconds or 0.6
	shakeUntil = os.clock() + shakeLength
end

-- Confetti + banner --------------------------------------------------------------------
local gui = Theme.Screen("Celebration", Players.LocalPlayer:WaitForChild("PlayerGui"), 24)

function Feel.Celebrate(title, subtitle)
	if not allowed("celebrate") then return end
	local view = Theme.ViewSize()
	for _ = 1, CONFETTI_PIECES do
		local piece = Instance.new("Frame")
		piece.BorderSizePixel = 0
		piece.BackgroundColor3 = CONFETTI_COLORS[rng:NextInteger(1, #CONFETTI_COLORS)]
		piece.Size = UDim2.new(0, rng:NextInteger(6, 11), 0, rng:NextInteger(10, 16))
		piece.AnchorPoint = Vector2.new(0.5, 0.5)
		local x = rng:NextNumber(0.05, 0.95)
		piece.Position = UDim2.new(x, 0, 0, -rng:NextInteger(10, 160))
		piece.Rotation = rng:NextInteger(0, 360)
		piece.Parent = gui
		local fall = rng:NextNumber(2.2, 3.4)
		local tween = TweenService:Create(piece, TweenInfo.new(fall, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(x + rng:NextNumber(-0.12, 0.12), 0, 0, view.Y + 40),
			Rotation = piece.Rotation + rng:NextInteger(-540, 540),
		})
		tween.Completed:Connect(function() piece:Destroy() end)
		tween:Play()
	end

	local banner = Theme.Card(gui, UDim.new(0, 0))
	banner.AutomaticSize = Enum.AutomaticSize.XY
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.32)
	banner.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	local stroke = banner:FindFirstChildOfClass("UIStroke") :: UIStroke
	stroke.Color = Color3.fromRGB(250, 204, 21)
	stroke.Thickness = 3
	local pad = banner:FindFirstChildOfClass("UIPadding") :: UIPadding
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 28), UDim.new(0, 28)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 14), UDim.new(0, 14)
	local list = Theme.Stack(banner, 4)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	Theme.Label(banner, title, "Hero", {
		LayoutOrder = 1, TextColor3 = Color3.fromRGB(250, 204, 21), AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 0, 36), TextXAlignment = Enum.TextXAlignment.Center,
	})
	if subtitle then
		Theme.Label(banner, subtitle, "Body", {
			LayoutOrder = 2, TextColor3 = Color3.new(1, 1, 1), AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Center,
		})
	end
	local scale = Instance.new("UIScale")
	scale.Scale = 0.4
	scale.Parent = banner
	TweenService:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(3, function()
		local out = TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 })
		out.Completed:Connect(function() banner:Destroy() end)
		out:Play()
	end)
end

return Feel
