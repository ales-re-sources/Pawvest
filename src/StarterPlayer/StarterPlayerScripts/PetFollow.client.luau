-- Pet followers (docs/GDD.md §7.5): every player's equipped pets float behind them, for everyone to see.
-- Display only, on each client: the list comes from the EquippedPets player attribute ("Kind:Level:uid,…", PetService),
-- models are clones of ReplicatedStorage.PetModels dressed by PetLook (size by level, label, glow; the field pets on the
-- plots use the same code), moved locally every frame (no server parts, no physics).
-- Every pet part is anchored with CanCollide / CanTouch / CanQuery off (PetLook.Apply), so pets never push the owner, never
-- fire touch parts (kill parts, coins, portals) and are ignored by raycasts and the camera.
-- The pets of one player hang on one smoothed anchor behind the owner, so they keep their formation (never overlap, spacing
-- from the scaled widths: PetLook.Slots) while the anchor lags behind turns and jumps. A pet the camera comes close to fades
-- as a whole (LocalTransparencyModifier, this client only, FADE_ENTER / FADE_EXIT) so a pet between the camera and its owner
-- never blocks the view.
-- While the local player's stage timer runs (StageTimerUpdate), their pets drop further back and turn ghostly, so the
-- course stays visible.
-- A level-up (same uid, higher level than in the previous list) plays PetLook.LevelUp on that pet, for every viewer: the old
-- model spins up and rises, a flash covers the cross-fade to the new model (this script calls moment:Pose every frame and
-- applies the returned pose and fade); the label shows the tier badge (PetLook.LabelText).
-- Parking: while a player stands on the field of their own garden plot, their pets stop following and wait in a row at the
-- field entrance (the end of the gravel path, facing the field), so they never hang between the camera and the squares; they
-- glide back to the owner when the owner leaves the field. Every client does this for every player (the plot comes from the
-- GardenPlot attribute and GardenConfig.PlotCFrame), so others see the pets parked too. Display only, like all of this script.
-- Tier effects (trail / aura / orbiting motes / halo, accent tint) are built by PetLook.Apply; here every frame PetLook.UpdateFx
-- moves the motes and switches emitters and lights off for pets farther than PetLook.LodDistance from the camera or too faded
-- to see (camera close, run mode, level-up moment). The float animation gets livelier with the tier (PetLook.Bob).
-- Idle life (PL4, PetRoutine as on the field): every pet blinks near the camera. When its owner has stood still STILL_AFTER
-- seconds, or the pets wait parked at the field entrance, each pet settles onto the ground under its formation spot (a ray down;
-- no ground within GROUND_REACH: it keeps floating) and runs the routine (no shuffle; naps only after NAP_AFTER seconds of rest).
-- The owner moving, a stage run or a level-up wakes it: the routine stops and the pet rises back into its floating pose.
-- The camera fade and the eyes share LocalTransparencyModifier: the routine's SetEyes runs after the fade with the pet's fade.
-- Bush Hunt guide (FM4, PetGuide): while PetGuide is on, the local player's highest-level pet (HuntConfig.Guide) takes its pose from
-- PetGuide.Place (walking on the ground, no rest / routine, no RUN_BACK) instead of the formation; the fade, FX and eyes run as for
-- any pet. When the guide ends it glides from where it stood back to its formation spot (GUIDE_RETURN_TIME), no snap.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer

local PetConfig = require(ReplicatedStorage:WaitForChild("PetConfig"))
local GardenConfig = require(ReplicatedStorage:WaitForChild("GardenConfig"))
local CropConfig = require(ReplicatedStorage:WaitForChild("CropConfig"))
local PetLook = require(ReplicatedStorage:WaitForChild("PetLook"))
local Locale = require(ReplicatedStorage:WaitForChild("Locale"))
local PetModels = ReplicatedStorage:WaitForChild("PetModels")
local StageTimerUpdate = ReplicatedStorage:WaitForChild("StageTimerUpdate")
local HuntConfig = require(ReplicatedStorage:WaitForChild("HuntConfig"))
local PetRoutine = require(script.Parent:WaitForChild("PetRoutine"))
local PetGuide = require(script.Parent:WaitForChild("PetGuide"))

local FOLLOW_SPEED = 8 -- anchor smoothing rate (1/s); higher follows tighter
local SNAP_DISTANCE = 40 -- studs; farther than this (teleport, respawn) the anchor jumps instead of gliding
local HEIGHT = -0.5 -- pet centre relative to the HumanoidRootPart
local LOD_HYSTERESIS = 5 -- studs: a far pet's effects come back this much inside PetLook.LodDistance
local FX_FADE_LIMIT = 0.5 -- emitters and lights are off while the pet is at least this transparent (close camera, run mode)
local LABEL_MAX_DISTANCE = 80
local MAX_PETS = 3
local FADE_ENTER = 5 -- studs from the camera to the pet's surface below which the pet is faded (all of it, not by distance)
local FADE_EXIT = 6 -- ... and above which it is solid again (the margin keeps the bob from toggling it)
local FADE_MAX = 0.8 -- LocalTransparencyModifier of a faded pet
local FADE_SPEED = 6 -- how fast the pet switches between solid and faded (transparency per second)
local RUN_BACK = 4 -- extra studs behind the owner while their stage timer runs
local RUN_FADE = 0.6 -- minimum LocalTransparencyModifier of the owner's pets while their stage timer runs
local RUN_BLEND_SPEED = 4 -- how fast the run mode fades in / out (1/s)
local LEVEL_UP_WINDOW = 1 -- seconds a level-up may wait for its model to appear in the world
local CULL_DISTANCE = 150 -- studs from the camera to another player's character beyond which their pets leave the world
local CULL_HYSTERESIS = 15 -- ... and they come back this much inside it, so a player at the border does not flicker
local GUIDE_RETURN_TIME = 0.8 -- seconds the Bush Hunt guide takes to glide back to its formation spot

-- Parking, in the owner's plot space (floor centre; +Z = from the plaza towards the field). The field geometry is PlotView's
-- (GardenConfig.FieldFront / FieldPitch): the first row starts at z = -2, squares are 5.5 studs, RowWidths rows of GridColumns columns.
local FIELD_FRONT = GardenConfig.FieldFront
local FIELD_PITCH = GardenConfig.FieldPitch
local PARK_MARGIN = 3 -- studs around the field that still count as on it
local PARK_ENTER_Z = FIELD_FRONT + 1 -- the owner parks their pets from here on (inside the field)
local PARK_LEAVE_Z = FIELD_FRONT - 3 -- ... and takes them back when they walk out past here (hysteresis, no flicker at the edge)
local PARK_X = (CropConfig.GridColumns / 2) * FIELD_PITCH + PARK_MARGIN
local PARK_BACK_Z = FIELD_FRONT + #CropConfig.RowWidths * FIELD_PITCH + PARK_MARGIN
local PARK_MAX_Y = 25 -- plot-space height beyond which the owner counts as off the field (flying, another level)
local PARK_Z = -3.5 -- the parked formation's anchor: at the path's end; the pets stand behind it (towards the plaza), facing the field
-- (the hatchery's back post is at z = -10.2 since FX, x = 5.6: a wide pet (Dragon) in the side slot stays clear of it)
local PARK_HEIGHT = 2.75 -- anchor height above the floor's middle (the floor top is 0.25; same as the following anchor on flat ground)
local GLIDE_SPEED = 3 -- anchor smoothing rate (1/s) while pets travel between the owner and the parking spot
local GLIDE_DONE = 2.5 -- studs from the target at which the glide ends and normal following resumes

-- Idle life (PL4)
local STILL_SPEED = 0.5 -- studs/s of horizontal speed below which the owner counts as standing still
local STILL_AFTER = 3 -- seconds the owner stands still before their pets settle
local NAP_AFTER = 20 -- seconds of rest before a settled pet may nap
local GROUND_REACH = 10 -- studs below a pet's floating spot within which it finds ground to settle on
local GROUND_RECHECK = 0.5 -- seconds between ground checks of a resting pet
local SETTLE_TIME = 0.6 -- seconds to sink onto the ground ...
local WAKE_TIME = 0.3 -- ... and to rise back into the floating pose

local running = false -- the local player's stage timer is running
local runBlend = 0 -- 0 = normal formation, 1 = run mode
StageTimerUpdate.OnClientEvent:Connect(function(elapsed)
	running = type(elapsed) == "number" and elapsed >= 0 -- (elapsed, stageKey) = run active; (-1, …) = finished / cancelled
end)

local folder = Instance.new("Folder")
folder.Name = "PetFollowers"
folder.Parent = workspace

-- [Player] = { pets = { { key, model, metrics, parts, fade, offset, phase } }, anchor = CFrame?, parked = boolean?, glide = boolean? }
local followers = {}
local warned = {}

local function makePet(entry, name: string?): any?
	local template = PetModels:FindFirstChild(entry.kind)
	if not (template and template:IsA("Model") and template.PrimaryPart) then
		if not warned[entry.kind] then
			warned[entry.kind] = true
			warn("PetFollow: no model with a PrimaryPart for pet kind " .. entry.kind)
		end
		return nil
	end
	local model = template:Clone()
	local metrics = PetLook.Apply(model, entry.kind, entry.level, entry.uid, {
		text = PetLook.LabelText(entry.kind, entry.level, name),
		size = UDim2.new(6, 0, 0.6, 0),
		maxDistance = LABEL_MAX_DISTANCE,
		gap = 0.5,
	})
	if not metrics then
		model:Destroy()
		return nil
	end
	-- the routine first: its closed-eye lines are parts of the model and fade with it
	local routine = PetRoutine.new(model, entry.uid, entry.level)
	local parts = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(parts, part)
		end
	end
	local bobHeight, bobSpeed = PetLook.Bob(entry.level)
	return {
		key = entry.key,
		kind = entry.kind,
		level = entry.level,
		uid = entry.uid,
		model = model,
		metrics = metrics,
		parts = parts,
		fx = PetLook.CollectFx(model), -- emitters, lights and orbiting motes of the tier effects (nil without a PrimaryPart)
		far = false,
		bobHeight = bobHeight,
		bobSpeed = bobSpeed,
		fade = 0,
		camFade = 0, -- the camera part of the fade, tweened between 0 and FADE_MAX
		camFaded = false, -- the camera is close (FADE_ENTER / FADE_EXIT)
		phase = math.random() * math.pi * 2,
		routine = routine,
		settle = 0, -- 0 = floating, 1 = resting on the ground (PL4)
		settled = false, -- the routine runs
		groundY = nil :: number?, -- ground height under the formation spot while it rests
		groundAt = nil :: number?, -- when to check the ground again
		noGround = false, -- the ray found nothing this rest: keep floating
	}
end

local function smooth(u: number): number
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

-- Wakes a pet out of its rest at once (hidden, culled, level-up ghost): no action, no 💤, eyes open, floating again.
local function wake(pet)
	pet.routine:Stop()
	pet.routine:SetEyes(false, pet.fade)
	pet.settled = false
	pet.settle = 0
	pet.groundY = nil
	pet.groundAt = nil
	pet.noGround = false
end

-- Ground height under `position` (pets and characters ignored), or nil within GROUND_REACH.
local function groundBelow(position: Vector3): number?
	local ignore: { Instance } = { folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = false
	-- invisible parts (trigger zones, barriers) are no ground: skip them and cast again
	for _ = 1, 4 do
		local hit = workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -(GROUND_REACH + 1), 0), params)
		if not hit then
			return nil
		end
		local part = hit.Instance
		if not (part:IsA("BasePart") and part.Transparency >= 0.9) then
			return hit.Position.Y
		end
		params:AddToFilter(part)
	end
	return nil
end

-- Removes a pet for good: a running level-up moment, its old-look ghost (not yet handed to a moment) and the model.
local function discard(pet)
	if pet.moment then
		pet.moment:Cancel()
	end
	if pet.ghost then
		pet.ghost.model:Destroy()
	end
	pet.model:Destroy()
end

-- Rebuilds a player's pet list from the attribute; pets that stay (same kind, level and uid) keep their model.
-- A pet whose uid was already in the list with a lower level has levelled up: its new model plays the level-up moment once
-- (pet.levelUpUntil, started in the Heartbeat as soon as the model is in the world), taking the old model over as the ghost
-- that fades out under the flash (pet.ghost). A uid that is new to the list (join, equip, re-equip) never does.
local function refresh(player: Player)
	local state = followers[player]
	if not state then
		return
	end
	local old = state.pets
	local before = {} -- [uid] = pet record in the previous list
	for _, pet in old do
		if pet.uid then
			before[pet.uid] = pet
		end
	end
	local wanted = PetConfig.DecodeEquipped(player:GetAttribute(PetConfig.AttributeName))
	local names = PetConfig.DecodeNames(player:GetAttribute(PetConfig.NamesAttribute)) -- P3b
	local pets, metrics = {}, {}
	for index, entry in wanted do
		if index > MAX_PETS then
			break
		end
		local pet
		for i, candidate in old do
			if candidate.key == entry.key then
				pet = table.remove(old, i)
				break
			end
		end
		if not pet then
			pet = makePet(entry, entry.uid and names[entry.uid])
			local previous = entry.uid and before[entry.uid]
			if pet and previous and entry.level > previous.level then
				pet.levelUpUntil = os.clock() + LEVEL_UP_WINDOW
				local i = table.find(old, previous)
				if i then
					table.remove(old, i) -- its model lives on as the ghost
				end
				if previous.moment then
					previous.moment:Cancel() -- a second level-up during the first moment
					previous.moment = nil
				end
				if previous.ghost then
					previous.ghost.model:Destroy()
					previous.ghost = nil
				end
				wake(previous) -- the old look fades out with open eyes, without a 💤
				pet.ghost = previous
			end
		end
		if pet then
			pet.model.Name = player.Name .. "_" .. entry.kind
			table.insert(pets, pet)
			table.insert(metrics, pet.metrics)
		end
	end
	for _, pet in old do
		discard(pet)
	end
	for index, offset in PetLook.Slots(metrics) do
		pets[index].offset = offset
	end
	state.pets = pets
end

-- Writes the labels of a player's pets again: language or names changed ("Mochi Lv 12 ★", P3b; the names come from the owner's
-- PetConfig.NamesAttribute, filtered by the server).
local function relabel(player: Player)
	local follower = followers[player]
	if not follower then
		return
	end
	local names = PetConfig.DecodeNames(player:GetAttribute(PetConfig.NamesAttribute))
	for _, pet in follower.pets do
		local gui = pet.model and pet.model:FindFirstChild("Label")
		local text = gui and gui:FindFirstChildOfClass("TextLabel")
		if text then
			text.Text = PetLook.LabelText(pet.kind, pet.level, pet.uid and names[pet.uid])
		end
	end
end

local function track(player: Player)
	if followers[player] then
		return
	end
	followers[player] = { pets = {}, anchor = nil }
	player:GetAttributeChangedSignal(PetConfig.AttributeName):Connect(function()
		refresh(player)
	end)
	player:GetAttributeChangedSignal(PetConfig.NamesAttribute):Connect(function()
		relabel(player)
	end)
	refresh(player)
end

local function untrack(player: Player)
	local state = followers[player]
	if state then
		followers[player] = nil
		for _, pet in state.pets do
			discard(pet)
		end
	end
end

Players.PlayerAdded:Connect(track)
Players.PlayerRemoving:Connect(untrack)

-- the labels ("Cat Lv 12 ★") follow the player's language (L2)
Locale.Changed:Connect(function()
	for player in followers do
		relabel(player)
	end
end)
for _, player in Players:GetPlayers() do
	track(player)
end

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	local alpha = 1 - math.exp(-FOLLOW_SPEED * dt)
	runBlend += ((if running then 1 else 0) - runBlend) * (1 - math.exp(-RUN_BLEND_SPEED * dt))
	local camera = workspace.CurrentCamera
	local cameraPosition = camera and camera.CFrame.Position
	for player, state in followers do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		-- another player far from the camera (usually on another stage): their pets cost a PivotTo of every part each
		-- frame but are a few pixels at most, so they leave the world like the pets of a player without a character
		local culled = false
		if root and cameraPosition and player ~= LocalPlayer then
			local limit = if state.culled then CULL_DISTANCE else CULL_DISTANCE + CULL_HYSTERESIS
			culled = (root.Position - cameraPosition).Magnitude > limit
		end
		state.culled = culled
		if not root or culled or #state.pets == 0 then
			-- no character (dead, respawning, streamed out) or far away: hide the pets and jump back when they return
			state.anchor = nil
			state.stillSince = nil
			state.restSince = nil
			for _, pet in state.pets do
				pet.guideLast, pet.guideBack = nil, nil
				if pet.settled or pet.settle > 0 then
					wake(pet)
				end
				if pet.model.Parent ~= nil then
					pet.model.Parent = nil
				end
				if pet.ghost and pet.ghost.model.Parent ~= nil then
					pet.ghost.model.Parent = nil
				end
				if pet.moment then
					-- a level-up moment needs Pose every frame; one that leaves the view is cut short (it cleans up its effects)
					pet.moment:Cancel()
					pet.moment = nil
				end
			end
			continue
		end
		local target
		local plot = GardenConfig.PlotOf(player)
		local parked = false
		if plot then
			local spot = plot:PointToObjectSpace(root.Position)
			parked = math.abs(spot.X) <= PARK_X
				and math.abs(spot.Y) <= PARK_MAX_Y
				and spot.Z <= PARK_BACK_Z
				and spot.Z >= (if state.parked then PARK_LEAVE_Z else PARK_ENTER_Z)
		end
		if parked then
			target = plot * CFrame.new(0, PARK_HEIGHT, PARK_Z) * CFrame.Angles(0, math.pi, 0) -- faces the field
		else
			local look = root.CFrame.LookVector
			local yaw = math.atan2(-look.X, -look.Z)
			target = CFrame.new(root.Position + Vector3.new(0, HEIGHT, 0)) * CFrame.Angles(0, yaw, 0)
		end
		if parked ~= (state.parked == true) then
			state.glide = true -- the pets travel between the owner and the parking spot at a gentler pace
		end
		state.parked = parked
		local anchor = state.anchor
		if not anchor or (anchor.Position - target.Position).Magnitude > SNAP_DISTANCE then
			anchor = target
			state.glide = false
		else
			if state.glide and (anchor.Position - target.Position).Magnitude < GLIDE_DONE then
				state.glide = false
			end
			anchor = anchor:Lerp(target, if state.glide then 1 - math.exp(-GLIDE_SPEED * dt) else alpha)
		end
		state.anchor = anchor
		local blend = if player == LocalPlayer then runBlend else 0
		-- rest (PL4): parked and arrived, or the owner stood still STILL_AFTER seconds; never during the local player's run
		local velocity = root.AssemblyLinearVelocity
		if Vector3.new(velocity.X, 0, velocity.Z).Magnitude > STILL_SPEED or math.abs(velocity.Y) > 2 then
			state.stillSince = nil
		elseif not state.stillSince then
			state.stillSince = now
		end
		local resting = blend < 0.01
			and ((parked and not state.glide) or (not parked and state.stillSince ~= nil and now - state.stillSince >= STILL_AFTER))
		if not resting then
			state.restSince = nil
		elseif not state.restSince then
			state.restSince = now
		end
		local napOk = state.restSince ~= nil and now - state.restSince >= NAP_AFTER
		-- the Bush Hunt guide: the local player's best pet, while PetGuide is on
		local guidePet = nil
		if player == LocalPlayer and PetGuide.On() then
			local guideIndex = HuntConfig.Guide(state.pets)
			guidePet = guideIndex and state.pets[guideIndex]
		end
		for _, pet in state.pets do
			local bob = math.sin(now * pet.bobSpeed + pet.phase) * pet.bobHeight
			local base = anchor * CFrame.new(pet.offset + Vector3.new(0, bob, RUN_BACK * blend))
			local routine = pet.routine
			local shut = false
			local guided: CFrame? = if pet == guidePet then PetGuide.Place(pet, root, dt, now, groundBelow) else nil
			if guided then
				pet.guideLast, pet.guideBack = guided, nil
				if pet.settled or pet.settle > 0 then
					wake(pet) -- out of its rest at once: no routine for the guide
				end
			elseif pet.guideLast then
				pet.guideBack = (pet.guideBack or 0) + dt / GUIDE_RETURN_TIME
				if pet.guideBack >= 1 then
					pet.guideLast, pet.guideBack = nil, nil
				end
			end
			local wantRest = resting and not pet.moment and not pet.levelUpUntil and not guided and not pet.guideLast
			-- the ground under the spot: every frame while sinking (the anchor may still glide onto a step or path), then
			-- every GROUND_RECHECK seconds; none within reach keeps (or lifts) the pet floating
			if wantRest and not pet.noGround and (pet.settle < 1 or now >= (pet.groundAt or 0)) then
				local spot = anchor * CFrame.new(pet.offset)
				pet.groundY = groundBelow(spot.Position)
				pet.noGround = pet.groundY == nil
				pet.groundAt = now + GROUND_RECHECK
			end
			local settleTo = if wantRest and pet.groundY then 1 else 0
			pet.settle = math.clamp(pet.settle + (if settleTo > pet.settle then dt / SETTLE_TIME else -dt / WAKE_TIME), 0, 1)
			if pet.settled and settleTo == 0 then
				pet.settled = false
				routine:Stop()
			end
			if not wantRest then
				pet.noGround = false
				if pet.settle == 0 then
					pet.groundY = nil
				end
			end
			if pet.settle > 0 and pet.groundY then
				local spot = anchor * CFrame.new(pet.offset)
				local rest = CFrame.new(spot.X, pet.groundY - routine.bottom, spot.Z) * spot.Rotation
				if pet.settle >= 1 and not pet.settled then
					pet.settled = true
					routine:Start(now)
				end
				local pose = CFrame.identity
				if pet.settled then
					pose, shut = routine:Pose(now, napOk)
				end
				base = base:Lerp(rest * pose, smooth(pet.settle))
			end
			if guided then
				base = guided
			elseif pet.guideLast then
				base = pet.guideLast:Lerp(base, smooth(pet.guideBack or 0)) -- glides back to the formation
			end
			if pet.model.Parent ~= folder then
				pet.model.Parent = folder
			end
			if pet.levelUpUntil then
				-- a pet hidden since its level-up (owner without a character) misses the moment instead of replaying it late
				local ghost = pet.ghost
				pet.ghost = nil
				if os.clock() <= pet.levelUpUntil then
					pet.moment = PetLook.LevelUp(pet.model, pet.kind, pet.level, ghost and ghost.model, ghost and ghost.fade)
				elseif ghost then
					ghost.model:Destroy()
				end
				pet.levelUpUntil = nil
			end
			-- level-up moment: spin and rise on top of the normal pose, the new look fades in under the flash
			local cframe, momentFade = base, 0
			if pet.moment then
				cframe, momentFade = pet.moment:Pose(base)
				if pet.moment.done then
					pet.moment = nil
				end
			end
			pet.model:PivotTo(cframe)

			-- camera fade (client only): the whole pet is either solid or faded, never half of it; the camera has to come
			-- FADE_ENTER close to fade it and go FADE_EXIT away to bring it back, and the switch is a short tween
			local far = false
			local camFaded = false
			local near = false
			if cameraPosition then
				local centerDistance = (cameraPosition - cframe:PointToWorldSpace(pet.metrics.center)).Magnitude
				camFaded = centerDistance - pet.metrics.size.X / 2 < (if pet.camFaded then FADE_EXIT else FADE_ENTER)
				-- distance LOD with a little hysteresis so a pet at the border does not flicker
				far = centerDistance > PetLook.LodDistance - (if pet.far then LOD_HYSTERESIS else 0)
				near = centerDistance <= PetRoutine.BlinkDistance
			end
			pet.camFaded = camFaded
			local camTarget = if camFaded then FADE_MAX else 0
			pet.camFade += math.clamp(camTarget - pet.camFade, -FADE_SPEED * dt, FADE_SPEED * dt)
			local fade = math.max(pet.camFade, RUN_FADE * blend, momentFade)
			pet.far = far
			if pet.fx then
				PetLook.UpdateFx(pet.fx, now, far, fade >= FX_FADE_LIMIT)
			end
			if math.abs(fade - pet.fade) > 0.01 or (fade == 0 and pet.fade ~= 0) then
				pet.fade = fade
				for _, part in pet.parts do
					part.LocalTransparencyModifier = fade
				end
			end
			-- eyes after the fade (it wrote every part's LocalTransparencyModifier); open during a level-up moment (PL4)
			local eyesShut = if pet.moment then false else routine:EyesShut(now, shut, near)
			routine:SetEyes(eyesShut, pet.fade)
		end
	end
end)
