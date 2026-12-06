-- HuntConfig (FM4, docs/BUSH_HUNT.md): the hunts' rules, rewards, hint timing and scene names, shared by the server
-- (HuntService) and the client (HuntClient, PetGuide).
--
-- A hunt is a chain of steps (Hunt1, the Bush Hunt: one step; Hunt2, the Water Garden: two). Each step hides a paw switch in one
-- hiding spot of its own folder (`steps[n].spots`): spots are Models named by the step's `pattern` inside group Models (a landmark,
-- a channel); pressing a switch that is not the last starts the next step, pressing the last opens the gate.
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
-- A hunt with `after` (Hunt2) is walked into from the earlier hunt (BUSH_HUNT §10): in the earlier hunt's folder
--     <after.gate> Model  the back gate in the walled garden's north wall, behind the chest: `DoorL` / `DoorR` / `Blocker` like
--                         `Gate` (the client swings it open once the chest is open), `Board.Gui` with `Title` and `Difficulty`
--     NextBridge   Model  the bridge from the back gate to the next hunt's entrance (the earlier hunt's `Area` reaches over it)
-- and the run starts when the character enters this hunt's `Area`. Its own scene has the parts above but no hub portal, Arrival
-- or LeavePortal. The Water Garden adds
-- (`water = true`; HuntClient shows it dry until the run's own water flows):
--     Stream       Folder water Parts `Water<n>` from the sluice to the fork, n = flow order (authored visible)
--     Wheel        Model  the waterwheel at the fork; PrimaryPart `Axle` (a Cylinder: it turns about its X axis)
--     Channels     Folder one Model per channel (the second step's groups), each with
--       Center     Part   invisible, ground level just past the crossing: where a level-2 guide waits
--       Water      Folder water Parts `Water<n>` from the fork onwards (flow order)
--       Bridge     Model  the footbridge, authored lowered; PrimaryPart `Deck` (its LookVector points across the channel; the
--                         client folds it up about the far edge of the deck until the water reaches it)
--       Reeds<n>   Model  a reed clump (PrimaryPart `Core`, like a bush)
--
-- Spot ids are "<Group>/<Spot>" (e.g. "AppleTree/Bush2", "Willow/Reeds3"); group names are unique within a hunt; never stored.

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
		titleKey = "hunt.name",
		difficultyKey = "hunt.difficulty.easy",
		steps = {
			{ spots = "Landmarks", pattern = "^Bush%d+$", object = "hunt.prompt.search.object" },
		},
	},
	-- The Water Garden (BUSH_HUNT §10): the first switch sends water down one of two channels; the second hides in its reeds
	Hunt2 = {
		id = "Hunt2",
		folder = "WaterGarden",
		after = { hunt = "Hunt1", gate = "NextGate" }, -- walked into through Hunt1's back gate
		water = true,
		firstClear = { coins = 800, seeds = 4, upTo = "Tomato" }, -- like Stage 2's first clear
		dailyCoins = 50,
		titleKey = "hunt.water.name",
		difficultyKey = "hunt.difficulty.easy",
		steps = {
			{ spots = "Landmarks", pattern = "^Bush%d+$", object = "hunt.prompt.search.object" },
			-- `byGroup`: the server rolls a channel first (each equally often), then a reed clump in it; `hold`: seconds the guide
			-- stays beside its owner after the first press, so the player can follow the water first
			{ spots = "Channels", pattern = "^Reeds%d+$", object = "hunt.prompt.search.reeds", byGroup = true, hold = 9 },
		},
	},
}
HuntConfig.Default = HuntConfig.Hunts.Hunt1

-- FM3 arrow split (ROADMAP → FM3): by UserId, so a player stays in one group every session. "hunt" (odd UserIds): until the
-- first started hunt run (player attribute TriedAttribute), the next-stage marker in the hub and the garden points at the Bush
-- Hunt's hub portal instead; "obby" (even): the marker as before. Nil while the hunt is not released (no split).
-- Studio: the Workspace attribute `ArrowGroup` = "hunt" / "obby" forces a group (remove it afterwards).
HuntConfig.TriedAttribute = "HuntTried"

function HuntConfig.ArrowGroup(player: Player): string?
	if not require(script.Parent.ReleaseConfig).On("BushHunt") then
		return nil
	end
	if game:GetService("RunService"):IsStudio() then
		local forced = workspace:GetAttribute("ArrowGroup")
		if forced == "hunt" or forced == "obby" then
			return forced
		end
	end
	return if player.UserId % 2 == 1 then "hunt" else "obby"
end

-- Where a player whose character is within this many studs (flat) of the second step's group Center counts as having crossed
-- (telemetry: crossed before the step's second hint)
HuntConfig.CrossRadius = 10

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

-- The hint level of step `step` of `hunt` (`elapsed` seconds since the step began, `wrong` wrong searches in it): the step's
-- `hold` seconds count as not yet started (level 1, the guide held back).
function HuntConfig.StepHintLevel(hunt, step: number, elapsed: number, wrong: number, petLevel: number): number
	local hold = HuntConfig.Hold(hunt, step)
	return HuntConfig.HintLevel(math.max(0, elapsed - hold), wrong, petLevel)
end

-- The guide is held back (beside its owner) for the first `hold` seconds of a step.
function HuntConfig.Hold(hunt, step: number): number
	local config = hunt.steps[step]
	return config and config.hold or 0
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

local function stepFolder(hunt, step: number): Instance?
	local config = hunt.steps[step]
	local folder = workspace:FindFirstChild(hunt.folder)
	return config and folder and folder:FindFirstChild(config.spots)
end

-- The hunt's scene folder for step `step`'s spots ("Landmarks", "Channels"), or nil.
HuntConfig.StepFolder = stepFolder

-- The group names of step `step` (sorted): its landmarks / channels.
function HuntConfig.Groups(hunt, step: number): { string }
	local names = {}
	local folder = stepFolder(hunt, step)
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("Model") then
				table.insert(names, child.Name)
			end
		end
	end
	table.sort(names)
	return names
end

-- "<Group>/<Spot>" of step `step` → the spot Model, or nil (also when the id belongs to another step).
function HuntConfig.FindSpot(hunt, step: number, spotId: string): Model?
	local config = hunt.steps[step]
	local groupName, spotName = string.match(spotId, "^(%w+)/(%w+)$")
	local folder = stepFolder(hunt, step)
	local group = folder and groupName and folder:FindFirstChild(groupName)
	local spot = group and spotName and string.match(spotName, config.pattern) and group:FindFirstChild(spotName)
	return if spot and spot:IsA("Model") then spot else nil
end

-- Every spot id of step `step` (by group, then name), or only those of group `only`.
function HuntConfig.SpotIds(hunt, step: number, only: string?): { string }
	local ids = {}
	local config = hunt.steps[step]
	local folder = stepFolder(hunt, step)
	if not (config and folder) then
		return ids
	end
	for _, name in HuntConfig.Groups(hunt, step) do
		local group = folder:FindFirstChild(name)
		if group and (only == nil or only == name) then
			local spots = {}
			for _, child in group:GetChildren() do
				if child:IsA("Model") and string.match(child.Name, config.pattern) then
					table.insert(spots, child.Name)
				end
			end
			table.sort(spots)
			for _, spot in spots do
				table.insert(ids, name .. "/" .. spot)
			end
		end
	end
	return ids
end

-- The group ("AppleTree", "Willow") of a spot id.
function HuntConfig.GroupOf(spotId: string): string?
	return string.match(spotId, "^(%w+)/")
end

-- The group Model of a spot id at step `step`, or nil.
function HuntConfig.FindGroup(hunt, step: number, spotId: string): Model?
	local folder = stepFolder(hunt, step)
	local name = HuntConfig.GroupOf(spotId)
	local group = folder and name and folder:FindFirstChild(name)
	return if group and group:IsA("Model") then group else nil
end

-- The hunt walked into from `hunt`'s back gate (its `after.hunt` is `hunt`), or nil.
function HuntConfig.Next(hunt)
	for _, other in HuntConfig.Hunts do
		if other.after and other.after.hunt == hunt.id then
			return other
		end
	end
	return nil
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
