-- Loans: unlocked once per size with Credits; one open at a time. Borrow = minutes of
-- current income (at least LOAN_MIN_AMOUNT); owe amount × (1 + LOAN_FEE). Repaid
-- automatically from LOAN_REPAY_SHARE of every van payout (PayoutService), or early
-- from cash. Sell the Brand is blocked while a loan is open. Loaned money is plain cash.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local DataService = require(script.Parent.DataService)

local LoanService = {}

local function option(size)
	for _, def in ipairs(Constants.LOANS) do
		if def.size == size then return def end
	end
	return nil
end

function LoanService.Unlock(player, size)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local def = option(size)
	if not def then return false, "invalid_loan" end
	if data.loanUnlocks[size] then return false, "already_owned" end
	if data.credits < def.unlockCredits then return false, "not_enough_credits" end
	data.credits -= def.unlockCredits
	data.loanUnlocks[size] = true
	DataService.Sync(player)
	return true
end

function LoanService.Take(player, size)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local def = option(size)
	if not def then return false, "invalid_loan" end
	if not data.loanUnlocks[size] then return false, "loan_locked" end
	if data.facilityTier < def.tier then return false, "tier_locked" end
	if data.loan.owed > 0 then return false, "loan_open" end
	local amount = Economy.LoanAmount(data, def)
	data.cash += amount
	data.loan = { size = size, owed = amount * (1 + Constants.LOAN_FEE), borrowed = amount }
	DataService.Sync(player)
	return true, amount
end

-- Pays the loan off from cash (all of it, or as much cash as there is)
function LoanService.RepayNow(player)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	if data.loan.owed <= 0 then return false, "no_loan" end
	local pay = math.min(data.cash, data.loan.owed)
	if pay <= 0 then return false, "insufficient_funds" end
	data.cash -= pay
	data.loan.owed -= pay
	if data.loan.owed < 0.01 then data.loan = { size = "", owed = 0, borrowed = 0 } end
	DataService.Sync(player)
	return true
end

-- Called by PayoutService for each van payout: takes the repayment share, returns what's left
function LoanService.TakeRepayment(data, amount)
	if data.loan.owed <= 0 or amount <= 0 then return amount, 0 end
	local repay = math.min(data.loan.owed, amount * Constants.LOAN_REPAY_SHARE)
	data.loan.owed -= repay
	if data.loan.owed < 0.01 then data.loan = { size = "", owed = 0, borrowed = 0 } end
	return amount - repay, repay
end

return LoanService
