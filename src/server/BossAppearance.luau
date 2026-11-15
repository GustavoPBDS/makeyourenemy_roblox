-- Builds the boss look from its items (Config/Accessories): prepares the slot
-- attachments on the rig and welds one accessory per free slot. Accessories are
-- welded to animated rig parts, so they follow animations, and live inside the
-- boss model, so they are destroyed with it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage.Shared.Config
local Accessories = require(Config.Accessories)
local BodyFamilies = require(Config.BodyFamilies)
local Elements = require(Config.Elements)
local Items = require(Config.Items)
local Log = require(ReplicatedStorage.Shared.Log)

local MODULE = "BossAppearance"
local ASSETS_FOLDER = "Accessories" -- ServerStorage.Accessories.<asset>
local SLOT_PREFIX = "Slot_"
local FOLDER_NAME = "Accessories"

local BossAppearance = {}

local function scaleOffset(offset: CFrame, scale: number): CFrame
	return CFrame.new(offset.Position * scale) * offset.Rotation
end

local function mirrorX(offset: CFrame): CFrame
	local position = offset.Position
	local rx, ry, rz = offset:ToEulerAnglesXYZ()
	return CFrame.new(-position.X, position.Y, position.Z) * CFrame.Angles(rx, -ry, -rz)
end

-- Mount point on a rig part; an Attachment already present in the rig wins.
local function getSlotAttachment(model: Model, slotName: string, partName: string, offset: CFrame): Attachment?
	local part = model:FindFirstChild(partName)
	if not part or not part:IsA("BasePart") then
		return nil
	end
	local name = SLOT_PREFIX .. slotName
	local existing = part:FindFirstChild(name)
	if existing and existing:IsA("Attachment") then
		return existing
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.CFrame = offset
	attachment.Parent = part
	return attachment
end

-- Real asset from ServerStorage when available, otherwise the placeholder part.
local function createVisual(itemId: string, def, scale: number): Instance
	local assets = ServerStorage:FindFirstChild(ASSETS_FOLDER)
	local template = def.asset and assets and assets:FindFirstChild(def.asset)
	if template and template:IsA("Model") then
		local clone = template:Clone()
		clone:ScaleTo(clone:GetScale() * scale)
		return clone
	elseif template and template:IsA("BasePart") then
		local clone = template:Clone()
		clone.Size *= scale
		return clone
	end

	local item = Items[itemId]
	local part = Instance.new("Part")
	part.Shape = def.placeholder.shape
	part.Size = def.placeholder.size * scale
	part.Material = def.placeholder.material
	part.Color = (item and Elements[item.element]) or Color3.new(1, 1, 1)
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function weldTo(visual: Instance, rigPart: BasePart, cframe: CFrame, parent: Instance)
	if visual:IsA("Model") then
		visual:PivotTo(cframe)
	elseif visual:IsA("BasePart") then
		visual.CFrame = cframe
	end
	local parts = visual:GetDescendants()
	table.insert(parts, visual)
	for _, part in parts do
		if part:IsA("BasePart") then
			-- Purely visual: must not change the rig's physics or block hits/raycasts.
			part.Anchored = false
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = rigPart
			weld.Part1 = part
			weld.Parent = part
		end
	end
	visual.Parent = parent
end

local function pickSlot(def, used: { [string]: boolean }): string?
	if not used[def.slot] then
		return def.slot
	end
	for _, slotName in def.fallbackSlots or {} do
		if not used[slotName] then
			return slotName
		end
	end
	return nil
end

-- Call after the model is positioned and before it is parented to Workspace.
function BossAppearance.apply(model: Model, bossConfig)
	local family = BodyFamilies[bossConfig.familyId]
	local scale = (family and family.accessoryScale) or 1

	-- Mount points exist for every slot, used or not.
	local attachments: { [string]: { Attachment } } = {}
	for slotName, slot in Accessories.Slots do
		local list = {}
		for _, partName in slot.parts do
			local attachment = getSlotAttachment(model, slotName, partName, scaleOffset(slot.offset, scale))
			if attachment then
				table.insert(list, attachment)
			else
				Log.warn("ACCESSORY_SLOT_MISSING", MODULE, { family = bossConfig.familyId, slot = slotName, part = partName })
			end
		end
		attachments[slotName] = list
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = model

	local used: { [string]: boolean } = {}
	for _, itemId in bossConfig.itemIds do
		local def = Accessories.Items[itemId]
		local slotName = def and pickSlot(def, used)
		if def and slotName then
			used[slotName] = true
			local offset = scaleOffset(def.offset or CFrame.new(), scale)
			for index, attachment in attachments[slotName] do
				local visual = createVisual(itemId, def, scale)
				visual.Name = itemId
				local sideOffset = if index == 2 then mirrorX(offset) else offset
				weldTo(visual, attachment.Parent :: BasePart, attachment.WorldCFrame * sideOffset, folder)
			end
		elseif def then
			Log.debug("ACCESSORY_SKIPPED", MODULE, { itemId = itemId, reason = "NoFreeSlot" })
		end
	end
end

return BossAppearance
