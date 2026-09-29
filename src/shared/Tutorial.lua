-- Guided first five minutes. data.tutorialStep: 1..#Steps = that step is active,
-- Tutorial.DONE = finished or skipped. Old saves start at DONE; fresh saves at 1.
-- The server advances the step when the action happens (TutorialService); the client
-- (TutorialController) shows the card and points at the thing to click.
--   text    = what to do (shown big). {press} / {click} become "press E" / "tap the prompt" etc.
--   textAlt = step 6 before an empty Shelf exists
--   tip     = one-line hustle tip
--   doneText = shown briefly after the step is done (step 3, while the cash counts up)
local Tutorial = {}

Tutorial.Steps = {
	{
		id = "restock",
		title = "Restock your shelf",
		text = "Walk to your Shelf (follow the arrow), {press}, then hit Restock.",
		tip = "No stock, no sales. Keep that shelf fed.",
	},
	{
		id = "order",
		title = "Take your first order",
		text = "Open the Phone, go to Orders and hit Accept.",
		tip = "Every brand starts with one sale.",
	},
	{
		id = "van",
		title = "Ship it",
		text = "Watch the van pick up your parcels at the Dock. The cash lands when it drives off.",
		doneText = "Paid. That's the loop: stock, sell, ship, repeat.",
		tip = "Money moves when the van moves.",
	},
	{
		id = "tile",
		title = "Grow the floor",
		text = "Open Build, go to Floor, pick Buy / upgrade tiles and {click} a faint tile.",
		tip = "More floor, better rating, more customers.",
	},
	{
		id = "dm",
		title = "Answer your first DM",
		text = "A creator slid into your DMs. Open the Phone, go to DMs and Accept or Decline.",
		tip = "Creators move product. Scammers ask for cash upfront.",
	},
	{
		id = "launch",
		title = "Launch product #2",
		textAlt = "Open Build, go to Stations, pick Shelf and {click} your floor to place it.",
		text = "Walk to your new Shelf, {press} and launch a product.",
		tip = "One product is a side hustle. Two is a business.",
	},
}

Tutorial.DONE = #Tutorial.Steps + 1
Tutorial.DONE_TEXT = "Tutorial done. You're in business. Now build the empire."
Tutorial.SKIP_TEXT = "Tutorial skipped. Replay it any time from Settings."

-- Stock a fresh save's Basic Tee starts with, so step 1's restock has room on the Shelf
Tutorial.START_STOCK = 8
-- The step 5 creator: always Small, never a scam, always posts
Tutorial.CREATOR_FOLLOWERS = { 4000, 15000 }
Tutorial.OFFER_SECONDS = 300 -- the tutorial DM stays up this long (re-sent if it expires)

function Tutorial.Active(data)
	local step = data and data.tutorialStep
	return type(step) == "number" and step >= 1 and step < Tutorial.DONE
end

return Tutorial
