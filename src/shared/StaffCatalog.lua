-- Staff roles. Hired at an empty Desk's "Post Job" prompt (StaffService): the role's
-- tier, cash above the restock reserve, and the role's max. Each hire has a speed
-- (0.8–1.2) that scales their effect and wage (wagePerTick × speed). Wages are charged
-- every sell tick (5s) from pending first, then cash. Effects are applied in Economy.
return {
	CustomerService = {
		name = "Customer Service", order = 0, description = "Auto-accepts up to 3 Normal 3★+ orders per tick (never Rush, Bundle or Return)",
		hireCost = 2000, wagePerTick = 5, max = 2, unlockTier = 1,
	},
	Packer = {
		name = "Packer", order = 1, description = "−20% delivery time and −2s payout cycle",
		hireCost = 1000, wagePerTick = 2.5, max = 3, unlockTier = 1,
	},
	Marketer = {
		name = "Marketer", order = 2, description = "+15% sell rate on every product",
		hireCost = 1500, wagePerTick = 5, max = 3, unlockTier = 1,
	},
	Buyer = {
		name = "Buyer", order = 3, description = "Restocks products that run out (nothing on order)",
		hireCost = 20000, wagePerTick = 50, max = 1, unlockTier = 3,
	},
	Manager = {
		name = "Manager", order = 4, description = "+25% all revenue",
		hireCost = 150000, wagePerTick = 125, max = 1, unlockTier = 4,
	},
}
