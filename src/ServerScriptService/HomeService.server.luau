-- HomeService: the Gateway button (second, top-left) sends the player one step back: from a stage of a world to the plaza in front of
-- that stage's gate, from anywhere else (hub, the world's courtyard, Tutorial, garden) to the hub spawn. A running stage
-- timer is cancelled and the score panel shows the new place. The remote carries no data; the server decides.
-- GoGarden (the 🏠 Home icon, first, top-left) works the same way: it lands the player on the grass in front
-- of their borrowed garden plot (GardenPlots; its position from GardenConfig.PlotCFrame, no plot model), looking at it.
-- GoStage (a row of the world gate stage panel) lands in front of a stage's gate, facing it. The client names only the stage:
-- the server requires the player to stand at that world's hub gate and the world to be open for them (walking in would reach the
-- same courtyard; a locked stage's own gate stays shut there).
-- Each remote has its own cooldown (a shared one swallowed Home right after Garden).
-- At boot the Studio-only kit test stations (Workspace.KitLab) go to ServerStorage in the published game (and in a ReleasePreview
-- playtest): players could see them across the water from World 3, but they are not part of any stage.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local ReleaseConfig = require(ReplicatedStorage.ReleaseConfig)
local StageConfig = require(ReplicatedStorage.StageConfig)
local GardenPlots = require(ServerScriptService.GardenPlots)
local Remotes = require(ServerScriptService.Remotes)
local RateLimit = require(ServerScriptService.RateLimit)
local CharacterUtil = require(ServerScriptService.CharacterUtil)
local StageUnlocks = require(ServerScriptService.StageUnlocks)
local TimerHandler = require(workspace.Handlers.PlayerTimerHandler)

local COOLDOWN = 0.5 -- seconds per player and button: only stops double-click spam, chained hops (stage gate → hub) must feel instant
local GATE_REACH = 30 -- studs from the hub gate for GoStage: the panel closes at 18, the rest is room for lag

local kitLab = workspace:FindFirstChild("KitLab")
if kitLab and ReleaseConfig.Published() then
	kitLab.Parent = ServerStorage
end

local goHomeEvent = Remotes.Add(ReplicatedStorage, "GoHome")
local goGardenEvent = Remotes.Add(ReplicatedStorage, "GoGarden")
local goStageEvent = Remotes.Add(ReplicatedStorage, "GoStage")

-- One cooldown per button: Garden followed by Home (or the reverse) must work at once, only a repeat of the same button waits.
local allowUse = { home = RateLimit.new(COOLDOWN), garden = RateLimit.new(COOLDOWN), stage = RateLimit.new(COOLDOWN) }

-- True when `position` lies on the plaza of the stage's world (the courtyard: finishing a stage also lands there).
local function onPlaza(stage, position: Vector3): boolean
	local world = StageConfig.Worlds[stage.world]
	local plaza = world and workspace:FindFirstChild(world.folder) and workspace[world.folder]:FindFirstChild("Plaza")
	if not plaza then
		return false
	end
	local local_ = plaza.CFrame:PointToObjectSpace(position)
	local half = plaza.Size / 2
	return math.abs(local_.X) <= half.X and math.abs(local_.Z) <= half.Z and math.abs(local_.Y) <= 30
end

-- The live character's root, or nil when it is dead / missing or the player is still cooling down (counts the use).
local function acceptRequest(player: Player, button: string): (Model?, BasePart?)
	local character, root = CharacterUtil.Live(player)
	if not character or not allowUse[button](player) then
		return nil, nil
	end
	return character, root
end

goHomeEvent.OnServerEvent:Connect(function(player)
	local character, root = acceptRequest(player, "home")
	if not character or not root then
		return
	end

	local stage = StageConfig.ByKey[TimerHandler.GetPanelKey(player)]
	if stage and onPlaza(stage, root.Position) then
		stage = nil -- already on the courtyard (e.g. after a finish): Home goes on to the hub
	end
	local destination = if stage and StageConfig.Worlds[stage.world]
		then StageConfig.ReturnCFrame(stage)
		else workspace.StartLocation.SpawnLocation.CFrame + Vector3.new(0, 5, 0)
	character:PivotTo(destination)
	TimerHandler.ResetTimer(player, "home") -- leaving the stage cancels a running timer
	TimerHandler.UpdateScorePanel(player, if stage then StageConfig.LocationKey(stage) else StageConfig.HubName)
end)

goStageEvent.OnServerEvent:Connect(function(player, stageKey)
	if type(stageKey) ~= "string" then
		return
	end
	local stage = StageConfig.ByKey[stageKey]
	local world = stage and StageConfig.Worlds[stage.world]
	if not world then
		return
	end
	local character, root = acceptRequest(player, "stage")
	if not character or not root then
		return
	end
	local offset = root.Position - StageConfig.WorldGatePortal(world).Position
	if offset.Magnitude > GATE_REACH or StageUnlocks.IsWorldOpen(player, world) ~= true then
		return
	end
	local stageFolder = StageConfig.FindStageFolder(stage)
	local arrival = stageFolder and stageFolder:FindFirstChild("Arrival")
	if not arrival then
		return
	end
	-- the marker looks at the gate (finish and Home turn the player away from it: StageConfig.ArrivalCFrame)
	character:PivotTo((arrival :: BasePart).CFrame + Vector3.new(0, 5, 0))
	TimerHandler.ResetTimer(player)
	TimerHandler.UpdateScorePanel(player, world.name)
end)

goGardenEvent.OnServerEvent:Connect(function(player)
	local destination = GardenPlots.ArrivalCFrame(player)
	if not destination then
		return
	end
	local character = acceptRequest(player, "garden")
	if not character then
		return
	end
	character:PivotTo(destination)
	TimerHandler.ResetTimer(player, "home")
	TimerHandler.UpdateScorePanel(player, StageConfig.HubName)
end)

