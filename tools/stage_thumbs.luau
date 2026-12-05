-- Stage thumbnail cameras for the world gate stage panel (ROADMAP → SP). Run through MCP `execute_luau` in Edit:
--   loadstring(<this file>)()           → JSON list { key, cam = {x,y,z}, look = {x,y,z} } for every world stage
-- then `screen_capture` with each camera (hide the dev GUI first: `game.StarterGui.ShowDevelopmentGui = false`, and set it back after).
-- A stage without an entry in CURATED gets the auto-pilot camera (SP0): from above and beside its start gate, looking along the course
-- at the mean of the course parts 30–170 studs in, on the side away from the nearest other stage. SPT<n> replaces it with a curated
-- camera here, so every shot can be taken again.
local HttpService = game:GetService("HttpService")
local StageConfig = require(game.ReplicatedStorage.StageConfig)

-- [stageKey] = { cam = Vector3, look = Vector3 }. SP0 set three by hand where the auto camera saw a blank wall or stood too close
-- (Stage10 tower, Stage11 climb, Stage14 lab: its open face looks towards Stage13); SPT1–SPT15 put each curated camera here.
local CURATED = {
	Stage10 = { cam = Vector3.new(-270, 175, 540), look = Vector3.new(-349, 150, 680) },
	Stage11 = { cam = Vector3.new(-60, 140, -760), look = Vector3.new(60, 150, -655) },
	Stage14 = { cam = Vector3.new(-290, 135, -645), look = Vector3.new(-390, 112, -585) },
}

-- scene children that are not the course
local SKIP = {
	Gate = true, Top10Leaderboard = true, RatingSign = true, TeleportBackToStageStart = true, Arrival = true,
	ChallengeCoins = true, Music = true, LabCamera = true,
}

local function coursePartPositions(folder)
	local list = {}
	for _, child in folder:GetChildren() do
		if not SKIP[child.Name] then
			local parts = child:IsA("BasePart") and { child } or {}
			for _, d in child:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(parts, d)
				end
			end
			for _, p in parts do
				if p.Transparency < 0.95 then
					-- the top face: what a player stands on (a tall pillar's centre is far below it)
					table.insert(list, p.Position + Vector3.new(0, p.Size.Y / 2, 0))
				end
			end
		end
	end
	return list
end

local function mean(list)
	local sum = Vector3.zero
	for _, v in list do
		sum += v
	end
	return #list > 0 and sum / #list or nil
end

local stages = {}
for _, stage in StageConfig.Stages do
	local worldFolder = stage.world and workspace:FindFirstChild("World" .. tostring(stage.world))
	local folder = worldFolder and worldFolder:FindFirstChild(stage.folder)
	if folder and folder:FindFirstChild("Gate") and folder:FindFirstChild("Arrival") then
		table.insert(stages, { key = stage.key, folder = folder, parts = coursePartPositions(folder) })
	end
end
for _, s in stages do
	s.mean = mean(s.parts)
end

local result = {}
for _, s in stages do
	local cam, look
	if CURATED[s.key] then
		cam, look = CURATED[s.key].cam, CURATED[s.key].look
	else
		local gate = s.folder.Gate:GetBoundingBox().Position
		local arrival = s.folder.Arrival.Position
		local dir = (Vector3.new(gate.X, 0, gate.Z) - Vector3.new(arrival.X, 0, arrival.Z)).Unit
		local near = {}
		for _, p in s.parts do
			local along = (p - gate):Dot(dir)
			if along > 30 and along < 170 then
				table.insert(near, p)
			end
		end
		look = mean(near) or s.mean
		-- the side away from the nearest other stage's course
		local side = dir:Cross(Vector3.yAxis)
		local nearest, best = nil, math.huge
		for _, o in stages do
			if o ~= s and o.mean then
				local d = (o.mean - s.mean).Magnitude
				if d < best then
					nearest, best = o, d
				end
			end
		end
		if nearest and (nearest.mean - gate):Dot(side) > 0 then
			side = -side
		end
		local rise = math.clamp(look.Y - gate.Y, -20, 60)
		cam = gate - dir * 12 + side * 30 + Vector3.new(0, 30 + rise, 0)
	end
	table.insert(result, {
		key = s.key,
		cam = { math.round(cam.X * 10) / 10, math.round(cam.Y * 10) / 10, math.round(cam.Z * 10) / 10 },
		look = { math.round(look.X * 10) / 10, math.round(look.Y * 10) / 10, math.round(look.Z * 10) / 10 },
	})
end
return HttpService:JSONEncode(result)
