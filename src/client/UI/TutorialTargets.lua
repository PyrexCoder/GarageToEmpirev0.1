-- Marks a GuiObject the tutorial may point at (TutorialController reads these).
--   TutorialTargets.Tag(button, "PhoneButton")        -- a target
--   TutorialTargets.Tag(tab, "BuildTab_Floor", true)  -- skip = already selected, point further on
local CollectionService = game:GetService("CollectionService")

local TAG = "TutorialTarget"
local TutorialTargets = { TAG = TAG }

function TutorialTargets.Tag(object, name, skip)
	object:SetAttribute("Tutorial", name)
	object:SetAttribute("TutorialSkip", skip == true)
	if not CollectionService:HasTag(object, TAG) then CollectionService:AddTag(object, TAG) end
	return object
end

return TutorialTargets
