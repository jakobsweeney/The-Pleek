--!strict
-- RageView

--[=[
	What players see while the Pleek is enraged: red, with dark edges that beat like a
	heart, and a shaking camera. Players who asked Roblox for less motion do not get
	the shaking.
]=]

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")

export type RageView = {
	-- 0 is calm, 1 is fully enraged.
	Strength: number,
	Screen: ScreenGui,
	Edges: { Frame },
	Color: ColorCorrectionEffect,
}

-- Seconds to come and go.
local FADE_TIME = 1.2

local TINT = Color3.fromRGB(255, 120, 105)
local CONTRAST = 0.15
local EDGE_COLOR = Color3.fromRGB(45, 0, 0)
-- How much of the screen the edges cover, from each side.
local EDGE_WIDTH = 0.4
local EDGE_TRANSPARENCY = 0.05
-- Beats per second, and how much lighter the edges get between them.
local BEAT_SPEED = 1.8
local BEAT_DEPTH = 0.3

local SHAKE_ANGLE = math.rad(1.4)
-- Studs.
local SHAKE_MOVE = 0.06
local SHAKE_SPEED = 11

local RageView = {}

local function createEdge(screen: ScreenGui, size: UDim2, position: UDim2, rotation: number): Frame
	local edge = Instance.new("Frame")
	edge.BackgroundColor3 = EDGE_COLOR
	edge.BackgroundTransparency = 1
	edge.BorderSizePixel = 0
	edge.Size = size
	edge.Position = position

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.5, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = edge
	edge.Parent = screen
	return edge
end

function RageView.Create(): RageView
	local screen = Instance.new("ScreenGui")
	screen.Name = "RageView"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	-- Behind the other screens.
	screen.DisplayOrder = -10
	screen.Enabled = false

	local wide, high = UDim2.fromScale(EDGE_WIDTH, 1), UDim2.fromScale(1, EDGE_WIDTH)
	local edges = {
		createEdge(screen, wide, UDim2.fromScale(0, 0), 0),
		createEdge(screen, wide, UDim2.fromScale(1 - EDGE_WIDTH, 0), 180),
		createEdge(screen, high, UDim2.fromScale(0, 0), 90),
		createEdge(screen, high, UDim2.fromScale(0, 1 - EDGE_WIDTH), 270),
	}
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local color = Instance.new("ColorCorrectionEffect")
	color.Name = "PleekRage"
	color.Enabled = false
	color.Parent = Lighting
	return { Strength = 0, Screen = screen, Edges = edges, Color = color }
end

function RageView.Destroy(rageView: RageView)
	rageView.Screen:Destroy()
	rageView.Color:Destroy()
end

--[=[
	Call this every frame.

	@return CFrame -- The shaking, to put on top of the camera.
]=]
function RageView.Update(rageView: RageView, isEnraged: boolean, dt: number): CFrame
	local change = dt / FADE_TIME
	local strength = math.clamp(rageView.Strength + (if isEnraged then change else -change), 0, 1)
	rageView.Strength = strength
	rageView.Screen.Enabled = strength > 0
	rageView.Color.Enabled = strength > 0
	if strength == 0 then
		return CFrame.identity
	end

	local now = os.clock()
	-- Short beats with calm in between.
	local beat = math.abs(math.sin(now * BEAT_SPEED * math.pi)) ^ 3
	local transparency = EDGE_TRANSPARENCY + BEAT_DEPTH * (1 - beat)
	for _, edge in rageView.Edges do
		edge.BackgroundTransparency = 1 - (1 - transparency) * strength
	end
	rageView.Color.TintColor = Color3.new(1, 1, 1):Lerp(TINT, strength)
	rageView.Color.Contrast = CONTRAST * strength

	if GuiService.ReducedMotionEnabled then
		return CFrame.identity
	end
	-- Smooth noise, so it trembles instead of jumping around.
	local function shake(seed: number): number
		return math.noise(now * SHAKE_SPEED, seed) * strength
	end
	return CFrame.new(shake(10) * SHAKE_MOVE, shake(20) * SHAKE_MOVE, 0)
		* CFrame.Angles(shake(30) * SHAKE_ANGLE, shake(40) * SHAKE_ANGLE, shake(50) * SHAKE_ANGLE)
end

return table.freeze(RageView)
