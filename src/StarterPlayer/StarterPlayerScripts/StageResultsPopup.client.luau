-- Results popup after a finished run (docs/GDD.md §4–5): time, personal best, medal of the run with any new medal's bonuses,
-- run rewards, a box with the XP each equipped pet took per trait (StageResults petGains), progress toward the next rare seed and medal goal,
-- and, on world stages, the rating row 👍 / 👎 (FB2: the same vote as the stage's rating sign, FeedbackRemotes.Rate; shown from the
-- player attribute StageRatings; a tap restarts the popup's timer, the panel's tap-to-close skips it).
-- Driven by the finish message StageTimerUpdate(-1, final, result); the GUI is built here, not in Studio.
-- Paths: PlayerGui.StageResults.Panel.Rate.Up / .Down (the thumbs), .Rate.Prompt.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StageTimerUpdate = ReplicatedStorage:WaitForChild("StageTimerUpdate")
local StageConfig = require(ReplicatedStorage:WaitForChild("StageConfig"))
local StudStyle = require(ReplicatedStorage:WaitForChild("StudStyle"))
local TimeFormat = require(ReplicatedStorage:WaitForChild("TimeFormat"))
local MedalText = require(ReplicatedStorage:WaitForChild("MedalText"))
local PetConfig = require(ReplicatedStorage:WaitForChild("PetConfig"))
local Locale = require(ReplicatedStorage:WaitForChild("Locale"))
local CropConfig = require(ReplicatedStorage:WaitForChild("CropConfig"))
local UiKit = require(ReplicatedStorage:WaitForChild("UiKit"))
local FeedbackConfig = require(ReplicatedStorage:WaitForChild("FeedbackConfig"))
local HudPopup = require(script.Parent:WaitForChild("HudPopup"))
local PetClient = require(script.Parent:WaitForChild("PetClient"))

local SHOW_SECONDS = 7
local DIM = "#5A5A5A"
local COLOR_THUMB = Color3.fromRGB(70, 70, 70)
local COLOR_UP = StudStyle.Colors.Green
local COLOR_DOWN = StudStyle.Colors.Red
local COIN_HEX = StudStyle.Text.Ok:ToHex()
local PET_XP_COLOR = Color3.fromRGB(180, 150, 255)

local popup = HudPopup.new("StageResults", {
	displayOrder = 5,
	position = UDim2.new(0.5, 0, 0, 80),
	padding = { top = 12, bottom = 14 },
	gap = 2,
	tapCloses = true,
})
local addLine = popup.Line

local titleLabel = addLine("Title", 1, 20)
local timeLabel = addLine("Time", 2, 40)
local recordLabel = addLine("Record", 3, 18)
local medalLabel = addLine("Medal", 4, 18)
local medalBox = UiKit.Create("Frame", {
	Name = "NewMedal",
	LayoutOrder = 4,
	Size = UDim2.new(1, -24, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = Color3.fromRGB(57, 48, 29),
	Parent = popup.panel,
}, {
	UiKit.Create("UICorner", { CornerRadius = UDim.new(0, 8) }),
	UiKit.Create("UIStroke", { Color = StudStyle.Text.Rare, Transparency = 0.55 }),
	UiKit.Create("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 6) }),
	UiKit.Create("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})
local newMedalLabel = addLine("Title", 1, 18, { Parent = medalBox })
local medalItemsLabel = addLine("Rewards", 2, 16, { Parent = medalBox, TextColor3 = StudStyle.Text.Rare })
local rewardsHeading = addLine("RewardsHeading", 5, 14, { TextColor3 = StudStyle.Text.Grey })
local rewardsLabel = addLine("Rewards", 6, 16)
-- the XP each equipped pet took (StageResults petGains): a box with a title and one line per pet ("Dláček  Cuteness +2 · Scouting +25")
local petBox = UiKit.Create("Frame", {
	Name = "PetXp",
	LayoutOrder = 7,
	Size = UDim2.new(1, -24, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = Color3.fromRGB(42, 34, 60),
	Parent = popup.panel,
}, {
	UiKit.Create("UICorner", { CornerRadius = UDim.new(0, 8) }),
	UiKit.Create("UIStroke", { Color = PET_XP_COLOR, Transparency = 0.55 }),
	UiKit.Create("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 6) }),
	UiKit.Create("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 2),
	}),
})
local petTitle = addLine("Title", 0, 14, { Parent = petBox, TextColor3 = PET_XP_COLOR })
local petLines = {} -- one per equipped pet, made as needed
local function petLine(index: number): TextLabel
	if not petLines[index] then
		petLines[index] = addLine("Pet" .. index, index, 15, { Parent = petBox })
	end
	return petLines[index]
end
local seedsLabel = addLine("Seeds", 8, 16, { TextColor3 = StudStyle.Text.Info })
local barnLabel = addLine("BarnWarning", 9, 14, { TextColor3 = StudStyle.Text.Rare })
local meterLabel = addLine("Meter", 10, 14)
local nextLabel = addLine("Next", 11, 16)

-- FB2: "Did you like it?" 👍 / 👎 (FeedbackRemotes.Rate); buttons on the panel take the tap, so it does not close the popup
local rateRow = UiKit.Create("Frame", {
	Name = "Rate",
	LayoutOrder = 12,
	Size = UDim2.new(1, -24, 0, 40),
	BackgroundTransparency = 1,
	Parent = popup.panel,
}, {
	UiKit.Create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}),
})
local rateLabel = UiKit.Create("TextLabel", {
	Name = "Prompt",
	LayoutOrder = 1,
	Size = UDim2.fromOffset(0, 36),
	AutomaticSize = Enum.AutomaticSize.X,
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	TextColor3 = StudStyle.Text.Grey,
	Text = "",
	Parent = rateRow,
})
local function thumb(name: string, order: number, icon: string): TextButton
	return UiKit.Create("TextButton", {
		Name = name,
		LayoutOrder = order,
		Size = UDim2.fromOffset(56, 36),
		AutoButtonColor = true,
		BackgroundColor3 = COLOR_THUMB,
		Font = Enum.Font.GothamBold,
		TextSize = 22,
		Text = icon,
		Parent = rateRow,
	}, { UiKit.Create("UICorner", { CornerRadius = UDim.new(0, 8) }) })
end
local upButton = thumb("Up", 2, "👍")
local downButton = thumb("Down", 3, "👎")

local player = Players.LocalPlayer
local shown = nil -- the result on screen
local thanked = false -- a tap on this popup: the prompt says thanks
local tapped = {} -- [stageKey] = the value of a tap the server has not answered yet (shown before the attribute follows)

-- The player's vote on `stageKey`: a tap waiting for its answer, else the attribute FeedbackService mirrors (the sign shows the same).
local function ratingOf(stageKey: string): number?
	if tapped[stageKey] then
		return tapped[stageKey]
	end
	local ok, ratings = pcall(function()
		return HttpService:JSONDecode(player:GetAttribute(FeedbackConfig.RatingsAttribute))
	end)
	return if ok and type(ratings) == "table" then ratings[stageKey] else nil
end
meterLabel.TextColor3 = Color3.fromRGB(230, 200, 140)
nextLabel.TextColor3 = StudStyle.Text.Grey

local function dropText(crop, count: number): string
	return Locale.T(if crop.tree then "results.sapling" else "results.seedDrop", {
		icon = crop.icon,
		crop = if crop.tree then Locale.TreeName(crop) else Locale.CropName(crop),
		count = count,
	})
end

local function render(result)
	local stage = StageConfig.ByKey[result.stageKey]
	titleLabel.Text = Locale.T("results.title", { stage = if stage then Locale.StageLabel(stage) else result.displayName })
	timeLabel.Text = TimeFormat.Format(result.time)
	recordLabel.Text = if result.newBest
		then string.format('<font color="%s">%s</font>', MedalText.Gold, Locale.T("results.newRecord"))
		else Locale.T("results.record", { time = TimeFormat.Format(result.best) })
	local medal = StageConfig.Medals[result.medal]
	local newMedal = medal ~= nil and result.newMedal == true
	local medalText = if newMedal then Locale.T("results.medalEarned." .. medal.name)
		elseif medal then Locale.T("medal.label." .. medal.name)
		else Locale.T("results.noMedal")
	local medalLine = if newMedal then newMedalLabel else medalLabel
	medalLine.Text = string.format('<font size="24">%s</font>  %s', MedalText.Stars(result.medal, DIM), medalText)
	medalBox.Visible = newMedal
	medalLabel.Visible = not newMedal
	local coins = (result.coins or 0) + (result.finishCoins or 0) + (result.runCoins or 0)
	rewardsLabel.Visible = coins > 0
	rewardsLabel.Text = string.format('<font color="#%s">%s</font>', COIN_HEX, Locale.T("results.coins", { count = coins }))
	-- the pets' box: the XP each really took, per trait, the same XP its pet page bars count
	local shownPets = 0
	for _, gain in (if type(result.petGains) == "table" then result.petGains else {}) do
		local stored = PetClient.State and PetClient.State.pets[gain.uid]
		local items = {}
		for _, trait in (if stored and type(gain.traits) == "table" then gain.traits else {}) do
			local xp = tonumber(trait.xp) or 0
			if xp > 0 and type(trait.id) == "string" then
				table.insert(items, Locale.T("results.petTrait", {
					trait = Locale.T("pet.apt." .. trait.id),
					xp = if xp >= 10 or xp == math.floor(xp) then tostring(math.round(xp)) else { decimal = string.format("%.1f", xp) },
				}))
			end
		end
		if #items > 0 then
			shownPets += 1
			petLine(shownPets).Text = Locale.T("results.petGain", {
				pet = PetClient.NameOf(gain.uid) or Locale.PetKindName(stored.Kind),
				list = string.format('<font color="#%s">%s</font>', PET_XP_COLOR:ToHex(), table.concat(items, " · ")),
			})
		end
	end
	for index, line in petLines do
		line.Visible = index <= shownPets
	end
	petBox.Visible = shownPets > 0
	petTitle.Text = Locale.T("results.petGains")
	local medalItems = {}
	local freeEgg = PetConfig.Eggs[result.freeEgg or ""]
	if freeEgg then
		table.insert(medalItems, Locale.T("results.freeEgg", { egg = Locale.EggName(freeEgg) }))
	end
	local runCounts = {}
	local runCrops = {}
	local function addRunDrop(crop, count: number)
		if not crop or count <= 0 then
			return
		end
		if not runCounts[crop.id] then
			table.insert(runCrops, crop)
		end
		runCounts[crop.id] = (runCounts[crop.id] or 0) + count
	end
	local first = result.firstSeeds
	if type(first) == "table" then
		addRunDrop(CropConfig.ById[first.crop], tonumber(first.count) or 0)
	end
	local obby = result.obbySeeds
	for _, gain in (if type(obby) == "table" and type(obby.seeds) == "table" then obby.seeds else {}) do
		local crop = CropConfig.ById[gain.crop]
		if newMedal and crop and gain.why == "gold" then
			table.insert(medalItems, dropText(crop, gain.count))
		else
			addRunDrop(crop, gain.count)
		end
	end
	local pouch = type(obby) == "table" and obby.pouch
	local pouchCrop = type(pouch) == "table" and CropConfig.ById[pouch.crop]
	if pouchCrop then
		addRunDrop(pouchCrop, pouch.count)
	end
	local barnFull = pouchCrop and pouch.full == true
	local runItems = {}
	for _, crop in runCrops do
		table.insert(runItems, dropText(crop, runCounts[crop.id]))
	end
	medalItemsLabel.Visible = #medalItems > 0
	medalItemsLabel.Text = table.concat(medalItems, "\n")
	rewardsHeading.Visible = #runItems > 0 or barnFull == true
	rewardsHeading.Text = Locale.T("results.runRewards")
	seedsLabel.Visible = #runItems > 0
	seedsLabel.Text = table.concat(runItems, "\n")
	barnLabel.Visible = barnFull == true
	barnLabel.Text = Locale.T("results.pouchFull")
	local meter = if type(obby) == "table" then obby.meter else nil
	local meterCrop = meter and CropConfig.ById[meter.crop]
	meterLabel.Visible = meterCrop ~= nil
	meterLabel.Text = if meterCrop
		then Locale.T("results.meter", {
			icon = meterCrop.icon,
			pct = math.floor(meter.points / meter.size * 100),
		})
		else ""
	if result.nextMedal and result.nextThreshold then
		nextLabel.Text = Locale.T("results.next", {
			medal = Locale.MedalName(StageConfig.Medals[result.nextMedal]),
			time = TimeFormat.Format(result.nextThreshold),
		})
	else
		nextLabel.Text = ""
	end
	nextLabel.Visible = nextLabel.Text ~= ""
	rateRow.Visible = FeedbackConfig.Rated(stage) -- world stages only, like the signs
	local rating = ratingOf(result.stageKey)
	rateLabel.Text = Locale.T(if thanked then "results.rate.thanks" else "results.rate.prompt")
	upButton.BackgroundColor3 = if rating == 1 then COLOR_UP else COLOR_THUMB
	downButton.BackgroundColor3 = if rating == -1 then COLOR_DOWN else COLOR_THUMB
end

local function show(result)
	shown = result
	popup.Show(function()
		render(result)
		return true
	end, SHOW_SECONDS)
end

StageTimerUpdate.OnClientEvent:Connect(function(elapsed, _final, result)
	if elapsed >= 0 then
		popup.Hide() -- a new run started
		shown = nil
	elseif result then
		thanked = false
		show(result)
	end
end)

-- A tap marks the choice at once (the server's answer drops the mark: the attribute shows the stored vote) and keeps the popup up for
-- another SHOW_SECONDS. The server takes a popup vote for a while after the finish, also away from the sign.
local remotes = ReplicatedStorage:WaitForChild(FeedbackConfig.Folder)
local rateEvent = remotes:WaitForChild("Rate")
local waiting = nil -- stage key of the tap the server has not answered yet
local RATE_GAP = 1.1 -- seconds between two changes (the server's cooldown is 1 s)
local lastRate = -math.huge

local function rate(value: number)
	local result = shown
	if not result or not FeedbackConfig.Rated(StageConfig.ByKey[result.stageKey]) then
		return
	end
	thanked = true
	if ratingOf(result.stageKey) ~= value and os.clock() - lastRate >= RATE_GAP then
		lastRate = os.clock()
		waiting = result.stageKey
		tapped[result.stageKey] = value
		rateEvent:FireServer(result.stageKey, value)
	end
	show(result)
end
upButton.Activated:Connect(function()
	rate(1)
end)
downButton.Activated:Connect(function()
	rate(-1)
end)
remotes:WaitForChild("Result").OnClientEvent:Connect(function(key, ok, detail)
	if key ~= "rate" then
		return
	end
	local stageKey = waiting
	if not stageKey then
		return -- a vote on a sign
	end
	waiting = nil
	tapped[stageKey] = nil
	if not ok then
		warn("[StageResults] rating refused: " .. tostring(detail))
		thanked = false
	end
	if shown and shown.stageKey == stageKey then
		render(shown)
	end
end)

-- A vote on the sign (or a later answer) shows on an open popup too.
player:GetAttributeChangedSignal(FeedbackConfig.RatingsAttribute):Connect(function()
	if shown then
		render(shown)
	end
end)
