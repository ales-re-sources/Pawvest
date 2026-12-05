-- GardenIncubators: every egg (PetConfig.EggOrder; an egg with `opensWith` only once that crop is open, EG) hatches in an incubator of the player's plot (docs/GDD.md §7.2, §7.6;
-- P2b1, P2b3). Server-only.
-- State lives in PlayerProfile.Garden: Incubators["1".."3"] = { Id, Egg, Kind, StartedAt, ReadyAt } and IncubatorCount (owned
-- incubators, unlocked in order). StartedAt / ReadyAt are the server's os.time() when the egg was started / is due. The
-- client only names an incubator (or the next one to buy), so no request carries a time or a price. Nothing runs while an
-- egg incubates: Hatch compares ReadyAt with os.time(), so the egg also hatches while the owner is offline. The pet is
-- rolled on purchase / free placement, stored once, and joins the inventory at Hatch through PetService.AddPet.
-- Legacy eggs receive a kind once without changing their deadlines. CancelEgg(index, id) discards without a refund;
-- the unique id prevents a repeated / delayed cancel from discarding a replacement egg.
-- Free eggs (launch egg, first Gold) wait in profile.FreeEggs and are started for free in the lowest empty incubator as
-- soon as one is empty: on join / admin reset (garden setup hook), when one is granted, after a hatch / cancel and after an
-- incubator is bought. They respect the inventory cap like bought eggs. A free egg placed while the player has never
-- hatched a pet (NextPetUid 1) and nothing incubates is ready at once (ReadyAt = now): a new player (or an admin after a
-- reset) does not wait for the first pet.
-- Remotes: StartEgg(incubator, eggId), Hatch(incubator), CancelEgg(incubator, id), BuyIncubator(expectedIncubator);
-- answers through GardenRemotes.Result; private State eggs carry id, egg, startedAt, readyAt (kind stays server-only until Hatch).
-- Drawing: every client draws the incubators and their countdowns from GardenRemotes.Plot (GardenPlotFeed, E1a1).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local ServerScriptService = game:GetService("ServerScriptService")

local GardenConfig = require(ReplicatedStorage.GardenConfig)
local Num = require(ReplicatedStorage.Num)
local PetConfig = require(ReplicatedStorage.PetConfig)
local PlayerProfile = require(ServerScriptService.PlayerProfile)
local PetService = require(ServerScriptService.PetService)
local GardenService = require(ServerScriptService.GardenService)

local startEggEvent = GardenService.Remote("StartEgg") -- client → server: (incubator: number)
local hatchEvent = GardenService.Remote("Hatch") -- client → server: (incubator: number)
local cancelEggEvent = GardenService.Remote("CancelEgg") -- client → server: (incubator: number, egg instance id: string)
local buyIncubatorEvent = GardenService.Remote("BuyIncubator") -- client → server: (expectedIncubator: number)

local rng = Random.new()
local reject = GardenService.Reject

local GardenIncubators = {}

local finite = Num.Finite

-- The profile's garden with its incubators cleaned (idempotent): the count clamped to 1..MaxIncubators; entries beyond it,
-- with an unknown egg or with a non-number time dropped. Nil if the garden is not a table (not set up yet).
local function gardenOf(profile)
	local garden = profile.Garden
	if type(garden) ~= "table" then
		return nil
	end
	local count = if finite(garden.IncubatorCount) then garden.IncubatorCount else 1
	garden.IncubatorCount = math.clamp(math.floor(count), 1, GardenConfig.MaxIncubators)
	local kept = {}
	if type(garden.Incubators) == "table" then
		for key, entry in garden.Incubators do
			local index = tonumber(key)
			local egg = type(entry) == "table" and type(entry.Egg) == "string" and PetConfig.Eggs[entry.Egg]
			if
				index
				and index == math.floor(index)
				and index >= 1
				and index <= garden.IncubatorCount
				and egg
				and finite(entry.StartedAt)
				and finite(entry.ReadyAt)
			then
				if not PetConfig.Kinds[entry.Kind] then
					entry.Kind = PetConfig.Roll(entry.Egg, rng) -- one-time legacy backfill, keep StartedAt / ReadyAt
				end
				if type(entry.Id) ~= "string" or entry.Id == "" then
					entry.Id = HttpService:GenerateGUID(false)
				end
				kept[tostring(index)] = entry
			end
		end
	end
	garden.Incubators = kept
	return garden
end

GardenService.AddStateField("incubators", function(profile)
	local garden = gardenOf(profile)
	local eggs = {}
	if garden then
		for key, entry in garden.Incubators do
			eggs[key] = { id = entry.Id, egg = entry.Egg, startedAt = entry.StartedAt, readyAt = entry.ReadyAt }
		end
	end
	return { count = garden and garden.IncubatorCount or 1, eggs = eggs }
end)

local function newEgg(eggId: string, now: number, instant: boolean?)
	local kind, rarity = PetConfig.Roll(eggId, rng)
	return {
		Id = HttpService:GenerateGUID(false),
		Egg = eggId,
		Kind = kind,
		StartedAt = now,
		ReadyAt = now + (if instant then 0 else PetConfig.HatchSeconds[rarity]),
	}
end

-- Starts waiting free eggs (PetConfig.EggOrder) in the lowest empty incubators while the inventory cap allows; the caller
-- publishes and saves. Returns how many were started.
local function startFreeEggs(profile, garden): number
	local started = 0
	local now = os.time()
	for _, eggId in PetConfig.EggOrder do
		while (profile.FreeEggs[eggId] or 0) > 0 do
			local free = nil
			for index = 1, garden.IncubatorCount do
				if not garden.Incubators[tostring(index)] then
					free = index
					break
				end
			end
			if not free or PetService.PetCount(profile) + GardenConfig.IncubatingCount(garden) >= PetConfig.MaxPets then
				return started
			end
			-- the player's very first pet (never hatched one, nothing incubating) is ready at once
			local instant = profile.NextPetUid == 1 and GardenConfig.IncubatingCount(garden) == 0
			garden.Incubators[tostring(free)] = newEgg(eggId, now, instant)
			profile.FreeEggs[eggId] -= 1
			if profile.FreeEggs[eggId] == 0 then
				profile.FreeEggs[eggId] = nil
			end
			started += 1
		end
	end
	return started
end

-- Starts waiting free eggs and persists one-time legacy kind / id backfills, even when no free egg fits.
local function placeFreeEggs(player: Player)
	local profile = PlayerProfile.Get(player)
	local garden = profile and gardenOf(profile)
	if garden then
		startFreeEggs(profile, garden)
		GardenService.PublishAll(player)
		task.spawn(PlayerProfile.Save, player)
	end
end

PetService.FreeEggsChanged:Connect(placeFreeEggs) -- before the garden is set up on join this finds no garden: the hook does it
GardenService.AddSetupHook(placeFreeEggs)

-- The caller's profile and garden if they may use their plot now; otherwise rejects and returns nil.
local function usableGarden(player: Player, action: string)
	local profile = GardenService.Usable(player, action)
	local garden = profile and gardenOf(profile)
	if profile and not garden then
		reject(player, action, "loading")
	end
	return profile, garden
end

startEggEvent.OnServerEvent:Connect(function(player, index, eggId)
	local egg = type(eggId) == "string" and PetConfig.Eggs[eggId]
	if not (GardenService.WholeNumber(index) and egg) or not GardenService.Allow(player) then
		return
	end
	local profile, garden = usableGarden(player, "StartEgg")
	if not garden then
		return
	end
	if index < 1 or index > garden.IncubatorCount then
		return reject(player, "StartEgg", "locked")
	end
	if not PetConfig.EggOpen(egg, garden.Unlocked) then
		return reject(player, "StartEgg", "eggLocked") -- EG: its crop is not open yet
	end
	if garden.Incubators[tostring(index)] then
		return reject(player, "StartEgg", "occupied")
	end
	if PetService.PetCount(profile) + GardenConfig.IncubatingCount(garden) >= PetConfig.MaxPets then
		return reject(player, "StartEgg", "full") -- every egg needs a free inventory place when it hatches
	end
	if not PlayerProfile.TrySpend(player, egg.price, "egg") then
		return reject(player, "StartEgg", "coins")
	end
	local now = os.time()
	garden.Incubators[tostring(index)] = newEgg(eggId, now)
	GardenService.Done(player, "StartEgg", { incubator = index, egg = eggId }) -- spent Coins and the egg are saved together
end)

hatchEvent.OnServerEvent:Connect(function(player, index)
	if not GardenService.WholeNumber(index) or not GardenService.Allow(player) then
		return
	end
	local profile, garden = usableGarden(player, "Hatch")
	if not garden then
		return
	end
	local key = tostring(index)
	local entry = garden.Incubators[key]
	if not entry then
		return reject(player, "Hatch", "empty")
	end
	if not GardenConfig.EggReady(entry, os.time()) then
		return reject(player, "Hatch", "notready")
	end
	if PetService.PetCount(profile) >= PetConfig.MaxPets then
		return reject(player, "Hatch", "full") -- the egg waits in the incubator
	end

	local kind = entry.Kind
	local eggId = entry.Egg
	local rarityId = PetConfig.Kinds[kind]
	garden.Incubators[key] = nil
	local uid, equipped = PetService.AddPet(player, kind)
	startFreeEggs(profile, garden) -- a waiting free egg takes the incubator at once
	local traits = {} -- P4: the working traits it was born with, in display order (the reveal lists them)
	for _, id in PetConfig.Aptitudes do
		if PetConfig.Shown[id] and PetConfig.AptitudeLevel(profile.Pets[uid], id) > 0 then
			table.insert(traits, id)
		end
	end
	GardenService.Done(player, "Hatch", { incubator = index, egg = eggId, uid = uid, kind = kind, rarity = rarityId, equipped = equipped, traits = traits })
end)

cancelEggEvent.OnServerEvent:Connect(function(player, index, id)
	if not GardenService.WholeNumber(index) or type(id) ~= "string" or not GardenService.Allow(player) then
		return
	end
	local profile, garden = usableGarden(player, "CancelEgg")
	if not garden then
		return
	end
	local key = tostring(index)
	local entry = garden.Incubators[key]
	if not entry then
		return reject(player, "CancelEgg", "empty")
	end
	if entry.Id ~= id then
		return reject(player, "CancelEgg", "stale")
	end
	garden.Incubators[key] = nil -- discarded: no Coins or free egg credit returned
	startFreeEggs(profile, garden)
	GardenService.Done(player, "CancelEgg", { incubator = index })
end)

buyIncubatorEvent.OnServerEvent:Connect(function(player, expected)
	if not GardenService.WholeNumber(expected) or not GardenService.Allow(player) then
		return
	end
	local profile, garden = usableGarden(player, "BuyIncubator")
	if not garden then
		return
	end
	if garden.IncubatorCount >= GardenConfig.MaxIncubators then
		return reject(player, "BuyIncubator", "maxed")
	end
	if expected ~= garden.IncubatorCount + 1 then
		return reject(player, "BuyIncubator", "stale") -- out-of-date panel, double click or forged request
	end
	local price = GardenConfig.IncubatorPrices[expected]
	if not PlayerProfile.TrySpend(player, price, "incubator") then
		return reject(player, "BuyIncubator", "coins")
	end
	garden.IncubatorCount = expected
	startFreeEggs(profile, garden)
	GardenService.Done(player, "BuyIncubator", expected)
end)

return GardenIncubators
