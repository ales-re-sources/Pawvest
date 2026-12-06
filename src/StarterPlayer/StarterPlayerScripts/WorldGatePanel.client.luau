-- WorldGatePanel (docs/GDD.md §3 "World gate stage panel"; ROADMAP → SP): walking up to a hub world gate slides a panel in from
-- the right edge; walking away slides it out. A look into the world and one reason per stage to play it again; clicking a row
-- travels to that stage's gate (remote GoStage, HomeService) once the world is open, else the rows do not react. One row per stage of the world (same parts and sizes in every state): thumbnail (lock / own Top-10 rank tag),
-- name with medal stars, a facts line (own best, record) and one goal line, the first that applies: locked → how it opens;
-- never finished → the Bronze time; below Gold → the next medal and the gap; Gold, not in the Top 10 → the #10 time and the
-- gap (or a free place); in the Top 10 → the gap to the next place up; #1 → the record is yours.
-- Reads player attributes Medal_ / Unlocked_ / Best_ / CollectedCoins and ReplicatedStorage Board_ (PROTOCOL.md); renders
-- again on every change while open and on Locale.Changed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

if not require(ReplicatedStorage:WaitForChild("ReleaseConfig")).On("StagePanel") then
	return -- not released (HomeService ignores GoStage by the same switch)
end
local StageConfig = require(ReplicatedStorage:WaitForChild("StageConfig"))
local StudStyle = require(ReplicatedStorage:WaitForChild("StudStyle"))
local UiKit = require(ReplicatedStorage:WaitForChild("UiKit"))
local HudLayout = require(ReplicatedStorage:WaitForChild("HudLayout"))
local MedalText = require(ReplicatedStorage:WaitForChild("MedalText"))
local TimeFormat = require(ReplicatedStorage:WaitForChild("TimeFormat"))
local ChallengeCoinConfig = require(ReplicatedStorage:WaitForChild("ChallengeCoinConfig"))
local Locale = require(ReplicatedStorage:WaitForChild("Locale"))

local player = Players.LocalPlayer
local goStageEvent = ReplicatedStorage:WaitForChild("GoStage")
local create = UiKit.Create

local OPEN_RADIUS = 14 -- studs from a gate's portal (the gates stand ~23 studs apart on the hub's arc)
local CLOSE_RADIUS = 18
local CHECK_SECONDS = 0.2
local SLIDE = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local COLOR = StudStyle.Colors.Blue
local ROW_COLOR = StudStyle.Shade(COLOR, 0.6)
local ROW_HOVER = StudStyle.Shade(COLOR, 0.85)
local UNEARNED = "#5A6270"
local SEP = "  ·  "

-- the worlds with a panel: built and not `soon`
local worlds = {}
for index, world in StageConfig.Worlds do
	if not world.soon and #StageConfig.StagesOfWorld(index) > 0 then
		table.insert(worlds, world)
	end
end

-- ---- layout presets: desktop and phone ----
local SIZES = {
	wide = { width = 400, thumb = Vector2.new(120, 68), name = 18, facts = 14, goal = 15, pad = 8 },
	compact = { width = 270, thumb = Vector2.new(72, 41), name = 14, facts = 11, goal = 12, pad = 4 },
}

local gui = create("ScreenGui", {
	Name = "WorldGatePanel",
	ResetOnSpawn = false,
	AutoLocalize = false, -- translated by Locale (L1)
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 3,
})

local panel = create("Frame", {
	Name = "Panel",
	AnchorPoint = Vector2.new(1, 0), -- by the right edge: a change of the fit scale does not move it
	Active = false,
	Visible = false,
}, {
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }),
	create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 0) }),
})
local title = UiKit.Label("TitleLabel", {
	LayoutOrder = 0,
	Size = UDim2.new(1, 0, 0, 34),
	TextXAlignment = Enum.TextXAlignment.Center,
	TextSize = 20,
	Parent = panel,
})
StudStyle.Panel(panel, COLOR)
local summary = UiKit.Label("Summary", {
	LayoutOrder = 1,
	Size = UDim2.new(1, 0, 0, 18),
	TextColor3 = StudStyle.Text.Info,
	RichText = true,
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = panel,
})
panel.Parent = gui
gui.Parent = player:WaitForChild("PlayerGui")

-- ---- rows (built once per world shown; the same parts in every state) ----
local rows = {} -- list of { stage, thumb, tag, lock, name, facts, goal }
local travelOpen = false -- the shown world is open for the player, so its rows can be clicked

local function buildRows(world, size)
	for _, row in rows do
		row.frame:Destroy()
	end
	rows = {}
	for order, stage in StageConfig.StagesOfWorld(world.index) do
		local frame = create("TextButton", {
			Name = "Row_" .. stage.folder,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = 10 + order,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
		}, {
			create("UIPadding", {
				PaddingLeft = UDim.new(0, size.pad),
				PaddingRight = UDim.new(0, size.pad),
				PaddingTop = UDim.new(0, size.pad),
				PaddingBottom = UDim.new(0, size.pad),
			}),
		})
		StudStyle.Row(frame, "WorldGatePanel")
		frame.BackgroundColor3 = ROW_COLOR
		frame.MouseEnter:Connect(function()
			if travelOpen then
				frame.BackgroundColor3 = ROW_HOVER
			end
		end)
		frame.MouseLeave:Connect(function()
			frame.BackgroundColor3 = ROW_COLOR
		end)
		frame.Activated:Connect(function()
			if travelOpen then
				goStageEvent:FireServer(stage.key)
			end
		end)

		local thumb = create("ImageLabel", {
			Name = "Thumb",
			Size = UDim2.fromOffset(size.thumb.X, size.thumb.Y),
			BackgroundColor3 = StudStyle.Shade(COLOR, 0.3),
			ScaleType = Enum.ScaleType.Crop,
			Image = StageConfig.Thumbs[stage.key] or "",
			Parent = frame,
		}, { create("UICorner", { CornerRadius = UDim.new(0, 6) }) })
		local tag = UiKit.Label("Rank", {
			AnchorPoint = Vector2.new(0, 0),
			Position = UDim2.fromOffset(3, 3),
			Size = UDim2.fromOffset(0, size.facts + 6),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 0.15,
			BackgroundColor3 = Color3.fromRGB(30, 30, 36),
			TextColor3 = StudStyle.Text.Rare,
			TextSize = size.facts + 1,
			Visible = false,
			Parent = thumb,
		})
		create("UICorner", { CornerRadius = UDim.new(0, 4), Parent = tag })
		create("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), Parent = tag })
		local lock = UiKit.Label("Lock", {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -3, 1, -3),
			Size = UDim2.fromOffset(size.facts + 10, size.facts + 8),
			BackgroundTransparency = 0.15,
			BackgroundColor3 = Color3.fromRGB(30, 30, 36),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextSize = size.facts,
			Text = "🔒",
			Visible = false,
			Parent = thumb,
		})
		create("UICorner", { CornerRadius = UDim.new(0, 4), Parent = lock })

		local textColumn = create("Frame", {
			Name = "TextColumn",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(size.thumb.X + 8, 0),
			Size = UDim2.new(1, -(size.thumb.X + 8), 0, size.thumb.Y),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = frame,
		}, {
			create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1) }),
		})
		local function line(name, order, textSize, color)
			return UiKit.Label(name, {
				LayoutOrder = order,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				RichText = true,
				TextSize = textSize,
				TextColor3 = color,
				Parent = textColumn,
			})
		end
		table.insert(rows, {
			stage = stage,
			frame = frame,
			tag = tag,
			lock = lock,
			name = line("NameLine", 1, size.name, Color3.new(1, 1, 1)),
			facts = line("FactsLine", 2, size.facts, StudStyle.Text.Dim),
			goal = line("GoalLine", 3, size.goal, StudStyle.Text.Rare),
		})
		frame.Parent = panel
	end
end

-- ---- texts ----
local function decodeBoard(stage)
	local raw = ReplicatedStorage:GetAttribute(StageConfig.BoardAttribute(stage))
	if type(raw) ~= "string" then
		return nil
	end
	local ok, board = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(board) ~= "table" or type(board.t) ~= "table" then
		return nil
	end
	return board
end

local function gapText(seconds: number): string
	return Locale.Decimal(string.format("%.1f", math.max(seconds, 0.1)))
end

-- (facts, goal, rank?, locked)
local function rowTexts(stage)
	local medal = player:GetAttribute(StageConfig.MedalAttribute(stage)) or 0
	local unlocked = player:GetAttribute(StageConfig.UnlockedAttribute(stage)) == true
	local best = player:GetAttribute(StageConfig.BestAttribute(stage))
	local board = decodeBoard(stage)
	local times = board and board.t or {}
	local record = times[1]

	if not unlocked then
		local facts = if record
			then Locale.T("gatepanel.recordBy", { time = TimeFormat.Short(record), name = board.n })
			elseif board then Locale.T("gatepanel.noTimes")
			else ""
		local bar = MedalText.UnlockBar(stage) or ""
		local goal = "🔒 " .. bar
		if stage.unlockPrice then
			goal ..= " " .. Locale.T("faces.orCoins", { count = stage.unlockPrice })
		end
		return facts, goal, nil, true
	end

	local parts = {}
	table.insert(parts, if best then Locale.T("gatepanel.best", { time = TimeFormat.Short(best) }) else Locale.T("gatepanel.notFinished"))
	if record then
		table.insert(parts, Locale.T("gatepanel.record", { time = TimeFormat.Short(record) }))
	end
	local facts = table.concat(parts, SEP)

	local rank = nil
	for index, userId in board and board.u or {} do
		if userId == player.UserId then
			rank = index
			break
		end
	end

	local goal
	if not best then
		goal = Locale.T("gatepanel.goal.first", {
			medal = Locale.MedalName(StageConfig.Medals[1]),
			time = TimeFormat.Short(StageConfig.Threshold(stage, 1) or 0),
		})
	elseif medal < #StageConfig.Medals then
		local nextMedal = medal + 1
		local limit = StageConfig.Threshold(stage, nextMedal) or 0
		goal = Locale.T("gatepanel.goal.medal", {
			medal = Locale.MedalName(StageConfig.Medals[nextMedal]),
			time = TimeFormat.Short(limit),
			gap = gapText(best - limit),
		})
	elseif rank == 1 then
		goal = Locale.T("gatepanel.goal.record")
	elseif rank and times[rank] and times[rank - 1] then
		goal = Locale.T("gatepanel.goal.next", { rank = rank - 1, gap = gapText(times[rank] - times[rank - 1]) })
	elseif board and #times < StageConfig.TopRows then
		goal = Locale.T("gatepanel.goal.top10free", { rows = StageConfig.TopRows })
	elseif board then
		local last = times[#times]
		goal = Locale.T("gatepanel.goal.top10", { rows = StageConfig.TopRows, time = TimeFormat.Short(last), gap = gapText(best - last) })
	else
		goal = ""
	end
	return facts, goal, rank, false
end

local shownWorld = nil

local function render()
	local world = shownWorld
	if not world then
		return
	end
	local medals = StageConfig.MedalsFromAttributes(player)
	local collected = ChallengeCoinConfig.Decode(player:GetAttribute(ChallengeCoinConfig.CollectedAttribute))
	local found, total = 0, 0
	for _, stage in StageConfig.StagesOfWorld(world.index) do
		local f, t = ChallengeCoinConfig.Found(stage.key, collected)
		found += f
		total += t
	end
	travelOpen = StageConfig.AnyUnlocked(player, StageConfig.StagesOfWorld(world.index))
	title.Text = Locale.WorldName(world)
	local stars = string.format("<font color=\"%s\">★</font> %d/%d", MedalText.Gold, StageConfig.WorldStars(medals, world.index), StageConfig.MaxWorldStars(world.index))
	summary.Text = if total > 0 then stars .. SEP .. Locale.T("faces.coinsFound", { found = found, total = total }) else stars

	for _, row in rows do
		local stage = row.stage
		local facts, goal, rank, locked = rowTexts(stage)
		local medal = medals[stage.key] or 0
		row.name.Text = Locale.StageLabel(stage) .. "  " .. MedalText.Stars(medal, UNEARNED)
		row.facts.Text = facts
		row.goal.Text = goal
		row.goal.TextColor3 = if locked then StudStyle.Text.Info elseif rank == 1 then StudStyle.Text.Ok else StudStyle.Text.Rare
		row.lock.Visible = locked
		row.tag.Visible = rank ~= nil
		row.tag.Text = if rank then "#" .. rank else ""
	end
end

-- ---- slide in / out ----
local layout = HudLayout.Get(gui)
local size = SIZES.wide
local slideTween = nil
-- shrinks the whole panel when its rows do not fit the screen's height (a phone in landscape): every row stays visible
local fitScale = create("UIScale", { Name = "Fit", Parent = panel })
local MIN_SCALE = 0.6
local MARGIN = 10
local JUMP_GAP = 8 -- px between the panel and a touch jump button left free on its right

local function topOffset(): number
	return if layout.compact then 8 else 12
end

-- px from the right edge: by the edge, or left of the touch jump button while one shows (the rows reach down beside it and
-- take taps); read again on every slide in
local function rightInset(): number
	local edge = if layout.compact then 8 else 12
	local jump = HudLayout.JumpButton()
	if not jump then
		return edge
	end
	local guiRight = gui.AbsolutePosition.X + gui.AbsoluteSize.X
	return math.max(edge, guiRight - jump.AbsolutePosition.X + JUMP_GAP)
end

local function placements()
	local inset = rightInset()
	local shown = UDim2.new(1, -inset, 0, topOffset())
	local hidden = UDim2.new(1, size.width + 20, shown.Y.Scale, shown.Y.Offset)
	return shown, hidden
end

-- Only ever shrinks: wrapped text measures differently at each scale, so growing again can flip between two scales forever
-- (World 3 on a phone). refit() starts over from full size when the content or the screen changes as a whole.
local function fit()
	local current = fitScale.Scale
	local natural = panel.AbsoluteSize.Y / current
	if natural <= 1 then
		return
	end
	local available = gui.AbsoluteSize.Y - topOffset() - MARGIN
	local wanted = math.clamp(available / natural, MIN_SCALE, 1)
	if wanted < current - 0.01 then
		fitScale.Scale = wanted
	end
end
panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	task.defer(fit)
end)

local function refit()
	fitScale.Scale = 1
	task.defer(fit) -- the height may not change, and then nothing else asks
end

local function applySize()
	layout = HudLayout.Get(gui)
	size = if layout.compact then SIZES.compact else SIZES.wide
	panel.Size = UDim2.fromOffset(size.width, 0)
	title.TextSize = if layout.compact then 16 else 20
	title.Size = UDim2.new(1, 0, 0, if layout.compact then 26 else 34)
	summary.TextSize = size.facts + 1
	-- phones: the gate face beside the panel already shows the world's stars and coins
	summary.Visible = not layout.compact
	if shownWorld then
		buildRows(shownWorld, size)
		render()
	end
	local shown, hidden = placements()
	panel.Position = if shownWorld then shown else hidden
	refit()
end

local function slide(open: boolean)
	if slideTween then
		slideTween:Cancel()
	end
	local shown, hidden = placements()
	if open then
		panel.Visible = true
	end
	slideTween = TweenService:Create(panel, SLIDE, { Position = if open then shown else hidden })
	slideTween.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed and not open then
			panel.Visible = false
		end
	end)
	slideTween:Play()
end

local function show(world)
	if shownWorld == world then
		return
	end
	local wasOpen = shownWorld ~= nil
	shownWorld = world
	if world then
		buildRows(world, size)
		render()
		refit()
		if not wasOpen then
			local _, hidden = placements()
			panel.Position = hidden
		end
		slide(true)
	else
		slide(false)
	end
end

HudLayout.Watch(gui, applySize)
-- the touch controls show and hide with the input in use: an open panel moves beside the jump button or back to the edge
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	task.delay(0.1, function() -- after the control module has shown / hidden its buttons
		if shownWorld then
			slide(true)
		end
	end)
end)

-- ---- proximity ----
local function nearestGate(): (any, number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hub = workspace:FindFirstChild("StartLocation")
	if not (root and hub) then
		return nil, math.huge
	end
	local best, bestDistance = nil, math.huge
	for _, world in worlds do
		local gate = hub:FindFirstChild(world.gate)
		local portal = gate and gate:FindFirstChild("Portal")
		if portal and portal:IsA("BasePart") then
			local offset = root.Position - portal.Position
			local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
			if distance < bestDistance and math.abs(offset.Y) < 20 then
				best, bestDistance = world, distance
			end
		end
	end
	return best, bestDistance
end

task.spawn(function()
	while true do
		local world, distance = nearestGate()
		if world and distance <= OPEN_RADIUS then
			show(world)
		elseif shownWorld and not (world == shownWorld and distance <= CLOSE_RADIUS) then
			show(nil)
		end
		task.wait(CHECK_SECONDS)
	end
end)

-- ---- live updates while open ----
local function changed()
	if shownWorld then
		render()
	end
end
player.AttributeChanged:Connect(function(name)
	if string.match(name, "^Medal_") or string.match(name, "^Unlocked_") or string.match(name, "^Best_") or name == ChallengeCoinConfig.CollectedAttribute then
		changed()
	end
end)
ReplicatedStorage.AttributeChanged:Connect(function(name)
	if string.match(name, "^Board_") then
		changed()
	end
end)
Locale.Changed:Connect(changed)
