-- Boss visual accessories granted by power items (appearance only, no gameplay).
--
-- Slots: where accessories attach. `parts` are rig part names (R15); a slot with
-- two parts gets one copy per side (the second is mirrored on X). `offset` is the
-- mount point relative to the part. BossAppearance creates an Attachment named
-- "Slot_<slot>" on each part; a rig that already has that Attachment keeps its own,
-- so each rig family can fine-tune its mount points in Studio.
--
-- Items: itemId -> accessory.
--   slot / fallbackSlots: one accessory per slot; if the slot is taken the first
--     free fallback is used, otherwise the accessory is skipped.
--   asset: name looked up in ServerStorage.Accessories (Model or BasePart).
--     When it exists it replaces the placeholder. Model pivot = mount point.
--   placeholder: simple part used until the real asset exists (colored by element).
--   offset (optional): extra CFrame relative to the mount point.
return {
	Slots = {
		Head = { parts = { "Head" }, offset = CFrame.new(0, 0.9, 0) },
		Chest = { parts = { "UpperTorso" }, offset = CFrame.new(0, 0.1, -0.6) },
		Back = { parts = { "UpperTorso" }, offset = CFrame.new(0, 0.2, 0.6) },
		Arms = { parts = { "RightLowerArm", "LeftLowerArm" }, offset = CFrame.new() },
		Legs = { parts = { "RightLowerLeg", "LeftLowerLeg" }, offset = CFrame.new() },
	},

	Items = {
		EmberCore = {
			slot = "Chest",
			fallbackSlots = { "Back" },
			asset = "EmberCore",
			placeholder = { shape = Enum.PartType.Ball, size = Vector3.new(1.2, 1.2, 1.2), material = Enum.Material.Neon },
		},
		GaleFeather = {
			slot = "Back",
			fallbackSlots = { "Head" },
			asset = "GaleFeather",
			offset = CFrame.new(0, 0.9, 0.3) * CFrame.Angles(math.rad(25), 0, 0),
			placeholder = { shape = Enum.PartType.Block, size = Vector3.new(0.3, 2.6, 0.9), material = Enum.Material.Neon },
		},
		StoneFist = {
			slot = "Arms",
			fallbackSlots = { "Legs" },
			asset = "StoneFist",
			offset = CFrame.new(0, -0.3, 0),
			placeholder = { shape = Enum.PartType.Block, size = Vector3.new(1.5, 1.4, 1.5), material = Enum.Material.Slate },
		},
	},
}
