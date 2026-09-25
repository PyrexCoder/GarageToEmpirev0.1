-- Keeps bottom-centre panels (Build, Staff) exclusive: opening one closes the others.
--   Panels.Opened(name)            -- call when your panel opens
--   Panels.OnOtherOpened(name, fn) -- fn() runs when a different panel opens
local Panels = {}
local signal = Instance.new("BindableEvent")

function Panels.Opened(name)
	signal:Fire(name)
end

function Panels.OnOtherOpened(name, callback)
	signal.Event:Connect(function(opened)
		if opened ~= name then callback() end
	end)
end

return Panels
