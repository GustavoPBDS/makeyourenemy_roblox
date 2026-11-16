-- Color ramps shared by the looks of one element, so every Fire effect belongs
-- to the same fire. Hot to cold: a flame is white where it is born and dark
-- where it dies. Brightness is carried by the hot end only; the cold end keeps
-- the silhouette readable.
return {
	Fire = {
		Core = Color3.fromRGB(255, 246, 222), -- white-hot centre
		Hot = Color3.fromRGB(255, 214, 110), -- yellow
		Body = Color3.fromRGB(255, 138, 44), -- orange: the color the eye keeps
		Edge = Color3.fromRGB(222, 60, 26), -- red tips
		Ash = Color3.fromRGB(96, 24, 14), -- dying flame
		Smoke = Color3.fromRGB(46, 38, 36), -- warm dark grey
		Light = Color3.fromRGB(255, 150, 70), -- light cast on the scene
	},
}
