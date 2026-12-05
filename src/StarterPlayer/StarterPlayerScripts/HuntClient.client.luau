-- HuntClient (FM4, docs/BUSH_HUNT.md): the hunts (Bush Hunt, Water Garden) on this player's screen. Everything here is local: the
-- server (HuntService) rolls the switches' spots and decides every Search / Press / Open; this script only shows what its answers mean.
--   * Run (ReplicatedStorage.Hunt.Run: state | nil): while a step is searching, every hiding spot of that step (bushes, reeds) carries
--     an (E) Search prompt on its Core (created here, client-only; no tapping in the world). A wrong spot shakes and drops a few
--     leaves; the right one parts its front leaves and shows a brass paw switch with an (E) Press prompt (the step's other Search
--     prompts go away).
--   * Press: the switch sinks. The last step's switch swings the gate open (DoorL / DoorR around their hinge edges) and stops it
--     colliding, in this view only (the Key Vault pattern); the chest gets an (E) Open prompt. An earlier step's switch starts the
--     next step (Water Garden: HuntWater sends the water down the next step's channel). Open: the lid tilts back, sparkles, a toast; a hunt
--     with a next one (HuntConfig.Next) also swings its back gate (`after.gate`) open, the same way as the gate.
--   * The run ending (state nil) or a new run (new `started`) puts the scene back exactly as authored.
--   * Hint levels (HuntConfig.StepHintLevel per step, never a step back within a step) go to PetGuide (the guide pet's movement,
--     PetFollow; held back at the start of a step with `hold`); where the guide cannot show the way (no pet, or it is not guiding) the
--     spots rustle instead (no-pet fallback, BUSH_HUNT §5).
-- Scene names: HuntConfig header. Parts it moves: spot leaves (every BasePart of a spot model but its Core), Gate / back gate DoorL / DoorR,
-- Chest.Lid; each one's authored CFrame (and CanCollide for doors) is kept on first sight and restored on every reset. A water hunt's
-- water, bridges and wheel: HuntWater (dry in every view until the run's own water flows).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local CropConfig = require(ReplicatedStorage:WaitForChild("CropConfig"))
local HuntConfig = require(ReplicatedStorage:WaitForChild("HuntConfig"))
if not require(ReplicatedStorage:WaitForChild("ReleaseConfig")).On("BushHunt") then
	return -- not released: HuntService hides the scene and makes no remotes
end
local Locale = require(ReplicatedStorage:WaitForChild("Locale"))
local PetConfig = require(ReplicatedStorage:WaitForChild("PetConfig"))
local StudStyle = require(ReplicatedStorage:WaitForChild("StudStyle"))
local UiKit = require(ReplicatedStorage:WaitForChild("UiKit"))
local UiSounds = require(ReplicatedStorage:WaitForChild("UiSounds"))
local HuntWater = require(script.Parent:WaitForChild("HuntWater"))
local PetGuide = require(script.Parent:WaitForChild("PetGuide"))

local remotes = ReplicatedStorage:WaitForChild("Hunt")
local searchEvent = remotes:WaitForChild("Search")
local pressEvent = remotes:WaitForChild("Press")
local openEvent = remotes:WaitForChild("Open")
local runEvent = remotes:WaitForChild("Run")
local resultEvent = remotes:WaitForChild("Result")

local player = Players.LocalPlayer

local hunt = HuntConfig.Default

local TICK_SECONDS = 0.25 -- hint levels, rustles, the guide's info
local TRIGGER_GAP = 0.3 -- least seconds between two triggers of one prompt (the server rate-limits too)
local COLOR_OK = StudStyle.Text.Ok
local COLOR_ERROR = StudStyle.Text.Error
local TOAST_SECONDS = 2.5
local REWARD_SECONDS = 6

local SHAKE_SECONDS = 0.5 -- a wrong search
local SHAKE_AMPLITUDE = 0.32 -- studs
local RUSTLE_SECONDS = 0.6 -- the hint's gentler shake
local RUSTLE_AMPLITUDE = 0.14
local LEAF_COUNT = 4
local PART_SECONDS = 0.5 -- the right bush's front leaves part
local PART_SPREAD = 1.4 -- studs sideways
local SWITCH_RISE_SECONDS = 0.45
local SWITCH_SINK = 0.4 -- studs
local SWITCH_OUT = 3.8 -- studs from the bush's Core towards the player
local SWITCH_SINK_SECONDS = 0.25
local GATE_ANGLE = 100 -- degrees
local GATE_SECONDS = 1
local LID_ANGLE = 110
local LID_SECONDS = 0.7
local GUIDED_RUSTLE_GAP = 2.5 -- seconds between rustles of the right bush at level 3
local LANDMARK_RUSTLE_GAP = 4 -- seconds between rustles at the right landmark at level 2 (no guide)
local GUIDELESS_AFTER = 1.5 -- seconds a pet owner's guide may be inactive in the area before the no-pet fallback takes over

local BRASS = Color3.fromRGB(200, 160, 60)
local BRASS_DARK = Color3.fromRGB(165, 125, 40)
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

local REJECT_KEYS = {
	far = "hunt.reject.far",
	state = "hunt.reject.state",
	unknown = "hunt.reject.unknown",
}

-- ---- toast: reward and refusals, one label at the bottom of the screen ----
local toastLabel = Instance.new("TextLabel")
toastLabel.Name = "Toast"
toastLabel.AnchorPoint = Vector2.new(0.5, 1)
toastLabel.Position = UDim2.new(0.5, 0, 1, -120)
toastLabel.Size = UDim2.new(0.9, 0, 0, 0)
toastLabel.AutomaticSize = Enum.AutomaticSize.Y -- the reward is two lines, longer in Czech
toastLabel.BackgroundColor3 = Color3.fromRGB(32, 32, 32)
toastLabel.BackgroundTransparency = 0.15
toastLabel.Font = Enum.Font.GothamBold
toastLabel.TextSize = 18
toastLabel.TextColor3 = Color3.new(1, 1, 1)
toastLabel.TextWrapped = true
toastLabel.Text = ""
toastLabel.Visible = false
local toastCorner = Instance.new("UICorner")
toastCorner.CornerRadius = UDim.new(0, 10)
toastCorner.Parent = toastLabel
local toastPadding = Instance.new("UIPadding")
toastPadding.PaddingTop = UDim.new(0, 8)
toastPadding.PaddingBottom = UDim.new(0, 8)
toastPadding.PaddingLeft = UDim.new(0, 12)
toastPadding.PaddingRight = UDim.new(0, 12)
toastPadding.Parent = toastLabel
local toastLimit = Instance.new("UISizeConstraint")
toastLimit.MaxSize = Vector2.new(420, math.huge)
toastLimit.Parent = toastLabel
local toastGui = Instance.new("ScreenGui")
toastGui.Name = "HuntToast"
toastGui.ResetOnSpawn = false
toastGui.AutoLocalize = false -- translated by Locale (L1)
toastGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
toastGui.DisplayOrder = 6
toastLabel.Parent = toastGui
toastGui.Parent = player:WaitForChild("PlayerGui")

local toast = UiKit.Toast(toastLabel, TOAST_SECONDS, 0.3)

-- ---- state ----
-- the run as the server sent it (nil = none)
local run: {
	hunt: string?,
	step: number,
	steps: number,
	trail: { string }, -- the spot of each step so far (the last one = bush)
	bush: string,
	started: number,
	stepStarted: number,
	wrong: number, -- this step's wrong searches
	phase: string,
}? = nil

type Piece = { inst: Instance, parts: { { part: BasePart, home: CFrame, collide: boolean } }, pivot: CFrame, size: Vector3 }
type Bush = {
	id: string, -- "<Group>/<Spot>" (what the server knows)
	key: string, -- "<hunt>:<id>" (the key in `bushes`: two hunts may share an id)
	hunt: string,
	step: number,
	landmark: string, -- the group (landmark, channel)
	model: Model,
	core: BasePart,
	leaves: { { part: BasePart, home: CFrame } },
	prompt: ProximityPrompt?,
	token: number, -- bumped by every effect on the leaves: an older one stops writing
	parted: boolean,
}

local scene: { hunt: any, folder: Instance, gate: Instance, chest: Instance }? = nil
local bushes: { [string]: Bush } = {} -- by key, kept across runs (authored homes)
local pieces: { [Instance]: Piece } = {} -- doors and the lid, kept across runs

-- a step's paw switch as this view shows it
type Switch = {
	parts: { { part: BasePart, home: CFrame } }?,
	model: Model?,
	prompt: ProximityPrompt?,
	rise: number, -- the switch's height offsets (placeSwitch)
	sink: number,
	revealed: boolean,
	pressed: boolean,
}

-- what this run's view has already shown (each step happens once; the Result and the Run state may arrive in either order)
local view = {
	switches = {} :: { [number]: Switch },
	chestPrompt = nil :: ProximityPrompt?,
	gateOpen = false,
	chestOpen = false,
	nextOpen = false, -- the back gate to the next hunt
}

local function switchOf(step: number): Switch
	local switch = view.switches[step]
	if not switch then
		switch = { parts = nil, model = nil, prompt = nil, rise = 0, sink = 0, revealed = false, pressed = false }
		view.switches[step] = switch
	end
	return switch
end

local function keyOf(huntId: string, id: string): string
	return huntId .. ":" .. id
end

local generation = 0 -- bumped by every reset: running animations of an earlier run stop
local maxLevel = 0 -- the highest hint level of this step
local maxLevelStep = 0 -- the step maxLevel belongs to
local lastRustle = 0
local guideOn = false
local inactiveSeconds = 0 -- how long the guide has not been active while the player is in the area

-- ---- helpers ----
local function ease(alpha: number): number
	return TweenService:GetValue(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
end

-- Calls step(alpha 0..1) every frame for `seconds`, then done(). Stops silently when a reset happens meanwhile (the reset
-- restores the scene itself).
local function animate(seconds: number, step: (number) -> (), done: (() -> ())?)
	local mine = generation
	local started = os.clock()
	local connection: RBXScriptConnection? = nil
	connection = RunService.Heartbeat:Connect(function()
		if mine ~= generation then
			(connection :: RBXScriptConnection):Disconnect()
			return
		end
		local alpha = math.clamp((os.clock() - started) / seconds, 0, 1)
		step(alpha)
		if alpha >= 1 then
			(connection :: RBXScriptConnection):Disconnect()
			if done then
				done()
			end
		end
	end)
end

local function unitOr(v: Vector3, fallback: Vector3): Vector3
	return if v.Magnitude > 1e-3 then v.Unit else fallback
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function rootPosition(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	for key, value in props do
		(part :: any)[key] = value
	end
	return part
end

-- A short burst of sparkles at `position` (a client-only invisible part that cleans itself up)
local function burst(position: Vector3, count: number)
	local holder = makePart({ Name = "HuntSparkle", Size = Vector3.one * 0.2, Transparency = 1, CFrame = CFrame.new(position) })
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = SPARKLE_TEXTURE
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.6, 1.1)
	emitter.Speed = NumberRange.new(6, 12)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -8, 0)
	emitter.LightEmission = 1
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 240, 160), Color3.fromRGB(255, 200, 80))
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	emitter.Parent = holder
	holder.Parent = workspace
	emitter:Emit(count)
	Debris:AddItem(holder, 2.5)
end

-- ---- prompts ----
local labelled: { [ProximityPrompt]: { action: string, object: string } } = setmetatable({}, { __mode = "k" }) :: any

local function makePrompt(parent: BasePart, name: string, actionKey: string, objectKey: string, onTriggered: () -> ()): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.MaxActivationDistance = HuntConfig.PromptDistance
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.ActionText = Locale.T(actionKey)
	prompt.ObjectText = Locale.T(objectKey)
	labelled[prompt] = { action = actionKey, object = objectKey }
	local last = 0
	prompt.Triggered:Connect(function(who)
		if who ~= player then
			return
		end
		local now = os.clock()
		if now - last < TRIGGER_GAP then
			return
		end
		last = now
		onTriggered()
	end)
	prompt.Parent = parent
	return prompt
end

Locale.Changed:Connect(function()
	for prompt, keys in labelled do
		if prompt.Parent then
			prompt.ActionText = Locale.T(keys.action)
			prompt.ObjectText = Locale.T(keys.object)
		end
	end
end)

local function destroyPrompt(prompt: ProximityPrompt?)
	if prompt then
		prompt:Destroy()
	end
end

-- ---- scene lookup ----
local function findScene(): boolean
	if scene and scene.hunt == hunt and scene.folder.Parent then
		return true
	end
	scene = nil
	local folder = workspace:FindFirstChild(hunt.folder)
	local gate = folder and folder:FindFirstChild("Gate")
	local chest = folder and folder:FindFirstChild("Chest")
	if not (folder and HuntConfig.StepFolder(hunt, 1) and gate and chest) then
		return false -- not there yet (streaming) or no hunt in this place: retried every tick
	end
	scene = { hunt = hunt, folder = folder, gate = gate, chest = chest }
	return true
end

-- A water hunt's scene is dry in this view until the run's own water flows (also before any run: other players' water is theirs)
-- strong keys: a weak Instance key can vanish while the folder lives, and a second Dry would cut a flowing run's water
local dried: { [Instance]: boolean } = {}
local function dryWaterScenes()
	if not game:IsLoaded() then
		return -- HuntWater keeps a scene's parts on first sight: wait until all of it has replicated
	end
	for _, other in HuntConfig.Hunts do
		local folder = other.water and workspace:FindFirstChild(other.folder)
		if folder and not dried[folder] then
			dried[folder] = true
			HuntWater.Dry(folder)
		end
	end
end

-- The authored state of a door or the lid, kept the first time it is seen (before anything moved it)
local function capture(inst: Instance): Piece
	local existing = pieces[inst]
	if existing then
		return existing
	end
	local parts = {}
	if inst:IsA("BasePart") then
		table.insert(parts, { part = inst, home = inst.CFrame, collide = inst.CanCollide })
	end
	for _, descendant in inst:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, { part = descendant, home = descendant.CFrame, collide = descendant.CanCollide })
		end
	end
	local pivot, size
	if inst:IsA("Model") then
		pivot, size = inst:GetPivot(), inst:GetExtentsSize()
	elseif inst:IsA("BasePart") then
		pivot, size = inst.CFrame, inst.Size
	else
		pivot, size = CFrame.new(), Vector3.one
	end
	local piece = { inst = inst, parts = parts, pivot = pivot, size = size }
	pieces[inst] = piece
	return piece
end

-- Turns every part of `piece` about `axis` through `point` by `angle` (from its authored CFrames)
local function rotatePiece(piece: Piece, point: Vector3, axis: Vector3, angle: number)
	local turn = CFrame.new(point) * CFrame.fromAxisAngle(axis, angle) * CFrame.new(-point)
	for _, entry in piece.parts do
		if entry.part.Parent then
			entry.part.CFrame = turn * entry.home
		end
	end
end

-- ---- bushes ----
local function restoreBush(bush: Bush)
	bush.parted = false
	for _, entry in bush.leaves do
		if entry.part.Parent then
			entry.part.CFrame = entry.home
		end
	end
end

local function landmarkOf(bushId: string): string?
	return HuntConfig.GroupOf(bushId)
end

local function bushOf(id: string?): Bush?
	return if id then bushes[keyOf(hunt.id, id)] else nil
end

local function onSearch(bush: Bush)
	searchEvent:FireServer(bush.id)
end

-- Adds the spots the scene has now (every step's; later ones when they stream in) and, while the run's step is searching, the
-- prompts of that step's spots.
local function refreshBushes()
	for step, config in hunt.steps do
		for _, id in HuntConfig.SpotIds(hunt, step) do
			local key = keyOf(hunt.id, id)
			local bush = bushes[key]
			if not bush then
				local model = HuntConfig.FindSpot(hunt, step, id)
				local core = model and (model.PrimaryPart or model:FindFirstChild("Core"))
				local landmark = landmarkOf(id)
				if model and core and core:IsA("BasePart") and landmark then
					local leaves = {}
					for _, descendant in model:GetDescendants() do
						if descendant:IsA("BasePart") and descendant ~= core then
							table.insert(leaves, { part = descendant, home = descendant.CFrame })
						end
					end
					bush = {
						id = id,
						key = key,
						hunt = hunt.id,
						step = step,
						landmark = landmark,
						model = model,
						core = core,
						leaves = leaves,
						prompt = nil,
						token = 0,
						parted = false,
					}
					bushes[key] = bush
				end
			end
			if bush and run and step == run.step and run.phase == "search" and not bush.prompt and not switchOf(step).revealed then
				local captured = bush
				bush.prompt = makePrompt(captured.core, "HuntSearch", "hunt.prompt.search.action", config.object, function()
					onSearch(captured)
				end)
			end
		end
	end
end

-- The Search prompts of step `step`'s spots (nil: every spot's)
local function removeSearchPrompts(step: number?)
	for _, bush in bushes do
		if step == nil or bush.step == step then
			destroyPrompt(bush.prompt)
			bush.prompt = nil
		end
	end
end

-- A few leaves fall from the bush's top (client-only parts in the bush's own colours)
local function dropLeaves(bush: Bush)
	if #bush.leaves == 0 then
		return
	end
	local boxCFrame, boxSize = bush.model:GetBoundingBox()
	local top = boxCFrame.Position.Y + boxSize.Y * 0.35
	local falling = {}
	for _ = 1, LEAF_COUNT do
		local source = bush.leaves[math.random(1, #bush.leaves)].part
		local start = Vector3.new(
			boxCFrame.Position.X + (math.random() - 0.5) * boxSize.X * 0.6,
			top - math.random() * boxSize.Y * 0.3,
			boxCFrame.Position.Z + (math.random() - 0.5) * boxSize.Z * 0.6
		)
		local leaf = makePart({
			Name = "HuntLeaf",
			Size = Vector3.new(0.5, 0.1, 0.35),
			Color = source.Color,
			Material = source.Material,
			CFrame = CFrame.new(start),
		})
		leaf.Parent = workspace
		Debris:AddItem(leaf, 3) -- a reset in mid-fall stops the animation: this is the cleanup then
		table.insert(falling, {
			leaf = leaf,
			start = start,
			sway = (math.random() - 0.5) * 2,
			phase = math.random() * 6,
			spin = Vector3.new(math.random() * 6, math.random() * 6, math.random() * 3),
			drop = math.clamp(top - bush.core.Position.Y, 1.5, 6),
		})
	end
	animate(1.1, function(alpha)
		for _, item in falling do
			local x = math.sin(alpha * 7 + item.phase) * 0.5 + item.sway * alpha
			local position = item.start + Vector3.new(x, -item.drop * alpha * alpha, 0)
			item.leaf.CFrame = CFrame.new(position) * CFrame.Angles(item.spin.X * alpha, item.spin.Y * alpha, item.spin.Z * alpha)
		end
	end, function()
		for _, item in falling do
			item.leaf:Destroy()
		end
	end)
end

-- Shakes the bush's leaves around their own positions (a damped wobble); restored exactly at the end.
local function shake(bush: Bush, seconds: number, amplitude: number, leavesFall: boolean)
	if bush.parted then
		return
	end
	bush.token += 1
	local mine = bush.token
	animate(seconds, function(alpha)
		if bush.token ~= mine then
			return
		end
		local damp = 1 - alpha
		local t = alpha * seconds
		for index, entry in bush.leaves do
			if entry.part.Parent then
				local phase = index * 1.7
				local d = amplitude * damp * math.sin(t * 38 + phase)
				local offset = Vector3.new(d, d * 0.25 * math.cos(t * 31 + phase), d * 0.7 * math.sin(t * 27 + phase * 0.5))
				entry.part.CFrame = CFrame.new(offset) * entry.home * CFrame.Angles(0, 0, d * 0.12)
			end
		end
	end, function()
		if bush.token == mine then
			restoreBush(bush)
		end
	end)
	if leavesFall then
		dropLeaves(bush)
	end
end

-- The right bush: its leaves in front (towards the player) sink and spread so the switch shows
local function partBush(bush: Bush)
	bush.token += 1 -- a shake in progress stops
	restoreBush(bush)
	bush.parted = true
	local core = bush.core.Position
	local from = rootPosition()
	local toward = unitOr(flat((from or core + Vector3.zAxis) - core), Vector3.zAxis)
	local side = toward:Cross(Vector3.yAxis)
	local offsets: { [number]: Vector3 } = {}
	for index, entry in bush.leaves do
		local relative = entry.home.Position - core
		if relative:Dot(toward) > -1 then
			local sign = if relative:Dot(side) >= 0 then 1 else -1
			local sink = math.min(entry.part.Size.Y * 0.45, 1.6)
			offsets[index] = side * sign * PART_SPREAD - Vector3.yAxis * sink
		end
	end
	animate(PART_SECONDS, function(alpha)
		local e = ease(alpha)
		for index, offset in offsets do
			local entry = bush.leaves[index]
			if entry.part.Parent then
				entry.part.CFrame = entry.home + offset * e
			end
		end
	end)
end

-- ---- the paw switch ----
-- A flat vertical-axis disc (a Cylinder part has its axis along X)
local function disc(parent: Instance, name: string, cframe: CFrame, diameter: number, thickness: number, color: Color3): Part
	local part = makePart({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(thickness, diameter, diameter),
		CFrame = cframe * CFrame.Angles(0, 0, math.pi / 2),
		Material = Enum.Material.Metal,
		Color = color,
	})
	part.Parent = parent
	return part
end

-- The brass base (3 studs wide) with a paw print on top: 1 pad and 4 toes, toes pointing away from the player
local function buildSwitch(bush: Bush)
	local core = bush.core.Position
	local from = rootPosition()
	local forward = unitOr(flat(core - (from or core - Vector3.zAxis)), -Vector3.zAxis)
	-- just in front of the bush (towards the player), as if the parted leaves pushed it out: in the middle of the bush it stays hidden
	local spot = core - forward * SWITCH_OUT
	local base = CFrame.lookAt(spot, spot + forward) * CFrame.new(0, 0.3, 0)
	local model = Instance.new("Model")
	model.Name = "HuntSwitch"
	local plate = disc(model, "Base", base, 3, 0.6, BRASS)
	local top = 0.3 + 0.06 -- the print's discs sit on the plate's top face
	disc(model, "Pad", base * CFrame.new(0, top, 0.35), 1.3, 0.12, BRASS_DARK)
	for index, spot in { Vector2.new(-0.95, -0.3), Vector2.new(-0.35, -0.95), Vector2.new(0.35, -0.95), Vector2.new(0.95, -0.3) } do
		disc(model, "Toe" .. index, base * CFrame.new(spot.X, top, spot.Y), 0.55, 0.12, BRASS_DARK)
	end
	model.PrimaryPart = plate
	local parts = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(parts, { part = child, home = child.CFrame })
		end
	end
	model.Parent = scene and scene.folder or workspace
	return model, parts, plate
end

local function onPress()
	pressEvent:FireServer()
end

-- The switch rises out of the ground and sinks when pressed: both write the parts' height, so they share one sum
local function placeSwitch(switch: Switch)
	local offset = Vector3.new(0, switch.rise + switch.sink, 0)
	for _, entry in switch.parts or {} do
		entry.part.CFrame = entry.home + offset
	end
end

-- Whether step `step`'s switch has been pressed as far as the run says (an earlier step, or the last one once open)
local function pressedInRun(step: number): boolean
	return run ~= nil and (step < run.step or run.phase == "open" or run.phase == "done")
end

local function revealSwitch(bush: Bush)
	local switch = switchOf(bush.step)
	if switch.revealed then
		return
	end
	switch.revealed = true
	removeSearchPrompts(bush.step) -- the others stay silent from now on: the server counts only the step's search phase
	partBush(bush)
	local model, parts, plate = buildSwitch(bush)
	switch.model, switch.parts = model, parts
	switch.rise = -1.2 -- it rises out of the ground
	placeSwitch(switch)
	animate(SWITCH_RISE_SECONDS, function(alpha)
		switch.rise = -1.2 * (1 - ease(alpha))
		placeSwitch(switch)
	end)
	if not switch.pressed and not pressedInRun(bush.step) then
		switch.prompt = makePrompt(plate, "HuntPress", "hunt.prompt.press.action", "hunt.prompt.press.object", onPress)
	end
end

-- Swings a gate model's DoorL / DoorR open away from the player and stops it (and its Blocker) colliding, in this view only
local function swingGate(gate: Instance)
	local root = rootPosition()
	local swings = {}
	for _, name in { "DoorL", "DoorR" } do
		local door = gate:FindFirstChild(name)
		if door then
			local piece = capture(door)
			for _, entry in piece.parts do
				entry.part.CanCollide = false -- local only: the others' gates stay shut
			end
			local hinge = if (tonumber(door:GetAttribute("Hinge")) or 1) < 0 then -1 else 1
			local half = piece.size.X / 2
			local point = piece.pivot * Vector3.new(hinge * half, 0, 0)
			-- swing away from the side the player stands on (into the walled garden)
			local look = piece.pivot.LookVector
			local away = look
			if root then
				away = if (root - piece.pivot.Position):Dot(look) > 0 then -look else look
			end
			local free = -hinge * piece.pivot.RightVector * half * 2 -- hinge → the door's free edge
			local angle = math.rad(GATE_ANGLE)
			if CFrame.Angles(0, angle, 0):VectorToWorldSpace(free):Dot(away) < 0 then
				angle = -angle
			end
			table.insert(swings, { piece = piece, point = point, angle = angle })
		end
	end
	-- the invisible wall above the doors (no jumping over the shut gate) opens with them
	local blocker = gate:FindFirstChild("Blocker")
	if blocker then
		for _, entry in capture(blocker).parts do
			entry.part.CanCollide = false
		end
	end
	animate(GATE_SECONDS, function(alpha)
		local e = ease(alpha)
		for _, swing in swings do
			rotatePiece(swing.piece, swing.point, Vector3.yAxis, swing.angle * e)
		end
	end)
end

local function openGate()
	if view.gateOpen or not scene then
		return
	end
	view.gateOpen = true
	swingGate(scene.gate)
end

-- The back gate to the next hunt (BUSH_HUNT §10), behind the chest: it opens with the chest
local function openNextGate()
	if view.nextOpen or not scene then
		return
	end
	local nextHunt = HuntConfig.Next(hunt)
	local gate = nextHunt and scene.folder:FindFirstChild(nextHunt.after.gate)
	if not gate then
		return
	end
	view.nextOpen = true
	swingGate(gate)
end

-- Step `step`'s switch sinks; the last step's opens the gate (an earlier one's next step comes with the Run state: sync)
local function pressSwitch(step: number)
	local switch = switchOf(step)
	if switch.pressed then
		return
	end
	switch.pressed = true
	destroyPrompt(switch.prompt)
	switch.prompt = nil
	if switch.parts then
		animate(SWITCH_SINK_SECONDS, function(alpha)
			switch.sink = -SWITCH_SINK * ease(alpha)
			placeSwitch(switch)
		end)
	end
	if step >= #hunt.steps then
		openGate()
	end
end

-- ---- the chest ----
local function openChest()
	if view.chestOpen or not scene then
		return
	end
	view.chestOpen = true
	destroyPrompt(view.chestPrompt)
	view.chestPrompt = nil
	openNextGate()
	local chestBase = scene.chest:FindFirstChild("Base")
	if chestBase and chestBase:IsA("BasePart") then
		burst(chestBase.Position + Vector3.new(0, 2.5, 0), 28)
	end
	local lid = scene.chest:FindFirstChild("Lid")
	if not lid then
		return
	end
	local piece = capture(lid)
	local pivot, size = piece.pivot, piece.size
	local center = pivot.Position
	local root = rootPosition()
	-- the back edge: the lid's side that faces away from the player
	local away = if root then unitOr(flat(center - root), pivot.LookVector) else pivot.LookVector
	local normal, half = pivot.LookVector, size.Z / 2
	local best = -math.huge
	for _, candidate in {
		{ pivot.LookVector, size.Z / 2 },
		{ -pivot.LookVector, size.Z / 2 },
		{ pivot.RightVector, size.X / 2 },
		{ -pivot.RightVector, size.X / 2 },
	} do
		local score = candidate[1]:Dot(away)
		if score > best then
			best, normal, half = score, candidate[1], candidate[2]
		end
	end
	local point = center + normal * half - pivot.UpVector * (size.Y / 2)
	local axis = normal:Cross(pivot.UpVector)
	local angle = math.rad(LID_ANGLE)
	local front = -normal * half * 2 -- hinge → the lid's front edge: it must rise
	if CFrame.fromAxisAngle(axis, angle):VectorToWorldSpace(front).Y < 0 then
		angle = -angle
	end
	animate(LID_SECONDS, function(alpha)
		rotatePiece(piece, point, axis, angle * ease(alpha))
	end)
end

local function onOpen()
	openEvent:FireServer()
end

-- ---- reset ----
-- The scene back as authored and the view of the run forgotten (a new run starts)
local function resetView()
	generation += 1 -- running animations stop
	removeSearchPrompts()
	for _, bush in bushes do
		bush.token += 1
		restoreBush(bush)
	end
	for _, switch in view.switches do
		destroyPrompt(switch.prompt)
		if switch.model then
			switch.model:Destroy()
		end
	end
	destroyPrompt(view.chestPrompt)
	for _, piece in pieces do
		for _, entry in piece.parts do
			if entry.part.Parent then
				entry.part.CFrame = entry.home
				entry.part.CanCollide = entry.collide
			end
		end
	end
	for _, other in HuntConfig.Hunts do
		local folder = other.water and workspace:FindFirstChild(other.folder)
		if folder then
			HuntWater.Dry(folder)
		end
	end
	view.switches = {}
	view.chestPrompt = nil
	view.gateOpen, view.chestOpen, view.nextOpen = false, false, false
	maxLevel, maxLevelStep = 0, 0
	lastRustle = 0
	inactiveSeconds = 0
	if guideOn then
		guideOn = false
		PetGuide.Set(nil)
	end
end

-- The run ended (no run): prompts and the guide go, but an open gate and chest stay as they are, so a player still in the walled
-- garden is never shut in. The next run's first state resets the scene (resetView).
local function endView()
	removeSearchPrompts()
	for _, switch in view.switches do
		destroyPrompt(switch.prompt)
		switch.prompt = nil
	end
	destroyPrompt(view.chestPrompt)
	view.chestPrompt = nil
	if guideOn then
		guideOn = false
		PetGuide.Set(nil)
	end
end

-- Brings the view in line with the run's phase (idempotent: runs on every state and every tick, which also retries a scene
-- that was not streamed in yet). Result handlers play the same steps ahead of the state when they come first.
local function sync()
	if not run or not findScene() or not scene then
		return
	end
	refreshBushes()
	-- the steps before this one: their switches shown pressed (a resync or a missed Result)
	for step = 1, run.step - 1 do
		local bush = bushOf(run.trail[step])
		if bush then
			revealSwitch(bush)
		end
		pressSwitch(step)
	end
	-- a water hunt: from the second step on, the water runs down the second step's channel
	if hunt.water and run.step >= 2 and not HuntWater.Flowing(scene.folder) then
		local channel = landmarkOf(run.trail[2] or "")
		if channel then
			dried[scene.folder] = true
			HuntWater.Flow(scene.folder, channel)
		end
	end
	local phase = run.phase
	if phase ~= "search" then
		removeSearchPrompts()
		local bush = bushOf(run.bush)
		if bush then
			revealSwitch(bush)
		end
	end
	if phase == "open" or phase == "done" then
		pressSwitch(run.step)
	end
	local current = view.switches[run.step]
	if phase == "found" and current and current.model and not current.prompt and not current.pressed then
		local plate = current.model.PrimaryPart
		if plate then
			current.prompt = makePrompt(plate, "HuntPress", "hunt.prompt.press.action", "hunt.prompt.press.object", onPress)
		end
	end
	if phase == "open" and not view.chestPrompt and not view.chestOpen then
		local base = scene.chest:FindFirstChild("Base")
		if base and base:IsA("BasePart") then
			view.chestPrompt = makePrompt(base, "HuntOpen", "hunt.prompt.open.action", "hunt.prompt.open.object", onOpen)
		end
	end
	if phase == "done" then
		openChest()
	end
end

-- ---- remotes ----
local function showReject(reason: any)
	toast(Locale.Reject(reason, REJECT_KEYS), COLOR_ERROR)
end

local function rewardText(detail): (string?, number)
	local kind = detail.kind
	if kind == "none" then
		return Locale.T("hunt.toast.none"), REWARD_SECONDS
	end
	local lines = { Locale.T(if kind == "first" then "hunt.toast.first" else "hunt.toast.daily") }
	local coins = tonumber(detail.coins)
	if coins and coins > 0 then
		table.insert(lines, Locale.T("hunt.toast.coins", { count = coins }))
	end
	local seeds = detail.seeds
	if type(seeds) == "table" then
		local crop = CropConfig.ById[seeds.crop]
		local count = tonumber(seeds.count)
		if crop and count and count > 0 then
			table.insert(lines, Locale.T("hunt.toast.seeds", { crop = Locale.CropName(crop), count = count }))
		end
	end
	return table.concat(lines, "\n"), REWARD_SECONDS
end

resultEvent.OnClientEvent:Connect(function(key, ok, detail)
	if not ok then
		showReject(detail)
		return
	end
	if key == "search" then
		if type(detail) ~= "table" or type(detail.bush) ~= "string" then
			return
		end
		local bush = bushOf(detail.bush)
		if not bush then
			return
		end
		if detail.right == true then
			revealSwitch(bush)
		else
			shake(bush, SHAKE_SECONDS, SHAKE_AMPLITUDE, true)
		end
	elseif key == "press" then
		UiSounds.Play("Click")
		local step = if type(detail) == "table" and type(detail.step) == "number" then detail.step else (run and run.step or 1)
		pressSwitch(step)
	elseif key == "open" then
		openChest()
		if type(detail) == "table" then
			local text, seconds = rewardText(detail)
			if text then
				toast(text, COLOR_OK, seconds)
			end
		end
	end
end)

runEvent.OnClientEvent:Connect(function(state)
	if type(state) ~= "table" or type(state.started) ~= "number" or type(state.bush) ~= "string" then
		run = nil
		endView()
		return
	end
	local fresh = not run or run.started ~= state.started
	if fresh then
		run = nil
		resetView()
	end
	hunt = HuntConfig.Hunts[state.hunt] or HuntConfig.Default
	local trail = {}
	if type(state.trail) == "table" then
		for _, id in state.trail do
			if type(id) == "string" then
				table.insert(trail, id)
			end
		end
	end
	local step = math.clamp(tonumber(state.step) or 1, 1, #hunt.steps)
	run = {
		hunt = state.hunt,
		step = step,
		steps = #hunt.steps,
		trail = trail,
		bush = state.bush,
		started = state.started,
		stepStarted = tonumber(state.stepStarted) or state.started,
		wrong = tonumber(state.wrong) or 0,
		phase = if type(state.phase) == "string" then state.phase else "search",
	}
	sync()
end)

-- ---- hints, rustles and the guide ----
local function guidePetLevel(): number
	local _, level = HuntConfig.Guide(PetConfig.DecodeEquipped(player:GetAttribute(PetConfig.AttributeName)))
	return level
end

local function rustle(bush: Bush, sparkles: boolean)
	shake(bush, RUSTLE_SECONDS, RUSTLE_AMPLITUDE, false)
	if sparkles then
		burst(bush.core.Position + Vector3.new(0, 2, 0), 8)
	end
end

local function tick()
	dryWaterScenes()
	if not run then
		return -- resetView already turned the guide off
	end
	sync()
	local root = rootPosition()
	local rightBush = bushOf(run.bush)
	local landmark = landmarkOf(run.bush)
	local landmarkModel = HuntConfig.FindGroup(hunt, run.step, run.bush)
	local center = landmarkModel and landmarkModel:FindFirstChild("Center")
	local gate = scene and scene.gate
	local chestBase = scene and scene.chest:FindFirstChild("Base")
	local inArea = root ~= nil and HuntConfig.InArea(hunt, root)
	if not (inArea and rightBush and landmarkModel and gate and chestBase and chestBase:IsA("BasePart")) then
		if guideOn then
			guideOn = false
			PetGuide.Set(nil)
		end
		inactiveSeconds = 0
		return
	end

	local petLevel = guidePetLevel()
	local elapsed = workspace:GetServerTimeNow() - run.stepStarted
	local level = HuntConfig.StepHintLevel(hunt, run.step, elapsed, run.wrong, petLevel)
	if maxLevelStep ~= run.step then
		maxLevelStep, maxLevel = run.step, 0 -- the hints restart with each step
	end
	maxLevel = math.max(maxLevel, level) -- never a step back within a step
	local landmarkPosition = if center and center:IsA("BasePart") then center.Position else landmarkModel:GetPivot().Position
	PetGuide.Set({
		level = maxLevel,
		landmark = landmarkPosition,
		bush = rightBush.core.Position,
		phase = run.phase,
		gate = gate:GetPivot().Position,
		chest = chestBase.Position,
		hold = run.phase == "search" and maxLevel <= 1 and elapsed < HuntConfig.Hold(hunt, run.step),
	})
	guideOn = true

	if PetGuide.Active() then
		inactiveSeconds = 0
	else
		inactiveSeconds += TICK_SECONDS
	end
	if run.phase ~= "search" or switchOf(run.step).revealed then
		return
	end

	local now = os.clock()
	if maxLevel >= 3 and PetGuide.Active() then
		-- the guide noses the right bush: it rustles while the pet stands there
		if PetGuide.AtBush() and now - lastRustle >= GUIDED_RUSTLE_GAP then
			lastRustle = now
			rustle(rightBush, false)
		end
		return
	end
	-- no guide (no pet, or it is not guiding): the bushes give the hint themselves
	local guideless = petLevel == 0 or inactiveSeconds >= GUIDELESS_AFTER
	if not guideless then
		return
	end
	if maxLevel >= 3 then
		if now - lastRustle >= GUIDED_RUSTLE_GAP then
			lastRustle = now
			rustle(rightBush, true)
		end
	elseif maxLevel == 2 and now - lastRustle >= LANDMARK_RUSTLE_GAP then
		-- any bush of the right landmark: it narrows the place, not the bush
		local candidates = {}
		for _, bush in bushes do
			if bush.hunt == hunt.id and bush.step == run.step and bush.landmark == landmark then
				table.insert(candidates, bush)
			end
		end
		if #candidates > 0 then
			lastRustle = now
			rustle(candidates[math.random(1, #candidates)], false)
		end
	end
end

task.spawn(function()
	while true do
		task.wait(TICK_SECONDS)
		tick()
	end
end)
