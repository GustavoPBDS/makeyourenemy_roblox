-- Boss health bar (top center) with each player's share of the damage.
-- Display only: health comes from the replicated Humanoid and the shares from the
-- "Shares" attribute the server writes on the boss model (the values used for drops).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("GameConfig"))
local Theme = require(script.Parent.Theme)

local MIN_SHARE = GameConfig.Arena.RewardMinShare
local MAX_LISTED = 4 -- other players shown; the local player is always shown
local WIDTH_SCALE = 0.4
local MAX_WIDTH = 420
local TOP = 8
local BAR_HEIGHT = 18
local FILL_COLOR = Color3.fromRGB(196, 44, 52)
local GHOST_COLOR = Color3.fromRGB(255, 190, 170)
local TRACK_COLOR = Color3.fromRGB(46, 16, 22)
local FILL_TIME = 0.2
local GHOST_DELAY = 0.15
local GHOST_TIME = 0.5

local BossBar = {}
BossBar.HEIGHT = 74 -- space the bar takes below TOP (used to move the toast out of the way)

-- 950 -> "950", 675000 -> "675K", 1250000 -> "1.3M"
local function compact(value: number): string
	local n = math.floor(value + 0.5)
	local scaled, suffix
	if n >= 1e6 then
		scaled, suffix = n / 1e6, "M"
	elseif n >= 1e3 then
		scaled, suffix = n / 1e3, "K"
	else
		return tostring(n)
	end
	return (string.gsub(string.format("%.1f", scaled), "%.0$", "")) .. suffix
end

local function escape(text: string): string
	return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function hex(color: Color3): string
	return "#" .. color:ToHex()
end

function BossBar.new(gui: ScreenGui)
	local self = {}
	local localPlayer = Players.LocalPlayer
	local connections: { RBXScriptConnection } = {}
	local model: Model? = nil
	local humanoid: Humanoid? = nil

	local root = Instance.new("Frame")
	root.Name = "BossBar"
	root.AnchorPoint = Vector2.new(0.5, 0)
	root.Position = UDim2.new(0.5, 0, 0, TOP)
	root.Size = UDim2.new(WIDTH_SCALE, 0, 0, BossBar.HEIGHT)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(MAX_WIDTH, math.huge)
	limit.MinSize = Vector2.new(200, 0)
	limit.Parent = root

	local nameLabel = Theme.text(root, { Size = UDim2.new(1, 0, 0, 18), Font = Theme.TitleFont, MaxSize = 15 })
	local nameStroke = Theme.stroke(nameLabel, Theme.Background, 2)
	nameStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual

	local track = Instance.new("Frame")
	track.Position = UDim2.fromOffset(0, 20)
	track.Size = UDim2.new(1, 0, 0, BAR_HEIGHT)
	track.BackgroundColor3 = TRACK_COLOR
	track.ClipsDescendants = true
	track.Parent = root
	Theme.corner(track, BAR_HEIGHT / 2)
	Theme.stroke(track, Theme.Background, 2)

	local ghost = Instance.new("Frame") -- trails behind the fill when health drops
	ghost.Size = UDim2.fromScale(1, 1)
	ghost.BackgroundColor3 = GHOST_COLOR
	ghost.BorderSizePixel = 0
	ghost.Parent = track
	Theme.corner(ghost, BAR_HEIGHT / 2)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = FILL_COLOR
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	fill.Parent = track
	Theme.corner(fill, BAR_HEIGHT / 2)
	local healthLabel = Theme.text(track, { MaxSize = 13 })
	healthLabel.ZIndex = 3

	local sharesLabel = Theme.text(root, {
		Position = UDim2.fromOffset(0, 20 + BAR_HEIGHT + 4),
		Size = UDim2.new(1, 0, 0, BossBar.HEIGHT - (20 + BAR_HEIGHT + 4)),
		Color = Theme.Muted,
		MaxSize = 13,
	})
	sharesLabel.RichText = true
	sharesLabel.TextYAlignment = Enum.TextYAlignment.Top
	local sharesStroke = Theme.stroke(sharesLabel, Theme.Background, 1.5)
	sharesStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual

	local function refreshHealth(animate: boolean)
		if not humanoid then
			return
		end
		local maxHealth = math.max(humanoid.MaxHealth, 1)
		local fraction = math.clamp(humanoid.Health / maxHealth, 0, 1)
		healthLabel.Text = `{compact(humanoid.Health)} / {compact(maxHealth)}`
		local size = UDim2.fromScale(fraction, 1)
		if animate then
			TweenService:Create(fill, TweenInfo.new(FILL_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = size }):Play()
			TweenService:Create(ghost, TweenInfo.new(GHOST_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, GHOST_DELAY), { Size = size }):Play()
		else
			fill.Size = size
			ghost.Size = size
		end
	end

	local function refreshShares()
		local shares: { [number]: number } = {}
		local text = model and model:GetAttribute("Shares")
		if type(text) == "string" then
			for userId, share in string.gmatch(text, "(%d+):([%d%.]+)") do
				shares[tonumber(userId) :: number] = tonumber(share) or 0
			end
		end

		-- Players currently in the server, highest share first.
		local entries = {}
		for userId, share in shares do
			local player = Players:GetPlayerByUserId(userId)
			if player and player ~= localPlayer then
				table.insert(entries, { name = player.DisplayName, share = share })
			end
		end
		table.sort(entries, function(a, b)
			return a.share > b.share
		end)
		local hidden = math.max(0, #entries - MAX_LISTED)
		local pieces = {}
		local function add(name: string, share: number, isLocal: boolean)
			local color = if share >= MIN_SHARE then Theme.Gold else Theme.Muted
			local label = `<font color="{hex(color)}">{escape(name)} {math.floor(share * 100 + 0.5)}%</font>`
			table.insert(pieces, if isLocal then `<b>{label}</b>` else label)
		end
		add("You", shares[localPlayer.UserId] or 0, true)
		for index = 1, math.min(#entries, MAX_LISTED) do
			add(entries[index].name, entries[index].share, false)
		end
		if hidden > 0 then
			table.insert(pieces, `+{hidden}`)
		end
		sharesLabel.Text = table.concat(pieces, "   ")
	end

	function self.hide()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		model = nil
		humanoid = nil
		root.Visible = false
	end

	-- Shows the bar for this boss model (replaces any previous one).
	function self.show(bossModel: Model)
		self.hide()
		local bossHumanoid = bossModel:FindFirstChildOfClass("Humanoid")
		if not bossHumanoid then
			return
		end
		model = bossModel
		humanoid = bossHumanoid
		nameLabel.Text = bossHumanoid.DisplayName
		table.insert(connections, bossHumanoid.HealthChanged:Connect(function()
			refreshHealth(true)
		end))
		table.insert(connections, bossHumanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
			refreshHealth(true)
		end))
		table.insert(connections, bossModel:GetAttributeChangedSignal("Shares"):Connect(refreshShares))
		refreshHealth(false)
		refreshShares()
		root.Visible = true
	end

	function self.isShowing(bossModel: Model?): boolean
		return model == bossModel
	end

	return self
end

return BossBar
