-- Facility build grid. Cells are GRID_CELL_SIZE studs; x = column (0 = left),
-- z = row (0 = front, next to the Dock). Cell keys are "x,z" strings.
-- The Dock is DOCK_WIDTH cells centred on the front edge, just outside the grid (z = -1).
local Constants = require(script.Parent.Constants)

local Grid = {}
Grid.CELL = Constants.GRID_CELL_SIZE

-- Returns columns, rows for a tier
function Grid.Size(tier)
	local size = Constants.GRID_SIZES[tier] or Constants.GRID_SIZES[1]
	return size[1], size[2]
end

function Grid.Key(x, z)
	return x .. "," .. z
end

function Grid.Parse(key)
	if type(key) ~= "string" then return nil end
	local x, z = string.match(key, "^(%-?%d+),(%-?%d+)$")
	if not x then return nil end
	return tonumber(x), tonumber(z)
end

function Grid.InBounds(tier, x, z)
	local cols, rows = Grid.Size(tier)
	return x >= 0 and z >= 0 and x < cols and z < rows
end

-- Footprint { width, depth } in cells after `rotation` quarter turns (0–3)
function Grid.Dims(footprint, rotation)
	if rotation % 2 == 1 then
		return footprint[2], footprint[1]
	end
	return footprint[1], footprint[2]
end

-- Cells covered by an item anchored at its min corner (x, z)
function Grid.Cells(footprint, x, z, rotation)
	local w, d = Grid.Dims(footprint, rotation)
	local cells = {}
	for dx = 0, w - 1 do
		for dz = 0, d - 1 do
			table.insert(cells, { x + dx, z + dz })
		end
	end
	return cells
end

-- Dock cells (outside the grid, z = -1) and the first dock column
function Grid.DockCells(tier)
	local cols = Grid.Size(tier)
	local start = math.floor((cols - Constants.DOCK_WIDTH) / 2)
	local cells = {}
	for x = start, start + Constants.DOCK_WIDTH - 1 do
		table.insert(cells, { x, -1 })
	end
	return cells, start
end

-- Tiles a fresh facility starts with: START_CONCRETE_SHARE of cells at level 1, row by
-- row from the front; a partly filled row fills from the centre outward
function Grid.StartingTiles(tier)
	local cols, rows = Grid.Size(tier)
	local count = math.ceil(cols * rows * Constants.START_CONCRETE_SHARE)
	local order = {}
	for x = 0, cols - 1 do
		table.insert(order, x)
	end
	local centre = (cols - 1) / 2
	table.sort(order, function(a, b)
		local da, db = math.abs(a - centre), math.abs(b - centre)
		if da ~= db then return da < db end
		return a < b
	end)
	local tiles = {}
	local n = 0
	for z = 0, rows - 1 do
		for _, x in ipairs(order) do
			if n >= count then return tiles end
			tiles[Grid.Key(x, z)] = 1
			n += 1
		end
	end
	return tiles
end

-- World CFrame of the top-centre of an item's footprint on a BuildArea part
function Grid.FootprintCFrame(buildArea, tier, footprint, x, z, rotation)
	local cols, rows = Grid.Size(tier)
	local w, d = Grid.Dims(footprint, rotation)
	local localX = (x + w / 2) * Grid.CELL - cols * Grid.CELL / 2
	local localZ = (z + d / 2) * Grid.CELL - rows * Grid.CELL / 2
	return buildArea.CFrame * CFrame.new(localX, buildArea.Size.Y / 2, localZ) * CFrame.Angles(0, rotation * math.pi / 2, 0)
end

-- Cell under a world position on a BuildArea (may be out of bounds)
function Grid.CellAt(buildArea, tier, worldPosition)
	local cols, rows = Grid.Size(tier)
	local p = buildArea.CFrame:PointToObjectSpace(worldPosition)
	local x = math.floor((p.X + cols * Grid.CELL / 2) / Grid.CELL)
	local z = math.floor((p.Z + rows * Grid.CELL / 2) / Grid.CELL)
	return x, z
end

return Grid
