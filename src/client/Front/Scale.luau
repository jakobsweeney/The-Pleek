--!strict
-- Auto Scale

--[=[

	Handles the rescaling of UI based on the viewport size.

]=]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage.Packages
local Observers = require(Packages.Observers)

local CurrentCamera = workspace.CurrentCamera

type LayoutElement = UIGridStyleLayout | UIListLayout
local baseResolutions: { [UIScale]: Vector2 } = {}
local rescaleCons: { [LayoutElement]: RBXScriptConnection? } = {}

local function calcRealViewportSize(): Vector2
	local topInset, bottomInset = GuiService:GetGuiInset()
	return CurrentCamera.ViewportSize - topInset - bottomInset
end

local function rescale(uiScale: UIScale, baseResolution: Vector2, viewportSize: Vector2): ()
	baseResolution /= viewportSize
	uiScale.Scale = 1 / math.max(baseResolution.X, baseResolution.Y)
end

local function RescaleAll(): ()
	-- Update scalers
	local viewportSize = calcRealViewportSize()
	for uiScale, baseResolution in baseResolutions do
		rescale(uiScale, baseResolution, viewportSize)
	end
end

local function RegisterLayout(layout: LayoutElement): ()
	local referral = layout:FindFirstChild("Referral") :: ObjectValue
	if not referral then
		return
	end

	local uiScale = referral.Value :: UIScale
	local scrollingFrame = layout.Parent :: ScrollingFrame

	-- Future update
	local function update(): ()
		local contentSize = layout.AbsoluteContentSize
		contentSize /= uiScale.Scale
		scrollingFrame.CanvasSize = UDim2.fromOffset(contentSize.X, contentSize.Y)
	end
	rescaleCons[layout] = layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(update)

	-- Initial update
	update()
end

Observers.observeTag("AutoScale", function(inst: UIScale)
	local baseResolution = inst:GetAttribute("BaseSize") :: Vector2
	assert(typeof(baseResolution) == "Vector2", `Invalid base resolution ({inst:GetFullName()})`)
	baseResolutions[inst] = baseResolution

	-- Initial rescale
	rescale(inst, baseResolutions[inst], calcRealViewportSize())

	return function()
		baseResolutions[inst] = nil
	end
end)
Observers.observeTag("AutoScaleLayout", function(inst: UIGridStyleLayout | UIListLayout)
	RegisterLayout(inst)
	return function()
		local con = rescaleCons[inst]
		if con then
			con:Disconnect()
			rescaleCons[inst] = nil
		end
	end
end)

CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(RescaleAll)
RescaleAll()

return nil
