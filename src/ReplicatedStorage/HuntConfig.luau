-- HuntConfig (FM4, docs/BUSH_HUNT.md): the Bush Hunt's rules, rewards, hint timing and scene names, shared by the server
-- (HuntService) and the client (HuntClient, PetGuide).
--
-- Scene contract (Studio-only parts, no scripts in the scene; scripts find everything by name):
--   Workspace.<hunt.folder>                       (Folder "BushHunt") the hunt island
--     Arrival      Part   invisible, CanCollide off: where the hub portal lands a player (its LookVector = facing on arrival)
--     Area         Part   invisible, CanCollide / CanTouch / CanQuery off: a box around the whole island; a character whose root is
--                         inside it counts as in the hunt (run end when outside, the guide only inside)
--     Landmarks    Folder one Model per landmark (`AppleTree`, `Wheelbarrow`, `FrogPond`, `Beehive`, `OldWell`)
--       <Landmark> Model  PrimaryPart `Center` (invisible, ground level, the landmark's middle: where a level-2 guide waits)
--         Bush<n>  Model  a bush (n = 1..4); PrimaryPart `Core` (invisible, at ground level in the bush's middle: prompts,
--                         distance checks, where the switch shows); its leaves are the other BaseParts (shaken by the client)
--     Gate         Model  the walled garden's gate: `DoorL` and `DoorR` (solid for everyone on the server; the client swings
--                         them open and makes them non-collidable locally once its switch is pressed), hinge = each door's
--                         outer edge (attribute `Hinge` = +1 / -1: the side of the door's local X axis the hinge is on)
--     Chest        Model  PrimaryPart `Base`; `Lid` (the client opens it locally)
--     ExitPortal   Part   touching it teleports back to the hub, in front of the hub portal (StageConfig.HubExitCFrame)
--     LeavePortal  Part   the same, behind the Arrival: gives up a run that is still going
--     Sign         Model  entrance sign: `Board.Gui` (SurfaceGui) with TextLabels `Title` and `Difficulty`
--   Workspace.StartLocation.<hunt.hubPortal>      (Model "HuntPortal") the hub portal: `Portal` (Part, touch trigger and face;
--                                                 its LookVector points out of the portal like the Tutorial's; `Portal.Gui` on its Back face
--                                                 with `Title` and `Difficulty`
--   Workspace.StartLocation.ObbySign              (Model) the obby's route sign: `Board.Gui` with `Title` and `Difficulty`
--
-- Bush ids are "<Landmark>/<Bush>" (e.g. "AppleTree/Bush2"); they are never stored.

local HuntConfig = {}

-- Stored ids (profile `Hunts[id]`): never renamed.
HuntConfig.Hunts = {
	Hunt1 = {
		id = "Hunt1",
		folder = "BushHunt",
		hubPortal = "HuntPortal",
		-- first clear: like Stage 1's (StageConfig Stage1.firstClear), Coins through CoinRewards.Grant, seeds through
		-- GardenField.FirstClearSeeds (the newest unlocked common crop up to `upTo`)
		firstClear = { coins = 600, seeds = 4, upTo = "Tomato" },
		-- the first clear of each later UTC day (about a Stage 1 repeat run: StageConfig.RunRewardBase 50 × rewardFactor 0.75)
		dailyCoins = 40,
	},
}
HuntConfig.Default = HuntConfig.Hunts.Hunt1

HuntConfig.Landmarks = { "AppleTree", "Wheelbarrow", "FrogPond", "Beehive", "OldWell" }

-- Prompts: client ProximityPrompt MaxActivationDistance; the server accepts a request from up to REACH_SLACK further (lag, the
-- prompt measures from the part's surface)
HuntConfig.PromptDistance = 9
HuntConfig.ReachSlack = 6

-- Hint levels (BUSH_HUNT §5): 1 = scent, 2 = the guide waits at the right landmark, 3 = the guide rustles the right bush.
-- Level 2 after Hint2Seconds or Hint2Wrong wrong searches, level 3 after Hint3Seconds or Hint3Wrong; the times shrink linearly
-- with the guide's pet level from level 1 (the first value) to PetConfig's max level 20 (the second). No pet = level-1 times.
HuntConfig.Hint2Seconds = { 40, 15 }
HuntConfig.Hint3Seconds = { 70, 35 }
HuntConfig.Hint2Wrong = 3
HuntConfig.Hint3Wrong = 5
HuntConfig.MaxPetLevel = 20

local function lerpTime(range: { number }, petLevel: number): number
	local t = (math.clamp(petLevel, 1, HuntConfig.MaxPetLevel) - 1) / (HuntConfig.MaxPetLevel - 1)
	return range[1] + (range[2] - range[1]) * t
end

-- (seconds to level 2, seconds to level 3) for a guide of `petLevel` (0 = no pet: level-1 times)
function HuntConfig.HintTimes(petLevel: number): (number, number)
	return lerpTime(HuntConfig.Hint2Seconds, petLevel), lerpTime(HuntConfig.Hint3Seconds, petLevel)
end

-- The hint level 1..3 after `elapsed` seconds and `wrong` wrong searches with a guide of `petLevel`.
function HuntConfig.HintLevel(elapsed: number, wrong: number, petLevel: number): number
	local t2, t3 = HuntConfig.HintTimes(petLevel)
	if elapsed >= t3 or wrong >= HuntConfig.Hint3Wrong then
		return 3
	elseif elapsed >= t2 or wrong >= HuntConfig.Hint2Wrong then
		return 2
	end
	return 1
end

-- The guide among equipped pets (`entries` from PetConfig.DecodeEquipped, in equip order): the highest level, a tie goes to the
-- first equipped. Returns (index, level), or (nil, 0) without pets.
function HuntConfig.Guide(entries: { { level: number } }): (number?, number)
	local best, level = nil, 0
	for index, entry in entries do
		if entry.level > level then
			best, level = index, entry.level
		end
	end
	return best, level
end

-- "<Landmark>/<Bush>" → the bush Model, or nil.
function HuntConfig.FindBush(hunt, bushId: string): Model?
	local landmarkName, bushName = string.match(bushId, "^(%w+)/(%w+)$")
	local folder = workspace:FindFirstChild(hunt.folder)
	local landmarks = folder and folder:FindFirstChild("Landmarks")
	local landmark = landmarks and landmarkName and landmarks:FindFirstChild(landmarkName)
	local bush = landmark and landmark:FindFirstChild(bushName)
	return if bush and bush:IsA("Model") then bush else nil
end

-- Every bush id of the hunt's scene, in landmark order.
function HuntConfig.BushIds(hunt): { string }
	local ids = {}
	local folder = workspace:FindFirstChild(hunt.folder)
	local landmarks = folder and folder:FindFirstChild("Landmarks")
	if not landmarks then
		return ids
	end
	for _, name in HuntConfig.Landmarks do
		local landmark = landmarks:FindFirstChild(name)
		if landmark then
			local bushes = {}
			for _, child in landmark:GetChildren() do
				if child:IsA("Model") and string.match(child.Name, "^Bush%d+$") then
					table.insert(bushes, child.Name)
				end
			end
			table.sort(bushes)
			for _, bush in bushes do
				table.insert(ids, name .. "/" .. bush)
			end
		end
	end
	return ids
end

-- Whether `position` lies inside the hunt's `Area` box.
function HuntConfig.InArea(hunt, position: Vector3): boolean
	local folder = workspace:FindFirstChild(hunt.folder)
	local area = folder and folder:FindFirstChild("Area")
	if not (area and area:IsA("BasePart")) then
		return false
	end
	local p = area.CFrame:PointToObjectSpace(position)
	local h = area.Size / 2
	return math.abs(p.X) <= h.X and math.abs(p.Y) <= h.Y and math.abs(p.Z) <= h.Z
end

return HuntConfig
