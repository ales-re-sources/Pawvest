-- ReleaseConfig: content that is built but not yet released. A switch that is off keeps its content out of the published game;
-- in Studio every switch is on, so the content can still be built and tested.
--   ReleaseConfig.Live[name]   true = released (on in the published game too); flip it in the publish that releases the content
--   ReleaseConfig.On(name)     whether the content runs here (server and client agree: both read the same switch)
-- To see the published game in Studio, set the Workspace attribute `ReleasePreview` = true in Edit before a playtest (it has no
-- effect outside Studio; remove it afterwards).
-- What each switch turns off: docs/ROADMAP.md → Release switches.

local RunService = game:GetService("RunService")

local ReleaseConfig = {}

ReleaseConfig.Live = {
	BushHunt = true, -- FM4: the Bush Hunt and the Water Garden, their hub portal and the obby's difficulty sign; released 2026-12-06
	StagePanel = true, -- SP: the world gate stage panel and its row travel (GoStage); released 2026-12-05
	GoldenBonsai = true, -- TR art: the Golden apple drawn as the Cloud bonsai (BonsaiTree) instead of the gold round crown; approved 2026-12-07
	AppleOrchard = true, -- TR art: the Apple drawn as the open staked orchard tree (OrchardTree) instead of the round crown; approved 2026-12-07
}

function ReleaseConfig.On(name: string): boolean
	local live = ReleaseConfig.Live[name]
	assert(live ~= nil, "ReleaseConfig: unknown switch " .. tostring(name))
	if RunService:IsStudio() and workspace:GetAttribute("ReleasePreview") ~= true then
		return true
	end
	return live
end

return ReleaseConfig
