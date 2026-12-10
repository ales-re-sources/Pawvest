--!strict
-- Click sounds for every button (UiSounds). Each GuiButton that appears in PlayerGui, now or later, plays its cue when activated
-- (mouse click, tap, gamepad): "Click" by default, or the cue named by its `UiSound` attribute ("Tab", ...); "None" = silent.
-- Tab-like controls (pets filter chips, the field hand bar) carry UiSound = "Tab", set by their own scripts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiSounds = require(ReplicatedStorage:WaitForChild("UiSounds"))

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

-- One connection per button while it is in PlayerGui; a button that leaves (even unparented, not destroyed) is unbound, so its
-- connection no longer keeps it alive.
local bound: { [GuiButton]: RBXScriptConnection } = {}

local function bind(instance: Instance)
	if not instance:IsA("GuiButton") then
		return
	end
	local button = instance :: GuiButton
	if bound[button] then
		return
	end
	bound[button] =button.Activated:Connect(function()
		local cue = button:GetAttribute("UiSound")
		if cue == "None" then
			return
		end
		UiSounds.Play(if type(cue) == "string" then cue else "Click")
	end)
end

local function unbind(instance: Instance)
	if not instance:IsA("GuiButton") then
		return
	end
	local button = instance :: GuiButton
	local connection = bound[button]
	if connection then
		connection:Disconnect()
		bound[button] = nil
	end
end

UiSounds.Preload()
playerGui.DescendantAdded:Connect(bind)
playerGui.DescendantRemoving:Connect(unbind)
for _, instance in playerGui:GetDescendants() do
	bind(instance)
end
