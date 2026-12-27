-- ModuleScript: ReplicatedStorage/JayModules/RacVolleyball/VolleyballModel
-- Standalone builder for the white/yellow/blue paneled Volleyball Model.
-- Safe for ViewportFrame icons (chest reel, hotbar), held props, projectiles, and dropped items.
-- Signature: VolleyballModel.Build() -> Model (with PrimaryPart = Handle, centered at origin, ~1.18 studs diameter).
-- Hard rules: zero Light, zero Neon, zero BillboardGui, CastShadow = false, no "door" in any name.

local VolleyballModel = {}

local function makePart(name, size, color, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = false
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.CastShadow = false
	p.Parent = parent
	return p
end

local function weldPart(base, other, offset)
	other.CFrame = base.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Name = "PanelWeld"
	w.Part0 = base
	w.Part1 = other
	w.Parent = other
end

function VolleyballModel.Build()
	local model = Instance.new("Model")
	model.Name = "Volleyball"

	local white = Color3.fromRGB(242, 240, 234)
	local blue = Color3.fromRGB(34, 92, 184)
	local yellow = Color3.fromRGB(236, 194, 42)

	local handle = makePart("Handle", Vector3.new(1.15, 1.15, 1.15), white, model)
	handle.Shape = Enum.PartType.Ball
	handle.CFrame = CFrame.new(0, 0, 0)

	local function addPanel(name, size, color, cf)
		local p = makePart(name, size, color, model)
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
		weldPart(handle, p, cf)
	end

	addPanel("PanelBlue", Vector3.new(1.175, 0.44, 1.175), blue, CFrame.Angles(math.rad(18), 0, math.rad(12)))
	addPanel("PanelYellow", Vector3.new(0.44, 1.175, 1.175), yellow, CFrame.Angles(0, math.rad(22), math.rad(-14)))
	addPanel("PanelBlueCross", Vector3.new(1.17, 1.17, 0.36), blue, CFrame.Angles(math.rad(-20), math.rad(15), 0))

	model.PrimaryPart = handle
	return model
end

return VolleyballModel
