-- PROVISIONAL progression display: level, stage, XP bar and a toggle for the
-- seven final stats. Display only: every value is a Player attribute written by
-- the server (ProgressionService: Level, Xp, XpNeeded, Stage;
-- PlayerStatsService: Stat<Name>). To be replaced by the final interface.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerStats = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("PlayerStats"))
local ProgressionView = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ProgressionView"))
local Theme = require(script.Parent.Theme)

local LEFT, TOP = 12, 96 -- below the HUD buttons
local WIDTH = 190
local BAR_HEIGHT = 12
local ROW_HEIGHT = 16
local STAT_PREFIX = "Stat"
local XP_COLOR = Color3.fromRGB(110, 190, 255)

-- How each stat is shown: label and whether the value is a fraction (shown as %).
local STAT_LABELS = {
	MaxHealth = { "Max HP", false },
	HealthRegen = { "HP Regen /s", true },
	Damage = { "Damage", true },
	DamageReduction = { "Damage Reduction", true },
	Speed = { "Speed", false },
	CritChance = { "Crit Chance", true },
	CritDamage = { "Crit Damage", true },
}

local ProgressionPanel = {}
ProgressionPanel.STAT_LABELS = STAT_LABELS -- also used by the skills window to describe bonuses

local function formatStat(stat: string, value: any): string
	if type(value) ~= "number" then
		return "-"
	elseif not STAT_LABELS[stat][2] then
		return tostring(math.floor(value * 10 + 0.5) / 10)
	end
	local percent = value * 100
	local text = if percent ~= 0 and math.abs(percent) < 1 then string.format("%.2f", percent) else string.format("%.1f", percent)
	local sign = if stat == "Damage" and value >= 0 then "+" else ""
	return sign .. (string.gsub(text, "%.?0+$", "")) .. "%"
end

function ProgressionPanel.new(gui: ScreenGui, player: Player)
	local root = Instance.new("Frame")
	root.Name = "Progression"
	root.Position = UDim2.fromOffset(LEFT, TOP)
	root.Size = UDim2.fromOffset(WIDTH, 18 + BAR_HEIGHT + 4)
	root.BackgroundTransparency = 1
	root.Parent = gui

	local title = Theme.text(root, { Size = UDim2.new(1, 0, 0, 16), MaxSize = 14 })
	title.TextXAlignment = Enum.TextXAlignment.Left
	Theme.stroke(title, Theme.Background, 1.5).ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual

	local track = Instance.new("TextButton") -- the bar doubles as the stats toggle
	track.Name = "XpBar"
	track.Position = UDim2.fromOffset(0, 18)
	track.Size = UDim2.new(1, 0, 0, BAR_HEIGHT)
	track.BackgroundColor3 = Theme.Panel
	track.AutoButtonColor = false
	track.Text = ""
	track.ClipsDescendants = true
	track.Parent = root
	Theme.corner(track, BAR_HEIGHT / 2)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = XP_COLOR
	fill.BorderSizePixel = 0
	fill.Parent = track
	Theme.corner(fill, BAR_HEIGHT / 2)
	local xpLabel = Theme.text(track, { MaxSize = 10 })
	xpLabel.ZIndex = 2

	local stats = Instance.new("Frame")
	stats.Name = "Stats"
	stats.Position = UDim2.fromOffset(0, 18 + BAR_HEIGHT + 6)
	stats.Size = UDim2.fromOffset(WIDTH, #PlayerStats.Order * ROW_HEIGHT + 8)
	stats.BackgroundColor3 = Theme.Panel
	stats.BackgroundTransparency = 0.15
	stats.Visible = false
	stats.Parent = root
	Theme.corner(stats, 8)
	local rows = {}
	for index, stat in PlayerStats.Order do
		local row = Theme.text(stats, {
			Position = UDim2.fromOffset(8, 4 + (index - 1) * ROW_HEIGHT),
			Size = UDim2.new(1, -16, 0, ROW_HEIGHT),
			Color = Theme.Muted,
			MaxSize = 12,
		})
		row.TextXAlignment = Enum.TextXAlignment.Left
		rows[stat] = row
	end
	track.Activated:Connect(function()
		stats.Visible = not stats.Visible
	end)

	local function refreshProgress()
		-- Attributes are absent until the server loaded the profile: that is "loading".
		local view = ProgressionView.describe(player:GetAttribute("Level"), player:GetAttribute("Xp"), player:GetAttribute("XpNeeded"), player:GetAttribute("Stage"))
		title.Text = view.title
		xpLabel.Text = view.label
		fill.Size = UDim2.fromScale(view.fill, 1)
	end
	for _, name in { "Level", "Xp", "XpNeeded", "Stage" } do
		player:GetAttributeChangedSignal(name):Connect(refreshProgress)
	end
	refreshProgress()

	for _, stat in PlayerStats.Order do
		local function refresh()
			rows[stat].Text = `{STAT_LABELS[stat][1]}: {formatStat(stat, player:GetAttribute(STAT_PREFIX .. stat))}`
		end
		player:GetAttributeChangedSignal(STAT_PREFIX .. stat):Connect(refresh)
		refresh()
	end
end

return ProgressionPanel
