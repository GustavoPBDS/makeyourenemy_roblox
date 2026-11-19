-- Interface controller: builds the HUD and the inventory window and connects
-- them to the server. Owned items and coins always come from the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Items = require(Config:WaitForChild("Items"))
local Elements = require(Config:WaitForChild("Elements"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local GameConfig = require(Config:WaitForChild("GameConfig"))
local Notifications = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Notifications"))
local QuestText = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("QuestText"))
local BossBar = require(script.Parent.UI.BossBar)
local Hud = require(script.Parent.UI.Hud)
local ProgressionPanel = require(script.Parent.UI.ProgressionPanel)
local SkillBar = require(script.Parent.UI.SkillBar)
local SkillsWindow = require(script.Parent.UI.SkillsWindow)

local BOSS_BAR_POLL = 0.5 -- seconds between checks for the arena boss
local InventoryWindow = require(script.Parent.UI.InventoryWindow)
local MasteryWindow = require(script.Parent.UI.MasteryWindow)
local EconomyUi = require(script.Parent.UI.EconomyUi)
local Theme = require(script.Parent.UI.Theme)

local MESSAGES = {
	TooFast = "Wait a moment!",
	ItemNotOwned = "You don't own that item.",
	BossActive = "Your boss is already here!",
	NoCharacter = "Wait until you respawn.",
	SpawnFailed = "Couldn't summon the boss. Try again!",
	FamilyLocked = "That body is locked.",
	InvalidFamily = "That body isn't available.",
	NotReserved = "Use the Boss Gate to summon.",
	ArenaMissing = "The arena isn't ready yet.",
	DataLoading = "Your data is still loading. Try again in a moment.",
	-- Arena notices
	ArenaPreparing = "The arena is being prepared...",
	ArenaFinishing = "The battle is ending. Try again in a moment.",
	JoinedBattle = "You joined the battle!",
	Expired = "You took too long. Your turn was passed on.",
	Queued = "You're in line to summon the next boss.",
	AlreadyQueued = "You're already in line.",
	LeftQueue = "You left the line.",
	YourTurn = "Your turn! Create the next boss.",
	GroupDefeated = "Your group was defeated.",
	AdminEnded = "The arena was reset.",
}
local FALLBACK_NOTICE = "The gate doesn't respond."

local gui = Instance.new("ScreenGui")
gui.Name = "Interface"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local hud = Hud.new(gui)
-- Pending rewards behind each HUD button. Counts are derived by whoever owns
-- the state (here: quest views) and never stored.
local notifications = Notifications.new()
notifications.onChanged(hud.setBadge)
ProgressionPanel.new(gui, Players.LocalPlayer) -- provisional: level, XP and the seven stats
SkillBar.new(gui, Players.LocalPlayer) -- provisional: Dash and the four skill slots with cooldowns
local skillsWindow = SkillsWindow.new(gui, Players.LocalPlayer, {
	onMessage = function(text: string)
		hud.showToast(text)
	end,
	equip = function(slot: number, abilityId: string?)
		local ok, result = pcall(function()
			return Remotes.EquipSkill:InvokeServer(slot, abilityId)
		end)
		return if ok then result else nil
	end,
	setPassive = function(slot: number, abilityId: string?)
		local ok, result = pcall(function()
			return Remotes.SetPassive:InvokeServer(slot, abilityId)
		end)
		return if ok then result else nil
	end,
	getDetails = function()
		local ok, result = pcall(function()
			return Remotes.GetSkillDetails:InvokeServer()
		end)
		return if ok then result else nil
	end,
	reroll = function(action: string, arg: string?, rev: number?)
		local ok, result = pcall(function()
			return Remotes.Reroll:InvokeServer(action, arg, rev)
		end)
		return if ok then result else nil
	end,
	-- Coins shown by the HUD and the indicator of a reroll waiting for a choice.
	onDetails = function(details)
		if type(details.reroll) == "table" then
			if type(details.reroll.coins) == "number" then
				hud.setCoins(details.reroll.coins)
			end
			notifications.set(Notifications.Channels.Skills, "Reroll", if details.reroll.pending or details.reroll.unusable then 1 else 0)
		end
	end,
	-- Quest rewards waiting to be claimed light the Skills button. Recomputed
	-- from the views every time they change: on load, completion and claim.
	onQuestsChanged = function(views)
		notifications.set(Notifications.Channels.Skills, "Quests", #QuestText.claimable(views))
	end,
	questAction = function(action: string, questId: string)
		local ok, result = pcall(function()
			return Remotes.QuestAction:InvokeServer(action, questId)
		end)
		if ok and type(result) == "table" and type(result.granted) == "table" and type(result.granted.totalCoins) == "number" then
			hud.setCoins(result.granted.totalCoins)
		end
		return if ok then result else nil
	end,
})

-- Quests: always what the server says. Asked again whenever the window opens.
local function loadQuests()
	local ok, views = pcall(function()
		return Remotes.GetQuests:InvokeServer()
	end)
	if ok and type(views) == "table" then
		skillsWindow.setQuests(views)
	end
end
-- Elemental Mastery: read only, the server's picture (GetMastery takes no argument).
local masteryWindow = MasteryWindow.new(gui, Players.LocalPlayer, {
	request = function()
		local ok, result = pcall(function()
			return Remotes.GetMastery:InvokeServer()
		end)
		return if ok then result else nil
	end,
})
hud.onMasteryClicked = masteryWindow.toggle

-- Phase 3 economy (provisional): potions, shop, daily missions and their timers.
EconomyUi.new(gui, Players.LocalPlayer, hud, Remotes)

hud.onSkillsClicked = function()
	skillsWindow.toggle()
	if skillsWindow.isOpen() then
		task.spawn(loadQuests)
	end
end
local window
local player = Players.LocalPlayer
local hasReservation = false -- mirrors the server; the server is the authority

local function setReservation(value: boolean)
	hasReservation = value
	window.setSummonEnabled(value)
end

local function createBoss(familyId: string, itemIds: { string })
	window.setBusy(true)
	local ok, result = pcall(function()
		return Remotes.CreateBoss:InvokeServer(familyId, itemIds)
	end)
	window.setBusy(false)

	if ok and type(result) == "table" and result.ok then
		setReservation(false) -- consumed by the summon
		window.close() -- back to the fight
		hud.showToast(`{result.boss.element} boss summoned!`, Elements[result.boss.element])
	elseif ok and type(result) == "table" then
		hud.showToast(MESSAGES[result.reason] or "Can't create this boss.")
	else
		hud.showToast("Something went wrong. Try again!")
	end
end

window = InventoryWindow.new(gui, {
	onCreate = createBoss,
	onClosed = function()
		if hasReservation then -- closing the creator frees the arena for others
			setReservation(false)
			Remotes.ArenaAction:FireServer("CancelReservation")
		end
	end,
})
hud.onInventoryClicked = window.toggle

-- Boss Gate (server-driven): open the creator, or show a short notice.
Remotes:WaitForChild("ArenaEvent").OnClientEvent:Connect(function(kind, code, value)
	if kind == "Notice" and code == "ReturnWait" then
		hud.showToast(`You can return to the battle in {value}s.`)
		return
	end
	if kind == "OpenCreator" then
		setReservation(true)
		window.open()
		if code then
			hud.showToast(MESSAGES[code] or FALLBACK_NOTICE)
		end
	elseif kind == "ReservationEnded" then
		setReservation(false)
		window.close()
		hud.showToast(MESSAGES[code] or FALLBACK_NOTICE)
	elseif kind == "Notice" then
		hud.showToast(MESSAGES[code] or FALLBACK_NOTICE)
	end
end)

-- Arena buttons follow two attributes the server sets on this player.
local function refreshArena()
	local position = player:GetAttribute("QueuePosition")
	hud.setArenaState(player:GetAttribute("InArena") == true, if type(position) == "number" then position else 0)
end
player:GetAttributeChangedSignal("InArena"):Connect(refreshArena)
player:GetAttributeChangedSignal("QueuePosition"):Connect(refreshArena)
refreshArena()
hud.onReturnClicked = function()
	Remotes.ArenaAction:FireServer("ReturnToHub")
end
hud.onQueueClicked = function()
	Remotes.ArenaAction:FireServer("ToggleQueue")
end

-- Boss bar: visible only while this player is in the arena and a boss exists.
-- A light poll keeps it correct through joins, leaves, deaths and encounter ends.
local bossBar = BossBar.new(gui)
local World = GameConfig.World
task.spawn(function()
	while true do
		local boss: Model? = nil
		if player:GetAttribute("InArena") == true then
			local runtime = workspace:FindFirstChild(World.RuntimeFolder)
			local folder = runtime and runtime:FindFirstChild(World.BossesFolder)
			local candidate = folder and folder:FindFirstChildWhichIsA("Model")
			if candidate and candidate:FindFirstChildOfClass("Humanoid") then
				boss = candidate
			end
		end
		if not bossBar.isShowing(boss) then
			if boss then
				bossBar.show(boss)
			else
				bossBar.hide()
			end
			hud.setToastOffset(if boss then BossBar.HEIGHT + 4 else 0)
		end
		task.wait(BOSS_BAR_POLL)
	end
end)

Remotes:WaitForChild("Reward").OnClientEvent:Connect(function(reward)
	hud.setCoins(reward.totalCoins)
	local gains = `+{reward.coins} coins`
	if type(reward.xp) == "number" and reward.xp > 0 then
		gains ..= `   +{reward.xp} XP`
	end
	if type(reward.levelsGained) == "number" and reward.levelsGained > 0 then
		gains ..= `   Level {reward.level}!`
	end
	local item = reward.itemId and Items[reward.itemId]
	if item then
		window.addItem(reward.itemId)
		local rarity = Rarities[item.rarity]
		hud.showToast(`New item: {item.name}!   {gains}`, rarity and rarity.color)
	else
		hud.showToast(gains)
	end
end)

gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local ok, inventory = pcall(function()
	return Remotes.GetInventory:InvokeServer()
end)
if ok and type(inventory) == "table" then
	hud.setCoins(inventory.coins)
	for _, itemId in inventory.itemIds do
		window.addItem(itemId)
	end
	if inventory.saved then
		hud.showToast("Find the Boss Gate in the Frozen Forest!")
	else
		hud.showToast("Progress won't be saved this session.")
	end
else
	hud.showToast("Couldn't load your items.")
end

-- A reroll paid before a disconnect is still waiting for the player's choice:
-- the Skills button lights up and the window opens on that skill's comparison.
task.spawn(function()
	local ok, details = pcall(function()
		return Remotes.GetSkillDetails:InvokeServer()
	end)
	if ok and type(details) == "table" and details.ok then
		skillsWindow.setDetails(details)
		notifications.set(Notifications.Channels.Skills, "Reroll", if details.reroll.pending or details.reroll.unusable then 1 else 0)
		if details.reroll.pending then
			hud.showToast("A substat reroll is waiting for your choice in Skills.")
		end
	end
end)

-- Quest progress pushed by the server. Kept last: a remote missing from the
-- place must not stop anything above.
task.spawn(loadQuests)
local questUpdate = Remotes:WaitForChild("QuestUpdate", 10)
if questUpdate then
	questUpdate.OnClientEvent:Connect(function(update)
		if type(update) ~= "table" then
			return
		elseif update.event == "Refresh" and type(update.quests) == "table" then
			skillsWindow.setQuests(update.quests)
			return
		end
		skillsWindow.updateQuest(update.quest)
		if type(update.granted) == "table" and type(update.granted.totalCoins) == "number" then
			hud.setCoins(update.granted.totalCoins)
		end
		local notice = QuestText.notice(update)
		if notice then
			hud.showToast(notice)
		end
	end)
end
