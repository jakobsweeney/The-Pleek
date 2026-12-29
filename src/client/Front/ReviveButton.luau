--!strict
-- ReviveButton

--[=[
	Offers a caught player to buy their way back into the round. The server decides
	who may (Player.CanRevive) and does the reviving.
]=]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage.Util.Debug).Log
local RoundConfig = require(ReplicatedStorage.Configs.Round)

local logger = Log:ForContext("ReviveButton")

local player = Players.LocalPlayer
local productId = RoundConfig.ReviveProductId

local function createButton(): (ScreenGui, TextButton)
	local screen = Instance.new("ScreenGui")
	screen.Name = "ReviveButton"
	screen.ResetOnSpawn = false
	screen.Enabled = false

	local button = Instance.new("TextButton")
	button.Name = "Revive"
	button.AnchorPoint = Vector2.new(0.5, 1)
	button.Position = UDim2.new(0.5, 0, 0.85, 0)
	button.Size = UDim2.fromOffset(280, 64)
	button.BackgroundColor3 = Color3.new(0, 0, 0)
	button.BackgroundTransparency = 0.3
	button.Font = Enum.Font.SpecialElite
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextSize = 24
	button.Text = "Revive"
	button.Parent = screen

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button
	return screen, button
end

local function showPrice(button: TextButton)
	local success, result = pcall(function()
		return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product)
	end)
	if success and result.PriceInRobux then
		button.Text = `Revive ({result.PriceInRobux} Robux)`
	elseif not success then
		logger:Warn("Could not get the price of a revive: {Error}", tostring(result))
	end
end

if productId > 0 then
	local screen, button = createButton()

	local function update()
		-- One that is bought already is used without asking.
		screen.Enabled = player:GetAttribute("CanRevive") == true and (player:GetAttribute("Revives") or 0) == 0
	end

	button.Activated:Connect(function()
		MarketplaceService:PromptProductPurchase(player, productId)
	end)
	player:GetAttributeChangedSignal("CanRevive"):Connect(update)
	player:GetAttributeChangedSignal("Revives"):Connect(update)

	update()
	screen.Parent = player:WaitForChild("PlayerGui")
	task.spawn(showPrice, button)
end

return nil
