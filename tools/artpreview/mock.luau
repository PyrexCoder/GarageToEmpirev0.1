--!nocheck
-- Minimal Roblox stand-ins so the art builders (src/server/Art) run in the plain `luau`
-- CLI. Only what the builders use: Vector3, CFrame, Color3, Enum, UDim2, Instance trees.
-- run.py prepends this file, then the module sources, then a driver that prints JSON.

local function V(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, Vector3mt) end
Vector3mt = {}
Vector3mt.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end
	if k == "Unit" then local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z); return V(v.X / m, v.Y / m, v.Z / m) end
	if k == "Cross" then return function(a, b) return V(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end end
	if k == "Dot" then return function(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end end
	if k == "Lerp" then return function(a, b, t) return a + (b - a) * t end end
	return nil
end
Vector3mt.__add = function(a, b) return V(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
Vector3mt.__sub = function(a, b) return V(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
Vector3mt.__unm = function(a) return V(-a.X, -a.Y, -a.Z) end
Vector3mt.__mul = function(a, b)
	if type(a) == "number" then return V(a * b.X, a * b.Y, a * b.Z) end
	if type(b) == "number" then return V(a.X * b, a.Y * b, a.Z * b) end
	return V(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
Vector3mt.__div = function(a, b)
	if type(b) == "number" then return V(a.X / b, a.Y / b, a.Z / b) end
	return V(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
Vector3 = { new = V, zero = V(0, 0, 0), one = V(1, 1, 1), xAxis = V(1, 0, 0), yAxis = V(0, 1, 0), zAxis = V(0, 0, 1) }
Vector2 = { new = function(x, y) return { X = x or 0, Y = y or 0 } end, zero = { X = 0, Y = 0 } }

-- CFrame: position p + rotation r (row-major 3×3; columns are right, up, back)
local CFmt = {}
local function CF(p, r) return setmetatable({ p = p, r = r }, CFmt) end
local I = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
local function mulR(a, b)
	local o = {}
	for i = 0, 2 do
		for j = 0, 2 do
			o[i * 3 + j + 1] = a[i * 3 + 1] * b[j + 1] + a[i * 3 + 2] * b[3 + j + 1] + a[i * 3 + 3] * b[6 + j + 1]
		end
	end
	return o
end
local function rotV(r, v)
	return V(r[1] * v.X + r[2] * v.Y + r[3] * v.Z, r[4] * v.X + r[5] * v.Y + r[6] * v.Z, r[7] * v.X + r[8] * v.Y + r[9] * v.Z)
end
local function transpose(r) return { r[1], r[4], r[7], r[2], r[5], r[8], r[3], r[6], r[9] } end
CFmt.__index = function(c, k)
	if k == "Position" then return c.p end
	if k == "X" then return c.p.X end
	if k == "Y" then return c.p.Y end
	if k == "Z" then return c.p.Z end
	if k == "RightVector" then return V(c.r[1], c.r[4], c.r[7]) end
	if k == "UpVector" then return V(c.r[2], c.r[5], c.r[8]) end
	if k == "LookVector" then return V(-c.r[3], -c.r[6], -c.r[9]) end
	if k == "Rotation" then return CF(V(0, 0, 0), c.r) end
	if k == "Inverse" then return function(s) local rt = transpose(s.r); return CF(-rotV(rt, s.p), rt) end end
	if k == "PointToObjectSpace" then return function(s, v) local rt = transpose(s.r); return rotV(rt, v - s.p) end end
	if k == "PointToWorldSpace" then return function(s, v) return s.p + rotV(s.r, v) end end
	if k == "VectorToWorldSpace" then return function(s, v) return rotV(s.r, v) end end
	if k == "Lerp" then return function(a, b, t) return CF(a.p + (b.p - a.p) * t, a.r) end end
	return nil
end
CFmt.__mul = function(a, b)
	if getmetatable(b) == CFmt then return CF(a.p + rotV(a.r, b.p), mulR(a.r, b.r)) end
	return a.p + rotV(a.r, b)
end
CFmt.__add = function(a, v) return CF(a.p + v, a.r) end
CFmt.__sub = function(a, v) return CF(a.p - v, a.r) end
local function rx(a) local c, s = math.cos(a), math.sin(a); return { 1, 0, 0, 0, c, -s, 0, s, c } end
local function ry(a) local c, s = math.cos(a), math.sin(a); return { c, 0, s, 0, 1, 0, -s, 0, c } end
local function rz(a) local c, s = math.cos(a), math.sin(a); return { c, -s, 0, s, c, 0, 0, 0, 1 } end
CFrame = {}
function CFrame.new(x, y, z, ...)
	if x == nil then return CF(V(0, 0, 0), I) end
	if type(x) == "table" then return CF(x, I) end
	local rest = { ... }
	if #rest == 9 then return CF(V(x, y, z), rest) end
	return CF(V(x, y, z), I)
end
function CFrame.Angles(a, b, c) return CF(V(0, 0, 0), mulR(mulR(rx(a), ry(b)), rz(c))) end
CFrame.fromEulerAnglesXYZ = CFrame.Angles
function CFrame.fromEulerAnglesYXZ(a, b, c) return CF(V(0, 0, 0), mulR(mulR(ry(b), rx(a)), rz(c))) end
function CFrame.fromOrientation(a, b, c) return CFrame.fromEulerAnglesYXZ(a, b, c) end
function CFrame.lookAt(at, target, up)
	up = up or V(0, 1, 0)
	local look = (target - at).Unit
	if math.abs(look:Dot(up)) > 0.999 then up = V(0, 0, 1) end
	local right = look:Cross(up).Unit
	local up2 = right:Cross(look)
	return CF(at, { right.X, up2.X, -look.X, right.Y, up2.Y, -look.Y, right.Z, up2.Z, -look.Z })
end
CFrame.identity = CF(V(0, 0, 0), I)

Color3 = {}
local C3mt = {}
C3mt.__index = function(c, k)
	if k == "Lerp" then return function(a, b, t) return setmetatable({ R = a.R + (b.R - a.R) * t, G = a.G + (b.G - a.G) * t, B = a.B + (b.B - a.B) * t }, C3mt) end end
	return nil
end
function Color3.new(r, g, b) return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, C3mt) end
function Color3.fromRGB(r, g, b) return Color3.new(r / 255, g / 255, b / 255) end

-- Enum.X.Y → "X.Y"
Enum = setmetatable({}, { __index = function(_, group)
	return setmetatable({}, { __index = function(_, item) return { Name = item, EnumType = group, _enum = group .. "." .. item } end })
end })

UDim = { new = function(s, o) return { Scale = s, Offset = o } end }
UDim2 = { new = function(...) return { ... } end, fromScale = function(...) return { ... } end, fromOffset = function(...) return { ... } end }

-- Instances ---------------------------------------------------------------------------
local PART_CLASSES = { Part = true, WedgePart = true, CornerWedgePart = true, Seat = true, TrussPart = true }
local Inst = {}
Inst.__index = function(o, k)
	local raw = rawget(o, "_props")[k]
	if raw ~= nil then return raw end
	if Inst[k] then return Inst[k] end
	if k == "Parent" then return rawget(o, "_parent") end
	for _, c in ipairs(rawget(o, "_children")) do if c.Name == k then return c end end
	return nil
end
Inst.__newindex = function(o, k, v)
	if k == "Parent" then
		local old = rawget(o, "_parent")
		if old then
			for i, c in ipairs(old._children) do if c == o then table.remove(old._children, i) break end end
		end
		rawset(o, "_parent", v)
		if v then table.insert(v._children, o) end
		return
	end
	rawget(o, "_props")[k] = v
end
function Inst.IsA(o, class)
	if class == "BasePart" then return PART_CLASSES[o.ClassName] == true end
	if class == "Instance" then return true end
	return o.ClassName == class
end
function Inst.GetChildren(o) return table.clone(o._children) end
function Inst.GetDescendants(o)
	local out = {}
	local function walk(n) for _, c in ipairs(n._children) do table.insert(out, c); walk(c) end end
	walk(o)
	return out
end
function Inst.FindFirstChild(o, name, recursive)
	for _, c in ipairs(o._children) do if c.Name == name then return c end end
	if recursive then
		for _, c in ipairs(o._children) do local f = c:FindFirstChild(name, true); if f then return f end end
	end
	return nil
end
function Inst.FindFirstChildWhichIsA(o, class, recursive)
	for _, c in ipairs(recursive and o:GetDescendants() or o._children) do if c:IsA(class) then return c end end
	return nil
end
function Inst.SetAttribute(o, k, v) o._attrs[k] = v end
function Inst.GetAttribute(o, k) return o._attrs[k] end
function Inst.Destroy(o) o.Parent = nil end
function Inst.GetPivot(o) return o._props.WorldPivot or CFrame.new() end

Instance = {}
function Instance.new(class, parent)
	local o = setmetatable({ _props = { ClassName = class, Name = class }, _children = {}, _attrs = {} }, Inst)
	rawset(o, "_parent", nil)
	if PART_CLASSES[class] then
		o.Size = V(4, 1, 2); o.CFrame = CFrame.new(); o.Color = Color3.fromRGB(163, 162, 165)
		o.Transparency = 0; o.Material = Enum.Material.Plastic; o.Shape = Enum.PartType.Block
		o.CanCollide = true; o.CanQuery = true; o.PivotOffset = CFrame.new()
	end
	if parent then o.Parent = parent end
	return o
end

game = { GetService = function(_, name) return { Name = name } end }

-- Export -------------------------------------------------------------------------------
local function enumName(e) return type(e) == "table" and e.Name or tostring(e) end
local function num(x) return string.format("%.4f", x) end
function ExportModel(model)
	local parts = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local cf, s, c = d.CFrame, d.Size, d.Color
			local r = cf.r
			table.insert(parts, string.format(
				'{"name":"%s","class":"%s","shape":"%s","material":"%s","size":[%s,%s,%s],"pos":[%s,%s,%s],"rot":[%s],"color":[%s,%s,%s],"t":%s,"collide":%s}',
				d.Name, d.ClassName, enumName(d.Shape), enumName(d.Material), num(s.X), num(s.Y), num(s.Z),
				num(cf.p.X), num(cf.p.Y), num(cf.p.Z),
				table.concat({ num(r[1]), num(r[2]), num(r[3]), num(r[4]), num(r[5]), num(r[6]), num(r[7]), num(r[8]), num(r[9]) }, ","),
				num(c.R), num(c.G), num(c.B), num(d.Transparency or 0), tostring(d.CanCollide)))
		end
	end
	local extras = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d.ClassName == "Attachment" then
			local p = d.Parent and d.Parent.CFrame and (d.Parent.CFrame * (d.CFrame or CFrame.new())).p or V()
			table.insert(extras, string.format('{"name":"%s","pos":[%s,%s,%s]}', d.Name, num(p.X), num(p.Y), num(p.Z)))
		end
	end
	-- Roblox's real pivot: PrimaryPart.CFrame * PivotOffset when there's a PrimaryPart (WorldPivot is ignored)
	local primary = model.PrimaryPart
	local pivot = if primary then primary.CFrame * primary.PivotOffset else (model.WorldPivot or CFrame.new())
	local look = pivot.LookVector
	return string.format('{"model":"%s","primary":"%s","pivot":[%s,%s,%s],"pivotLook":[%s,%s,%s],"parts":[%s],"attachments":[%s]}',
		model.Name, primary and primary.Name or "", num(pivot.p.X), num(pivot.p.Y), num(pivot.p.Z), num(look.X), num(look.Y), num(look.Z),
		table.concat(parts, ","), table.concat(extras, ","))
end

-- require(script.Parent.X) / require(ReplicatedStorage.Shared.X): modules registered by run.py
__modules, __loaded = {}, {}
local Token = {}
Token.__index = function(t, k) return setmetatable({ _name = k }, Token) end
script = setmetatable({ _name = "script" }, Token)
local rawRequire = require
function require(token)
	local name = token._name
	if __loaded[name] == nil then
		assert(__modules[name], "mock require: no module " .. tostring(name))
		__loaded[name] = __modules[name]()
	end
	return __loaded[name]
end
local svc = game.GetService
game.GetService = function(self, name) return setmetatable({ _name = name }, Token) end
