--!strict
-- Global calendar (Game Design V2 §24, owner's final decision): events follow
-- Brasília time (UTC-3, no daylight saving). Everything inside the game is UTC
-- Unix seconds; this offset is the ONLY time zone constant. Rules and period ids:
-- server/TimeService. Contract: docs/design-v2/PHASE3_CONTRACT.md section 3.
return {
	UtcOffsetSeconds = -3 * 3600,

	-- Daily missions and shops reset at 00h; weekly contracts and the Weekly Blessing
	-- at Monday 00h (weeks start on Monday).
	DaySeconds = 86400,
	-- Traveling merchant: a slot every 4 h from 00h (00h, 04h, ..., 20h), open for 30 min.
	MerchantSlotSeconds = 4 * 3600,
	MerchantOpenSeconds = 30 * 60,

	-- Awakening (Phase 9): every Sunday, plus these extra days (Brasília dayIds,
	-- TimeService.dayId) for celebrations. Prepared only; nothing uses it yet.
	AwakeningDays = {} :: { number },

	-- How often the server checks for period boundaries (TimeService.onBoundary).
	BoundaryCheckSeconds = 1,
}
