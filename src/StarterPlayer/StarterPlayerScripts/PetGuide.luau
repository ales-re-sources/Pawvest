-- PetGuide (FM4, docs/BUSH_HUNT.md §5): where the Bush Hunt's guide pet walks and what it does. Client only, cosmetic, owner only.
-- HuntClient feeds it the run (Set: hint level, the right landmark and bush, the gate and chest, the run phase); PetFollow picks
-- the guide pet (HuntConfig.Guide) and every frame asks Place for its world pose instead of the formation / rest pose. All guide
-- state (position on the ground, heading, speed, timers) lives here.
-- The hint has to read with the sound off, so it is all movement and stops:
--   level 1 (scent), by the owner's smoothed flat velocity against the direction owner → right landmark:
--     walking towards it  → trots ~AHEAD studs ahead and every LOOK_EVERY_TOWARD s stops and looks back at the owner;
--     walking away from it → stops where it is, nose up towards the landmark, and glances back every LOOK_EVERY_AWAY s; once it
--                            has been out of the camera's view OUT_OF_VIEW_DELAY s (behind the owner: a phone shows little),
--                            it dashes FRONT_AHEAD studs in front of the owner as the camera sees it and keeps that spot,
--                            backing up as the owner walks, facing back towards the landmark with a hop every FRONT_HOP_EVERY s,
--                            so the "turn round" is seen on any screen;
--     standing still      → stands beside the owner, nose up / down (sniffing), body towards the landmark.
--   held (Info.hold, the start of a later step): stands beside the owner as when standing still, whatever they do.
--   level 2: waits at the landmark facing the owner, two quick hops every HOP_EVERY_FAR s while the owner is far.
--   level 3: stands at the right bush nosing it (nose down, small nudges); AtBush() is true while it is there.
--   found: sits by the bush facing the owner, little hops; open: dashes through the gate to the chest; done: waits by the chest.
-- While it shows a place (levels 2 / 3, the dash to the chest) and is off screen, an orange edge arrow with the pet's name points
-- at it (Hints.SetMarker, edge only); the camera is never turned for the player.
-- The pet walks on the ground (the caller's raycast helper); at level 1 it stays within LEASH of the owner (levels 2 / 3 and the
-- dash to the chest go to their place however far), and snaps next to an owner more than SNAP_DISTANCE away (teleport). Pets have no collisions, so it crosses hedges / doors.
-- It starts from where the pet floats (no jump in) and PetFollow glides it back to the formation when the guide ends.
-- The pet faces −Z in its own frame (PetRoutine); positive pitch = nose up.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Locale = require(ReplicatedStorage:WaitForChild("Locale"))
local PetConfig = require(ReplicatedStorage:WaitForChild("PetConfig"))
local Hints = require(script.Parent:WaitForChild("Hints"))

local PetGuide = {}

export type Info = {
	level: number, -- hint level 1..3
	landmark: Vector3, -- the right landmark's Center
	bush: Vector3, -- the right bush's Core
	phase: string, -- "search" | "found" | "open" | "done"
	gate: Vector3, -- the gate's middle, ground level
	chest: Vector3, -- the chest's Base
	hold: boolean?, -- the start of a later step (Water Garden): it stays beside its owner, so the player can lead
}

-- movement
local TROT_SPEED = 18 -- studs/s: a little faster than the player's 16, so it can trot ahead
local CATCHUP_SPEED = 26 -- level 1 towards: when it is more than 4 studs from its spot (it has to pass the walking owner)
local DASH_SPEED = 24 -- the dash to the chest
local ACCEL = 90 -- studs/s²
local APPROACH = 4 -- desired speed = distance × this (it slows down into its spot)
local TURN_RATE = math.rad(360) -- max turn, rad/s
local TURN_EASE = 12 -- 1/s: the turn eases out towards the target heading
local LEASH = 45 -- studs from the owner its goals are held within (not on the dash)
local SNAP_DISTANCE = 60 -- studs: farther from the owner than this (teleport) it jumps next to them
local SIDE_DISTANCE = 4 -- studs beside the owner (standing still, a snap)
local GROUND_EASE = 12 -- 1/s: smoothing of the ground height (steps, landing from the float)
local CLIMB_LIFT = 6 -- studs above its ground the ray starts on the way to the chest (dais steps are 2.5 high)
local ROOT_HEIGHT = 3 -- studs from the ground to the owner's HumanoidRootPart
local ACTIVE_WINDOW = 0.5 -- s: Active() while Place was called this recently
local TROT_BOUNCE = 0.15 -- studs: the bounce of each trot step
local TROT_RATE = 16 -- rad/s of the trot bounce

-- level 1
local AHEAD = 7 -- studs ahead of the owner along the line to the landmark
local MOVING_SPEED = 4 -- studs/s of owner speed that count as walking (3 → 2.5 to stop counting: hysteresis)
local TOWARD_DOT, AWAY_DOT = 0.5, -0.2
local LOOK_TIME = 0.7 -- s of a look back (the turn takes up to 0.5 s)
local LOOK_EVERY_TOWARD, LOOK_EVERY_AWAY = 1.5, 2
local SNIFF_UP = math.rad(10) -- nose up while it points at the landmark
local SNIFF_CYCLE = { math.rad(4), math.rad(8), 1.7 } -- standing still: pitch = a + b·sin(t·c)
local FRONT_AHEAD = 11 -- studs in front of the owner (along the camera's flat look) an out-of-view guide holds while they walk away
local FRONT_TURN = 3 -- studs ahead of the owner from which it faces back (it backs up instead of turning to its way)
local CUT_IN_SPEED = 34 -- studs/s: the dash from behind the owner into view (twice the walk, so it gets ahead)
local FRONT_HOP_EVERY = 1.6 -- s between its hops while it stands in front
local OUT_OF_VIEW_DELAY = 0.3 -- s out of view before it runs into view (a quick camera sweep does not set it off)
local VIEW_MARGIN = 0.06 -- share of the screen at each edge that still counts as out of view

-- levels 2 / 3, found, chest
local LANDMARK_DISTANCE = 5 -- studs from the landmark's Center, on the owner's side
local BUSH_DISTANCE = 4.5 -- studs from the bush's Core, on the owner's side
local BUSH_PITCH = math.rad(-12) -- nose down
local NUDGE = 0.3 -- studs: the forward-back nudge at the bush
local NUDGE_RATE = 6 -- rad/s
local AT_BUSH = 1.5 -- studs from its spot within which AtBush() is true
local ARRIVED = 1.5 -- studs from its spot that count as there
local FAR_OWNER = 12 -- studs: the owner is far enough for the waiting pet to hop
local HOP_EVERY_FAR = 3 -- s between the waiting pet's double hops
local FOUND_SIDE = 3 -- studs beside the bush where it sits when the switch is found
local FOUND_HOP_EVERY = 1.5
local SIT_PITCH = math.rad(14)
local WAIT_PITCH = math.rad(6)
local CHEST_DISTANCE = 4 -- studs in front of the chest (gate side)
local GATE_REACHED = 2 -- studs from the gate point that count as through
local DONE_HOP_EVERY = 3.5
local HOP_TIME, HOP_GAP = 0.3, 0.12 -- s: in the air, between hops
local HOP_SHARE, HOP_MIN, HOP_MAX = 0.25, 0.4, 0.9 -- hop height: share of the pet's height, clamped (studs)

local info: Info? = nil

local S = {
	pet = nil :: any, -- the pet record the state belongs to
	lastPlace = -math.huge,
	pos = Vector3.zero, -- flat position (Y = 0)
	groundY = 0,
	heading = 0, -- yaw: front = (−sin, 0, −cos)
	speed = 0,
	pitch = 0,
	bounce = 0, -- trot bounce phase
	ownerVel = Vector3.zero, -- smoothed flat velocity of the owner
	landDir = Vector3.new(0, 0, -1), -- flat direction owner → landmark (kept while they stand on it)
	mode = "still", -- level 1: "toward" | "away" | "still"
	side = 1, -- +1 / -1: which side of the owner / bush it stands on
	phase = "",
	nextLook = 0,
	lookUntil = 0,
	nextHop = 0,
	hopStart = nil :: number?,
	hopCount = 0,
	gateDone = false,
	nudgeBlend = 0,
	atBush = false,
	front = false, -- level 1 walking away: it went out of view, so it holds a spot in front of the owner
	outSince = nil :: number?, -- when it left the camera's view (nil = in view)
	edge = nil :: BasePart?, -- the part the edge arrow points at (nil = no arrow)
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function unit(v: Vector3, fallback: Vector3): Vector3
	local m = v.Magnitude
	if m < 1e-3 then
		return fallback
	end
	return v / m
end

local function headingOf(direction: Vector3): number
	return math.atan2(-direction.X, -direction.Z)
end

local function wrap(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

-- Pitch in the pet's rest frame: nose up around the back bottom edge, nose down around the front one (as PetRoutine does)
local function pitchPose(routine, angle: number): CFrame
	if math.abs(angle) < 1e-4 then
		return CFrame.identity
	end
	local z = if angle > 0 then routine.back else routine.front
	return CFrame.new(0, routine.bottom, z) * CFrame.Angles(angle, 0, 0) * CFrame.new(0, -routine.bottom, -z)
end

local function startHop(now: number, count: number)
	S.hopStart = now
	S.hopCount = count
end

-- Takes over from where the pet floats now (a pet at the origin, never placed yet, or farther than SNAP_DISTANCE jumps to the owner).
local function init(pet, root: BasePart, now: number)
	local pivot: CFrame = pet.model:GetPivot()
	local o = root.Position
	local p = pivot.Position
	local snapped = flat(p - o).Magnitude > SNAP_DISTANCE
	if snapped then
		p = o + root.CFrame.RightVector * SIDE_DISTANCE
	end
	S.pet = pet
	S.pos = flat(p)
	S.groundY = if snapped then o.Y - ROOT_HEIGHT else p.Y + pet.routine.bottom
	S.heading = headingOf(unit(flat(pivot.LookVector), Vector3.new(0, 0, -1)))
	S.speed = 0
	S.pitch = 0
	S.bounce = 0
	S.ownerVel = flat(root.AssemblyLinearVelocity)
	S.mode = "still"
	S.side = 1
	S.phase = ""
	S.nextLook = now + LOOK_EVERY_TOWARD
	S.lookUntil = 0
	S.nextHop = now + 1
	S.hopStart = nil
	S.gateDone = false
	S.nudgeBlend = 0
	S.atBush = false
	S.front = false
	S.outSince = nil
end

-- Whether a point is in the camera's view (inside the screen less VIEW_MARGIN at each edge, in front of the camera).
local function inView(camera: Camera, point: Vector3): boolean
	local p = camera:WorldToViewportPoint(point)
	local view = camera.ViewportSize
	local mx, my = view.X * VIEW_MARGIN, view.Y * VIEW_MARGIN
	return p.Z > 0 and p.X >= mx and p.X <= view.X - mx and p.Y >= my and p.Y <= view.Y - my
end

-- The edge arrow towards the guide (Hints draws it only while the pet is off screen), labelled with the pet's name (user data,
-- never localized) or its kind's name. Not the 🐾: Roblox draws it dark brown, lost against the hedges.
local function showEdge(pet, on: boolean)
	local anchor = if on and pet and pet.model then pet.model.PrimaryPart else nil
	if anchor == S.edge then
		return
	end
	S.edge = anchor
	local function label(): string
		local names = PetConfig.DecodeNames(Players.LocalPlayer:GetAttribute(PetConfig.NamesAttribute))
		local name = pet and pet.uid and names[pet.uid]
		return if type(name) == "string" and name ~= "" then name else Locale.PetKindName(pet and pet.kind or "")
	end
	Hints.SetMarker("guide", anchor, label, (pet and pet.routine and pet.routine.height or 2) + 1.5, 0, true)
end

-- The paw mark: while the guide shows a place away from its owner (level 2 / 3, the gate and the chest) a 🐾 floats above it, seen
-- through hedges and walls (AlwaysOnTop): hedges hide the pet itself, and a player who lost sight of it would not know it left.
local MARK_DISTANCE = 14 -- studs from the owner beyond which the mark shows
local MARK_SIZE = 40 -- px
local mark: BillboardGui? = nil

local function showMark(pet, on: boolean)
	local anchor = pet and pet.model and pet.model.PrimaryPart
	if not (on and anchor) then
		if mark then
			mark.Enabled = false
		end
		return
	end
	if not mark then
		local gui = Instance.new("BillboardGui")
		gui.Name = "GuideMark"
		gui.Size = UDim2.fromOffset(MARK_SIZE, MARK_SIZE)
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.ResetOnSpawn = false
		-- on a white round badge: Roblox draws the 🐾 dark brown, lost against the hedges without it
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundColor3 = Color3.new(1, 1, 1)
		text.BackgroundTransparency = 0.1
		text.TextScaled = true
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = text
		local pad = Instance.new("UIPadding")
		pad.PaddingTop, pad.PaddingBottom = UDim.new(0.15, 0), UDim.new(0.15, 0)
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0.15, 0), UDim.new(0.15, 0)
		pad.Parent = text
		text.AutoLocalize = false
		Locale.SetText(text, "🐾")
		text.Parent = gui
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		mark = gui
	end
	local gui = mark :: BillboardGui
	gui.Adornee = anchor
	gui.StudsOffsetWorldSpace = Vector3.new(0, (pet.routine and pet.routine.height or 2) + 1.5, 0)
	gui.Enabled = true
end

-- HuntClient: the run's info (every update while the player has a run on the island), nil turns the guide off.
function PetGuide.Set(newInfo: Info?)
	info = newInfo
	if not newInfo then
		showMark(nil, false)
		showEdge(nil, false)
		S.pet = nil -- the next guide starts from where its pet floats
		S.atBush = false
	end
end

-- PetFollow: whether to look for a guide pet at all (a cheap test; Active needs the pet to be placed too).
function PetGuide.On(): boolean
	return info ~= nil
end

-- True while a guide pet is placed and Set(info) is on (HuntClient: no pet → the no-pet fallback).
function PetGuide.Active(): boolean
	return info ~= nil and os.clock() - S.lastPlace < ACTIVE_WINDOW
end

-- True while the guide stands at the right bush nosing it (level 3).
function PetGuide.AtBush(): boolean
	return S.atBush and PetGuide.Active()
end

-- PetFollow, every frame for the guide pet: its world CFrame (pivot) this frame, or nil when the guide is off (the pet goes back
-- to the formation). `now` = os.clock(); `groundBelow(position)` = ground height under a position or nil (PetFollow's ray).
function PetGuide.Place(pet, root: BasePart, dt: number, now: number, groundBelow: (Vector3) -> number?): CFrame?
	local data = info
	if not data then
		showMark(nil, false)
		showEdge(nil, false)
		return nil
	end
	dt = math.min(dt, 0.1)
	if S.pet ~= pet or now - S.lastPlace > ACTIVE_WINDOW then
		init(pet, root, now)
	end
	S.lastPlace = now
	local routine = pet.routine
	local o = flat(root.Position)
	S.ownerVel = S.ownerVel:Lerp(flat(root.AssemblyLinearVelocity), 1 - math.exp(-8 * dt))
	S.atBush = false

	local phase = data.phase
	if phase ~= S.phase then
		S.phase = phase
		S.gateDone = false
		S.lookUntil = 0
		S.nextHop = now + 1
		if phase == "found" then
			startHop(now, 2)
		elseif phase == "done" then
			startHop(now, 3)
		end
	end
	-- only the scent (level 1) stays near the owner: at levels 2 and 3 the pet goes to the place itself and waits there, however far
	local leashed = phase == "search" and (data.level or 1) <= 1
	if leashed and (S.pos - o).Magnitude > SNAP_DISTANCE then
		S.pos = o + flat(root.CFrame.RightVector) * SIDE_DISTANCE
		S.speed = 0
	end

	-- the ground under it: a ray from just above its current ground, so hedge tops are not ground; past the gate (no hedges) from
	-- higher up, so it climbs the dais steps to the chest instead of staying on the floor under them
	local lift = if phase == "done" or (phase == "open" and S.gateDone) then CLIMB_LIFT else 1.5
	local ground = groundBelow(Vector3.new(S.pos.X, S.groundY + lift, S.pos.Z))
	if ground then
		S.groundY += (ground - S.groundY) * (1 - math.exp(-GROUND_EASE * dt))
	end

	-- in the camera's view? (out of it for OUT_OF_VIEW_DELAY s counts; hedges between are not tested)
	local camera = workspace.CurrentCamera
	local outOfView = false
	if camera then
		if inView(camera, Vector3.new(S.pos.X, S.groundY + routine.height / 2, S.pos.Z)) then
			S.outSince = nil
		else
			S.outSince = S.outSince or now
			outOfView = now - S.outSince >= OUT_OF_VIEW_DELAY
		end
	end

	-- what it wants this frame: a goal (flat), a direction to face when it stands, a speed, a pitch
	local goal = S.pos
	local face: Vector3? = nil
	local maxSpeed = TROT_SPEED
	local pitchTarget = 0
	local arrived = false
	local waitHop = false -- hops every HOP_EVERY_FAR while it waits and the owner is far
	local faceBack = false -- faces `face` even while it moves (backing up in front of the owner)

	if phase == "open" or phase == "done" then
		local chest = flat(data.chest)
		local gate = flat(data.gate)
		local spot = chest + unit(gate - chest, Vector3.new(0, 0, 1)) * CHEST_DISTANCE
		if phase == "open" and not S.gateDone then
			goal = gate
			maxSpeed = DASH_SPEED
			if (S.pos - gate).Magnitude < GATE_REACHED then
				S.gateDone = true
			end
		else
			goal = spot
			if phase == "open" then
				maxSpeed = DASH_SPEED
			end
			arrived = (S.pos - spot).Magnitude < ARRIVED
			face = o - S.pos
			if arrived and now >= S.nextHop and not S.hopStart then
				if phase == "done" then
					startHop(now, 2)
					S.nextHop = now + DONE_HOP_EVERY
				else
					waitHop = true
				end
			end
		end
	elseif phase == "found" then
		local bush = flat(data.bush)
		local toOwner = unit(o - bush, Vector3.new(0, 0, 1))
		goal = bush + toOwner * BUSH_DISTANCE + Vector3.new(-toOwner.Z, 0, toOwner.X) * (S.side * FOUND_SIDE)
		face = o - S.pos
		arrived = (S.pos - goal).Magnitude < ARRIVED
		if arrived then
			pitchTarget = SIT_PITCH
			if now >= S.nextHop and not S.hopStart then
				startHop(now, 1)
				S.nextHop = now + FOUND_HOP_EVERY
			end
		end
	elseif data.level >= 3 then
		local bush = flat(data.bush)
		goal = bush + unit(o - bush, Vector3.new(0, 0, 1)) * BUSH_DISTANCE
		face = bush - S.pos
		pitchTarget = BUSH_PITCH
		S.atBush = (S.pos - goal).Magnitude < AT_BUSH
		arrived = S.atBush
	elseif data.level == 2 then
		local landmark = flat(data.landmark)
		goal = landmark + unit(o - landmark, Vector3.new(0, 0, 1)) * LANDMARK_DISTANCE
		face = o - S.pos
		arrived = (S.pos - goal).Magnitude < ARRIVED
		if arrived then
			pitchTarget = WAIT_PITCH
			waitHop = true
		end
	else
		-- level 1: the scent. dir = owner → landmark; the owner's velocity against it decides what the pet does
		local toLandmark = flat(data.landmark) - o
		local landmarkDistance = toLandmark.Magnitude
		if landmarkDistance > 0.5 then
			S.landDir = toLandmark / landmarkDistance
		end
		local dir = S.landDir
		local ownerSpeed = S.ownerVel.Magnitude
		local mode = S.mode
		if ownerSpeed > (if mode == "still" then MOVING_SPEED else MOVING_SPEED - 1.5) then
			local d = S.ownerVel.Unit:Dot(dir)
			if d > TOWARD_DOT then
				mode = "toward"
			elseif d < AWAY_DOT then
				mode = "away"
			end -- sideways: the mode stays (from standing still: beside them)
		else
			mode = "still"
		end
		if data.hold then
			mode = "still" -- held back: beside its owner, nose towards the scent, no trotting ahead
		end
		if mode == "still" and S.mode ~= "still" then
			-- it stands on the side it is already on
			S.side = if (S.pos - o):Dot(Vector3.new(-dir.Z, 0, dir.X)) < 0 then -1 else 1
		end
		S.mode = mode

		-- walking away and out of view (behind the owner): from then on, while they walk away, it holds a spot in front of them as
		-- the camera sees it (the camera's look is re-read every frame, so turning the camera moves the spot into view again)
		if mode ~= "away" then
			S.front = false
		elseif outOfView then
			S.front = true
		end
		local frontLook = if S.front and camera then unit(flat(camera.CFrame.LookVector), -dir) else nil

		-- walking towards it: the pet is "ahead" once it holds its spot in front of the owner
		local rel = S.pos - o
		local along = rel:Dot(dir)
		local lateral = (rel - dir * along).Magnitude
		local ahead = along >= AHEAD - 2 and along <= 2 * AHEAD and lateral <= 6
		-- a look back only from its spot ahead (or while the owner walks away): pausing on the way would leave it behind the
		-- owner, who walks about as fast as it trots
		if (mode == "away" or (mode == "toward" and ahead)) and now >= S.lookUntil and now >= S.nextLook then
			S.lookUntil = now + LOOK_TIME
			S.nextLook = now + LOOK_TIME + (if mode == "toward" then LOOK_EVERY_TOWARD else LOOK_EVERY_AWAY)
		end
		local looking = mode ~= "still" and now < S.lookUntil

		if frontLook then
			-- dashes into view, then backs up in front of the owner facing back towards the landmark, nose up, hopping
			goal = o + frontLook * FRONT_AHEAD
			maxSpeed = CUT_IN_SPEED
			face = dir
			pitchTarget = SNIFF_UP
			faceBack = rel:Dot(frontLook) > FRONT_TURN
			if faceBack and now >= S.nextHop and not S.hopStart then
				startHop(now, 1)
				S.nextHop = now + FRONT_HOP_EVERY
			end
		elseif looking then
			face = o - S.pos -- stops (goal = here) and turns to the owner
		elseif mode == "toward" then
			face = dir
			if ahead then
				-- already ahead of the owner: it waits there until they catch up
				pitchTarget = SNIFF_UP * 0.6
			else
				goal = o + dir * math.min(AHEAD, math.max(landmarkDistance - 2, 0))
				if (goal - S.pos).Magnitude > 4 then
					maxSpeed = CATCHUP_SPEED
				end
			end
		elseif mode == "away" then
			face = dir
			pitchTarget = SNIFF_UP
		else
			goal = o + Vector3.new(-dir.Z, 0, dir.X) * (S.side * SIDE_DISTANCE)
			face = dir
			pitchTarget = SNIFF_CYCLE[1] + SNIFF_CYCLE[2] * math.sin(now * SNIFF_CYCLE[3])
		end
	end

	if waitHop and (S.pos - o).Magnitude > FAR_OWNER and now >= S.nextHop and not S.hopStart then
		startHop(now, 2)
		S.nextHop = now + HOP_EVERY_FAR
	end

	-- the leash: goals stay within LEASH of the owner (the chest scene is the pet's own business)
	if leashed then
		local fromOwner = goal - o
		if fromOwner.Magnitude > LEASH then
			goal = o + fromOwner.Unit * LEASH
		end
	end

	-- move: speed eases up and down, the pet slows into its spot
	local to = goal - S.pos
	local distance = to.Magnitude
	local desired = if distance < 0.05 then 0 else math.min(maxSpeed, distance * APPROACH)
	S.speed += math.clamp(desired - S.speed, -ACCEL * dt, ACCEL * dt)
	if distance > 1e-4 then
		S.pos += to.Unit * math.min(distance, S.speed * dt)
	end
	local moving = S.speed > 2 and distance > 0.8

	-- turn: to its way while it walks, else to what it looks at (360°/s at most, eased)
	local targetHeading: number? = nil
	if moving and not faceBack then
		targetHeading = headingOf(to)
	elseif face and flat(face).Magnitude > 0.3 then
		targetHeading = headingOf(face)
	end
	if targetHeading then
		local delta = wrap(targetHeading - S.heading)
		S.heading += math.clamp(delta * (1 - math.exp(-TURN_EASE * dt)), -TURN_RATE * dt, TURN_RATE * dt)
	end
	S.pitch += (pitchTarget - S.pitch) * (1 - math.exp(-10 * dt))

	-- bounce while trotting, hops, the nudge at the bush
	S.bounce += dt * TROT_RATE
	local bounce = math.abs(math.sin(S.bounce)) * TROT_BOUNCE * math.clamp(S.speed / 10, 0, 1)
	local hopY = 0
	local hopStart = S.hopStart
	if hopStart then
		local per = HOP_TIME + HOP_GAP
		local t = now - hopStart
		local k = math.floor(t / per)
		if k >= S.hopCount then
			S.hopStart = nil
		else
			local u = (t - k * per) / HOP_TIME
			if u < 1 then
				hopY = math.sin(math.pi * u) * math.clamp(routine.height * HOP_SHARE, HOP_MIN, HOP_MAX)
			end
		end
	end
	local nudgeTarget = if data.level >= 3 and phase == "search" and arrived then 1 else 0
	S.nudgeBlend += (nudgeTarget - S.nudgeBlend) * (1 - math.exp(-8 * dt))
	local nudge = S.nudgeBlend * NUDGE * math.sin(now * NUDGE_RATE)

	showMark(pet, (data.level >= 2 or phase ~= "search") and (S.pos - o).Magnitude > MARK_DISTANCE)
	-- the edge arrow while it shows a place (levels 2 / 3, the dash to the chest); Hints hides it while the pet is on screen
	showEdge(pet, (phase == "search" and data.level >= 2) or phase == "open")

	local y = S.groundY - routine.bottom + bounce + hopY
	return CFrame.new(S.pos.X, y, S.pos.Z)
		* CFrame.Angles(0, S.heading, 0)
		* CFrame.new(0, 0, -nudge)
		* pitchPose(routine, S.pitch)
end

return PetGuide
