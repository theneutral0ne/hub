local Environment = getgenv and getgenv() or _G
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local TextService = game:GetService("TextService")
while not game:IsLoaded() or not Players.LocalPlayer or not Players.LocalPlayer:FindFirstChild("PlayerGui") do task.wait() end
local Player = Players.LocalPlayer
local Previous = Environment.PrimalEvolvedSuite
if Previous then
	Previous:Destroy()
end
local Suite = {
	Version = "2026-12-04.1",
	Flags = {},
	Settings = {Fov = 180, HeadChance = 40, HitChance = 100, HipAccuracy = true, AimRange = 1000, PlayersRange = 1500, DinosRange = 1500, ResourcesRange = 600, LootRange = 800, IgnoreTribe = true, AimPlayers = true, AimWild = true, AimTames = false, TameRange = 100, Seed = "Any compatible seed"},
	Connections = {}, Hooks = {}, Orders = {}, Predictions = {}, ShotCounts = {HipSent = 0, AdsSent = 0, HipRedirected = 0, AdsRedirected = 0, AimedHip = 0, BolaSent = 0, BolaRedirected = 0}, Entries = {}, Creatures = {}, PendingModels = {}, Virtual = {}, Native = {}, Controls = {}, Labels = {}, Failures = {}, Cooldowns = {}, ResourceTypes = {},
	Status = "Loading native systems", CombatStatus = "Combat off", TameStatus = "Native tame orders idle", InventoryStatus = "Inventory idle", Alert = "", Dead = false,
	SettingsFile = "primal-evolved-settings-" .. game.PlaceId .. "-" .. Player.UserId .. ".json"
}
Environment.PrimalEvolvedSuite = Suite
if type(readfile) == "function" then
	local Read, Source = pcall(readfile, Suite.SettingsFile)
	if Read then
		local Decoded, Saved = pcall(HttpService.JSONDecode, HttpService, Source)
		if Decoded and type(Saved) == "table" then
			for Key, Default in Suite.Settings do
				local Value = Saved[Key]
				if type(Value) == type(Default) and (type(Value) ~= "number" or Value == Value and math.abs(Value) < math.huge) then
					Suite.Settings[Key] = Value
				end
			end
			if type(Saved.ResourceTypes) == "table" then
				Suite.ResourceTypes = Saved.ResourceTypes
			end
		end
	end
end
for Key, Bounds in {Fov = {30, 600}, HeadChance = {0, 100}, HitChance = {0, 100}, AimRange = {25, 2000}, PlayersRange = {50, 5000}, DinosRange = {50, 5000}, ResourcesRange = {25, 2000}, LootRange = {25, 3000}, TameRange = {10, 500}} do
	Suite.Settings[Key] = math.clamp(Suite.Settings[Key], Bounds[1], Bounds[2])
end

function Suite.Save(Self)
	Self.SaveAt = nil
	if type(writefile) == "function" then
		local Saved = table.clone(Self.Settings)
		Saved.ResourceTypes = Self.ResourceTypes
		local Success, Failure = pcall(function() writefile(Self.SettingsFile, HttpService:JSONEncode(Saved)) end)
		Self.SettingsStatus = Success and "Settings saved; automation starts off" or "Settings save failed: " .. tostring(Failure)
	end
end

function Suite.Input(Self, Action, Down)
	if Self.Virtual[Action] == Down or not Self.Native.Input then
		return
	end
	if Self.Native.Input.virtualAction(Action, Down) then
		Self.Virtual[Action] = Down
	end
end

function Suite.Release(Self)
	for Action, Down in Self.Virtual do
		if Down then
			Self:Input(Action, false)
		end
	end
end

function Suite.RestoreInventory(Self)
	Self:Release()
	local Snapshot = Self.Native.Inventory and Self.Native.Inventory.snapshot()
	if Self.OpenedFor and Snapshot and Snapshot.ext and Snapshot.ext.id == Self.OpenedFor then
		pcall(Self.Native.Net.fire, "CloseContainer")
	end
	Self.OpenedFor = nil
	Self.InventoryRequest = nil
end

function Suite.Destroy(Self)
	if Self.Dead then return end
	Self.Dead = true
	Self:Save()
	Self:RestoreInventory()
	for _, Connection in Self.Connections do Connection:Disconnect() end
	for _, Hook in Self.Hooks do
		if Hook.Table[Hook.Key] == Hook.Wrapper then Hook.Table[Hook.Key] = Hook.Original end
	end
	for _, Entry in Self.Entries do
		if Entry.Highlight then Entry.Highlight:Destroy() end
		if Entry.Label then Entry.Label:Destroy() end
		if Entry.Bar then Entry.Bar:Destroy() end
		if Entry.TamingLabel then Entry.TamingLabel:Destroy() end
	end
	if Self.Library then Self.Library:Destroy() end
	if Self.Overlay then Self.Overlay:Destroy() end
	if Self.TamingOverlay then Self.TamingOverlay:Destroy() end
	if Environment.PrimalEvolvedSuite == Self then Environment.PrimalEvolvedSuite = nil end
end

function Suite.Character(Self)
	local Character = Player.Character
	local Root = Character and Character:FindFirstChild("HumanoidRootPart")
	local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
	if Root and Humanoid and Humanoid.Health > 0 and Player:GetAttribute("Dead") ~= true then return Character, Root, Humanoid end
end

function Suite.CanAct(Self, InventoryAllowed)
	local Character = Self:Character()
	local Status = Player:GetAttribute("Status")
	return not Self.Dead and Self.Ready and Character ~= nil and not GuiService.MenuIsOpen and not UserInputService:GetFocusedTextBox() and not (type(Status) == "string" and Status:find("Unconscious", 1, true)) and (InventoryAllowed or not Self.Native.Inventory.isOpen())
end

function Suite.Held(Self)
	local Snapshot = Self.Native.Inventory.snapshot()
	if Snapshot and Snapshot.c and Snapshot.active and Snapshot.active > 0 then
		for _, Row in Snapshot.c.hotbar or {} do
			if Row.s == Snapshot.active then return Self.Native.Items.get(Row.i), Row, Snapshot end
		end
	end
	return nil, nil, Snapshot
end

function Suite.Count(Self, Item, Container)
	local Snapshot = Self.Native.Inventory.snapshot()
	local Count = 0
	for _, Row in Snapshot and Snapshot.c and Snapshot.c[Container or "inv"] or {} do
		if Row.i == Item then Count += math.max(0, tonumber(Row.q) or 0) end
	end
	return Count
end

function Suite.Send(Self, Key, Delay, Name, ...)
	if Self.Dead or os.clock() < (Self.Cooldowns[Key] or 0) then return false end
	Self.Cooldowns[Key] = os.clock() + Delay
	Self.Native.Net.fire(Name, ...)
	return true
end

function Suite.Friendly(Self, Owner)
	local State = Self.Native.Tribes.state()
	local Viewer = Self.Native.Relations.viewerFrom(Player.UserId, Player:GetAttribute("BW_TribeId"), State)
	return Self.Native.Relations.isFriendly(Self.Native.Relations.relation(Viewer, Owner))
end

function Suite.Nearest(Self, Kind, Limit, Predicate)
	local _, Root = Self:Character()
	if not Root then return end
	local Best, BestPoint, Distance
	for _, Entry in Self.Entries do
		if Entry.Kind == Kind and Entry.Model.Parent and (not Predicate or Predicate(Entry)) then
			local Point = Self:Point(Entry, Root.Position)
			local Current = Point and (Point - Root.Position).Magnitude
			if Current and Current <= Limit and (not Distance or Current < Distance) then Best, BestPoint, Distance = Entry, Point, Current end
		end
	end
	return Best, BestPoint, Distance
end

function Suite.Transfer(Self, Container, Row, Destination, Quantity)
	local Snapshot = Self.Native.Inventory.snapshot()
	if Self.InventoryRequest or not Snapshot or not Snapshot.ext or Snapshot.ext.id ~= Self.OpenedFor then return false end
	Quantity = math.min(math.max(1, math.floor(Quantity)), Row.q)
	Self.InventoryRequest = {Container = Container, Destination = Destination, BeforeDestination = Self:Count(Row.i, Destination), Slot = Row.s, Item = Row.i, Quantity = Row.q, Revision = Snapshot.rev, Until = os.clock() + 5, External = Self.OpenedFor}
	Self.Native.Inventory.move(Container, Row.s, Destination, 0, Quantity)
	return true
end

function Suite.InventoryReady(Self)
	local Request = Self.InventoryRequest
	if not Request then return os.clock() >= (Self.InventoryBackoff or 0) end
	local Snapshot = Self.Native.Inventory.snapshot()
	local Remaining = 0
	for _, Row in Snapshot and Snapshot.c and Snapshot.c[Request.Container] or {} do
		if Row.s == Request.Slot and Row.i == Request.Item then Remaining = Row.q end
	end
	if Snapshot and Snapshot.ext and Snapshot.ext.id == Request.External and Snapshot.rev ~= Request.Revision and Remaining < Request.Quantity and Self:Count(Request.Item, Request.Destination) - Request.BeforeDestination == Request.Quantity - Remaining then
		Self.InventoryRequest = nil
		Self.InventoryStatus = "Inventory transfer confirmed"
		return true
	end
	if os.clock() > Request.Until then
		Self.InventoryRequest = nil
		Self.InventoryBackoff = os.clock() + 5
		Self.InventoryStatus = "Transfer not confirmed; backing off"
	end
	return false
end

function Suite.Track(Self, Object)
	if Self.Dead or Self.Entries[Object] or not Object.Parent then return end
	local Kind
	if Object:IsA("Model") and type(Object:GetAttribute("SurvivorUserId")) == "number" then
		Kind = "Players"
	elseif Object:IsA("Model") and type(Object:GetAttribute("CreatureId")) == "number" then
		Kind = "Dinos"
	elseif (Object:IsA("Model") or Object:IsA("BasePart")) and (type(Object:GetAttribute("NodeId")) == "number" or type(Object:GetAttribute("DecorRock")) == "string" or type(Object:GetAttribute("DecorTree")) == "string") then
		Kind = "Resources"
	elseif (Object:IsA("Model") or Object:IsA("BasePart")) and type(Object:GetAttribute("ContainerId")) == "number" then
		Kind = "Loot"
	end
	if Kind then
		local Entry = {Model = Object, Kind = Kind, Id = Object:GetAttribute("CreatureId") or Object:GetAttribute("SurvivorUserId") or Object:GetAttribute("NodeId") or Object:GetAttribute("ContainerId"), DecorKey = Object:GetAttribute("DecorTree") or Object:GetAttribute("DecorRock")}
		Self.Entries[Object] = Entry
		if Kind == "Dinos" then Self.Creatures[Entry.Id] = Entry end
	end
end

function Suite.Main(Self, Entry)
	local Model = Entry.Model
	if Model:IsA("BasePart") then return Model end
	return Model:FindFirstChild("Hitbox") or Model:FindFirstChild("HumanoidRootPart") or Model.PrimaryPart or Model:FindFirstChildWhichIsA("BasePart", true)
end

function Suite.Point(Self, Entry, From)
	local Part = Self:Main(Entry)
	if not Part then return end
	local Position = Part.CFrame:PointToObjectSpace(From)
	local Half = Part.Size / 2
	return Part.CFrame:PointToWorldSpace(Vector3.new(math.clamp(Position.X, -Half.X, Half.X), math.clamp(Position.Y, -Half.Y, Half.Y), math.clamp(Position.Z, -Half.Z, Half.Z)))
end

function Suite.Health(Self, Entry)
	if Entry.Kind == "Dinos" then
		local Health, Maximum = Self.Native.Health.byId(Entry.Id)
		if type(Health) == "number" and type(Maximum) == "number" then return Health, Maximum end
		local Tame = Self.Native.Tames.forCreature(Entry.Id)
		if Tame and type(Tame.hp) == "number" and type(Tame.mhp) == "number" then return Tame.hp, Tame.mhp end
	elseif Entry.Kind == "Players" then
		local Humanoid = Entry.Model:FindFirstChildOfClass("Humanoid")
		if Humanoid then return Humanoid.Health, Humanoid.MaxHealth end
	else
		local Health, Maximum = Entry.Model:GetAttribute("Health"), Entry.Model:GetAttribute("MaxHealth")
		if type(Health) == "number" and type(Maximum) == "number" then return Health, Maximum end
	end
end

function Suite.Hostile(Self, Entry, IncludeWild)
	local Model = Entry.Model
	if not Model.Parent or Model == Player.Character then return false end
	local State = Model:GetAttribute("State")
	if State == "Dead" or State == "Unconscious" then return false end
	local Health = Self:Health(Entry)
	if Health and Health <= 0 then return false end
	if Entry.Kind == "Players" then
		if Entry.Id == Player.UserId then return false end
		return not Self.Settings.IgnoreTribe or not Self:Friendly("p:" .. tostring(Entry.Id))
	end
	if Entry.Kind ~= "Dinos" then return false end
	local Owner = Model:GetAttribute("Owner")
	if Self:Friendly(Owner) then return false end
	if Owner == "w" or Owner == nil or Owner == "" then return IncludeWild end
	return true
end

function Suite.Visible(Self, Entry, Origin, Point)
	local Character = Player.Character
	local Ignore = {Character}
	for _, Name in {"BW_Projectiles", "BadWaveProjectiles"} do
		local Folder = workspace:FindFirstChild(Name)
		if Folder then table.insert(Ignore, Folder) end
	end
	local Ridden = Self.Creatures[Player:GetAttribute("RidingId")]
	if Ridden then table.insert(Ignore, Ridden.Model) end
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = Ignore
	Params.IgnoreWater = true
	local Hit = Self.Native.ArrowStick.raycast(Origin, Point - Origin, Params)
	if not Hit or Hit.Instance:IsDescendantOf(Entry.Model) then return true end
	if Entry.Kind == "Dinos" then
		local Rig = Self.Native.View.rigOf(Entry.Model)
		local Visual = Rig and (Rig.model or Rig.Model)
		if typeof(Visual) == "Instance" and Hit.Instance:IsDescendantOf(Visual) then return true end
	end
	return false
end

function Suite.TargetPoints(Self, Entry)
	local Part = Self:Main(Entry)
	if not Part then return {}, {} end
	local Heads, Bodies = {}, {}
	if Entry.Kind == "Players" then
		local Head = Entry.Model:FindFirstChild("Head")
		if Head and Head:IsA("BasePart") then table.insert(Heads, Head.Position) end
		for _, Name in {"UpperTorso", "Torso", "LowerTorso", "RightUpperArm", "LeftUpperArm", "RightUpperLeg", "LeftUpperLeg"} do
			local Limb = Entry.Model:FindFirstChild(Name)
			if Limb and Limb:IsA("BasePart") then table.insert(Bodies, Limb.Position) end
		end
	else
		local Zone = Self.Native.Headshots.creatureZone(Entry.Model:GetAttribute("Species"))
		if Zone then
			table.insert(Heads, Part.CFrame:PointToWorldSpace(Vector3.new(0, Part.Size.Y * (0.5 - Zone.Top * 0.5), Part.Size.Z * (-0.5 + Zone.Front * 0.5))))
		end
		table.insert(Bodies, Part.Position)
		table.insert(Bodies, Part.CFrame:PointToWorldSpace(Vector3.new(Part.Size.X * 0.2, 0, 0)))
		table.insert(Bodies, Part.CFrame:PointToWorldSpace(Vector3.new(-Part.Size.X * 0.2, 0, 0)))
	end
	if #Bodies == 0 then table.insert(Bodies, Part.Position) end
	return Heads, Bodies
end

function Suite.RemoveVisual(Self, Entry)
	for _, Name in {"Highlight", "Label", "Bar"} do
		if Entry[Name] then Entry[Name]:Destroy(); Entry[Name] = nil end
	end
end

function Suite.Render(Self)
	local Camera = workspace.CurrentCamera
	local _, Root = Self:Character()
	if not Camera or not Root then
		for _, Entry in Self.Entries do Self:RemoveVisual(Entry) end
		return
	end
	local Center = Camera.ViewportSize / 2
	Self.Circle.Position = UDim2.fromOffset(Center.X, Center.Y)
	Self.Circle.Size = UDim2.fromOffset(Self.Settings.Fov * 2, Self.Settings.Fov * 2)
	Self.Circle.Visible = Self.Flags.Silent == true
	if os.clock() >= (Self.NextRenderList or 0) then
		Self.NextRenderList = os.clock() + 0.3
		local Candidates = {}
		for Model, Entry in Self.Entries do
			local Part = Model.Parent and Self:Main(Entry)
			local Wild = Model:GetAttribute("Owner") == "w"
			local Enabled = Entry.Kind == "Dinos" and (Wild and Self.Flags.Wild or not Wild and Self.Flags.Tames) or Entry.Kind ~= "Dinos" and Self.Flags[Entry.Kind]
			local Distance = Part and (Part.Position - Root.Position).Magnitude or math.huge
			local OnScreen = false
			if Part then local _, Visible = Camera:WorldToViewportPoint(Part.Position); OnScreen = Visible end
			if Enabled and Part and Model ~= Player.Character and Distance <= (Self.Settings[Entry.Kind .. "Range"] or 800) and OnScreen then table.insert(Candidates, {Entry = Entry, Distance = Distance}) else Self:RemoveVisual(Entry) end
		end
		table.sort(Candidates, function(A, B) return A.Distance < B.Distance end)
		Self.RenderList = {}
		for Index, Candidate in Candidates do
			if Index <= 120 then table.insert(Self.RenderList, Candidate.Entry) else Self:RemoveVisual(Candidate.Entry) end
		end
	end
	for _, Entry in Self.RenderList or {} do
		local Model = Entry.Model
		if not Model.Parent then Self:RemoveVisual(Entry); Self.Entries[Model] = nil; continue end
		local Part = Self:Main(Entry)
		local Distance = Part and (Part.Position - Root.Position).Magnitude or math.huge
		local Owner = Model:GetAttribute("Owner")
		local Wild = Owner == "w" or Owner == nil or Owner == ""
		local Enabled = Self.Flags[Entry.Kind] == true
		if Entry.Kind == "Dinos" then Enabled = Wild and Self.Flags.Wild == true or not Wild and Self.Flags.Tames == true end
		local Health, Maximum = Self:Health(Entry)
		local Limit = Self.Settings[Entry.Kind .. "Range"] or 800
		local Dead = Model:GetAttribute("State") == "Dead" or Model:GetAttribute("Alive") == false or Health and Health <= 0 or Entry.DecorKey and Self.Native.Understory.isDepleted(Entry.DecorKey)
		if not Enabled or not Part or Model == Player.Character or Distance > Limit or Dead and Entry.Kind ~= "Loot" then Self:RemoveVisual(Entry); continue end
		local Screen, OnScreen = Camera:WorldToViewportPoint(Part.Position)
		if not OnScreen then Self:RemoveVisual(Entry); continue end
		local Adornee = Model
		if Entry.Kind == "Dinos" then
			local Rig = Self.Native.View.rigOf(Model)
			local Visual = Rig and (Rig.model or Rig.Model)
			if typeof(Visual) == "Instance" then Adornee = Visual end
		end
		if not Entry.Highlight then
			Entry.Highlight = Instance.new("Highlight")
			Entry.Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			Entry.Highlight.FillTransparency = 0.82
			Entry.Highlight.OutlineTransparency = 0.1
			Entry.Highlight.Parent = Self.Overlay
		end
		Entry.Highlight.Adornee = Adornee
		local Color = Self.AimEntry == Entry and Color3.fromRGB(255, 75, 75) or Color3.new(1, 1, 1)
		Entry.Highlight.FillColor, Entry.Highlight.OutlineColor = Color, Color
		if not Entry.Label then
			Entry.Label = Instance.new("BillboardGui")
			Entry.Label.AlwaysOnTop = true
			Entry.Label.Parent = Self.Overlay
			local Text = Instance.new("TextLabel")
			Text.Name = "Caption"
			Text.BackgroundTransparency = 1
			Text.Size = UDim2.fromScale(1, 1)
			Text.Font = Enum.Font.GothamMedium
			Text.TextColor3 = Color3.new(1, 1, 1)
			Text.TextStrokeTransparency = 0.35
			Text.Parent = Entry.Label
		end
		local Name = Model:GetAttribute("TameName")
		if type(Name) ~= "string" or Name == "" then Name = Model:GetAttribute("Title") or Model:GetAttribute("NodeType") or (Model:GetAttribute("DecorTree") and "Tree") or (Model:GetAttribute("DecorRock") and "Rock") or Model.Name end
		local Level = Model:GetAttribute("Level")
		local Text = tostring(Name) .. (Level and " · Lv " .. Level or "") .. string.format(" · %.0f studs", Distance)
		if Entry.Kind == "Players" then
			local Item = Model:GetAttribute("Item")
			local Definition = type(Item) == "string" and Self.Native.Items.get(Item)
			if Definition then Text ..= "\n" .. Definition.name end
		elseif Entry.Kind == "Dinos" then
			Text ..= "\n" .. tostring(Model:GetAttribute("State") or "") .. (Wild and " · Wild" or " · " .. tostring(Model:GetAttribute("OwnerName") or Owner))

		end
		local Size = math.floor(14 * math.clamp(1 / (1 + Distance / 1200), 0.68, 1))
		if Text ~= Entry.LastText or Size ~= Entry.LastSize then
			Entry.TextWidth = TextService:GetTextSize(Text, Size, Enum.Font.GothamMedium, Vector2.new(500, 100)).X + 12
			Entry.LastText, Entry.LastSize = Text, Size
		end
		Entry.Label.Adornee = Part
		Entry.Label.StudsOffsetWorldSpace = Vector3.new(0, -Part.Size.Y / 2 - 1.3, 0)
		local _, Breaks = Text:gsub("\n", "")
		Entry.Label.Size = UDim2.fromOffset(Entry.TextWidth, (Breaks + 1) * (Size + 3) + 4)
		Entry.Label.Caption.Text, Entry.Label.Caption.TextSize = Text, Size
		if Health and Maximum and Maximum > 0 and (Entry.Kind == "Players" or Entry.Kind == "Dinos") then
			if not Entry.Bar then
				Entry.Bar = Instance.new("Frame")
				Entry.Bar.BackgroundColor3 = Color3.new(0, 0, 0)
				Entry.Bar.BackgroundTransparency = 0.4
				Entry.Bar.BorderSizePixel = 0
				Entry.Bar.Parent = Self.Overlay
				local Fill = Instance.new("Frame")
				Fill.Name = "Fill"
				Fill.AnchorPoint = Vector2.new(0, 1)
				Fill.Position = UDim2.fromScale(0, 1)
				Fill.BackgroundTransparency = 0.25
				Fill.BorderSizePixel = 0
				Fill.Parent = Entry.Bar
			end
			local Height = Entry.Kind == "Players" and math.max(5, Model:GetExtentsSize().Y) or Part.Size.Y
			local Top = Camera:WorldToViewportPoint(Part.Position + Vector3.new(0, Height / 2, 0))
			local Bottom = Camera:WorldToViewportPoint(Part.Position - Vector3.new(0, Height / 2, 0))
			local Fraction = math.clamp(Health / Maximum, 0, 1)
			local Pixels = math.abs(Bottom.Y - Top.Y)
			Entry.Bar.Position = UDim2.fromOffset(Screen.X - Pixels * 0.28 - 7, math.min(Top.Y, Bottom.Y))
			Entry.Bar.Size = UDim2.fromOffset(4, Pixels)
			Entry.Bar.Fill.Size = UDim2.fromScale(1, Fraction)
			Entry.Bar.Fill.BackgroundColor3 = Color3.fromRGB(235, 70, 70):Lerp(Color3.fromRGB(75, 225, 115), Fraction)
		elseif Entry.Bar then Entry.Bar:Destroy(); Entry.Bar = nil end
	end
end

function Suite.Intercept(Self, Origin, Point, Velocity, Speed, Gravity, Drag, Lifetime)
	if Speed <= 0 then return end
	local function Required(Time)
		local Delta = Point + Velocity * Time - Origin
		if Drag <= 0.000001 then return Delta / Time - Gravity * (Time * 0.5) end
		local Terminal = Gravity / Drag
		return Terminal + (Delta - Terminal * Time) * (Drag / (1 - math.exp(-Drag * Time)))
	end
	local PreviousTime = 0.001
	local Maximum = math.min(Lifetime or 8, 12)
	if Maximum <= PreviousTime then return end
	for Index = 1, 80 do
		local Time = 0.001 + (Maximum - 0.001) * (Index / 80) ^ 1.5
		if Required(Time).Magnitude <= Speed then
			local Low, High = PreviousTime, Time
			for _ = 1, 20 do
				local Middle = (Low + High) / 2
				if Required(Middle).Magnitude > Speed then Low = Middle else High = Middle end
			end
			return Required(High).Unit, High
		end
		PreviousTime = Time
	end
end

function Suite.TargetVelocity(Self, Entry)
	if Entry.Kind ~= "Players" then return Entry.Velocity or Vector3.zero, "sampled" end
	local Part = Entry.Model:FindFirstChild("HumanoidRootPart") or Self:Main(Entry)
	if not Part then return Vector3.zero, "unloaded" end
	local Now = os.clock()
	if Entry.MotionPart ~= Part then
		Entry.MotionPart, Entry.MotionPoint, Entry.MotionAt, Entry.MotionVelocity = Part, Part.Position, Now, Vector3.zero
	else
		local Dt = Now - Entry.MotionAt
		if Dt >= 1 / 120 then
			local Delta = Part.Position - Entry.MotionPoint
			local Velocity = Delta / Dt
			Entry.MotionVelocity = Dt <= 0.25 and Delta.Magnitude < 40 and Velocity.Magnitude <= 250 and Velocity or Vector3.zero
			Entry.MotionPoint, Entry.MotionAt = Part.Position, Now
		end
	end
	local Velocity = Part.AssemblyLinearVelocity
	if not Part.Anchored and typeof(Velocity) == "Vector3" and Velocity.Magnitude >= 0.1 and Velocity.Magnitude <= 250 then return Velocity, "assembly" end
	return Entry.MotionVelocity, "position"
end

function Suite.AimCandidates(Self, Origin)
	local Camera = workspace.CurrentCamera
	if not Camera then return {} end
	local Center = Camera.ViewportSize / 2
	local Candidates = {}
	for _, Entry in Self.Entries do
		local Allowed = Entry.Kind == "Players" and Self.Settings.AimPlayers or Entry.Kind == "Dinos" and (Entry.Model:GetAttribute("Owner") == "w" and Self.Settings.AimWild or Entry.Model:GetAttribute("Owner") ~= "w" and Self.Settings.AimTames)
		local Part = Allowed and Self:Main(Entry)
		if Part and Self:Hostile(Entry, Self.Settings.AimWild) and (Part.Position - Origin).Magnitude <= Self.Settings.AimRange then
			local Screen, Visible = Camera:WorldToViewportPoint(Part.Position)
			local Distance = (Vector2.new(Screen.X, Screen.Y) - Center).Magnitude
			if Visible and Distance <= Self.Settings.Fov then table.insert(Candidates, {Entry = Entry, Cost = Distance}) end
		end
	end
	table.sort(Candidates, function(A, B) return A.Cost < B.Cost end)
	local Result = {}
	for Index = 1, math.min(#Candidates, 12) do table.insert(Result, Candidates[Index].Entry) end
	return Result
end

function Suite.BolaTarget(Self, Entry)
	local Config = Self.Native.Balance.Combat.Ranged.Bola
	local Subject = Entry.Kind == "Players" and Players:GetPlayerByUserId(Entry.Id) or Entry.Model
	local Until = Subject and Subject:GetAttribute("BolaUntil")
	if not Config.RebindWhileHeld and Subject and (Subject:GetAttribute("BolaHeld") == true or Subject:GetAttribute("Bola") == true or type(Until) == "number" and Until > workspace:GetServerTimeNow()) then return false end
	if Entry.Kind == "Players" then return true end
	local Definition = Self.Native.Creatures.get(Entry.Model:GetAttribute("Species"))
	if not Definition then return false end
	if Entry.Model:GetAttribute("Alpha") == true then Definition = table.clone(Definition); Definition.alpha = true end
	return Self.Native.Bola.canHoldCreature(Definition, Config.MaxTargetHeight)
end

function Suite.ShotSolution(Self, Origin, Definition, Charge, Shot, Delay)
	if not Self:CanAct() or not Self.Flags.Silent then return end
	if Shot and math.random(1, 100) > Self.Settings.HitChance then return end
	local IsBola = Definition.kind == "throw" and Definition.item == "item.bola"
	local HeadFirst = not IsBola and (not Shot or math.random(1, 100) <= Self.Settings.HeadChance)
	local Speed = IsBola and Self.Native.Bola.windSpeed(Charge or 1, Definition.speedMin, Definition.speedMax) or Self.Native.Projectile.launchSpeed(Charge or 1, Definition.speedMin or 0, Definition.speedMax or 0)
	local Gravity = Self.Native.RangedDefs.gravityFor(Definition)
	local Drag = Self.Native.RangedDefs.drag()
	for _, Entry in Self:AimCandidates(Origin) do
		if IsBola and not Self:BolaTarget(Entry) then continue end
		local Velocity, VelocitySource = Self:TargetVelocity(Entry)
		local Heads, Bodies = Self:TargetPoints(Entry)
		local Points = {}
		if HeadFirst then for _, Point in Heads do table.insert(Points, Point) end end
		local Offset = not IsBola and #Bodies > 0 and math.random(1, #Bodies) or 1
		for Index = 1, #Bodies do table.insert(Points, Bodies[(Index + Offset - 2) % #Bodies + 1]) end
		if not HeadFirst and not IsBola then for _, Point in Heads do table.insert(Points, Point) end end
		for _, Point in Points do
			if (Point - Origin).Magnitude > (Definition.maxRange or 1000) then continue end
			if not Self:Visible(Entry, Origin, Point) then continue end
			local Direction, Flight
			if Definition.hitscan then
				Direction, Flight = (Point - Origin).Unit, 0
			else
				Direction, Flight = Self:Intercept(Origin, Point + Velocity * (Delay or 0), Velocity, Speed, Gravity, Drag, Definition.lifetime)
			end
			if not Direction then continue end
			local Impact = Point + Velocity * (Flight + (Delay or 0))
			if (Impact - Origin).Magnitude > (Definition.maxRange or 2000) then continue end
			local Clear = true
			if Flight > 0 then
				local Previous = Origin
				for Index = 1, 12 do
					local Position = Self.Native.Projectile.position(Origin, Direction * Speed, Gravity, Drag, Flight * Index / 12)
					if (Position - Origin).Magnitude > (Definition.maxRange or 2000) or not Self:Visible(Entry, Previous, Position) then Clear = false; break end
					Previous = Position
				end
			end
			if Clear then return {Entry = Entry, Origin = Origin, Direction = Direction, Point = Impact, Velocity = Velocity, VelocitySource = VelocitySource, Speed = Speed, Flight = Flight, Bola = IsBola, Until = os.clock() + (IsBola and (Delay or 0) + 0.35 or 0.15)} end
		end
	end
end

function Suite.Redirect(Self, Name, Args)
	if Name ~= "FireGun" and Name ~= "Fire" and Name ~= "Throw" then return end
	Self.Shot = nil
	local Definition, Row, Snapshot = Self:Held()
	local Profile = Definition and Definition.ranged
	if not Profile or not Row or Snapshot.active ~= Args[1] or Name == "FireGun" and Profile.kind ~= "gun" or Name == "Fire" and Profile.kind ~= "fire" or Name == "Throw" and (Profile.kind ~= "throw" or Profile.item ~= "item.bola") then return end
	local Start = Name == "Fire" and 3 or 2
	local Sequence = Name == "Fire" and 10 or Name == "Throw" and 8 or 9
	local CameraIndex = Name == "Fire" and 12 or Name == "Throw" and 10 or 11
	if Args.n < Sequence then return end
	for Index = Start, Start + 5 do if type(Args[Index]) ~= "number" then return end end
	local Origin = Vector3.new(Args[Start], Args[Start + 1], Args[Start + 2])
	local OriginalDirection = Vector3.new(Args[Start + 3], Args[Start + 4], Args[Start + 5])
	local Charge = Name == "Fire" and Args[9] or 1
	local Delay = 0
	if Name == "Throw" then
		if (Profile.minWind or 0) > 0 then
			if type(Args[17]) ~= "number" then Self.CombatStatus = "Native bola retained: wind duration unavailable"; return end
			Charge = Self.Native.Bola.windCharge(Args[17], Profile.minWind, Profile.fullWind)
		end
		Delay = Self.Native.Timing.releaseDelay(Profile.item)
	end
	local Hip = Name == "FireGun" and Args[8] == false
	local Solution = Self:ShotSolution(Origin, Profile, Charge, true, Delay)
	Self.LastShot = {Weapon = Profile.item, Mode = Name == "Throw" and "Bola" or Name == "FireGun" and (Hip and "Hip-fire" or "ADS") or "Bow", Redirected = Solution ~= nil, Charge = Charge}
	if not Solution then Self.CombatStatus = "Native shot retained: no eligible trajectory or hit-chance miss"; return end
	local LaunchRay = Self.Native.RangedDefs.naturalFlight(Profile) or Solution.Bola and Self.Native.Balance.Combat.Ranged.Bola.CrosshairLine == true
	Args[Start + 3], Args[Start + 4], Args[Start + 5] = Solution.Direction.X, Solution.Direction.Y, Solution.Direction.Z
	if Args.n >= CameraIndex + 5 and type(Args[CameraIndex]) == "number" and type(Args[CameraIndex + 1]) == "number" and type(Args[CameraIndex + 2]) == "number" then
		local CameraPosition = Vector3.new(Args[CameraIndex], Args[CameraIndex + 1], Args[CameraIndex + 2])
		local AimPoint = Solution.Point
		if LaunchRay then AimPoint = Origin + Solution.Direction * (Solution.Point - Origin).Magnitude end
		local Delta = AimPoint - CameraPosition
		if Delta.Magnitude > 0.001 then
			local CameraDirection = Delta.Unit
			Args[CameraIndex + 3], Args[CameraIndex + 4], Args[CameraIndex + 5] = CameraDirection.X, CameraDirection.Y, CameraDirection.Z
			if Args.n >= CameraIndex + 6 then Args[CameraIndex + 6] = math.clamp(Delta.Magnitude, 0, 10000) end
		end
	end
	if Hip and Self.Settings.HipAccuracy and (Self.Native.Balance.Weapons or {}).AdsTolerance == true and type(Profile.adsSpread) == "number" then Args[8] = true; Self.ShotCounts.AimedHip += 1 end
	Solution.Id = Args[Sequence]
	Solution.Hitscan = Profile.hitscan
	Solution.OriginalDirection = OriginalDirection
	local AmmoIndex = Name == "Fire" and Args[2] or Name == "Throw" and 1 or Row.ma and Self.Native.RangedDefs.ammoIndex(Profile, Row.ma) or 1
	Solution.Visual = Profile.ammo[AmmoIndex] and Profile.ammo[AmmoIndex].visual
	if Name == "FireGun" then Solution.Spread = Self.Native.WeaponMath.spreadFor(Profile, Args[8]) end
	if not Solution.Hitscan then Self.Predictions[Solution.Id] = Solution end
	Self.Shot = Solution
	Self.AimEntry = Solution.Entry
	Self.Redirected = (Self.Redirected or 0) + 1
	if Name == "FireGun" then Self.ShotCounts[Hip and "HipRedirected" or "AdsRedirected"] += 1 elseif Name == "Throw" then Self.ShotCounts.BolaRedirected += 1 end
	Self.LastShot.Spread = Solution.Spread
	Self.LastShot.Flight = Solution.Flight
	Self.LastShot.Target = Solution.Entry.Id
	Self.LastShot.Kind = Solution.Entry.Kind
	Self.LastShot.Speed = Solution.Speed
	Self.LastShot.Velocity = {Solution.Velocity.X, Solution.Velocity.Y, Solution.Velocity.Z}
	Self.LastShot.VelocitySource = Solution.VelocitySource
	Self.LastShot.LaunchRay = LaunchRay == true
	Self.CombatStatus = "Silent " .. Self.LastShot.Mode .. " → " .. Solution.Entry.Model.Name
end

function Suite.Install(Self, Table, Key, Build)
	local Original = Table[Key]
	assert(type(Original) == "function", "Native function unavailable: " .. Key)
	local Wrapper = Build(Original)
	table.insert(Self.Hooks, {Table = Table, Key = Key, Original = Original, Wrapper = Wrapper})
	Table[Key] = Wrapper
end

function Suite.InstallCombat(Self)
	Self:Install(Self.Native.Net, "fire", function(Original)
		return function(Name, ...)
			if Self.Dead or Name ~= "Fire" and Name ~= "FireGun" and Name ~= "Throw" or not Self.Flags.Silent and not Self.Flags.TamingInfo then return Original(Name, ...) end
			local Args = table.pack(...)
			if Name == "FireGun" then Self.ShotCounts[Args[8] == false and "HipSent" or "AdsSent"] += 1 elseif Name == "Throw" then local Definition = Self:Held(); if Definition and Definition.ranged and Definition.ranged.item == "item.bola" then Self.ShotCounts.BolaSent += 1 end end
			if Self.Flags.Silent then
				local Success, Failure = pcall(Self.Redirect, Self, Name, Args)
				if not Success then Self.CombatStatus = "Aim integration: " .. tostring(Failure); Args = table.pack(...) end
			end
			local Results = table.pack(Original(Name, table.unpack(Args, 1, Args.n)))
			if Self.Flags.TamingInfo and Name ~= "Throw" then
				local Success, Failure = pcall(Self.RecordTranq, Self, Name, Args)
				if not Success then Self.Failures.TamingActivity = tostring(Failure) end
			end
			return table.unpack(Results, 1, Results.n)
		end
	end)
	Self:Install(Self.Native.ProjectileView, "predict", function(Original)
		return function(Id, Visual, Origin, Velocity, ...)
			local Shot = Self.Predictions[Id]
			if not Self.Dead and Self.Flags.Silent and Shot and Shot.Visual == Visual and os.clock() <= Shot.Until then
				if not Shot.Bola then Origin = Shot.Origin end
				Velocity = Shot.Direction * Shot.Speed
				Self.Predictions[Id] = nil
			end
			return Original(Id, Visual, Origin, Velocity, ...)
		end
	end)
	Self:Install(Self.Native.Camera, "shake", function(Original)
		return function(...)
			if not Self.Dead and Self.Flags.NoShake then return end
			return Original(...)
		end
	end)
	Self:Install(Self.Native.WeaponMath, "spreadDirs", function(Original)
		return function(Direction, Pellets, Spread, Seed, ...)
			local Shot = Self.Shot
			if not Self.Dead and Self.Flags.Silent and Shot and Shot.Hitscan and not Shot.TraceUsed and os.clock() <= Shot.Until and (Direction - Shot.OriginalDirection).Magnitude < 0.0001 then Direction = Shot.Direction; Spread = Shot.Spread or Spread; Shot.TraceUsed = true end
			return Original(Direction, Pellets, Spread, Seed, ...)
		end
	end)
end

function Suite.Attack(Self)
	if not Self:CanAct() or Player:GetAttribute("RidingId") ~= nil or os.clock() < (Self.NextSwing or 0) then return false end
	local Definition = Self:Held()
	local Weapon = Definition and Definition.weapon or Self.Native.Items.FISTS
	if Definition and not Definition.weapon then return false end
	local Character, Root = Self:Character()
	if Character:HasTag("UsingSkill") then return false end
	local Target, Point, Distance
	for _, Kind in {"Players", "Dinos"} do
		if Kind == "Players" and not Self.Flags.MeleePlayers or Kind == "Dinos" and not Self.Flags.MeleeDinos then continue end
		local Candidate, CandidatePoint, CandidateDistance = Self:Nearest(Kind, Weapon.reach, function(Entry) return Self:Hostile(Entry, true) end)
		if Candidate and (not Distance or CandidateDistance < Distance) then Target, Point, Distance = Candidate, CandidatePoint, CandidateDistance end
	end
	if not Target then return false end
	local Head = Character:FindFirstChild("Head") or Root
	local Delta = Point - Head.Position
	if Delta.Magnitude < 0.05 or not Self:Visible(Target, Head.Position, Point) then return false end
	local Direction = Delta.Unit
	local BodyAngle = math.deg(math.acos(math.clamp(Root.CFrame.LookVector:Dot(Direction), -1, 1)))
	if Distance > (Self.Native.Balance.Combat.CloseRange or 3) and BodyAngle > Self.Native.Balance.Combat.AimBodyMaxAngle then Self.CombatStatus = "Melee target outside native facing limit"; return false end
	Self.NextSwing = os.clock() + Weapon.swingInterval
	Self.Native.Net.fire("Strike", Target.Kind == "Players" and "survivor" or "creature", Target.Id, Direction.X, Direction.Y, Direction.Z, workspace:GetServerTimeNow())
	Self.CombatStatus = "Melee → " .. Target.Model.Name
	return true
end

function Suite.PickVisible(Self, Frame, Size)
	local Character, Root = Self:Character()
	if not Root then return false end
	local Head = Character:FindFirstChild("Head")
	local Origins, Ends = Self.Native.PickRules.sightRays(Root.Position, Head and Head.Position, Frame, Size)
	local Include = {workspace.Terrain}
	local Structures = workspace:FindFirstChild("BadWaveStructures")
	if Structures then table.insert(Include, Structures) end
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Include
	Params.FilterDescendantsInstances = Include
	Params.IgnoreWater = true
	for Index, Origin in Origins do
		local Delta = Ends[Index] - Origin
		if Delta.Magnitude < 0.05 or not workspace:Raycast(Origin, Delta, Params) then return true end
	end
	return false
end

function Suite.Harvest(Self)
	if not Self.Flags.Harvest or not Self:CanAct() or Player:GetAttribute("RidingId") ~= nil or os.clock() < (Self.NextSwing or 0) then return false end
	local Definition, Row = Self:Held()
	local Tool = Definition and Definition.tool or Self.Native.Items.HANDS
	if Definition and not Definition.tool then return false end
	if Row and type(Row.d) == "number" and Row.d <= 0 then Self.Status = "Harvest paused: tool broken"; return false end
	if Tool.key == "Chainsaw" then
		local Ready = Self.Native.Chainsaw.ready(Tool, Row.ma, Row.m, Self:Count(Tool.fuelItem, "inv") + Self:Count(Tool.fuelItem, "hotbar"))
		if not Ready then Self.Status = "Harvest paused: chainsaw needs gasoline"; return false end
	end
	local _, Root = Self:Character()
	local Reach = Self.Native.Balance.Harvest.Reach
	local Best, BestDistance, Pick, Key, Plant
	for _, Entry in Self.Entries do
		if Entry.Kind ~= "Resources" or not Entry.Model.Parent or Entry.Id == nil or Entry.Model:GetAttribute("Alive") == false then continue end
		local NodeType = Entry.Model:GetAttribute("NodeType")
		if next(Self.ResourceTypes) and not Self.ResourceTypes[NodeType] then continue end
		local IsPick = Self.Native.Harvest.PICK_TYPES[NodeType] and not (Self.Native.Harvest.SICKLE_TYPES[NodeType] and Tool.key == "MetalSickle")
		if not IsPick and not Self.Native.Harvest.yieldsAnything(NodeType, Tool.key) then continue end
		local Point = Self:Point(Entry, Root.Position)
		local Distance = Point and (Point - Root.Position).Magnitude
		if Distance and Distance <= (IsPick and Self.Native.Balance.Harvest.PickRadius or Reach) and (not BestDistance or Distance < BestDistance) and Self:Visible(Entry, Root.Position + Vector3.new(0, 1.5, 0), Point) then Best, BestDistance, Pick = Entry, Distance, IsPick end
	end
	for _, Item in Self.Native.Understory.minablesNear(Root.Position, Reach) do
		if not Self.Native.Understory.isDepleted(Item.key) and (not BestDistance or Item.dist < BestDistance) and (not next(Self.ResourceTypes) or Self.ResourceTypes.Rock) and Self.Native.Harvest.yieldsAnything("Rock", Tool.key) and Self:Visible({Model = Item.inst, Kind = "Resources"}, Root.Position + Vector3.new(0, 1.5, 0), Item.q) then Best, BestDistance, Key, Pick = nil, Item.dist, Item.key, false end
	end
	for _, Item in Self.Native.Understory.treesNear(Root.Position, Reach) do
		if not Self.Native.Understory.isDepleted(Item.key) and (not BestDistance or Item.dist < BestDistance) and (not next(Self.ResourceTypes) or Self.ResourceTypes.Tree) and Self.Native.Harvest.yieldsAnything("Tree", Tool.key) and Self:Visible({Model = Item.inst, Kind = "Resources"}, Root.Position + Vector3.new(0, 1.5, 0), Item.q) then Best, BestDistance, Key, Pick = nil, Item.dist, Item.key, false end
	end
	if not next(Self.ResourceTypes) or Self.ResourceTypes.Bush then
		local Decor = Self.Native.Balance.Harvest.DecorPick
		for _, Item in Self.Native.Understory.pickablesNear(Root.Position, Self.Native.Balance.Harvest.PickRadius, Decor.PlantRadius, Decor.PlantHeight) do
			if not Self.Native.Understory.isDepleted(Item.key) and (not BestDistance or Item.dist < BestDistance) and Self:PickVisible(CFrame.new(Item.g + Vector3.new(0, Decor.PlantHeight / 2, 0)), Vector3.new(Decor.PlantRadius * 2, Decor.PlantHeight, Decor.PlantRadius * 2)) then Best, Key, BestDistance, Plant, Pick = nil, nil, Item.dist, Item, true end
		end
	end
	if not Best and not Key and not Plant then return false end
	Self.NextSwing = os.clock() + (Pick and Self.Native.Items.HANDS.swingInterval or Tool.swingInterval)
	if Plant then
		Self.Native.Net.fire("DecorPick", Plant.cx, Plant.cz, Plant.li, Plant.n, Tool.key == "MetalSickle")
	elseif Key then
		local Name, Args = Self.Native.RegionRock.mineCall(Key)
		if Name then Self.Native.Net.fire(Name, table.unpack(Args)) end
	else
		Self.Native.Net.fire("Harvest", Best.Id, Pick == true)
	end
	Self.Status = "Harvesting with " .. Tool.key
	return true
end

function Suite.Open(Self, Entry, Id)
	if not Self:InventoryReady() then return end
	local Snapshot = Self.Native.Inventory.snapshot()
	if not Snapshot or not Id then return end
	if Snapshot.ext and Snapshot.ext.id == Id then Self.OpenedFor = Id; return Snapshot end
	if Self.Native.Inventory.isOpen() and Snapshot.ext and Snapshot.ext.id ~= Self.OpenedFor then Self.InventoryStatus = "Close the other inventory to resume"; return end
	local _, Root = Self:Character()
	local Point = Root and Self:Point(Entry, Root.Position)
	if not Point or (Point - Root.Position).Magnitude > Self.Native.Balance.Inventory.InteractReach then Self.InventoryStatus = "Move within inventory interaction range"; return end
	if Self:Send("OpenContainer", 2, "OpenContainer", Id) then Self.OpenedFor = Id; Self.InventoryStatus = "Waiting for container contents" end
end

function Suite.FindItem(Self, Predicate, Containers)
	local Snapshot = Self.Native.Inventory.snapshot()
	for _, Container in Containers or {"inv", "hotbar"} do
		for _, Row in Snapshot and Snapshot.c and Snapshot.c[Container] or {} do
			if Row.q > 0 and Predicate(Row, Self.Native.Items.get(Row.i)) then return Row, Container end
		end
	end
end

function Suite.Crops(Self)
	if not Self.Flags.Crops or not Self:CanAct(true) then return false end
	local Plot = Self:Nearest("Loot", Self.Native.Balance.Inventory.InteractReach, function(Entry) return Self.Native.Farm.isPlot(Entry.Model:GetAttribute("StructId")) and Self.Native.Tribes.isMine(Entry.Model:GetAttribute("Owner")) and os.clock() >= (Self.Cooldowns["Plot" .. Entry.Id] or 0) end)
	if not Plot then return false end
	local Model = Plot.Model
	local Snapshot = Self:Open(Plot, Model:GetAttribute("ContainerId"))
	if not Snapshot or not Self.Native.Farm.isPlot(Snapshot.ext.struct) then return true end
	local EmptyWater = Self:FindItem(function(Row) return Self.Native.Farm.isWaterContainer(Row.i) and (tonumber(Row.d) or 0) <= 0 end, {"ext"})
	if EmptyWater then Self:Transfer("ext", EmptyWater, "inv", 1); return true end
	local Crop = Self:FindItem(function(Row) return not Self.Native.Farm.isSeed(Row.i) and not Self.Native.Farm.isFertilizer(Row.i) and not Self.Native.Farm.isWaterContainer(Row.i) end, {"ext"})
	if Crop then Self:Transfer("ext", Crop, "inv", Crop.q); return true end
	if Model:GetAttribute("FarmSeed") == nil then
		local Seed, Container = Self:FindItem(function(Row) return Self.Native.Farm.fits(Model:GetAttribute("StructId"), Row.i) and (Self.Settings.Seed == "Any compatible seed" or Self.Settings.Seed == Row.i) end)
		if Seed then Self:Transfer(Container, Seed, "ext", 1); return true end
	end
	if (tonumber(Model:GetAttribute("FarmFert")) or 0) < 1000 and not Self:FindItem(function(Row) return Self.Native.Farm.isFertilizer(Row.i) end, {"ext"}) then
		local Fertilizer, Container = Self:FindItem(function(Row) return Self.Native.Farm.isFertilizer(Row.i) end)
		if Fertilizer then Self:Transfer(Container, Fertilizer, "ext", 1); return true end
	end
	if (tonumber(Model:GetAttribute("FarmWater")) or 0) < (tonumber(Model:GetAttribute("FarmWaterMax")) or 100) * 0.5 then
		local Water, Container = Self:FindItem(function(Row) return Self.Native.Farm.isWaterContainer(Row.i) and (tonumber(Row.d) or 0) > 0 end)
		if Water then Self:Transfer(Container, Water, "ext", 1); return true end
	end
	Self.Status = "Crop plot tended; growth remains native"
	Self.Cooldowns["Plot" .. Plot.Id] = os.clock() + 5
	Self:RestoreInventory()
	return true
end

function Suite.TameAction(Self, Action, Value)
	local Entry = Self.SelectedTame and Self.Creatures[Self.SelectedTame]
	if not Entry or not Entry.Model.Parent or not Self.Native.Tribes.isMine(Entry.Model:GetAttribute("Owner")) then Self.TameStatus = "Select one of your loaded tames"; return end
	local TameId = Entry.Model:GetAttribute("TameId")
	local _, Root = Self:Character()
	local Point = Root and Self:Point(Entry, Root.Position)
	if not TameId or not Point or (Point - Root.Position).Magnitude > Self.Native.Balance.Tames.ActionReach then Self.TameStatus = "Move within tame order range"; return end
	local Key = TameId .. ":" .. Action
	local Order = Self.Orders[Key] or {Entry = Entry, Id = TameId, Action = Action}
	Order.Value, Order.Until = Value, os.clock() + 6
	Self.Orders[Key] = Order
	Self:FlushOrders()
end

function Suite.FlushOrders(Self)
	if not Self:CanAct(true) then return end
	local _, Root = Self:Character()
	for Key, Order in Self.Orders do
		local Model = Order.Entry.Model
		local Point = Model.Parent and Self:Point(Order.Entry, Root.Position)
		if not Point or not Self.Native.Tribes.isMine(Model:GetAttribute("Owner")) or (Point - Root.Position).Magnitude > Self.Native.Balance.Tames.ActionReach or os.clock() > Order.Until then
			Self.Orders[Key] = nil
			Self.TameStatus = "Tame order not confirmed; native state retained"
			continue
		end
		local Mask = Model:GetAttribute("HarvestFilter") or 0
		local Expected = Order.Value
		if Order.Sent then Expected = Order.SentValue end
		local Confirmed = Order.Action == "autoFarm" and Self.Native.Filter.autoFarm(Mask, Model:GetAttribute("Species")) == Expected or Order.Action == "harvestFilter" and bit32.band(Mask, Self.Native.Filter.SWITCHES) == Expected
		if Order.Action == "feed" and Order.Before then Confirmed = Self:Count(Expected) + Self:Count(Expected, "hotbar") < Order.Before end
		if Confirmed then
			if Expected == Order.Value then Self.Orders[Key] = nil; Self.TameStatus = "Native tame order confirmed"; continue end
			Order.Sent, Order.SentValue = nil, nil
		end
		if not Order.Sent and os.clock() >= (Self.NextOrder or 0) then
			Order.Sent = true
			Order.SentValue = Order.Value
			if Order.Action == "feed" then Order.Before = Self:Count(Order.Value) + Self:Count(Order.Value, "hotbar") end
			Self.Native.Net.fire("TameAction", Order.Id, Order.Action, Order.Value)
			Self.NextOrder = os.clock() + 0.65
			Self.TameStatus = "Order sent; waiting for the native tame state"
		end
	end
end

function Suite.Utility(Self)
	if not Self:CanAct() then Self:Input("Sprint", false); return end
	local _, Root, Humanoid = Self:Character()
	Self:Input("Sprint", Self.Flags.Sprint == true and Humanoid.MoveDirection.Magnitude > 0.1 and Player:GetAttribute("RidingId") == nil)
	if Self.Flags.Pickup then
		local Bag = Self:Nearest("Loot", Self.Native.Balance.Inventory.InteractReach, function(Entry) return Entry.Model:GetAttribute("ContainerKind") == "bag" end)
		if Bag then Self:Send("Pickup", 1.5, "PickUpAllNearby", Bag.Id) end
	end
	local Entry = Self.SelectedTame and Self.Creatures[Self.SelectedTame]
	if Self.Flags.AutoMount and Player:GetAttribute("RidingId") == nil then
		Entry = Entry or Self:Nearest("Dinos", Self.Native.Balance.Riding.MountReach, function(Item) return Self.Native.Tribes.isMine(Item.Model:GetAttribute("Owner")) end)
		local Model = Entry and Entry.Model
		local Point = Entry and Self:Point(Entry, Root.Position)
		if Model and Point and (Point - Root.Position).Magnitude <= Self.Native.Balance.Riding.MountReach and Model:GetAttribute("Baby") ~= true and Model:GetAttribute("State") ~= "Dead" and Model:GetAttribute("State") ~= "Unconscious" and Model:GetAttribute("RiderId") == nil and Self.Native.RideDefs.mountable(Model:GetAttribute("Species"), Model:GetAttribute("Saddled") == true) then Self:Send("Mount", 3, "Mount", Entry.Id) end
	end
	if Self.Flags.MountAttack and Player:GetAttribute("RidingId") ~= nil then
		local Ridden = Self.Creatures[Player:GetAttribute("RidingId")]
		local Definition = Ridden and Self.Native.Creatures.get(Ridden.Model:GetAttribute("Species"))
		local Reach = Definition and Definition.attackReach
		local Target = Reach and Self:Nearest("Dinos", Reach, function(Item) return Self:Hostile(Item, true) end)
		if Target and os.clock() >= (Self.NextMountedInput or 0) and Self:Visible(Target, Root.Position, Self:Main(Target).Position) then
			Self:Input("MountPrimary", true)
			Self:Input("MountPrimary", false)
			Self.NextMountedInput = os.clock() + Self.Native.RideDefs.attackCooldown(Definition, Ridden.Model:GetAttribute("Stance"))
		end
	end
	if Self.Flags.FeedTame and Entry and Entry.Model:GetAttribute("State") ~= "Dead" then
		local Definition = Self.Native.Creatures.get(Entry.Model:GetAttribute("Species"))
		local Health, Maximum = Self:Health(Entry)
		if Definition and Health and Maximum and Health < Maximum * 0.8 then
			local Foods = Self.Native.Feed.foods(Definition, Entry.Model:GetAttribute("Baby") == true and 0.5 or 1)
			for _, Food in Foods do
				if Self:Count(Food.item) + Self:Count(Food.item, "hotbar") > 0 and os.clock() >= (Self.NextTameFeed or 0) then Self:TameAction("feed", Food.item); Self.NextTameFeed = os.clock() + 10; break end
			end
		end
	end
end

function Suite.Step(Self)
	if not Self.Ready or Self.Dead then return end
	local Now = os.clock()
	for Id, Shot in Self.Predictions do if Now > Shot.Until then Self.Predictions[Id] = nil end end
	local _, Root = Self:Character()
	if not Root then Self:RestoreInventory(); return end
	for Model, AddedAt in Self.PendingModels do
		Self:Track(Model)
		if Self.Entries[Model] or not Model.Parent or Now - AddedAt > 5 then Self.PendingModels[Model] = nil end
	end
	for _, Entry in Self.Entries do
		local Part = Entry.Model.Parent and Self:Main(Entry)
		if Part and Entry.Kind == "Dinos" then
			local Delta = Entry.LastPoint and Part.Position - Entry.LastPoint
			local Dt = Entry.LastAt and Now - Entry.LastAt
			if Delta and Dt and Dt > 0 and Delta.Magnitude < 40 then
				local Velocity = Delta / Dt
				Entry.Velocity = Velocity.Magnitude <= 250 and (Entry.Velocity or Velocity):Lerp(Velocity, 0.5) or Vector3.zero
			end
			Entry.LastPoint, Entry.LastAt = Part.Position, Now
		end
	end
	Self:InventoryReady()
	if not Self:CanAct(true) then Self:Release(); return end
	Self:FlushOrders()
	if Self.OpenedFor and not Self.Flags.Crops then Self:RestoreInventory() end
	if Self:Crops() then return end
	Self:Utility()
	if not Self:Attack() then Self:Harvest() end
	if Now >= (Self.NextPreview or 0) then
		Self.NextPreview = Now + 0.15
		Self.AimEntry = nil
		local Definition = Self:Held()
		if Self.Flags.Silent and Definition and Definition.ranged then
			if Definition.ranged.item == "item.bola" then
				local State = Self.Native.Ranged.state()
				local Profile = Definition.ranged
				local Charge = Self.Native.Bola.windCharge(State.windHeld or 0, Profile.minWind or 0, Profile.fullWind or 0)
				local Solution = Self:ShotSolution((Player.Character:FindFirstChild("Head") or Root).Position, Profile, Charge, false, Self.Native.Timing.releaseDelay(Profile.item))
				Self.AimEntry = Solution and Solution.Entry
			else
				local Candidates = Self:AimCandidates(Root.Position)
				Self.AimEntry = Candidates[1]
			end
		end
	end
end

function Suite.Duration(Self, Seconds)
	if type(Seconds) ~= "number" or Seconds ~= Seconds or Seconds == math.huge then return "unknown" end
	local Total = math.max(0, math.ceil(Seconds))
	return Total >= 60 and string.format("%dm %02ds", Total // 60, Total % 60) or string.format("%ds", Total)
end

function Suite.TamingData(Self, Entry)
	local Model = Entry.Model
	local State = Model:GetAttribute("State")
	local Species = Model:GetAttribute("Species")
	local Level = tonumber(Model:GetAttribute("Level"))
	local Current = Model:GetAttribute("Torpor")
	local Maximum = Model:GetAttribute("MaxTorpor")
	local Profile = Self.Native.TameMath.species(Species)
	local Progress = tonumber(Model:GetAttribute("TameProgress"))
	local Now = os.clock()
	local Data = {State = State, Profile = Profile, Level = Level, Foods = {}, Progress = Progress and math.clamp(Progress, 0, 1), Knockout = State == "Unconscious"}
	if type(Current) == "number" and Current == Current and Current >= 0 and type(Maximum) == "number" and Maximum > 0 and Maximum < math.huge then
		Current = math.min(Current, Maximum)
		Data.Torpor, Data.Maximum = Current, Maximum
		local Record = Entry.TorporSample
		if not Record or Record.State ~= State or Record.Maximum ~= Maximum or Record.Level ~= Level or Record.Species ~= Species then
			Record = {State = State, Maximum = Maximum, Level = Level, Species = Species, Value = Current, ChangedAt = Now}
			Entry.TorporSample = Record
		elseif math.abs(Current - Record.Value) > 0.0001 then
			local Direction = Current > Record.Value and 1 or -1
			if Direction == Record.Direction and Now > Record.RunAt and Now - Record.ChangedAt <= math.max(1.5, (Self.Native.Balance.Taming.TickInterval or 0.5) * 3) then
				Record.Rate = math.abs(Current - Record.RunValue) / (Now - Record.RunAt)
			else
				Record.RunAt, Record.RunValue, Record.Rate = Now, Current, nil
			end
			Record.Direction, Record.Value, Record.ChangedAt = Direction, Current, Now
		end
		local Fresh = Now - Record.ChangedAt <= math.max(1.5, (Self.Native.Balance.Taming.TickInterval or 0.5) * 3)
		Data.Rising = Fresh and Record.Direction == 1
		if Fresh and Record.Direction == 1 and Record.Rate then Data.GainRate = Record.Rate end
		if Data.Knockout then
			local Fraction = Level and Self.Native.CreatureMath.torporDepletionFraction(Species, Level, Maximum) or 0
			local Rate = Maximum * (Fraction > 0 and Fraction or Self.Native.Balance.Taming.TorporDecayFraction)
			if Rate > 0 then Data.BaseWake = Current / Rate end
			if Fresh and Record.Direction == -1 and Record.Rate then
				Data.Wake = Current / Record.Rate
				Data.WakeSource = "measured decay"
			elseif not Fresh or Record.Direction ~= 1 then
				Data.Wake, Data.WakeSource = Data.BaseWake, "native estimate; no active sedative assumed"
			end
		elseif Data.GainRate and Data.GainRate > 0 then
			Data.KnockoutIn = math.max(0, Maximum - Current) / Data.GainRate
		end
	end
	if not Profile or not Level or Level < 1 then return Data end
	local Required = Self.Native.TameMath.required(Profile, Level)
	local Remaining = Required * (1 - (Data.Progress or 0))
	local KnownProgress = State ~= "Unconscious" or Data.Progress ~= nil
	local FoodId = Model:GetAttribute("TameFood")
	local Active = Profile.byItem[FoodId]
	local EatIn = tonumber(Model:GetAttribute("TameEatIn"))
	local Eating = Data.Knockout and Active and EatIn and EatIn >= 0
	local Hunger = Eating and math.max(0, Active.food - EatIn * Profile.drain) or 0
	local Snapshot = Self.Native.Inventory.snapshot()
	local KnownStock = Snapshot and Snapshot.ext and Snapshot.ext.kind == "taming" and Snapshot.ext.creature == Entry.Id
	local Stock = {}
	if KnownStock then for _, Row in Snapshot.c.ext or {} do Stock[Row.i] = (Stock[Row.i] or 0) + Row.q end end
	for _, Food in Profile.foods do
		if Food.affinity <= 0 then continue end
		local Total = Self.Native.TameMath.tameTime(Profile, Level, Food.item)
		local Count = KnownProgress and math.max(0, math.ceil(Remaining / Food.affinity - 0.000000001)) or nil
		local Seconds
		if Count and Profile.method == "Knockout" and Profile.drain > 0 then
			local First = math.max(0, (Food.food - Hunger) / Profile.drain)
			if Eating and Food.item == Active.item then First = EatIn end
			Seconds = Count == 0 and 0 or First + (Count - 1) * Food.food / Profile.drain
		end
		local Definition = Self.Native.Items.get(Food.item)
		local Row = {Item = Food.item, Name = Definition and Definition.name or Food.item, Count = Count, Total = Total, Seconds = Seconds, Stored = KnownStock and (Stock[Food.item] or 0) or nil}
		table.insert(Data.Foods, Row)
		if Eating and Food.item == Active.item and KnownProgress then Data.ActiveFood, Data.Finish = Row, Seconds end
	end
	if Data.Knockout and Profile.method == "Knockout" then
		if Data.Progress == nil then
			Data.Comparison = "Waiting for replicated taming progress"
		elseif Data.Progress >= 1 then
			Data.Comparison = "Taming complete; waiting for ownership update"
		elseif EatIn == nil then
			Data.Comparison = "Waiting for the next-food countdown"
		elseif not Data.ActiveFood then
			Data.Comparison = type(FoodId) == "string" and FoodId ~= "" and EatIn >= 0 and "Current food missing from native profile" or "No accepted food detected; supply food to continue"
		elseif not Data.Wake then
			Data.Comparison = Data.Rising and "Wake deadline unknown while torpor is rising" or "Waiting for replicated torpor data"
		elseif Data.Finish >= Data.Wake then
			Data.Comparison = "Wake risk: estimated to wake before taming finishes"
		else
			Data.Comparison = "Estimated to finish " .. Self:Duration(Data.Wake - Data.Finish) .. " before wake if supplied"
		end
		if Data.ActiveFood and Data.ActiveFood.Stored ~= nil and Data.ActiveFood.Count > Data.ActiveFood.Stored then Data.Comparison ..= "\nFood shortfall: " .. (Data.ActiveFood.Count - Data.ActiveFood.Stored) .. " more " .. Data.ActiveFood.Name end
	end
	return Data
end


function Suite.TranqItem(Self, Index)
	local Definition, _, Snapshot = Self:Held()
	local Profile = Definition and Definition.ranged
	if not Profile or Profile.kind ~= "gun" and Profile.kind ~= "fire" then return end
	local State = Self.Native.Ranged.state()
	local Ammo = Profile.ammo[Index or State.ammo or 1]
	if Ammo and (Ammo.torporMult or 0) > 0 then return Profile, Ammo, State, Snapshot end
end

function Suite.NativeTranqTarget(Self)
	local Target = Self.Native.Interact.getTarget()
	local Entry = Target and Target.kind == "creature" and Self.Creatures[Target.id]
	if Entry and Entry.Model.Parent and Entry.Model:GetAttribute("Owner") == "w" and Entry.Model:GetAttribute("State") ~= "Dead" and (not Target.inst or Target.inst == Entry.Model) then return Entry end
end

function Suite.TranqFocus(Self)
	if not Self:CanAct() then return end
	local Profile, _, State = Self:TranqItem()
	if not Profile then return end
	if Self.Flags.Silent and Self.Settings.HitChance > 0 then
		local Character, Root = Self:Character()
		local Origin = (Character:FindFirstChild("Head") or Root).Position
		local Solution = Self:ShotSolution(Origin, Profile, State.drawing and State.charge or 1, false)
		if Solution then
			local Entry = Solution.Entry
			if Entry.Kind == "Dinos" and Entry.Model:GetAttribute("Owner") == "w" then return Entry end
			return
		end
	end
	local Entry = Self:NativeTranqTarget()
	if Entry and Entry.Model:GetAttribute("State") ~= "Unconscious" then return Entry end
end

function Suite.RecordTranq(Self, Name, Args)
	local Profile, Ammo, _, Snapshot = Self:TranqItem(Name == "Fire" and Args[2] or nil)
	if not Profile or Snapshot.active ~= Args[1] or Name == "FireGun" and Profile.kind ~= "gun" or Name == "Fire" and Profile.kind ~= "fire" then return end
	local Sequence = Name == "FireGun" and Args[9] or Args[10]
	local Shot = Self.Shot
	local Entry
	if Self.Flags.Silent and Shot and Shot.Id == Sequence and os.clock() <= Shot.Until then
		Entry = Shot.Entry
	else
		Entry = Self:NativeTranqTarget()
	end
	if Entry and Entry.Kind == "Dinos" and Entry.Model.Parent and Entry.Model:GetAttribute("Owner") == "w" and Entry.Model:GetAttribute("State") ~= "Dead" then
		Entry.TranqUntil = os.clock() + math.clamp((Profile.lifetime or 0) + (Ammo.delaySeconds or 0) + 3, 5, 20)
	end
end

function Suite.RemoveTamingVisual(Self, Entry)
	if Entry.TamingLabel then Entry.TamingLabel:Destroy(); Entry.TamingLabel = nil end
	Entry.TamingUi, Entry.TamingStats = nil, nil
end

function Suite.DrawTaming(Self, Entry, Part, Camera)
	local Data = Self:TamingData(Entry)
	Entry.TamingStats = Data
	local Library = Self.Library
	if not Entry.TamingLabel then
		Entry.TamingLabel = Library:Create("BillboardGui", {Name = "PrimalTamingESP", Parent = Self.TamingOverlay, Adornee = Part, AlwaysOnTop = true, Active = true, SizeOffset = Vector2.new(0, 0.5)})
		local Panel = Library:Create("Frame", {Parent = Entry.TamingLabel, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(18, 22, 30), BackgroundTransparency = 0.12, BorderSizePixel = 0})
		Library:Create("UICorner", {Parent = Panel, CornerRadius = UDim.new(0, 8)})
		local Ui = {}
		Entry.TamingUi = Ui
		Ui.Title = Library:Create("TextLabel", {Parent = Panel, Position = UDim2.fromOffset(10, 7), Size = UDim2.new(1, -20, 0, 20), BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left})
		Ui.Torpor = Library:Create("TextLabel", {Parent = Panel, Position = UDim2.fromOffset(10, 29), Size = UDim2.new(1, -20, 0, 18), BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Color3.fromRGB(202, 161, 255), TextXAlignment = Enum.TextXAlignment.Left})
		local Bar = Library:Create("Frame", {Parent = Panel, Position = UDim2.fromOffset(10, 51), Size = UDim2.new(1, -20, 0, 6), BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(55, 48, 68)})
		Ui.Fill = Library:Create("Frame", {Parent = Bar, Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(176, 111, 245)})
		Ui.Scroll = Library:Create("ScrollingFrame", {Parent = Panel, Position = UDim2.fromOffset(10, 64), Size = UDim2.new(1, -20, 1, -74), BackgroundTransparency = 1, BorderSizePixel = 0, Active = true, ScrollBarThickness = 4, ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.fromOffset(0, 0)})
		Ui.Timing = Library:Create("TextLabel", {Parent = Ui.Scroll, Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, -8, 0, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 11, TextScaled = false, TextWrapped = true, TextColor3 = Color3.fromRGB(227, 230, 236), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top})
		Ui.Foods = Library:Create("TextLabel", {Parent = Ui.Scroll, BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 0), Font = Enum.Font.GothamMedium, TextSize = 11, TextScaled = false, TextWrapped = true, TextColor3 = Color3.fromRGB(212, 218, 228), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top})
	end
	local Ui = Entry.TamingUi
	local Width = math.min(330, Camera.ViewportSize.X - 24)
	local Height = math.clamp(Camera.ViewportSize.Y * 0.45, 150, 300)
	local Frame, Size = Part.CFrame, Part.Size
	local HalfHeight = (math.abs(Frame.RightVector.Y) * Size.X + math.abs(Frame.UpVector.Y) * Size.Y + math.abs(Frame.LookVector.Y) * Size.Z) / 2
	Entry.TamingLabel.Adornee = Part
	Entry.TamingLabel.StudsOffsetWorldSpace = Vector3.new(0, HalfHeight + 1.25, 0)
	Entry.TamingLabel.Size = UDim2.fromOffset(Width, Height)
	Entry.TamingLabel.MaxDistance = Self.Settings.TameRange
	local Definition = Self.Native.Creatures.get(Entry.Model:GetAttribute("Species"))
	Ui.Title.Text = (Definition and Definition.name or Entry.Model.Name) .. " · Lv " .. tostring(Data.Level or "?")
	Ui.Torpor.Text = Data.Maximum and string.format("Torpor %.1f / %.1f · %.0f%%", Data.Torpor, Data.Maximum, Data.Torpor / Data.Maximum * 100) or "Torpor not replicated yet"
	Ui.Fill.Size = UDim2.fromScale(Data.Maximum and Data.Torpor / Data.Maximum or 0, 1)
	local Lines = {Entry.TamingReason}
	if Data.Knockout then
		table.insert(Lines, "Unconscious · tame " .. (Data.Progress and string.format("%.1f%%", Data.Progress * 100) or "unknown"))
		if Data.Wake then
			table.insert(Lines, "Wake ~" .. Self:Duration(Data.Wake) .. " (" .. Data.WakeSource .. ")")
		elseif Data.Rising then
			table.insert(Lines, "Torpor rising; wake pending. Decay-only ~" .. Self:Duration(Data.BaseWake))
		else
			table.insert(Lines, "Wake time unknown; waiting for torpor data")
		end
		if Data.ActiveFood then table.insert(Lines, "Finish ~" .. Self:Duration(Data.Finish) .. " with continued " .. Data.ActiveFood.Name) end
		table.insert(Lines, Data.Comparison or "Wake timing applies to knockout taming")
	elseif Data.Maximum then
		table.insert(Lines, Data.Torpor >= Data.Maximum and "KO threshold reached; awaiting unconscious state" or string.format("Awake · %.1f more torpor to knockout", Data.Maximum - Data.Torpor))
		if Data.KnockoutIn then table.insert(Lines, "Projected KO ~" .. Self:Duration(Data.KnockoutIn) .. " if current rise continues") else table.insert(Lines, "Pending tranq effects are not replicated") end
	end
	if Data.Profile and Data.Profile.method == "Passive" then table.insert(Lines, "Passive tame; knockout is not its taming method") end
	local Timing = table.concat(Lines, "\n")
	Ui.Timing.Text = Timing
	Ui.Timing.TextColor3 = Data.Comparison and Data.Comparison:find("Wake risk", 1, true) and Color3.fromRGB(255, 158, 125) or Color3.fromRGB(227, 230, 236)
	local Foods = {"Accepted foods · counts are alternatives:"}
	for _, Food in Data.Foods do
		local Text = Food.Name .. ": " .. (Food.Count and tostring(Food.Count) .. " remaining" or "remaining unknown") .. " (" .. Food.Total .. " total)"
		if Food.Seconds then Text ..= " · ~" .. Self:Duration(Food.Seconds) end
		table.insert(Foods, Text)
	end
	if #Data.Foods == 0 then table.insert(Foods, Data.Profile and "Waiting for level and food data" or "No standard taming-food profile") end
	table.insert(Foods, "Times assume food supply; pending sedative effects are unknown.")
	local Text = table.concat(Foods, "\n")
	if Text ~= Ui.LastFoodText or Timing ~= Ui.LastTiming or Width ~= Ui.LastWidth then
		Ui.LastFoodText, Ui.LastTiming, Ui.LastWidth = Text, Timing, Width
		local TimingSize = TextService:GetTextSize(Timing, 11, Enum.Font.GothamMedium, Vector2.new(Width - 28, 10000))
		local FoodSize = TextService:GetTextSize(Text, 11, Enum.Font.GothamMedium, Vector2.new(Width - 28, 10000))
		Ui.Timing.Size = UDim2.new(1, -8, 0, TimingSize.Y + 6)
		Ui.Foods.Text = Text
		Ui.Foods.Position = UDim2.fromOffset(0, TimingSize.Y + 16)
		Ui.Foods.Size = UDim2.new(1, -8, 0, FoodSize.Y + 8)
		Ui.Scroll.CanvasSize = UDim2.fromOffset(0, TimingSize.Y + FoodSize.Y + 24)
	end
end

function Suite.UpdateTamingEsp(Self)
	local Camera = workspace.CurrentCamera
	local _, Root = Self:Character()
	if not Self.Flags.TamingInfo or not Self.Ready or not Camera or not Root then
		for _, Entry in Self.Creatures do Self:RemoveTamingVisual(Entry) end
		return
	end
	local Focus = Self:TranqFocus()
	local Snapshot = Self.Native.Inventory.snapshot()
	local Container = Snapshot and Snapshot.ext
	for _, Entry in Self.Creatures do
		local Model = Entry.Model
		local State = Model:GetAttribute("State")
		if not Model.Parent or Model:GetAttribute("Owner") ~= "w" or State == "Dead" then
			Entry.TranqUntil, Entry.LocalTaming = nil, nil
			Self:RemoveTamingVisual(Entry)
			continue
		end
		local Recent = os.clock() <= (Entry.TranqUntil or 0)
		local Open = Container and Container.kind == "taming" and Container.creature == Entry.Id
		if State == "Unconscious" then
			if Recent or Open then Entry.LocalTaming = true end
		else
			Entry.LocalTaming = nil
		end
		local Tamer = Model:GetAttribute("Tamer")
		local Mine = Tamer == Player.Name or Tamer == Player.UserId or Tamer == tostring(Player.UserId)
		local Profile = Self.Native.TameMath.species(Model:GetAttribute("Species"))
		local Taming = Open or Entry.LocalTaming or Mine and type(Model:GetAttribute("TameProgress")) == "number" and (State == "Unconscious" or Profile and Profile.method == "Passive")
		Entry.TamingReason = Taming and "Actively taming" or Focus == Entry and "Tranq target" or Recent and "Recent tranq attempt" or nil
		local Part = Self:Main(Entry)
		local Visible = false
		if Part then local _, OnScreen = Camera:WorldToViewportPoint(Part.Position); Visible = OnScreen end
		if Entry.TamingReason and Part and Visible and (Part.Position - Root.Position).Magnitude <= Self.Settings.TameRange then
			Self:DrawTaming(Entry, Part, Camera)
		else
			Self:RemoveTamingVisual(Entry)
		end
	end
end

local Parts = {}
for Index = 1, 4 do
	Parts[Index] = game:HttpGet("https://raw.githubusercontent.com/theneutral0ne/wally-modified/305b055f1e18f140d82a8debe509c99d31423805/wally-modified-parts/part" .. Index .. ".lua")
end
local Source = table.concat(Parts, "\n")
Source = Source:gsub("(\n%s*)(UserInputService%.[%w]+:Connect%b())", "%1table.insert(Library.InternalConnections, %2)")
Source = Source:gsub("Library%.GlobalToggleConnection = UserInputService%.InputBegan:Connect%(function%(Key, Gpe%)", "Library.NativeToggleInput = function(Key, Gpe)", 1)
Source = Source:gsub("end%);%s*table%.insert%(Library%.InternalConnections, Library%.GlobalToggleConnection%);", "end;\nLibrary.GlobalToggleConnection = UserInputService.InputBegan:Connect(Library.NativeToggleInput);\ntable.insert(Library.InternalConnections, Library.GlobalToggleConnection);", 1)
Source = Source:gsub("if Key.KeyCode == Enum.KeyCode.RightControl then", "if Key.KeyCode == Enum.KeyCode.RightControl or Key.KeyCode == Enum.KeyCode.RightShift then", 1)
Source = Source:gsub("if %(not Gpe%) then", "if not Gpe and not UserInputService:GetFocusedTextBox() then", 1)
Source = Source:gsub("math%.max%(48, math%.floor%(%(Available / TabCount%) %+ 0%.5%)%)", "math.max(1, math.floor(Available / TabCount))", 1)
local Chunk, Failure = loadstring(Source, "PrimalWally")
assert(Chunk, Failure)
Suite.Library = Chunk()
local Library = Suite.Library
local Window = Library:CreateWindow("Primal Evolved", {itemspacing = 2, persistwindow = false, usehiddengui = true, togglestyle = "checkmark"})
Library.RootGui.Name = "PrimalEvolvedSuite"
Library.RootGui.ResetOnSpawn = false
Library.RootGui.DisplayOrder = 1000000
Library.RootGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
local Combat = Window:Tab("Combat")
local Esp = Window:Tab("ESP")
local Tames = Window:Tab("Tames")
local Utility = Window:Tab("Utility")
local Tabs = {Combat = Combat, ESP = Esp, Tames = Tames, Utility = Utility}
local Sliders = {}
for _, Row in {
	{"Silent", "Silent aim", "Combat"}, {"MeleePlayers", "Player melee aura", "Combat"}, {"MeleeDinos", "Dinosaur melee aura", "Combat"}, {"Harvest", "Harvest aura", "Combat"},
	{"Players", "Player ESP", "ESP"}, {"Wild", "Wild dinosaur ESP", "ESP"}, {"Tames", "Tamed dinosaur ESP", "ESP"}, {"Resources", "Resource ESP", "ESP"}, {"Loot", "Bags, corpses and containers ESP", "ESP"},
	{"TamingInfo", "Taming ESP", "Tames"}, {"FeedTame", "Feed selected injured tame", "Tames"}, {"AutoMount", "Auto mount", "Tames"}, {"MountAttack", "Mounted attack assistance", "Tames"}, {"Reminders", "Breeding and imprint reminders", "Tames"},
	{"Pickup", "Nearby dropped-bag pickup", "Utility"}, {"Crops", "Tend nearby owned crop plot", "Utility"}, {"Sprint", "Automatic native sprint", "Utility"}, {"NoShake", "Disable camera shake", "Utility"}
} do
	local Key, Label, Tab = table.unpack(Row)
	Suite.Flags[Key] = false
	Suite.Controls[Key] = Tabs[Tab]:Toggle(Label, {location = Suite.Flags, flag = Key, default = false}, function(Value)
		if not Value and Key == "Crops" then Suite:RestoreInventory() end
		if not Value and Key == "TamingInfo" then for _, Entry in Suite.Creatures do Suite:RemoveTamingVisual(Entry) end end
		if not Value and Key == "Sprint" then Suite:Input("Sprint", false) end
		if not Value and Key == "Silent" then Suite.Shot = nil; Suite.AimEntry = nil; table.clear(Suite.Predictions) end
	end)
end
for _, Row in {
	{"Fov", "Aim circle radius", 30, 600, "Combat"}, {"HeadChance", "Head targeting chance %", 0, 100, "Combat"}, {"HitChance", "Silent aim chance %", 0, 100, "Combat"}, {"AimRange", "Maximum aim range", 25, 2000, "Combat"},
	{"PlayersRange", "Player ESP distance", 50, 5000, "ESP"}, {"DinosRange", "Dinosaur ESP distance", 50, 5000, "ESP"}, {"ResourcesRange", "Resource ESP distance", 25, 2000, "ESP"}, {"LootRange", "Loot ESP distance", 25, 3000, "ESP"},
	{"TameRange", "Taming ESP range", 10, 500, "Tames"}
} do
	local Key, Label, Minimum, Maximum, Tab = table.unpack(Row)
	local Control = Tabs[Tab]:Slider(Label, {location = Suite.Settings, flag = Key, default = Suite.Settings[Key], min = Minimum, max = Maximum, precise = true, decimals = 0, step = 1}, function() Suite.SaveAt = os.clock() + 0.75 end)
	Suite.Controls[Key] = Control
	table.insert(Sliders, {Control = Control, Minimum = Minimum, Maximum = Maximum})
end
for _, Row in {{"HipAccuracy", "Hip-fire aimed accuracy"}, {"IgnoreTribe", "Ignore tribe and allies"}, {"AimPlayers", "Aim at players"}, {"AimWild", "Aim at wild dinosaurs"}, {"AimTames", "Aim at enemy tames"}} do
	local Key, Label = table.unpack(Row)
	Suite.Controls[Key] = Combat:Toggle(Label, {location = Suite.Settings, flag = Key, default = Suite.Settings[Key]}, function() Suite.SaveAt = os.clock() + 0.75 end)
end
Suite.Controls.Materials = Combat:MultiSelectList("Materials (empty means all)", {flag = "Materials", list = {"Tree", "Rock", "FlintRock", "Bush", "RiverRock", "MetalRock", "RichMetalRock", "SmallStone", "OilRock", "CrystalRock", "ObsidianRock", "PearlBed", "RareFlower", "RareMushroom", "FiberPlant", "SapBurl", "BeeHive", "BlackPearlClam", "MangroveTree", "BurntTree"}, default = Suite.ResourceTypes, sort = false, maxVisibleRows = 4}, function(Value)
	Suite.ResourceTypes = table.clone(Value)
	Suite.SaveAt = os.clock() + 0.75
end)
Suite.Controls.TameChoice = Tames:Dropdown("Owned tame", {flag = "OwnedTame", list = {"Select a loaded tame"}}, function(Value) Suite.SelectedTame = Suite.TameIds and Suite.TameIds[Value]; Suite.LastTameLabel = Value; table.clear(Suite.Orders) end)
Tames:Section("Native nearby gathering")
Suite.OrderState = {}
Suite.Controls.NativeFarm = Tames:Toggle("Native tame auto-gather", {location = Suite.OrderState, flag = "Auto", default = false}, function(Value) if not Suite.RefreshingOrders then Suite:TameAction("autoFarm", Value) end end)
Suite.Controls.NativeFarm:SetVisible(false)
for _, Resource in {"Metal", "Stone", "Flint", "Obsidian", "Crystal", "Wood", "Thatch", "Fiber", "Berries"} do
	Suite.Controls["Gather" .. Resource] = Tames:Toggle("Gather " .. Resource, {location = Suite.OrderState, flag = Resource, default = false}, function(Value)
		if Suite.RefreshingOrders then return end
		local Entry = Suite.SelectedTame and Suite.Creatures[Suite.SelectedTame]
		if Entry then
			local Pending = Suite.Orders[tostring(Entry.Model:GetAttribute("TameId")) .. ":harvestFilter"]
			local Mask = Pending and Pending.Value or Entry.Model:GetAttribute("HarvestFilter") or 0
			Suite:TameAction("harvestFilter", bit32.band(Suite.Native.Filter.with(Mask, Resource, Value), Suite.Native.Filter.SWITCHES))
		end
	end)
	Suite.Controls["Gather" .. Resource]:SetVisible(false)
end
Suite.Controls.Seed = Utility:Dropdown("Crop seed", {flag = "CropSeed", list = {"Any compatible seed"}}, function(Value) Suite.Settings.Seed = Value; Suite.SaveAt = os.clock() + 0.75 end)
Suite.Labels.Status = Combat:Label(Suite.Status, {height = 80, textSize = 11})
Suite.Labels.Taming = Tames:Label(Suite.TameStatus, {height = 100, textSize = 11})
Tames:Label("Taming ESP appears above your tranq targets, recent tranq attempts and active tames. It is independent of dinosaur ESP. Food counts and timers keep their stated assumptions.", {height = 90, textSize = 11})
Utility:Label("Settings save. Automation starts off. Gathering and crop tending operate within native interaction range.", {height = 65, textSize = 11})
Suite.Controls.Copy = Utility:Button("Copy diagnostics", function()
	local State = Suite.Native.Ranged and Suite.Native.Ranged.state() or {}
	local Details = {Held = State.held, AmmoKind = State.ammo, Rounds = State.rounds, Reloading = State.reloading, ReadyIn = State.readyIn, Busy = State.busy, Error = State.lastError, Stats = State.stats}
	local Message = "Primal Evolved " .. Suite.Version .. "\n" .. Suite.Status .. "\n" .. Suite.CombatStatus .. "\n" .. Suite.TameStatus .. "\nRedirected shots: " .. tostring(Suite.Redirected or 0) .. "\nShot modes: " .. HttpService:JSONEncode(Suite.ShotCounts) .. "\nLast shot: " .. HttpService:JSONEncode(Suite.LastShot or {}) .. "\nNative ranged: " .. HttpService:JSONEncode(Details) .. "\nFailures: " .. HttpService:JSONEncode(Suite.Failures)
	if setclipboard then setclipboard(Message) else print(Message) end
end)
Suite.Controls.Unload = Utility:Button("Unload", function() Suite:Destroy() end)
local Launcher = Library:Create("TextButton", {Name = "Launcher", Parent = Library.RootGui, Text = "PE", Size = UDim2.fromOffset(48, 44), Position = UDim2.new(1, -12, 0, 12), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = Library.Options.btncolor, TextColor3 = Library.Options.textcolor, Font = Library.Options.font, TextSize = 15})
table.insert(Suite.Connections, Launcher.Activated:Connect(function() Library.NativeToggleInput({KeyCode = Enum.KeyCode.RightControl}, false) end))
local Touch, Slider, Drag, Start, Origin
local function Slide(Input)
	local Track = Slider.Control.Root:FindFirstChild("Container", true)
	local Ratio = math.clamp((Input.Position.X - Track.AbsolutePosition.X - 42) / math.max(1, Track.AbsoluteSize.X - 42), 0, 1)
	Slider.Control:Set(Slider.Minimum + (Slider.Maximum - Slider.Minimum) * Ratio)
end
for _, Row in Sliders do
	table.insert(Suite.Connections, Row.Control.Root.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.Touch then Touch, Slider = Input, Row; Slide(Input) end
	end))
end
table.insert(Suite.Connections, Window.object.InputBegan:Connect(function(Input)
	if Input.UserInputType == Enum.UserInputType.Touch then Drag, Start, Origin = Input, Input.Position, Window.object.Position end
end))
table.insert(Suite.Connections, UserInputService.InputChanged:Connect(function(Input)
	if Input == Touch then Slide(Input) elseif Input == Drag then local Offset = Input.Position - Start; Window:SetPosition(Origin.X.Offset + Offset.X, Origin.Y.Offset + Offset.Y) end
end))
table.insert(Suite.Connections, UserInputService.InputEnded:Connect(function(Input)
	if Input == Touch then Touch, Slider = nil, nil end
	if Input == Drag then Drag = nil end
end))
table.insert(Suite.Connections, UserInputService.WindowFocusReleased:Connect(function() Touch, Slider, Drag = nil, nil, nil; Suite:Release() end))
Window:Center()
Suite.Overlay = Instance.new("ScreenGui")
Suite.Overlay.Name = "PrimalEvolvedOverlay"
Suite.Overlay.ResetOnSpawn = false
Suite.Overlay.IgnoreGuiInset = true
Suite.Overlay.DisplayOrder = 999999
Suite.Overlay.Parent = Library.RootGui.Parent
Suite.TamingOverlay = Instance.new("ScreenGui")
Suite.TamingOverlay.Name = "PrimalTamingESP"
Suite.TamingOverlay.ResetOnSpawn = false
Suite.TamingOverlay.IgnoreGuiInset = true
Suite.TamingOverlay.DisplayOrder = 999999
Suite.TamingOverlay.Parent = Player:FindFirstChild("PlayerGui")
Suite.Circle = Instance.new("Frame")
Suite.Circle.BackgroundTransparency = 1
Suite.Circle.AnchorPoint = Vector2.new(0.5, 0.5)
Suite.Circle.Visible = false
Suite.Circle.Parent = Suite.Overlay
local Round = Instance.new("UICorner")
Round.CornerRadius = UDim.new(1, 0)
Round.Parent = Suite.Circle
local Stroke = Instance.new("UIStroke")
Stroke.Color = Color3.fromRGB(235, 235, 235)
Stroke.Transparency = 0.25
Stroke.Thickness = 1
Stroke.Parent = Suite.Circle

function Suite.UpdateUi(Self)
	if Self.SaveAt and os.clock() >= Self.SaveAt then Self:Save() end
	Self.Labels.Status:Refresh(Self.Status .. "\n" .. Self.CombatStatus .. "\n" .. tostring(Self.InventoryStatus))
	Self.Labels.Taming:Refresh(Self.TameStatus .. "\n" .. Self.Alert)
	if not Self.Ready then return end
	Self:UpdateTamingEsp()
	if not Self.UiReady then
		Self.UiReady = true
		Self.Controls.Materials:Clear(false)
		Self.Controls.Materials:SetMany(Self.ResourceTypes, true, false)
		local Seeds = {"Any compatible seed"}
		for Key in Self.Native.Balance.Farming.Seeds do table.insert(Seeds, Key) end
		table.sort(Seeds)
		Self.Controls.Seed:Refresh(Seeds)
		Self.Settings.Seed = table.find(Seeds, Self.Settings.Seed) and Self.Settings.Seed or "Any compatible seed"
		Self.Controls.Seed:Set(Self.Settings.Seed, false)
	end
	local Entry = Self.SelectedTame and Self.Creatures[Self.SelectedTame]
	local Species = Entry and Entry.Model:GetAttribute("Species")
	local Supported = Species and Self.Native.Filter.row(Species) ~= nil or false
	Self.Controls.NativeFarm:SetVisible(Supported)
	Self.RefreshingOrders = true
	local OrderKey = Entry and tostring(Entry.Model:GetAttribute("TameId"))
	local PendingFarm = OrderKey and Self.Orders[OrderKey .. ":autoFarm"]
	local PendingFilter = OrderKey and Self.Orders[OrderKey .. ":harvestFilter"]
	if Supported then
		local Enabled = Self.Native.Filter.autoFarm(Entry.Model:GetAttribute("HarvestFilter"), Species)
		if PendingFarm then Enabled = PendingFarm.Value end
		Self.Controls.NativeFarm:Set(Enabled)
	end
	local Options = Supported and Self.Native.Filter.toggles(Species) or {}
	for _, Resource in {"Metal", "Stone", "Flint", "Obsidian", "Crystal", "Wood", "Thatch", "Fiber", "Berries"} do
		local Control = Self.Controls["Gather" .. Resource]
		Control:SetVisible(table.find(Options, Resource) ~= nil)
		if table.find(Options, Resource) then Control:Set(Self.Native.Filter.isOn(PendingFilter and PendingFilter.Value or Entry.Model:GetAttribute("HarvestFilter"), Resource)) end
	end
	Self.RefreshingOrders = false
	if os.clock() >= (Self.NextCatalog or 0) then
		Self.NextCatalog = os.clock() + 2
		local TameLabels, TameIds = {"Select a loaded tame"}, {}
		for _, Item in Self.Entries do
			if Item.Kind == "Dinos" and Item.Model.Parent then
				local Model = Item.Model
				if Self.Native.Tribes.isMine(Model:GetAttribute("Owner")) then
					local Name = Model:GetAttribute("TameName")
					local Label = (type(Name) == "string" and Name ~= "" and Name or Model.Name) .. " · Lv " .. tostring(Model:GetAttribute("Level") or "?") .. " · " .. Item.Id
					table.insert(TameLabels, Label); TameIds[Label] = Item.Id
				end
			end
		end
		table.sort(TameLabels)
		Self.TameIds = TameIds
		local TameKey = table.concat(TameLabels, "|")
		if Self.TameCatalog ~= TameKey then Self.TameCatalog = TameKey; Self.Controls.TameChoice:Refresh(TameLabels); Self.Controls.TameChoice:Set(TameIds[Self.LastTameLabel] and Self.LastTameLabel or "Select a loaded tame", false) end
		if Self.Flags.Reminders then
			Self.Alert = ""
			for _, Tame in Self.Native.Tames.list() do
				if Tame.care and Tame.care ~= "" and Tame.care ~= "none" then Self.Alert ..= tostring(Tame.name or Tame.species) .. " needs " .. tostring(Tame.care) .. "\n" end
				if Tame.female and not Tame.neutered and Tame.mating and (Tame.mateCd or 0) <= 0 then Self.Alert ..= tostring(Tame.name or Tame.species) .. " ready to breed\n" end
			end
		else Self.Alert = "" end
	end
end

table.insert(Suite.Connections, Player.CharacterRemoving:Connect(function() Suite:RestoreInventory(); for _, Entry in Suite.Creatures do Suite:RemoveTamingVisual(Entry) end; Suite.Shot = nil; table.clear(Suite.Predictions) end))
table.insert(Suite.Connections, Player.OnTeleport:Connect(function(State) if State == Enum.TeleportState.Started then Suite:Save(); Suite:RestoreInventory() end end))
local NextRender, NextUi = 0, 0
table.insert(Suite.Connections, RunService.RenderStepped:Connect(function()
	if Suite.Dead or not Suite.Ready or os.clock() < NextRender then return end
	NextRender = os.clock() + 1 / 30
	local Success, Failure = pcall(function()
		if Suite.Flags.Silent and Suite.Settings.AimPlayers then
			for _, Entry in Suite.Entries do
				if Entry.Kind == "Players" and Entry.Model.Parent then
					Suite:TargetVelocity(Entry)
				end
			end
		end
		Suite:Render()
	end)
	if not Success then Suite.Failures.Render = tostring(Failure) end
end))
table.insert(Suite.Connections, RunService.Heartbeat:Connect(function()
	if Suite.Dead or os.clock() < NextUi then return end
	NextUi = os.clock() + 0.25
	local Success, Failure = pcall(Suite.UpdateUi, Suite)
	if not Success then Suite.Failures.Ui = tostring(Failure) end
end))
task.spawn(function()
	if setthreadidentity then setthreadidentity(2) end
	local Success, Failure = pcall(function()
		local BadWave = ReplicatedStorage:WaitForChild("BadWave", 30)
		assert(BadWave, "BadWave modules have not loaded")
		local Shared = BadWave:WaitForChild("Shared", 30)
		local Client = BadWave:WaitForChild("Client", 30)
		assert(Shared and Client, "Shared/client modules have not loaded")
		for Key, Name in {Net = "Net", Balance = "Config/Balance", Items = "ItemDefs", Harvest = "HarvestMath", Projectile = "ProjectileMath", RangedDefs = "RangedDefs", WeaponMath = "WeaponMath", RegionRock = "RegionRock", Relations = "EnemyTameRules", Bola = "BolaRules", Timing = "SurvivorActTiming", TameMath = "TameMath", CreatureMath = "CreatureMath", RideDefs = "RideDefs", Filter = "HarvestFilter", Farm = "FarmMath", Creatures = "CreatureDefs", Headshots = "HeadshotRules", Chainsaw = "ChainsawMath", ArrowStick = "ArrowStick", Feed = "TameFeedRules", PickRules = "PickRules"} do
			if Suite.Dead then return end
			local Module = Shared
			for Segment in Name:gmatch("[^/]+") do Module = Module:WaitForChild(Segment, 30); assert(Module, "Missing native module " .. Name) end
			Suite.Native[Key] = require(Module)
		end
		for Key, Name in {Inventory = "InventoryUI", Health = "CreatureHealth", View = "CreatureView", Tames = "TameStore", Tribes = "TribeStore", Understory = "Understory", Input = "InputMap", Ranged = "RangedController", ProjectileView = "ProjectileView", Camera = "CameraController", Interact = "InteractController"} do
			if Suite.Dead then return end
			local Module = Client:WaitForChild(Name, 30)
			assert(Module, "Missing native client module " .. Name)
			Suite.Native[Key] = require(Module)
		end
		if Suite.Dead then return end
		local Selected = {}
		for Key, Value in Suite.ResourceTypes do if Value == true and table.find(Suite.Native.Harvest.NODE_TYPES, Key) then Selected[Key] = true end end
		Suite.ResourceTypes = Selected
		Suite:InstallCombat()
		table.insert(Suite.Connections, workspace.DescendantAdded:Connect(function(Object)
			if Object:IsA("Model") or Object:IsA("BasePart") and (Object:GetAttribute("NodeId") or Object:GetAttribute("ContainerId") or Object:GetAttribute("DecorTree") or Object:GetAttribute("DecorRock")) then Suite:Track(Object); if not Suite.Entries[Object] then Suite.PendingModels[Object] = os.clock() end end
		end))
		table.insert(Suite.Connections, workspace.DescendantRemoving:Connect(function(Object)
			local Entry = Suite.Entries[Object]
			if Entry then Suite:RemoveVisual(Entry); Suite:RemoveTamingVisual(Entry); Suite.Entries[Object] = nil; if Suite.Creatures[Entry.Id] == Entry then Suite.Creatures[Entry.Id] = nil end end
			Suite.PendingModels[Object] = nil
		end))
		for Index, Object in workspace:GetDescendants() do
			if Suite.Dead then return end
			Suite:Track(Object)
			if Index % 600 == 0 then task.wait() end
		end
		Suite.Ready = true
		Suite.Status = "Native systems ready"
	end)
	if not Success and not Suite.Dead then
		Suite.Status = "Initialization: " .. tostring(Failure)
		Suite.Failures.Initialize = tostring(Failure)
	end
end)
task.spawn(function()
	if setthreadidentity then setthreadidentity(2) end
	while not Suite.Dead do
		local Success, Failure = pcall(Suite.Step, Suite)
		if not Success then Suite.Failures.Worker = tostring(Failure); Suite.Status = "Automation paused: " .. tostring(Failure); Suite:Release() end
		task.wait(0.15)
	end
end)
