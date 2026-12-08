-- GardenField: the crop field behind the player's plot (E1a2, docs/EXPANSION.md §5). Server-only.
-- Every player has a field (FA, 2026-11-06: the field access gate and the P2 pens are gone).
-- State lives in PlayerProfile.Garden: Field = { Open = { ["n"] = true }, Squares["n"] = { Crop, Grown }, SettledAt }, Seeds[crop],
-- Items[crop], crop mastery (EV3b: Crops[crop] = { N }, Unlocked, Quest, Rested; below). Grown = growth seconds earned, SettledAt = the
-- server os.time() up to which growth was counted. Growth is settled on join (the time since SettledAt is an absence:
-- CropConfig.OfflineRate, capped), and while online (OnlineRate) every SettleSeconds, before every field action and on leave.
-- Ripe crops wait. The client only names a square, a crop or a count: prices, times and unlocks come from here.
-- Field pets (E1b): Garden.FieldPets[uid] = { Square, Job } (Job = "Tending", or "PestControl" for a pet without Tending: the stored
-- primary job), Garden.FieldPetSlots. E4-thin: a pet does every field job it has (Tending and Pest control), each with the reach of its
-- own level, and gains XP in both. A Tending pet works the squares
-- in its reach (PetConfig.ReachShape, CropConfig.Reach; the strongest pet counts): a ripe crop that was not tried yet is harvested
-- by the pet with the chance PetConfig.Strength(level) (Items, mastery; only while the barn has room) and replanted from Seeds; a
-- failed roll marks the planting Tried (it waits for the owner). It does so during an absence (the join settle; the new planting
-- gets the leftover growth) and, TD, while the owner is online once the crop has been ripe in reach for TendOnlineDelaySeconds (the
-- pass every TendPassSeconds; the settle before a field action and on leave never tends).
-- The roll is deterministic per owner and planting number (Squares[n].N from Field.Plantings), so a re-join never rerolls.
-- Placed pets earn aptitude XP on their own clock (WorkSeconds), independent of crop growth speed.
-- Crows (E4-thin, CropConfig.Crows): after Tending in the join settle, every common crop that was ripe during the absence while a crow
-- block overlapped it is rolled once per planting (Squares[n].Crow); one that loses the roll is eaten (the square is emptied) unless a
-- guard reaching the square wins its own roll (PetConfig.GuardChance; the strongest guard counts). At most Cap eaten per absence, only
-- once crop FromCrop is unlocked; rare crops are never eaten. State.field.notice.crows = { ate = { [crop] = n }, chased = { [uid] = n } },
-- State.field.crows = { from, to, active } is the forecast (the next crow block within a day, server times).
-- A profile from before the field converts once on join (Garden.Converted; E1b, kept by FA as the migration): the pets it had in
-- the P2 pens back to the inventory, CropConfig.PetSlotsFromPens slots, the rest of the pen prices (LegacyPenPrices) refunded; the
-- legacy pen fields (Pens, PenCount, Carry, LastSeen) are cleared on every join.
-- Size roll (E1c2): every harvest (the owner's or a Tending pet's) rolls CropConfig.SizeFactor from the planting number; the
-- barn keeps per crop the count (Items) and the summed factors (ItemSize; crops from before E1c2 count as 1 each), BestSize[crop]
-- = the best factor harvested. A sale of k of n pays CropConfig.SaleValue for k × ItemSize / n.
-- Harvest Hall (SH): `store` hands every crop that goes into the barn to HarvestHall.Harvested (the week's best, the Hall's boards).
-- Field upgrades (E1c1): Field.Upgrades = { Growth, Barn } levels (CropConfig.Upgrades): Growth multiplies the growth crops
-- earn (CropConfig.GrowthSpeed; pets' aptitude XP keeps the plain seconds), Barn raises the seed stock and the crops a Tending
-- pet may store (CropConfig.BarnFor).
-- Garden tools (E1c3): Garden.Tools = { Sorter, Cloches, Shears } levels (CropConfig.Tools), bought with Coins.
-- Sorter multiplies every harvest's size factor; Cloches multiply the growth earned while the owner is online (not the absence,
-- not the pets' aptitude XP); Shears give a second crop of the same size with their chance, rolled per planting number like
-- Tending (no mastery or seed for it; a Tending pet's second crop needs room in the barn).
-- Seed stall stock (ST): CropConfig.StallRotating(the restock block, Garden.Unlocked, the always set) says which rotating crops are in
-- stock; Garden.Stall = { Block, Bought = { [cropId] = n } } counts what the player bought of them in that block (reset when the block
-- changes); BuySeeds refuses `stock` (a rotating crop not in this block) and `soldOut` (more than CropConfig.StallCount - bought).
-- Market cart (E1c4): CropConfig.CartOffers(today's UTC day, Garden.Unlocked) are today's offers; Garden.Cart = { Day, Bought = { [key] = n } }
-- counts what the player bought of each (key = crop id, + "*" for the taste), reset when the day changes. BuyCart(slot, crop, count) sells
-- at the offer's price; the seeds join Seeds (within the barn). Plant needs only the seeds: a taste crop can be planted while it is
-- locked (BuySeeds keeps the lock; its plants count toward its own mastery, not toward an unlock).
-- Crops as pet food (E1a3): FeedCrop(uid, crop, count) feeds held crops to any owned pet for CropConfig xp each (half the sale), anywhere
-- (no plot distance: the Pets panel's detail page); at most as many as the pet needs for the max level (the last one may go past it),
-- the average size leaves the barn as in a sale. Mastery stays (it is earned at harvest).
-- Rare seeds from the obby (E2a): StageResults calls GardenField.ObbyFinish for every finish; CropConfig.ObbySeeds gives the rare crop of
-- the stage's world for a new Gold (World 2 on), the day's first medal finish (Garden.RareDay = that UTC day) and a full world meter
-- (Garden.WorldMeters[worldKey] = points). Rare crops are never sold as seeds (BuySeeds: "obby").
-- E2b seed pouch: the day's first medal finish on a stage also gives CropConfig.ObbySeeds.Pouch[medal] seeds of the common crop planted
-- last (Garden.LastCrop, set by Plant), only up to the barn's limit.
-- E2c Scouting: the equipped scouts' bonus (PetConfig.ScoutBonus) multiplies the meter points and adds a pouch seed at PouchExtraAt; each
-- medal finish gives every equipped pet with Scouting PetConfig.Scouting.XpPerFinish of aptitude XP (after the bonus is taken).
-- The field's shape is CropConfig.RowWidths (E1d2: 36 squares on a grid; 78 since FX); the player opens any locked square (BuySquare), the price
-- comes from the number already open (CropConfig.NextExpansion). Fields from before E1d2 (Count = the first squares
-- of a 4 x 3 field) move onto rows 1-3 (CropConfig.FromOldSquare), with their crops and field pets.
-- Remotes (in GardenRemotes): Plant(square, crop), Harvest(square), Uproot(square), BuySeeds(crop, count), Sell(crop, count),
-- BuySquare(square, expectedOpen), PlacePet(square, uid) (also moves a placed pet), LiftPet(uid), BuyPetSlot(expectedSlots),
-- BuyUpgrade(id, expectedLevel), BuyTool(id, expectedLevel), BuyCart(slot, crop, count), FeedCrop(uid, crop, count), Quest(crop, count),
-- CropPoint(crop, line) (client → server); answers on GardenRemotes.Result; GardenRemotes.State.field (the owner's panel).
-- Where they are accepted: at the own plot (GardenService.Usable: within 25 studs of the plot and its field) for the field actions and Sell (the barn is on the plot);
-- within GardenConfig.SeedStallDistance of the plaza's seed stall for BuySeeds and BuyCart (U4); anywhere for BuyUpgrade, BuyTool,
-- BuyPetSlot (U4: pure Coin buys from the Skills / Pets panels), FeedCrop, Quest and CropPoint.
-- Crop mastery (EV3b, CropConfig.Mastery): Garden.Crops[crop] = { N = plants grown } (common crops; a harvest by hand or a Tending pet adds
-- one, two while Garden.Rested lasts), Garden.Unlocked = { [crop] = true } (Potato and rare crops are always open). The next common crop
-- opens when the previous one reaches its `step`; a crop with a `quest` opens through Garden.Quest = { Crop, Got = { [crop] = n } } (crops
-- handed in piece by piece with Quest, kept without expiry; the last piece gives QuestSeeds seeds of it). Rested mastery is silent: the
-- join settle adds (days away - 1) x RestPerDay to Garden.Rested (cap RestCap); it is never sent to the client.
-- Crop upgrades (EV3c): Garden.Crops[crop].Pts = { [line] = 1 } (Value, Size, Speed; one point per mastery level, one per line), spent
-- with CropPoint(crop, line) from anywhere. Value multiplies the sale (also of crops already in the barn), Size every harvest's size
-- factor (and the growing square's look), Speed that crop's growth (from the moment the point is spent: settled first).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GardenConfig = require(ReplicatedStorage.GardenConfig)
local Num = require(ReplicatedStorage.Num)
local CropConfig = require(ReplicatedStorage.CropConfig)
local PetConfig = require(ReplicatedStorage.PetConfig)
local PlayerProfile = require(ServerScriptService.PlayerProfile)
local CoinRewards = require(ServerScriptService.CoinRewards)
local GardenService = require(ServerScriptService.GardenService)
local StageConfig = require(ReplicatedStorage.StageConfig)
local PetService = require(ServerScriptService.PetService)
local Telemetry = require(ServerScriptService.Telemetry)
local TalentConfig = require(ReplicatedStorage.TalentConfig)
local HarvestHall = require(ServerScriptService.HarvestHall)
local GardenRequests = require(ServerScriptService.GardenRequests)

local plantEvent = GardenService.Remote("Plant") -- client → server: (square: number, crop: string)
local harvestEvent = GardenService.Remote("Harvest") -- client → server: (square: number)
local uprootEvent = GardenService.Remote("Uproot") -- client → server: (square: number) (dig up a growing crop, no refund)
local buySeedsEvent = GardenService.Remote("BuySeeds") -- client → server: (crop: string, count: number)
local sellEvent = GardenService.Remote("Sell") -- client → server: (crop: string, count: number)
local buySquareEvent = GardenService.Remote("BuySquare") -- client → server: (square: number, expectedOpen: number)
local placePetEvent = GardenService.Remote("PlacePet") -- client → server: (square: number, uid: string)
local liftPetEvent = GardenService.Remote("LiftPet") -- client → server: (uid: string)
local buyPetSlotEvent = GardenService.Remote("BuyPetSlot") -- client → server: (expectedSlots: number)
local buyUpgradeEvent = GardenService.Remote("BuyUpgrade") -- client → server: (id: string, expectedLevel: number)
local buyToolEvent = GardenService.Remote("BuyTool") -- client → server: (id: string, expectedLevel: number)
local buyCartEvent = GardenService.Remote("BuyCart") -- client → server: (slot: number, crop: string, count: number)
local feedCropEvent = GardenService.Remote("FeedCrop") -- client → server: (uid: string, crop: string, count: number)
local questEvent = GardenService.Remote("Quest") -- client → server: (crop: string, count: number) (EV3b: hand in toward the open quest)
local cropPointEvent = GardenService.Remote("CropPoint") -- client → server: (crop: string, line: string) (EV3c: spend a crop's point)
local petHarvestEvent = GardenService.Remote("PetHarvest") -- server → every client: (ownerId, { { uid, square, crop, count, size } }) (TD)

local reject = GardenService.Reject

local settledOnline = {} -- [Player] = true once the join settle ran (later settles count as online time)
local notices = {} -- [Player] = { converted?, tended?, crows?, away?, … } for this session (settleFor; the conversion, the absence)
local ripeSince = {} -- TD: [Player] = { ["square:planting:picks"] = os.clock() when a pass first saw it ripe in a Tending pet's reach }

local GardenField = {}

local finite = Num.Finite

local function count(value: any): number
	return if finite(value) then math.max(0, math.floor(value)) else 0
end

-- { [cropId] = whole number > 0 } from whatever is stored (unknown crops and zeros dropped).
local function cleanStock(stock)
	local clean = {}
	if type(stock) == "table" then
		for id, n in stock do
			if CropConfig.ById[id] and count(n) > 0 then
				clean[id] = count(n)
			end
		end
	end
	return clean
end

-- Number of squares in the set `open`.
local function openCount(open): number
	local n = 0
	for _ in open do
		n += 1
	end
	return n
end

-- { [square] = true } of the stored open set ({ ["n"] = true }) or, for a field from before E1d2, of its Count first squares
-- moved onto the new grid; at least StartOpen. Returns the set and the old-to-new square map of a migrated field (nil otherwise).
local function openSet(field): ({ [number]: boolean }, { [number]: number }?)
	local open, moved = {}, nil
	if type(field.Open) == "table" then
		for key, value in field.Open do
			local n = tonumber(key)
			if value == true and n and CropConfig.Cell(n) then
				open[n] = true
			end
		end
	elseif field.Count ~= nil then
		moved = {}
		for old = 1, math.clamp(count(field.Count), CropConfig.StartSquares, 12) do
			local n = CropConfig.FromOldSquare(old) :: number
			open[n] = true
			moved[old] = n
		end
	end
	if openCount(open) < CropConfig.StartSquares then
		for _, n in CropConfig.StartOpen do
			open[n] = true
		end
	end
	return open, moved
end

-- Garden.Quest for the next locked crop when that crop opens by a quest (progress kept, capped at the need), else nil.
local function syncQuest(garden)
	local target = CropConfig.NextLocked(garden.Unlocked)
	local quest = type(garden.Quest) == "table" and garden.Quest
	if not (target and target.quest) then
		garden.Quest = nil
		return
	end
	local got = {}
	if quest and quest.Crop == target.id and type(quest.Got) == "table" then
		for id, need in target.quest do
			local n = math.min(count(quest.Got[id]), need)
			got[id] = if n > 0 then n else nil
		end
	end
	garden.Quest = { Crop = target.id, Got = got }
end

-- The profile's field, cleaned (idempotent), and its open set { [square] = true }, or nil without a garden table. A player gets
-- a new field the first time: the StartOpen squares, empty, and StartSeeds.
local function fieldOf(player: Player, profile)
	local garden = profile.Garden
	if type(garden) ~= "table" then
		return nil
	end
	local field = garden.Field
	if type(field) ~= "table" then
		field = { Squares = {}, SettledAt = os.time() }
		garden.Field = field
		garden.Seeds = table.clone(CropConfig.StartSeeds)
		garden.Items = {}
		garden.ItemSize = {}
	end
	local open, moved = openSet(field)
	field.Open = {}
	for n in open do
		field.Open[tostring(n)] = true
	end
	field.Count = nil
	if not finite(field.SettledAt) then
		field.SettledAt = os.time()
	end
	local squares = {}
	if type(field.Squares) == "table" then
		for key, square in field.Squares do
			local index = tonumber(key)
			if moved and index then
				index = moved[index]
			end
			if
				index
				and open[index]
				and type(square) == "table"
				and CropConfig.ById[square.Crop]
			then
				local tree = CropConfig.ById[square.Crop].tree
				if tree then -- TR: Grown up to First, Fruit up to Cap, Next below a fruit time; Tried / Crow = the pick count rolled at
					local picks = count(square.Picks)
					squares[tostring(index)] = {
						Crop = square.Crop,
						Grown = if finite(square.Grown) then math.clamp(square.Grown, 0, tree.First) else 0,
						N = count(square.N),
						Fruit = math.min(count(square.Fruit), tree.Cap),
						Next = if finite(square.Next) then math.clamp(square.Next, 0, CropConfig.ById[square.Crop].growSeconds) else 0,
						Picks = picks,
						Tried = if square.Tried == picks then picks else nil,
						Crow = if square.Crow == picks then picks else nil,
					}
				else
					squares[tostring(index)] = {
						Crop = square.Crop,
						Grown = if finite(square.Grown) then math.max(0, square.Grown) else 0,
						N = count(square.N),
						Tried = if square.Tried == true then true else nil,
						Crow = if square.Crow == true then true else nil,
					}
				end
			end
		end
	end
	-- TR4: a tree takes its 2 x 2 block; a tree that does not fit (a 1 x 1 tree from before TR4 next to other plants or at the field's
	-- edge) goes back to the barn as its sapling (after the stock is cleaned below)
	local order = {}
	for key in squares do
		table.insert(order, tonumber(key))
	end
	table.sort(order)
	local taken, saplings = {}, {}
	for _, n in order do
		if not CropConfig.ById[squares[tostring(n)].Crop].tree then
			taken[n] = true
		end
	end
	for _, n in order do
		local id = squares[tostring(n)].Crop
		if CropConfig.ById[id].tree then
			local block = CropConfig.TreeBlock(n)
			local fits = block ~= nil
			for _, m in block or {} do
				fits = fits and open[m] == true and not taken[m]
			end
			if fits then
				for _, m in block :: { number } do
					taken[m] = true
				end
			else
				squares[tostring(n)] = nil
				saplings[id] = (saplings[id] or 0) + 1
			end
		end
	end
	field.Squares = squares
	field.Plantings = count(field.Plantings)
	for _, square in squares do
		if square.N == 0 then -- planted before E1b: give it its own planting number
			field.Plantings += 1
			square.N = field.Plantings
		end
	end
	garden.Seeds = cleanStock(garden.Seeds)
	for id, n in saplings do
		garden.Seeds[id] = (garden.Seeds[id] or 0) + n
	end
	garden.Items = cleanStock(garden.Items)
	-- sizes: one summed factor per stored crop, within what its count can hold (missing = factor 1 each, from before E1c2)
	local low, high = CropConfig.SizeBounds()
	local sizes, best = {}, {}
	for id, n in garden.Items do
		local stored = type(garden.ItemSize) == "table" and garden.ItemSize[id]
		sizes[id] = if finite(stored) and stored > 0 then math.clamp(stored, n * low, n * high) else n
	end
	if type(garden.BestSize) == "table" then
		for id, factor in garden.BestSize do
			if CropConfig.ById[id] and finite(factor) and factor > 0 then
				best[id] = math.clamp(factor, low, high)
			end
		end
	end
	garden.ItemSize = sizes
	garden.BestSize = best
	local earned = {} -- Coins each crop paid in sales and request bonuses (crop page stats; missing = 0)
	if type(garden.Earned) == "table" then
		for id, coins in garden.Earned do
			if CropConfig.ById[id] and finite(coins) and coins > 0 then
				earned[id] = math.floor(coins)
			end
		end
	end
	garden.Earned = earned
	-- crop mastery (EV3b): counts of common crops, the unlocked set, the open quest (for the next locked crop only), the rested pool
	local crops = {}
	if type(garden.Crops) == "table" then
		for id, entry in garden.Crops do
			local crop = CropConfig.ById[id]
			if crop and not crop.rare and type(entry) == "table" and count(entry.N) > 0 then
				local clean = table.clone(entry)
				clean.N = count(entry.N)
				local pts = nil -- EV3c: { [line] = points } for each line with a point (whole numbers up to Points.PerLine)
				for _, line in CropConfig.PointLines do
					local n = CropConfig.PointsIn(entry.Pts, line)
					if n > 0 then
						pts = pts or {}
						pts[line] = n
					end
				end
				clean.Pts = pts
				crops[id] = clean
			end
		end
	end
	garden.Crops = crops
	local unlocked = {}
	if type(garden.Unlocked) == "table" then
		for id, value in garden.Unlocked do
			local crop = CropConfig.ById[id]
			if crop and not crop.rare and value == true then
				unlocked[id] = true
			end
		end
	end
	garden.Unlocked = unlocked
	syncQuest(garden)
	garden.Rested = if finite(garden.Rested) then math.clamp(garden.Rested, 0, CropConfig.Mastery.RestCap) else 0
	local upgrades = {}
	for _, upgrade in CropConfig.Upgrades do
		local level = CropConfig.UpgradeLevel(field.Upgrades, upgrade.id)
		upgrades[upgrade.id] = if level > 0 then level else nil
	end
	field.Upgrades = upgrades
	local tools = {}
	for _, tool in CropConfig.Tools do
		local level = CropConfig.ToolLevel(garden.Tools, tool.id)
		tools[tool.id] = if level > 0 then level else nil
	end
	garden.Tools = tools
	local cart = type(garden.Cart) == "table" and garden.Cart
	local bought = {}
	if cart and type(cart.Day) == "number" and type(cart.Bought) == "table" then
		for key, n in cart.Bought do
			if type(key) == "string" and CropConfig.ById[(string.gsub(key, "%*$", ""))] and count(n) > 0 then
				bought[key] = count(n)
			end
		end
	end
	garden.Cart = { Day = if cart and type(cart.Day) == "number" then cart.Day else 0, Bought = bought }
	local stall = type(garden.Stall) == "table" and garden.Stall
	local stallBought = {}
	if stall and type(stall.Block) == "number" and type(stall.Bought) == "table" then
		for id, n in stall.Bought do
			if type(id) == "string" and CropConfig.ById[id] and count(n) > 0 then
				stallBought[id] = count(n)
			end
		end
	end
	garden.Stall = { Block = if stall and type(stall.Block) == "number" then stall.Block else 0, Bought = stallBought }
	local meterSizes = CropConfig.ObbySeeds.MeterSize
	local stageMeterCap = math.max(table.unpack(meterSizes))
	local worldMeterCap = stageMeterCap * #StageConfig.Stages
	local worldMeters = {}
	if type(garden.WorldMeters) == "table" then
		for world in meterSizes do
			local key = tostring(world)
			local points = garden.WorldMeters[key]
			if finite(points) and points > 0 then
				worldMeters[key] = math.min(points, worldMeterCap)
			end
		end
	end
	-- Keep all unfinished stage progress. Overflow pays through ObbyFinish on the next medal finish in that world.
	if type(garden.Meters) == "table" then
		for key, points in garden.Meters do
			local stage = StageConfig.ByKey[key]
			if stage and stage.world and meterSizes[stage.world] and finite(points) and points > 0 then
				local worldKey = tostring(stage.world)
				worldMeters[worldKey] = math.min((worldMeters[worldKey] or 0) + math.min(points, stageMeterCap), worldMeterCap)
			end
		end
	end
	garden.WorldMeters = worldMeters
	garden.Meters = nil
	local meterSeeds = {} -- rare seeds each world meter gave ({ ["1"] = n }; every MeterEvery-th can be a rare tree's sapling)
	if type(garden.MeterSeeds) == "table" then
		for world, n in garden.MeterSeeds do
			if type(world) == "string" and count(n) > 0 then
				meterSeeds[world] = count(n)
			end
		end
	end
	garden.MeterSeeds = meterSeeds
	garden.RareDay = if finite(garden.RareDay) then garden.RareDay else nil
	local last = type(garden.LastCrop) == "string" and CropConfig.ById[garden.LastCrop]
	garden.LastCrop = if last and not last.rare and not last.tree then last.id else nil

	-- field pets: an owned pet with the job's aptitude, on an owned square of its own, within the slots (in uid order);
	-- PetService unequips a field pet (equipped and on the field never both)
	garden.FieldPetSlots = math.clamp(count(garden.FieldPetSlots), 1, #CropConfig.PetSlotPrices)
	local pets, taken, placed = {}, {}, 0
	if type(garden.FieldPets) == "table" then
		local uids = {}
		for uid in garden.FieldPets do
			if type(uid) == "string" then
				table.insert(uids, uid)
			end
		end
		table.sort(uids)
		for _, uid in uids do
			local entry = garden.FieldPets[uid]
			local square = type(entry) == "table" and entry.Square
			if moved and type(square) == "number" then
				square = moved[square]
			end
			if
				type(square) == "number"
				and open[square]
				and not taken[square]
				and (entry.Job == "Tending" or entry.Job == "PestControl")
				and profile.Pets[uid]
				and PetConfig.AptitudeLevel(profile.Pets[uid], entry.Job) > 0
				and placed < garden.FieldPetSlots
			then
				pets[uid] = { Square = square, Job = entry.Job }
				taken[square] = true
				placed += 1
			end
		end
	end
	garden.FieldPets = pets
	-- E5a: the daily requests (cleaned, and filled on a new UTC day or once 2 crops qualify)
	GardenRequests.Clean(garden)
	GardenRequests.Fill(player, garden)
	return field, open
end
GardenField.FieldOf = fieldOf

-- Garden.Cart for today (a new day starts with nothing bought), and the key under which offer `offer` counts.
local function cartToday(garden)
	local today = CropConfig.CartDay(os.time())
	if garden.Cart.Day ~= today then
		garden.Cart = { Day = today, Bought = {} }
	end
	return garden.Cart, today
end
local function cartKey(offer): string
	return offer.crop.id .. (if offer.taste then "*" else "")
end

-- ST: Garden.Stall for the current restock block (a new block starts with nothing bought), and the block.
local function stallNow(garden)
	local block = CropConfig.StallBlock(os.time())
	if garden.Stall.Block ~= block then
		garden.Stall = { Block = block, Bought = {} }
	end
	return garden.Stall, block
end

-- ST: the crops always in stock for this profile: the staples, the newest crop, the common crops of every talent's next level and of
-- the open quest.
local function stallAlways(profile)
	local garden = profile.Garden
	local extra = {}
	for _, talent in TalentConfig.List do
		for id in TalentConfig.NextCrops(talent.id, TalentConfig.LevelOf(profile, talent.id)) do
			table.insert(extra, id)
		end
	end
	local quest = type(garden.Quest) == "table" and CropConfig.ById[garden.Quest.Crop]
	if quest and type(quest.quest) == "table" then
		for id in quest.quest do
			table.insert(extra, id)
		end
	end
	return CropConfig.StallAlways(garden.Unlocked, extra)
end

-- ST: the stall for the panel: { block, endsAt, left = { [cropId] = seeds left } } for the rotating crops (0 = not in this block or
-- sold out); a crop not in `left` is always in stock.
local function stallState(profile)
	local stall, block = stallNow(profile.Garden)
	local left = {}
	for id, inStock in CropConfig.StallRotating(block, profile.Garden.Unlocked, stallAlways(profile)) do
		left[id] = if inStock then math.max(0, CropConfig.StallCount(CropConfig.ById[id]) - (stall.Bought[id] or 0)) else 0
	end
	return { block = block, endsAt = CropConfig.StallEnds(block), left = left }
end

-- EV3b: opens every next crop whose previous crop has reached its `step` plants (a quest crop waits for its quest), then moves the
-- quest along. Returns the last crop id opened, or nil.
local function openByCount(player: Player, garden): string?
	local opened = nil
	while true do
		local target = CropConfig.NextLocked(garden.Unlocked)
		if not target or target.quest then
			break
		end
		local previous, need = CropConfig.UnlockNeed(target)
		local entry = previous and garden.Crops[previous.id]
		if not need or not entry or entry.N < need then
			break
		end
		garden.Unlocked[target.id] = true
		Telemetry.CropUnlocked(player, target.id, target.order, "count")
		opened = target.id
	end
	syncQuest(garden)
	return opened
end

-- EV3b: one plant of `crop` grown (a harvest by hand or by a Tending pet). Rare crops have no mastery (nil), except one with
-- `masteryOf`, which counts toward that crop's (a Golden apple toward the Apple). Returns the Harvest answer's part
-- { mastery = { crop, n, level }, levelUp?, unlocked? } (mastery.crop = the crop counted).
local function addPlant(player: Player, garden, crop)
	if crop.masteryOf then
		crop = CropConfig.ById[crop.masteryOf]
	end
	if not crop or crop.rare then
		return nil
	end
	local entry = garden.Crops[crop.id]
	if not entry then
		entry = { N = 0 }
		garden.Crops[crop.id] = entry
	end
	local before = CropConfig.MasteryLevel(crop, entry.N, entry.Pts)
	local plants = 1
	if garden.Rested > 1e-9 and crop.step then -- rested mastery (silent): the plant counts double and uses 1 / step of the pool (not trees)
		plants = 2
		garden.Rested -= 1 / crop.step
		if garden.Rested < 1e-9 then
			garden.Rested = 0
		end
	end
	entry.N += plants
	local level = CropConfig.MasteryLevel(crop, entry.N, entry.Pts)
	if level > before then
		Telemetry.CropLevel(player, crop.id, level)
	end
	return {
		mastery = { crop = crop.id, n = entry.N, level = level },
		levelUp = level > before or nil,
		unlocked = openByCount(player, garden),
	}
end

-- EV3b rested mastery: an absence of `away` seconds adds its days past the first x RestPerDay to Garden.Rested (cap RestCap).
local function addRest(garden, away: number)
	local rules = CropConfig.Mastery
	local day = CropConfig.DaySeconds
	if away > day then
		garden.Rested = math.min(rules.RestCap, garden.Rested + (away - day) / day * rules.RestPerDay)
	end
end

-- Whether the Shears give planting number `n` of `player` a second crop: the same planting always rolls the same.
local function shearsExtra(player: Player, garden, n: number): boolean
	local chance = CropConfig.ToolEffect(garden.Tools, "Shears")
	return chance > 0 and Random.new(player.UserId * 6271 + n * 15485863):NextNumber() < chance
end

-- The points table of `crop` (EV3c; nil = none).
local function pointsOf(garden, crop)
	local entry = garden.Crops[crop.id]
	return entry and entry.Pts
end

local function harvestSize(player: Player, garden, crop, planting: number): number
	return CropConfig.SizeFactor(player.UserId, planting) * (1 + CropConfig.ToolEffect(garden.Tools, "Sorter"))
		* CropConfig.SizeMult(pointsOf(garden, crop))
end

-- Puts one harvested crop into the barn, with a second of the same size when extra.
-- The plot feed and the harvest use the same deterministic size calculation.
local function store(player: Player, garden, crop, planting: number, extra: boolean?): (number, boolean)
	local factor = harvestSize(player, garden, crop, planting)
	local n = if extra then 2 else 1
	garden.Items[crop.id] = (garden.Items[crop.id] or 0) + n
	garden.ItemSize[crop.id] = (garden.ItemSize[crop.id] or 0) + factor * n
	local record = factor > (garden.BestSize[crop.id] or 0)
	if record then
		garden.BestSize[crop.id] = factor
	end
	HarvestHall.Harvested(player, crop, factor, pointsOf(garden, crop)) -- SH: the week's best and the Hall's boards
	GardenRequests.Track(player, garden, crop, n) -- E5a: harvests count toward the open requests of the crop
	return factor, record
end

-- [square] = { chance, uid } of the strongest Tending pet that reaches it (the same job does not stack; ties: the lower uid, as
-- the client's reach borders).
local function tendingStrength(profile, open)
	local best = {}
	for uid, entry in profile.Garden.FieldPets do
		local level = PetConfig.AptitudeLevel(profile.Pets[uid], "Tending") -- every placed pet with Tending tends (E4-thin)
		if level > 0 then
			local chance = PetConfig.Strength(level)
			for _, n in CropConfig.Reach(entry.Square, PetConfig.ReachShape(level), open) do
				if not best[n] or chance > best[n].chance or (chance == best[n].chance and uid < best[n].uid) then
					best[n] = { chance = chance, uid = uid }
				end
			end
		end
	end
	return best
end

local function tenderChance(pet): number
	return pet.chance
end

-- [square] = { chance, uid } of the strongest guard against crows that reaches it (E4-thin).
local function guardStrength(profile, open)
	local best = {}
	for uid, entry in profile.Garden.FieldPets do
		local pet = profile.Pets[uid]
		local level = PetConfig.AptitudeLevel(pet, "PestControl")
		if level > 0 then
			local chance = PetConfig.GuardChance(level, pet.Spec, "Crows")
			for _, n in CropConfig.Reach(entry.Square, PetConfig.ReachShape(level), open) do
				if not best[n] or chance > best[n].chance then
					best[n] = { chance = chance, uid = uid }
				end
			end
		end
	end
	return best
end

-- The crow roll and the guard roll of `player`'s planting number `n` (E4-thin), uniform in [0, 1), deterministic like tendRoll.
local function crowRoll(player: Player, n: number): number
	return Random.new(player.UserId * 6997 + n * 130003 + 17):NextNumber()
end
local function guardRoll(player: Player, n: number): number
	return Random.new(player.UserId * 5003 + n * 150001 + 29):NextNumber()
end

-- The Tending roll of `player`'s planting number `n`, uniform in [0, 1): the same planting always rolls the same.
local function tendRoll(player: Player, n: number): number
	return Random.new(player.UserId * 7919 + n * 104729):NextNumber()
end

-- TR: the Tending roll of tree planting `n` at its `picks`-th pick, and the crow / guard rolls likewise: a tree rolls once per pick.
local function treeRoll(player: Player, n: number, picks: number, salt: number): number
	return Random.new(player.UserId * 7907 + n * 104723 + picks * 7727 + salt):NextNumber()
end

-- TR: the trees of `id` a player has: saplings held + planted (a rare tree's tree.Max caps its meter saplings).
local function treesOwned(garden, field, id: string): number
	local n = garden.Seeds[id] or 0
	for _, square in field.Squares do
		if square.Crop == id then
			n += 1
		end
	end
	return n
end

-- TR4: { [square] = anchor } of the squares the field's trees take (CropConfig.TreeCover).
local function coverOf(field): { [number]: number }
	return CropConfig.TreeCover(function(n)
		local entry = field.Squares[tostring(n)]
		return entry and CropConfig.ById[entry.Crop]
	end)
end

-- TR4: the best of `map[n]` over the squares of tree `anchor` (a tree is in a pet's reach when any of its squares is); `score`
-- ranks two values.
local function blockBest(map, anchor: number, score: (any) -> number)
	local best = nil
	for _, n in CropConfig.TreeBlock(anchor) or { anchor } do
		local value = map[n]
		if value ~= nil and (best == nil or score(value) > score(best)) then
			best = value
		end
	end
	return best
end

-- TR: whether square `square` of `crop` holds something to harvest: a crop at its grow time, a tree with fruit.
local function isRipe(crop, square): boolean
	if crop.tree then
		return (square.Fruit or 0) > 0
	end
	return square.Grown >= crop.growSeconds
end

-- TR: picks `amount` fruit of tree square `entry` into the barn. Each fruit takes the next field planting number for its size roll (a
-- re-join cannot reroll it) and counts one plant (mastery), for the Hall and the requests (store). Returns the biggest size factor,
-- whether a fruit set a record, and the last plant answer ({ mastery, levelUp?, unlocked? } or nil).
local function pickFruit(player: Player, garden, field, crop, entry, amount: number): (number, boolean, any)
	local biggest, record, grown, levelUp = 0, false, nil, false
	for _ = 1, amount do
		field.Plantings += 1
		local factor, best = store(player, garden, crop, field.Plantings)
		biggest = math.max(biggest, factor)
		record = record or best
		grown = addPlant(player, garden, crop) or grown
		levelUp = levelUp or (grown ~= nil and grown.levelUp == true)
	end
	if grown then
		grown.levelUp = levelUp or nil
	end
	entry.Fruit -= amount
	entry.Picks += 1
	return biggest, record, grown
end

-- A Tending pet's turn at tree square `entry` (TR): one roll per pick count against `chance`; a success picks the fruit the barn
-- (capacity `barn`) has room for. Returns the fruit picked (0 = none), the biggest size factor and the plant answer (addPlant).
local function petPick(player: Player, garden, field, crop, entry, chance: number, barn: number): (number, number, any)
	local room = barn - CropConfig.SeedTotal(garden.Items)
	if entry.Fruit <= 0 or entry.Tried == entry.Picks or room <= 0 then
		return 0, 0, nil
	end
	if treeRoll(player, entry.N, entry.Picks, 1) >= chance then
		entry.Tried = entry.Picks -- the pet did not get to it: it waits for the owner (or the next pick)
		return 0, 0, nil
	end
	local picked = math.min(entry.Fruit, room)
	local factor, _, grown = pickFruit(player, garden, field, crop, entry, picked)
	return picked, factor, grown
end

-- A Tending pet's turn at the ripe crop `entry` on square `key`: the planting's one roll against `chance`; a success stores the
-- crop (two with the Shears, room permitting) and replants the square from the seeds held, the new planting with `leftover` growth
-- (no seed: the square stays empty). Returns the crops stored (0 = the roll lost, now or before, or the barn is full), the size
-- factor and the plant answer (addPlant).
local function petHarvest(player: Player, garden, field, key: string, crop, entry, chance: number, barn: number, leftover: number): (number, number, any)
	if entry.Tried or CropConfig.SeedTotal(garden.Items) >= barn then
		return 0, 0, nil
	end
	if tendRoll(player, entry.N) >= chance then
		entry.Tried = true -- the pet did not get to it: it waits for the owner
		return 0, 0, nil
	end
	local extra = shearsExtra(player, garden, entry.N) and CropConfig.SeedTotal(garden.Items) + 1 < barn
	local factor = store(player, garden, crop, entry.N, extra)
	local grown = addPlant(player, garden, crop)
	local replant = nil
	if (garden.Seeds[crop.id] or 0) > 0 then
		garden.Seeds[crop.id] -= 1
		if garden.Seeds[crop.id] == 0 then
			garden.Seeds[crop.id] = nil
		end
		field.Plantings += 1
		replant = { Crop = crop.id, Grown = leftover, N = field.Plantings }
	end
	field.Squares[key] = replant
	return if extra then 2 else 1, factor, grown
end

-- TD: adds what the owner is told about a pet's online harvest to `news` ({ levels = { { crop, level } }, unlocked = { cropId } },
-- nil while empty): a crop's new ★ and a newly opened crop (`grown` = the plant answer). The harvest itself is not said.
local function addNews(news, grown)
	if not (grown and (grown.levelUp or grown.unlocked)) then
		return news
	end
	news = news or { levels = {}, unlocked = {} }
	if grown.levelUp then
		table.insert(news.levels, { crop = grown.mastery.crop, level = grown.mastery.level })
	end
	if grown.unlocked then
		table.insert(news.unlocked, grown.unlocked)
	end
	return news
end

-- The planted squares' keys in square order (replants take planting numbers in a fixed order).
local function squareKeys(field): { string }
	local keys = {}
	for key in field.Squares do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		return tonumber(a) < tonumber(b)
	end)
	return keys
end

-- Adds the growth since SettledAt to every planted square and moves SettledAt to now: an absence (the join) at the offline
-- rate, anything else at the online rate. In an absence Tending pets harvest and replant the ripe crops in their reach (online
-- they do it in tendOnline only).
-- Placed pets gain aptitude XP by WorkSeconds, preserving their training pace. In an absence crows raid afterwards (E4-thin). Returns whether a
-- square's look, a crop or a pet's aptitude level changed, { [cropId] = harvests by pets } (nil when none), the raid
-- ({ ate = { [cropId] = n }, chased = { [uid] = n } }, nil when nothing happened) and the pets' biggest harvest ({ crop, factor }
-- or nil; E5b ledger).
local RIPEN_EPSILON = 1e-7 -- fractional speed boosts can leave a mathematically ripe crop just below its boundary
local function settle(player: Player, profile, field, open, absence: boolean): (boolean, { [string]: number }?, any)
	local now = os.time()
	local start = field.SettledAt
	local elapsed = if field.SettledAt <= now then now - field.SettledAt else 0
	local growth = if absence then CropConfig.Growth(0, elapsed) else CropConfig.Growth(elapsed, 0)
	local work = if absence then CropConfig.WorkSeconds(0, elapsed) else CropConfig.WorkSeconds(elapsed, 0)
	field.SettledAt = now
	if absence then
		addRest(profile.Garden, elapsed)
	end
	if growth <= 0 then
		return false, nil
	end
	local garden = profile.Garden
	local cloches = if absence then 1 else 1 + CropConfig.ToolEffect(garden.Tools, "Cloches") -- online growth only
	local cropGrowth = growth * cloches * CropConfig.GrowthSpeed(CropConfig.UpgradeLevel(field.Upgrades, "Growth"))
	local barn = CropConfig.BarnFor(CropConfig.UpgradeLevel(field.Upgrades, "Barn"))
	local strength = if absence then tendingStrength(profile, open) else {}
	local changed, tended, biggest = false, nil, nil
	local hadFruit = {} -- TR: [square key] = true for a tree that had fruit before this settle
	local keys = squareKeys(field)
	local function harvested(id: string, n: number, factor: number)
		tended = tended or {}
		tended[id] = (tended[id] or 0) + n
		if not biggest or factor > biggest.factor then
			biggest = { crop = id, factor = factor }
		end
	end
	for _, key in keys do
		local square = field.Squares[key]
		local crop = CropConfig.ById[square.Crop]
		local before = CropConfig.Stage(crop, square.Grown, square.Fruit)
		local growthOf = cropGrowth * CropConfig.SpeedMult(pointsOf(garden, crop)) -- EV3c Speed
		if crop.tree then -- TR: the tree stays; a Tending pet picks its fruit once per pick count (into the barn's room)
			local fruitBefore = square.Fruit
			if fruitBefore > 0 then
				hadFruit[key] = true -- for the crows: fruit hung from the start of this absence
			end
			CropConfig.GrowTree(crop, square, growthOf, RIPEN_EPSILON)
			local pet = blockBest(strength, tonumber(key) :: number, tenderChance)
			if pet then
				local picked, factor = petPick(player, garden, field, crop, square, pet.chance, barn)
				if picked > 0 then
					harvested(crop.id, picked, factor)
				end
			end
			changed = changed or square.Fruit ~= fruitBefore or CropConfig.Stage(crop, square.Grown, square.Fruit) ~= before
			continue
		end
		square.Grown += growthOf
		if square.Grown < crop.growSeconds and crop.growSeconds - square.Grown <= RIPEN_EPSILON then
			square.Grown = crop.growSeconds
		end
		local pet = strength[tonumber(key)]
		local entry = square
		while pet and entry and entry.Grown >= crop.growSeconds do
			local leftover = math.min(entry.Grown - crop.growSeconds, growthOf) -- growth from before this absence does not carry over
			local stored, factor = petHarvest(player, garden, field, key, crop, entry, pet.chance, barn, leftover)
			if stored == 0 then
				break
			end
			harvested(crop.id, stored, factor)
			entry = field.Squares[key]
		end
		changed = changed or entry ~= square or CropConfig.Stage(crop, square.Grown) ~= before
	end
	for uid in garden.FieldPets do
		local pet = profile.Pets[uid]
		if pet then -- both field jobs learn (E4-thin); GainAptitudeXp ignores an aptitude the pet lacks
			local levels = PetConfig.GainAptitudeXp(pet, "Tending", work) + PetConfig.GainAptitudeXp(pet, "PestControl", work)
			changed = changed or levels > 0
		end
	end

	-- E4-thin crows: the crops that were ripe while a crow block overlapped the absence, in square order
	local raid = nil
	local rules = CropConfig.Crows
	if absence and CropConfig.IsUnlocked(garden.Unlocked, rules.FromCrop) then
		local baseRate = CropConfig.OfflineRate * CropConfig.GrowthSpeed(CropConfig.UpgradeLevel(field.Upgrades, "Growth"))
		local grownUntil = start + math.min(elapsed, CropConfig.OfflineCapSeconds) -- offline growth stops at the cap
		local guards = guardStrength(profile, open)
		local eaten = 0
		for _, key in keys do
			local entry = field.Squares[key]
			local crop = entry and CropConfig.ById[entry.Crop]
			if crop and crop.tree then -- TR: crows take one fruit of a common tree, never the tree; one roll per pick count
				if not crop.rare and entry.Fruit > 0 and entry.Crow ~= entry.Picks then
					local rate = baseRate * CropConfig.SpeedMult(pointsOf(garden, crop))
					-- fruit from before the absence hung all of it; else the oldest fruit came at the latest this many growth seconds
					-- before the growth ended
					local ripeAt = if hadFruit[key] then start
						else math.max(start, grownUntil - entry.Fruit * crop.growSeconds / rate)
					if ripeAt < now and CropConfig.CrowsBetween(ripeAt, now) then
						entry.Crow = entry.Picks
						if treeRoll(player, entry.N, entry.Picks, 2) < rules.Chance then
							raid = raid or { ate = {}, chased = {} }
							local guard = blockBest(guards, tonumber(key) :: number, function(value)
								return value.chance
							end)
							if guard and treeRoll(player, entry.N, entry.Picks, 3) < guard.chance then
								raid.chased[guard.uid] = (raid.chased[guard.uid] or 0) + 1
							else
								entry.Fruit -= 1
								raid.ate[crop.id] = (raid.ate[crop.id] or 0) + 1
								changed = true
								eaten += 1
								if eaten >= rules.Cap then
									break
								end
							end
						end
					end
				end
			elseif crop and not crop.rare and not entry.Crow and entry.Grown >= crop.growSeconds then
				local rate = baseRate * CropConfig.SpeedMult(pointsOf(garden, crop))
				local ripeAt = math.max(start, grownUntil - (entry.Grown - crop.growSeconds) / rate)
				if ripeAt < now and CropConfig.CrowsBetween(ripeAt, now) then
					entry.Crow = true -- rolled: this planting faces crows only once
					if crowRoll(player, entry.N) < rules.Chance then
						raid = raid or { ate = {}, chased = {} }
						local guard = guards[tonumber(key)]
						if guard and guardRoll(player, entry.N) < guard.chance then
							raid.chased[guard.uid] = (raid.chased[guard.uid] or 0) + 1
						else
							field.Squares[key] = nil
							raid.ate[crop.id] = (raid.ate[crop.id] or 0) + 1
							changed = true
							eaten += 1
							if eaten >= rules.Cap then
								break
							end
						end
					end
				end
			end
		end
	end
	return changed, tended, raid, biggest
end
GardenField.Settle = settle

-- TD: one online pass over `player`'s field (settled first): a crop, or a tree's fruit, that has been ripe in a Tending pet's reach
-- for TendOnlineDelaySeconds is the pet's to try (petHarvest / petPick). "Ripe since" is this server's memory, never stored: a
-- square that stops being ripe or in reach starts over. Returns whether anything the clients show changed, the news for the
-- owner (addNews; nil when none) and what the pets took ({ { uid, square, crop, count, size } }, a tree's square = its anchor).
local function tendOnline(player: Player, profile, field, open): (boolean, any, { any })
	local changed = settle(player, profile, field, open, false)
	local strength = tendingStrength(profile, open)
	local taken = {}
	if next(strength) == nil then
		ripeSince[player] = nil
		return changed, nil, taken
	end
	local news = nil
	local garden = profile.Garden
	local barn = CropConfig.BarnFor(CropConfig.UpgradeLevel(field.Upgrades, "Barn"))
	local now = os.clock()
	local before, waiting = ripeSince[player] or {}, {}
	for _, key in squareKeys(field) do
		local entry = field.Squares[key]
		local crop = CropConfig.ById[entry.Crop]
		local n = tonumber(key) :: number
		local pet = if crop.tree then blockBest(strength, n, tenderChance) else strength[n]
		if pet and isRipe(crop, entry) then
			local id = string.format("%s:%d:%d", key, entry.N, entry.Picks or 0)
			local since = before[id] or now
			waiting[id] = since
			if now - since >= CropConfig.TendOnlineDelaySeconds then
				local stored, size, grown
				if crop.tree then
					stored, size, grown = petPick(player, garden, field, crop, entry, pet.chance, barn)
				else
					stored, size, grown = petHarvest(player, garden, field, key, crop, entry, pet.chance, barn, 0)
				end
				if stored > 0 then
					changed = true
					table.insert(taken, { uid = pet.uid, square = n, crop = crop.id, count = stored, size = size })
				end
				news = addNews(news, grown)
			end
		end
	end
	ripeSince[player] = waiting
	return changed, news, taken
end

-- E5b: an absence at least this long gets the "While you were away" panel (D4); a shorter one keeps the toasts.
local LEDGER_SECONDS = 30 * 60

-- Settles `player`'s field; the session's first settle counts the time since SettledAt as an absence. What the absence did goes into
-- the session's notice: tended (E1b), crows (E4b) and, after LEDGER_SECONDS or more, the ledger (E5b): away (seconds), ripe (squares
-- with a ripe crop), eggs (incubator eggs ready), requests (request slots filled since the last settle), biggest ({ crop, factor } of
-- the pets' harvests). Ribbons are added when the State is built (noticeOf).
local function settleFor(player: Player, profile, field, open)
	local absence = not settledOnline[player]
	local start = field.SettledAt
	local _, tended, raid, biggest = settle(player, profile, field, open, absence)
	settledOnline[player] = true
	if tended or raid then
		notices[player] = notices[player] or {}
		notices[player].tended = tended or notices[player].tended
		notices[player].crows = raid or notices[player].crows
	end
	local now = os.time()
	if not (absence and finite(start) and now - start >= LEDGER_SECONDS) then
		return
	end
	local garden = profile.Garden
	local ripe = 0
	for _, square in field.Squares do
		local crop = CropConfig.ById[square.Crop]
		if crop and isRipe(crop, square) then
			ripe += 1
		end
	end
	local eggs = 0
	if type(garden.Incubators) == "table" then
		for _, entry in garden.Incubators do
			if type(entry) == "table" and finite(entry.ReadyAt) and entry.ReadyAt <= now then
				eggs += 1
			end
		end
	end
	local requests = 0
	if type(garden.Requests) == "table" then
		for _, slot in garden.Requests.Slots do
			if slot.At >= start then
				requests += 1
			end
		end
	end
	notices[player] = notices[player] or {}
	local notice = notices[player]
	notice.away = now - start
	notice.ripe = ripe
	notice.eggs = eggs
	notice.requests = requests
	notice.biggest = biggest
end

-- The session's notice for the State; a ledger gets the ribbons the join's Harvest Hall check found (ribbonsReady = false while it
-- runs: the client waits for it).
local function noticeOf(player: Player)
	local notice = notices[player]
	if notice and notice.away then
		notice.ribbons = HarvestHall.JoinRibbons(player)
		notice.ribbonsReady = notice.ribbons ~= nil
	end
	return notice
end

-- Today's market cart for the panel: { nextAt = server time of the next offers, offers = { { slot, crop, count, left, price, base,
-- discount?, taste? } } }.
local function cartState(garden)
	local cart, today = cartToday(garden)
	local offers = {}
	for _, offer in CropConfig.CartOffers(today, garden.Unlocked) do
		table.insert(offers, {
			slot = offer.slot,
			crop = offer.crop.id,
			count = offer.count,
			left = math.max(0, offer.count - (cart.Bought[cartKey(offer)] or 0)),
			price = offer.price,
			base = offer.crop.seed,
			discount = offer.discount,
			taste = offer.taste,
		})
	end
	return { nextAt = (today + 1) * CropConfig.DaySeconds, offers = offers }
end

-- Growth seconds per second of `crop` while the owner is online (Cloches, Growth, the crop's Speed point).
local function onlineSpeed(garden, field, crop): number
	local _, speed = CropConfig.GrowthRates(field.Upgrades, garden.Tools, pointsOf(garden, crop))
	return speed
end

-- Grown was earned through SettledAt, even if a visitor requests this plot much later.
-- The first whole server second that accepts Harvest is the visual ripe boundary.
local function growthWindow(field, square, duration: number, speed: number): (number, number)
	if square.Grown >= duration then
		return 0, 0
	end
	local startAt = field.SettledAt - square.Grown / speed
	return startAt, field.SettledAt + math.ceil((duration - square.Grown - RIPEN_EPSILON) / speed)
end

-- The crop-like growth window of square `square` of `crop` (startAt, readyAt; both 0 when ripe). TR: a tree's window runs to its next
-- fruit (from planting to its first fruit while young, then one fruit time) and is ripe while fruit hangs on it, so the clients' crop
-- logic (rings, ripe badges, the Basket) reads a tree as a crop that is ripe when it has fruit.
local function windowOf(field, square, crop, speed: number): (number, number)
	if not crop.tree then
		return growthWindow(field, square, crop.growSeconds, speed)
	end
	local need = CropConfig.TreeNeed(crop, square)
	if square.Fruit > 0 or not need then
		return 0, 0
	end
	local total = if square.Grown < crop.tree.First then crop.tree.First + crop.growSeconds else crop.growSeconds
	return field.SettledAt - (total - need) / speed, field.SettledAt + math.ceil((need - RIPEN_EPSILON) / speed)
end

-- EV3b: the state's mastery part: { crops = { [crop] = plants grown }, points = { [crop] = { [line] = 1 } } (EV3c), unlocked =
-- { [crop] = true }, quest = { crop, got }? } (Garden.Rested stays server-only: rested mastery is silent).
local function masteryState(garden)
	local crops, points = {}, {}
	for id, entry in garden.Crops do
		crops[id] = entry.N
		points[id] = if entry.Pts then table.clone(entry.Pts) else nil
	end
	return {
		crops = crops,
		points = points,
		unlocked = table.clone(garden.Unlocked),
		quest = if garden.Quest then { crop = garden.Quest.Crop, got = table.clone(garden.Quest.Got) } else nil,
	}
end

-- What GardenRemotes.State.field holds for the owner's panel, or nil without a field.
GardenService.AddStateField("field", function(profile)
	local owner = nil
	for _, player in Players:GetPlayers() do
		if PlayerProfile.Get(player) == profile then
			owner = player
		end
	end
	local field, open
	if owner then
		field, open = fieldOf(owner, profile)
	end
	if not field then
		return nil
	end
	local list = {} -- the open squares in order
	for n in open do
		table.insert(list, n)
	end
	table.sort(list)
	local now = os.time()
	local squares = {}
	for key, square in field.Squares do
		local crop = CropConfig.ById[square.Crop]
		-- server time when the crop is ripe if the owner stays online (the panel's countdown); a tree (TR): its next fruit
		local speed = onlineSpeed(profile.Garden, field, crop)
		local startAt, finish = windowOf(field, square, crop, speed)
		local readyAt = if finish == 0 then now else finish
		local grown = if finish == 0 then crop.growSeconds
			else crop.growSeconds * math.clamp((now - startAt) / (finish - startAt), 0, 1)
		-- TR3: a grown tree below its cap ripens its next fruit at nextAt (server time if the owner stays online); its window is
		-- closed while fruit hangs, so the square card reads this one
		local need = if crop.tree and square.Grown >= crop.tree.First then CropConfig.TreeNeed(crop, square) else nil
		squares[key] = { crop = square.Crop, grown = math.floor(grown), readyAt = readyAt,
			size = harvestSize(owner, profile.Garden, crop, square.N),
			fruit = if crop.tree then square.Fruit else nil, -- TR: fruit hanging, of tree.Cap
			young = if crop.tree and square.Grown < crop.tree.First then true else nil, -- TR: before its first growth
			nextAt = if need then field.SettledAt + math.ceil((need - RIPEN_EPSILON) / speed) else nil }
	end
	local garden = profile.Garden
	local pets = {} -- [square] = the pet working there
	for uid, entry in garden.FieldPets do
		local pet = profile.Pets[uid]
		local apt = pet.Apt[entry.Job]
		local cap = PetConfig.AptitudeCap(pet.Kind)
		local need = if apt.L < cap then PetConfig.AptitudeXpToNext(apt.L) else nil
		local guard = pet.Apt.PestControl -- E4-thin: the guard job, also for a pet whose primary job is Tending
		pets[tostring(entry.Square)] = {
			uid = uid,
			kind = pet.Kind,
			level = PetConfig.PetLevel(pet),
			job = entry.Job,
			apt = apt.L,
			xp = math.floor(apt.XP),
			next = need,
			reach = PetConfig.ReachShape(apt.L),
			guard = if guard
				then {
					level = guard.L,
					xp = math.floor(guard.XP),
					next = if guard.L < cap then PetConfig.AptitudeXpToNext(guard.L) else nil,
					reach = PetConfig.ReachShape(guard.L),
					chance = PetConfig.GuardChance(guard.L, pet.Spec, "Crows"),
					spec = pet.Spec,
				}
				else nil,
		}
	end
	local crowsFrom, crowsTo = CropConfig.NextCrows(now, 24 * 3600)
	return {
		open = list,
		squares = squares,
		seeds = garden.Seeds,
		items = garden.Items,
		sizes = garden.ItemSize,
		best = garden.BestSize,
		earned = garden.Earned, -- Coins per crop (crop page stats)
		ribbons = if type(garden.Ribbons) == "table" then table.clone(garden.Ribbons) else {}, -- weeks won per crop (Harvest Hall)
		mastery = masteryState(garden),
		pets = pets,
		slots = garden.FieldPetSlots,
		slotPrice = CropConfig.PetSlotPrices[garden.FieldPetSlots + 1],
		upgrades = table.clone(field.Upgrades),
		barn = CropConfig.BarnFor(CropConfig.UpgradeLevel(field.Upgrades, "Barn")),
		tools = table.clone(garden.Tools),
		cart = cartState(garden),
		stall = stallState(profile),
		requests = GardenRequests.State(owner, garden), -- E5a
		notice = noticeOf(owner),
		crows = {
			from = crowsFrom,
			to = crowsTo,
			active = CropConfig.IsUnlocked(garden.Unlocked, CropConfig.Crows.FromCrop),
		},
	}
end)

-- The field part of `player`'s plot message ({ crops = 2 characters per square 1..MaxSquares: crop letter + stage 1-3, ".0" for
-- an empty open square, "#0" for a locked one; pets = { "Kind:Level:uid:square:tending:guard" } }; the shape is CropConfig.RowWidths),
-- tending / guard = the pet's Tending / Pest-control level (0 without it, E4b), each job's reach PetConfig.ReachShape(level)), or nil
-- without a field.
function GardenField.PlotField(player: Player)
	local profile = PlayerProfile.Get(player)
	local field, open
	if profile then
		field, open = fieldOf(player, profile)
	end
	if not field then
		return nil
	end
	local cells = table.create(CropConfig.MaxSquares)
	local plants
	for n = 1, CropConfig.MaxSquares do
		local key = tostring(n)
		local square = field.Squares[key]
		local crop = square and CropConfig.ById[square.Crop]
		cells[n] = if not open[n] then "#0"
			elseif crop then crop.letter .. CropConfig.Stage(crop, square.Grown, square.Fruit)
			else ".0"
		if open[n] and crop then
			local startAt, readyAt = windowOf(field, square, crop, onlineSpeed(profile.Garden, field, crop))
			plants = plants or {}
			plants[key] = { n = square.N, startAt = startAt, readyAt = readyAt,
				size = harvestSize(player, profile.Garden, crop, square.N),
				fruit = if crop.tree then square.Fruit else nil, -- TR: fruit hanging (tree.Cap at most)
				young = if crop.tree and square.Grown < crop.tree.First then true else nil }
		end
	end
	local pets = {} -- "Kind:Level:uid:square:tending:guard" per field pet, by square
	for uid, entry in profile.Garden.FieldPets do
		local pet = profile.Pets[uid]
		local tending = PetConfig.AptitudeLevel(pet, "Tending")
		local guard = PetConfig.AptitudeLevel(pet, "PestControl")
		table.insert(pets, string.format("%s:%d:%s:%d:%d:%d", pet.Kind, PetConfig.PetLevel(pet), uid, entry.Square, tending, guard))
	end
	table.sort(pets, function(a, b)
		return tonumber(string.match(a, ":(%d+):%d+$")) < tonumber(string.match(b, ":(%d+):%d+$"))
	end)
	return { crops = table.concat(cells), pets = pets, plants = plants }
end

-- The caller's profile, field and open set if they may use the field now (loaded, at their plot unless `anywhere`);
-- otherwise rejects. The field is settled (online) first, so every action sees the growth up to now.
local function usableField(player: Player, action: string, anywhere: boolean?)
	local profile
	if anywhere then
		profile = PlayerProfile.Get(player)
		if not profile then
			reject(player, action, "loading")
		end
	else
		profile = GardenService.Usable(player, action)
	end
	local field, open
	if profile then
		field, open = fieldOf(player, profile)
	end
	if not field then
		return nil, nil, nil
	end
	settleFor(player, profile, field, open)
	return profile, field, open
end

-- True when the character stands within SeedStallDistance of Workspace.Garden.SeedStall (U4: BuySeeds / BuyCart).
local function nearStall(player: Player): boolean
	return GardenService.NearModel(player, GardenConfig.SeedStallName, GardenConfig.SeedStallDistance)
end

local done = GardenService.Done

-- Removes `amount` held crops of `cropId` from the barn (the caller checked they are there); returns the summed size factor
-- that leaves with them (their average size: a sale, a pet's meal and a talent bundle all take the average).
local function removeItems(garden, cropId: string, amount: number): number
	local held = garden.Items[cropId]
	local part = (garden.ItemSize[cropId] or held) * amount / held
	garden.Items[cropId] = held - amount
	garden.ItemSize[cropId] = (garden.ItemSize[cropId] or held) - part
	if garden.Items[cropId] == 0 then
		garden.Items[cropId] = nil
		garden.ItemSize[cropId] = nil
	end
	return part
end

plantEvent.OnServerEvent:Connect(function(player, square, cropId)
	local crop = type(cropId) == "string" and CropConfig.ById[cropId]
	if not (GardenService.WholeNumber(square) and crop) or not GardenService.Allow(player) then
		return
	end
	local profile, field, open = usableField(player, "Plant")
	if not field then
		return
	end
	local garden = profile.Garden
	if not open[square] then
		return reject(player, "Plant", "square")
	end
	local cover = coverOf(field)
	if field.Squares[tostring(square)] or cover[square] then
		return reject(player, "Plant", "occupied")
	end
	if crop.tree then -- TR4: `square` is the anchor of the tree's 2 x 2 block; every square of it open and empty
		local block = CropConfig.TreeBlock(square)
		for _, n in block or {} do
			if not open[n] or field.Squares[tostring(n)] or cover[n] then
				block = nil
			end
		end
		if not block then
			return reject(player, "Plant", "treeRoom")
		end
	end
	if (garden.Seeds[crop.id] or 0) < 1 then -- no lock: seeds held (the market cart's taste) can always be planted
		return reject(player, "Plant", "seeds")
	end

	garden.Seeds[crop.id] -= 1
	if garden.Seeds[crop.id] == 0 then
		garden.Seeds[crop.id] = nil
	end
	field.Plantings += 1
	field.Squares[tostring(square)] = if crop.tree
		then { Crop = crop.id, Grown = 0, N = field.Plantings, Fruit = 0, Next = 0, Picks = 0 } -- TR: a sapling
		else { Crop = crop.id, Grown = 0, N = field.Plantings }
	if not crop.rare and not crop.tree then
		garden.LastCrop = crop.id -- E2b: the seed pouch drops this crop
	end
	done(player, "Plant", { square = square, crop = crop.id })
end)

harvestEvent.OnServerEvent:Connect(function(player, square)
	if not GardenService.WholeNumber(square) or not GardenService.Allow(player) then
		return
	end
	local profile, field = usableField(player, "Harvest")
	if not field then
		return
	end
	square = coverOf(field)[square] or square -- TR4: any square of a tree picks the tree
	local entry = field.Squares[tostring(square)]
	if not entry then
		return reject(player, "Harvest", "empty")
	end
	local crop = CropConfig.ById[entry.Crop]
	if not isRipe(crop, entry) then
		return reject(player, "Harvest", "notripe")
	end

	local garden = profile.Garden
	if crop.tree then -- TR: picks every fruit (the tree stays; below the cap its part-grown fruit carries on)
		local picked = entry.Fruit
		local size, record, grown = pickFruit(player, garden, field, crop, entry, picked)
		grown = grown or {}
		return done(player, "Harvest", {
			square = square,
			crop = crop.id,
			count = picked,
			mastery = grown.mastery,
			levelUp = grown.levelUp,
			unlocked = grown.unlocked,
			size = size,
			best = record or nil,
		})
	end
	field.Squares[tostring(square)] = nil
	local extra = shearsExtra(player, garden, entry.N)
	local size, record = store(player, garden, crop, entry.N, extra)
	local grown = addPlant(player, garden, crop) or {}
	done(player, "Harvest", {
		square = square,
		crop = crop.id,
		mastery = grown.mastery,
		levelUp = grown.levelUp,
		unlocked = grown.unlocked,
		size = size,
		best = record or nil,
		extra = extra or nil,
	})
end)

-- Digs up a crop that is still growing: the square is empty again, the seed is lost (no refund, no harvest, no mastery).
-- A ripe crop is refused (`ripe`): harvesting it is always better. A tree (TR) goes in any state, with its sapling and fruit.
uprootEvent.OnServerEvent:Connect(function(player, square)
	if not GardenService.WholeNumber(square) or not GardenService.Allow(player) then
		return
	end
	local _, field = usableField(player, "Uproot")
	if not field then
		return
	end
	square = coverOf(field)[square] or square -- TR4: any square of a tree digs up the tree
	local entry = field.Squares[tostring(square)]
	if not entry then
		return reject(player, "Uproot", "empty")
	end
	local crop = CropConfig.ById[entry.Crop]
	if crop and not crop.tree and entry.Grown >= crop.growSeconds then
		return reject(player, "Uproot", "ripe")
	end
	field.Squares[tostring(square)] = nil
	done(player, "Uproot", { square = square, crop = entry.Crop })
end)

buySeedsEvent.OnServerEvent:Connect(function(player, cropId, amount)
	local crop = type(cropId) == "string" and CropConfig.ById[cropId]
	if not (crop and GardenService.WholeNumber(amount) and amount >= 1) or not GardenService.Allow(player) then
		return
	end
	if not nearStall(player) then
		return reject(player, "BuySeeds", "far") -- U4: seeds are sold at the plaza's seed stall, not at the plot
	end
	local profile, field = usableField(player, "BuySeeds", true)
	if not field then
		return
	end
	local garden = profile.Garden
	if crop.rare then
		return reject(player, "BuySeeds", "obby") -- rare seeds come only from the obby (E2)
	end
	if not CropConfig.IsUnlocked(garden.Unlocked, crop.id) then
		return reject(player, "BuySeeds", "locked") -- EV3b: the crop opens by growing the previous one or by its quest
	end
	local stall, block = stallNow(garden)
	local rotating = not stallAlways(profile)[crop.id] -- ST: a rotating crop is sold only in its blocks, StallCount per block
	if rotating and not CropConfig.StallStock(block, crop) then
		return reject(player, "BuySeeds", "stock")
	end
	if rotating and amount > CropConfig.StallCount(crop) - (stall.Bought[crop.id] or 0) then
		return reject(player, "BuySeeds", "soldOut")
	end
	if CropConfig.SeedTotal(garden.Seeds) + amount > CropConfig.BarnFor(CropConfig.UpgradeLevel(field.Upgrades, "Barn")) then
		return reject(player, "BuySeeds", "barn")
	end
	local price = crop.seed * amount -- TR5: a sapling too (no cap; the stall's TreeCount per block limits it)
	if not PlayerProfile.TrySpend(player, price, "seeds") then
		return reject(player, "BuySeeds", "coins")
	end
	if rotating then
		stall.Bought[crop.id] = (stall.Bought[crop.id] or 0) + amount
	end
	garden.Seeds[crop.id] = (garden.Seeds[crop.id] or 0) + amount
	done(player, "BuySeeds", { crop = crop.id, count = amount, price = price })
end)

sellEvent.OnServerEvent:Connect(function(player, cropId, amount)
	local crop = type(cropId) == "string" and CropConfig.ById[cropId]
	if not (crop and GardenService.WholeNumber(amount) and amount >= 1) or not GardenService.Allow(player) then
		return
	end
	local profile, field = usableField(player, "Sell", true) -- from anywhere (playtest 2026-11-08): the Barn button and the stall's Sell tab
	if not field then
		return
	end
	local garden = profile.Garden
	if (garden.Items[crop.id] or 0) < amount then
		return reject(player, "Sell", "items")
	end

	local part = removeItems(garden, crop.id, amount) -- the average size of what is stored
	local paid = CoinRewards.Grant(player, CropConfig.SaleValue(crop, part, pointsOf(garden, crop)), "crop") or 0 -- the pet bonus at sale time
	GardenRequests.Earned(garden, paid, crop.id) -- E5a: a day's income sizes new requests; the crop page's Coins earned
	done(player, "Sell", { crop = crop.id, count = amount, paid = paid })
end)

-- E1a3: feeds `amount` held crops to one owned pet (equipped, resting or on the field), clamped to the care XP it can still use
-- (PetConfig.GainCareXp "food": Cuteness first, else the lowest working trait, each up to its food limit). FD: a crop gives
-- GardenConfig.CropFeedXp (shrinks with the Berry's price for that pet); worth < 1 XP is refused, no crop taken.
feedCropEvent.OnServerEvent:Connect(function(player, uid, cropId, amount)
	local crop = type(cropId) == "string" and CropConfig.ById[cropId]
	if not (type(uid) == "string" and crop and GardenService.WholeNumber(amount) and amount >= 1) or not GardenService.Allow(player) then
		return
	end
	local profile, field = usableField(player, "FeedCrop", true)
	if not field then
		return
	end
	local pet = profile.Pets[uid]
	if not pet then
		return
	end
	local garden = profile.Garden
	local held = garden.Items[crop.id] or 0
	if held < amount then
		return reject(player, "FeedCrop", "items")
	end
	local toMax = GardenConfig.XpToMax(pet)
	if toMax <= 0 then
		return reject(player, "FeedCrop", "maxed")
	end
	local each = GardenConfig.CropFeedXp(crop, pet)
	if each < 1 then
		return reject(player, "FeedCrop", "small")
	end

	local used = math.min(amount, math.ceil(toMax / each)) -- the last crop may go past what the pet can use (that XP is lost)
	removeItems(garden, crop.id, used) -- the average size leaves, as in a sale
	local trained, wasted = PetConfig.GainCareXp(pet, each * used, "food")
	done(player, "FeedCrop", {
		uid = uid,
		crop = crop.id,
		used = used,
		xp = each * used - wasted,
		level = PetConfig.PetLevel(pet),
		trained = trained, -- { { id, levels, level } } in order (P4)
	})
end)

buySquareEvent.OnServerEvent:Connect(function(player, square, expected)
	if not (GardenService.WholeNumber(square) and GardenService.WholeNumber(expected)) or not GardenService.Allow(player) then
		return
	end
	local profile, field, open = usableField(player, "BuySquare")
	if not field then
		return
	end
	if not CropConfig.Cell(square) then
		return reject(player, "BuySquare", "square")
	end
	if open[square] then
		return reject(player, "BuySquare", "open")
	end
	local opened = openCount(open)
	local expansion = CropConfig.NextExpansion(opened)
	if not expansion then
		return reject(player, "BuySquare", "maxed")
	end
	if expected ~= opened then
		return reject(player, "BuySquare", "stale") -- out-of-date prompt, double click or forged request
	end
	if not PlayerProfile.TrySpend(player, expansion.price, "fieldSquare") then
		return reject(player, "BuySquare", "coins")
	end
	field.Open[tostring(square)] = true
	done(player, "BuySquare", { square = square, open = opened + 1, price = expansion.price })
end)

buyUpgradeEvent.OnServerEvent:Connect(function(player, id, expected)
	local upgrade = type(id) == "string" and CropConfig.UpgradeById[id]
	if not (upgrade and GardenService.WholeNumber(expected)) or not GardenService.Allow(player) then
		return
	end
	local profile, field = usableField(player, "BuyUpgrade", true)
	if not field then
		return
	end
	local level = CropConfig.UpgradeLevel(field.Upgrades, upgrade.id)
	local price = upgrade.prices[level + 1]
	if not price then
		return reject(player, "BuyUpgrade", "maxed")
	end
	if expected ~= level then
		return reject(player, "BuyUpgrade", "stale") -- out-of-date panel, double click or forged request
	end
	if not PlayerProfile.TrySpend(player, price, "fieldUpgrade") then -- the field was settled at the old rate just now (usableField)
		return reject(player, "BuyUpgrade", "coins")
	end
	field.Upgrades[upgrade.id] = level + 1
	done(player, "BuyUpgrade", { id = upgrade.id, level = level + 1, price = price })
end)

buyCartEvent.OnServerEvent:Connect(function(player, slot, cropId, amount)
	if
		not (GardenService.WholeNumber(slot) and type(cropId) == "string" and GardenService.WholeNumber(amount) and amount >= 1)
		or not GardenService.Allow(player)
	then
		return
	end
	if not nearStall(player) then
		return reject(player, "BuyCart", "far")
	end
	local profile, field = usableField(player, "BuyCart", true)
	if not field then
		return
	end
	local garden = profile.Garden
	local cart, today = cartToday(garden)
	local offer = CropConfig.CartOffers(today, garden.Unlocked)[slot]
	if not offer or offer.crop.id ~= cropId then
		return reject(player, "BuyCart", "stale") -- a new day, a crop unlocked or an old panel
	end
	local key = cartKey(offer)
	local left = offer.count - (cart.Bought[key] or 0)
	if left < 1 then
		return reject(player, "BuyCart", "soldout")
	end
	if amount > left then
		return reject(player, "BuyCart", "stale")
	end
	if CropConfig.SeedTotal(garden.Seeds) + amount > CropConfig.BarnFor(CropConfig.UpgradeLevel(field.Upgrades, "Barn")) then
		return reject(player, "BuyCart", "barn")
	end
	local price = offer.price * amount
	if not PlayerProfile.TrySpend(player, price, "cart") then
		return reject(player, "BuyCart", "coins")
	end
	garden.Seeds[offer.crop.id] = (garden.Seeds[offer.crop.id] or 0) + amount
	cart.Bought[key] = (cart.Bought[key] or 0) + amount
	done(player, "BuyCart", { crop = offer.crop.id, count = amount, price = price, taste = offer.taste })
end)

buyToolEvent.OnServerEvent:Connect(function(player, id, expected)
	local tool = type(id) == "string" and CropConfig.ToolById[id]
	if not (tool and GardenService.WholeNumber(expected)) or not GardenService.Allow(player) then
		return
	end
	local profile, field = usableField(player, "BuyTool", true)
	if not field then
		return
	end
	local garden = profile.Garden
	local level = CropConfig.ToolLevel(garden.Tools, tool.id)
	local price = tool.prices[level + 1]
	if not price then
		return reject(player, "BuyTool", "maxed")
	end
	if expected ~= level then
		return reject(player, "BuyTool", "stale") -- out-of-date panel, double click or forged request
	end
	if not PlayerProfile.TrySpend(player, price, "fieldTool") then -- the field was settled at the old rate just now (usableField)
		return reject(player, "BuyTool", "coins")
	end
	garden.Tools[tool.id] = level + 1
	done(player, "BuyTool", { id = tool.id, level = level + 1, price = price })
end)

-- EV3b: hands in `amount` held crops of `cropId` toward the open quest (from anywhere: the seed stall row, later the Goals panel). Takes
-- at most what the quest still needs of that crop; the last piece opens the quest's crop and gives QuestSeeds seeds of it (past the barn
-- limit, like rare seeds: an earned seed is never lost). Rejects `none` (no open quest), `crop` (not wanted or already given), `crops`
-- (fewer in the barn than asked); nothing is taken then.
questEvent.OnServerEvent:Connect(function(player, cropId, amount)
	local given = type(cropId) == "string" and CropConfig.ById[cropId]
	if not (given and GardenService.WholeNumber(amount) and amount >= 1) or not GardenService.Allow(player) then
		return
	end
	local profile, field = usableField(player, "Quest", true)
	if not field then
		return
	end
	local garden = profile.Garden
	local quest = garden.Quest
	local target = quest and CropConfig.ById[quest.Crop]
	if not (target and target.quest) then
		return reject(player, "Quest", "none")
	end
	local need = (target.quest[given.id] or 0) - (quest.Got[given.id] or 0)
	if need <= 0 then
		return reject(player, "Quest", "crop")
	end
	local take = math.min(amount, need)
	if (garden.Items[given.id] or 0) < take then
		return reject(player, "Quest", "crops")
	end
	removeItems(garden, given.id, take)
	quest.Got[given.id] = (quest.Got[given.id] or 0) + take
	local detail = { target = target.id, crop = given.id, count = take, got = table.clone(quest.Got) }
	local complete = true
	for id, n in target.quest do
		if (quest.Got[id] or 0) < n then
			complete = false
		end
	end
	if complete then
		local seeds = CropConfig.Mastery.QuestSeeds
		garden.Unlocked[target.id] = true
		garden.Seeds[target.id] = (garden.Seeds[target.id] or 0) + seeds
		Telemetry.CropUnlocked(player, target.id, target.order, "quest")
		detail.unlocked = target.id
		detail.seeds = seeds
		openByCount(player, garden) -- moves the quest on (and opens a count crop already due)
	end
	done(player, "Quest", detail)
end)

-- EV3c: spends one of `cropId`'s free points (mastery level - points spent) on `line` (Value, Size, Speed). From anywhere; the field is
-- settled first, so Speed counts from now. Rejects `crop` (a rare crop: no mastery), `maxed` (that line has Points.PerLine), `points` (no
-- free point).
cropPointEvent.OnServerEvent:Connect(function(player, cropId, line)
	local crop = type(cropId) == "string" and CropConfig.ById[cropId]
	if not (crop and type(line) == "string" and table.find(CropConfig.PointLines, line)) or not GardenService.Allow(player) then
		return
	end
	local profile, field = usableField(player, "CropPoint", true)
	if not field then
		return
	end
	if crop.rare then
		return reject(player, "CropPoint", "crop")
	end
	local garden = profile.Garden
	local entry = garden.Crops[crop.id]
	local pts = entry and entry.Pts
	local had = CropConfig.PointsIn(pts, line)
	if had >= CropConfig.Mastery.Points.PerLine then
		return reject(player, "CropPoint", "maxed")
	end
	if not entry or CropConfig.FreePoints(crop, entry.N, pts) < 1 then
		return reject(player, "CropPoint", "points")
	end
	entry.Pts = pts or {}
	entry.Pts[line] = had + 1
	Telemetry.CropPoint(player, crop.id, line, had + 1)
	done(player, "CropPoint", { crop = crop.id, line = line, points = had + 1 })
end)

local function placedCount(garden): number
	local n = 0
	for _ in garden.FieldPets do
		n += 1
	end
	return n
end

placePetEvent.OnServerEvent:Connect(function(player, square, uid)
	if not (GardenService.WholeNumber(square) and type(uid) == "string") or not GardenService.Allow(player) then
		return
	end
	local profile, field, open = usableField(player, "PlacePet")
	if not field then
		return
	end
	local garden = profile.Garden
	local pet = profile.Pets[uid]
	if not pet then
		return
	end
	if not open[square] then
		return reject(player, "PlacePet", "square")
	end
	local tending = PetConfig.AptitudeLevel(pet, "Tending") > 0
	if not tending and PetConfig.AptitudeLevel(pet, "PestControl") < 1 then -- a field job: Tending or Pest control (E4-thin)
		return reject(player, "PlacePet", "aptitude")
	end
	for other, entry in garden.FieldPets do
		if entry.Square == square and other ~= uid then
			return reject(player, "PlacePet", "occupied")
		end
	end
	if not garden.FieldPets[uid] and placedCount(garden) >= garden.FieldPetSlots then
		return reject(player, "PlacePet", "slots")
	end

	local moved = garden.FieldPets[uid] ~= nil
	-- Validate first, then transfer without yielding or publishing an intermediate assignment.
	local equippedIndex = table.find(profile.EquippedPets, uid)
	if equippedIndex then
		table.remove(profile.EquippedPets, equippedIndex)
	end
	garden.FieldPets[uid] = { Square = square, Job = if tending then "Tending" else "PestControl" }
	done(player, "PlacePet", { square = square, uid = uid, moved = moved })
end)

liftPetEvent.OnServerEvent:Connect(function(player, uid)
	if type(uid) ~= "string" or not GardenService.Allow(player) then
		return
	end
	local profile, field = usableField(player, "LiftPet", true) -- from anywhere: the pet page's "Remove from field"
	if not field then
		return
	end
	local entry = profile.Garden.FieldPets[uid]
	if not entry then
		return
	end

	profile.Garden.FieldPets[uid] = nil
	done(player, "LiftPet", { square = entry.Square, uid = uid })
end)

buyPetSlotEvent.OnServerEvent:Connect(function(player, expected)
	if not GardenService.WholeNumber(expected) or not GardenService.Allow(player) then
		return
	end
	local profile, field = usableField(player, "BuyPetSlot", true)
	if not field then
		return
	end
	local garden = profile.Garden
	local price = CropConfig.PetSlotPrices[garden.FieldPetSlots + 1]
	if not price then
		return reject(player, "BuyPetSlot", "maxed")
	end
	if expected ~= garden.FieldPetSlots + 1 then
		return reject(player, "BuyPetSlot", "stale") -- out-of-date panel, double click or forged request
	end
	if not PlayerProfile.TrySpend(player, price, "fieldPetSlot") then
		return reject(player, "BuyPetSlot", "coins")
	end
	garden.FieldPetSlots = expected
	done(player, "BuyPetSlot", expected)
end)

-- The P2 pens -> field pet slots, once (E1b; ECONOMY → "Field-pet re-run" proposal 4; FA keeps it as the migration of a profile
-- from before the field). Pen production since the last payout is not paid (FA). Clears the legacy pen fields on every call.
-- Returns { pens, slots, refund, returned } or nil when already converted or the profile never had pens.
local function convert(player: Player, profile)
	local garden = profile.Garden
	local result = nil
	if not garden.Converted then
		local pens = math.clamp(count(garden.PenCount), 1, #CropConfig.LegacyPenPrices)
		local slots = CropConfig.PetSlotsFromPens[pens]
		local paid, value = 0, 0
		for n = 1, pens do
			paid += CropConfig.LegacyPenPrices[n]
		end
		for n = 1, slots do
			value += CropConfig.PetSlotPrices[n]
		end
		local refund = math.max(0, paid - value)
		local returned = 0
		if type(garden.Pens) == "table" then
			for _ in garden.Pens do
				returned += 1
			end
		end
		garden.FieldPetSlots = math.max(slots, count(garden.FieldPetSlots))
		garden.Converted = true
		if refund > 0 then
			PlayerProfile.AddCoins(player, refund) -- money back for pens, not a reward: no pet multiplier
		end
		-- a profile that never had pens (a new player) converts silently: the notice would greet them with "Pens are gone" (FM1)
		if garden.PenCount ~= nil or type(garden.Pens) == "table" then
			result = { pens = pens, slots = slots, refund = refund, returned = returned }
		end
	end
	garden.Pens, garden.PenCount, garden.Carry, garden.LastSeen = nil, nil, nil, nil -- the penned pets rest in the inventory
	return result
end

-- Join (and admin reset): a new field the first time, an old profile converted once, then the absence since SettledAt
-- counts as offline time (Tending pets work it).
GardenService.AddSetupHook(function(player)
	local profile = PlayerProfile.Get(player)
	local field, open
	if profile then
		field, open = fieldOf(player, profile)
	end
	if not field then
		return
	end
	local converted = convert(player, profile)
	ripeSince[player] = nil -- a reset profile counts planting numbers from the start
	settleFor(player, profile, field, open)
	if converted then
		notices[player] = notices[player] or {}
		notices[player].converted = converted
	end
	GardenService.PublishAll(player)
	if converted then
		task.spawn(PlayerProfile.Save, player)
	end
end)

-- Leave and shutdown: the time since the last settle was online.
PlayerProfile.OnLeaving(function(player, profile)
	if profile and settledOnline[player] then
		local field, open = fieldOf(player, profile)
		if field then
			settle(player, profile, field, open, false)
		end
	end
	settledOnline[player] = nil
	notices[player] = nil
	ripeSince[player] = nil
end)

-- TD: Tending pets at work while their owner is online.
task.spawn(function()
	while true do
		task.wait(CropConfig.TendPassSeconds)
		for _, player in Players:GetPlayers() do
			local profile = PlayerProfile.Get(player)
			local pets = profile and profile.Garden and profile.Garden.FieldPets
			if not (settledOnline[player] and pets and next(pets)) then
				ripeSince[player] = nil
				continue
			end
			local field, open = fieldOf(player, profile)
			if not field then
				continue
			end
			local changed, news, taken = tendOnline(player, profile, field, open)
			if #taken > 0 then
				petHarvestEvent:FireAllClients(player.UserId, taken) -- before the publish: the crop still stands
			end
			if changed then
				GardenService.PublishAll(player)
			end
			if news then
				GardenService.Succeed(player, "Tended", news) -- GardenRemotes.Result
			end
		end
	end
end)

-- Online growth: every SettleSeconds; a changed look stage is published (the plot message and the owner's panel).
task.spawn(function()
	while true do
		task.wait(CropConfig.SettleSeconds)
		for _, player in Players:GetPlayers() do
			local profile = PlayerProfile.Get(player)
			if profile and settledOnline[player] then
				local field, open = fieldOf(player, profile)
				if field and settle(player, profile, field, open, false) then
					GardenService.PublishAll(player)
				end
			end
		end
	end
end)

-- E2a: the rare seeds a finished run on `stage` earns. `medal` = the run's medal (0 = none), `previousMedal` = the best before it,
-- `firstOnStage` = the day's first medal finish on this stage. Adds the seeds to Garden.Seeds (past the stock's limit: an earned seed is
-- never lost) and publishes the garden. Returns, for the results popup, { seeds = { { crop, count, why = "gold" | "daily" | "meter" } },
-- meter = { crop, points, size } } or nil (no medal, a stage without a rare crop).
function GardenField.ObbyFinish(player: Player, stage, medal: number, previousMedal: number, firstOnStage: boolean)
	local rules = CropConfig.ObbySeeds
	local crop = CropConfig.RareOfWorld(stage.world)
	if medal < 1 or not crop then
		return nil
	end
	local profile = PlayerProfile.Get(player)
	local field = profile and fieldOf(player, profile)
	if not field then
		return nil
	end
	local garden = profile.Garden
	local scouts, scoutUids = {}, {}
	for _, uid in profile.EquippedPets do
		local pet = profile.Pets[uid]
		if pet and PetConfig.AptitudeLevel(pet, "Scouting") > 0 then
			table.insert(scouts, pet)
			table.insert(scoutUids, uid)
		end
	end
	local bonus = PetConfig.ScoutBonus(scouts)
	-- E2b seed pouch, before the rare seeds (they may go past the barn and would take its room)
	local pouch
	if firstOnStage then
		local pouchCrop = CropConfig.ById[garden.LastCrop or ""] or CropConfig.ById[rules.PouchDefault]
		local room = CropConfig.BarnFor(CropConfig.UpgradeLevel(field.Upgrades, "Barn")) - CropConfig.SeedTotal(garden.Seeds)
		local drop = rules.Pouch[medal] + (if bonus >= PetConfig.Scouting.PouchExtraAt - 1e-9 then 1 else 0)
		local count = math.clamp(room, 0, drop)
		pouch = { crop = pouchCrop.id, count = count, full = count < drop }
		if count > 0 then
			garden.Seeds[pouchCrop.id] = (garden.Seeds[pouchCrop.id] or 0) + count
		end
	end
	local seeds = {}
	local gold = StageConfig.MedalIndex.Gold
	if medal == gold and previousMedal < gold and stage.world >= rules.FirstGoldWorld then
		table.insert(seeds, { crop = crop.id, count = rules.FirstGold, why = "gold" })
	end
	local today = CropConfig.CartDay(os.time())
	if garden.RareDay ~= today then
		garden.RareDay = today
		table.insert(seeds, { crop = crop.id, count = rules.Daily, why = "daily" })
	end
	local worldKey = tostring(stage.world)
	local points = (garden.WorldMeters[worldKey] or 0) + rules.Points[medal] * (if firstOnStage then rules.FirstMult else 1) * (1 + bonus)
	local size = rules.MeterSize[stage.world]
	local full = math.floor(points / size)
	points -= full * size
	garden.WorldMeters[worldKey] = if points > 0 then points else nil
	if full > 0 then
		-- TR: every MeterEvery-th seed from this world's meters is its rare tree's sapling while the player has fewer than tree.Max
		local tree = CropConfig.RareTreeOf(stage.world)
		local plain, saplings = 0, 0
		for _ = 1, full do
			local n = (garden.MeterSeeds[worldKey] or 0) + 1
			garden.MeterSeeds[worldKey] = n
			if tree and n % tree.tree.MeterEvery == 0 and treesOwned(garden, field, tree.id) + saplings < tree.tree.Max then
				saplings += 1
			else
				plain += 1
			end
		end
		if plain > 0 then
			table.insert(seeds, { crop = crop.id, count = plain, why = "meter" })
		end
		if saplings > 0 then
			table.insert(seeds, { crop = tree.id, count = saplings, why = "meter" })
		end
	end
	for _, gain in seeds do
		garden.Seeds[gain.crop] = (garden.Seeds[gain.crop] or 0) + gain.count
	end
	GardenService.PublishAll(player)
	local scoutLevels = 0
	local scoutXp = {} -- [uid] = the Scouting XP as care XP (the pet page's units), for the stage results; none at the cap
	for index, pet in scouts do
		if PetConfig.AptitudeLevel(pet, "Scouting") < PetConfig.AptitudeCap(pet.Kind) then
			scoutXp[scoutUids[index]] = PetConfig.Scouting.XpPerFinish / PetConfig.CareSecondsPerXp
		end
		scoutLevels += PetConfig.GainAptitudeXp(pet, "Scouting", PetConfig.Scouting.XpPerFinish)
	end
	if #scouts > 0 then
		PetService.Publish(player) -- the pet detail page shows the Scouting XP
	end
	if #seeds > 0 or (pouch and pouch.count > 0) or scoutLevels > 0 then
		task.spawn(PlayerProfile.Save, player)
	end
	return {
		seeds = seeds,
		pouch = pouch,
		meter = { crop = crop.id, points = points, size = size },
		scout = if bonus > 0 then bonus else nil,
		scoutXp = scoutXp, -- server side only: StageResults folds it into petGains
	}
end

-- EV3b first clear (StageConfig `firstClear`): StageResults calls this on a stage's first finish. Adds `seeds` seeds of the newest unlocked
-- common crop up to `upTo` (a locked crop's seeds would skip its unlock), past the barn limit (an earned seed is never lost), and
-- publishes the garden. Returns { crop, count } for the results popup, or nil (a stage without `firstClear`, no profile).
function GardenField.FirstClearSeeds(player: Player, stage)
	local first = stage.firstClear
	local profile = PlayerProfile.Get(player)
	local field = first and profile and fieldOf(player, profile)
	local limit = first and CropConfig.ById[first.upTo]
	if not (field and limit) then
		return nil
	end
	local garden = profile.Garden
	local crop = CropConfig.Ladder[1]
	for _, candidate in CropConfig.Ladder do
		if candidate.order > limit.order then
			break
		end
		if CropConfig.IsUnlocked(garden.Unlocked, candidate.id) then
			crop = candidate
		end
	end
	garden.Seeds[crop.id] = (garden.Seeds[crop.id] or 0) + first.seeds
	GardenService.PublishAll(player)
	return { crop = crop.id, count = first.seeds }
end

-- EV2b talent bundles ({ [cropId] = count }, TalentConfig.crops) from the barn. TalentService calls HasCrops and, with no yield in
-- between, TakeCrops together with the Coins. The field is settled first (once the join settle ran: a Tending pet may have stored
-- crops since), so the check sees what the panel shows.
function GardenField.HasCrops(player: Player, bundle: { [string]: number }): boolean
	if next(bundle) == nil then
		return true
	end
	local profile = PlayerProfile.Get(player)
	local field, open
	if profile then
		field, open = fieldOf(player, profile)
	end
	if not field then
		return false
	end
	if settledOnline[player] then
		settle(player, profile, field, open, false)
	end
	for cropId, count in bundle do
		if (profile.Garden.Items[cropId] or 0) < count then
			return false
		end
	end
	return true
end

-- Takes a bundle HasCrops just accepted and publishes the garden (the barn count changed).
function GardenField.TakeCrops(player: Player, bundle: { [string]: number })
	if next(bundle) == nil then
		return
	end
	local garden = PlayerProfile.Get(player).Garden
	for cropId, count in bundle do
		removeItems(garden, cropId, count)
	end
	GardenService.PublishAll(player)
end

return GardenField
