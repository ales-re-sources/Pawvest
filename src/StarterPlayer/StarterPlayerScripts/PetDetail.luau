-- PetDetail (P3a, docs/ROADMAP.md → P3): the detail page of one pet, drawn over the Pets panel (PetsPanel mounts it and opens it
-- from a row's Details › brick, U1). Display only, like the Pets panel: the numbers come from PetClient.State (PetsChanged) and
-- PetConfig, every action is a request the server validates (PetService).
--   Mount(panel, color, onClose)  builds the page as a child of `panel` (covers it, same size and UIScale) and returns
--                                 { Open(uid), Close(), IsOpen() }; onClose() closes the whole Pets panel (the X)
-- Sections: header (turning portrait, kind, rarity + tier stars, where the pet is; the level is in the title), one card per working trait
-- (the pet's level = the best of them, 1..20, PetConfig.MaxLevel; PetConfig.Shown; title "Tending 4 / 16" in the trait's colour
-- (PetRow.Traits), ▲ on the trait an equipped pet's activity trains now (PetRow.TrainsWithYou, like the row's chip, U1); first line: what
-- it does with its effect as one bold number (Coin bonus, harvest / crow chance, meter bonus); one bar: % to the next level; under
-- it how the trait trains (field work, medal finishes, "Equip it to train it"); Tending and Pest control: the squares it works;
-- Pest control: the speciality), Equip / Unequip (a field pet: next to "Remove from field", GardenRemotes.LiftPet, allowed from
-- anywhere), and at the bottom under "More" a small grey Sell brick (U1: two taps, orange "Sure? +N") and, while the
-- field's hand bar shows (FieldHandGui attribute HandShown) for a pet with Tending or Pest control, "Place on field" (U3b:
-- closes the Pets panel and puts the pet in hand in Pets mode through FieldHandGui's HoldPet attribute). Every player has
-- the crop field (the user, 2026-11-06): no "for later" cards any more. Under the header the name row
-- (P3b): a text box and a button that names (free the first time), renames (PetConfig.RenamePrice) or removes the name; the server
-- cleans, filters and prices it (PetRemotes.Rename), the page shows only the filtered name it sends back. The page re-renders on
-- PetsChanged and Locale.Changed and closes itself when the pet is gone (sold).
-- Feed card (E1a3, under the trait cards while the player holds crops and food can still train the pet; its first line says which
-- trait food trains now and up to which level (FD: the food limit), or that it grows with you now): one row per held
-- crop with its XP for this pet (FD: GardenConfig.CropFeedXp; crops worth < 1 XP are left out), Feed (one) and All (as many as the pet can take); GardenRemotes.FeedCrop, the server clamps and answers on
-- GardenRemotes.Result ("FeedCrop"). The held crops come from GardenRemotes.State.field.items.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PetConfig = require(ReplicatedStorage:WaitForChild("PetConfig"))
local PetLook = require(ReplicatedStorage:WaitForChild("PetLook"))
local StudStyle = require(ReplicatedStorage:WaitForChild("StudStyle"))
local UiKit = require(ReplicatedStorage:WaitForChild("UiKit"))
local ConfirmTap = require(ReplicatedStorage:WaitForChild("ConfirmTap"))
local Locale = require(ReplicatedStorage:WaitForChild("Locale"))
local GardenConfig = require(ReplicatedStorage:WaitForChild("GardenConfig"))
local CropConfig = require(ReplicatedStorage:WaitForChild("CropConfig"))
local PetClient = require(script.Parent:WaitForChild("PetClient"))
local PetPortrait = require(script.Parent:WaitForChild("PetPortrait"))
local PetRow = require(script.Parent:WaitForChild("PetRow"))
local PanelFit = require(ReplicatedStorage:WaitForChild("PanelFit"))

local remotes = PetClient.Remotes

local PORTRAIT = 104
local BAR_HEIGHT = 16
local SPIN_SPEED = 0.6 -- radians per second
local PAGE_Z = 20 -- the page's ZIndex; its contents are lifted by as much
-- a tap target stays at least 36 px on screen when the Pets panel is scaled down (PanelFit; 44 at scale 1)
local BRICK = math.max(44, math.ceil(36 / PanelFit.Scale()))
-- LayoutOrder in the content list: header 1, name 2-3, the trait cards 10.., the "no job" line, Feed, then the actions (90)
local TRAIT_ORDER = 10
local FEED_ORDER = 60

local COLOR_INFO = StudStyle.Text.Grey
local COLOR_DIM = Color3.fromRGB(150, 150, 150)
local COLOR_ERROR = StudStyle.Text.Error
local COLOR_OK = StudStyle.Text.Ok
local COLOR_EQUIPPED = Color3.fromRGB(255, 205, 60)
local COLOR_XP = Color3.fromRGB(120, 200, 255)
local COLOR_APT = Color3.fromRGB(140, 220, 120)
local COLOR_EQUIP = StudStyle.Colors.Yellow
local COLOR_LOCKED = StudStyle.Colors.Grey
local COLOR_SELL = StudStyle.Colors.Red -- the X
local COLOR_SELL_IDLE = StudStyle.Colors.Wood
local COLOR_CARE = Color3.fromRGB(255, 205, 60) -- ▲, as on the row's chip

local REJECT_KEYS = { -- the rest: Locale.Reject's common.reject.*
	slots = "pets.reject.slots",
	equipped = "pets.reject.equipped",
	field = "pets.reject.field",
}
-- answers to GardenRemotes.FeedCrop (E1a3)
local FEED_REJECT_KEYS = {
	items = "field.reason.items",
	maxed = "petDetail.feed.maxed",
	small = "petDetail.feed.small",
}
-- answers to PetRemotes.Rename (P3b)
local RENAME_REJECT_KEYS = {
	name = "petDetail.reject.name",
	same = "petDetail.reject.same",
	cooldown = "petDetail.reject.cooldown",
	filter = "petDetail.reject.filter",
}

local create = UiKit.Create

local label = UiKit.Label

-- a wrapping text line that grows with its text (Czech is longer)
local function line(name: string, order: number, props)
	props.LayoutOrder = order
	props.TextSize = props.TextSize or 13
	props.TextColor3 = props.TextColor3 or COLOR_INFO
	return UiKit.Paragraph(name, props)
end

local button = UiKit.Button

-- a bar 0..1 with a centred text on it
local function bar(name: string, order: number, share: number, color: Color3, text: string)
	return (UiKit.Bar(name, { order = order, height = BAR_HEIGHT, track = Color3.fromRGB(30, 30, 30), fill = color, share = share, text = text }))
end

-- a dark card holding a vertical list
local function card(name: string, order: number, color: Color3)
	return create("Frame", {
		Name = name,
		LayoutOrder = order,
		Size = UDim2.new(1, -2, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = StudStyle.PetRowColor(color),
	}, {
		create("UICorner", { CornerRadius = UDim.new(0, 8) }),
		create("UIPadding", {
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 10),
		}),
		create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 5) }),
	})
end

local PetDetail = {}

function PetDetail.Mount(panel: GuiObject, color: Color3, onClose: () -> ())
	local currentUid: string? = nil
	local function sellKey(): string
		return "SellPet" .. (currentUid or "")
	end
	local messageTimer = UiKit.Latest()
	local portraitKey: string? = nil
	local portrait: ViewportFrame? = nil
	local spin: RBXScriptConnection? = nil

	local titleLabel = label("TitleLabel", {
		Size = UDim2.new(1, 0, 0, 34),
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local backButton = button("Back", {
		Position = UDim2.new(0, 6, 0, 0),
		Size = UDim2.fromOffset(30, 28),
		ZIndex = 2,
		BackgroundColor3 = StudStyle.Colors.Wood,
		TextSize = 16,
		Text = "<",
	}, { compact = true })
	local closeButton = button("Close", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -6, 0, 0),
		Size = UDim2.fromOffset(30, 28),
		ZIndex = 2,
		BackgroundColor3 = COLOR_SELL,
		TextSize = 16,
		Text = "X",
	}, { compact = true })
	local content = create("ScrollingFrame", {
		Name = "Content",
		Position = UDim2.new(0, 8, 0, 42),
		Size = UDim2.new(1, -16, 1, -50),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, {
		create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }),
		create("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 2), PaddingLeft = UDim.new(0, 2) }),
	})
	local page = create("Frame", {
		Name = "Detail",
		Size = UDim2.fromScale(1, 1),
		ZIndex = PAGE_Z,
		Visible = false,
	}, { titleLabel, backButton, closeButton, content })
	StudStyle.Panel(page, color)
	-- everything on the page is lifted above the list under it (needed while PetsGui used Global ZIndex; harmless with Sibling)
	local function lift(instance: Instance)
		if instance:IsA("GuiObject") then
			instance.ZIndex += PAGE_Z
		end
	end
	for _, descendant in page:GetDescendants() do
		lift(descendant)
	end
	page.DescendantAdded:Connect(lift)
	page.Parent = panel

	-- the header and the action row stay; the cards in between are rebuilt on every render
	local portraitHolder = PetPortrait.Holder({
		Size = UDim2.fromOffset(PORTRAIT, PORTRAIT),
		BackgroundColor3 = StudStyle.Shade(color, 0.18),
	}, nil)
	local kindLabel = label("Kind", { Size = UDim2.new(1, 0, 0, 24), TextSize = 22, TextTruncate = Enum.TextTruncate.AtEnd })
	local rarityLabel = label("Rarity", { Size = UDim2.new(1, 0, 0, 20), TextSize = 16, TextTruncate = Enum.TextTruncate.AtEnd })
	local whereLabel = label("Where", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextSize = 14,
		TextWrapped = true,
	})
	local header = create("Frame", {
		Name = "Header",
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, PORTRAIT),
		BackgroundTransparency = 1,
	}, {
		portraitHolder,
		create("Frame", {
			Name = "Names",
			Position = UDim2.fromOffset(PORTRAIT + 10, 4),
			Size = UDim2.new(1, -(PORTRAIT + 10), 1, -4),
			BackgroundTransparency = 1,
		}, {
			create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }),
			kindLabel,
			rarityLabel,
			whereLabel,
		}),
	})
	header.Parent = content

	-- name row (P3b)
	local nameBox = create("TextBox", {
		Name = "NameBox",
		Size = UDim2.new(1, -112, 1, 0),
		BackgroundColor3 = Color3.fromRGB(30, 30, 30),
		TextColor3 = Color3.new(1, 1, 1),
		PlaceholderColor3 = COLOR_DIM,
		Font = StudStyle.Font,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ClearTextOnFocus = false,
		Text = "",
	}, {
		create("UICorner", { CornerRadius = UDim.new(0, 6) }),
		create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
	})
	local nameButton = button("NameSave", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 104, 1, 0),
		TextSize = 14,
	}, 2)
	local nameRow = create("Frame", {
		Name = "NameRow",
		LayoutOrder = 2,
		Size = UDim2.new(1, -2, 0, 34),
		BackgroundTransparency = 1,
	}, { nameBox, nameButton })
	nameRow.Parent = content
	local nameNote = line("NameNote", 3, { TextSize = 12, Text = "" })
	nameNote.Parent = content
	local nameNoteShown = false -- while a result note shows, the hint waits until it lapses
	local nameNoteTimer = UiKit.Latest()

	local equipButton = button("Equip", {
		Size = UDim2.new(1, 0, 0, BRICK),
		TextSize = 16,
	}, 6)
	-- a field pet: Equip on the left half, "Remove from field" on the right (GardenRemotes.LiftPet, from anywhere)
	local liftButton = button("Lift", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0.5, -4, 0, BRICK),
		TextSize = 16,
		TextWrapped = true,
		BackgroundColor3 = COLOR_SELL_IDLE,
		Visible = false,
	}, 6)
	local actions = create("Frame", {
		Name = "Actions",
		LayoutOrder = 90,
		Size = UDim2.new(1, -2, 0, BRICK + 4),
		BackgroundTransparency = 1,
	}, { equipButton, liftButton })
	actions.Parent = content
	local messageLabel = line("Message", 91, { TextSize = 14, Text = "" })
	messageLabel.Parent = content
	-- U1: Sell is the last thing on the page, small and grey
	local moreLabel = line("More", 95, { TextSize = 13, TextColor3 = COLOR_DIM, Text = "" })
	moreLabel.Parent = content
	local sellButton = button("Sell", {
		Size = UDim2.fromOffset(150, BRICK),
		TextSize = 14,
	}, 2)
	local placeButton = button("PlaceOnField", {
		Position = UDim2.fromOffset(158, 0),
		Size = UDim2.new(1, -160, 0, BRICK),
		TextSize = 14,
		TextWrapped = true,
		BackgroundColor3 = COLOR_EQUIP,
		Visible = false,
	}, 2)
	create("Frame", {
		Name = "SellRow",
		LayoutOrder = 96,
		Size = UDim2.new(1, -2, 0, BRICK + 4),
		BackgroundTransparency = 1,
	}, { sellButton, placeButton }).Parent = content
	local placeHint = line("PlaceHint", 97, { TextSize = 14, Text = "", Visible = false })
	placeHint.Parent = content
	local function fieldHandGui(): Instance?
		return Players.LocalPlayer:FindFirstChildOfClass("PlayerGui") and Players.LocalPlayer.PlayerGui:FindFirstChild("FieldHandGui")
	end

	local cards = {}
	local heldCrops: { [string]: number } = {} -- GardenRemotes.State.field.items (E1a3)
	local fieldState = nil
	local function hasFieldSlot(owned): boolean
		if owned.field then
			return true
		end
		if not fieldState then
			return false
		end
		local used = 0
		for _ in fieldState.pets or {} do
			used += 1
		end
		return used < (fieldState.slots or 1)
	end
	local feedEvent: RemoteEvent? = nil
	local feedNote: { text: string, color: Color3 }? = nil
	local feedTimer = UiKit.Latest()
	local render: () -> boolean

	local function pet()
		local state = PetClient.State
		if not (currentUid and state and state.pets[currentUid]) then
			return nil, nil
		end
		for _, owned in PetClient.Inventory() do
			if owned.uid == currentUid then
				return owned, state.pets[currentUid]
			end
		end
		return nil, nil
	end

	local function message(text: string, colour: Color3)
		messageLabel.Text = text
		messageLabel.TextColor3 = colour
		messageTimer.After(3, function()
			messageLabel.Text = ""
		end)
	end

	local function setPortrait(owned)
		local key = owned.uid .. ":" .. owned.kind .. ":" .. owned.level
		if key == portraitKey then
			return
		end
		portraitKey = key
		if portrait then
			portrait:Destroy()
		end
		portrait = PetPortrait.Make(owned.kind, owned.level, owned.uid)
		if portrait then
			portrait.Parent = portraitHolder
		end
	end

	-- the portrait turns slowly while the page is open: the camera circles the model
	local function startSpin()
		if spin then
			return
		end
		spin = RunService.RenderStepped:Connect(function(dt)
			local frame = portrait
			local camera = frame and frame.CurrentCamera
			local model = frame and frame:FindFirstChildOfClass("Model")
			if not (camera and model) then
				return
			end
			local focus = model:GetBoundingBox().Position
			local offset = CFrame.Angles(0, dt * SPIN_SPEED, 0):VectorToWorldSpace(camera.CFrame.Position - focus)
			camera.CFrame = CFrame.lookAt(focus + offset, focus)
		end)
	end

	local function stopSpin()
		if spin then
			spin:Disconnect()
			spin = nil
		end
	end

	local function aptitudeCard(order: number, owned, stored, id: string)
		local level = PetConfig.AptitudeLevel(stored, id)
		local cap = PetConfig.AptitudeCap(owned.kind)
		local apt = card("Apt_" .. id, order, color)
		local trait = PetRow.ByTrait[id]
		local training = PetRow.TrainsWithYou(owned, id) -- U1: ▲, as the row's chip
		label("Name", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 22),
			TextSize = 18,
			TextColor3 = if trait then trait.color else COLOR_APT,
			TextTruncate = Enum.TextTruncate.AtEnd,
			RichText = true,
			Text = (if trait then trait.icon .. " " else "")
				.. Locale.T("petDetail.aptLevel", { name = Locale.T("pet.apt." .. id), level = level, cap = cap })
				.. (if training then string.format("  <font color='#%s'>▲</font>", COLOR_CARE:ToHex()) else ""),
		}).Parent = apt
		if training then
			create("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = COLOR_CARE, Thickness = 2, Parent = apt })
		end
		-- the first line says what the trait does with its effect in it (one number, bold); one bar: the way to the next level
		local scouting = id == "Scouting" -- E2c: a with-you aptitude, its XP counts medal finishes
		local guarding = id == "PestControl" -- E4b: chases crows off on the field
		line("Desc", 2, {
			RichText = true,
			TextColor3 = Color3.new(1, 1, 1),
			Text = Locale.T("petDetail.aptDesc." .. id, PetRow.EffectArgs(owned, stored, id)),
		}).Parent = apt
		if level >= cap then
			line("Xp", 4, { Text = Locale.T("petDetail.aptMax", { rarity = Locale.RarityName(owned.rarity.id) }) }).Parent = apt
		else
			-- "37% · 200 of 320 XP to go", in the XP the stage results name ("+50 pet XP"): Cuteness XP as stored, a work trait's
			-- field seconds as care XP (CareSecondsPerXp; an hour of field work = 100 XP)
			local xp, need
			if id == "Cuteness" then
				xp, need = math.floor(stored.Apt[id].XP or 0), PetConfig.CuteXpToNext(level) or 1
			else
				local rate = PetConfig.CareSecondsPerXp
				xp, need = math.floor((stored.Apt[id].XP or 0) / rate), math.ceil(PetConfig.AptitudeXpToNext(level) / rate)
			end
			local share = math.clamp(xp / math.max(need, 1), 0, 1)
			bar("Xp", 4, share, COLOR_XP, Locale.T("petDetail.xpBar", {
				pct = math.floor(share * 100),
				left = math.max(0, need - xp),
				need = need,
			})).Parent = apt
			-- how it trains: the field jobs by field work, Scouting by medal finishes, Cuteness only while it follows you
			local how = if id == "Cuteness" then nil
				elseif scouting then Locale.T("petDetail.scoutGrow")
				else Locale.T("petDetail.aptGrow")
			if how then
				line("Grow", 5, { Text = how }).Parent = apt
			end
			if training then
				line("Care", 5, { TextColor3 = COLOR_CARE, Text = Locale.T("petRow.chip.adventure") }).Parent = apt
			elseif not owned.equipped and (id == "Cuteness" or scouting) then
				line("Care", 5, { TextColor3 = COLOR_DIM, Text = Locale.T("petRow.chip.equip") }).Parent = apt
			end
		end
		if id == "Cuteness" then
			return apt
		end
		if scouting then
			line("Team", 7, { Text = Locale.T("petDetail.scoutMore") }).Parent = apt
		end
		if guarding and type(stored.Spec) == "string" then
			line("Spec", 7, { Text = Locale.T(if stored.Spec == "Crows" then "petDetail.guardSpec" else "petDetail.guardSpecLater", {
				critter = Locale.T("pet.critter." .. stored.Spec),
				mult = PetConfig.Guard.SpecMult,
			}) }).Parent = apt
		end
		if id == "Tending" or guarding then
			local shape = PetConfig.ReachShape(level)
			local squares = ({ 1, 5, 9 })[shape + 1]
			local reach = Locale.T(if guarding then "petDetail.guardReach" else "petDetail.reach", { count = squares })
			local nextBase = PetConfig.ReachBaseLevels[shape + 1]
			local nextLevel = nextBase and PetConfig.ToLevel(nextBase)
			if nextLevel and nextLevel <= cap then
				reach ..= " · " .. Locale.T("petDetail.reachNext", { count = ({ 1, 5, 9 })[shape + 2], level = nextLevel })
			end
			line("Reach", 6, { Text = reach }).Parent = apt
		end
		return apt
	end

	-- Care XP one crop gives the pet (FD: GardenConfig.CropFeedXp, 0 when it is worth < 1 XP) and how many it can still take: as many
	-- as reach the food limit (the last one may go past it).
	local function cropFeed(owned, crop): (number, number)
		local stored = PetClient.State and PetClient.State.pets[owned.uid]
		local each = if stored then GardenConfig.CropFeedXp(crop, stored) else 0
		return each, if each >= 1 then math.ceil(GardenConfig.XpToMax(stored) / each) else 0
	end

	local function feedCard(owned)
		local rows = {}
		if owned.food then -- no rows at the food limit; crops worth < 1 XP to this pet are left out
			for _, crop in CropConfig.Crops do
				if (heldCrops[crop.id] or 0) > 0 and cropFeed(owned, crop) >= 1 then
					table.insert(rows, crop)
				end
			end
		end
		if #rows == 0 and not feedNote then -- the result line stays while it shows (the pet may just have reached the max level)
			return nil
		end
		local feed = card("Feed", FEED_ORDER, color)
		label("Title", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 22),
			TextSize = 18,
			Text = Locale.T("petDetail.feed.title"),
		}).Parent = feed
		-- FD: crops train owned.food up to the food limit; past it the pet grows with you
		line("Care", 2, {
			Text = if owned.food
				then Locale.T("petDetail.care", { trait = Locale.T("pet.apt." .. owned.food), level = owned.foodLimit })
				else Locale.T("petDetail.careDone", { level = owned.foodLimit }),
			TextColor3 = if owned.food then COLOR_INFO else COLOR_OK,
		}).Parent = feed
		for index, crop in rows do
			local held = heldCrops[crop.id]
			local each, take = cropFeed(owned, crop)
			local all = math.min(held, take)
			local oneButton = button("One", {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, if all > 1 then -76 else 0, 0.5, 0),
				Size = UDim2.fromOffset(70, 32),
				BackgroundColor3 = COLOR_EQUIP,
				TextSize = 14,
				Text = Locale.T("petDetail.feed.one"),
			}, 2)
			local allButton = button("All", {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(70, 32),
				BackgroundColor3 = COLOR_EQUIP,
				TextSize = 14,
				Visible = all > 1,
				Text = Locale.T("petDetail.feed.all", { count = all }),
			}, 2)
			local text = create("Frame", {
				Name = "Text",
				Size = UDim2.new(1, if all > 1 then -152 else -76, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
			}, {
				create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }),
				line("Crop", 1, {
					TextSize = 15,
					TextColor3 = Color3.new(1, 1, 1),
					Font = StudStyle.Font,
					Text = Locale.T("petDetail.feed.crop", { icon = crop.icon, crop = Locale.CropName(crop), count = held }),
				}),
				line("Xp", 2, { TextSize = 12, TextColor3 = COLOR_XP, Text = Locale.T("petDetail.feed.xp", { xp = each }) }),
			})
			create("Frame", {
				Name = "Row_" .. crop.id,
				LayoutOrder = 2 + index,
				Size = UDim2.new(1, 0, 0, 36),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
			}, { text, oneButton, allButton }).Parent = feed
			local function send(count: number)
				if feedEvent then
					feedEvent:FireServer(owned.uid, crop.id, count)
				end
			end
			oneButton.Activated:Connect(function()
				send(1)
			end)
			allButton.Activated:Connect(function()
				send(all)
			end)
		end
		if feedNote then
			line("Note", 50, { TextSize = 13, TextColor3 = feedNote.color, Text = feedNote.text }).Parent = feed
		end
		return feed
	end

	local function feedResult(text: string, colour: Color3)
		feedNote = { text = text, color = colour }
		if currentUid then
			render()
		end
		feedTimer.After(4, function()
			feedNote = nil
			if currentUid then
				render()
			end
		end)
	end

	-- The name button and its hint for the text in the box (P3b): Save · free / Save · price / Remove, or greyed when there is
	-- nothing to save.
	local function updateName()
		local owned = pet()
		if not owned then
			return
		end
		nameBox.PlaceholderText = Locale.T("petDetail.name.placeholder")
		local clean = PetConfig.CleanName(nameBox.Text)
		local price = if owned.renamed then PetConfig.RenamePrice else 0
		local hint, hintColor = nil, COLOR_DIM
		if clean == nil then
			nameButton.Text = Locale.T("petDetail.name.save")
			nameButton.BackgroundColor3 = COLOR_LOCKED
			hint, hintColor = Locale.T("petDetail.reject.name", { max = PetConfig.NameMaxLength }), COLOR_ERROR
		elseif clean == (owned.name or "") then
			nameButton.Text = Locale.T("petDetail.name.save")
			nameButton.BackgroundColor3 = COLOR_LOCKED
			hint = if price > 0 then Locale.T("petDetail.name.priceNote", { price = price }) else Locale.T("petDetail.name.freeNote")
		elseif clean == "" then
			nameButton.Text = Locale.T("petDetail.name.clear")
			nameButton.BackgroundColor3 = COLOR_SELL_IDLE
			hint = Locale.T("petDetail.name.clearNote")
		else
			nameButton.Text = if price > 0 then Locale.T("petDetail.name.buy", { price = price }) else Locale.T("petDetail.name.free")
			nameButton.BackgroundColor3 = COLOR_EQUIP
			hint = if price > 0 then Locale.T("petDetail.name.priceNote", { price = price }) else Locale.T("petDetail.name.freeNote")
		end
		if not nameNoteShown then
			nameNote.Text = hint
			nameNote.TextColor3 = hintColor
		end
	end

	local function nameResult(text: string, colour: Color3)
		nameNoteShown = true
		nameNote.Text = text
		nameNote.TextColor3 = colour
		nameNoteTimer.After(4, function()
			nameNoteShown = false
			updateName()
		end)
	end

	function render()
		local owned, stored = pet()
		if not owned then
			return false
		end
		titleLabel.Text = Locale.PetName(owned.kind, owned.level, owned.name)
		setPortrait(owned)
		kindLabel.Text = Locale.PetKindName(owned.kind)
		kindLabel.TextColor3 = owned.rarity.color
		rarityLabel.Text = Locale.RarityName(owned.rarity.id) .. PetLook.TierStars(owned.level)
		rarityLabel.TextColor3 = owned.rarity.color
		whereLabel.Text = if owned.equipped
			then Locale.T("petDetail.where.equipped")
			elseif owned.field then Locale.T("petDetail.where.field")
			else Locale.T("petDetail.where.resting")
		whereLabel.TextColor3 = if owned.equipped then COLOR_EQUIPPED else COLOR_INFO

		for _, old in cards do
			old:Destroy()
		end
		table.clear(cards)
		-- P4: the trait cards for every player (Cuteness first); "no field job" only for players with the field; the Feed card follows them
		local order = TRAIT_ORDER
		for _, id in PetConfig.Aptitudes do
			if PetConfig.Shown[id] and PetConfig.AptitudeLevel(stored, id) > 0 then
				local apt = aptitudeCard(order, owned, stored, id)
				apt.Parent = content
				table.insert(cards, apt)
				order += 1
			end
		end
		if owned.tending == 0 and owned.guard == 0 then
			local none = line("NoJob", order, { TextColor3 = COLOR_DIM, Text = Locale.T("petDetail.noJob") })
			none.Parent = content
			table.insert(cards, none)
		end
		local feed = feedCard(owned)
		if feed then
			feed.Parent = content
			table.insert(cards, feed)
		end

		local busy = owned.field ~= nil
		equipButton.Size = if busy then UDim2.new(0.5, -4, 0, BRICK) else UDim2.new(1, 0, 0, BRICK)
		liftButton.Visible = busy
		liftButton.Text = Locale.T("petDetail.lift")
		equipButton.Text = Locale.T(if owned.equipped then "petDetail.unequip" else "petDetail.equip")
		equipButton.BackgroundColor3 = if busy then COLOR_LOCKED elseif owned.equipped then COLOR_SELL_IDLE else COLOR_EQUIP
		moreLabel.Text = Locale.T("petDetail.more")
		local sellArmed = ConfirmTap.IsArmed(sellKey()) -- the one confirm pattern (docs/GDD.md §7.10): orange on the first tap
		sellButton.Text = Locale.T(if sellArmed then "pets.sellSure" else "pets.sell", { price = owned.sellValue })
		sellButton.BackgroundColor3 = if sellArmed then ConfirmTap.COLOR else COLOR_LOCKED
		local hand = fieldHandGui()
		placeButton.Visible = hand ~= nil
			and hand:GetAttribute("HandShown") == true
			and (owned.tending > 0 or owned.guard > 0)
		placeButton.Text = Locale.T("petDetail.placeOnField")
		placeButton.BackgroundColor3 = if hasFieldSlot(owned) then COLOR_EQUIP else COLOR_LOCKED
		placeHint.Visible = placeButton.Visible
		placeHint.Text = Locale.T(if not hasFieldSlot(owned) then "field.petPicker.noSlot" elseif owned.equipped then "field.petPicker.equipped" elseif owned.field then "field.petPicker.move" else "field.petPicker.rest")
		updateName()
		return true
	end

	local api = {}

	function api.Resize(scale: number)
		local target = math.ceil(StudStyle.Sizes.Header / scale)
		local header = target
		titleLabel.Size = UDim2.new(1, 0, 0, header)
		backButton.Size = UDim2.fromOffset(target, target)
		closeButton.Size = UDim2.fromOffset(target, target)
		content.Position = UDim2.fromOffset(8, header + 6)
		content.Size = UDim2.new(1, -16, 1, -(header + 14))
	end

	function api.IsOpen(): boolean
		return currentUid ~= nil
	end

	-- A Frame lets clicks through to the buttons under it (and a button over them would show the hand cursor everywhere): while the
	-- page is open, the panel's own controls under it are hidden.
	local hidden: { GuiObject } = {}
	local function hideList()
		for _, child in panel:GetChildren() do
			if child ~= page and child:IsA("GuiObject") and child.Visible then
				child.Visible = false
				table.insert(hidden, child)
			end
		end
	end
	local function showList()
		for _, child in hidden do
			child.Visible = true
		end
		table.clear(hidden)
	end

	-- Reflow the underlying inventory without losing which controls must return after Back / Close.
	function api.Reflow(update)
		if currentUid then showList() end
		update()
		if currentUid then hideList() end
	end

	function api.Close()
		ConfirmTap.Disarm(sellKey())
		currentUid = nil
		page.Visible = false
		showList()
		stopSpin()
	end

	function api.Open(uid: string)
		ConfirmTap.Disarm(sellKey())
		currentUid = uid
		ConfirmTap.Disarm(sellKey())
		messageLabel.Text = ""
		portraitKey = nil
		nameNoteShown = false
		nameNoteTimer.Cancel()
		feedTimer.Cancel()
		feedNote = nil
		nameBox.Text = PetClient.NameOf(uid) or ""
		if render() then
			content.CanvasPosition = Vector2.zero
			if not page.Visible then
				hideList()
			end
			page.Visible = true
			startSpin()
		else
			api.Close()
		end
	end

	equipButton.Activated:Connect(function()
		local owned = pet()
		if not owned then
			return
		end
		if owned.field then
			message(Locale.T(REJECT_KEYS.field), COLOR_ERROR)
		elseif owned.equipped then
			remotes.Unequip:FireServer(owned.uid)
		elseif PetClient.State and #PetClient.State.equipped >= PetClient.State.slots then
			message(Locale.T(REJECT_KEYS.slots), COLOR_ERROR)
		else
			remotes.Equip:FireServer(owned.uid)
		end
	end)

	local liftEvent: RemoteEvent? = nil
	liftButton.Activated:Connect(function()
		local owned = pet()
		if owned and owned.field and liftEvent then
			liftEvent:FireServer(owned.uid) -- the field's toast answers; PetsChanged re-renders the page
		end
	end)

	placeButton.Activated:Connect(function()
		local owned = pet()
		local hand = fieldHandGui()
		if not (owned and hand) then
			return
		end
		if not hasFieldSlot(owned) then
			message(Locale.T("field.petPicker.noSlot"), COLOR_ERROR)
			return
		end
		api.Close()
		onClose() -- the whole Pets panel: the field is behind it
		hand:SetAttribute("HoldPet", owned.uid)
	end)

	sellButton.Activated:Connect(function()
		local owned = pet()
		if not owned then
			return
		end
		local reason = if owned.field then "field" elseif owned.equipped then "equipped" else nil
		if reason then
			message(Locale.Reject(reason, REJECT_KEYS), COLOR_ERROR)
			return
		end
		if ConfirmTap.Tap(sellKey(), function()
			if currentUid then
				render()
			end
		end) then
			remotes.SellPet:FireServer(owned.uid)
		end
		render()
	end)

	-- at most NameMaxLength characters in the box (the server checks again)
	nameBox:GetPropertyChangedSignal("Text"):Connect(function()
		local text = nameBox.Text
		local length = utf8.len(text)
		if length and length > PetConfig.NameMaxLength then
			nameBox.Text = string.sub(text, 1, (utf8.offset(text, PetConfig.NameMaxLength + 1) :: number) - 1)
			return
		end
		if currentUid then
			updateName()
		end
	end)

	local function saveName()
		local owned = pet()
		if not owned then
			return
		end
		local clean = PetConfig.CleanName(nameBox.Text)
		if clean == nil then
			nameResult(Locale.T("petDetail.reject.name", { max = PetConfig.NameMaxLength }), COLOR_ERROR)
			return
		end
		if clean == (owned.name or "") then
			return
		end
		local price = if clean ~= "" and owned.renamed then PetConfig.RenamePrice else 0
		if PetClient.Coins < price then
			nameResult(Locale.T("common.reject.coins"), COLOR_ERROR)
			return
		end
		nameResult(Locale.T("petDetail.name.checking"), COLOR_INFO)
		remotes.Rename:FireServer(owned.uid, clean)
	end
	nameButton.Activated:Connect(saveName)
	-- Enter in the box counts as a click on the Save button
	nameBox.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			saveName()
		end
	end)

	backButton.Activated:Connect(api.Close)
	closeButton.Activated:Connect(function()
		api.Close()
		onClose()
	end)

	PetClient.Changed:Connect(function()
		if currentUid and not render() then
			api.Close() -- sold (the Pets panel shows the sale)
		end
	end)
	PetClient.Result:Connect(function(action, ok, detail)
		if currentUid and action == "Rename" then
			if ok and type(detail) == "table" and detail.uid == currentUid then
				nameBox.Text = detail.name or ""
				nameResult(if detail.name then Locale.T("petDetail.name.done", { name = detail.name }) else Locale.T("petDetail.name.removed"), COLOR_OK)
			elseif not ok then
				nameResult(Locale.Reject(detail, RENAME_REJECT_KEYS, { max = PetConfig.NameMaxLength }), COLOR_ERROR)
			end
			return
		end
		if currentUid and not ok and (action == "Equip" or action == "Unequip" or action == "SellPet") then
			message(Locale.Reject(detail, REJECT_KEYS), COLOR_ERROR)
		end
	end)
	Locale.Changed:Connect(function()
		if currentUid then
			render()
		end
	end)
	task.spawn(function()
		-- the hand bar shows / hides while the page is open: "Place on field" follows
		local hand = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("FieldHandGui", 60)
		if hand then
			hand:GetAttributeChangedSignal("HandShown"):Connect(function()
				if currentUid then
					render()
				end
			end)
		end
	end)

	do
		task.spawn(function()
			local gardenRemotes = ReplicatedStorage:WaitForChild("GardenRemotes")
			feedEvent = gardenRemotes:WaitForChild("FeedCrop") :: RemoteEvent
			liftEvent = gardenRemotes:WaitForChild("LiftPet") :: RemoteEvent
			local gotState = false
			gardenRemotes:WaitForChild("State").OnClientEvent:Connect(function(state)
				gotState = true
				fieldState = type(state) == "table" and state.field or nil
				local items = type(state) == "table" and type(state.field) == "table" and state.field.items
				heldCrops = if type(items) == "table" then items else {}
				if currentUid then
					render()
				end
			end)
			gardenRemotes:WaitForChild("Result").OnClientEvent:Connect(function(action, ok, detail)
				if action ~= "FeedCrop" or not currentUid then
					return
				end
				if not ok then
					feedResult(Locale.Reject(detail, FEED_REJECT_KEYS), COLOR_ERROR)
					return
				end
				if type(detail) ~= "table" or detail.uid ~= currentUid then
					return
				end
				local crop = CropConfig.ById[detail.crop]
				local leveled = PetConfig.LastLevelUp(detail.trained)
				local args = {
					icon = if crop then crop.icon else "",
					count = detail.used,
					xp = detail.xp,
					trait = if leveled then Locale.T("pet.apt." .. leveled.id) else "",
					level = if leveled then leveled.level else detail.level,
				}
				feedResult(Locale.T(if leveled then "petDetail.feed.doneLevel" else "petDetail.feed.done", args), COLOR_OK)
			end)
			-- the State sent at join may have arrived before this listener; a request at the same moment as another script's can be
			-- dropped by the garden remotes' rate limit, so ask once more if nothing came
			local requestState = gardenRemotes:WaitForChild("RequestState")
			requestState:FireServer()
			task.delay(2, function()
				if not gotState then
					requestState:FireServer()
				end
			end)
		end)
	end

	return api
end

return PetDetail
