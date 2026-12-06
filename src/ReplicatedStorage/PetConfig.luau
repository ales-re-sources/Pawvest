-- PetConfig: pets, rarities, eggs, slots, the level curve and XP sources (docs/GDD.md §7.1–7.4). Shared: the server prices,
-- rolls and validates from this table only (clients never send a price or a result), the pet UI renders it.
-- Pure data + helpers, no side effects. Kind, rarity and egg ids are stored in PlayerProfile: never rename them.
-- Bonuses are in permille (1 ‰ = 0.1 %) so sums stay exact.

local Num = require(script.Parent:WaitForChild("Num"))

local PetConfig = {}

export type Rarity = {
	id: string,
	order: number,
	bonus: number, -- base Coin bonus in permille
	sellValue: number,
	color: Color3, -- label colour (P1c)
}

export type Egg = {
	id: string,
	name: string,
	price: number,
	look: { color: Color3, material: Enum.Material, glow: boolean, sparkle: boolean? }, -- shell for EggLook; legacy material retained
	weights: { [string]: number }, -- rarity id → weight per 1000
	opensWith: string?, -- EG: a common crop id; the egg is sold once that crop is open (PetConfig.EggOpen)
}

PetConfig.Rarities = {
	{ id = "Common", order = 1, bonus = 20, sellValue = 100, color = Color3.fromRGB(200, 200, 200) },
	{ id = "Uncommon", order = 2, bonus = 40, sellValue = 200, color = Color3.fromRGB(90, 200, 90) },
	{ id = "Rare", order = 3, bonus = 70, sellValue = 500, color = Color3.fromRGB(70, 140, 255) },
	{ id = "Epic", order = 4, bonus = 100, sellValue = 1500, color = Color3.fromRGB(180, 80, 255) },
	{ id = "Legendary", order = 5, bonus = 150, sellValue = 5000, color = Color3.fromRGB(255, 170, 0) },
} :: { Rarity }

PetConfig.RarityById = {} :: { [string]: Rarity }
for _, rarity in PetConfig.Rarities do
	PetConfig.RarityById[rarity.id] = rarity
end

-- Kind id → rarity id (provisional kinds, GDD §7.1)
PetConfig.Kinds = {
	Cat = "Common",
	Dog = "Common",
	Bunny = "Uncommon",
	Fox = "Uncommon",
	Owl = "Rare",
	Panda = "Rare",
	Dragon = "Epic",
	Golem = "Epic", -- shown as "Moss Golem"
	Phoenix = "Legendary",
}

-- EV2e: kind is fixed when the egg enters a nest; rarity sets the real-time wait (also offline).
PetConfig.HatchSeconds = { Common = 300, Uncommon = 300, Rare = 3600, Epic = 14400, Legendary = 14400 }

-- Rarity id → kinds of that rarity, sorted (Roll picks one uniformly)
PetConfig.KindsByRarity = {} :: { [string]: { string } }
for _, rarity in PetConfig.Rarities do
	PetConfig.KindsByRarity[rarity.id] = {}
end
for kind, rarityId in PetConfig.Kinds do
	table.insert(PetConfig.KindsByRarity[rarityId], kind)
end
for _, kinds in PetConfig.KindsByRarity do
	table.sort(kinds)
end

-- EG (2026-11-21): every egg is a gem (Pearl, Topaz, Ruby, Diamond); the ids "Basic" / "Golden" are stored and stay. No shell
-- colour matches a rarity colour, so a shell never reads as a promised rarity. Later eggs take the next gems (GDD §7.2).
PetConfig.Eggs = {
	Basic = {
		id = "Basic",
		name = "Pearl egg", -- loc: ignore (English source and fallback; players see Locale)
		price = 120, -- EV2a (docs/ECONOMY.md → "EV"; was 500)
		look = { color = Color3.fromRGB(236, 228, 208), material = Enum.Material.SmoothPlastic, glow = false }, -- pearly cream
		weights = { Common = 600, Uncommon = 262, Rare = 110, Epic = 27, Legendary = 1 },
	},
	Golden = {
		id = "Golden",
		name = "Topaz egg", -- loc: ignore (English source and fallback; players see Locale)
		price = 4000, -- EV2a (unchanged)
		look = { color = Color3.fromRGB(255, 200, 40), material = Enum.Material.SmoothPlastic, glow = true }, -- gold-yellow
		weights = { Uncommon = 500, Rare = 370, Epic = 127, Legendary = 3 }, -- EV2a: Legendaries a multi-week goal (G9)
	},
	Ruby = {
		id = "Ruby",
		name = "Ruby egg", -- loc: ignore (English source and fallback; players see Locale)
		price = 450000, -- EG: >= 2 h of the opening day's income (tools/economy_ev.py check EG)
		look = { color = Color3.fromRGB(190, 25, 55), material = Enum.Material.SmoothPlastic, glow = true }, -- deep red
		weights = { Rare = 600, Epic = 396, Legendary = 4 },
		opensWith = "Pumpkin",
	},
	Diamond = {
		id = "Diamond",
		name = "Diamond egg", -- loc: ignore (English source and fallback; players see Locale)
		price = 3000000, -- EG (check G9: Casual's Legendary odds reach 50 % on day >= 14)
		look = { color = Color3.fromRGB(222, 242, 255), material = Enum.Material.SmoothPlastic, glow = true, sparkle = true }, -- ice-white
		weights = { Rare = 400, Epic = 580, Legendary = 20 },
		opensWith = "GiantMelon",
	},
} :: { [string]: Egg }
PetConfig.EggOrder = { "Basic", "Golden", "Ruby", "Diamond" } -- incubator panel order (cheapest first)

-- Whether `egg` (an entry of Eggs) is sold to a player with the open-crop set `unlocked` ({ [cropId] = true }, the field's
-- Mastery.unlocked). `opensWith` is always a common crop above Potato, so the set alone decides.
function PetConfig.EggOpen(egg, unlocked): boolean
	return egg.opensWith == nil or (type(unlocked) == "table" and unlocked[egg.opensWith] == true)
end

PetConfig.SlotPrices = { 0, 700, 4000 } -- EV2a (was 2000 / 5000); SlotPrices[n] = price of the n-th equip slot; #SlotPrices = max slots
PetConfig.MaxPets = 50 -- inventory cap
-- P4: a pet has no level of its own any more. Its level (PetLevel) is the highest level of its working traits (aptitudes in Shown),
-- 1..MaxLevel; it drives the label, size and look tiers. The stored Pets[uid].Level / XP (1..LegacyMaxLevel, before P4) are
-- frozen and read only by the profile migration (MigrateLegacyPet).
-- 20-level scale (the user, 2026-11-12): the pet and trait levels run 1..MaxLevel = 20, but every curve below (caps, XP, strengths, bonus, reach)
-- is still written on the base 10-level scale (BaseMaxLevel; tools/economy.py reads it) and refined by the helpers further down: base level 1
-- stays level 1 (its step is split in three), every other base level L is level 2L (each step is split in two). Totals do not change.
PetConfig.BaseMaxLevel = 10
PetConfig.MaxLevel = 20
PetConfig.LegacyMaxLevel = 20 -- the pre-P4 pet level (1..20), unrelated to MaxLevel
PetConfig.CuteStep = 19 -- Cuteness: permille per base level above 1, on top of the rarity's base bonus (P4)
PetConfig.MaxBonus = 500 -- cap on the summed bonus of equipped pets (+50 %)
PetConfig.AttributeName = "EquippedPets" -- player attribute "Kind:Level:uid,…" of the equipped pets (P1c, uid since P1e1; level = PetLevel)
PetConfig.MaxScale = 1.6 -- model size at MaxLevel relative to Lv 1 (PetLook.Scale, P1e1)
PetConfig.Tiers = { 5, 10, 15, 20 } -- first level of look tiers 1..4 (PetLook.Tier): even steps of the 20 levels (the user, 2026-11-12)

-- Base level (the 10-level curves' scale, fractional) a level stands for: 1 at level 1, 2 at level 4, then half the level (20 → 10).
function PetConfig.BaseLevel(level: number): number
	local n = math.clamp(level, 1, PetConfig.MaxLevel)
	return if n <= 4 then 1 + (n - 1) / 3 else n / 2
end

-- Level of a whole base level: 1 stays 1, L is 2L.
function PetConfig.ToLevel(base: number): number
	return if base <= 1 then 1 else 2 * base
end

-- The base step the step from `level` to level + 1 is a share of: its base level, the index of the share (1-based) and how many shares
-- the base step is split in (3 for the first, 2 for the others).
local function stepOf(level: number): (number, number, number)
	local n = math.clamp(math.floor(level), 1, PetConfig.MaxLevel)
	if n <= 3 then
		return 1, n, 3
	end
	return n // 2, if n % 2 == 0 then 1 else 2, 2
end

-- Share `k` of `parts` of a base step that costs `base`, in whole numbers that add up to `base`.
local function share(base: number, k: number, parts: number): number
	return math.floor(base * k / parts + 0.5) - math.floor(base * (k - 1) / parts + 0.5)
end

-- The cost of the step from `level` to level + 1 of a curve given on the base scale (`baseCost(L)` = the base step L → L + 1).
local function stepShare(level: number, baseCost: (number) -> number): number
	local base, k, parts = stepOf(level)
	return share(baseCost(base), k, parts)
end

function PetConfig.RarityOf(kind: string): Rarity?
	local rarityId = PetConfig.Kinds[kind]
	return rarityId and PetConfig.RarityById[rarityId]
end

-- Clamps whatever is stored to a valid whole level (corrupt data counts as 1).
function PetConfig.ClampLevel(level: any): number
	return Num.Level(level, 1, PetConfig.MaxLevel, 1)
end

-- Look tier of a level: 0 below Tiers[1], then one more per reached threshold (Lv 5 / 10 / 15 / 20 → 1 / 2 / 3 / 4).
function PetConfig.TierOf(level: number): number
	local tier = 0
	for _, first in PetConfig.Tiers do
		if PetConfig.ClampLevel(level) >= first then
			tier += 1
		end
	end
	return tier
end

-- Size factor of a level: 1 at Lv 1, MaxScale at MaxLevel, linear in between.
function PetConfig.ScaleOf(level: number): number
	return 1 + (PetConfig.MaxScale - 1) * (PetConfig.ClampLevel(level) - 1) / (PetConfig.MaxLevel - 1)
end

export type EquippedEntry = { kind: string, level: number, uid: string?, key: string }

-- Text of the EquippedPets attribute for a list of { Kind, Level, uid } records: "Cat:1:3,Dog:20:7".
function PetConfig.EncodeEquipped(pets: { { Kind: string, Level: number, uid: string } }): string
	local parts = {}
	for _, pet in pets do
		table.insert(parts, pet.Kind .. ":" .. PetConfig.ClampLevel(pet.Level) .. ":" .. pet.uid)
	end
	return table.concat(parts, ",")
end

-- Parses the EquippedPets attribute: "Kind:Level:uid" and the pre-P1e1 form "Kind:Level" (uid = nil). Unknown kinds and
-- malformed entries are skipped, levels are clamped. `key` identifies an entry (same key = same look).
function PetConfig.DecodeEquipped(value: any): { EquippedEntry }
	local list = {}
	if type(value) ~= "string" then
		return list
	end
	for entry in string.gmatch(value, "[^,]+") do
		local kind, level, uid = string.match(entry, "^(%w+):(%d+):([%w_%-]+)$")
		if not kind then
			kind, level = string.match(entry, "^(%w+):(%d+)$")
		end
		if kind and PetConfig.RarityOf(kind) then
			local clamped = PetConfig.ClampLevel(tonumber(level))
			table.insert(list, { kind = kind, level = clamped, uid = uid, key = kind .. ":" .. clamped .. ":" .. (uid or "") })
		end
	end
	return list
end

-- Picks a pet from `eggId` using `rng` (a Random): rarity by weight, then a kind of that rarity uniformly.
-- Returns kind, rarity id; nil for an unknown egg.
function PetConfig.Roll(eggId: string, rng: Random): (string?, string?)
	local egg = PetConfig.Eggs[eggId]
	if not egg then
		return nil, nil
	end
	local total = 0
	for _, rarity in PetConfig.Rarities do
		total += egg.weights[rarity.id] or 0
	end
	local pick = rng:NextInteger(1, total)
	for _, rarity in PetConfig.Rarities do
		pick -= egg.weights[rarity.id] or 0
		if pick <= 0 then
			local kinds = PetConfig.KindsByRarity[rarity.id]
			return kinds[rng:NextInteger(1, #kinds)], rarity.id
		end
	end
	return nil, nil -- unreachable while the weights are positive
end

-- Coin bonus in permille of a Cuteness at base level `level` (the 10-level scale, may be fractional): rarity base + CuteStep per level above 1.
function PetConfig.BaseBonus(rarity: Rarity, level: number): number
	return rarity.bonus + PetConfig.CuteStep * (level - 1)
end

-- Coin bonus of one pet in permille (P4: only a pet with Cuteness has one): BaseBonus at the base level of its Cuteness, rounded; 0 for
-- a pet without Cuteness or of an unknown kind. Equal to the 10-level bonus at every even level (and at level 1).
function PetConfig.PetBonus(pet): number
	local rarity = PetConfig.RarityOf(pet.Kind)
	local level = PetConfig.AptitudeLevel(pet, "Cuteness")
	if not rarity or level < 1 then
		return 0
	end
	return math.floor(PetConfig.BaseBonus(rarity, PetConfig.BaseLevel(level)) + 0.5)
end

-- Coin multiplier of a list of equipped pets: 1 + min(+50 %, sum of their bonuses).
function PetConfig.Multiplier(pets: { any }): number
	local sum = 0
	for _, pet in pets do
		sum += PetConfig.PetBonus(pet)
	end
	return 1 + math.min(PetConfig.MaxBonus, sum) / 1000
end

-- Cuteness XP to go from base level L to L + 1: round(CuteXpFactor × L^1.5) (the 10-level curve; 11 100 XP from 1 to 10).
PetConfig.CuteXpFactor = 100
function PetConfig.BaseCuteXp(level: number): number
	return math.floor(PetConfig.CuteXpFactor * level ^ 1.5 + 0.5)
end

-- Cuteness XP needed to go from `level` to level + 1: its share of the base step (the same 11 100 XP from 1 to 20); nil at the max
-- level (the rarity cap may stop it earlier: AptitudeCap).
function PetConfig.CuteXpToNext(level: number): number?
	if level >= PetConfig.MaxLevel then
		return nil
	end
	return stepShare(level, PetConfig.BaseCuteXp)
end

-- Care XP sources (GDD §7.4): every equipped pet receives the full amount of each event, trained by GainCareXp
PetConfig.MedalXp = { 5, 10, 20 } -- MedalXp[medal] for the run's medal (Bronze / Silver / Gold); no medal: FinishXp
PetConfig.FinishXp = 2 -- a finish without a medal
PetConfig.CoinXp = 1 -- per collected coin
PetConfig.StudsPerXp = 20 -- movement while a stage timer runs (horizontal studs, measured on the server)
PetConfig.MaxMoveXp = 30 -- per run

-- Movement XP of a run that covered `studs` horizontal studs.
function PetConfig.MoveXp(studs: number): number
	return math.min(PetConfig.MaxMoveXp, math.floor(studs / PetConfig.StudsPerXp))
end

-- Sell value of a pet of `kind` (0 for an unknown kind).
function PetConfig.SellValue(kind: string): number
	local rarity = PetConfig.RarityOf(kind)
	return rarity and rarity.sellValue or 0
end

-- Aptitudes (E1b, docs/EXPANSION.md §4, numbers from docs/ECONOMY.md → "Field-pet re-run"): the jobs a pet is born with, each with
-- its own level 1..cap raised by doing the job. Stored as Pets[uid].Apt = { [id] = { L, XP } } (XP = weighted field seconds
-- towards the next level) and Pets[uid].Spec (Pest-control speciality). Ids are stored: never rename one. Rolled once (at hatch,
-- or on load for pets from before E1b) and never rerolled. Only the ids in Shown do something yet (E1b: Tending, E2c: Scouting,
-- E4-thin: Pest control, P4: Cuteness, the Coin bonus; P4 calls them "traits" in the UI). The list order is the display order.
PetConfig.Aptitudes = { "Cuteness", "Tending", "Fertilising", "PestControl", "Weeding", "Scouting", "Crafting" }
PetConfig.Shown = { Cuteness = true, Tending = true, Scouting = true, PestControl = true }
-- P4: hatches roll only working traits; Fertilising / Weeding / Crafting join when they are built (pets that have them keep them)
PetConfig.HatchPool = { "Cuteness", "Tending", "PestControl", "Scouting" }
-- P4: chance of Cuteness by rarity when a trait slot is left after Tending (so the field model's Tending rates hold)
PetConfig.CuteChance = { Common = 0.35, Uncommon = 0.4, Rare = 0.5, Epic = 0.6, Legendary = 0.7 }
-- P4 care XP (obby XP, time with you, food, crops): goes to Cuteness while it is below its care limit, otherwise to the lowest working
-- trait below its care limit, as CareSecondsPerXp weighted field seconds per XP. FD (docs/GDD.md §7.4): food and fed crops ("food")
-- train every trait only up to the food limit, FoodLimitShare of the rarity cap (Common 6 … Legendary 10); activity ("obby", "time")
-- takes Cuteness on to the cap, work traits stop at the food limit (they grow on from their jobs). Past the food limit obby care XP
-- counts × ObbyAboveLimit; each equipped pet gains WithYouXp care XP per online minute (time with you).
PetConfig.FoodLimitShare = 0.5
PetConfig.ObbyAboveLimit = 0.12 -- a Gold run ~6 XP (ECONOMY.md → Decisions (FD): Casual's Legendary 10 -> 20 in ~43 days)
PetConfig.WithYouXp = 0.75
PetConfig.CareLevelCap = 5 -- before FD the work traits' care cap (base level); only tools/economy.py's E0 model still reads it
PetConfig.CareSecondsPerXp = 36
-- Scouting (E2c, a with-you aptitude): every medal finish on a world stage gives each equipped pet with Scouting XpPerFinish seconds of
-- aptitude XP (same curve as Tending); the equipped scouts together add min(Cap, sum of PerStrength x Strength) to the stage's rare-seed
-- meter points, and at PouchExtraAt or more the seed pouch drops 1 seed more
PetConfig.Scouting = { XpPerFinish = 30 * 60, PerStrength = 0.5, Cap = 0.5, PouchExtraAt = 0.5 }
PetConfig.Specs = { "Crows", "Moles", "Slugs", "Raccoons" }
-- chance of Tending by rarity (the model's: aptitudes at birth / 5), independent of the kind so the economy model holds
PetConfig.TendingChance = { Common = 0.2, Uncommon = 0.22, Rare = 0.4, Epic = 0.5, Legendary = 0.6 }
-- aptitudes at birth by rarity: { count, chance of one more }
PetConfig.AptitudeCount = { Common = { 1, 0 }, Uncommon = { 1, 0.1 }, Rare = { 2, 0 }, Epic = { 2, 0.5 }, Legendary = { 3, 0 } }
PetConfig.AptitudeCaps = { Common = 6, Uncommon = 7, Rare = 8, Epic = 9, Legendary = 10 } -- base levels (12 / 14 / 16 / 18 / 20 as levels)
-- the kind leans the draw of the other aptitudes (weight LeanWeight against 1); Owl's Pest control is always against raccoons,
-- the Golem's (earth creature) against moles
PetConfig.KindLean = { Cat = "PestControl", Dog = "PestControl", Bunny = "Fertilising", Fox = "Scouting", Owl = "PestControl",
	Panda = "Weeding", Dragon = "Fertilising", Golem = "PestControl", Phoenix = "Scouting" }
PetConfig.LeanWeight = 3
PetConfig.KindSpec = { Owl = "Raccoons", Golem = "Moles" }
-- effect of an aptitude at base level 1..10 in share of the maximum (Tending: the chance a ripe crop is harvested and replanted at once);
-- Strength() interpolates it for the 20 levels
PetConfig.AptitudeStrength = { 0.20, 0.35, 0.48, 0.59, 0.68, 0.76, 0.83, 0.89, 0.95, 1.00 }
PetConfig.AptitudeXpFirst = 10 * 3600 -- weighted field seconds from base level 1 to 2
PetConfig.AptitudeXpRatio = 1.56 -- each next base level takes this much longer
PetConfig.ReachBaseLevels = { 4, 7 } -- base levels where the reach grows (ReachShape: 1 square → plus the 4 next to it → 3 × 3)
PetConfig.LiveLevelStep = 4 -- a pet from before E1b starts its aptitudes at ceil(pet level / LiveLevelStep)

-- pseudo-random generator seeded from `text` (deterministic: the same text always gives the same sequence)
local function seeded(text: string): Random
	local h = 0
	for index = 1, #text do
		h = (h * 31 + string.byte(text, index)) % 2147483647
	end
	return Random.new(h)
end

-- Rolls the aptitudes of a pet of `kind` from `seed` (owner and uid, "userId/uid"): a table { [id] = { L = level, XP = 0 } } and the
-- speciality (or nil). `withTending` makes Tending one of them (decision 3: a hatch while an owner with field access has no Tending pet).
-- P4: from HatchPool only; Tending first (forced or by TendingChance), then Cuteness by CuteChance while a slot is left, the rest from
-- the other pool traits with the kind's lean; slots the pool cannot fill take Cuteness, then Tending.
function PetConfig.RollAptitudes(seed: string, kind: string, withTending: boolean?, level: number?): ({ [string]: any }, string?)
	local rarityId = PetConfig.Kinds[kind] or "Common"
	local rng = seeded("apt:" .. seed .. ":" .. kind)
	local count = PetConfig.AptitudeCount[rarityId]
	local total = count[1] + (if rng:NextNumber() < count[2] then 1 else 0)
	local start = math.clamp(level or 1, 1, PetConfig.AptitudeCaps[rarityId])
	local apt = {}
	local tendingRoll = rng:NextNumber()
	if withTending or tendingRoll < PetConfig.TendingChance[rarityId] then
		apt.Tending = { L = start, XP = 0 }
		total -= 1
	end
	local cuteRoll = rng:NextNumber()
	if total > 0 and cuteRoll < PetConfig.CuteChance[rarityId] then
		apt.Cuteness = { L = start, XP = 0 }
		total -= 1
	end
	local pool = {}
	for _, id in PetConfig.HatchPool do
		if id ~= "Tending" and id ~= "Cuteness" then
			table.insert(pool, id)
		end
	end
	while total > 0 and #pool > 0 do
		local weights, sum = {}, 0
		for index, id in pool do
			weights[index] = if PetConfig.KindLean[kind] == id then PetConfig.LeanWeight else 1
			sum += weights[index]
		end
		local pick = rng:NextNumber() * sum
		local chosen = #pool
		for index, weight in weights do
			pick -= weight
			if pick < 0 then
				chosen = index
				break
			end
		end
		apt[pool[chosen]] = { L = start, XP = 0 }
		table.remove(pool, chosen)
		total -= 1
	end
	for _, id in { "Cuteness", "Tending" } do
		if total > 0 and not apt[id] then
			apt[id] = { L = start, XP = 0 }
			total -= 1
		end
	end
	local spec = nil
	if apt.PestControl then
		spec = PetConfig.KindSpec[kind] or PetConfig.Specs[rng:NextInteger(1, #PetConfig.Specs)]
	end
	return apt, spec
end

-- Aptitude level cap of a pet of `kind` (the rarity's base cap as a level: 12 / 14 / 16 / 18 / 20).
function PetConfig.AptitudeCap(kind: string): number
	return PetConfig.ToLevel(PetConfig.AptitudeCaps[PetConfig.Kinds[kind] or "Common"])
end

-- The pet's level in aptitude `id` (0 when it does not have it).
function PetConfig.AptitudeLevel(pet, id: string): number
	local entry = type(pet) == "table" and type(pet.Apt) == "table" and pet.Apt[id]
	return if type(entry) == "table" and type(entry.L) == "number" then entry.L else 0
end

-- Effect share of aptitude `level` (0 for level 0).
function PetConfig.Strength(level: number): number
	local whole = math.floor(level)
	if whole < 1 then
		return 0
	end
	local base = PetConfig.BaseLevel(whole)
	local low = math.floor(base)
	local from = PetConfig.AptitudeStrength[low] or 0
	local to = PetConfig.AptitudeStrength[math.min(low + 1, #PetConfig.AptitudeStrength)] or from
	return from + (to - from) * (base - low)
end

-- Pest control (E4-thin): a guard on the field chases the critters off the squares in its reach with Base + PerStrength x Strength(level),
-- x SpecMult against the critter of its speciality (Spec), at most 1. Crows are the only critter yet ("Crows").
PetConfig.Guard = { Base = 0.5, PerStrength = 0.5, SpecMult = 2 }

-- Chance that a guard with Pest-control `level` and speciality `spec` chases `critter` off (0 without the aptitude).
function PetConfig.GuardChance(level: number, spec: string?, critter: string): number
	if level < 1 then
		return 0
	end
	local rules = PetConfig.Guard
	local chance = rules.Base + rules.PerStrength * PetConfig.Strength(level)
	if spec == critter then
		chance *= rules.SpecMult
	end
	return math.min(1, chance)
end

-- Scouting bonus of the pets in `pets` (the equipped ones): min(Cap, sum of PerStrength x Strength(Scouting level)), 0 without scouts.
function PetConfig.ScoutBonus(pets: { any }): number
	local rules = PetConfig.Scouting
	local sum = 0
	for _, pet in pets do
		sum += rules.PerStrength * PetConfig.Strength(PetConfig.AptitudeLevel(pet, "Scouting"))
	end
	return math.min(rules.Cap, sum)
end

-- Weighted field seconds from base level L to L + 1.
function PetConfig.BaseAptitudeXp(level: number): number
	return math.floor(PetConfig.AptitudeXpFirst * PetConfig.AptitudeXpRatio ^ (level - 1) + 0.5)
end

-- Weighted field seconds from aptitude `level` to level + 1: its share of the base step (the same hours from 1 to the cap).
function PetConfig.AptitudeXpToNext(level: number): number
	return stepShare(level, PetConfig.BaseAptitudeXp)
end

-- Adds `seconds` of weighted field time to the pet's aptitude `id` (mutates it): levels up while the XP reaches the next step, up to
-- the rarity cap (at the cap XP stays 0). Returns the levels gained (0 without that aptitude).
function PetConfig.GainAptitudeXp(pet, id: string, seconds: number): number
	local entry = type(pet.Apt) == "table" and pet.Apt[id]
	if type(entry) ~= "table" then
		return 0
	end
	local cap = PetConfig.AptitudeCap(pet.Kind)
	local xp = entry.XP + math.max(0, seconds)
	local gained = 0
	while entry.L < cap and xp >= PetConfig.AptitudeXpToNext(entry.L) do
		xp -= PetConfig.AptitudeXpToNext(entry.L)
		entry.L += 1
		gained += 1
	end
	entry.XP = if entry.L >= cap then 0 else xp
	return gained
end

-- Cleans a stored Apt table in place for a pet of `kind` (unknown ids dropped, levels clamped to 1..cap, XP finite); true when it
-- holds at least one aptitude.
function PetConfig.CleanAptitudes(pet): boolean
	if type(pet.Apt) ~= "table" then
		return false
	end
	local cap = PetConfig.AptitudeCap(pet.Kind)
	local clean, any = {}, false
	for _, id in PetConfig.Aptitudes do
		local entry = pet.Apt[id]
		if type(entry) == "table" then
			local level = if type(entry.L) == "number" and entry.L == entry.L then math.clamp(math.floor(entry.L), 1, cap) else 1
			local xp = if type(entry.XP) == "number" and entry.XP == entry.XP and entry.XP < 1e12 then math.max(0, entry.XP) else 0
			clean[id] = { L = level, XP = if level >= cap then 0 else xp }
			any = true
		end
	end
	pet.Apt = clean
	if pet.Spec ~= nil and not (clean.PestControl and table.find(PetConfig.Specs, pet.Spec)) then
		pet.Spec = nil
	end
	return any
end

-- P4: the pet's level, the highest level of its working traits (Shown), 1..MaxLevel (1 without one).
function PetConfig.PetLevel(pet): number
	local best = 1
	for id in PetConfig.Shown do
		best = math.max(best, PetConfig.AptitudeLevel(pet, id))
	end
	return math.clamp(math.floor(best), 1, PetConfig.MaxLevel)
end

-- FD: the food limit of a pet of `kind` as a level, half its rarity cap (6 / 7 / 8 / 9 / 10).
function PetConfig.FoodLimit(kind: string): number
	return math.floor(PetConfig.AptitudeCap(kind) * PetConfig.FoodLimitShare)
end

-- Level up to which care XP from `source` raises trait `id` of a pet of `kind` (FD): the food limit for food ("food") and for work
-- traits; the rarity cap for Cuteness from activity ("obby", "time" or nil).
function PetConfig.CareLimit(kind: string, id: string, source: string?): number
	return if id == "Cuteness" and source ~= "food" then PetConfig.AptitudeCap(kind) else PetConfig.FoodLimit(kind)
end

-- The trait care XP from `source` trains now: Cuteness while below its care limit, otherwise the lowest working trait below its care
-- limit (ties in list order); nil when nothing can train (for "food": the pet is at its food limit, it grows with you now).
function PetConfig.CareTarget(pet, source: string?): string?
	local cute = PetConfig.AptitudeLevel(pet, "Cuteness")
	if cute >= 1 and cute < PetConfig.CareLimit(pet.Kind, "Cuteness", source) then
		return "Cuteness"
	end
	local best, bestLevel = nil, math.huge
	for _, id in PetConfig.Aptitudes do
		if PetConfig.Shown[id] and id ~= "Cuteness" then
			local level = PetConfig.AptitudeLevel(pet, id)
			if level >= 1 and level < PetConfig.CareLimit(pet.Kind, id, source) and level < bestLevel then
				best, bestLevel = id, level
			end
		end
	end
	return best
end

-- Care XP trait `id` still takes from `source` to reach its care limit (Cuteness XP points; a work trait's field seconds /
-- CareSecondsPerXp, rounded up).
function PetConfig.CareNeed(pet, id: string, source: string?): number
	local level = PetConfig.AptitudeLevel(pet, id)
	if level < 1 then
		return 0
	end
	local entry = pet.Apt[id]
	local limit = PetConfig.CareLimit(pet.Kind, id, source)
	local need = 0
	for current = level, limit - 1 do
		need += if id == "Cuteness" then PetConfig.CuteXpToNext(current) or 0 else PetConfig.AptitudeXpToNext(current)
	end
	need = math.max(0, need - entry.XP)
	return if id == "Cuteness" then need else math.ceil(need / PetConfig.CareSecondsPerXp)
end

-- The trait care XP trains now and its progress in care XP (Cuteness XP points; a work trait's field seconds / CareSecondsPerXp):
-- id, xp, next; nil, 0, 0 when nothing can train from `source` (the UI's XP bars: activity; the food stand: "food").
function PetConfig.CareProgress(pet, source: string?): (string?, number, number)
	local id = PetConfig.CareTarget(pet, source)
	if not id then
		return nil, 0, 0
	end
	local entry = pet.Apt[id]
	if id == "Cuteness" then
		return id, math.floor(entry.XP), PetConfig.CuteXpToNext(entry.L) or 0
	end
	local rate = PetConfig.CareSecondsPerXp
	return id, math.floor(entry.XP / rate), math.ceil(PetConfig.AptitudeXpToNext(entry.L) / rate)
end

-- Copy of `pet` with its own Apt table (to preview GainCareXp without changing the state).
function PetConfig.CopyForCare(pet)
	local copy = table.clone(pet)
	copy.Apt = {}
	if type(pet.Apt) == "table" then
		for id, entry in pet.Apt do
			copy.Apt[id] = table.clone(entry)
		end
	end
	return copy
end

-- Care XP the pet can still take from `source` in total (what GainCareXp would use before wasting the rest).
function PetConfig.CareXpLeft(pet, source: string?): number
	local total = 0
	for id in PetConfig.Shown do
		total += PetConfig.CareNeed(pet, id, source)
	end
	return total
end

-- The last shown trait that gained a level in a `trained` list (GainCareXp's steps, also as replicated in a feed result:
-- { id, levels, level }), or nil when none did (P4: the "fed, Tending reached Lv 5" line).
function PetConfig.LastLevelUp(trained: any)
	local leveled = nil
	for _, step in (if type(trained) == "table" then trained else {}) do
		if type(step) == "table" and (tonumber(step.levels) or 0) > 0 and PetConfig.Shown[step.id] then
			leveled = step
		end
	end
	return leveled
end

-- Adds `amount` care XP from `source` ("food" for food and fed crops, "obby", "time" for time with you) to the pet (mutates its
-- Apt): CareTarget gets it up to its care limit, the rest goes on to the next target. FD: obby XP counts × ObbyAboveLimit once
-- Cuteness is at its food limit; activity XP may be fractional (stored as is). Returns the traits trained in order
-- { { id, levels, level, xp } } (xp = the care XP that trait took; empty when nothing could train), the XP wasted and the XP the pet
-- really took (after ObbyAboveLimit, without the waste: what the stage results show for it).
function PetConfig.GainCareXp(
	pet,
	amount: number,
	source: string
): ({ { id: string, levels: number, level: number, xp: number } }, number, number)
	local trained = {}
	local left = math.max(0, amount)
	if source == "obby" and PetConfig.AptitudeLevel(pet, "Cuteness") >= PetConfig.FoodLimit(pet.Kind) then
		left *= PetConfig.ObbyAboveLimit
	end
	local start = left
	while left > 0 do
		local id = PetConfig.CareTarget(pet, source)
		if not id then
			break
		end
		local entry = pet.Apt[id]
		local before = entry.L
		local need = PetConfig.CareNeed(pet, id, source)
		local took = math.min(left, need)
		if left >= need then
			entry.L, entry.XP = PetConfig.CareLimit(pet.Kind, id, source), 0
			left -= need
		else
			if id == "Cuteness" then
				entry.XP += left
				while entry.XP >= (PetConfig.CuteXpToNext(entry.L) or math.huge) do
					entry.XP -= PetConfig.CuteXpToNext(entry.L) :: number
					entry.L += 1
				end
			else
				entry.XP += left * PetConfig.CareSecondsPerXp
				while entry.XP >= PetConfig.AptitudeXpToNext(entry.L) do
					entry.XP -= PetConfig.AptitudeXpToNext(entry.L)
					entry.L += 1
				end
			end
			left = 0
		end
		table.insert(trained, { id = id, levels = entry.L - before, level = entry.L, xp = took })
	end
	return trained, left, start - left
end

-- P4 profile migration (PlayerProfile Version 4): a pet from before P4 gets Cuteness once, at its old level (1..LegacyMaxLevel) scaled
-- to 1..MaxLevel and rounded up (so its Coin bonus never drops), clamped to its cap, on top of its traits. A pet from before E1b (no
-- aptitudes) first gets them rolled (starting at ceil(old level / LiveLevelStep)). Level / XP stay as stored. False for a bad record.
-- Works on the base 10-level scale (the scale of Version 4 profiles): RescaleAptitudes brings the pet to the 20 levels (Version 6).
function PetConfig.MigrateLegacyPet(pet, seed: string): boolean
	if type(pet) ~= "table" or not PetConfig.Kinds[pet.Kind] then
		return false
	end
	local old = if type(pet.Level) == "number" and pet.Level == pet.Level
		then math.clamp(math.floor(pet.Level), 1, PetConfig.LegacyMaxLevel)
		else 1
	if not PetConfig.CleanAptitudes(pet) then
		pet.Apt, pet.Spec = PetConfig.RollAptitudes(seed, pet.Kind, false, math.ceil(old / PetConfig.LiveLevelStep))
	end
	local cap = PetConfig.AptitudeCaps[PetConfig.Kinds[pet.Kind]]
	local level = math.min(cap, 1 + math.ceil((old - 1) * (PetConfig.BaseMaxLevel - 1) / (PetConfig.LegacyMaxLevel - 1)))
	local entry = pet.Apt.Cuteness
	if entry and entry.L >= level then
		return true
	end
	pet.Apt.Cuteness = { L = level, XP = 0 }
	return true
end

-- 20-level migration (PlayerProfile Version 6, 2026-11-12): every aptitude of a pet from before it moves from the base 10-level scale to the
-- 20 levels, keeping its total XP: level 1 stays 1, level L becomes 2L, and the XP already earned towards the next base level can
-- already be worth one or two levels (an exact split of the base step, so nothing is gained or lost). Bonus, strength, reach and the cap
-- are the same at every even level. Not idempotent: it runs once per profile (a level above BaseMaxLevel would be clamped to it).
function PetConfig.RescaleAptitudes(pet)
	if type(pet) ~= "table" or type(pet.Apt) ~= "table" then
		return
	end
	local cap = PetConfig.AptitudeCap(pet.Kind)
	for id, entry in pet.Apt do
		if type(entry) == "table" and type(entry.L) == "number" and entry.L == entry.L then
			local level = math.min(cap, PetConfig.ToLevel(math.clamp(math.floor(entry.L), 1, PetConfig.BaseMaxLevel)))
			local xp = if type(entry.XP) == "number" and entry.XP == entry.XP and entry.XP < 1e12 then math.max(0, entry.XP) else 0
			while level < cap do
				local need = if id == "Cuteness" then PetConfig.CuteXpToNext(level) else PetConfig.AptitudeXpToNext(level)
				if not need or xp < need then
					break
				end
				xp -= need
				level += 1
			end
			entry.L = level
			entry.XP = if level >= cap then 0 else xp
		end
	end
end

-- Pet names (P3b, docs/ROADMAP.md → P3): stored raw as Pets[uid].Name, filtered by the server (TextService, broadcast) on every join and
-- rename; clients only ever get the filtered text (PetsChanged pets[uid].Name, the NamesAttribute of the owner). The first name is free,
-- every later one costs RenamePrice (Pets[uid].Renamed = true after the first); clearing a name is free.
PetConfig.RenamePrice = 250
PetConfig.NameMaxLength = 20 -- characters (UTF-8 code points)
PetConfig.RenameCooldown = 10 -- seconds between renames per player
PetConfig.NamesAttribute = "PetNames" -- player attribute: JSON { [uid] = filtered name } of the pets others can see

-- allowed characters: ASCII letters and digits, the space, and the Latin-1 / Latin Extended-A and -B letters (Czech and other Latin
-- scripts; × and ÷ excluded)
local function nameCharacter(code: number): boolean
	return (code >= 48 and code <= 57)
		or (code >= 65 and code <= 90)
		or (code >= 97 and code <= 122)
		or code == 32
		or (code >= 0xC0 and code <= 0x24F and code ~= 0xD7 and code ~= 0xF7)
end

-- The name a player typed, cleaned: spaces trimmed and collapsed. "" = no name; nil when the text is not allowed (bad characters,
-- invalid UTF-8, longer than NameMaxLength).
function PetConfig.CleanName(text: any): string?
	if type(text) ~= "string" or #text > PetConfig.NameMaxLength * 4 then
		return nil
	end
	if not utf8.len(text) then
		return nil
	end
	for _, code in utf8.codes(text) do
		if not nameCharacter(code) then
			return nil
		end
	end
	local clean = string.gsub(string.gsub(text, "^ +", ""), " +$", "")
	clean = string.gsub(clean, "  +", " ")
	if (utf8.len(clean) :: number) > PetConfig.NameMaxLength then
		return nil
	end
	return clean
end

-- The NamesAttribute value → { [uid] = name } (empty for a missing or malformed value).
function PetConfig.DecodeNames(value: any): { [string]: string }
	local names = {}
	if type(value) ~= "string" or value == "" then
		return names
	end
	local ok, decoded = pcall(function()
		return game:GetService("HttpService"):JSONDecode(value)
	end)
	if ok and type(decoded) == "table" then
		for uid, name in decoded do
			if type(uid) == "string" and type(name) == "string" and name ~= "" then
				names[uid] = name
			end
		end
	end
	return names
end

-- Reach shape of aptitude `level` (docs/EXPANSION.md §3): 0 = the pet's own square (levels 1-7), 1 = plus the 4 next to it (8-13),
-- 2 = the 3 x 3 block (14-20): the base levels 1-3 / 4-6 / 7-10.
function PetConfig.ReachShape(level: number): number
	local base = PetConfig.BaseLevel(level)
	return if base >= PetConfig.ReachBaseLevels[2] then 2 elseif base >= PetConfig.ReachBaseLevels[1] then 1 else 0
end

return PetConfig
