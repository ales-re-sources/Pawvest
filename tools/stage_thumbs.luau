-- Stage thumbnail cameras for the world gate stage panel (ROADMAP → SP). Run through MCP `execute_luau` in Edit:
--   loadstring(<this file>)()               → JSON list { key, cam = {x,y,z}, look = {x,y,z}, crop? = {x,y,w,h} } for every
--                                             world stage
--   loadstring(<this file>)("hide", "Stage1") → shows only that stage: every other part and decal in Workspace gets
--                                             LocalTransparencyModifier 1 (never saved with the place; a playtest resets it),
--                                             every other SurfaceGui / ParticleEmitter is switched off (marked ThumbOff), the
--                                             sea is ringed by eight ThumbSea tiles (its hard edge vanishes into the haze) and
--                                             the dev GUI is hidden; a stage in STAGING also gets its ThumbProps (stand-ins
--                                             for what only the client draws in a run, e.g. lit laser curtains)
--   loadstring(<this file>)("show")          → undoes all of it; run it right after the shot, before any save or playtest
-- then `screen_capture` with the stage's camera. A curated `crop` is the rectangle of the ~1589×1080 capture that becomes the
-- thumbnail (`thumb_art.ps1 compose -Crop`): shooting from further back and cropping is a zoom, so the nearest part of the course
-- is not cut off. A stage without an entry in CURATED gets the auto-pilot camera (SP0): from above and beside its start gate,
-- looking along the course at the mean of the course parts 30–170 studs in, on the side away from the nearest other stage.
-- SPT<n> replaces it with a curated camera here, so every shot can be taken again.
local HttpService = game:GetService("HttpService")
local StageConfig = require(game.ReplicatedStorage.StageConfig)

local mode, hideKey = ...

-- [stageKey] = function(stageFolder, props): plain parts (no tags, no attributes) put into the ThumbProps model for the shot
local function neon(props, name, cf, size, color, transparency)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material, p.Color, p.Transparency = Enum.Material.Neon, color, transparency
	p.CFrame, p.Size = cf, size
	p.Parent = props
end
-- every Spin (ticking ones too) / Swing / Flip / Roll mover in `movers` posed as ObstacleKit draws it `t` s into a run (a Flip
-- in its Telegraph gets WarnColor; a ball fading in or out is left out)
local function posed(movers, props, t)
	local KitMath = require(game.ReplicatedStorage.KitMath)
	local function copy(p, cf, color)
		local c = Instance.new("Part")
		c.Name = p.Name
		c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch = true, false, false, false
		c.Shape = p:IsA("Part") and p.Shape or Enum.PartType.Block
		c.Material, c.MaterialVariant, c.Color, c.Transparency = p.Material, p.MaterialVariant, color or p.Color, p.Transparency
		c.Size, c.CFrame = p.Size, cf
		for _, x in p:GetChildren() do
			if x:IsA("Texture") or x:IsA("Decal") then
				x:Clone().Parent = c
			end
		end
		c.Parent = props
		p.LocalTransparencyModifier = 1
	end
	for _, m in movers:GetChildren() do
		local kind, cf, color = m:IsA("BasePart") and m:GetAttribute("Kind"), nil, nil
		if kind == "Spin" then
			local tick = m:GetAttribute("Tick") or 0
			local turns = if tick > 0 then KitMath.Ticked(t, tick, m:GetAttribute("TickMove") or 0.25) * tick else t
			local degrees = ((m:GetAttribute("Speed") or 60) * turns + (m:GetAttribute("Phase") or 0)) % 360
			cf = m.CFrame * CFrame.Angles(0, math.rad(degrees), 0)
		elseif kind == "Swing" then
			local pivot = m:GetAttribute("Pivot") or Vector3.new(0, m.Size.Y / 2, 0)
			local a = math.rad(KitMath.Swing(t, m:GetAttribute("Period") or 6, m:GetAttribute("Phase") or 0, m:GetAttribute("Angle") or 45))
			local r = if (m:GetAttribute("Hinge") or "Z") == "X" then CFrame.Angles(a, 0, 0) else CFrame.Angles(0, 0, a)
			cf = m.CFrame * CFrame.new(pivot) * r * CFrame.new(-pivot)
		elseif kind == "Roll" then
			local axis = m:GetAttribute("Axis").Unit
			local progress, visible = KitMath.Roll(t, m:GetAttribute("Period") or 6, m:GetAttribute("Phase") or 0, m:GetAttribute("Fade") or 0.4)
			local distance = (m:GetAttribute("Distance") or 40) * progress
			local spin = CFrame.fromAxisAngle(axis:Cross(Vector3.yAxis).Unit, -(distance / math.max(m.Size.Y / 2, 0.1)) % (2 * math.pi))
			if visible >= 1 then
				cf = (m.CFrame + axis * distance) * spin
			else
				m.LocalTransparencyModifier = 1
			end
		elseif kind == "Flip" then
			local degrees, state = KitMath.Flip(t, m:GetAttribute("Period"), m:GetAttribute("Phase") or 0,
				m:GetAttribute("Turn") or 0.5, m:GetAttribute("Telegraph") or 0.8)
			local a = math.rad(degrees)
			cf = m.CFrame * (if (m:GetAttribute("Hinge") or "X") == "Z" then CFrame.Angles(0, 0, a) else CFrame.Angles(a, 0, 0))
			color = if state == "warning" then m:GetAttribute("WarnColor") or Color3.fromRGB(255, 170, 60) else nil
		end
		if cf then
			copy(m, cf, color)
			for _, ch in m:GetChildren() do
				if ch:IsA("BasePart") then
					copy(ch, cf * m.CFrame:ToObjectSpace(ch.CFrame))
				end
			end
		end
	end
end

local STAGING = {
	-- SPT4: every other curtain lit (as KitBeam draws an "on" beam), each with its FloorMark strip: red under a lit one, green
	-- under a dark one
	Stage4 = function(folder, props)
		local lit = { B1 = true, B3 = true, D1B1 = true, D1B3 = true, D1B5 = true, D2B1 = true, D2B3 = true, D2B5 = true }
		for _, b in folder.Beams:GetChildren() do
			if b:IsA("BasePart") then
				local on = lit[b.Name] == true
				if on then
					neon(props, b.Name, b.CFrame, b.Size, b.Color, 0.15)
				end
				neon(props, b.Name .. "Mark", b.CFrame * CFrame.new(0, -b.Size.Y / 2 + 0.1, 0), Vector3.new(b.Size.X + 2, 0.2, b.Size.Z),
					on and Color3.fromRGB(255, 50, 50) or Color3.fromRGB(80, 220, 110), 0)
			end
		end
	end,
	-- SPT6: the five sliding stones caught mid-swing (each moved Amplitude * sin(2π * Phase) along its Axis, rims included); the
	-- real stones are hidden until ("show")
	Stage6 = function(folder, props)
		for _, m in folder.Movers:GetChildren() do
			if m.Name:match("^Stone") and m:GetAttribute("Kind") == "Slide" then
				local off = m:GetAttribute("Axis") * m:GetAttribute("Amplitude") * math.sin(2 * math.pi * m:GetAttribute("Phase"))
				for _, p in { m, table.unpack(m:GetChildren()) } do
					if p:IsA("BasePart") then
						local c = Instance.new("Part")
						c.Name = p.Name
						c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch = true, false, false, false
						c.Material, c.MaterialVariant, c.Color, c.Transparency = p.Material, p.MaterialVariant, p.Color, p.Transparency
						c.Size, c.CFrame = p.Size, p.CFrame + off
						for _, t in p:GetChildren() do
							if t:IsA("Texture") or t:IsA("Decal") then
								t:Clone().Parent = c
							end
						end
						c.Parent = props
						p.LocalTransparencyModifier = 1
					end
				end
			end
		end
	end,
	-- SPT7: the seesaw (KitTilt) plates tipped about their axle as a player crossing them sees them; the faint wind-zone boxes
	-- are hidden too (in a still they read as glass panes: the game shows wind as drifting streaks)
	Stage7 = function(folder, props)
		local angle = { Tilt1 = 8, Chain1 = 12, Chain2 = -15, Chain3 = 18, Chain4 = -10, Rec1 = -12, Rec2 = 16, Rec3 = -14, Rec4 = 10,
			Gaunt1 = 14, Gaunt2 = -18, Gaunt3 = 10, Gaunt4 = -16, Gaunt5 = 20, Gaunt6 = -12, Fin1 = 12, Fin2 = -16, Fin3 = 14 }
		for _, m in folder.Plates:GetChildren() do
			local axle = angle[m.Name] and m:FindFirstChild("Axle")
			if axle then
				local s = axle.Size
				local axis = (s.X >= s.Y and s.X >= s.Z) and axle.CFrame.RightVector
					or (s.Y >= s.Z and axle.CFrame.UpVector or axle.CFrame.LookVector)
				local pivot = axle.Position
				local tilt = CFrame.new(pivot) * CFrame.fromAxisAngle(axis, math.rad(angle[m.Name])) * CFrame.new(-pivot)
				for _, p in { m, table.unpack(m:GetChildren()) } do
					if p:IsA("BasePart") then
						local c = Instance.new("Part")
						c.Name = p.Name
						c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch = true, false, false, false
						c.Shape = p:IsA("Part") and p.Shape or Enum.PartType.Block
						c.Material, c.MaterialVariant, c.Color, c.Transparency = p.Material, p.MaterialVariant, p.Color, p.Transparency
						c.Size, c.CFrame = p.Size, tilt * p.CFrame
						for _, t in p:GetChildren() do
							if t:IsA("Texture") or t:IsA("Decal") then
								t:Clone().Parent = c
							end
						end
						c.Parent = props
						p.LocalTransparencyModifier = 1
					end
				end
			end
		end
		for _, z in folder.Zones:GetChildren() do
			if z:IsA("BasePart") then
				z.LocalTransparencyModifier = 1
			end
		end
	end,
	-- SPT8: 4.1 s into a run: in the first flipper row Flip4 is turned up on its edge, Flip1 and Flip5 tint to warn
	Stage8 = function(folder, props)
		posed(folder.Movers, props, 4.1)
	end,
	-- SPT9: the big maze 1 s before a shift (4.0 s into step 0, as KitMaze draws it): a wall about to sink is faded (0.6), a
	-- wall about to rise is a gold line on the floor; the lava tiles lit, their Flames / Embers started with a burst (Edit does
	-- not run them on its own; marked ThumbOn); the game's iso field of view (25) until ("show")
	Stage9 = function(folder, props)
		local CollectionService = game:GetService("CollectionService")
		local T = 4.0
		for _, part in CollectionService:GetTagged("KitMazeWall") do
			if part:IsA("BasePart") and part:IsDescendantOf(folder) then
				local pattern = {}
				for digit in tostring(part:GetAttribute("Pattern") or "1"):gmatch("[01]") do
					table.insert(pattern, digit == "1")
				end
				local period = part:GetAttribute("Period") or 6
				local x = T / period + (part:GetAttribute("Phase") or 0)
				local step = math.floor(x)
				local remaining = period - (x - step) * period
				local up, after = pattern[step % #pattern + 1], pattern[(step + 1) % #pattern + 1]
				local soon = remaining <= (part:GetAttribute("Telegraph") or 1.5)
				local look = if up then (if not after and soon then "flash" else "solid") elseif after and soon then "glow" else "hidden"
				part.LocalTransparencyModifier = 1
				if look ~= "hidden" then
					local c = Instance.new("Part")
					c.Name = part.Name
					c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch = true, false, false, false
					c.Material, c.MaterialVariant, c.Color, c.Transparency = part.Material, part.MaterialVariant, part.Color, part.Transparency
					c.Size, c.CFrame = part.Size, part.CFrame
					for _, t in part:GetChildren() do
						if t:IsA("Texture") or t:IsA("Decal") then
							t:Clone().Parent = c
						end
					end
					if look == "glow" then
						c.CFrame = part.CFrame - Vector3.new(0, part.Size.Y - 0.15, 0)
						c.Material, c.Color, c.Transparency = Enum.Material.Neon, Color3.fromRGB(255, 200, 80), 0.25
					elseif look == "flash" then
						c.Transparency = 0.6
					end
					c.Parent = props
				end
			end
		end
		for _, d in folder:GetDescendants() do
			if d:IsA("BasePart") and d.Name:match("^Lava_%d") then
				neon(props, d.Name, d.CFrame, Vector3.new(d.Size.X, 0.2, d.Size.Z), d.Color, 0)
				for _, e in d:GetDescendants() do
					if e:IsA("ParticleEmitter") then
						e:SetAttribute("ThumbOn", true)
						e.Enabled = true
						e:Emit(math.floor(e.Rate * e.Lifetime.Max))
					end
				end
			end
		end
		local camera = workspace.CurrentCamera
		camera:SetAttribute("ThumbFov", camera.FieldOfView)
		camera.FieldOfView = 25
	end,
	-- SPT10: 10.4 s into a run: the belfry's second hands slanted, the lap 3 pendulums at the ends of their swing; the glass
	-- door wings and the gust box hidden (in a still they read as stray panes)
	Stage10 = function(folder, props)
		posed(folder.Movers, props, 10.4)
		posed(folder.Tower, props, 10.4)
		for _, name in { "DoorWing_5", "DoorWing_10" } do
			folder.Course[name].LocalTransparencyModifier = 1
		end
		for _, z in folder.Zones:GetChildren() do
			if z:IsA("BasePart") then
				z.LocalTransparencyModifier = 1
			end
		end
	end,
	-- SPT11: 1.0 s into a run: crusher 1 lifting, 2 slammed down on the ridge, 3 tinted to warn, 4 up (KitMath.Piston; each rod
	-- moves with its head); the press's near glass wall hidden (it hazes the whole shot)
	Stage11 = function(folder, props)
		local KitMath = require(game.ReplicatedStorage.KitMath)
		local function copy(p, cf, color)
			local c = Instance.new("Part")
			c.Name = p.Name
			c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch = true, false, false, false
			c.Material, c.MaterialVariant, c.Color, c.Transparency = p.Material, p.MaterialVariant, color or p.Color, p.Transparency
			c.Size, c.CFrame = p.Size, cf
			for _, x in p:GetChildren() do
				if x:IsA("Texture") or x:IsA("Decal") then
					x:Clone().Parent = c
				end
			end
			c.Parent = props
			p.LocalTransparencyModifier = 1
		end
		for i = 1, 4 do
			local head, rod = folder.Movers["Crusher" .. i], folder.Movers["Rod" .. i]
			local extension, state = KitMath.Piston(1.0, head:GetAttribute("Period"), head:GetAttribute("Duty"), head:GetAttribute("Phase"),
				head:GetAttribute("Telegraph"), head:GetAttribute("Out"), head:GetAttribute("Back"))
			local offset = head:GetAttribute("Axis").Unit * head:GetAttribute("Stroke") * extension
			copy(head, head.CFrame + offset, if state == "warning" then head:GetAttribute("WarnColor") or Color3.fromRGB(255, 170, 60) else nil)
			copy(rod, rod.CFrame + offset)
		end
		folder.Press.PressWallS.LocalTransparencyModifier = 1
	end,
	-- SPT13: 1.0 s into a run: the four balls a quarter of the ramp apart down both lanes, the axes mid-swing
	Stage13 = function(folder, props)
		posed(folder.Movers, props, 1.0)
	end,
	-- SPT15: the lava tide raised to just under the ice ridge's top (a copy of Stage15.Tide and its Crust: only the running client
	-- moves it), the crushers 2.8 s into their cascade (1 down, 2 halfway, 3 tinted to warn; each rod and child part moves with its
	-- head), the press's glass walls hidden (they tint the whole press salmon)
	Stage15 = function(folder, props)
		local KitMath = require(game.ReplicatedStorage.KitMath)
		local tide = folder.Tide:Clone()
		for _, d in tide:GetDescendants() do
			for _, tag in d:GetTags() do
				d:RemoveTag(tag)
			end
		end
		for _, tag in tide:GetTags() do
			tide:RemoveTag(tag)
		end
		for name in tide:GetAttributes() do
			tide:SetAttribute(name, nil)
		end
		tide.Parent = props
		local top = 99.4
		tide.Position += Vector3.new(0, top - (tide.Position.Y + tide.Size.Y / 2), 0)
		tide.Crust.Position = Vector3.new(tide.Crust.Position.X, top + 0.05 - tide.Crust.Size.Y / 2, tide.Crust.Position.Z)
		local function copyTree(p, offset, color)
			local c = p:Clone()
			for _, d in c:GetDescendants() do
				if d:IsA("ParticleEmitter") or d:IsA("LuaSourceContainer") or d:IsA("JointInstance") or d:IsA("WeldConstraint") then
					d:Destroy()
				end
			end
			local parts = { c }
			for _, d in c:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(parts, d)
				end
			end
			local cfs = {}
			for _, d in parts do
				for _, tag in d:GetTags() do
					d:RemoveTag(tag)
				end
				for name in d:GetAttributes() do
					d:SetAttribute(name, nil)
				end
				d.Anchored, d.CanCollide, d.CanTouch, d.CanQuery = true, false, false, false
				cfs[d] = d.CFrame
			end
			c.Parent = props
			for _, d in parts do
				d.CFrame = cfs[d] + offset
			end
			if color then
				c.Color = color
			end
			p.LocalTransparencyModifier = 1
			for _, d in p:GetDescendants() do
				if d:IsA("BasePart") or d:IsA("Decal") then
					d.LocalTransparencyModifier = 1
				end
			end
		end
		local press = folder.CrusherIce
		for i = 1, 3 do
			local head, rod = press["Crusher" .. i], press["Rod" .. i]
			local extension, state = KitMath.Piston(2.8, head:GetAttribute("Period"), head:GetAttribute("Duty"), head:GetAttribute("Phase"),
				head:GetAttribute("Telegraph"), head:GetAttribute("Out"), head:GetAttribute("Back"))
			local offset = head:GetAttribute("Axis").Unit * head:GetAttribute("Stroke") * extension
			copyTree(head, offset, if state == "warning" then head:GetAttribute("WarnColor") or Color3.fromRGB(255, 170, 60) else nil)
			copyTree(rod, offset)
		end
		press.PressWallW.LocalTransparencyModifier = 1
		press.PressWallE.LocalTransparencyModifier = 1
	end,
}

if mode == "show" then
	local on, shown = 0, 0
	for i, d in workspace:GetDescendants() do
		if d:GetAttribute("ThumbOff") then
			d.Enabled = true
			d:SetAttribute("ThumbOff", nil)
			on += 1
		elseif d:GetAttribute("ThumbOn") then
			d.Enabled = false
			d:SetAttribute("ThumbOn", nil)
		end
		if (d:IsA("BasePart") or d:IsA("Decal")) and d.LocalTransparencyModifier ~= 0 then
			d.LocalTransparencyModifier = 0
			shown += 1
		end
		if i % 3000 == 0 then
			task.wait()
		end
	end
	for _, name in { "ThumbSea", "ThumbProps" } do
		local m = workspace:FindFirstChild(name)
		if m then
			m:Destroy()
		end
	end
	local camera = workspace.CurrentCamera
	if camera:GetAttribute("ThumbFov") then
		camera.FieldOfView = camera:GetAttribute("ThumbFov")
		camera:SetAttribute("ThumbFov", nil)
	end
	game.StarterGui.ShowDevelopmentGui = true
	return string.format("shown: %d parts, %d GUIs / emitters back on", shown, on)
end

if mode == "hide" then
	local stage = StageConfig.ByKey[hideKey]
	local folder = assert(stage and workspace:FindFirstChild("World" .. tostring(stage.world)), "unknown stage " .. tostring(hideKey))
		:FindFirstChild(stage.folder)
	local base = workspace.DebugBaseplate
	local sea = workspace:FindFirstChild("ThumbSea")
	if not sea then
		sea = Instance.new("Model")
		sea.Name = "ThumbSea"
		local S = 2047 -- a part is at most 2048 studs
		for i = -1, 1 do
			for j = -1, 1 do
				if i ~= 0 or j ~= 0 then
					local p = Instance.new("Part")
					p.Name = "Tile"
					p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
					p.Material, p.Color = base.Material, base.Color
					p.Size = Vector3.new(S, 1, S)
					p.Position = Vector3.new(base.Position.X + i * S, base.Position.Y + base.Size.Y / 2 - 0.5, base.Position.Z + j * S)
					base:FindFirstChildWhichIsA("Texture"):Clone().Parent = p
					p.Parent = sea
				end
			end
		end
		sea.Parent = workspace
	end
	local props = workspace:FindFirstChild("ThumbProps")
	if not props and STAGING[hideKey] then
		props = Instance.new("Model")
		props.Name = "ThumbProps"
		STAGING[hideKey](folder, props)
		props.Parent = workspace
	end
	local keep = { folder, base, sea, props }
	local hidden, off = 0, 0
	for i, d in workspace:GetDescendants() do
		local inside = false
		for _, k in keep do
			if d == k or d:IsDescendantOf(k) then
				inside = true
				break
			end
		end
		if not inside then
			if (d:IsA("BasePart") or d:IsA("Decal")) and not d:IsA("Terrain") then
				d.LocalTransparencyModifier = 1
				hidden += 1
			elseif (d:IsA("SurfaceGui") or d:IsA("ParticleEmitter")) and d.Enabled then
				d:SetAttribute("ThumbOff", true)
				d.Enabled = false
				off += 1
			end
		end
		if i % 3000 == 0 then
			task.wait()
		end
	end
	game.StarterGui.ShowDevelopmentGui = false
	return string.format("only %s: %d parts hidden, %d GUIs / emitters off; run (\"show\") after the shot", hideKey, hidden, off)
end

-- [stageKey] = { cam = Vector3, look = Vector3, crop = { x, y, w, h }? }. SPT1–SPT15 put each curated camera
-- here. Curated shots are taken with ("hide", key).
local CURATED = {
	-- SPT1: the conveyors (Stage 1's new obstacle) in front, the rest of the course climbing to the Finish behind
	Stage1 = { cam = Vector3.new(-576, 108, 264), look = Vector3.new(-672, 84, 292), crop = { 40, 198, 1227, 690 } },
	-- SPT2: the three choice bays (pick one of three coloured lanes, three times), looking back along the course
	Stage2 = { cam = Vector3.new(-968, 124, 202), look = Vector3.new(-855, 80, 243), crop = { 370, 380, 860, 484 } },
	-- SPT3: the red kill-tile path on its column, the pink bounce pads stepping down beside it
	Stage3 = { cam = Vector3.new(-330, 172, 194), look = Vector3.new(-180, 96, 233), crop = { 420, 410, 860, 484 } },
	-- SPT4: the laser curtains (STAGING lights every other one), the pistons behind them
	Stage4 = { cam = Vector3.new(-276, 106, 262), look = Vector3.new(-188, 88, 304), crop = { 400, 330, 1100, 619 } },
	-- SPT5: the wrap-around walls across the floor (go round each one over the void), the tightrope and the Finish behind
	Stage5 = { cam = Vector3.new(-328, 132, 120), look = Vector3.new(-372, 90, 46), crop = { 120, 170, 1460, 821 } },
	-- SPT6: the sliding stones (STAGING catches them mid-swing) from checkpoint 407 towards 408 and the Finish
	Stage6 = { cam = Vector3.new(118, 151, 460), look = Vector3.new(192, 132, 508), crop = { 200, 380, 1240, 698 } },
	-- SPT7: the cracked crumbling plates bridging two columns, a tipped seesaw (STAGING) in front
	Stage7 = { cam = Vector3.new(-84, 98, 524), look = Vector3.new(-16, 80, 566), crop = { 500, 330, 1089, 613 } },
	-- SPT8: the first flipper row (STAGING poses it mid-wave), low against the sky, the windmills behind
	Stage8 = { cam = Vector3.new(-600, 94, 458), look = Vector3.new(-652, 84, 505), crop = { 40, 330, 1330, 748 } },
	-- SPT9: the shifting maze through the game's own iso camera (Yaw 90, Pitch 70, Distance 260; STAGING sets Fov 25), the
	-- walls 1 s before a shift (STAGING), the lava tiles burning and the red guards in their lanes
	Stage9 = { cam = Vector3.new(-616, 322, 612), look = Vector3.new(-705, 78, 612), crop = { 90, 140, 1410, 793 } },
	-- SPT10: the clock tower against the sky from the south-east, belfry and gargoyle ring to the first door (STAGING poses the
	-- second hands and pendulums)
	Stage10 = { cam = Vector3.new(-190, 130, 480), look = Vector3.new(-347, 165, 686), crop = { 300, 90, 1000, 563 } },
	-- SPT11: along the crusher ridge from its west end, the crushers mid-wave (STAGING), the summit pillars behind
	Stage11 = { cam = Vector3.new(128, 201, -622), look = Vector3.new(178, 195, -645), crop = { 60, 170, 1420, 799 } },
	-- SPT12: the ice plates (hop on at once: a stop slides you off) stepping on towards the ice track, from above the gap
	Stage12 = { cam = Vector3.new(150, 100, -608), look = Vector3.new(90, 80, -572), crop = { 100, 280, 1350, 759 } },
	-- SPT13: the rolling balls coming down the ramp, low from its foot against the sky, the finale axe above (STAGING)
	Stage13 = { cam = Vector3.new(-528, 86, -614), look = Vector3.new(-600, 88, -657), crop = { 250, 299, 1339, 753 } },
	-- SPT14: the whole Key Vault through the game's own side view (Yaw 180, Pitch 3): the key tower, the hall and the stacked
	-- ledges, keys, gates and spikes
	Stage14 = { cam = Vector3.new(-331, 142, -790), look = Vector3.new(-331, 132, -585), crop = { 60, 110, 1529, 860 } },
	-- SPT15: along the crusher press on the ice ridge from checkpoint 1302, the lava tide nearly over the ridge (STAGING), the
	-- crushers mid-cascade
	Stage15 = { cam = Vector3.new(-192, 150, -472), look = Vector3.new(-148, 104, -385), crop = { 40, 70, 1500, 844 } },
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
		crop = CURATED[s.key] and CURATED[s.key].crop or nil,
	})
end
return HttpService:JSONEncode(result)
