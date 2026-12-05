-- HuntWater (FM4, docs/BUSH_HUNT.md §10): the Water Garden's water on this player's screen. Client only, cosmetic, local.
-- The scene is authored wet (water parts visible, bridges lowered) so Studio shows it; this module keeps every client's view dry
-- (water hidden, each channel's bridge folded up, the wheel still) until the player's own run sends the water:
--   HuntWater.Dry(folder)            the dry view (idempotent; also stops a flow in progress). The authored state of every part is
--                                    kept on first sight.
--   HuntWater.Flow(folder, channel)  the water runs from the sluice down the Stream, spins the Wheel when it reaches the fork, runs
--                                    down Channels.<channel>.Water and lowers that channel's Bridge when it passes it; afterwards
--                                    foam streaks keep moving down the water (the direction reads with the sound off). Once per dry.
--   HuntWater.Flowing(folder)        the channel flowing now, or nil.
-- Scene names: HuntConfig header (Stream / Wheel / Channels.<name>.Water / Bridge).

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local HuntWater = {}

local FLOW_SPEED = 26 -- studs/s of the water front
local FADE_SECONDS = 0.3 -- a water part fading in
local BRIDGE_RAISED = 80 -- degrees the bridge stands folded up
local BRIDGE_SECONDS = 1.3
local WHEEL_SPEED = 1.4 -- rad/s
local WHEEL_SPIN_UP = 1.5 -- seconds to full speed
local FOAM_SPEED = 13 -- studs/s
local FOAM_EVERY = 0.22 -- seconds between new streaks
local FOAM_MAX = 60
local FOAM_COLOR = Color3.fromRGB(235, 248, 255)
local SPLASH_COLOR = ColorSequence.new(Color3.fromRGB(200, 235, 255), Color3.fromRGB(90, 170, 230))

type Segment = { part: BasePart, home: number, a: Vector3, b: Vector3, width: number }
type Saved = { part: BasePart, home: CFrame, collide: boolean }
type Bridge = { parts: { Saved }, point: Vector3, axis: Vector3, angle: number }
type Channel = { water: { Segment }, bridge: Bridge? }
type Scene = {
	stream: { Segment },
	channels: { [string]: Channel },
	wheel: { parts: { Saved }, point: Vector3, axis: Vector3 }?,
	token: number,
	flowing: string?,
	foam: { { part: BasePart, lateral: number, travelled: number } },
	connection: RBXScriptConnection?,
}

-- Strong keys: a weak-keyed Instance entry can vanish while the folder lives (its Lua proxy is collected), and a scene rebuilt
-- then would keep the dried view as the authored one.
local scenes: { [Instance]: Scene } = {}

local function ease(alpha: number): number
	return TweenService:GetValue(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
end

-- The water parts `Water<n>` of a folder in flow order, each with its two ends along its long axis (top face), ordered so the
-- path runs on from the previous part.
local function segments(folder: Instance?, from: Vector3?): { Segment }
	local list = {}
	if not folder then
		return list
	end
	local parts = {}
	for _, child in folder:GetChildren() do
		local n = tonumber(string.match(child.Name, "^Water(%d+)$"))
		if n and child:IsA("BasePart") then
			table.insert(parts, { n = n, part = child })
		end
	end
	table.sort(parts, function(x, y)
		return x.n < y.n
	end)
	local last = from
	for index, entry in parts do
		local part: BasePart = entry.part
		local cf, size = part.CFrame, part.Size
		local long = if size.X >= size.Z then cf.RightVector * size.X / 2 else cf.LookVector * size.Z / 2
		local width = if size.X >= size.Z then size.Z else size.X
		local top = cf.Position + cf.UpVector * (size.Y / 2 + 0.06)
		local a, b = top - long, top + long
		-- the end nearer the previous part first (the first part: the end farther from the next part)
		if last then
			if (b - last).Magnitude < (a - last).Magnitude then
				a, b = b, a
			end
		else
			local nextEntry = parts[index + 1]
			if nextEntry and (a - nextEntry.part.Position).Magnitude < (b - nextEntry.part.Position).Magnitude then
				a, b = b, a
			end
		end
		table.insert(list, { part = part, home = part.Transparency, a = a, b = b, width = width })
		last = b
	end
	return list
end

local function saveParts(model: Instance): { Saved }
	local saved = {}
	local all = model:GetDescendants()
	if model:IsA("BasePart") then
		table.insert(all, model)
	end
	for _, d in all do
		if d:IsA("BasePart") then
			table.insert(saved, { part = d, home = d.CFrame, collide = d.CanCollide })
		end
	end
	return saved
end

local function bridgeOf(model: Instance?): Bridge?
	local deck = model and model:IsA("Model") and (model.PrimaryPart or model:FindFirstChild("Deck"))
	if not (deck and deck:IsA("BasePart")) then
		return nil
	end
	local cf, size = deck.CFrame, deck.Size
	-- the hinge: the deck's far edge (along its LookVector), bottom face
	local point = cf.Position + cf.LookVector * (size.Z / 2) - cf.UpVector * (size.Y / 2)
	local axis = cf.RightVector
	local angle = math.rad(BRIDGE_RAISED)
	local near = -cf.LookVector * size.Z -- hinge → the near end: it must rise
	if CFrame.fromAxisAngle(axis, angle):VectorToWorldSpace(near).Y < 0 then
		angle = -angle
	end
	return { parts = saveParts(model :: Instance), point = point, axis = axis, angle = angle }
end

local function sceneOf(folder: Instance): Scene
	local existing = scenes[folder]
	if existing then
		return existing
	end
	local stream = segments(folder:FindFirstChild("Stream"), nil)
	local fork = if #stream > 0 then stream[#stream].b else nil
	local channels = {}
	local channelsFolder = folder:FindFirstChild("Channels")
	if channelsFolder then
		for _, channel in channelsFolder:GetChildren() do
			if channel:IsA("Model") then
				channels[channel.Name] = {
					water = segments(channel:FindFirstChild("Water"), fork),
					bridge = bridgeOf(channel:FindFirstChild("Bridge")),
				}
			end
		end
	end
	local wheel = nil
	local wheelModel = folder:FindFirstChild("Wheel")
	local axle = wheelModel and (wheelModel:IsA("Model") and wheelModel.PrimaryPart or wheelModel:FindFirstChild("Axle"))
	if wheelModel and axle and axle:IsA("BasePart") then
		wheel = { parts = saveParts(wheelModel), point = axle.Position, axis = axle.CFrame.RightVector }
	end
	local scene: Scene = { stream = stream, channels = channels, wheel = wheel, token = 0, flowing = nil, foam = {}, connection = nil }
	scenes[folder] = scene
	return scene
end

local function turnParts(parts: { Saved }, point: Vector3, axis: Vector3, angle: number, collide: boolean?)
	local turn = CFrame.new(point) * CFrame.fromAxisAngle(axis, angle) * CFrame.new(-point)
	for _, saved in parts do
		if saved.part.Parent then
			saved.part.CFrame = turn * saved.home
			if collide ~= nil then
				saved.part.CanCollide = collide and saved.collide
			end
		end
	end
end

local function setWater(list: { Segment }, visible: boolean)
	for _, segment in list do
		if segment.part.Parent then
			segment.part.Transparency = if visible then segment.home else 1
		end
	end
end

local function clearFoam(scene: Scene)
	if scene.connection then
		scene.connection:Disconnect()
		scene.connection = nil
	end
	for _, streak in scene.foam do
		streak.part:Destroy()
	end
	table.clear(scene.foam)
end

function HuntWater.Dry(folder: Instance)
	local scene = sceneOf(folder)
	scene.token += 1 -- a flow in progress stops writing
	scene.flowing = nil
	clearFoam(scene)
	setWater(scene.stream, false)
	for _, channel in scene.channels do
		setWater(channel.water, false)
		if channel.bridge then
			-- folded up: standing at the far bank, still solid (no crossing on it)
			turnParts(channel.bridge.parts, channel.bridge.point, channel.bridge.axis, channel.bridge.angle, true)
		end
	end
	if scene.wheel then
		turnParts(scene.wheel.parts, scene.wheel.point, scene.wheel.axis, 0)
	end
end

function HuntWater.Flowing(folder: Instance): string?
	local scene = scenes[folder]
	return scene and scene.flowing
end

-- A splash of droplets at `position`
local function splash(position: Vector3)
	local holder = Instance.new("Part")
	holder.Name = "HuntSplash"
	holder.Anchored, holder.CanCollide, holder.CanQuery, holder.CanTouch = true, false, false, false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = CFrame.new(position)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Speed = NumberRange.new(10, 18)
	emitter.SpreadAngle = Vector2.new(35, 35)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Acceleration = Vector3.new(0, -40, 0)
	emitter.Color = SPLASH_COLOR
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0.1) })
	emitter.Transparency = NumberSequence.new(0.1, 0.6)
	emitter.Parent = holder
	holder.Parent = workspace
	emitter:Emit(40)
	Debris:AddItem(holder, 2)
end

-- Points and running lengths of the path along `list`
local function pathOf(list: { Segment }): ({ Vector3 }, { number }, number)
	local points, lengths, total = {}, {}, 0
	for _, segment in list do
		for _, point in { segment.a, segment.b } do
			local last = points[#points]
			if last then
				total += (point - last).Magnitude
			end
			table.insert(points, point)
			table.insert(lengths, total)
		end
	end
	return points, lengths, total
end

local function pointAt(points: { Vector3 }, lengths: { number }, distance: number): (Vector3, Vector3)
	for index = 2, #points do
		if lengths[index] >= distance then
			local span = lengths[index] - lengths[index - 1]
			local alpha = if span > 0 then (distance - lengths[index - 1]) / span else 0
			local a, b = points[index - 1], points[index]
			return a:Lerp(b, alpha), (b - a)
		end
	end
	local n = #points
	return points[n], if n >= 2 then points[n] - points[n - 1] else Vector3.zAxis
end

function HuntWater.Flow(folder: Instance, channelName: string)
	local scene = sceneOf(folder)
	if scene.flowing then
		return
	end
	local channel = scene.channels[channelName]
	if not channel then
		return
	end
	scene.flowing = channelName
	scene.token += 1
	local mine = scene.token
	local route = table.clone(scene.stream)
	for _, segment in channel.water do
		table.insert(route, segment)
	end
	local points, lengths, total = pathOf(route)
	if #points >= 1 then
		splash(points[1] + Vector3.new(0, 0.5, 0))
	end

	-- when the front reaches each part (its start along the path), the fork (the stream's end) and the bridge
	local starts: { [BasePart]: number } = {}
	for index, segment in route do
		starts[segment.part] = lengths[index * 2 - 1] / FLOW_SPEED
	end
	local forkAt = if #scene.stream > 0 then lengths[#scene.stream * 2] / FLOW_SPEED else 0
	local bridgeAt = math.huge
	if channel.bridge then
		local best = math.huge
		for index = #scene.stream + 1, #route do
			local d = (route[index].a:Lerp(route[index].b, 0.5) - channel.bridge.point).Magnitude
			if d < best then
				best, bridgeAt = d, lengths[index * 2] / FLOW_SPEED
			end
		end
	end

	local started = os.clock()
	local nextFoam = 0
	local wheelAngle = 0
	local bridgeDone = false
	scene.connection = RunService.Heartbeat:Connect(function(dt)
		if scene.token ~= mine then
			return
		end
		local t = os.clock() - started
		-- the front: each water part fades in when the front reaches it
		for _, segment in route do
			local start = starts[segment.part]
			if segment.part.Parent and t >= start then
				local alpha = math.clamp((t - start) / FADE_SECONDS, 0, 1)
				segment.part.Transparency = 1 - (1 - segment.home) * alpha
			end
		end
		-- the wheel turns once the water reaches the fork, speeding up
		if scene.wheel and t >= forkAt then
			local speed = WHEEL_SPEED * math.clamp((t - forkAt) / WHEEL_SPIN_UP, 0, 1)
			wheelAngle += speed * dt
			turnParts(scene.wheel.parts, scene.wheel.point, scene.wheel.axis, wheelAngle)
		end
		-- the bridge comes down when the water passes it
		if channel.bridge and not bridgeDone and t >= bridgeAt then
			bridgeDone = true
			local bridge = channel.bridge
			local from = os.clock()
			local lowering: RBXScriptConnection? = nil
			lowering = RunService.Heartbeat:Connect(function()
				if scene.token ~= mine then
					(lowering :: RBXScriptConnection):Disconnect()
					return
				end
				local alpha = math.clamp((os.clock() - from) / BRIDGE_SECONDS, 0, 1)
				turnParts(bridge.parts, bridge.point, bridge.axis, bridge.angle * (1 - ease(alpha)), alpha >= 1)
				if alpha >= 1 then
					(lowering :: RBXScriptConnection):Disconnect()
				end
			end)
		end
		-- foam streaks follow the front (slower than it) all the way down: the flow's direction with the sound off
		if t >= nextFoam and #scene.foam < FOAM_MAX and #points >= 2 then
			nextFoam = t + FOAM_EVERY
			local part = Instance.new("Part")
			part.Name = "HuntFoam"
			part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
			part.Material = Enum.Material.SmoothPlastic
			part.Color = FOAM_COLOR
			part.Transparency = 0.25
			part.Size = Vector3.new(0.35, 0.08, 1.4)
			part.CFrame = CFrame.lookAt(points[1], points[2])
			part.Parent = folder
			table.insert(scene.foam, { part = part, lateral = (math.random() - 0.5) * 0.6, travelled = 0 })
		end
		for index = #scene.foam, 1, -1 do
			local streak = scene.foam[index]
			streak.travelled += FOAM_SPEED * dt
			if streak.travelled >= total then
				streak.part:Destroy()
				table.remove(scene.foam, index)
			else
				local position, direction = pointAt(points, lengths, streak.travelled)
				local flatDirection = Vector3.new(direction.X, 0, direction.Z)
				flatDirection = if flatDirection.Magnitude > 1e-3 then flatDirection.Unit else Vector3.zAxis
				local side = flatDirection:Cross(Vector3.yAxis)
				local width = 1.2
				for i = 1, #route do
					if streak.travelled <= lengths[i * 2] then
						width = route[i].width
						break
					end
				end
				local lateral = side * (streak.lateral * width)
				streak.part.CFrame = CFrame.lookAt(position + lateral, position + lateral + flatDirection)
			end
		end
	end)
end

return HuntWater
