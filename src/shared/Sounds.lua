-- Every sound effect in one place so they're easy to swap. All ids are free Roblox /
-- ProSoundEffects library audio (Creator Store, public). To change one, paste another
-- audio asset id; `volume` is its level before the player's Master × SFX settings.
--   layers = extra sounds played with it (e.g. coins under the big cha-ching)
--   pitch  = playback speed (1 = normal)
return {
	-- Payouts: the size is picked by how the payout compares to your recent average
	payoutSmall = { id = 9113728625, volume = 0.45 }, -- Cash Register 1 (short)
	payout = { id = 9113728042, volume = 0.6 }, -- Cash Register 1
	payoutBig = { id = 9113728195, volume = 0.8, layers = { "coins" } }, -- Cash Register 5
	coins = { id = 9113849375, volume = 0.5 }, -- Coins Or Keys Jingle 3

	orderDing = { id = 9126073001, volume = 0.35 }, -- Synth Sparkle Bell Ding
	phoneBuzz = { id = 17208361335, volume = 0.5 }, -- Roblox GUI - Notification High
	creatorGood = { id = 15675043410, volume = 0.6 }, -- Roblox_UI_Tonal_Stinger
	creatorBad = { id = 17208214688, volume = 0.6 }, -- Roblox GUI - Call Decline

	tierUp = { id = 12222253, volume = 0.7, layers = { "partyHorn" } }, -- victory.wav
	brandSold = { id = 12222253, volume = 0.7, layers = { "partyHorn", "applause" } },
	partyHorn = { id = 9117240379, volume = 0.4 }, -- Party Horn 4
	applause = { id = 9113137997, volume = 0.5 }, -- Applause Tight 1

	purchase = { id = 17208380755, volume = 0.5 }, -- Roblox GUI - Purchase
	buildPlace = { id = 9120880067, volume = 0.6 }, -- Wood Grab Muted Thuds 15
	buildSell = { id = 17208389987, volume = 0.5 }, -- Roblox GUI - Recycle
	error = { id = 9113085764, volume = 0.25 }, -- Alarm Buzzer 5

	-- Founder Perk rolodex (Dashboard): a soft click per flip, then a sting when a card lands
	perkTick = { id = 17208380755, volume = 0.18, pitch = 1.6 }, -- the purchase click, higher and quieter
	perkLand = { id = 9126073001, volume = 0.4 }, -- the order ding
	perkEpic = { id = 15675043410, volume = 0.6 }, -- the creator-good stinger
	perkLegendary = { id = 12222253, volume = 0.6, layers = { "coins", "partyHorn" } }, -- the fanfare
}
