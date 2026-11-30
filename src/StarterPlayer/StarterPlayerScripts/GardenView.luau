-- GardenView (E1a1, docs/EXPANSION.md §16): draws the garden's plots on this client, into the client-local folder
-- Workspace.GardenView (the server keeps only data). Starts when first required (IncubatorClient, FieldClient, HintSources).
--   * owned plots: GardenRemotes.Plot (GardenPlotFeed), one state per player; RequestPlots on start;
--   * a pet's online harvest (GardenRemotes.PetHarvest, TD): PlotView:PetHarvest on that owner's plot;
--   * free slots 1..GardenConfig.ShownFreeSlots nobody holds: an empty "Free plot";
--   * Test hook (Studio, and admins in a live game: AdminFieldTest): Workspace attribute GardenViewFake = N fills slots 1..N
--     nobody holds with synthetic full plots, and GardenViewField = open squares (0 = none, at most CropConfig.MaxSquares) adds a
--     stand-in field to every plot, the own one included (budget checks, ROADMAP E1a1 check 5). GardenViewCrop = a registered
--     crop id fills those squares with that crop, ripe, with growth art (CG perf / phone checks); unset: a random mix of the
--     first six crops at random stages. GardenViewFullDistance = studs replaces the full-detail distance (desktop / phone
--     comparisons; turns the step-down off). Drawing only: no remotes, the real field stays as it is.
-- Detail by horizontal distance from the character to the plot centre: full ≤ the full-detail distance, mid ≤ 120 or the
-- full-detail distance (pets as blocks), low ≤ 300, nothing beyond (10 studs of hysteresis). Full-detail distance: 60 on
-- touch-only devices and with Graphics Quality set by hand to LOW_QUALITY or below (the phone check passed with 60); otherwise
-- (desktops) 230 (all of ring 1 from the own plot), stepped down 170 → 120 → 60 for the session while the p95 frame time of
-- a SLOW_WINDOW stays above SLOW_FRAME; only frames that draw a plot beyond 60 studs in full, with no build pending, count.
-- The folder carries the distance in use as the attribute FullDistance. Builds run on Heartbeat within BUDGET seconds per frame, the own plot first, then the
-- nearest. The own plot's pods click/tap to call OnHatchery; its barn prompt calls OnBarn (U5a;
-- the barn shows no stock since 2026-11-12: the barn panel lists it); the field has none since
-- U3a: SquareAt / SquareCFrame / ShowSelect / OwnRoot serve FieldHand's tap and FieldRings; U3b: ShowBorders, ShowHover). OwnState / OwnField return the own
-- plot and the owner's field state as last received (GardenSummary, U2).
-- In Studio the folder carries the attributes Instances and Pending (tests).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GardenConfig = require(ReplicatedStorage:WaitForChild("GardenConfig"))
local PetConfig = require(ReplicatedStorage:WaitForChild("PetConfig"))
local CropConfig = require(ReplicatedStorage:WaitForChild("CropConfig"))
local PlantGrowth = require(ReplicatedStorage:WaitForChild("PlantGrowth"))
local Locale = require(ReplicatedStorage:WaitForChild("Locale"))
local IdSet = require(ReplicatedStorage:WaitForChild("IdSet"))
local TimeFormat = require(ReplicatedStorage:WaitForChild("TimeFormat"))
local PlotView = require(script.Parent:WaitForChild("PlotView"))

local FULL_DISTANCE = 60 -- phones / tablets and low graphics quality; also the line beyond which full detail is "extra"
local DESKTOP_STEPS = { 230, 170, 120, 60 } -- desktop full-detail distances, the next one after a slow window
local SLOW_FRAME = 0.020 -- seconds: a window whose p95 frame time is above this steps the desktop distance down
local SLOW_WINDOW = 5 -- seconds per step-down decision
local SLOW_MIN_FRAMES = 60 -- measured frames a window needs for a decision
local LOW_QUALITY = 3 -- Graphics Quality set by hand at or below this level keeps FULL_DISTANCE
local MID_DISTANCE = 120
local LOW_DISTANCE = 300
local HYSTERESIS = 10
local BUDGET = 0.006 -- seconds of build work per frame
local DETAIL_INTERVAL = 0.25
local TICK_INTERVAL = 0.5

local player = Players.LocalPlayer
local studio = RunService:IsStudio()
local tester = studio or require(ReplicatedStorage:WaitForChild("AdminConfig")).IsAdmin(player.UserId) -- the test hook

local folder = Instance.new("Folder")
folder.Name = "GardenView"
folder.Parent = workspace

local views = {} -- [slot] = PlotView
local received = {} -- [userId] = state from the server
local real = {} -- [userId] = that state with `names` = the owner's pet names (P3b, PetConfig.NamesAttribute)
local order = {} -- slots in build order (own first, then by distance)
local handlers = { hatchery = nil, barn = nil }
local ownField = nil -- the owner's field as GardenRemotes.State last sent it (OwnField)

local GardenView = {}

GardenView.Folder = folder

-- fn(nest?) when any own incubator is clicked/tapped (the three nests share one panel); fn(nest) when a ready egg's (E) Hatch
-- prompt is triggered (FM1).
function GardenView.OnHatchery(fn: (number?) -> ())
	handlers.hatchery = fn
end

-- fn() when the own barn's prompt is triggered (U5a).
function GardenView.OnBarn(fn: () -> ())
	handlers.barn = fn
end

local function ownSlot(): number?
	return player:GetAttribute(GardenConfig.PlotAttribute)
end

-- Horizontal distance (studs) from the local character to the centre of its own plot; nil without a plot or a character.
function GardenView.FlatDistanceToPlot(): number?
	local plot = GardenConfig.PlotOf(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (plot and root and root:IsA("BasePart")) then
		return nil
	end
	local offset = root.Position - plot.Position
	return Vector3.new(offset.X, 0, offset.Z).Magnitude
end

-- The state of the own plot as last received ({ eggs, incCount, field, ... }), or nil.
function GardenView.OwnState()
	local slot = ownSlot()
	local view = slot and views[slot]
	return if view and view.state and not view.state.free then view.state else nil
end

-- The drawn piece of the own plot: "inc<n>" (a Model with Base, Egg), or nil while not drawn.
function GardenView.OwnPiece(key: string): Model?
	local slot = ownSlot()
	local view = slot and views[slot]
	return view and view:Piece(key)
end

-- Tints the own field's `squares` (the reach of a pet being placed, E1b); nil clears.
function GardenView.ShowReach(squares: { number }?)
	local slot = ownSlot()
	local view = slot and views[slot]
	if view then
		view:ShowReach(squares)
	end
end

local function ownView()
	local slot = ownSlot()
	return slot and views[slot]
end

-- Outlines the own field's square `square` (the selected one, U3a); nil clears.
function GardenView.ShowSelect(square: number?)
	local view = ownView()
	if view then
		view:ShowSelect(square)
	end
end

-- U3b: corner brackets on the own field's square `square` (the one the player stands on, PlotView:ShowHover); nil clears.
-- block = true: on the 2 x 2 block anchored at `square` (TR4: where the sapling in hand would go).
function GardenView.ShowHover(square: number?, block: boolean?)
	local view = ownView()
	if view then
		view:ShowHover(square, block)
	end
end

-- U3b: the placed pets' reach regions as borders on the own field (PlotView:ShowBorders); nil clears.
function GardenView.ShowBorders(borders)
	local view = ownView()
	if view then
		view:ShowBorders(borders)
	end
end

-- The own field's square under world point `position` (locked ones included), or nil.
function GardenView.SquareAt(position: Vector3): number?
	local view = ownView()
	return view and view:SquareAt(position)
end

-- World CFrame of the middle of the own field's square `square` at the soil's top, or nil without a plot.
function GardenView.SquareCFrame(square: number, block: boolean?): CFrame?
	local view = ownView()
	return view and view:SquareCFrame(square, block)
end

-- The harvest pop over the own field's square `square` (PlotView:Pop; the owner's own harvest).
function GardenView.Pop(square: number, crop, size: number?, count: number?, tag: string?)
	local view = ownView()
	if view then
		view:Pop(square, crop, size, count, tag)
	end
end

-- The own plot's drawn model (the tap ray's include list), or nil.
function GardenView.OwnRoot(): Model?
	local view = ownView()
	return view and view.root
end

-- Data ---------------------------------------------------------------------------------------------------------------------

-- deterministic pseudo-random 0..1 from integers (synthetic plots and fields)
local function noise(a: number, b: number): number
	local h = (a * 73856093 + b * 19349663) % 2147483647
	h = (h * 48271) % 2147483647
	return h / 2147483647
end

local KINDS = {}
for kind in PetConfig.Kinds do
	table.insert(KINDS, kind)
end
table.sort(KINDS)

-- a field with its first `squares` squares open (CropConfig's shape; the rest locked); `crop` (registered) fills them ripe
local function syntheticField(slot: number, squares: number, crop)
	local crops = table.create(CropConfig.MaxSquares)
	local plants = if crop then {} else nil
	for i = 1, CropConfig.MaxSquares do
		if i > squares then
			crops[i] = "#0"
		elseif crop then
			crops[i] = crop.letter .. "3"
			plants[tostring(i)] = { n = slot * 100 + i, size = 1, startAt = 0, readyAt = 0 } -- 0 / 0: ripe (PlotView)
		else
			local r = noise(slot, i)
			crops[i] = string.char(string.byte("a") + math.floor(r * 6)) .. tostring(math.floor(noise(i, slot) * 4))
		end
	end
	local pets = {} -- a field pet on every fourth square (E1b budget checks)
	for i = 2, squares, 4 do
		local kind = KINDS[(slot + i) % #KINDS + 1]
		table.insert(pets, string.format("%s:%d:f%d_s%d:%d:%d", kind, 1 + math.floor(noise(slot, i + 90) * 20), slot, i, i, 1 + math.floor(noise(i, slot + 7) * 9)))
	end
	return { crops = table.concat(crops), squares = squares, pets = pets, plants = plants, testCrop = crop and crop.id }
end

local function syntheticPlot(slot: number)
	local eggs = {}
	local now = math.floor(workspace:GetServerTimeNow())
	for n = 1, GardenConfig.MaxIncubators do
		eggs[n] = string.format("%s:%d", if n == 3 then "Golden" else "Basic", now + 60 * slot + 20 * n)
	end
	return { name = "#" .. slot, incCount = 3, eggs = eggs }
end

local FREE = table.freeze({ free = true })
local fakeCache = {} -- [slot] = synthetic state (kept so countdowns do not restart)
local fieldCache = {} -- [slot] = synthetic field (kept so a refresh does not rebuild the plants)

-- state of every slot that is drawn now: [slot] = state
local function states()
	local result = {}
	for _, state in real do
		if GardenConfig.PlotRing(state.slot) then
			result[state.slot] = state
		end
	end
	if tester then
		local fake = math.min(tonumber(workspace:GetAttribute("GardenViewFake")) or 0, GardenConfig.PlotSlots)
		for slot = 1, fake do
			if not result[slot] then
				fakeCache[slot] = fakeCache[slot] or syntheticPlot(slot)
				result[slot] = fakeCache[slot]
			end
		end
		local squares = math.clamp(tonumber(workspace:GetAttribute("GardenViewField")) or 0, 0, CropConfig.MaxSquares)
		local crop = CropConfig.ById[workspace:GetAttribute("GardenViewCrop") or ""]
		crop = if crop and PlantGrowth.Supports(crop.id) then crop else nil
		for slot, state in result do
			local field = state.field
			if squares > 0 and not (field and field.squares == squares and field.testCrop == (crop and crop.id)) then
				state = table.clone(state)
				fieldCache[slot] = fieldCache[slot] or syntheticField(slot, squares, crop) -- one table: SetState runs once
				state.field = fieldCache[slot]
				result[slot] = state
			end
		end
	end
	for slot = 1, math.min(GardenConfig.ShownFreeSlots, GardenConfig.PlotSlots) do
		result[slot] = result[slot] or FREE
	end
	return result
end

-- EV2a: a 10 s crop ripens long before the next Plot message (the server settles every 60 s), so the own plot shows a square ripe
-- from its readyAt in GardenRemotes.State (as the hand bar's card does). The patched copy is kept while nothing changes, so
-- view.state stays the same table and SetState only runs on a change.
local ripened = { base = nil, crops = nil, state = nil }
local function ripenOwn(state)
	local squares = ownField and ownField.squares
	local field = type(state) == "table" and state.field
	if type(squares) ~= "table" or type(field) ~= "table" or type(field.crops) ~= "string" then
		return state
	end
	local now = workspace:GetServerTimeNow()
	local cells, changed = {}, false
	for n = 1, #field.crops // 2 do
		local cell = string.sub(field.crops, n * 2 - 1, n * 2)
		local letter, stage = string.sub(cell, 1, 1), string.sub(cell, 2, 2)
		local entry = squares[tostring(n)] or squares[n]
		local crop = type(entry) == "table" and CropConfig.ById[entry.crop]
		local publicCrop = CropConfig.ByLetter[letter]
		local sharedPlant = publicCrop and PlantGrowth.Supports(publicCrop.id) and type(field.plants) == "table" and field.plants[tostring(n)]
		if not sharedPlant and crop and crop.letter == letter and (stage == "1" or stage == "2") and type(entry.readyAt) == "number" and entry.readyAt <= now then
			cell = letter .. "3"
			changed = true
		end
		cells[n] = cell
	end
	if not changed then
		return state
	end
	local crops = table.concat(cells)
	if ripened.base ~= state or ripened.crops ~= crops then
		local copy = table.clone(state)
		copy.field = table.clone(field)
		copy.field.crops = crops
		ripened.base, ripened.crops, ripened.state = state, crops, copy
	end
	return ripened.state
end

-- the next readyAt of the own field after `after` (server time), or nil
local function nextRipe(after: number): number?
	local squares = ownField and ownField.squares
	local best = nil
	if type(squares) == "table" then
		for _, entry in squares do
			local at = type(entry) == "table" and entry.readyAt
			if type(at) == "number" and at > after and (best == nil or at < best) then
				best = at
			end
		end
	end
	return best
end
local ripeCheck = 0 -- server time of the last ripeness check

local function refresh()
	local current = states()
	local own = ownSlot()
	for slot = 1, GardenConfig.PlotSlots do
		local state = current[slot]
		local view = views[slot]
		if view and (not state or view.own ~= (slot == own)) then
			view:Destroy()
			views[slot] = nil
			view = nil
		end
		if state and slot == own then
			state = ripenOwn(state)
		end
		if state then
			if not view then
				view = PlotView.new(slot, folder, {
					own = slot == own,
					onHatchery = function(nest: number?)
						if handlers.hatchery then
							handlers.hatchery(nest)
						end
					end,
					onBarn = function()
						if handlers.barn then
							handlers.barn()
						end
					end,
					onLike = function(likedSlot: number) -- SH: GardenLikes answers on GardenRemotes.Result ("Like")
						local gardenRemotes = ReplicatedStorage:FindFirstChild("GardenRemotes")
						local like = gardenRemotes and gardenRemotes:FindFirstChild("Like")
						if like then
							like:FireServer(likedSlot)
						end
					end,
				})
				views[slot] = view
			end
			if view.state ~= state then
				view:SetState(state)
			end
		end
	end
end

-- Detail and scheduling ------------------------------------------------------------------------------------------------------

local function focus(): Vector3?
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root then
		return (root :: BasePart).Position
	end
	return workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position
end

local gameSettings = UserSettings():GetService("UserGameSettings")
local desktopStep = 1 -- index into DESKTOP_STEPS; only goes up (shorter) during a session
local measuring = false -- whether this frame's time counts for the step-down (set by updateDetail)
local slowSample, slowClock = {}, 0

-- True for touch-only devices (phones, tablets) and a Graphics Quality set by hand to LOW_QUALITY or below.
local function lowEnd(): boolean
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return true
	end
	local ok, quality = pcall(function()
		return gameSettings.SavedQualityLevel
	end)
	return ok and quality ~= Enum.SavedQualitySetting.Automatic and quality.Value <= LOW_QUALITY
end

-- The full-detail distance, the mid one (never below it) and whether the desktop step-down applies; the test hook
-- GardenViewFullDistance overrides the first and turns the step-down off.
local function detailDistances(): (number, number, boolean)
	local override = tester and workspace:GetAttribute("GardenViewFullDistance")
	local full, auto
	if type(override) == "number" and override > 0 then
		full, auto = override, false
	elseif lowEnd() then
		full, auto = FULL_DISTANCE, false
	else
		full, auto = DESKTOP_STEPS[desktopStep], desktopStep < #DESKTOP_STEPS
	end
	return full, math.max(MID_DISTANCE, full), auto
end

local function wantedDetail(current: string, distance: number, fullDistance: number, midDistance: number): string
	local full = if current == "full" then fullDistance + HYSTERESIS else fullDistance
	local mid = if current == "full" or current == "mid" then midDistance + HYSTERESIS else midDistance
	local low = if current == "none" then LOW_DISTANCE else LOW_DISTANCE + HYSTERESIS
	return if distance <= full then "full" elseif distance <= mid then "mid" elseif distance <= low then "low" else "none"
end

local function updateDetail()
	local at = focus()
	if not at then
		return
	end
	local own = ownSlot()
	local fullDistance, midDistance, auto = detailDistances()
	folder:SetAttribute("FullDistance", fullDistance)
	local distances = {}
	local extra, pending = false, false
	order = {}
	for slot, view in views do
		local centre = view.floor.Position
		local distance = Vector3.new(centre.X - at.X, 0, centre.Z - at.Z).Magnitude
		distances[slot] = if slot == own then -1 else distance
		view:SetDetail(wantedDetail(view.detail, distance, fullDistance, midDistance))
		extra = extra or (view.detail == "full" and distance > FULL_DISTANCE + HYSTERESIS)
		pending = pending or view:Pending() > 0
		table.insert(order, slot)
	end
	measuring = auto and extra and not pending
	table.sort(order, function(a, b)
		return distances[a] < distances[b]
	end)
end

local function pendingCount(): number
	local count = 0
	for _, view in views do
		count += view:Pending()
	end
	return count
end

local function step()
	local deadline = os.clock() + BUDGET
	for _, slot in order do
		local view = views[slot]
		if view and (view:Pending() > 0 or view:HasGrowingPlants()) then
			view:Step(deadline)
			if os.clock() >= deadline then
				break
			end
		end
	end
end

local remotes = ReplicatedStorage:WaitForChild("GardenRemotes")
-- the owner's filtered pet names go into a copy of the plot state, so a new name redraws the labels (PlotView signatures)
local function withNames(userId: number)
	local state = received[userId]
	if type(state) ~= "table" or state.free then
		real[userId] = state
		return
	end
	local owner = Players:GetPlayerByUserId(userId)
	local copy = table.clone(state)
	copy.ownerId = userId -- planting appearance is stable for owner and visitors
	copy.names = PetConfig.DecodeNames(owner and owner:GetAttribute(PetConfig.NamesAttribute))
	-- SH: whether this player liked that plot today (GardenLikes' LikedToday / LikedDay; another UTC day = not yet)
	local today = TimeFormat.UtcDay(workspace:GetServerTimeNow())
	copy.liked = player:GetAttribute("LikedDay") == today and IdSet.Decode(player:GetAttribute("LikedToday"))[tostring(userId)] == true
	real[userId] = copy
end

local function watchNames(owner: Player)
	owner:GetAttributeChangedSignal(PetConfig.NamesAttribute):Connect(function()
		if received[owner.UserId] then
			withNames(owner.UserId)
			refresh()
		end
	end)
end
Players.PlayerAdded:Connect(watchNames)
for _, owner in Players:GetPlayers() do
	watchNames(owner)
end

-- The owner's field as GardenRemotes.State last sent it ({ squares = { [n] = { crop, grown, readyAt } }, ... }; FieldClient
-- asks for it), kept here because this module is required before anyone asks (GardenSummary reads it, U2).
remotes:WaitForChild("State").OnClientEvent:Connect(function(state)
	ownField = if type(state) == "table" then state.field else nil
	refresh() -- new readyAt times (a plant, a harvest)
end)
function GardenView.OwnField()
	return ownField
end

remotes:WaitForChild("Plot").OnClientEvent:Connect(function(userId, state)
	received[userId] = state
	withNames(userId)
	refresh()
end)
player:GetAttributeChangedSignal(GardenConfig.PlotAttribute):Connect(refresh)
-- TD: a plot's Tending pets harvested online (its crops pop, the pets hop)
remotes:WaitForChild("PetHarvest").OnClientEvent:Connect(function(userId, harvests)
	for _, view in views do
		if view.state and view.state.ownerId == userId then
			view:PetHarvest(harvests)
		end
	end
end)
local function relike() -- SH: the Like prompts follow the plots liked today
	for userId in received do
		withNames(userId)
	end
	refresh()
end
player:GetAttributeChangedSignal("LikedToday"):Connect(relike)
player:GetAttributeChangedSignal("LikedDay"):Connect(relike)
if tester then
	for _, name in { "GardenViewFake", "GardenViewField", "GardenViewCrop" } do
		workspace:GetAttributeChangedSignal(name):Connect(function()
			fakeCache, fieldCache = {}, {}
			refresh()
		end)
	end
end
Locale.Changed:Connect(function()
	for _, view in views do
		view:Relabel()
	end
end)

local detailClock, tickClock = 0, 0
RunService.Heartbeat:Connect(function(dt)
	detailClock += dt
	tickClock += dt
	if detailClock >= DETAIL_INTERVAL then
		detailClock = 0
		updateDetail()
	end
	-- desktop step-down: a window of frames that draw extra plots in full, with no build pending
	if measuring then
		table.insert(slowSample, dt)
	end
	slowClock += dt
	if slowClock >= SLOW_WINDOW then
		slowClock = 0
		if #slowSample >= SLOW_MIN_FRAMES then
			table.sort(slowSample)
			if slowSample[math.ceil(#slowSample * 0.95)] > SLOW_FRAME and desktopStep < #DESKTOP_STEPS then
				desktopStep += 1
				updateDetail()
			end
		end
		slowSample = {}
	end
	step()
	local animationNow = workspace:GetServerTimeNow()
	for _, view in views do view:AnimateIncubators(animationNow) end
	local ownView = views[ownSlot()]
	if ownView then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		ownView:UpdateIncubatorLabels(root and root.Position)
	end
	if tickClock >= TICK_INTERVAL then
		tickClock = 0
		local now = workspace:GetServerTimeNow()
		for _, view in views do
			view:Tick(now)
		end
		local due = nextRipe(ripeCheck)
		if due and due <= now then
			refresh() -- an own square's crop is ripe by its readyAt
		end
		ripeCheck = now
		if studio then
			folder:SetAttribute("Instances", #folder:GetDescendants())
			folder:SetAttribute("Pending", pendingCount())
		end
	end
end)

refresh()
updateDetail()
remotes:WaitForChild("RequestPlots"):FireServer()

return GardenView
