-- Builds the stud clouds (ReplicatedStorage.StudClouds) locally and turns them slowly around the play area, in step with
-- the server clock so every player sees the same sky. Updated 20 times a second: at ≤ 6 studs/s no one sees the steps.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local StudClouds = require(ReplicatedStorage:WaitForChild("StudClouds"))

local STEP = 1 / 20

local folder = Instance.new("Folder")
folder.Name = "SkyClouds"
local parts, offsets = StudClouds.Build(folder)
StudClouds.Place(parts, offsets, StudClouds.Angle(workspace:GetServerTimeNow()))
folder.Parent = workspace

local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed < STEP then
		return
	end
	elapsed = 0
	StudClouds.Place(parts, offsets, StudClouds.Angle(workspace:GetServerTimeNow()))
end)
