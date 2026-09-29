-- Client-side signals between UI scripts
local UIEvents = {}
UIEvents.OpenStore = Instance.new("BindableEvent") -- Phone → Store app
UIEvents.SkipTutorial = Instance.new("BindableEvent") -- Settings or the tip card: skip the tutorial
return UIEvents
