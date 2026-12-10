-- ReleaseConfig: content that is built but not yet released. A switch that is off keeps its content out of the published game;
-- in Studio every switch is on, so the content can still be built and tested.
--   ReleaseConfig.Live[name]   true = released (on in the published game too); flip it in the publish that releases the content
--   ReleaseConfig.On(name)     whether the content runs here (server and client agree: both read the same switch)
--   ReleaseConfig.Published()  true in the published game and in a ReleasePreview playtest; false in a plain Studio session
-- To see the published game in Studio, set the Workspace attribute `ReleasePreview` = true in Edit before a playtest (it has no
-- effect outside Studio; remove it afterwards).
-- What each switch turns off: docs/ROADMAP.md → Release switches.

local RunService = game:GetService("RunService")

local ReleaseConfig = {}

ReleaseConfig.Live = {
	BushHunt = true, -- FM4: the Bush Hunt and the Water Garden, their hub portal and the obby's difficulty sign; released 2026-12-06
}

function ReleaseConfig.Published(): boolean
	return not RunService:IsStudio() or workspace:GetAttribute("ReleasePreview") == true
end

function ReleaseConfig.On(name: string): boolean
	local live = ReleaseConfig.Live[name]
	assert(live ~= nil, "ReleaseConfig: unknown switch " .. tostring(name))
	return live or not ReleaseConfig.Published()
end

return ReleaseConfig
