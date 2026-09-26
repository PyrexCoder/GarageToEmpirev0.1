-- Store (Phone → Store app): Credits and the daily streak, Robux credit packs, loans,
-- brand sign styles, premium decor, gamepasses and boosts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local DecorCatalog = require(ReplicatedStorage.Shared.DecorCatalog)
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local Toast = require(script.Parent.Toast)
local Purchases = require(script.Parent.Purchases)
local Modal = require(script.Parent.Modal)
local UIEvents = require(script.Parent.UIEvents)

local m = Modal.new("StoreUI", { width = 820 })
m.setTitle("Store")

local function renderStore(data)
	local credits = data.credits or 0
	local order = 1
	local function nextOrder()
		order += 1
		return order
	end

	-- Credits
	local rewards = Constants.DAILY_CREDITS
	local streak = data.daily and data.daily.streak or 0
	m.section(nextOrder(), "CREDITS")
	m.actionRow(nextOrder(), ("%s Credits"):format(Format.Count(credits)),
		("Daily login: day %d streak · tomorrow +%d · +%d per move · +%d per Sell the Brand"):format(
			streak, rewards[math.min(streak + 1, #rewards)], Constants.CREDITS_PER_MOVE, Constants.CREDITS_PER_REBIRTH))
	for _, pack in ipairs(Constants.CREDIT_PACKS) do
		m.actionRow(nextOrder(), pack.name, ("+%d Credits"):format(pack.credits), "Buy with Robux", "Success", function()
			Purchases.PromptProduct(pack.id)
		end)
	end

	-- Loans
	local loan = data.loan or { size = "", owed = 0, borrowed = 0 }
	m.section(nextOrder(), ("LOANS  ·  %d%% FEE  ·  REPAID FROM %d%% OF EACH VAN PAYOUT  ·  ONE AT A TIME"):format(Constants.LOAN_FEE * 100, Constants.LOAN_REPAY_SHARE * 100))
	if loan.owed > 0 then
		m.actionRow(nextOrder(), ("%s loan open"):format(loan.size),
			("Borrowed %s · %s left to repay · Sell the Brand is blocked until it's paid"):format(Format.Money(loan.borrowed), Format.Money(loan.owed)),
			("Repay now · %s"):format(Format.Money(math.min(data.cash, loan.owed))), if data.cash > 0 then "Primary" else "Disabled", function()
				Remotes.RepayLoan:FireServer()
			end)
	end
	for _, def in ipairs(Constants.LOANS) do
		local amount = Economy.LoanAmount(data, def)
		local detail = ("%d min of income: %s now · repay %s"):format(def.minutes, Format.Money(amount), Format.Money(amount * (1 + Constants.LOAN_FEE)))
		if data.facilityTier < def.tier then
			m.actionRow(nextOrder(), def.size .. " loan", detail, ("Needs %s"):format(Constants.TIER_NAMES[def.tier]), "Disabled")
		elseif not (data.loanUnlocks and data.loanUnlocks[def.size]) then
			m.actionRow(nextOrder(), def.size .. " loan", detail, ("Unlock · %d Credits"):format(def.unlockCredits), if credits >= def.unlockCredits then "Primary" else "Disabled", function()
				Remotes.UnlockLoan:FireServer(def.size)
			end)
		elseif loan.owed > 0 then
			m.actionRow(nextOrder(), def.size .. " loan", detail, "Repay current loan first", "Disabled")
		else
			-- Two clicks: borrowing is a commitment
			local card = m.actionRow(nextOrder(), def.size .. " loan", detail)
			local b = m.confirm(card, "Borrow " .. Format.Money(amount), ("Confirm? Repay %s"):format(Format.Money(amount * (1 + Constants.LOAN_FEE))),
				"Success", UDim2.new(0, 190, 0, 32), function()
					Remotes.TakeLoan:FireServer(def.size)
				end)
			b.AnchorPoint = Vector2.new(1, 0.5)
			b.Position = UDim2.new(1, 0, 0.5, 0)
			b.TextSize = 13
		end
	end

	-- Brand sign styles
	m.section(nextOrder(), "BRAND SIGN STYLES  ·  FACILITY SIGN AND VAN")
	for i, style in ipairs(Constants.SIGN_STYLES) do
		local owned = i == 1 or (data.unlockedSignStyles and data.unlockedSignStyles[tostring(i)])
		local inUse = (data.signStyle or 1) == i
		local card = m.actionRow(nextOrder(), style.name, if owned then "Owned" else ("%d Credits"):format(style.credits),
			if inUse then "In use" elseif owned then "Use" else ("Buy · %d Credits"):format(style.credits),
			if inUse then "Disabled" elseif owned or credits >= style.credits then "Primary" else "Disabled",
			function()
				if not inUse then Remotes.SetSignStyle:FireServer(i) end
			end)
		-- Preview swatch
		local swatch = Theme.Label(card, data.brandName ~= "" and data.brandName or "Your Brand", "Title", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -200, 0.5, 0),
			Size = UDim2.new(0, 140, 0, 30),
			BackgroundTransparency = 0,
			BackgroundColor3 = style.back,
			TextColor3 = style.text,
			Font = Enum.Font[style.font],
			TextScaled = true,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		Theme.Corner(swatch, 6)
	end

	-- Premium decor
	m.section(nextOrder(), "PREMIUM DECOR  ·  UNLOCK ONCE, PLACE IN BUILD MODE")
	local decorIds = {}
	for itemId, def in pairs(DecorCatalog) do
		if def.premium and def.credits then table.insert(decorIds, itemId) end
	end
	table.sort(decorIds, function(a, b) return DecorCatalog[a].credits < DecorCatalog[b].credits end)
	for _, itemId in ipairs(decorIds) do
		local def = DecorCatalog[itemId]
		local owned = data.gamepasses.PremiumDecor or (data.unlockedDecor and data.unlockedDecor[itemId])
		m.actionRow(nextOrder(), def.name, ("+%d appeal"):format(def.appeal or 0),
			if owned then "Unlocked" else ("Unlock · %d Credits"):format(def.credits),
			if owned then "Disabled" elseif credits >= def.credits then "Primary" else "Disabled",
			function()
				if not owned then Remotes.UnlockDecor:FireServer(itemId) end
			end)
	end

	-- Robux: gamepasses and boosts
	m.section(nextOrder(), "GAMEPASSES")
	for _, pass in ipairs(Purchases.GAMEPASSES) do
		local owned = data.gamepasses[pass.key]
		m.actionRow(nextOrder(), pass.name, pass.text, if owned then "Owned" else "Buy with Robux", if owned then "Disabled" else "Success", function()
			if not owned then Purchases.PromptPass(pass.id) end
		end)
	end
	m.section(nextOrder(), "BOOSTS")
	for _, product in ipairs(Purchases.PRODUCTS) do
		m.actionRow(nextOrder(), product.name, product.text, "Buy with Robux", "Success", function()
			Purchases.PromptProduct(product.id)
		end)
	end
end

local function render()
	local data = ClientState.data
	if not m.isOpen() or not data then return end
	local scroll = m.content.CanvasPosition
	m.clear()
	renderStore(data)
	m.content.CanvasPosition = scroll
end

UIEvents.OpenStore.Event:Connect(function()
	m.setOpen(true)
	render()
end)

ClientState.Changed.Event:Connect(function()
	if m.isOpen() and not m.armed() then render() end
end)

Remotes.ActionResult.OnClientEvent:Connect(function(action, ok, value)
	if not ok then return end
	if action == "TakeLoan" then
		Toast.Show(("Loan taken · +%s cash"):format(Format.Money(value or 0)))
	elseif action == "RepayLoan" then
		Toast.Show("Loan repayment made")
	elseif action == "UnlockLoan" then
		Toast.Show("Loan unlocked")
	elseif action == "UnlockDecor" then
		Toast.Show("Unlocked — place it from Build > Decor")
	elseif action == "SetSignStyle" then
		Toast.Show("Sign style updated")
	end
end)
