-- Text of a quest for the provisional interface, from the view the server sends
-- (QuestService.getViews / the QuestUpdate remote). Pure, so it is covered by
-- tests. What the server hid (secret steps and objectives) arrives without text
-- and is shown as "???".
local Abilities = require(script.Parent.Config.Abilities)
local Resources = require(script.Parent.Config.Resources)

local HIDDEN = "???"
local STATUS = {
	Locked = "Locked",
	Inactive = "Not started",
	Active = "In progress",
	Completed = "Completed - reward waiting",
	Claimed = "Completed",
}
local REASONS = {
	TooFast = "Wait a moment!",
	NotReady = "Your data is still loading.",
	UnknownQuest = "That quest isn't available.",
	NotCompleted = "This quest isn't finished yet.",
	AlreadyClaimed = "You already claimed this reward.",
	RewardUnavailable = "You can't receive this reward yet.",
	NotManual = "This quest starts by itself.",
	NeedsObject = "This quest starts somewhere in the world.",
	AlreadyActive = "This quest has already started.",
	RequirementNotMet = "You don't meet the requirements yet.",
}

local QuestText = {}

local function mark(done: boolean): string
	return if done then "[x]" else "[ ]"
end

local function skillName(abilityId: string): string
	local definition = Abilities[abilityId]
	return if definition then definition.name else abilityId
end

-- "Energy Blast, 100 coins, 50 XP", or nil when there is nothing.
local function rewardText(abilities: { string }?, coins: number?, xp: number?, resources: { [string]: number }?): string?
	local parts = {}
	for _, abilityId in abilities or {} do
		table.insert(parts, skillName(abilityId))
	end
	local resourceIds = {}
	for resourceId, amount in (type(resources) == "table" and resources) or {} do
		if type(amount) == "number" and amount > 0 then
			table.insert(resourceIds, resourceId)
		end
	end
	table.sort(resourceIds)
	for _, resourceId in resourceIds do
		local definition = Resources.Definitions[resourceId]
		table.insert(parts, `{resources[resourceId]}x {if definition then definition.name else resourceId}`)
	end
	if type(coins) == "number" and coins > 0 then
		table.insert(parts, `{coins} coins`)
	end
	if type(xp) == "number" and xp > 0 then
		table.insert(parts, `{xp} XP`)
	end
	return if #parts > 0 then table.concat(parts, ", ") else nil
end

-- Several lines describing one quest view.
function QuestText.describe(view: any): string
	local lines = { `Quest: {view.name}  ({STATUS[view.status] or view.status})`, view.description }
	if view.status == "Locked" and #view.requirements > 0 then
		table.insert(lines, "Requirements:")
		for _, item in view.requirements do
			table.insert(lines, `  {mark(item.met)} {item.text}`)
		end
	elseif view.needsObject then
		table.insert(lines, "This quest starts somewhere in the world.")
	end
	local numbered = #view.steps > 1
	for index, step in view.steps do
		if numbered then
			local state = if step.status == "Done" then "done" elseif step.status == "Active" then "current" else "locked"
			local wait = if view.sequential and step.status == "Locked" then " - finish the previous step first" else ""
			table.insert(lines, `{index}. {step.text or HIDDEN}  ({state}{wait})`)
		end
		for _, objective in step.objectives or {} do
			if objective.text then
				table.insert(lines, `  {mark(objective.done)} {objective.text}  {objective.value} / {objective.target}`)
			else
				table.insert(lines, `  {mark(false)} {HIDDEN}`)
			end
		end
	end
	local received = if view.rewardTaken and view.status ~= "Claimed" then "  (already received)" else ""
	table.insert(lines, "Reward: " .. (rewardText(view.rewards.abilities, view.rewards.coins, view.rewards.xp, view.rewards.resources) or "none") .. received)
	return table.concat(lines, "\n")
end

-- Short notice for a QuestUpdate, or nil when it is not worth one.
function QuestText.notice(update: any): string?
	local view = update.quest
	if type(view) ~= "table" then
		return nil
	elseif update.event == "Completed" then
		local granted = update.granted and QuestText.granted(update.granted)
		if granted then
			return `Quest complete: {view.name}!   {granted}`
		end
		return `Quest complete: {view.name}!` .. (if view.canClaim then "   Claim it in Skills." else "")
	elseif update.event == "Discovery" then
		return `Quest updated: {view.name}`
	end
	return nil
end

-- "Received: ..." for what a claim actually gave.
function QuestText.granted(granted: any): string?
	local text = rewardText(granted.abilities, granted.coins, granted.xp, granted.resources)
	return if text then "Received: " .. text else nil
end

-- The quest views with a reward waiting to be claimed, sorted by id. This is
-- what the pending-reward indicators count: the server only sets `canClaim` on
-- a quest that is completed, not claimed yet and visible to the player (so not
-- unfinished ones, not unrevealed secret ones, not rewards granted by themselves).
function QuestText.claimable(views: any): { any }
	local list = {}
	if type(views) == "table" then
		for _, view in views do
			if type(view) == "table" and type(view.id) == "string" and view.canClaim == true then
				table.insert(list, view)
			end
		end
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list
end

function QuestText.reason(code: any): string
	return REASONS[code] or "Couldn't do that."
end

return QuestText
