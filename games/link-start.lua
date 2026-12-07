local Environment = getgenv and getgenv() or _G
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
while not game:IsLoaded() or not Players.LocalPlayer or not Players.LocalPlayer:FindFirstChild("PlayerGui") do task.wait() end
local Player = Players.LocalPlayer
local Previous = Environment.LinkStartSuite
if Previous then Previous:Destroy() end
local Suite = {
	Version = "2026-12-07.3", Flags = {}, Native = {}, Remotes = {}, Bindings = {}, Controllers = {}, Connections = {}, Hooks = {}, Controls = {}, Labels = {}, Nodes = {}, Npcs = {}, Stations = {}, Routes = {}, RecipeChoices = {}, QuestChoices = {}, Failures = {}, Backoff = {}, Threats = {}, Visuals = {}, Counts = {Attacks = 0, Strikes = 0, Gathered = 0, Caught = 0, Crafted = 0, Redirected = 0},
	Settings = {Quest = "Automatic", BossQuests = false, Resources = {}, CraftSkill = "Smithing", Recipe = "Select a recipe", Batch = 1, Fov = 180, HeadChance = 40, HitChance = 100, AimRange = 300, AimPlayers = false, AimMobs = true, IgnoreParty = true, EspRange = 600, RepairAt = 20, HealAt = 35, TravelRange = 1500, TravelSpeed = 20, AutoFuel = true},
	Status = "Loading native systems", CombatStatus = "Combat off", WorkStatus = "Work off", DiscoveryStatus = "Waiting for controllers", Dead = false,
	SettingsFile = "link-start-settings-" .. game.PlaceId .. "-" .. Player.UserId .. ".json", RoutesFile = "link-start-routes-" .. game.PlaceId .. ".json"
}
Environment.LinkStartSuite = Suite
if type(readfile) == "function" then
	local Success, Text = pcall(readfile, Suite.SettingsFile)
	if Success then
		local Parsed, Saved = pcall(HttpService.JSONDecode, HttpService, Text)
		if Parsed and type(Saved) == "table" then
			for Key, Default in Suite.Settings do
				local Value = Saved[Key]
				if type(Value) == type(Default) and (type(Value) ~= "number" or Value == Value and math.abs(Value) < math.huge) then Suite.Settings[Key] = Value end
			end
		end
	end
end
for Key, Bounds in {Batch = {1, 10}, Fov = {30, 500}, HeadChance = {0, 100}, HitChance = {0, 100}, AimRange = {10, 600}, EspRange = {50, 3000}, RepairAt = {1, 90}, HealAt = {5, 90}, TravelRange = {100, 5000}, TravelSpeed = {5, 30}} do Suite.Settings[Key] = math.clamp(Suite.Settings[Key], Bounds[1], Bounds[2]) end

function Suite.Save(Self)
	Self.SaveAt = nil
	if type(writefile) ~= "function" then return end
	local Success, Failure = pcall(writefile, Self.SettingsFile, HttpService:JSONEncode(Self.Settings))
	if not Success then Self.Failures.Save = tostring(Failure) end
end

function Suite.Character(Self)
	local Character = Player.Character
	local Root = Character and Character:FindFirstChild("HumanoidRootPart")
	local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
	if Root and Humanoid and Humanoid.Health > 0 then return Character, Root, Humanoid end
end

function Suite.CanAct(Self)
	local Character = Self:Character()
	return Character ~= nil and Player:GetAttribute("InWorld") == true and Player:GetAttribute("DataStatus") ~= "Loading" and Player:GetAttribute("Creating") ~= true and Player:GetAttribute("IntroPlaying") ~= true and Player:GetAttribute("Riding") == nil and not Self.Dead
end

function Suite.GroundAt(Self, Point)
	local Floor = workspace:FindFirstChild("Floor" .. Self.Native.Floor.here() .. "Parts")
	local Ground = Floor and Floor:FindFirstChild("Ground")
	local Terrain = workspace:FindFirstChildOfClass("Terrain")
	if not Ground and not Terrain then return end
	if not Self.GroundParams or Self.GroundRoot ~= Ground or Self.GroundTerrain ~= Terrain then
		Self.GroundRoot, Self.GroundTerrain = Ground, Terrain
		Self.GroundParams = RaycastParams.new()
		Self.GroundParams.FilterType = Enum.RaycastFilterType.Include
		Self.GroundParams.FilterDescendantsInstances = Ground and Terrain and {Ground, Terrain} or {Ground or Terrain}
		Self.GroundParams.IgnoreWater = true
		Self.GroundParams.RespectCanCollide = true
	end
	local Hit = workspace:Raycast(Point + Vector3.new(0, 512, 0), Vector3.new(0, -2048, 0), Self.GroundParams)
	return Hit and Hit.Position.Y
end

function Suite.StopTravel(Self, AtGoal)
	local Nav = Self.Nav
	Self.Nav = nil
	if not Nav then return end
	if Nav.Step then Nav.Step:Disconnect() end
	if Nav.Added then Nav.Added:Disconnect() end
	if Nav.Tween then Nav.Tween:Cancel() end
	if Nav.Underground and not AtGoal and Nav.Root.Parent and Player.Character == Nav.Character and Nav.Humanoid.Health > 0 then
		local Point = Nav.Root.Position
		local Ground = Self:GroundAt(Point)
		if Ground then
			local Clearance = Nav.Humanoid.HipHeight + Nav.Root.Size.Y / 2
			if Nav.Humanoid.RigType == Enum.HumanoidRigType.R6 then local Leg = Nav.Character:FindFirstChild("Left Leg"); Clearance += Leg and Leg.Size.Y or 2 end
			if Point.Y < Ground + Clearance - 0.1 then Nav.Root.CFrame = CFrame.new(Point.X, Ground + Clearance + 0.25, Point.Z) * Nav.Root.CFrame.Rotation end
		elseif Point.Y < Nav.Start.Position.Y - 0.1 then
			Nav.Root.CFrame = Nav.Start
		end
	end
	if Nav.Velocity then Nav.Velocity:Destroy() end
	if Nav.Gyro then Nav.Gyro:Destroy() end
	for Part, Collidable in Nav.Collisions do if Part.Parent then Part.CanCollide = Collidable end end
	if Nav.Humanoid.Parent then Nav.Humanoid.PlatformStand, Nav.Humanoid.AutoRotate = Nav.PlatformStand, Nav.AutoRotate end
	if Nav.Root.Parent then Nav.Root.AssemblyLinearVelocity, Nav.Root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero end
end

function Suite.FinishWork(Self, Message)
	Self:StopTravel()
	if Self.OwnDialogue and Self.Remotes.QuestRequest then Self.Remotes.QuestRequest:FireServer("Close") end
	Self.PendingChoice, Self.OwnDialogue = nil, nil
	if Self.ForgeOwned then
		Self.Native.Stand.release()
		if Player:GetAttribute("Forging") == true then Player:SetAttribute("Forging", Self.ForgePrevious) end
		Self.ForgeOwned, Self.ForgePrevious = nil, nil
	end
	Self.Activity = nil
	Self.NextWork = os.clock() + 0.3
	if Message then Self.WorkStatus = Message end
end

function Suite.Release(Self)
	if Self.HeldSkill and Self.Native.Hotbar then Self.Native.Hotbar.release(Self.HeldSkill.Slot) end
	Self.HeldSkill = nil
	if Self.BlockOwned and Self.Bindings.StopBlock then pcall(Self.Bindings.StopBlock) end
	Self.BlockOwned = nil
	Self.ForcedTarget = nil
end

function Suite.Destroy(Self)
	if Self.Dead then return end
	Self.Dead = true
	Self:Save()
	if Self.Ready then Self:SaveRoutes() end
	Self:Release()
	if Self.Activity and Self.Activity.Kind == "Fishing" and Self.Activity.StartedByUs and Self.Remotes.LifeSkillRequest then Self.Remotes.LifeSkillRequest:FireServer("Stop") end
	if Self.RodOwned and Player.Character and Player.Character:GetAttribute("HeldItem") == Self.Native.Life.Rod then Self.Remotes.InventoryRequest:FireServer("Hold", nil) end
	Self:FinishWork()
	Self.PendingChoice, Self.OwnDialogue = nil, nil
	for _, Route in Self.Routes do if Route.Connection then Route.Connection:Disconnect() end end
	for _, Connection in Self.Connections do Connection:Disconnect() end
	for _, Hook in Self.Hooks do
		if Hook.Table then
			if Hook.Table[Hook.Key] == Hook.Wrapper then Hook.Table[Hook.Key] = Hook.Original end
		elseif type(hookfunction) == "function" then
			pcall(hookfunction, Hook.Target, Hook.Original)
		end
	end
	for _, Visual in Self.Visuals do for _, Object in Visual do if typeof(Object) == "Instance" then Object:Destroy() end end end
	if Self.Library then Self.Library:Destroy() end
	if Self.Overlay then Self.Overlay:Destroy() end
	if Self.WorldVisuals then Self.WorldVisuals:Destroy() end
	if Environment.LinkStartSuite == Self then Environment.LinkStartSuite = nil end
end

function Suite.Count(Self, Id)
	local Amount = 0
	for _, Item in Self.Native.Inventory.items do if Item.id == Id and not Self.Native.Inventory.isEquipped(Item.uid) then Amount += Item.count or 1 end end
	return Amount
end

function Suite.Travel(Self, Goal, Radius)
	local Character, Root, Humanoid = Self:Character()
	if not Root then return false end
	local Now = os.clock()
	local Distance = (Root.Position - Goal).Magnitude
	if Distance <= Radius and math.abs(Root.Position.Y - Goal.Y) <= math.min(Radius, 0.75) then Self:StopTravel(true); return true end
	if Self.BlockOwned or Self.HeldSkill and Now < Self.HeldSkill.Until or Root.Anchored then Self:StopTravel(); return false end
	local Nav = Self.Nav
	if Nav and (Nav.Root ~= Root or Nav.Owner ~= Self.Activity) then Self:StopTravel(); Nav = nil end
	if not Nav then
		Self:StopTravel()
		Nav = {Character = Character, Root = Root, Humanoid = Humanoid, Owner = Self.Activity, Goal = Goal, Start = Root.CFrame, Rotation = Root.CFrame.Rotation, PlatformStand = Humanoid.PlatformStand, AutoRotate = Humanoid.AutoRotate, Collisions = {}, LastProgress = Now}
		Self.Nav = Nav
		Humanoid:Move(Vector3.zero)
		Humanoid.PlatformStand, Humanoid.AutoRotate = true, false
		Nav.Velocity = Instance.new("BodyVelocity")
		Nav.Velocity.Name = "LinkStartTravelVelocity"
		Nav.Velocity.MaxForce = Vector3.new(9000000, 9000000, 9000000)
		Nav.Velocity.Velocity = Vector3.zero
		Nav.Velocity.Parent = Root
		Nav.Gyro = Instance.new("BodyGyro")
		Nav.Gyro.Name = "LinkStartTravelGyro"
		Nav.Gyro.MaxTorque = Vector3.new(9000000, 9000000, 9000000)
		Nav.Gyro.P = 90000
		Nav.Gyro.CFrame = Root.CFrame
		Nav.Gyro.Parent = Root
		for _, Part in Character:GetDescendants() do if Part:IsA("BasePart") then Nav.Collisions[Part] = Part.CanCollide; Part.CanCollide = false end end
		Nav.Added = Character.DescendantAdded:Connect(function(Part)
			if Part:IsA("BasePart") then Nav.Collisions[Part] = Part.CanCollide; Part.CanCollide = false end
		end)
		Nav.Step = RunService.PreSimulation:Connect(function()
			if Self.Dead or Self.Nav ~= Nav then return end
			if not Self:CanAct() or Player.Character ~= Character or Nav.Owner ~= Self.Activity or Nav.Owner and not Self.Flags[Nav.Owner.Kind] then Self:StopTravel(); return end
			Root.AssemblyLinearVelocity, Root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
			Humanoid.PlatformStand, Humanoid.AutoRotate = true, false
			Nav.Gyro.CFrame = Root.CFrame
			for Part in Nav.Collisions do if Part.Parent then Part.CanCollide = false end end
		end)
	end
	local Speed = Self.Settings.TravelSpeed
	local Flat = (Goal - Root.Position) * Vector3.new(1, 0, 1)
	local Approach = math.max(Radius, 6)
	if (Nav.Goal - Goal).Magnitude > math.min(1.5, Radius / 2) and Now >= (Nav.RetargetAt or 0) then
		Nav.Goal, Nav.RetargetAt = Goal, Now + 0.35
		if Nav.Phase == "Approach" and Flat.Magnitude <= Approach + 4 then Nav.Point = Goal else Nav.Phase, Nav.Point = nil, nil end
	end
	if Nav.Point and (Root.Position - Nav.Point).Magnitude <= 0.35 then
		if Nav.Phase == "Descend" then Nav.Phase, Nav.Point = "Cross", Nav.Leg
		elseif Nav.Phase == "Cross" then Nav.Phase, Nav.Point = nil, nil end
	end
	if not Nav.Phase then
		if Flat.Magnitude <= Approach then
			Nav.Phase, Nav.Point = "Approach", Nav.Goal
		else
			local End = Root.Position + Flat.Unit * math.min(40, Flat.Magnitude - Approach / 2)
			local Height = math.min(Nav.Start.Position.Y, Nav.Goal.Y) - 12
			if Nav.Underground then Height = math.min(Height, Root.Position.Y) end
			for Index = 0, 4 do
				local Ground = Self:GroundAt(Root.Position:Lerp(End, Index / 4))
				if Ground then Height = math.min(Height, Ground - 12) end
			end
			local Void = workspace.FallenPartsDestroyHeight
			if type(Void) == "number" and Height <= Void + 12 then Self:FinishWork("No underground clearance above the void; retrying later"); Self.NextWork = Now + 5; return false, "blocked" end
			Nav.Underground, Nav.Leg = true, Vector3.new(End.X, Height, End.Z)
			if Root.Position.Y > Height + 0.35 then Nav.Phase, Nav.Point = "Descend", Vector3.new(Root.Position.X, Height, Root.Position.Z) else Nav.Phase, Nav.Point = "Cross", Nav.Leg end
		end
	end
	local Remaining = (Nav.Point - Root.Position).Magnitude
	if not Nav.TweenPoint or (Nav.TweenPoint - Nav.Point).Magnitude > 0.1 then Nav.PointDistance, Nav.LastProgress = Remaining, Now end
	if not Nav.Tween or Nav.Speed ~= Speed or not Nav.TweenPoint or (Nav.TweenPoint - Nav.Point).Magnitude > 0.1 then
		if Nav.Tween then Nav.Tween:Cancel() end
		Nav.TweenPoint, Nav.Speed = Nav.Point, Speed
		Nav.Tween = TweenService:Create(Root, TweenInfo.new(math.max(Remaining / Speed, 0.01), Enum.EasingStyle.Linear), {CFrame = CFrame.new(Nav.Point) * Nav.Rotation})
		Nav.Tween:Play()
	end
	if Remaining < Nav.PointDistance - 0.5 then Nav.PointDistance, Nav.LastProgress = Remaining, Now end
	if Self.Activity then Self.Activity.Deadline = math.max(Self.Activity.Deadline, Now + (Remaining + Flat.Magnitude + math.abs(Root.Position.Y - Goal.Y)) / Speed + 30) end
	if Now - Nav.LastProgress > 8 then Self:FinishWork("Tween travel stalled; retrying shortly"); Self.NextWork = Now + 5; return false, "blocked" end
	return false
end

Suite.SeedNodes = {
	{"Oak", -373.45, 0.66, -564.01},
	{"Oak", -414.77, 3.11, -557.45},
	{"Glowcap", -331.01, 1.68, -569.01},
	{"Oak", -202.99, 5.28, -267.86},
	{"Oak", -250.33, 6.97, -248.36},
	{"Birch", -232.54, 6.42, -252.84},
	{"Pine", -248.89, 8.03, -279.03},
	{"Oak", -267.23, 6.47, -323.51},
	{"Pine", -246.39, 7.07, -304.41},
	{"Oak", -263.67, 7.09, -299.93},
	{"Oak", -265.94, 9.29, -263.54},
	{"Oak", -232.8, 7.39, -288.18},
	{"Oak", -177.54, 9.54, -330.86},
	{"Pine", -206.76, 11.02, -316.54},
	{"Oak", -189.98, 10.91, -315.22},
	{"Oak", -212.59, 10.16, -299.51},
	{"Oak", -198.06, 7.31, -284.51},
	{"Oak", -130.29, 5.06, -333.12},
	{"Pine", -108.85, 3.45, -333.98},
	{"Oak", -261.9, 2.54, -379.11},
	{"Oak", -242.12, 3.5, -393.87},
	{"Oak", -278.97, 2.07, -403.16},
	{"RedToadstool", -281.02, 6.73, -335.94},
	{"Oak", -286.18, 3.84, -357.12},
	{"Pine", -312.09, 3.25, -341.98},
	{"Pine", -332.73, 1.72, -336.18},
	{"Pine", -183.69, 6.2, -397.57},
	{"Pine", -193.58, 6.67, -377.33},
	{"Oak", -230.67, 5.38, -371.92},
	{"RedToadstool", -252.21, 6.97, -335.33},
	{"Pine", -204.98, 9.39, -333.01},
	{"Oak", -199.45, 7.07, -345.88},
	{"Birch", -183.68, 7.05, -348.76},
	{"Oak", -158.4, 5.29, -392.42},
	{"Pine", -143.61, 4.6, -396.12},
	{"Birch", -176.66, 7.34, -372.16},
	{"Oak", -154.67, 7.56, -359.15},
	{"Oak", -327.11, 5.31, -263.42},
	{"WildRose", -302.85, 6.42, -273.83},
	{"Pine", -325.57, 4.47, -276.93},
	{"Oak", -316.22, 5.28, -293.15},
	{"WildRose", -280.97, 9.89, -260.49},
	{"Oak", -264.32, 2.97, -455.24},
	{"Oak", -251.81, 3.671, -453.07},
	{"Pine", -248.51, 2.96, -407.11},
	{"Birch", -277.09, 1.16, -436.54},
	{"Birch", -291.67, 2.2, -439.22},
	{"WildRose", -203.43, 5.616, -450.144},
	{"Pine", -221.05, 5.65, -459.12},
	{"Pine", -176.78, 5.24, -425.95},
	{"Oak", -197.41, 4.96, -423.59},
	{"Oak", -188.61, 6.97, -462.43},
	{"RedToadstool", -234.8, 3.88, -408.1},
	{"Pine", -214.76, 4.71, -406.12},
	{"Oak", -233.47, 3.1, -420.22},
	{"Pine", -246.8, 2.327, -413.956},
	{"Oak", -167.15, 6.65, -409.99},
	{"Pine", -140.57, 4.5, -410.39},
	{"Oak", -370.29, 1.98, -312.48},
	{"Pine", -356.2, 1.6, -319.22},
	{"Birch", -331.57, 2.12, -312.43},
	{"Oak", -366, 2.73, -239.41},
	{"Oak", -391.58, 2.64, -271.51},
	{"Pine", -365.7, 4.4, -258.44},
	{"Pine", -385.5, 2.45, -305.24},
	{"Oak", -346.6, 1.86, -302.46},
	{"Pine", -387.88, 1.18, -240.72},
	{"Pine", -332.4, 6.78, -240.78},
	{"Birch", -341.72, 5.64, -233.43},
	{"Pine", -307.57, -0.6, -511.09},
	{"Oak", -413.11, 1.03, -527.66},
	{"Oak", -436.88, 3.69, -512.06},
	{"Oak", -472.23, 4.61, -500},
	{"Oak", -331.68, 1.37, -493.84},
	{"Oak", -348.88, 3.39, -483.14},
	{"Pine", -276.12, 1.53, -508.98},
	{"Oak", -253.6, 5.1, -511.94},
	{"Oak", -245.74, 5.23, -470.31},
	{"Pine", -289.86, 2.4, -466.6},
	{"Birch", -277.54, 2.04, -484.87},
	{"Oak", -203.18, 9.9, -517.36},
	{"Oak", -233.38, 9.59, -524.97},
	{"Pine", -202.22, 7.89, -481.44},
	{"Pine", -208.98, 7.85, -492.11},
	{"Birch", -161.43, 4.75, -468.99},
	{"Oak", -157.74, 4.36, -485.33},
	{"Pine", -444.11, 0.13, -341.72},
	{"Oak", -462.6, -0.45, -327.74},
	{"Pine", -442.22, 0.26, -330.98},
	{"Oak", -410.82, 2.19, -314.29},
	{"Pine", -458.77, 0.32, -315.34},
	{"Pine", -437.06, 0.93, -308.7},
	{"Oak", -460.15, -0.02, -353.12},
	{"Oak", -439.73, 2.09, -250.89},
	{"Pine", -401.88, 1.31, -242.29},
	{"Oak", -455.4, 1.34, -272.63},
	{"Oak", -437.46, 2.23, -273.28},
	{"Oak", -462.92, 0.37, -298.9},
	{"Oak", -414.84, 3.27, -278.12},
	{"Pine", -418.03, 2.24, -297.25},
	{"Pine", -424.51, 2.17, -303.54},
	{"RedToadstool", -443.44, 1.39, -289.51},
	{"Oak", -517.81, 5.11, -555.2},
	{"Oak", -491.33, 6.28, -516.74},
	{"Oak", -512.92, 6.88, -532.99},
	{"Oak", -529.82, 4.07, -590.91},
	{"Pine", -485.37, 4.73, -544.37},
	{"WildRose", -478.24, 4.36, -544.1},
	{"RedToadstool", -401.85, 0.59, -522.94},
	{"WildRose", -432.84, 2.7, -524.23},
	{"WildRose", -414.43, 1.43, -536.86},
	{"Oak", -310.63, 0.77, -537.76},
	{"RedToadstool", -319.14, 1.49, -547.64},
	{"Pine", -324.35, 1.34, -558.91},
	{"Pine", -251.61, 8.87, -548.99},
	{"Oak", -265.66, 6.41, -539.98},
	{"Pine", -257.48, 7.1, -575.98},
	{"Pine", -245.28, 8.75, -561.25},
	{"Oak", -287.25, 6.21, -569.84},
	{"Pine", -274.41, 6.34, -578.95},
	{"Pine", -295.52, 4.22, -554},
	{"Oak", -189.54, 9.3, -531.98},
	{"Oak", -186.7, 7.69, -570.19},
	{"Pine", -234.63, 9.19, -555.45},
	{"Oak", -161.9, 3.95, -546.64},
	{"RedToadstool", -135.77, 2.99, -554.68},
	{"Oak", -499.72, 1.68, -453.79},
	{"Birch", -521.06, 2.42, -461.63},
	{"Pine", -517.87, 2.69, -477.76},
	{"Pine", -488.03, 1.58, -467.31},
	{"Pine", -472.87, 2.11, -464.22},
	{"WildRose", -463.31, 4.33, -492.93},
	{"Oak", -473.63, 2.64, -482.52},
	{"Oak", -509.02, -0.34, -405.44},
	{"Pine", -505.32, -1.14, -384.09},
	{"Pine", -502.08, 1.61, -435.82},
	{"RedToadstool", -483.56, 0.06, -393.16},
	{"Pine", -491.85, 0.74, -436.23},
	{"RedToadstool", -498.37, 0.92, -427.07},
	{"Oak", -486.59, 0.07, -418.82},
	{"RedToadstool", -471.33, 1.53, -425.76},
	{"Oak", -498.4, -2.71, -353.75},
	{"Oak", -486.71, -0.44, -322.93},
	{"Pine", -521.25, -3.34, -356.58},
	{"Oak", -530.25, -3.69, -336.85},
	{"RedToadstool", -472.49, 0.76, -378.78},
	{"Oak", -511.76, 2.68, -262.71},
	{"Oak", -523.39, 1.78, -288.4},
	{"Oak", -470.6, 1.54, -257.61},
	{"Oak", -486.9, 1.63, -254.49},
	{"Pine", -561.56, 6.8, -507.81},
	{"Oak", -589.39, 4.93, -509.55},
	{"Oak", -548.38, 5.54, -525.65},
	{"Oak", -566.8, 3.53, -525.53},
	{"WildRose", -535.1, 6.75, -528.45},
	{"Oak", -548.32, 3.8, -546.48},
	{"Oak", -586.99, 0.85, -545.33},
	{"Oak", -583.69, 2.29, -590.63},
	{"Oak", -558.73, 2.45, -585.92},
	{"Oak", -534.63, 4.16, -568.68},
	{"Oak", -593.47, 9.36, -471.78},
	{"Oak", -591.7, 11.3, -449.21},
	{"Pine", -534.63, 4.16, -448.68},
	{"Oak", -548.06, 5.79, -433.11},
	{"Oak", -565.46, 8.34, -486.8},
	{"Birch", -537.53, 3.81, -465.81},
	{"RedToadstool", -550.46, 5.97, -459.25},
	{"Pine", -531.23, 6.64, -498.22},
	{"Oak", -545.04, 6.92, -488.39},
	{"Oak", -538.25, -0.44, -379.05},
	{"Birch", -553.32, 3.21, -390.02},
	{"Birch", -573.26, 6.13, -392.68},
	{"Birch", -566.05, 4.76, -389.68},
	{"Oak", -552.57, 0.58, -377.43},
	{"Oak", -581.33, 4.55, -380.29},
	{"Oak", -578.12, 8.36, -409.11},
	{"Birch", -558.78, 6.68, -419.94},
	{"Oak", -545.12, 3.83, -409.89},
	{"Pine", -534.22, 1.18, -398.97},
	{"Birch", -562.55, 7.67, -436.58},
	{"Pine", -538.41, 4.47, -421.2},
	{"Pine", -533.64, -2.81, -357.53},
	{"Oak", -558.44, -0.31, -354.2},
	{"Oak", -566.99, -0.07, -317.48},
	{"Oak", -575.18, 1.47, -343.64},
	{"Oak", -593.2, 3.47, -332.16},
	{"Oak", -570.86, 2.37, -267.77},
	{"Pine", -534.07, 3.08, -268.25},
	{"Pine", -553.13, 1.89, -285.07},
	{"Oak", -571.69, 1.2, -291.81},
	{"Pine", -553.58, 2.71, -242.49},
	{"Pine", -654.82, 3.55, -509.91},
	{"Pine", -612.06, 3.55, -515.82},
	{"Oak", -647.82, 6.59, -455.27},
	{"Oak", -640.55, 6.58, -435.39},
	{"Oak", -646.89, 4.55, -494.18},
	{"Pine", -620.35, 7.51, -438.74},
	{"Oak", -643, 5.92, -367.85},
	{"Oak", -624.34, 5.75, -367.38},
	{"Oak", -641.26, 5.5, -408.37},
	{"Pine", -621.42, 6.35, -389.43},
	{"Birch", -640.31, 5.08, -315.96},
	{"Pine", -635.23, 4.87, -339.2},
	{"Pine", -628.25, 5.19, -321.4},
	{"Oak", -606.3, 4.27, -311.25},
	{"Pine", -626.71, 5.22, -344.66},
	{"Oak", -613.05, 2.73, -253.89},
	{"Oak", -650.01, 3.19, -284.84},
	{"Pine", -649.75, 4.64, -304.67},
	{"Pine", -596.73, 2.23, -285.21},
	{"WildRose", -618.15, 3.06, -269.35},
	{"IronVein", 397.29, -0.05, -512.71},
	{"Birch", 508.28, -1.33, -509.73},
	{"Birch", 496.85, -0.94, -513.22},
	{"Birch", 510.93, -2.22, -520.73},
	{"Oak", 305.08, -0.31, -581.95},
	{"Birch", 382.91, -0.42, -575.88},
	{"WildRose", 428.88, -0.45, -553.13},
	{"WildRose", 438.82, -1.45, -574.32},
	{"Selfheal", 434.73, -1.16, -570.67},
	{"Birch", 447.29, -0.93, -557.16},
	{"Birch", 406.16, -0.81, -561.44},
	{"Birch", 422.38, -0.67, -557.49},
	{"Birch", 434.91, -0.29, -528.33},
	{"Birch", 445.72, -0.15, -530.34},
	{"Birch", 430.47, -0.35, -545.86},
	{"WildRose", 450.17, -0.62, -546.26},
	{"Selfheal", 414.59, -0.08, -531.11},
	{"Selfheal", 421.75, -0.26, -540.67},
	{"Oak", 410.31, -0.48, -545.34},
	{"Oak", 492.132, -3.569, -578.091},
	{"Birch", 475.27, -1.74, -560.68},
	{"Selfheal", 467.81, -1.8, -570.69},
	{"Birch", 475.23, -0.74, -527.17},
	{"WildRose", 454.76, -0.23, -529.67},
	{"Birch", 497.44, -1.97, -534.33},
	{"Stone", 504.56, -2.34, -528.7},
	{"Birch", 462.69, -0.73, -541.73},
	{"Selfheal", 484.21, -0.8, -523.7},
	{"Birch", 540.48, -1.82, -568.45},
	{"Stone", 557.84, -1.11, -547.812},
	{"Oak", 531.37, -4.47, -554},
	{"Selfheal", 534.22, -2.45, -549.22},
	{"WildRose", 523.98, -6.44, -522.65},
	{"Birch", 381.5, 0.98, -541.12},
	{"Selfheal", 383.88, 0.58, -530.7},
	{"Stone", 344.49, 1.99, -579.99},
	{"Birch", 341.51, 1.87, -575.61},
	{"Birch", 372.05, 0.61, -573.48},
	{"WildRose", 365.63, 1.73, -534.83},
	{"Selfheal", 351.86, 1.74, -534.4},
	{"Selfheal", 326.82, 0.91, -570.78},
	{"Selfheal", 356.62, 2.19, -569.28},
	{"Birch", 355.48, 1.79, -541.38},
	{"WildRose", 374.73, 1.01, -517.49},
	{"Selfheal", 408.91, 0.23, -526.32},
	{"WildRose", 390.34, 0.17, -532.44},
	{"Oak", 572.29, 1.35, -552.9},
	{"Birch", 574.8, 3.53, -569.66},
	{"Marigold", 509.45, -3.26, -533.21},
	{"Marigold", 526.48, -2.59, -512.61},
	{"Marigold", 556.63, -3.02, -522.64},
	{"Marigold", 541.13, -2.62, -539.7},
	{"Marigold", 522.81, -4.15, -570.12},
	{"Marigold", 574.84, -1.22, -447.16},
	{"Stone", 532.77, -2.28, -499.52},
	{"Marigold", 520.09, -1.9, -506.87},
	{"IronVein", 568.01, -1.345, -451.24},
	{"Birch", 554.48, -1.62, -466.56},
	{"Pine", 297.445, 0.992, 2.19},
	{"Stone", 281.05, -0.1, 35.1},
	{"Stone", 301.24, 0.52, 61.33},
	{"Marigold", 291.37, 0.22, 62.87},
	{"Stone", 287.694, 0.317, 47.233},
	{"IronVein", 312.03, 1.45, 8.93},
	{"Stone", 313.23, 3.12, 129.73},
	{"Stone", 321.04, 4.291, 88.22},
	{"Marigold", 285.13, 0.6, 110.99},
	{"Stone", 284.86, 0.12, 87.64},
	{"Stone", 318.58, 3.05, 157.47},
	{"Stone", 308.78, 0.12, 191.54},
	{"Pine", 296.33, 2.85, 143.32},
	{"Pine", 314.74, 2.37, 174.95},
	{"IronVein", 288.89, 2.16, 161.46},
	{"IronVein", 306.33, -1.3, 201.16},
	{"Pine", 288.67, -2.08, 250.25},
	{"Marigold", 309.69, -2.5, 226.81},
	{"IronVein", 331.37, 1.93, 5.1},
	{"Pine", 384.29, 1.97, 54.32},
	{"Pine", 385.71, 2.66, 30.6},
	{"Stone", 366.56, 1.55, 53.35},
	{"Stone", 351.04, 2.28, 57.74},
	{"Stone", 327.31, 2.237, 47.17},
	{"Pine", 343.96, 2.31, 36.71},
	{"Stone", 366.58, 2.17, 9.01},
	{"IronVein", 342.84, 1.95, 6.12},
	{"Stone", 384.21, 3.57, 89.66},
	{"Stone", 334.95, 2.91, 132.05},
	{"Stone", 355.53, 3.1, 105.46},
	{"Stone", 347.38, 2.96, 123.14},
	{"Stone", 353.073, 3.175, 98.207},
	{"Stone", 334.2, -0.37, 194.14},
	{"Stone", 363.47, -0.45, 196.58},
	{"Stone", 376.89, 2.285, 171.74},
	{"Stone", 349.8, 0.27, 188.56},
	{"Stone", 338.47, 2.96, 163.1},
	{"Stone", 332.33, 2.92, 145.23},
	{"Pine", 344.56, 2.46, 172.54},
	{"Stone", 366.14, 2.86, 153.33},
	{"Stone", 334.55, -3.2, 244.53},
	{"Pine", 383.6, -0.12, 203.81},
	{"IronVein", 368.68, -1.1, 204.16},
	{"Stone", 326.96, -2.38, 216.95},
	{"Stone", 356.3, -1.12, 210.53},
	{"Pine", 354.87, -1.12, 232.53},
	{"Marigold", 325.36, -2.9, 227.11},
	{"Stone", 449.98, 5.14, 21.8},
	{"Marigold", 406.78, 3.91, 44.22},
	{"Pine", 433.14, 4.84, 45.22},
	{"Pine", 415.27, 3.9, 8.73},
	{"IronVein", 421.99, 4.09, 9.71},
	{"Pine", 425.9, 4.38, 30.3},
	{"IronVein", 452.33, 9.52, 133.91},
	{"Stone", 446.8, 9.22, 106.86},
	{"Pine", 393.35, 3.74, 71.8},
	{"IronVein", 421.51, 5.946, 74.13},
	{"IronVein", 416.25, 5.49, 70.43},
	{"Stone", 442.94, 8.23, 92.32},
	{"Stone", 426.18, 8.26, 98.3},
	{"Marigold", 412.39, 8.49, 114.1},
	{"Stone", 450.66, 9.54, 166.69},
	{"Stone", 429.13, 8.86, 186.14},
	{"Stone", 403.483, 7.252, 165.615},
	{"Pine", 408.04, 8.84, 143.44},
	{"Pine", 413.42, 7.92, 178.19},
	{"Marigold", 435.84, 9.53, 169.65},
	{"IronVein", 395.69, -0.3, 230.56},
	{"Pine", 448.11, 6.28, 214.23},
	{"Marigold", 401.98, 3.46, 198.16},
	{"Marigold", 427.08, 5.5, 209.58},
	{"Stone", 410.945, 0.951, 226.364},
	{"Stone", 463.16, 4.4, 5.4},
	{"Pine", 486.26, 5.23, 69.08},
	{"IronVein", 483.97, 4.33, 48.19},
	{"Marigold", 505.56, 3.31, 28.6},
	{"Stone", 472.42, 4.54, 34.41},
	{"Pine", 484.21, 3.96, 25.01},
	{"IronVein", 477.8, 4.74, 56.27},
	{"IronVein", 454.83, 4.88, 15.75},
	{"Stone", 482.66, 3.88, 18.81},
	{"Stone", 517.44, 5.45, 93.89},
	{"IronVein", 497.91, 7.76, 130.28},
	{"Marigold", 506.88, 4.99, 75.35},
	{"Stone", 476.35, 7.34, 98.76},
	{"Pine", 497.59, 5.51, 81.08},
	{"Pine", 512.05, 3.06, 156.5},
	{"Stone", 471.94, 7.842, 195.85},
	{"Stone", 453.55, 9.25, 188.05},
	{"Stone", 495.539, 8.406, 142.589},
	{"Stone", 458.36, 9.55, 154.08},
	{"Stone", 485.29, 9.03, 164.62},
	{"Stone", 475.2, 9.29, 178.39},
	{"IronVein", 470.3, 9.52, 134.93},
	{"IronVein", 577.44, 2.71, 1.3},
	{"Stone", 537.88, 2.059, 43.25},
	{"Pine", 545.24, 2.23, 61.52},
	{"Pine", 533.2, 3.56, 70.55},
	{"Pine", 569.38, 2.63, 22.8},
	{"IronVein", 545.02, 2.57, 15.51},
	{"Pine", 529.67, 2.42, 13.64},
	{"Pine", 547.89, 2.17, 27.56},
	{"Stone", 578.53, -1.39, 127.58},
	{"Pine", 532.18, 2.84, 121.56},
	{"Pine", 544.88, 3.54, 91.95},
	{"Stone", 527.46, 4.86, 94.5},
	{"Stone", 557.32, 1.16, 108.29},
	{"Stone", 531.23, -2.751, 169.738},
	{"IronVein", 558.112, -1.347, 138.631},
	{"Stone", 552.71, -1.82, 146.73},
	{"Stone", 533.526, -3.872, 179.783},
	{"Pine", 531.58, 0.11, 144.49},
	{"Selfheal", 168.08, -0.02, -155.16},
	{"Pine", 132.49, -0.29, -198},
	{"Oak", 207.168, 0.583, -134.304},
	{"Selfheal", -45.47, -0.56, -220.33},
	{"Marigold", -62.38, -0.35, -217.24},
	{"Oak", 62.44, -0.07, -227.7},
	{"Stone", 36, -0.06, -237.35},
	{"Marigold", 22.09, -0.3, -242.18},
	{"Stone", 105.99, -0.02, -204.13},
	{"Stone", 86.2, -0.12, -224.23},
	{"Oak", 170.38, -0.54, -246.23},
	{"Pine", -200.42, 3.55, -246.02},
	{"Pine", -163.13, 3, -255.98},
	{"Pine", -159.82, 0.43, -193.52},
	{"Marigold", -175.4, 0.83, -193.98},
	{"Selfheal", -157.31, 1.77, -232.48},
	{"Stone", -141.26, 2.54, -244.91},
	{"Stone", -105.14, 0.55, -205.41},
	{"Pine", -25.44, -0.74, -260.74},
	{"Oak", 22.22, 0.25, -264.82},
	{"Stone", 69.64, 0.31, -258.9},
	{"Selfheal", 87.02, 0.02, -234.62},
	{"Marigold", 189.1, 0.1, -241.53},
	{"Pine", 255.98, 2.21, -200.61},
	{"Oak", 210.72, 0.55, -227.4},
	{"Pine", 232.87, 1.17, -216.59},
	{"Pine", 242.37, 2.27, -183.19},
	{"Oak", -172.013, -0.135, -151.484},
	{"Pine", -149.08, -0.04, -172.36},
	{"Oak", -199.77, 0.23, -136.74},
	{"Marigold", -190.87, 1.09, -183.17},
	{"Marigold", -182.39, 0.82, -168.3},
	{"Pine", 253.94, -0.14, -86.31},
	{"Oak", 253.72, 0.42, -102.01},
	{"Oak", -28.89, -0.39, -283.9},
	{"Pine", 117.08, -0.6, -290.86},
	{"Oak", 131.37, -0.87, -283.95},
	{"Pine", 95.07, -0.07, -316.04},
	{"Pine", 125.9, -0.86, -299.03},
	{"Oak", 103.23, -0.32, -297.79},
	{"Oak", 147.42, -1.03, -304.04},
	{"Selfheal", 211.67, -0.78, -265.72},
	{"Marigold", 197.1, -0.91, -270.1},
	{"Selfheal", 211.54, -1.15, -282.66},
	{"Oak", 245.97, -1.34, -310.95},
	{"WildRose", -205.28, 8.63, -287.41},
	{"Stone", -238.28, 7.8, -280.25},
	{"Marigold", -230.62, 8.58, -302.1},
	{"Oak", -117.82, 3.69, -301.37},
	{"Selfheal", -184.23, 6.86, -279.96},
	{"Stone", -62.36, 0.96, -260.1},
	{"Pine", -94.45, 3.2, -309.67},
	{"Marigold", -69.29, 2.43, -283.99},
	{"Pine", -96.78, 3.27, -293.94},
	{"Pine", -110.64, 3.46, -284.69},
	{"Selfheal", -66.87, 2.73, -301.91},
	{"Pine", -31.13, 1.47, -311.18},
	{"Oak", 50.2, 0.21, -292.64},
	{"Oak", 48.01, 0.42, -272.05},
	{"Selfheal", 74.66, 0.54, -282.38},
	{"Pine", 72.66, 0.78, -320.79},
	{"Oak", 166.18, -0.45, -329.83},
	{"Oak", 299.86, 2.06, -275.66},
	{"Selfheal", 300.24, 1.1, -298.82},
	{"Oak", -268.14, 4.62, -215.27},
	{"Stone", -228.26, 1.71, -192.25},
	{"Oak", 283.82, 2.97, -191.91},
	{"Selfheal", 258.2, 1.62, -238.88},
	{"Pine", 289.05, 2.67, -218.62},
	{"Stone", -247.21, 1.74, -151.45},
	{"Stone", -204.98, 1.09, -154.28},
	{"Oak", 324.75, 1.51, -158.9},
	{"Oak", 298.45, 1.65, -149.78},
	{"Marigold", 298.13, 2.29, -167.19},
	{"Selfheal", 292.05, 2.72, -178.31},
	{"Pine", -238.6, -0.09, -77.49},
	{"Oak", -255.74, 2, -95.27},
	{"Oak", 321.87, 2.93, -69.01},
	{"Stone", 286.11, 0.96, -112.25},
	{"Marigold", 265.07, 0.09, -66.82},
	{"Pine", -258.874, -0.156, -39.04},
	{"Oak", 304.57, 2.59, -43.11},
	{"Marigold", 267.56, 0.04, -40.81},
	{"Pine", 310.915, 1.01, 23.015},
	{"Pine", 294.69, 0.28, 49.44},
	{"Oak", 284.6, -0.05, 197.48},
	{"Marigold", 271.89, 0.74, 182.59},
	{"Oak", 298.85, 2.46, 172.26},
	{"Marigold", 321.32, 1.49, 182.64},
	{"Selfheal", 255.1, -0.86, 233.49},
	{"Oak", 215.07, -0.48, 252.53},
	{"Stone", 238.6, -0.42, 230.52},
	{"Selfheal", 278.94, -1.96, 252.06},
	{"Oak", 297.88, -1.53, 213.26},
	{"Oak", -247.36, 0.78, 207.15},
	{"Oak", -257.5, 2.47, 234.25},
	{"Selfheal", -243.69, 1.3, 220.91},
	{"Oak", 104.29, -0.44, -336.38},
	{"WildRose", 157.98, -0.42, -355.44},
	{"Stone", 137.09, -0.61, -381.56},
	{"Stone", 293.65, -1.38, -374.53},
	{"Selfheal", -278.46, 4.55, -356.67},
	{"IronVein", -322.69, 2.36, -321.92},
	{"Selfheal", -217.99, 5.88, -379.82},
	{"WildRose", -226.94, 6.63, -356.07},
	{"Selfheal", -217.12, 10.07, -324.27},
	{"Marigold", -182.7, 6.73, -359.86},
	{"WildRose", -111.87, 3.58, -373.28},
	{"Stone", -87.54, 2.77, -377.66},
	{"Marigold", -89.21, 3.03, -347.97},
	{"Marigold", -96.48, 3.32, -334.92},
	{"Selfheal", -73.17, 2.75, -332.76},
	{"Marigold", -73.47, 2.56, -359.54},
	{"Pine", -37.45, 0.77, -386.12},
	{"Selfheal", -52.86, 2.53, -334.51},
	{"Marigold", -10.37, 1.07, -364.78},
	{"WildRose", 46.44, 0.42, -346.34},
	{"Stone", 19.4, 0.83, -358.36},
	{"WildRose", 113.16, 1.01, -379.98},
	{"Oak", 86.68, 0.33, -347.31},
	{"Marigold", 91.89, 1.59, -371.28},
	{"Oak", 155.27, 0.6, -397.74},
	{"Selfheal", 187.42, 0.45, -333.89},
	{"Stone", 192.57, 1.08, -374.91},
	{"Pine", 226.18, 0.96, -337.4},
	{"Pine", 378.21, 1.71, -375.12},
	{"Selfheal", 326.13, 1.03, -324.32},
	{"Marigold", -315.78, 5.54, -288.65},
	{"Selfheal", -295.86, 8.29, -262.53},
	{"Stone", -292.73, 6.48, -283.19},
	{"Oak", 355.18, 1.9, -260.49},
	{"Pine", 333.98, 2.03, -279.73},
	{"Marigold", -306.91, 6.77, -217.37},
	{"Oak", -270.72, 3.32, -190.71},
	{"Oak", 377.59, 1.73, -212.05},
	{"Marigold", 334.73, 1.96, -246.86},
	{"Marigold", 330.65, 2.29, -224.58},
	{"Stone", 352.68, 1.85, -225.96},
	{"Oak", -301.02, 2.55, -65.6},
	{"Oak", -274.72, 2.66, -104.82},
	{"Selfheal", -315.92, 3.21, -101.19},
	{"Pine", -278.15, 2.65, -93.37},
	{"Oak", 341.12, 3.07, -67.76},
	{"Selfheal", 376.77, 2.15, -99.9},
	{"Stone", 333.62, 1.66, -116.22},
	{"Selfheal", -267.034, -0.402, -12.644},
	{"Marigold", -286.05, 0.75, -27.25},
	{"Pine", 388.5, 2.804, 2.61},
	{"Marigold", -274.34, -0.18, 19.91},
	{"Oak", -337.77, 1.73, 46.57},
	{"Marigold", -286.46, 0.24, 64.89},
	{"Stone", 379.54, 1.58, 47.34},
	{"Selfheal", 367.15, 2.13, 16.84},
	{"Stone", 349.89, 1.93, 23.66},
	{"Stone", -321.81, 1.88, 94.62},
	{"Selfheal", -309.32, 1.45, 67.38},
	{"Selfheal", 341.63, 3.1, 108.69},
	{"Pine", 366.05, 3.13, 110.79},
	{"Marigold", 345.5, 3.22, 98.03},
	{"Oak", 372.09, 2.158, 76.224},
	{"Marigold", -268.23, -0.06, 159.89},
	{"WildRose", -290.62, 1.02, 140.14},
	{"Stone", -315.99, 2.11, 136.78},
	{"Stone", 370.73, 3.2, 145.56},
	{"Marigold", 341.55, 2.9, 146.66},
	{"Marigold", 374.36, -0.67, 202.36},
	{"Oak", 334.09, -3.05, 237.17},
	{"Pine", -273.94, 2.89, 257.4},
	{"Stone", -265.2, 1.4, 197},
	{"Pine", 192.59, -0.56, 267.76},
	{"Selfheal", 275.66, -0.77, -417.97},
	{"Pine", 267.63, -1.33, -404.7},
	{"WildRose", -301.56, 2.46, -451.98},
	{"Selfheal", -314.88, 3.12, -432.52},
	{"Selfheal", -234.62, 4.29, -396.56},
	{"Stone", -146.91, 4.21, -430.27},
	{"Marigold", -79.6, 2.04, -396.65},
	{"Selfheal", -106.59, 3.58, -388.51},
	{"Stone", -80.89, 1.56, -421.57},
	{"Oak", -107.16, 2.7, -411.76},
	{"Stone", -75.17, 1.43, -415.55},
	{"Stone", -52.794, 0.223, -421.409},
	{"Oak", -17.9, 0.53, -411.97},
	{"Selfheal", -10.49, 0.4, -444.5},
	{"Selfheal", 19.64, 2.48, -439.49},
	{"Stone", 42.44, 1.47, -411.72},
	{"Pine", 138.93, 1.1, -421.99},
	{"Stone", 109.92, 1.75, -409.54},
	{"Pine", 168.12, 1.08, -437.31},
	{"Marigold", 140.08, 1, -395.27},
	{"Pine", 204.53, 1.25, -403.08},
	{"Selfheal", 243.11, 0.64, -429.61},
	{"Selfheal", 253.11, 0.11, -424.77},
	{"Stone", 204.36, 1.25, -435.35},
	{"Oak", 336.68, 0.62, -442.81},
	{"Oak", 294.07, -0.33, -462.76},
	{"Pine", 266.85, 0.1, -435.12},
	{"Oak", 388.5, 1.36, -453.41},
	{"Selfheal", 372, 1.11, -424.16},
	{"Oak", 366.31, 1.35, -452.01},
	{"Stone", 373.16, 1.19, -445.14},
	{"Pine", 400.83, 2.24, -376.32},
	{"Selfheal", 401.36, 2.15, -391.87},
	{"Oak", 434.31, 2.55, -432.96},
	{"Oak", 410.73, 1.87, -446.99},
	{"Pine", 441.54, 2.84, -420.36},
	{"WildRose", -346.38, 1.5, -315.97},
	{"WildRose", -374.04, 2.14, -321.42},
	{"Oak", 454.31, 2.52, -347.7},
	{"Oak", -360.24, 2.85, -281.41},
	{"Marigold", -334.76, 5.55, -260.28},
	{"Pine", 402.02, 1.73, -253.32},
	{"Oak", -340.23, 4.57, -221.47},
	{"Marigold", -353.82, 3.47, -217.89},
	{"Stone", -343.39, 5.653, -231.81},
	{"Selfheal", -378.7, 0.59, -199.64},
	{"Oak", -354.05, 2.15, -203.24},
	{"WildRose", 448.49, 1.72, -241.52},
	{"Selfheal", 421.7, 1.72, -231.12},
	{"Stone", -357.33, 0.78, -129.91},
	{"Stone", -375.35, 0.09, -133.92},
	{"Stone", -334.22, 1.82, -150.9},
	{"Marigold", -332.9, 2.35, -172},
	{"Pine", 454.19, 1.94, -124.83},
	{"IronVein", 433.82, 1.88, -145.62},
	{"Pine", -391.38, 0.63, -73.21},
	{"Stone", -348.78, 2.52, -106.23},
	{"Selfheal", -322.56, 3.07, -73.84},
	{"Selfheal", -380.06, 0.63, -93.91},
	{"WildRose", 393.48, 2.02, -108.88},
	{"Pine", -390.75, 1.27, -0.76},
	{"Pine", -391.25, 1.23, -33.62},
	{"Oak", -377.22, 1.39, -44.19},
	{"Oak", -358.03, 1.07, -29.28},
	{"Oak", 451.39, 4.73, 6.71},
	{"Pine", 448.36, 3.92, -35.83},
	{"Stone", -373.44, 1.52, 60.89},
	{"Marigold", -371.73, 0.41, 21.95},
	{"IronVein", -352.17, 0.4, 21.84},
	{"WildRose", -350.19, 1.7, 43.76},
	{"WildRose", -378.14, 0.93, 39.85},
	{"Stone", 448.29, 5.14, 27.55},
	{"Oak", 457.19, 4.97, 50.96},
	{"Stone", 412.92, 4.02, 37.45},
	{"Pine", -339.46, 2.25, 137.01},
	{"Selfheal", -381.31, 2.51, 93.44},
	{"Pine", 401.904, 6.067, 99.76},
	{"Marigold", -365.8, -0.37, 169.68},
	{"Pine", -393.56, -0.27, 181.23},
	{"Stone", -353.13, 0.44, 189.3},
	{"Pine", 424.95, 7.73, 190.27},
	{"Pine", 441.41, 9.52, 174.42},
	{"Oak", 443.47, 9.55, 150.37},
	{"Marigold", 387.97, 3, 183.41},
	{"Selfheal", 400.01, 8.19, 152.53},
	{"Selfheal", -384.62, 1.57, 237.82},
	{"Marigold", -376.17, 0.24, 197.29},
	{"Oak", -334.34, 1.72, 240.61},
	{"Selfheal", -378.01, 1.18, 229.24},
	{"Selfheal", -360.55, 0.59, 219.76},
	{"Selfheal", 396.85, 2.62, 199.09},
	{"Marigold", -296.57, -0.02, -511.06},
	{"Oak", -303.2, -0.61, -487.94},
	{"Marigold", -93.44, -0.37, -503.34},
	{"Oak", -112.78, -0.7, -508},
	{"Selfheal", -71.58, -0.71, -486.53},
	{"Oak", -52.66, -1.61, -502.61},
	{"Oak", -450.76, 4.79, -490.96},
	{"Selfheal", -329.8, 2.08, -489.46},
	{"Marigold", -267.98, 3.85, -464.47},
	{"Oak", -117.07, -1.06, -531.22},
	{"Oak", -174.4, 7.05, -476.28},
	{"Stone", -150.138, 3.818, -478.655},
	{"Stone", -136.04, 2.34, -464.57},
	{"Stone", -109.5, 0.37, -464.58},
	{"Stone", -21.7, 0.137, -459.68},
	{"Stone", -8.16, 1.56, -465},
	{"Stone", 64.54, 2.15, -479.13},
	{"Oak", 39.34, 2.66, -475.27},
	{"Stone", 25.15, 2.84, -462.67},
	{"Pine", 121.53, 2.04, -489.65},
	{"Stone", 69.85, 2.27, -500.72},
	{"Pine", 107.95, 1.92, -492.79},
	{"Stone", 95.36, 1.52, -474.28},
	{"Stone", 68.53, 1.89, -464.09},
	{"Pine", 156.58, 3.02, -502.03},
	{"Marigold", 169.21, 2.82, -474.7},
	{"Selfheal", 231.18, 1.53, -461.89},
	{"Selfheal", 198.33, 2, -460.49},
	{"Marigold", 232.59, 2.9, -484.03},
	{"Stone", 212.65, 2.07, -474.25},
	{"Marigold", 228.51, 1.5, -454.73},
	{"Marigold", 302.6, 0.44, -501.53},
	{"Pine", 277.28, 0.58, -480.33},
	{"Selfheal", 364.38, 1.47, -488.29},
	{"Stone", 353.74, 1.94, -482.85},
	{"Pine", 429.59, 0.24, -502.95},
	{"Selfheal", 410.73, 1.2, -479.39},
	{"Oak", 519.43, 1.54, -459.24},
	{"Selfheal", 500.76, 0.79, -481.16},
	{"Pine", 496.38, 1.99, -465.35},
	{"Selfheal", 469.45, 2.52, -463.63},
	{"Marigold", 476.36, 2.58, -393.6},
	{"Selfheal", -432, 0.89, -328.17},
	{"Oak", -414.84, 3.21, -261.07},
	{"Stone", -442.39, 1.528, -285.45},
	{"Pine", 502.19, 1.94, -293.4},
	{"Marigold", -402.74, 1.64, -238.82},
	{"Marigold", -418.25, 0.88, -190.98},
	{"Stone", -450.73, -0.86, -140.83},
	{"Oak", -419.08, -1.67, -153.8},
	{"Pine", -446.89, -0.3, -157.98},
	{"Pine", -433.9, -0.43, -171.02},
	{"Selfheal", -414.18, -1.36, -173.1},
	{"Pine", -416.5, -0.52, -121.93},
	{"Oak", 506.22, 2.2, -137.99},
	{"Oak", -427.73, -0.58, -108.62},
	{"Pine", -420.13, 2.81, -0.47},
	{"Stone", -438.03, 2.56, -14.27},
	{"Pine", -410.07, 2.28, -14.52},
	{"Stone", 487.74, 3.57, -0.42},
	{"Oak", 505.65, 2.6, -19.32},
	{"Oak", 491.87, 3.16, -16.78},
	{"Pine", -414.12, 2.48, 18.96},
	{"Marigold", -440.49, 4.16, 19.71},
	{"Pine", -434, 3.98, 46.89},
	{"Oak", -420.8, 3.31, 36.04},
	{"Oak", -446.34, 0.57, 136.13},
	{"Oak", -416.29, 0.39, 110.97},
	{"Marigold", -396.46, 2.87, 85.85},
	{"Stone", -432.82, 3.24, 79.54},
	{"Oak", 502.59, 6.28, 102.31},
	{"Marigold", 496.54, 5.23, 74.95},
	{"Marigold", 470.68, 7.41, 90.45},
	{"Selfheal", 451.92, 9.3, 109.94},
	{"Oak", -460.12, 0.01, 169.73},
	{"Stone", -425.79, 0.14, 194.63},
	{"Stone", 484.907, 9.116, 173.1},
	{"Pine", -418.7, 0.32, 214.35},
	{"Selfheal", -406.84, 0.99, 229.56},
	{"Stone", -435.4, 0.36, 213.69},
	{"Selfheal", -76.17, -1.02, -545.89},
	{"WildRose", -40.01, -0.42, -535.47},
	{"Oak", -44.56, -0.93, -566.33},
	{"Marigold", -21.71, -0.17, -552.79},
	{"Pine", -35.66, -0.57, -558.7},
	{"Selfheal", 205.26, -1.04, -554.09},
	{"Selfheal", 254.79, -0.25, -563.11},
	{"Marigold", 438.01, -0.26, -528.4},
	{"Stone", 426.63, -0.28, -533.87},
	{"Selfheal", 482.31, -0.77, -514.18},
	{"Selfheal", 479.93, -0.88, -529.85},
	{"Stone", 566.429, -1.008, -535.187},
	{"Marigold", 558.15, -2.1, -532.06},
	{"Oak", -493.08, 4.84, -577.81},
	{"Marigold", -506.41, 4.68, -572.65},
	{"Selfheal", -461.85, 4.9, -522.23},
	{"Selfheal", -439.23, 2.96, -547.93},
	{"Oak", -241.2, 5.01, -586.04},
	{"Stone", -251.88, 8.333, -532.87},
	{"Stone", -302.235, 3.384, -548.28},
	{"Selfheal", -264.02, 9.21, -561.17},
	{"Marigold", -268.59, 5.48, -528.83},
	{"Stone", -239.5, 9.54, -551.2},
	{"Stone", -171.423, 7.331, -559.011},
	{"Marigold", -125.11, 0.36, -535.37},
	{"Selfheal", 38.21, 0.53, -566.48},
	{"Oak", 15.68, -0.42, -584.44},
	{"Oak", 69.33, 1.23, -588.64},
	{"Oak", 29.9, 0.14, -576.44},
	{"Stone", 57.11, 1.21, -546.24},
	{"Selfheal", 33.8, 0.59, -544.57},
	{"Stone", 12.37, 0.31, -545.41},
	{"Selfheal", 72.53, 1.99, -518.94},
	{"Marigold", 112.65, 1.92, -570.61},
	{"Stone", 85.56, 1.76, -570.03},
	{"Selfheal", 161.64, 3.53, -531.22},
	{"Pine", 146.12, 2.27, -566.85},
	{"Selfheal", 172.47, 2.59, -534.87},
	{"Selfheal", 254.02, 0.21, -545.33},
	{"Oak", 244.133, 0.767, -531.657},
	{"Pine", 246.25, -0.58, -585.06},
	{"Marigold", 204.75, 1.1, -536.74},
	{"Stone", 209.96, 1.14, -529.63},
	{"Marigold", 302.27, 0.05, -543.81},
	{"Marigold", 309.38, 0.41, -523.54},
	{"Selfheal", 379.43, 0.82, -524.86},
	{"Stone", 356.06, 1.59, -519.62},
	{"Stone", 402.68, 0.14, -529.9},
	{"Pine", 580.939, -2.266, -511.678},
	{"Oak", 529.94, -2.31, -501.46},
	{"Oak", 541.62, -2, -597.37},
	{"Oak", -501.36, 2.69, -481.49},
	{"Selfheal", -493.95, 4.28, -492.07},
	{"Selfheal", -477.5, 1.98, -459.8},
	{"Pine", 533.11, 2.52, -439.73},
	{"Oak", 563.44, 2.31, -414.13},
	{"Stone", 527.81, 2.99, -418.67},
	{"Oak", 545.88, 2.44, -425.97},
	{"Marigold", -489.72, -0.71, -345.05},
	{"Pine", 532.84, 2.5, -319.39},
	{"Oak", 550.62, 2.68, -311.69},
	{"WildRose", 561.65, 3.14, -376.97},
	{"Marigold", 555.06, 3.47, -332.31},
	{"Marigold", -450.53, 0.23, -315.99},
	{"Pine", 524.16, 2.1, -305.49},
	{"Oak", -513.39, 1.87, -191.93},
	{"Marigold", -476.92, 2.14, -234.36},
	{"Marigold", -471.27, 2.49, -209.63},
	{"Selfheal", -484.7, 2.24, -222.91},
	{"Marigold", -469.38, 2.51, -203.8},
	{"WildRose", -511, 6.27, -128.32},
	{"Marigold", -472.55, 2.11, -128.36},
	{"Stone", -500.107, 3.171, -157.971},
	{"Pine", 529.65, 2.39, -124.72},
	{"Marigold", 534.39, 2.32, -144.23},
	{"Oak", -492.23, 6.5, -100.14},
	{"Oak", 549.43, 2.28, -107.33},
	{"Stone", 567.13, 2.26, -89.84},
	{"Stone", 578.66, 2.1, -68.18},
	{"Selfheal", -513.38, 7.49, -8},
	{"Oak", -483.2, 6.35, -33.39},
	{"WildRose", -490.38, 6.73, -17.18},
	{"Pine", 564.39, 2.56, -0.65},
	{"Selfheal", 529.59, 1.91, -29.7},
	{"Pine", 577.85, 2.42, -19.15},
	{"IronVein", 523.03, 1.63, -49.86},
	{"Pine", -512.15, 5.88, 16.41},
	{"Oak", -527.75, 3.72, 57.63},
	{"Oak", -494.46, 3.72, 40.06},
	{"Oak", 529.92, 2.02, 31.88},
	{"Pine", 542.67, 1.71, 47.38},
	{"Stone", -514.67, 2.56, 74.4},
	{"Selfheal", -509.11, 1.44, 127.24},
	{"Pine", -471.33, 1.28, 124.49},
	{"Stone", -479.48, 2.62, 87.99},
	{"Stone", -466.23, 2.72, 92.14},
	{"Stone", 541.41, 0.772, 131.43},
	{"Selfheal", 541.06, 3.18, 75.52},
	{"Marigold", 534.53, 4.27, 87.4},
	{"Selfheal", 546.05, 2.73, 103.9},
	{"Marigold", 567.94, -1.26, 150.38},
	{"Pine", 527.2, -1.03, 157.17},
	{"Pine", -512.83, 0.29, 162.2},
	{"Oak", -528.21, -0.02, 178.98},
	{"Pine", -490.76, 0.86, 186.59},
	{"Selfheal", -491.85, 1.59, 155.72},
	{"Oak", -471.38, 1.46, 189.22},
	{"Stone", -580.406, 1.629, -540.528},
	{"Marigold", -525.34, 4.86, -568.04},
	{"Stone", -559.97, 8.13, -488.18},
	{"Stone", -520.189, 6.109, -503.547},
	{"Oak", -552.64, 6.38, -468.76},
	{"WildRose", -534.43, 1.72, -403.4},
	{"Selfheal", -572.44, 1.25, -326.72},
	{"Stone", -570.09, 2.116, -355.76},
	{"Stone", -576.17, 2.7, -248.63},
	{"Stone", -573.58, 2.98, -192.41},
	{"Marigold", -568.63, 2.12, -213.06},
	{"Pine", -577.25, 6.67, -145.83},
	{"Stone", -548.49, 4.71, -169.81},
	{"WildRose", -538.55, 3.91, -179.64},
	{"Stone", -549.09, 7.53, -134.84},
	{"Marigold", -532.24, 8.26, -117.31},
	{"Oak", -568.95, 3.64, 70.12},
	{"Stone", -571.2, 7.54, 17.08},
	{"Stone", -559.31, 2.97, 112.57},
	{"Selfheal", -523.88, 1.79, 109.02},
	{"Oak", -582.27, 3.77, 108.8},
	{"Selfheal", -535.88, 2.2, 90.36},
	{"Oak", -528.27, 0.44, 155.72},
	{"Selfheal", -580.62, 8.65, -492.42},
	{"Stone", -626.32, 6.67, -465.95},
	{"Oak", -651.68, 4.63, -338.22},
	{"Stone", -624.87, 5.51, -358.59},
	{"Selfheal", -630.5, 5.58, -358.17},
	{"Marigold", -631.26, 5.06, -328.97},
	{"Oak", -639.88, 3.46, -258.16},
	{"Stone", -613.65, 4.71, -312.43},
	{"Selfheal", -598.53, 3.29, -297.24},
	{"Selfheal", -607.28, 3.36, -290.8},
	{"Pine", -594.68, 2.31, -236.36},
	{"Oak", -599.07, 2.05, -211.79},
	{"Pine", -638.24, 4.35, -144.71},
	{"Selfheal", -639.22, 4.97, -130.66},
	{"Pine", -597.82, 6.04, -152.08},
	{"Selfheal", -608.94, 4.22, -171.63},
	{"Stone", -602.15, 4.91, -165.89},
	{"Pine", -633.35, 5.671, -5.904},
	{"Oak", -652.91, 2.59, 8.54},
	{"Stone", -619.44, 8.26, -57.76},
	{"Marigold", -637.59, 7, -28.45},
	{"Stone", -618.09, 3.58, 66.38},
	{"Pine", -593.54, 4.06, 68.94},
	{"Stone", -588.6, 6.606, 25.04},
	{"Marigold", -588.05, 5.13, 39.79},
	{"Pine", -599.65, 4.52, 87.44},
	{"Pine", -616.95, 4, 110}
}
Suite.SeedNpcs = {
	["Assassin"] = Vector3.new(140, 3, -175),
	["MinerBrock"] = Vector3.new(130, 3, -175),
	["Ada"] = Vector3.new(35, 3, -175),
	["Merchant"] = Vector3.new(195, 3, 2825),
	["BountyHunter"] = Vector3.new(145, 3, -175),
	["Cook"] = Vector3.new(180, 3, -175),
	["RookieTrainer"] = Vector3.new(120, 3, -175),
	["Banker"] = Vector3.new(230, 3, 2825),
	["Blacksmith"] = Vector3.new(170, 3, -175),
	["Broker"] = Vector3.new(185, 3, -175),
	["Tailor"] = Vector3.new(175, 3, -175),
	["HerbalistHazel"] = Vector3.new(45, 3, -185)
}
Suite.SeedSpawns = {
	{Mob = "FrenzyBoar", Floor = 1, Point = Vector3.new(4, 4, -300)},
	{Mob = "FrenzyBoar", Floor = 1, Point = Vector3.new(352, 4, 65)},
	{Mob = "BurrowMole", Floor = 1, Point = Vector3.new(420, 3, -300)},
	{Mob = "FrenzyBoar", Floor = 1, Point = Vector3.new(-360, 4, 0)},
	{Mob = "ForestStag", Floor = 1, Point = Vector3.new(-170, 6, -560)},
	{Mob = "RazorbackBoar", Floor = 1, Point = Vector3.new(540, 3, -380)},
	{Mob = "Wolf", Floor = 1, Point = Vector3.new(600, 7.49909067, 60)},
	{Mob = "RuinKoboldTrooper", Floor = 1, Point = Vector3.new(-560, 11, -60)},
	{Mob = "ForestBear", Floor = 1, Point = Vector3.new(-700, 6, -500)},
	{Mob = "KoboldHound", Floor = 1, Point = Vector3.new(-650, 3, -240)}
}

function Suite.Position(Self, Object)
	if Object:IsA("BasePart") then return Object.Position end
	if Object:IsA("Model") then return Object:GetPivot().Position end
	if Object:IsA("CFrameValue") then return Self.Native.Mobs.cframeOf(Object).Position end
end

function Suite.RouteKey(Self, Kind, Point)
	return Kind .. ":" .. math.round(Point.X) .. ":" .. math.round(Point.Y) .. ":" .. math.round(Point.Z)
end

function Suite.TrackNode(Self, Model)
	if not Model:IsA("Model") or Self.Nodes[Model] then return end
	local Definition = Self.Native.Life.node(Model:GetAttribute("Node") or "")
	if not Definition or Definition.skill == "Looting" and not Self.Native.Life.Chests then return end
	local Point = Model:GetPivot().Position
	local Key = Self:RouteKey(Definition.id, Point)
	local Route = Self.Routes[Key] or {Id = Definition.id, Point = Point, Floor = Self.Native.Floor.here()}
	Self.Routes[Key] = Route
	if Route.Connection then Route.Connection:Disconnect() end
	Route.Model = Model
	Route.Bounds = nil
	Route.Depleted = Model:GetAttribute("Depleted") == true
	Self.Nodes[Model] = Route
	Self.RoutesAt = os.clock() + 3
	Route.Connection = Model:GetAttributeChangedSignal("Depleted"):Connect(function()
		local Depleted = Model:GetAttribute("Depleted") == true
		if Depleted and Route.Depleted == false then Route.ReadyAt = workspace:GetServerTimeNow() + Definition.respawn elseif not Depleted then Route.ReadyAt = nil end
		Route.Depleted = Depleted
	end)
end

function Suite.ValidTarget(Self, Object, PlayersAllowed)
	if not Object or not Object.Parent or Object == Player.Character then return false end
	if Object:GetAttribute("Dead") == true or Object:GetAttribute("Burrowed") == true or Object:GetAttribute("Untouchable") == true or Object:GetAttribute("Warded") == true then return false end
	if Self.Native.Predict.ally(Object) or Self.Native.Predict.immortal(Object) then return false end
	if Self.Settings.IgnoreParty and Self.Native.Predict.mate(Object) then return false end
	if Object:IsA("CFrameValue") then
		local Health = Object:GetAttribute("Health")
		return type(Health) == "number" and Health > 0
	end
	if not PlayersAllowed or not Players:GetPlayerFromCharacter(Object) then return false end
	local Humanoid = Object:FindFirstChildOfClass("Humanoid")
	return Humanoid ~= nil and Humanoid.Health > 0
end

function Suite.Box(Self, Object)
	if Object:IsA("CFrameValue") then return Self.Native.Mobs.boxOf(Object) end
	local Root = Object:FindFirstChild("HumanoidRootPart")
	if Root then return Root.CFrame, Vector3.new(3, 5, 3) end
end

function Suite.Nearest(Self, Range, MobId, IncludePlayers, Predicate)
	local _, Root = Self:Character()
	if not Root then return end
	local Best, Point, Distance
	local Targets = Self.Native.Mobs.handles()
	if IncludePlayers then for _, Other in Players:GetPlayers() do if Other ~= Player and Other.Character then table.insert(Targets, Other.Character) end end end
	for _, Target in Targets do
		if MobId and Target:GetAttribute("MobId") ~= MobId or not Self:ValidTarget(Target, IncludePlayers) or Predicate and not Predicate(Target) then continue end
		local Frame, Size = Self:Box(Target)
		if not Frame then continue end
		local Local = Frame:PointToObjectSpace(Root.Position)
		local Half = Size / 2
		local Nearest = Frame:PointToWorldSpace(Vector3.new(math.clamp(Local.X, -Half.X, Half.X), math.clamp(Local.Y, -Half.Y, Half.Y), math.clamp(Local.Z, -Half.Z, Half.Z)))
		local Current = (Nearest - Root.Position).Magnitude
		if Current <= Range and (not Distance or Current < Distance) then Best, Point, Distance = Target, Nearest, Current end
	end
	return Best, Point, Distance
end

function Suite.Visible(Self, Origin, Point, Target)
	local Ignore = {Player.Character}
	for _, Name in {"ClientFX", "BW_Projectiles"} do local Object = workspace:FindFirstChild(Name); if Object then table.insert(Ignore, Object) end end
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = Ignore
	Params.IgnoreWater = true
	local Hit = workspace:Raycast(Origin, Point - Origin, Params)
	if not Hit then return true end
	local Model = Target and (Target:IsA("CFrameValue") and Self.Native.Mobs.modelOf(Target) or Target)
	return Model ~= nil and Hit.Instance:IsDescendantOf(Model)
end

function Suite.SaveRoutes(Self)
	Self.RoutesAt = nil
	if type(writefile) ~= "function" then return end
	local Saved = {}
	for Key, Route in Self.Routes do Saved[Key] = {Id = Route.Id, Point = {Route.Point.X, Route.Point.Y, Route.Point.Z}, Floor = Route.Floor} end
	local Success, Failure = pcall(writefile, Self.RoutesFile, HttpService:JSONEncode(Saved))
	if not Success then Self.Failures.Routes = tostring(Failure) end
end

function Suite.Upvalues(Self, Function)
	local Read = getupvalues or debug and debug.getupvalues
	if type(Read) ~= "function" then return {} end
	local Success, Values = pcall(Read, Function)
	return Success and type(Values) == "table" and Values or {}
end

function Suite.Hook(Self, Target, Build)
	if type(hookfunction) ~= "function" then return false end
	local Original
	local Wrapper = Build(function(...) return Original(...) end)
	local Success, Result = pcall(hookfunction, Target, Wrapper)
	if not Success or type(Result) ~= "function" then return false end
	Original = Result
	table.insert(Self.Hooks, {Target = Target, Wrapper = Wrapper, Original = Original})
	return true
end

function Suite.Discover(Self)
	local PlayerScripts = Player:FindFirstChild("PlayerScripts")
	if PlayerScripts then for _, Name in {"CombatClient", "GatherClient", "FishingClient", "RangedClient"} do Self.Controllers[Name] = PlayerScripts:FindFirstChild(Name) end end
	local Specs = {
		Attack = {"CombatClient", "tryAttack", {"Attack", "WeaponType", "Combo"}}, Block = {"CombatClient", "startBlock", {"parryPress", "hold", "Block"}}, StopBlock = {"CombatClient", "stopBlock", {"tapBlock", "Block", "tap"}}, Dodge = {"CombatClient", "tryDodge", {"Dodge", "DodgeCancel"}},
		GatherStart = {"GatherClient", "start", {"Gather", "starting", "bestTool"}}, GatherStrike = {"GatherClient", "strike", {"Strike", "strikeWindow", "working"}}, FishingCast = {"FishingClient", "cast", {"Cast", "casting", "HumanoidRootPart"}}, FishingReel = {"FishingClient", "stepReel", {"Lost", "Land", "counted"}}, FishingDart = {"FishingClient", "nextDart", {"dartStart", "dartTime", "reach"}}, RangedAim = {"RangedClient", "aimPoint", {"ViewportPointToRay", "GetMouseLocation", "getTarget"}}
	}
	local Candidates = {}
	local Queued = {}
	local Scripts = {}
	for Name, Script in Self.Controllers do Scripts[Script] = Name end
	local function Add(Function)
		if type(Function) ~= "function" or Queued[Function] then return end
		Queued[Function] = true
		local Success, Env = pcall(getfenv, Function)
		local Name = Success and type(Env) == "table" and Scripts[Env.script]
		if Name then table.insert(Candidates, {Function = Function, Controller = Name}) end
	end
	if type(getconnections) == "function" then
		for _, Signal in {UserInputService.InputBegan, UserInputService.InputEnded, RunService.RenderStepped, Self.Remotes.LifeSkillEvent.OnClientEvent} do
			local Success, Connections = pcall(getconnections, Signal)
			if Success then for _, Connection in Connections do Add(Connection.Function) end end
		end
	end
	if type(getgc) == "function" then
		local Success, Values = pcall(getgc, true)
		if Success then
			for Index, Value in Values do
				Add(Value)
				if type(Index) == "number" and Index % 1500 == 0 then task.wait(); if Self.Dead then return end end
			end
		end
	end
	local Seen = {}
	local Index = 1
	while Index <= #Candidates and Index <= 24000 and not Self.Dead do
		local Candidate = Candidates[Index]
		local Function, ControllerName = Candidate.Function, Candidate.Controller
		Index += 1
		if Seen[Function] then continue end
		Seen[Function] = true
		if ControllerName then
			local Named, Name = pcall(debug.info, Function, "n")
			local Constants
			for Key, Spec in Specs do
				if Self.Bindings[Key] or Spec[1] ~= ControllerName then continue end
				local Matches = Named and Name == Spec[2]
				if not Matches and type(getconstants or debug.getconstants) == "function" and (not islclosure or islclosure(Function)) then
					if not Constants then local Read, Values = pcall(getconstants or debug.getconstants, Function); Constants = Read and Values or {} end
					Matches = true
					for _, Word in Spec[3] do if not table.find(Constants, Word) then Matches = false; break end end
				end
				if Matches then Self.Bindings[Key] = Function end
			end
			for _, Value in Self:Upvalues(Function) do Add(Value) end
		end
		if Index % 350 == 0 then task.wait() end
	end
	if Self.Bindings.FishingReel and not Self.ReelHook then
		for _, Value in Self:Upvalues(Self.Bindings.FishingReel) do
			if type(Value) == "table" and type(Value.progress) == "number" and type(Value.fish) == "number" and type(Value.speed) == "number" then Self.ReelState = Value end
		end
		if Self.ReelState then
			Self.ReelHook = Self:Hook(Self.Bindings.FishingReel, function(Original)
				return function(Dt)
					if not Self.Dead and Self.Flags.Fishing and Self.Activity and Self.Activity.Kind == "Fishing" and Self.Activity.StartedByUs and Self.ReelState and type(Dt) == "number" then Self:ReelControl(Dt) end
					return Original(Dt)
				end
			end)
		end
	end
	if Self.Bindings.RangedAim and not Self.AimHook then
		Self.AimHook = Self:Hook(Self.Bindings.RangedAim, function(Original)
			return function(Character)
				if not Self.Dead and Self.Flags.Silent then
					local Success, Point = pcall(Self.SilentPoint, Self, Character)
					if Success and Point then Self.Counts.Redirected += 1; return Point elseif not Success then Self.Failures.Aim = tostring(Point) end
				end
				return Original(Character)
			end
		end)
	end
	local Found = 0
	for _ in Self.Bindings do Found += 1 end
	Self.DiscoveryComplete = Found == 10 and Self.AimHook == true and Self.ReelHook == true
	Self.DiscoveryStatus = string.format("Native functions %d/%d · aim %s · reel %s", Found, 10, tostring(Self.AimHook == true), tostring(Self.ReelHook == true))
end

function Suite.GatherEntry(Self, Model)
	local Strike = Self.Bindings.GatherStrike
	if Strike then
		for _, Value in Self:Upvalues(Strike) do
			if type(Value) == "table" and type(Value[Model]) == "table" and Value[Model].model == Model then return Value[Model] end
		end
	end
end

function Suite.Intercept(Self, Origin, Point, Velocity, Speed, Gravity, Lifetime)
	if Speed <= 0 or Lifetime <= 0 then return end
	local Previous = 0.0001
	for Index = 1, 80 do
		local Time = 0.0001 + (Lifetime - 0.0001) * (Index / 80) ^ 1.5
		local Required = (Point + Velocity * Time - Origin) / Time - Gravity * (Time / 2)
		if Required.Magnitude <= Speed then
			local Low, High = Previous, Time
			for _ = 1, 22 do
				local Middle = (Low + High) / 2
				local Need = (Point + Velocity * Middle - Origin) / Middle - Gravity * (Middle / 2)
				if Need.Magnitude > Speed then Low = Middle else High = Middle end
			end
			local Launch = (Point + Velocity * High - Origin) / High - Gravity * (High / 2)
			return Launch.Unit, High
		end
		Previous = Time
	end
end

function Suite.SilentPoint(Self, Character)
	Self.AimTarget = nil
	if not Self:CanAct() or math.random(1, 100) > Self.Settings.HitChance then return end
	local Root = Character and Character:FindFirstChild("HumanoidRootPart")
	local Camera = workspace.CurrentCamera
	local Profile = Character and Self.Native.Ranged.of(Character:GetAttribute("HeldItem"))
	if not Root or not Camera or not Profile then return end
	local Charge = 1
	if Profile.charge then
		local Started = Character:GetAttribute("RangedDrawAt")
		if type(Started) ~= "number" then return end
		Charge = Self.Native.Ranged.drawn(Profile, workspace:GetServerTimeNow() - Started)
	end
	local Speed, Gravity = Self.Native.Ranged.flight(Profile, Charge)
	local Candidates = {}
	local Targets = Self.Settings.AimMobs and table.clone(Self.Native.Mobs.handles()) or {}
	if Self.Settings.AimPlayers then for _, Other in Players:GetPlayers() do if Other ~= Player and Other.Character then table.insert(Targets, Other.Character) end end end
	local Center = Camera.ViewportSize / 2
	for _, Target in Targets do
		if not Self:ValidTarget(Target, Self.Settings.AimPlayers) then continue end
		local Frame = Self:Box(Target)
		if not Frame or (Frame.Position - Root.Position).Magnitude > math.min(Profile.range, Self.Settings.AimRange) then continue end
		local Screen, Visible = Camera:WorldToViewportPoint(Frame.Position)
		local Cost = (Vector2.new(Screen.X, Screen.Y) - Center).Magnitude
		if Visible and Cost <= Self.Settings.Fov then table.insert(Candidates, {Target = Target, Cost = Cost, Frame = Frame}) end
	end
	table.sort(Candidates, function(A, B) return A.Cost < B.Cost end)
	local HeadFirst = math.random(1, 100) <= Self.Settings.HeadChance
	for Index, Candidate in Candidates do
		if Index > 8 then break end
		local Target = Candidate.Target
		local Points = {}
		local Velocity = Vector3.zero
		if Target:IsA("CFrameValue") then
			local Frame = Self.Native.Mobs.bodyOf(Target)
			table.insert(Points, Frame and Frame.Position or Candidate.Frame.Position)
			Velocity = Self.Native.Mobs.velocityOf(Target)
		else
			local Head = Target:FindFirstChild("Head")
			if HeadFirst and Head then table.insert(Points, Head.Position) end
			for _, Name in {"Torso", "UpperTorso", "LowerTorso", "Left Arm", "Right Arm", "Left Leg", "Right Leg"} do local Part = Target:FindFirstChild(Name); if Part then table.insert(Points, Part.Position) end end
			if not HeadFirst and Head then table.insert(Points, Head.Position) end
			local OtherRoot = Target:FindFirstChild("HumanoidRootPart")
			if OtherRoot then Velocity = OtherRoot.AssemblyLinearVelocity end
		end
		if typeof(Velocity) ~= "Vector3" or not (Velocity.Magnitude <= 200) then Velocity = Vector3.zero end
		for _, Point in Points do
			if not Self:Visible(Root.Position + Vector3.new(0, 1.5, 0), Point, Target) then continue end
			local Flat = Vector3.new(Point.X - Root.Position.X, 0, Point.Z - Root.Position.Z)
			if Flat.Magnitude < 0.01 then continue end
			local Facing = Flat.Unit
			local Origin, Direction, Flight, Aim
			for _ = 1, 3 do
				Origin = Self.Native.Ranged.muzzle(Profile, Root.Position, Facing)
				Direction, Flight = Self:Intercept(Origin, Point, Velocity, Speed, Vector3.new(0, -Gravity, 0), Self.Native.Ranged.LIFE)
				if not Direction then break end
				local Impact = Point + Velocity * Flight
				Aim = Origin + Direction * (Impact - Origin).Magnitude
				local Horizontal = Vector3.new(Aim.X - Root.Position.X, 0, Aim.Z - Root.Position.Z)
				if Horizontal.Magnitude > 0.01 then Facing = Horizontal.Unit end
			end
			if not Direction or (Point + Velocity * Flight - Origin).Magnitude > Profile.range then continue end
			local Clear, Previous = true, Origin
			for Segment = 1, 16 do
				local Position = Self.Native.Ranged.path(Origin, Direction * Speed, Gravity, Flight * Segment / 16)
				if (Position - Origin).Magnitude > Profile.range or not Self:Visible(Previous, Position, Target) then Clear = false; break end
				Previous = Position
			end
			if Clear then
				Self.AimTarget = Target
				Self.LastAim = {Weapon = Character:GetAttribute("HeldItem"), Flight = Flight, Speed = Speed, Gravity = Gravity, Charge = Charge, Target = Target.Name}
				return Aim
			end
		end
	end
end

function Suite.CombatStep(Self)
	if not Self:CanAct() then Self:Release(); return end
	if Self.Nav then return end
	local Character, Root = Self:Character()
	local Now = os.clock()
	if not Self.HeldSkill and not Self.Flags.MeleeMobs and not Self.Flags.MeleePlayers and not (Self.Activity and Self.Activity.Kind == "Quest" and Self.Activity.Enemy) then Self.ForcedTarget = nil; return end
	if Self.Native.LifeState.fishing or Self.Native.LifeState.gathering or Player:GetAttribute("Forging") == true or Character:GetAttribute("HeldItem") ~= nil then return end
	if Self.HeldSkill then
		if Now >= Self.HeldSkill.ReleaseAt and not Self.HeldSkill.Released then Self.Native.Hotbar.release(Self.HeldSkill.Slot); Self.HeldSkill.Released = true end
		if Now < Self.HeldSkill.Until then return end
		Self.HeldSkill = nil
	end
	local Target = Self.Activity and Self.Activity.Kind == "Quest" and Self.Activity.Enemy
	local QuestTarget = Target ~= nil
	if Target and not Self:ValidTarget(Target, false) then Target = nil end
	local Combo = Self.Native.Config.comboFor(Player:GetAttribute("WeaponType"), Player:GetAttribute("WeaponId"), Self.Native.Config.hasteOf(Player), Self.Native.Config.shieldOf(Player))
	local Range = math.huge
	for _, Move in Combo do local Reach = 0; for _, Hit in Move.hits do Reach = math.max(Reach, Hit.range) end; if Reach > 0 then Range = math.min(Range, Reach) end end
	if Range == math.huge then return end
	if not Target and (Self.Flags.MeleeMobs or Self.Flags.MeleePlayers) then
		Target = Self:Nearest(Range, nil, Self.Flags.MeleePlayers, function(Object) return Object:IsA("CFrameValue") and Self.Flags.MeleeMobs or not Object:IsA("CFrameValue") and Self.Flags.MeleePlayers end)
	end
	if not Target then Self.ForcedTarget = nil; return end
	local Frame, Size = Self:Box(Target)
	local Local = Frame:PointToObjectSpace(Root.Position)
	local Half = Size / 2
	local Nearest = Frame:PointToWorldSpace(Vector3.new(math.clamp(Local.X, -Half.X, Half.X), math.clamp(Local.Y, -Half.Y, Half.Y), math.clamp(Local.Z, -Half.Z, Half.Z)))
	if (Nearest - Root.Position).Magnitude > Range or not Self:Visible(Root.Position + Vector3.new(0, 1.5, 0), Nearest, Target) then return end
	if not QuestTarget and not (Self.Flags.MeleeMobs or Self.Flags.MeleePlayers) then return end
	Self.ForcedTarget, Self.ForcedUntil = Target, Now + 0.5
	Self.Native.Stand.face(Root, Frame.Position - Root.Position)
	if Self.Native.Hotbar.weaponAway() or Character:GetAttribute("Sheathed") == true then Self.Native.Hotbar.draw(); return end
	if Self.Flags.Skills and Now >= (Self.NextSkill or 0) then
		for Slot in Self.Native.Hotbar.slots do
			local Skill = Self.Native.Hotbar.skillAt(Slot)
			if not Skill or Skill.weapon ~= Player:GetAttribute("WeaponType") then continue end
			local Cooldown = Self.Native.Hotbar.skillView(Skill, Now)
			if Cooldown > 0 then continue end
			if not Self.Native.Config.berserkFree(Player) and (Player:GetAttribute("SP") or 0) + 0.5 < Self.Native.Config.skillCost(false) then continue end
			local Reach = 0
			for _, Hit in Skill.hits or {} do Reach = math.max(Reach, Hit.range or 0) end
			if Reach <= 0 or (Nearest - Root.Position).Magnitude > Reach then continue end
			local Hold = Skill.leap and Self.Native.Config.SkillHold.max or 0.05
			Self.HeldSkill = {Slot = Slot, ReleaseAt = Now + Skill.windup + Hold, Until = Now + Skill.windup + Hold + Skill.motion + (Skill.postDelay or 0) + (Skill.endlag or 0) + 0.2}
			Self.ForcedUntil = Self.HeldSkill.Until
			Self.NextSkill = Now + 0.4
			Self.Native.Hotbar.press(Slot)
			Self.CombatStatus = "Skill → " .. Skill.name
			return
		end
	end
	if not Self.Bindings.Attack then Self.CombatStatus = "Finding native attack function"; return end
	if Self.Bindings.Attack() then Self.Counts.Attacks += 1; Self.CombatStatus = "Attacking " .. tostring(Target:GetAttribute("DisplayName") or Target.Name) end
end

function Suite.QueueThreat(Self, Actor, Move, Direction, Delay)
	if not Self.Flags.Defence or not Actor or not Move or type(Move.hits) ~= "table" then return end
	local Target = Actor:IsA("Model") and (Self.Native.Mobs.handleOf(Actor) or Actor) or Actor
	if not Self:ValidTarget(Target, true) then return end
	local Frame = Self:Box(Target)
	if not Frame then return end
	local Facing = typeof(Direction) == "Vector3" and Direction or Frame.LookVector
	for _, Hit in Move.hits do
		if type(Hit.at) == "number" and type(Hit.range) == "number" and type(Hit.width) == "number" then
			if #Self.Threats >= 128 then table.remove(Self.Threats, 1) end
			table.insert(Self.Threats, {Actor = Target, At = os.clock() + (Delay or Move.windup or 0) + Hit.at, Hit = Hit, Direction = Facing, Unblockable = Move.unblockable == true})
		end
	end
end

function Suite.DefenceStep(Self)
	local Now = os.clock()
	if not Self.Flags.Defence then table.clear(Self.Threats) end
	for Index = #Self.Threats, 1, -1 do if Now > Self.Threats[Index].At + 0.2 then table.remove(Self.Threats, Index) end end
	if Self.BlockOwned and Now >= Self.BlockOwned then if Self.Bindings.StopBlock then Self.Bindings.StopBlock() end; Self.BlockOwned = nil end
	if not Self.Flags.Defence or not Self:CanAct() or Self.Native.LifeState.fishing or Self.Native.LifeState.gathering or Player:GetAttribute("Forging") == true then return end
	local _, Root = Self:Character()
	for Index = #Self.Threats, 1, -1 do
		local Threat = Self.Threats[Index]
		if Now > Threat.At + 0.2 or not Self:ValidTarget(Threat.Actor, true) then table.remove(Self.Threats, Index); continue end
		local Ping = math.clamp(Player:GetNetworkPing(), 0, 0.15)
		if Now < Threat.At - Self.Native.Config.Block.parryWindow * 0.5 - Ping or Threat.Done then continue end
		local Frame = Self:Box(Threat.Actor)
		local Facing = Vector3.new(Threat.Direction.X, 0, Threat.Direction.Z)
		if not Frame or Facing.Magnitude < 0.01 then continue end
		local HitFrame = CFrame.lookAt(Frame.Position, Frame.Position + Facing) * CFrame.new(0, 0, -Threat.Hit.range / 2)
		if not Self.Native.MobBox.overlaps(HitFrame, Vector3.new(Threat.Hit.width, Self.Native.Config.HitboxHeight, Threat.Hit.range), Root.CFrame, Vector3.new(3, 5, 3)) then continue end
		Threat.Done = true
		if Threat.Unblockable then
			local Away = Root.Position - Frame.Position
			if Self.Bindings.Dodge then Self.Bindings.Dodge(Away.Magnitude > 0.01 and Away.Unit or -Frame.LookVector) end
		elseif Self.Bindings.Block then
			Self:StopTravel()
			Self.Native.Stand.face(Root, Frame.Position - Root.Position)
			Self.Bindings.Block(true)
			Self.BlockOwned = Now + Self.Native.Config.Block.parryWindow + 0.05
		end
	end
end

function Suite.OnCombat(Self, Action, ...)
	if not Self.Flags.Defence and Action ~= "Refused" then return end
	local Args = table.pack(...)
	if Action == "Action" and Args[2] == "Combo" and typeof(Args[1]) == "Instance" then
		local Actor, Index, Weapon = Args[1], Args[3], Args[4]
		local Other = Actor:IsA("Model") and Players:GetPlayerFromCharacter(Actor)
		local Combo = type(Args[5]) == "string" and not Other and Self.Native.Config.comboTimedAs(Weapon, Args[5]) or Self.Native.Config.comboFor(Weapon, Other and Other:GetAttribute("WeaponId"), Self.Native.Config.hasteOf(Other), Self.Native.Config.shieldOf(Other))
		Self:QueueThreat(Actor, Combo and Combo[Index])
	elseif Action == "SkillMotion" and typeof(Args[1]) == "Instance" then
		local Skill = Self.Native.Skills[Args[2]]
		if Skill and Skill.leap and type(Args[3]) == "number" then Skill = Self.Native.Config.leapFor(Skill, Args[3]) end
		Self:QueueThreat(Args[1], Skill, nil, 0)
	elseif Action == "Telegraph" and typeof(Args[1]) == "Instance" and type(Args[2]) == "number" then
		local Actor = Args[1]:IsA("Model") and (Self.Native.Mobs.handleOf(Args[1]) or Args[1]) or Args[1]
		local Definition = Self.Native.MobData[Actor:GetAttribute("MobId") or ""]
		local Match, Matches = nil, 0
		for _, Attack in Definition and Definition.attacks or {} do
			if math.abs((Attack.telegraph or -1) - Args[2]) < 0.001 and (Attack.tell or "normal") == (Args[3] or "normal") then Match, Matches = Attack, Matches + 1 end
		end
		if Matches == 1 and Match.kind == "melee" and type(Match.range) == "number" and type(Match.width) == "number" then
			Self:QueueThreat(Actor, {windup = Args[2], unblockable = Match.tell == "unblockable", hits = {{at = 0, range = Match.range, width = Match.width}}}, Args[5])
		end
	elseif Action == "NPCFeint" or Action == "Feint" or Action == "Cancel" then
		local Actor = Args[1]
		for Index = #Self.Threats, 1, -1 do if Self.Threats[Index].Actor == Actor or Self.Native.Mobs.modelOf(Self.Threats[Index].Actor) == Actor then table.remove(Self.Threats, Index) end end
	elseif Action == "Refused" then
		Self.CombatStatus = "Native request refused: " .. tostring(Args[3] or Args[2] or Args[1])
	end
end

function Suite.StartActivity(Self, Kind, Target)
	Self.Activity = {Kind = Kind, Target = Target, Started = os.clock(), Phase = "travel", Deadline = os.clock() + 90}
	return Self.Activity
end

function Suite.NextRoute(Self, Skill)
	local _, Root = Self:Character()
	if not Root then return end
	local Definition = Self.Native.Life
	if Definition.Tools[Skill] and not Definition.bestTool(Skill, function(Id) for _, Item in Self.Native.Inventory.items do if Item.id == Id then return true end end; return false end) then return end
	local Best, Cost
	for Key, Route in Self.Routes do
		local Kind = Definition.node(Route.Id)
		local Selected = not next(Self.Settings.Resources) or Self.Settings.Resources["All resources"] or Self.Settings.Resources[Route.Id]
		if not Kind or Kind.skill ~= Skill or not Selected or Kind.proficiency > (Player:GetAttribute(Skill .. "Skill") or 0) or Route.Floor ~= Self.Native.Floor.here() then continue end
		local Distance = (Route.Point - Root.Position).Magnitude
		if Distance > Self.Settings.TravelRange or os.clock() < (Self.Backoff[Key] or 0) then continue end
		if Route.ReadyAt and workspace:GetServerTimeNow() < Route.ReadyAt then continue end
		if Route.Model and Route.Model.Parent and Route.Model:GetAttribute("Depleted") == true then continue end
		local Score = Distance + (Route.Model and Route.Model.Parent and 0 or 40)
		if not Cost or Score < Cost then Best, Cost = Route, Score end
	end
	return Best
end

function Suite.GatherWork(Self, Activity)
	local Route = Activity.Target
	local Model = Route.Model
	local _, Root = Self:Character()
	if not Self.Flags[Activity.Kind] then Self:FinishWork("Gathering automation off"); return end
	if Self.Native.Inventory.limit > 0 and Self.Native.Inventory.weight >= Self.Native.Inventory.limit then Self:FinishWork("Inventory full; gathering paused"); Self.NextWork = os.clock() + 3; return end
	if os.clock() > Activity.Deadline then Self.Backoff[Self:RouteKey(Route.Id, Route.Point)] = os.clock() + 20; Self:FinishWork("Gathering timed out; trying another node"); return end
	if Activity.Phase == "working" or Activity.Phase == "starting" then
		Self.WorkStatus = "Gathering " .. Route.Id .. " · waiting for strike beat"
		if Activity.Beat and workspace:GetServerTimeNow() >= Activity.Beat then
			Self:StrikeBeat(Activity, Activity.Beat)
		end
		if Activity.Phase == "starting" and os.clock() - Activity.SentAt > 3 then Self.Backoff[Self:RouteKey(Route.Id, Route.Point)] = os.clock() + 8; Self:FinishWork("Gather request unconfirmed; reconsidering node") end
		return
	end
	if not Model or not Model.Parent then
		local Arrived = Self:Travel(Route.Point + Vector3.new(0, 3, 0), 20)
		Self.WorkStatus = "Loading resource area · " .. Route.Id
		if Arrived then
			if not Activity.StreamAt then
				Activity.StreamAt = os.clock()
				task.spawn(function() pcall(Player.RequestStreamAroundAsync, Player, Route.Point, 3) end)
			elseif os.clock() - Activity.StreamAt > 4 then
				Self.Backoff[Self:RouteKey(Route.Id, Route.Point)] = os.clock() + 60
				Self:FinishWork("Resource unavailable here; checking another spawn")
			end
		end
		return
	end
	if Model:GetAttribute("Depleted") == true then Self:FinishWork("Node depleted"); return end
	Route.Point = Model:GetPivot().Position
	local Reach = Model:GetAttribute("Reach")
	if type(Reach) ~= "number" then Self:FinishWork("Node has no native interaction reach"); return end
	local Direction = Vector3.new(Root.Position.X - Route.Point.X, 0, Root.Position.Z - Route.Point.Z)
	if Direction.Magnitude < 0.01 then Direction = Vector3.new(0, 0, 1) end
	local Goal = Route.Point + Direction.Unit * math.max(Reach - 1, 1) + Vector3.new(0, 3, 0)
	if Self.Nav or Vector2.new(Root.Position.X - Route.Point.X, Root.Position.Z - Route.Point.Z).Magnitude > Reach or math.abs(Root.Position.Y - Route.Point.Y) > 14 then
		if not Self:Travel(Goal, 0.75) then Self.WorkStatus = "Travelling to " .. Route.Id; return end
	end
	local Entry = Self:GatherEntry(Model)
	if not Self.Bindings.GatherStart or not Entry then Self.WorkStatus = "Finding native gathering controller"; return end
	Self:StopTravel()
	Activity.Phase, Activity.SentAt = "starting", os.clock()
	Self.Bindings.GatherStart(Entry)
end

function Suite.StrikeBeat(Self, Activity, Beat)
	if Self.Dead or Self.Activity ~= Activity or not Self.Flags[Activity.Kind] or Activity.Beat ~= Beat then return end
	Activity.Beat = nil
	if Self.Bindings.GatherStrike then Self.Bindings.GatherStrike() else Self.Remotes.LifeSkillRequest:FireServer("Strike", workspace:GetServerTimeNow()) end
	Self.Counts.Strikes += 1
end

function Suite.ReelControl(Self, Dt)
	local State = Self.ReelState
	if not State or type(State.dartStart) ~= "number" or not Self.Bindings.FishingDart then return end
	local Now = os.clock()
	if Now - State.dartStart >= State.dartTime then Self.Bindings.FishingDart(Now) end
	local Reel = Self.Native.Life.Reel
	local Ratio = (Now - State.dartStart) / State.dartTime
	local Progress = math.clamp((Ratio - State.still) / math.max(1 - State.still, 0.001), 0, 1)
	local Ease = Progress * Progress * (3 - 2 * Progress)
	local Fish = State.from + (State.to - State.from) * Ease + math.sin(Now * 13) * Reel.wobble * (1 + State.strength)
	local Acceleration = State.held and Reel.accel or -Reel.accel
	State.speed = math.clamp(-Acceleration * Dt, -Reel.topSpeed, Reel.topSpeed)
	State.at = math.clamp(Fish, State.width / 2, 1 - State.width / 2)
	if State.run then State.tension = 0 end
end

function Suite.FindWater(Self)
	local _, Root = Self:Character()
	if not Root then return end
	local Best, Distance
	for _, Water in CollectionService:GetTagged("Water") do
		if not Water:IsA("BasePart") or not Water:IsDescendantOf(workspace) then continue end
		local Local = Water.CFrame:PointToObjectSpace(Root.Position)
		local Half = Water.Size / 2
		local Point = Water.CFrame:PointToWorldSpace(Vector3.new(math.clamp(Local.X, -Half.X + 0.2, Half.X - 0.2), Half.Y, math.clamp(Local.Z, -Half.Z + 0.2, Half.Z - 0.2)))
		local Flat = Vector3.new(Point.X - Root.Position.X, 0, Point.Z - Root.Position.Z)
		if Flat.Magnitude < Self.Native.Life.CastRange.min then
			local Look = Root.CFrame.LookVector * Vector3.new(1, 0, 1)
			if Look.Magnitude < 0.01 then Look = Vector3.new(0, 0, -1) end
			Point = Root.Position + Look.Unit * (Self.Native.Life.CastRange.min + 1)
			Local = Water.CFrame:PointToObjectSpace(Point)
			if math.abs(Local.X) >= Half.X or math.abs(Local.Z) >= Half.Z then continue end
			Point = Water.CFrame:PointToWorldSpace(Vector3.new(Local.X, Half.Y, Local.Z))
			Flat = (Point - Root.Position) * Vector3.new(1, 0, 1)
		end
		if Flat.Magnitude <= Self.Native.Life.CastRange.max and (not Distance or Flat.Magnitude < Distance) then Best, Distance = Point, Flat.Magnitude end
	end
	return Best
end

function Suite.FishingWork(Self, Activity)
	if not Self.Flags.Fishing then
		if Activity.StartedByUs then Self.Remotes.LifeSkillRequest:FireServer("Stop") end
		Self:FinishWork("Fishing automation off")
		return
	end
	if not Self.ReelHook or not Self.Bindings.FishingCast then Self.WorkStatus = "Fishing needs native function discovery and hookfunction"; Self:FinishWork(Self.WorkStatus); Self.NextWork = os.clock() + 3; return end
	if os.clock() > Activity.Deadline then
		if Activity.StartedByUs then Self.Remotes.LifeSkillRequest:FireServer("Stop") end
		Self:FinishWork("Fishing timed out; recasting when idle")
		return
	end
	if Activity.Phase == "waiting" or Activity.Phase == "reeling" then Self.WorkStatus = Activity.Phase == "reeling" and "Automatically reeling" or "Waiting for a bite"; return end
	local Character = Self:Character()
	if Character:GetAttribute("HeldItem") ~= Self.Native.Life.Rod then
		local Rod
		for _, Item in Self.Native.Inventory.items do if Item.id == Self.Native.Life.Rod then Rod = Item; break end end
		if not Rod then Self:FinishWork("Fishing rod required"); Self.NextWork = os.clock() + 3; return end
		if os.clock() >= (Activity.HoldAt or 0) then Activity.HoldAt = os.clock() + 1; Self.Remotes.InventoryRequest:FireServer("Hold", Rod.uid) end
		Self.WorkStatus = "Holding fishing rod"
		return
	end
	Self.RodOwned = true
	local Point = Self:FindWater()
	if not Point then Self:FinishWork("Stand within casting distance of water"); Self.NextWork = os.clock() + 3; return end
	Self:StopTravel()
	Activity.StartedByUs, Activity.Phase, Activity.Deadline = true, "waiting", os.clock() + 45
	Self.Bindings.FishingCast(Point)
end

function Suite.Makeable(Self, Recipe, FuelAllowed)
	if not Self.Native.Life.known(Recipe, Self.Native.Inventory.materials) or Recipe.proficiency > (Player:GetAttribute(Recipe.skill .. "Skill") or 0) then return 0 end
	local Amount = math.min(Self.Settings.Batch, Self.Native.Life.MaxBatch)
	for _, Input in Recipe.inputs do Amount = math.min(Amount, math.floor(Self:Count(Input.item) / Input.count)) end
	if Recipe.skill == "Smithing" and not FuelAllowed then
		local Furnace = ReplicatedStorage:FindFirstChild("Furnace")
		Amount = math.min(Amount, math.floor((Furnace and Furnace:GetAttribute("Fuel") or 0) / Self.Native.Life.Fuel.perMake + 0.000001))
	end
	return Amount
end

function Suite.CraftWork(Self, Activity)
	if not Self.Flags.Craft and not Activity.SentAt then Self:FinishWork("Crafting automation off"); return end
	local Recipe = Activity.Target
	local _, Root = Self:Character()
	if Activity.SentAt then
		Self.WorkStatus = "Crafting " .. Recipe.id .. " · awaiting confirmation"
		if os.clock() - Activity.SentAt > 18 then
			local Changed = Self:Count(Recipe.inputs[1].item) < Activity.BeforeInput
			if Changed then Self.Counts.Crafted += 1; Self:FinishWork("Craft confirmed by inventory") else Self.CraftUnconfirmed = true; Self:FinishWork("Unconfirmed craft; crafting paused until toggled off/on") end
		end
		return
	end
	if os.clock() > Activity.Deadline then Self:FinishWork("Craft preparation timed out"); Self.NextWork = os.clock() + 5; return end
	local Amount = Self:Makeable(Recipe, true)
	if Amount < 1 then Self:FinishWork("Recipe locked or ingredients unavailable"); Self.NextWork = os.clock() + 3; return end
	local Station, Distance
	for Object in Self.Stations do
		if not Object.Parent or Object:GetAttribute("Skill") ~= Recipe.skill then continue end
		local Point = Self:Position(Object)
		local Current = Point and (Point - Root.Position).Magnitude
		if Current and (not Distance or Current < Distance) then Station, Distance = Object, Current end
	end
	if not Station or Distance > 18 then Self:FinishWork("Stand beside a " .. Recipe.skill .. " station"); Self.NextWork = os.clock() + 3; return end
	if Recipe.skill == "Smithing" and Self:Makeable(Recipe, false) < Amount then
		if Self.Settings.AutoFuel then
			local Fuel
			for _, Id in Self.Native.Life.Fuel.order do if Self:Count(Id) > 0 then Fuel = Id; break end end
			if Fuel then
				if os.clock() >= (Activity.FuelAt or 0) then Activity.FuelAt = os.clock() + 1; Self.Remotes.LifeSkillRequest:FireServer("AddFuel", Fuel, 1) end
				Self.WorkStatus = "Refuelling forge"
				return
			end
		end
		Amount = Self:Makeable(Recipe, false)
		if Amount < 1 then Self:FinishWork("Forge needs fuel"); Self.NextWork = os.clock() + 3; return end
	end
	local Bar
	if Recipe.skill == "Smithing" then
		Bar = Self.Native.Forge.barFor(Station, Root.Position)
		if not Bar then Self:FinishWork("Forge working surface unavailable"); return end
		if Player.Character:GetAttribute("Sheathed") ~= true then
			if not Activity.SheatheAt or os.clock() - Activity.SheatheAt > 1 then Activity.SheatheAt = os.clock(); Self.Remotes.CombatRequest:FireServer("Sheathe", true) end
			return
		end
		local Torso = Player.Character:FindFirstChild("Torso")
		local Shoulder = Torso and Torso:FindFirstChild("Right Shoulder")
		local Rest = Shoulder and (Shoulder:GetAttribute("RestC1") or Shoulder.C1) or CFrame.new(-0.5, 0.5, 0)
		local Point = Self.Native.Forge.standFor(Bar, 1, Root.Position.Y - 3, Self.Native.Forge.reach(Rest.Position))
		Self:StopTravel()
		Self.ForgePrevious, Self.ForgeOwned = Player:GetAttribute("Forging"), true
		Player:SetAttribute("Forging", true)
		Self.Native.Stand.place(Root, Point, -Bar.ZVector)
		Self.Native.Stand.hold(Root)
	end
	Activity.SentAt, Activity.BeforeInput = os.clock(), Self:Count(Recipe.inputs[1].item)
	if Bar then Self.Remotes.LifeSkillRequest:FireServer("Craft", Recipe.id, Amount, Bar) else Self.Remotes.LifeSkillRequest:FireServer("Craft", Recipe.id, Amount) end
end

function Suite.OnLife(Self, Action, Actor, Object, Value)
	local Activity = Self.Activity
	if Action == "Crafted" and Activity and Activity.Kind == "Craft" and Activity.SentAt then
		if type(Actor) == "table" and Actor.ok then Self.Counts.Crafted += 1 end
		Self:FinishWork(type(Actor) == "table" and tostring(Actor.text or "Craft finished") or "Craft finished")
		return
	end
	if not Activity then return end
	if Action == "Refused" and Activity.Kind == "Fishing" then Self:FinishWork("Fishing refused: " .. tostring(Actor)); return end
	if Action == "GatherRefused" and Activity.Kind ~= "Fishing" and Activity.Kind ~= "Craft" and Activity.Kind ~= "Quest" then
		Self.Backoff[Self:RouteKey(Activity.Target.Id, Activity.Target.Point)] = os.clock() + 8
		Self:FinishWork("Gather refused: " .. tostring(Actor))
		return
	end
	if Actor ~= Player.Character then return end
	if Activity.Kind == "Fishing" then
		if Action == "Bite" and Activity.StartedByUs and not Activity.Hooked then
			Activity.Hooked = true
			Self.Remotes.LifeSkillRequest:FireServer("Hook")
		elseif Action == "Hooked" and Activity.StartedByUs then
			Activity.Phase, Activity.Deadline = "reeling", os.clock() + 35
		elseif Action == "Caught" then
			Self.Counts.Caught += 1
			Self:FinishWork("Caught " .. tostring(Object))
		elseif Action == "Stop" then
			Self:FinishWork("Fishing stopped")
		end
	elseif Activity.Kind == "Mining" or Activity.Kind == "Lumbering" or Activity.Kind == "Herbs" then
		if Object ~= Activity.Target.Model then return end
		if Action == "GatherStart" then Activity.Phase, Activity.Deadline = "working", os.clock() + 20
		elseif Action == "Beat" and type(Value) == "number" and Activity.LastBeat ~= Value then
			Activity.Deadline = os.clock() + 20
			Activity.Beat, Activity.LastBeat = Value, Value
			task.delay(math.max(0, Value - workspace:GetServerTimeNow()), function() Self:StrikeBeat(Activity, Value) end)
		elseif Action == "Gathered" then Self.Counts.Gathered += 1; Self:FinishWork("Gathered " .. Activity.Target.Id)
		elseif Action == "GatherStop" then Self:FinishWork("Gathering stopped") end
	end
end

function Suite.WorkStep(Self)
	if not Self:CanAct() then Self:StopTravel(); return end
	local Now = os.clock()
	local Activity = Self.Activity
	if not Activity and (Now < (Self.NextWork or 0) or Self.Native.LifeState.fishing or Self.Native.LifeState.gathering or Player:GetAttribute("Forging") == true) then return end
	if not Activity then
		local Kinds = {"Quest", "Mining", "Lumbering", "Herbs", "Fishing", "Craft"}
		for Offset = 1, #Kinds do
			local Index = ((Self.ScheduleIndex or 0) + Offset - 1) % #Kinds + 1
			local Kind = Kinds[Index]
			if not Self.Flags[Kind] then continue end
			local Target
			if Kind == "Quest" then Target = Self:SelectQuest()
			elseif Kind == "Mining" or Kind == "Lumbering" or Kind == "Herbs" then Target = Self:NextRoute(Kind == "Herbs" and "Alchemy" or Kind)
			elseif Kind == "Craft" and not Self.CraftUnconfirmed then Target = Self.RecipeChoices[Self.Settings.Recipe]
			elseif Kind == "Fishing" then Target = true end
			if Target then Self.ScheduleIndex = Index; Activity = Self:StartActivity(Kind, Target); break end
		end
	end
	if Self.RodOwned and (Activity and Activity.Kind ~= "Fishing" or not Activity and not Self.Flags.Fishing) then
		local Character = Self:Character()
		if Character:GetAttribute("HeldItem") == Self.Native.Life.Rod then
			if Now >= (Self.PutRodAt or 0) then Self.PutRodAt = Now + 1; Self.Remotes.InventoryRequest:FireServer("Hold", nil) end
			Self.WorkStatus = "Putting away fishing rod before changing activity"
			return
		end
		Self.RodOwned = nil
	end
	if not Activity then Self.WorkStatus = Self.CraftUnconfirmed and "Crafting paused: previous result unconfirmed" or "Waiting for an eligible activity, tool, recipe or quest"; return end
	if Activity.Kind == "Quest" then Self:QuestWork(Activity)
	elseif Activity.Kind == "Fishing" then Self:FishingWork(Activity)
	elseif Activity.Kind == "Craft" then Self:CraftWork(Activity)
	else Self:GatherWork(Activity) end
end

function Suite.HuntQuest(Self, Quest)
	if not Quest or Quest.floor and Quest.floor ~= Self.Native.Floor.here() then return false end
	local Found = false
	for _, Objective in Quest.objectives or {} do
		if Objective.kind ~= "kill" or type(Objective.mob) ~= "string" then return false end
		local Mob = Self.Native.MobData[Objective.mob]
		if Mob and Mob.boss and not Self.Settings.BossQuests then return false end
		Found = true
	end
	return Found
end

function Suite.SelectQuest(Self)
	local Selected = Self.QuestChoices[Self.Settings.Quest]
	if Selected then
		local State = Self.Native.Quests.state(Selected.id)
		if Self:HuntQuest(Selected) and (State == "available" or State == "active" or State == "ready") then return Selected end
		return
	end
	local Best, Score
	for Id, Quest in Self.Native.QuestData do
		if not Self:HuntQuest(Quest) or os.clock() < (Self.Backoff["quest:" .. Id] or 0) then continue end
		local State = Self.Native.Quests.state(Id)
		if State ~= "available" and State ~= "active" and State ~= "ready" then continue end
		local Value = (State == "ready" and 200000 or State == "active" and 100000 or 0) + (Quest.minLevel or 0) * 100 + math.min(Quest.reward and Quest.reward.xp or 0, 5000) / 100
		if not Score or Value > Score then Best, Score = Quest, Value end
	end
	return Best
end

function Suite.OnDialogue(Self, Action, Npc, Node, Params, Offers)
	local Activity = Self.Activity
	if Action ~= "Dialogue" or not Activity or Activity.Kind ~= "Quest" or Npc ~= Activity.Target.giver then return end
	if Node == "End" then Self.OwnDialogue = nil; return end
	local Definition = Self.Native.Npcs[Npc]
	local Row = Definition and Definition.nodes[Node]
	if not Row then return end
	if type(Offers) ~= "table" then Offers = {} end
	local Count = 0
	for Index, Offer in Offers or {} do
		if Offer.id == Activity.Target.id and Offer.state ~= "locked" then Self.PendingChoice = {Npc = Npc, Node = Node, Index = Index, At = os.clock() + 0.35, Activity = Activity}; return end
		Count += 1
	end
	for Index, Choice in Row.responses do
		if Choice.quest == Activity.Target.id and (Choice.action == "StartQuest" or Choice.action == "CompleteQuest") then
			Self.PendingChoice = {Npc = Npc, Node = Node, Index = Count + Index, At = os.clock() + 0.35, Activity = Activity}
			return
		end
	end
	Self.Remotes.QuestRequest:FireServer("Close")
	Self.OwnDialogue = nil
	if Self.Native.Quests.state(Activity.Target.id) == "active" or Self.Native.Quests.state(Activity.Target.id) == "ready" then
		Activity.TalkAt = os.clock() + 1
	else
		Self.Backoff["quest:" .. Activity.Target.id] = os.clock() + 20
		Self:FinishWork("Quest dialogue requires a manual step")
	end
end

function Suite.QuestWork(Self, Activity)
	local Quest = Activity.Target
	if not Self.Flags.Quest then
		if Self.OwnDialogue then Self.Remotes.QuestRequest:FireServer("Close"); Self.OwnDialogue = nil end
		Self.PendingChoice = nil
		Self:FinishWork("Quest automation off")
		return
	end
	if os.clock() > Activity.Deadline then Self.Backoff["quest:" .. Quest.id] = os.clock() + 15; Self:FinishWork("Quest action timed out; reconsidering route"); return end
	local Choice = Self.PendingChoice
	if Choice and Choice.Activity == Activity and os.clock() >= Choice.At then
		Self.PendingChoice = nil
		Self.Remotes.QuestRequest:FireServer("Choose", Choice.Npc, Choice.Node, Choice.Index)
		return
	end
	local State = Self.Native.Quests.state(Quest.id)
	if State == "available" or State == "ready" then
		Activity.Enemy = nil
		local Model = Self.Npcs[Quest.giver]
		local Point = Model and Model.Parent and Self:Position(Model) or Self.Native.Villagers.positions[Quest.giver] or Self.SeedNpcs[Quest.giver]
		if not Point then Self.Backoff["quest:" .. Quest.id] = os.clock() + 30; Self:FinishWork("Quest giver location is not known on this floor"); return end
		Self.WorkStatus = State == "ready" and "Returning quest · " .. Quest.name or "Accepting quest · " .. Quest.name
		if not Self:Travel(Point, 6) then return end
		if os.clock() >= (Activity.TalkAt or 0) then
			Activity.TalkAt = os.clock() + 3
			Self.OwnDialogue = true
			local Definition = Self.Native.Npcs[Quest.giver]
			local Villagers = ReplicatedStorage:FindFirstChild("Villagers")
			local Talk = Villagers and Villagers:FindFirstChild("Talk")
			if Talk and Definition and Definition.town then Talk:FireServer(Definition.town, Quest.giver, workspace:GetServerTimeNow()) end
			Self.Remotes.QuestRequest:FireServer("Talk", Quest.giver)
		end
		return
	end
	if State ~= "active" then Self:FinishWork("Quest completed or no longer available"); return end
	if Self.OwnDialogue then Self.Remotes.QuestRequest:FireServer("Close"); Self.OwnDialogue = nil end
	if Self.PendingChoice then Self.PendingChoice = nil end
	if Activity.Enemy and not Self:ValidTarget(Activity.Enemy, false) then Self:FinishWork("Hunt target defeated"); return end
	local Data = Self.Native.Quests.quests[Quest.id]
	local Objective
	local Step = Self.Native.Quests.currentStep(Quest.id)
	for Index, Entry in Quest.objectives do if (not Step or Step == Index) and (Data and Data.counts and Data.counts[Index] or 0) < Entry.count then Objective = Entry; break end end
	if not Objective then Self.WorkStatus = "Waiting for quest progress confirmation"; return end
	if Activity.Enemy and Activity.Enemy:GetAttribute("MobId") ~= Objective.mob then Activity.Enemy = nil end
	local Character, Root, Humanoid = Self:Character()
	local Target = Activity.Enemy or Self:Nearest(Self.Settings.TravelRange, Objective.mob, false)
	if not Target then
		local Spawn, Distance
		for _, Row in Self.SeedSpawns do
			if Row.Mob == Objective.mob and Row.Floor == Self.Native.Floor.here() then
				local Current = (Row.Point - Root.Position).Magnitude
				if not Distance or Current < Distance then Spawn, Distance = Row, Current end
			end
		end
		if not Spawn then Self.Backoff["quest:" .. Quest.id] = os.clock() + 15; Self:FinishWork("Waiting for " .. Objective.mob .. " to spawn"); return end
		Self.WorkStatus = "Checking spawn area · " .. Objective.mob
		if Self:Travel(Spawn.Point, 12) then
			Activity.ScoutAt = Activity.ScoutAt or os.clock()
			if os.clock() - Activity.ScoutAt > 12 then Self.Backoff["quest:" .. Quest.id] = os.clock() + 8; Self:FinishWork("Spawn area checked; waiting for enemies") end
		end
		return
	end
	Activity.Enemy = Target
	local Frame, Size = Self:Box(Target)
	if not Frame then return end
	local Combo = Self.Native.Config.comboFor(Player:GetAttribute("WeaponType"), Player:GetAttribute("WeaponId"))
	local Range = Combo[1] and Combo[1].hits[1] and Combo[1].hits[1].range or 6
	local Local = Frame:PointToObjectSpace(Root.Position)
	local Half = Size / 2
	local Point = Frame:PointToWorldSpace(Vector3.new(math.clamp(Local.X, -Half.X, Half.X), math.clamp(Local.Y, -Half.Y, Half.Y), math.clamp(Local.Z, -Half.Z, Half.Z)))
	Self.WorkStatus = "Hunting " .. tostring(Target:GetAttribute("DisplayName") or Objective.mob)
	if Self.Nav or (Point - Root.Position).Magnitude > Range * 0.85 then
		local Away = (Root.Position - Frame.Position) * Vector3.new(1, 0, 1)
		if Away.Magnitude < 0.01 then Away = Vector3.new(0, 0, 1) end
		local Stand = Frame.Position + Away.Unit * (math.max(Size.X, Size.Z) / 2 + Range * 0.55)
		local Clearance = Humanoid.HipHeight + Root.Size.Y / 2
		if Humanoid.RigType == Enum.HumanoidRigType.R6 then local Leg = Character:FindFirstChild("Left Leg"); Clearance += Leg and Leg.Size.Y or 2 end
		local Ground = Self.Native.Mobs.cframeOf(Target).Position.Y - (Target:GetAttribute("RootHeight") or 3)
		Stand = Vector3.new(Stand.X, Ground + Clearance, Stand.Z)
		Self:Travel(Stand, 2)
	else
		Self:StopTravel()
	end
end

function Suite.CollectEsp(Self)
	local _, Root = Self:Character()
	local Entries = {}
	if Root and Self.Ready then
		if Self.Flags.MobEsp then
			for _, Handle in Self.Native.Mobs.handles() do
				local Model = Self.Native.Mobs.modelOf(Handle)
				if Model and Model:IsDescendantOf(workspace) and Handle:GetAttribute("Dead") ~= true and (Handle:GetAttribute("Health") or 0) > 0 then
					local Frame, Size = Self.Native.Mobs.boxOf(Handle)
					table.insert(Entries, {Object = Handle, Model = Model, Frame = Frame, Size = Size, Name = Handle:GetAttribute("DisplayName") or Handle:GetAttribute("MobId") or Model.Name, Health = Handle:GetAttribute("Health"), Maximum = Handle:GetAttribute("MaxHealth")})
				end
			end
		end
		if Self.Flags.PlayerEsp then
			for _, Other in Players:GetPlayers() do
				local Model = Other.Character
				local Humanoid = Model and Model:FindFirstChildOfClass("Humanoid")
				local Part = Model and Model:FindFirstChild("HumanoidRootPart")
				if Other ~= Player and Part and Humanoid and Humanoid.Health > 0 then table.insert(Entries, {Object = Model, Model = Model, Frame = Part.CFrame, Size = Vector3.new(3, 5, 3), Name = Other.DisplayName, Health = Humanoid.Health, Maximum = Humanoid.MaxHealth}) end
			end
		end
		if Self.Flags.ResourceEsp then
			for Model, Route in Self.Nodes do
				if Model.Parent and Model:GetAttribute("Depleted") ~= true and (Route.Point - Root.Position).Magnitude <= Self.Settings.EspRange then
					if not Route.Bounds then Route.Bounds = {Model:GetBoundingBox()} end
					local Frame, Size = table.unpack(Route.Bounds)
					local Kind = Self.Native.Life.node(Route.Id)
					table.insert(Entries, {Object = Model, Model = Model, Frame = Frame, Size = Size, Name = Kind.name .. " · " .. Kind.skill .. " " .. Kind.proficiency})
				end
			end
		end
		if Self.Flags.QuestEsp then
			for Id, Model in Self.Npcs do
				if Model.Parent then
					local Definition = Self.Native.Npcs[Id]
					local _, State = Self.Native.Quests.offer(Definition)
					local Frame, Size = Model:GetBoundingBox()
					table.insert(Entries, {Object = Model, Model = Model, Frame = Frame, Size = Size, Name = Definition.name .. " · " .. tostring(State)})
				end
			end
		end
	end
	for _, Entry in Entries do Entry.Distance = (Entry.Frame.Position - Root.Position).Magnitude end
	table.sort(Entries, function(A, B) return A.Distance < B.Distance end)
	Self.EspEntries = Entries
end

function Suite.Render(Self)
	local Camera = workspace.CurrentCamera
	if not Camera then return end
	local Center = Camera.ViewportSize / 2
	Self.Circle.Position = UDim2.fromOffset(Center.X, Center.Y)
	Self.Circle.Size = UDim2.fromOffset(Self.Settings.Fov * 2, Self.Settings.Fov * 2)
	Self.Circle.Visible = Self.Flags.Silent == true
	local Visible = {}
	local Drawn = 0
	for _, Entry in Self.EspEntries or {} do
		if Drawn >= 100 or Entry.Distance > Self.Settings.EspRange then break end
		if not Entry.Model:IsDescendantOf(workspace) then continue end
		local _, OnScreen = Camera:WorldToViewportPoint(Entry.Frame.Position)
		if not OnScreen then continue end
		local Part = Entry.Model.PrimaryPart or Entry.Model:FindFirstChildWhichIsA("BasePart", true)
		if not Part then continue end
		Drawn += 1
		Visible[Entry.Object] = true
		local Visual = Self.Visuals[Entry.Object]
		if not Visual then
			Visual = {}
			Visual.Highlight = Instance.new("Highlight")
			Visual.Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			Visual.Highlight.FillTransparency = 0.85
			Visual.Highlight.OutlineTransparency = 0.1
			Visual.Highlight.Parent = Self.WorldVisuals
			Visual.Label = Instance.new("BillboardGui")
			Visual.Label.AlwaysOnTop = true
			Visual.Label.SizeOffset = Vector2.new(0, -0.5)
			Visual.Label.Parent = Self.WorldVisuals
			Visual.Text = Instance.new("TextLabel")
			Visual.Text.BackgroundTransparency = 1
			Visual.Text.Size = UDim2.new(1, 0, 1, -5)
			Visual.Text.Font = Enum.Font.GothamMedium
			Visual.Text.TextStrokeTransparency = 0.3
			Visual.Text.TextColor3 = Color3.new(1, 1, 1)
			Visual.Text.Parent = Visual.Label
			Visual.Bar = Instance.new("Frame")
			Visual.Bar.Size = UDim2.new(1, 0, 0, 3)
			Visual.Bar.Position = UDim2.new(0, 0, 1, -3)
			Visual.Bar.BackgroundColor3 = Color3.new(0, 0, 0)
			Visual.Bar.BackgroundTransparency = 0.4
			Visual.Bar.BorderSizePixel = 0
			Visual.Bar.Parent = Visual.Label
			Visual.Fill = Instance.new("Frame")
			Visual.Fill.BorderSizePixel = 0
			Visual.Fill.BackgroundTransparency = 0.2
			Visual.Fill.Parent = Visual.Bar
			Self.Visuals[Entry.Object] = Visual
		end
		Visual.Highlight.Adornee = Entry.Model
		local Color = Self.AimTarget == Entry.Object and Self.Flags.Silent and Color3.fromRGB(255, 80, 80) or Color3.new(1, 1, 1)
		Visual.Highlight.FillColor, Visual.Highlight.OutlineColor = Color, Color
		local Text = Entry.Name .. string.format(" · %.0f studs", Entry.Distance)
		if type(Entry.Health) == "number" and type(Entry.Maximum) == "number" then Text ..= string.format("\n%.0f / %.0f HP", Entry.Health, Entry.Maximum) end
		local Size = math.floor(14 * math.clamp(1 / (1 + Entry.Distance / 1500), 0.7, 1))
		if Visual.LastText ~= Text or Visual.LastSize ~= Size then
			Visual.LastText, Visual.LastSize = Text, Size
			Visual.Text.Text, Visual.Text.TextSize = Text, Size
			local Bounds = game:GetService("TextService"):GetTextSize(Text, Size, Enum.Font.GothamMedium, Vector2.new(600, 100))
			Visual.Label.Size = UDim2.fromOffset(math.max(70, Bounds.X + 10), Bounds.Y + 8)
		end
		local Half = Entry.Size / 2
		local Height = math.abs(Entry.Frame.RightVector.Y) * Half.X + math.abs(Entry.Frame.UpVector.Y) * Half.Y + math.abs(Entry.Frame.LookVector.Y) * Half.Z
		Visual.Label.Adornee = Part
		Visual.Label.StudsOffsetWorldSpace = Entry.Frame.Position - Part.Position + Vector3.new(0, -Height - 1.2, 0)
		Visual.Bar.Visible = type(Entry.Health) == "number" and type(Entry.Maximum) == "number" and Entry.Maximum > 0
		if Visual.Bar.Visible then local Fraction = math.clamp(Entry.Health / Entry.Maximum, 0, 1); Visual.Fill.Size = UDim2.fromScale(Fraction, 1); Visual.Fill.BackgroundColor3 = Color3.fromHSV(Fraction / 3, 0.85, 1) end
	end
	for Object, Visual in Self.Visuals do
		if not Visible[Object] then for _, Value in Visual do if typeof(Value) == "Instance" then Value:Destroy() end end; Self.Visuals[Object] = nil end
	end
end

if setthreadidentity then setthreadidentity(8) end
local Parts = {}
for Index = 1, 4 do Parts[Index] = game:HttpGet("https://raw.githubusercontent.com/theneutral0ne/wally-modified/305b055f1e18f140d82a8debe509c99d31423805/wally-modified-parts/part" .. Index .. ".lua") end
local Source = table.concat(Parts, "\n")
Source = Source:gsub("(\n%s*)(UserInputService%.[%w]+:Connect%b())", "%1table.insert(Library.InternalConnections, %2)")
Source = Source:gsub("Library%.GlobalToggleConnection = UserInputService%.InputBegan:Connect%(function%(Key, Gpe%)", "Library.NativeToggleInput = function(Key, Gpe)", 1)
Source = Source:gsub("end%);%s*table%.insert%(Library%.InternalConnections, Library%.GlobalToggleConnection%);", "end;\nLibrary.GlobalToggleConnection = UserInputService.InputBegan:Connect(Library.NativeToggleInput);\ntable.insert(Library.InternalConnections, Library.GlobalToggleConnection);", 1)
Source = Source:gsub("if Key.KeyCode == Enum.KeyCode.RightControl then", "if Key.KeyCode == Enum.KeyCode.RightControl or Key.KeyCode == Enum.KeyCode.RightShift then", 1)
Source = Source:gsub("if %(not Gpe%) then", "if not Gpe and not UserInputService:GetFocusedTextBox() then", 1)
Source = Source:gsub("math%.max%(48, math%.floor%(%(Available / TabCount%) %+ 0%.5%)%)", "math.max(1, math.floor(Available / TabCount))", 1)
local Chunk, Failure = loadstring(Source, "LinkStartWally")
assert(Chunk, Failure)
Suite.Library = Chunk()
local Library = Suite.Library
local Window = Library:CreateWindow("Link Start", {itemspacing = 2, persistwindow = false, usehiddengui = true, togglestyle = "checkmark"})
Library.RootGui.Name = "LinkStartSuite"
Library.RootGui.ResetOnSpawn = false
Library.RootGui.DisplayOrder = 1000000
Library.RootGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
Suite.Overlay = Instance.new("ScreenGui")
Suite.Overlay.Name = "LinkStartOverlay"
Suite.Overlay.ResetOnSpawn = false
Suite.Overlay.IgnoreGuiInset = true
Suite.Overlay.DisplayOrder = 999999
Suite.Overlay.Parent = Library.RootGui.Parent
Suite.WorldVisuals = Instance.new("Folder")
Suite.WorldVisuals.Name = "LinkStartVisuals"
Suite.WorldVisuals.Parent = workspace
Suite.Circle = Instance.new("Frame")
Suite.Circle.AnchorPoint = Vector2.new(0.5, 0.5)
Suite.Circle.BackgroundTransparency = 1
Suite.Circle.Visible = false
Suite.Circle.Parent = Suite.Overlay
local Corner = Instance.new("UICorner")
Corner.CornerRadius = UDim.new(1, 0)
Corner.Parent = Suite.Circle
local Stroke = Instance.new("UIStroke")
Stroke.Color = Color3.new(1, 1, 1)
Stroke.Transparency = 0.25
Stroke.Thickness = 1
Stroke.Parent = Suite.Circle
local Combat = Window:Tab("Combat")
local Farm = Window:Tab("Farm")
local Craft = Window:Tab("Craft")
local Esp = Window:Tab("ESP")
local Misc = Window:Tab("Misc")
local Tabs = {Combat = Combat, Farm = Farm, Craft = Craft, Esp = Esp, Misc = Misc}
for _, Row in {
	{"MeleeMobs", "NPC melee aura", "Combat"}, {"MeleePlayers", "Player melee aura", "Combat"}, {"Skills", "Use equipped skills with aura/farm", "Combat"}, {"Defence", "Auto parry / dodge supported attacks", "Combat"}, {"Silent", "Ranged silent aim", "Combat"},
	{"Quest", "Hunt quest autofarm", "Farm"}, {"Mining", "Ore autofarm", "Farm"}, {"Lumbering", "Wood autofarm", "Farm"}, {"Herbs", "Herb autofarm", "Farm"}, {"Fishing", "Auto fish / reel", "Farm"},
	{"Craft", "Auto craft selected recipe", "Craft"}, {"Repair", "Repair equipped weapon near smith", "Craft"},
	{"MobEsp", "Enemy ESP", "Esp"}, {"PlayerEsp", "Player ESP", "Esp"}, {"ResourceEsp", "Resource ESP", "Esp"}, {"QuestEsp", "Quest giver ESP", "Esp"}, {"Dailies", "Claim ready dailies / streak", "Misc"}, {"Heal", "Auto quick heal", "Misc"}
} do
	local Key, Label, Tab = table.unpack(Row)
	Suite.Flags[Key] = false
	Suite.Controls[Key] = Tabs[Tab]:Toggle(Label, {location = Suite.Flags, flag = Key, default = false}, function(Value)
		if Key == "Craft" and not Value then Suite.CraftUnconfirmed = nil end
		if not Value and (Key == "MeleeMobs" or Key == "MeleePlayers" or Key == "Skills" or Key == "Defence") then task.defer(function() Suite:Release() end) end
		if not Value and Key == "Silent" then Suite.AimTarget = nil end
	end)
end
Combat:Section("Ranged targeting")
Farm:Section("Hunt selection")
Suite.Controls.QuestChoice = Farm:Dropdown("Quest", {flag = "QuestChoice", list = {"Automatic"}}, function(Value) if Suite.Ready then Suite.Settings.Quest = Value; Suite.SaveAt = os.clock() + 0.75 end end)
Farm:Toggle("Include boss hunts", {location = Suite.Settings, flag = "BossQuests", default = Suite.Settings.BossQuests}, function() Suite.CatalogDirty = true; Suite.SaveAt = os.clock() + 0.75 end)
Suite.Controls.Resources = Farm:MultiSelectList("Resource selection", {flag = "ResourceChoices", list = {"All resources"}, default = {}}, function(Value) if Suite.Ready then Suite.Settings.Resources = table.clone(Value); Suite.SaveAt = os.clock() + 0.75 end end)
Farm:Label("Work toggles take turns. Travel crosses underground with float and noclip, then surfaces for interactions. Fishing needs nearby water; crafting uses your nearby station.", {height = 75, textSize = 11})
Craft:Section("Recipe queue")
Craft:Dropdown("Profession", {flag = "Profession", list = {"Smithing", "Cooking", "Alchemy", "Tailoring", "Woodworking"}, default = Suite.Settings.CraftSkill}, function(Value)
	if Value ~= Suite.Settings.CraftSkill then Suite.Settings.Recipe = "Select a recipe" end
	Suite.Settings.CraftSkill = Value
	Suite.CatalogDirty = true
	Suite.SaveAt = os.clock() + 0.75
end)
Suite.Controls.RecipeChoice = Craft:Dropdown("Recipe", {flag = "RecipeChoice", list = {"Select a recipe"}}, function(Value) if Suite.Ready then Suite.Settings.Recipe = Value; Suite.SaveAt = os.clock() + 0.75 end end)
Craft:Toggle("Refuel forge automatically", {location = Suite.Settings, flag = "AutoFuel", default = Suite.Settings.AutoFuel}, function() Suite.SaveAt = os.clock() + 0.75 end)
for _, Row in {{"AimPlayers", "Target players", Combat}, {"AimMobs", "Target enemies", Combat}, {"IgnoreParty", "Ignore party members", Combat}} do
	local Key, Label, Tab = table.unpack(Row)
	Tab:Toggle(Label, {location = Suite.Settings, flag = Key, default = Suite.Settings[Key]}, function() Suite.SaveAt = os.clock() + 0.75 end)
end
for _, Row in {
	{"Fov", "Aim circle radius", 30, 500, Combat}, {"HeadChance", "Player head targeting %", 0, 100, Combat}, {"HitChance", "Silent aim chance %", 0, 100, Combat}, {"AimRange", "Aim distance", 10, 600, Combat},
	{"TravelRange", "Maximum farm travel distance", 100, 5000, Farm}, {"TravelSpeed", "Tween speed (studs/sec)", 5, 30, Farm}, {"Batch", "Craft batch size", 1, 10, Craft}, {"RepairAt", "Repair below durability %", 1, 90, Craft}, {"EspRange", "ESP distance", 50, 3000, Esp}, {"HealAt", "Heal below HP %", 5, 90, Misc}
} do
	local Key, Label, Minimum, Maximum, Tab = table.unpack(Row)
	Suite.Controls[Key] = Tab:Slider(Label, {location = Suite.Settings, flag = Key, default = Suite.Settings[Key], min = Minimum, max = Maximum, precise = true, decimals = 0, step = 1}, function() Suite.SaveAt = os.clock() + 0.75 end)
end
Suite.Labels.Combat = Combat:Label("Loading native combat", {height = 65, textSize = 11})
Suite.Labels.Work = Farm:Label("Work off", {height = 65, textSize = 11})
Suite.Labels.Craft = Craft:Label("Select a known recipe. Smith upgrades are disabled in this build.", {height = 65, textSize = 11})
Suite.Labels.Status = Misc:Label(Suite.Status, {height = 80, textSize = 11})
Misc:Button("Retry native discovery", function() Suite.DiscoveryRetry = true end)
Misc:Button("Copy diagnostics", function()
	local Bindings = {}
	for Key in Suite.Bindings do table.insert(Bindings, Key) end
	table.sort(Bindings)
	local Message = "Link Start " .. Suite.Version .. "\n" .. Suite.Status .. "\n" .. Suite.CombatStatus .. "\n" .. Suite.WorkStatus .. "\n" .. Suite.DiscoveryStatus .. "\nBindings: " .. table.concat(Bindings, ", ") .. "\nCounts: " .. HttpService:JSONEncode(Suite.Counts) .. "\nAim: " .. HttpService:JSONEncode(Suite.LastAim or {}) .. "\nFailures: " .. HttpService:JSONEncode(Suite.Failures)
	if setclipboard then setclipboard(Message) else print(Message) end
end)
Misc:Button("Stop automation", function() for _, Key in {"MeleeMobs", "MeleePlayers", "Skills", "Defence", "Silent", "Quest", "Mining", "Lumbering", "Herbs", "Fishing", "Craft", "Repair", "Dailies", "Heal"} do Suite.Controls[Key]:Set(false) end end)
Misc:Button("Unload", function() Suite:Destroy() end)
local Launcher = Library:Create("TextButton", {Name = "Launcher", Parent = Library.RootGui, Text = "LS", Size = UDim2.fromOffset(46, 44), Position = UDim2.new(1, -12, 0, 12), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = Library.Options.btncolor, TextColor3 = Library.Options.textcolor, Font = Library.Options.font, TextSize = 15})
table.insert(Suite.Connections, Launcher.Activated:Connect(function() Library.NativeToggleInput({KeyCode = Enum.KeyCode.RightControl}, false) end))
local Touch, Slider, Drag, Start, Origin
local function Slide(Input)
	local Track = Slider.Root:FindFirstChild("Container", true)
	if not Track then return end
	local Ratio = math.clamp((Input.Position.X - Track.AbsolutePosition.X - 42) / math.max(1, Track.AbsoluteSize.X - 42), 0, 1)
	Slider:Set(Slider.Minimum + (Slider.Maximum - Slider.Minimum) * Ratio)
end
for _, Row in {{"Fov", 30, 500}, {"HeadChance", 0, 100}, {"HitChance", 0, 100}, {"AimRange", 10, 600}, {"TravelRange", 100, 5000}, {"TravelSpeed", 5, 30}, {"Batch", 1, 10}, {"RepairAt", 1, 90}, {"EspRange", 50, 3000}, {"HealAt", 5, 90}} do
	local Control = Suite.Controls[Row[1]]
	Control.Minimum, Control.Maximum = Row[2], Row[3]
	table.insert(Suite.Connections, Control.Root.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.Touch then Touch, Slider = Input, Control; Slide(Input) end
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
table.insert(Suite.Connections, UserInputService.WindowFocusReleased:Connect(function() Touch, Slider, Drag = nil, nil, nil end))
Window:Center()

function Suite.BuildCatalog(Self)
	Self.CatalogDirty = false
	local Profession = Self.Settings.CraftSkill
	local Quests = {"Automatic"}
	local QuestChoices, RecipeChoices = {}, {}
	for _, Quest in Self.Native.QuestData do
		if Self:HuntQuest(Quest) then local Label = Quest.name .. " [" .. Quest.id .. "]"; table.insert(Quests, Label); QuestChoices[Label] = Quest end
	end
	table.sort(Quests, function(A, B) if A == "Automatic" then return true elseif B == "Automatic" then return false else return A < B end end)
	local Resources = {"All resources"}
	for Id, Kind in Self.Native.Life.Nodes do if Kind.skill == "Mining" or Kind.skill == "Lumbering" or Kind.herb then table.insert(Resources, Id) end end
	table.sort(Resources)
	local Recipes = {"Select a recipe"}
	for Id, Recipe in Self.Native.Life.Recipes do
		if Recipe.skill == Profession and Self.Native.Life.known(Recipe, Self.Native.Inventory.materials) then
			local Definition = Self.Native.Items.Items[Recipe.item]
			local Label = (Definition and Definition.name or Recipe.item) .. " [" .. Id .. "]"
			table.insert(Recipes, Label)
			RecipeChoices[Label] = Recipe
		end
	end
	table.sort(Recipes)
	if Profession ~= Self.Settings.CraftSkill then return end
	Self.QuestChoices, Self.RecipeChoices = QuestChoices, RecipeChoices
	Self.CatalogSnapshot = {Quests = Quests, Recipes = Recipes, Resources = Resources}
	Self.CatalogPending = true
end

function Suite.RefreshCatalog(Self)
	local Catalog = Self.CatalogSnapshot
	if not Catalog then return end
	local QuestKey = table.concat(Catalog.Quests, "|")
	if Self.QuestListKey ~= QuestKey then Self.QuestListKey = QuestKey; Self.Controls.QuestChoice:Refresh(Catalog.Quests) end
	Self.Controls.QuestChoice:Set(table.find(Catalog.Quests, Self.Settings.Quest) and Self.Settings.Quest or "Automatic", false)
	if not Self.ResourcesListed then
		Self.ResourcesListed = true
		Self.Controls.Resources:Refresh(Catalog.Resources, false, false)
		Self.Controls.Resources:SetMany(Self.Settings.Resources, true, false)
	end
	local RecipeKey = table.concat(Catalog.Recipes, "|")
	if Self.RecipeListKey ~= RecipeKey then Self.RecipeListKey = RecipeKey; Self.Controls.RecipeChoice:Refresh(Catalog.Recipes) end
	Self.Controls.RecipeChoice:Set(table.find(Catalog.Recipes, Self.Settings.Recipe) and Self.Settings.Recipe or "Select a recipe", false)
	Self.CatalogPending = false
end

local NextUi, NextRender = 0, 0
table.insert(Suite.Connections, RunService.Heartbeat:Connect(function()
	if Suite.Dead or os.clock() < NextUi then return end
	if setthreadidentity then setthreadidentity(8) end
	NextUi = os.clock() + 0.25
	local Success, Failure = pcall(function()
		if Suite.SaveAt and os.clock() >= Suite.SaveAt then Suite:Save() end
		if Suite.Ready and Suite.CatalogPending then Suite:RefreshCatalog() end
		Suite.Labels.Combat:Refresh(Suite.CombatStatus .. "\n" .. Suite.DiscoveryStatus)
		Suite.Labels.Work:Refresh(Suite.WorkStatus .. (Suite.Nav and "\nUnderground travel · " .. tostring(Suite.Nav.Phase) or ""))
		Suite.Labels.Status:Refresh((Suite.Ready and Player:GetAttribute("InWorld") ~= true and "Enter the world to start automation" or Suite.Status) .. string.format("\nAttacks %d · Nodes %d · Fish %d · Crafts %d", Suite.Counts.Attacks, Suite.Counts.Gathered, Suite.Counts.Caught, Suite.Counts.Crafted))
	end)
	if not Success then Suite.Failures.Ui = tostring(Failure) else Suite.Failures.Ui = nil end
end))
table.insert(Suite.Connections, RunService.RenderStepped:Connect(function()
	if Suite.Dead or os.clock() < NextRender then return end
	if setthreadidentity then setthreadidentity(8) end
	NextRender = os.clock() + 1 / 20
	local Success, Failure = pcall(Suite.Render, Suite)
	if not Success then Suite.Failures.Render = tostring(Failure) else Suite.Failures.Render = nil end
end))

function Suite.UtilityStep(Self)
	if not Self:CanAct() then return end
	local Now = os.clock()
	local Character, Root, Humanoid = Self:Character()
	if Self.Flags.Heal and Humanoid.Health / Humanoid.MaxHealth * 100 <= Self.Settings.HealAt and Now >= (Self.HealAt or 0) and not Self.Native.LifeState.fishing and not Self.Native.LifeState.gathering and Player:GetAttribute("Forging") ~= true then
		Self.HealAt = Now + 6
		Self.Remotes.InventoryRequest:FireServer("QuickHeal")
	end
	if Self.Flags.Dailies and Now >= (Self.DailyAt or 0) then
		Self.DailyAt = Now + 3
		local Data = Self.Daily
		if not Data or Now >= (Self.DailyRefresh or 0) then Self.DailyRefresh = Now + 30; Self.Remotes.DailyRequest:FireServer("State") end
		if Data then
			if Data.streakClaimed == false and Now >= (Self.StreakAt or 0) then Self.StreakAt = Now + 30; Self.Remotes.DailyRequest:FireServer("Streak") end
			for Index, Offer in Data.offers or {} do
				if Offer.taken and not Offer.claimed and (Offer.have or 0) >= Offer.count and Now >= (Self.Backoff["daily:" .. Index] or 0) then Self.Backoff["daily:" .. Index] = Now + 15; Self.Remotes.DailyRequest:FireServer("Claim", Index); break end
			end
		end
	end
	if Self.Flags.Repair and Now >= (Self.RepairAt or 0) and not Self.Activity and not Self.Native.LifeState.gathering and not Self.Native.LifeState.fishing then
		local Weapon = Self.Native.Inventory.find(Self.Native.Inventory.equipment.Weapon)
		local Definition = Weapon and Self.Native.Items.Items[Weapon.id]
		if Weapon and Definition then
			local Maximum = Self.Native.Smith.maxDurability(Definition.durability or 0, Weapon.up)
			local Current = Weapon.durability or Maximum
			if Maximum > 0 and Current / Maximum * 100 <= Self.Settings.RepairAt then
				for Id, Model in Self.Npcs do
					if Model.Parent and Self.Native.Npcs[Id] and Self.Native.Npcs[Id].smith and (Self:Position(Model) - Root.Position).Magnitude <= 8 then
						Self.RepairAt = Now + 10
						Self.Remotes.SmithRequest:FireServer("Repair", Weapon.uid)
						break
					end
				end
			end
		end
	end
end

function Suite.TrackModel(Self, Object)
	if not Object:IsA("Model") then return end
	if type(Object:GetAttribute("Node")) == "string" then Self:TrackNode(Object) end
	local Id = Object:GetAttribute("NPCId")
	if type(Id) == "string" and Self.Native.Npcs[Id] then Self.Npcs[Id] = Object end
	if type(Object:GetAttribute("Skill")) == "string" then Self.Stations[Object] = true end
end

task.spawn(function()
	if setthreadidentity then setthreadidentity(2) end
	local Success, Failure = pcall(function()
		local Shared = ReplicatedStorage:WaitForChild("Shared", 30)
		local Scripts = Player:WaitForChild("PlayerScripts", 30)
		local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
		assert(Shared and Scripts and Remotes, "Game systems have not loaded")
		for Key, Name in {Life = "LifeSkillData", Config = "CombatConfig", Ranged = "RangedData", Items = "ItemData", QuestData = "QuestData", Npcs = "NPCData", Floor = "FloorData", Forge = "ForgeData", Smith = "SmithConfig", Skills = "SkillData", MobData = "MobData", MobBox = "MobBox"} do
			if Suite.Dead then return end
			local Module = Shared:WaitForChild(Name, 30)
			assert(Module and Module:IsA("ModuleScript"), "Missing native module " .. Name)
			Suite.Native[Key] = require(Module)
		end
		for Key, Name in {Mobs = "MobState", Inventory = "InventoryState", Hotbar = "HotbarState", Quests = "QuestState", LifeState = "LifeSkillState", Stand = "StandAt", Villagers = "VillagerState"} do
			if Suite.Dead then return end
			local Module = Scripts:WaitForChild(Name, 30)
			assert(Module and Module:IsA("ModuleScript"), "Missing native client module " .. Name)
			Suite.Native[Key] = require(Module)
		end
		local Combat = Scripts:WaitForChild("CombatClient", 30)
		assert(Combat, "Combat controller has not loaded")
		Suite.Native.Predict = require(Combat:WaitForChild("Predict", 30))
		Suite.Native.LockOn = require(Combat:WaitForChild("LockOn", 30))
		for _, Name in {"CombatClient", "GatherClient", "FishingClient", "RangedClient"} do Suite.Controllers[Name] = Scripts:FindFirstChild(Name) end
		for _, Name in {"CombatRequest", "CombatEvent", "LifeSkillRequest", "LifeSkillEvent", "QuestRequest", "QuestEvent", "InventoryRequest", "DailyRequest", "DailyEvent", "SmithRequest", "SmithEvent"} do Suite.Remotes[Name] = assert(Remotes:WaitForChild(Name, 30), "Missing remote " .. Name) end
		if Suite.Dead then return end
		local Original = Suite.Native.LockOn.getTarget
		local Wrapper = function(...)
			local Target = Suite.ForcedTarget
			if not Suite.Dead and Target and Target.Parent and os.clock() <= (Suite.ForcedUntil or 0) then
				local Model = Target:IsA("CFrameValue") and Suite.Native.Mobs.modelOf(Target) or Target
				if Model and Model.Parent then return Model end
			end
			return Original(...)
		end
		table.insert(Suite.Hooks, {Table = Suite.Native.LockOn, Key = "getTarget", Original = Original, Wrapper = Wrapper})
		Suite.Native.LockOn.getTarget = Wrapper
		for _, Row in Suite.SeedNodes do
			local Point = Vector3.new(Row[2], Row[3], Row[4])
			Suite.Routes[Suite:RouteKey(Row[1], Point)] = {Id = Row[1], Point = Point, Floor = 1}
		end
		Suite.SeedNodes = nil
		if type(readfile) == "function" then
			local Read, Text = pcall(readfile, Suite.RoutesFile)
			if Read then
				local Parsed, Values = pcall(HttpService.JSONDecode, HttpService, Text)
				if Parsed and type(Values) == "table" then
					for _, Row in Values do
						if type(Row) ~= "table" or not Suite.Native.Life.node(Row.Id or "") or type(Row.Point) ~= "table" or type(Row.Floor) ~= "number" then continue end
						local Valid = true
						for Index = 1, 3 do if type(Row.Point[Index]) ~= "number" or not (math.abs(Row.Point[Index]) < 1000000) then Valid = false end end
						if Valid then local Point = Vector3.new(table.unpack(Row.Point, 1, 3)); Suite.Routes[Suite:RouteKey(Row.Id, Point)] = {Id = Row.Id, Point = Point, Floor = Row.Floor} end
					end
				end
			end
		end
		table.insert(Suite.Connections, CollectionService:GetInstanceAddedSignal("GatherNode"):Connect(function(Object) Suite:TrackNode(Object) end))
		table.insert(Suite.Connections, CollectionService:GetInstanceRemovedSignal("GatherNode"):Connect(function(Object)
			local Route = Suite.Nodes[Object]
			if Route and Route.Model == Object then Route.Model = nil; if Route.Connection then Route.Connection:Disconnect(); Route.Connection = nil end end
			Suite.Nodes[Object] = nil
		end))
		table.insert(Suite.Connections, CollectionService:GetInstanceAddedSignal("NPC"):Connect(function(Object) Suite:TrackModel(Object) end))
		table.insert(Suite.Connections, CollectionService:GetInstanceAddedSignal("CraftStation"):Connect(function(Object) Suite.Stations[Object] = true end))
		table.insert(Suite.Connections, workspace.DescendantAdded:Connect(function(Object)
			if Object:IsA("Model") then task.defer(function() if not Suite.Dead and Object.Parent then Suite:TrackModel(Object) end end) end
		end))
		for _, Object in CollectionService:GetTagged("CraftStation") do Suite.Stations[Object] = true end
		for _, Object in CollectionService:GetTagged("GatherNode") do Suite:TrackNode(Object) end
		for Index, Object in workspace:GetDescendants() do
			if Suite.Dead then return end
			Suite:TrackModel(Object)
			if Index % 600 == 0 then task.wait() end
		end
		table.insert(Suite.Connections, Suite.Remotes.LifeSkillEvent.OnClientEvent:Connect(function(...) local Ok, Error = pcall(Suite.OnLife, Suite, ...); if not Ok then Suite.Failures.Life = tostring(Error) end end))
		table.insert(Suite.Connections, Suite.Remotes.QuestEvent.OnClientEvent:Connect(function(...) local Ok, Error = pcall(Suite.OnDialogue, Suite, ...); if not Ok then Suite.Failures.Quest = tostring(Error) end end))
		table.insert(Suite.Connections, Suite.Remotes.CombatEvent.OnClientEvent:Connect(function(...) local Ok, Error = pcall(Suite.OnCombat, Suite, ...); if not Ok then Suite.Failures.CombatEvents = tostring(Error) end end))
		table.insert(Suite.Connections, Suite.Remotes.DailyEvent.OnClientEvent:Connect(function(Action, Data) if Action ~= "JoinGroup" and type(Data) == "table" then Suite.Daily = Data end end))
		table.insert(Suite.Connections, Suite.Native.Inventory.Changed:Connect(function() Suite.CatalogDirty = true end))
		table.insert(Suite.Connections, Suite.Native.Quests.Changed:Connect(function() Suite.CatalogDirty = true end))
		Suite.CatalogDirty, Suite.Ready, Suite.Status = true, true, "Native systems ready"
	end)
	if not Success and not Suite.Dead then Suite.Status = "Initialization failed: " .. tostring(Failure); Suite.Failures.Initialize = tostring(Failure) end
end)

table.insert(Suite.Connections, Player.CharacterRemoving:Connect(function()
	Suite:Release()
	Suite:FinishWork("Waiting for respawn")
	Suite.PendingChoice, Suite.OwnDialogue = nil, nil
	table.clear(Suite.Threats)
end))
table.insert(Suite.Connections, Player.OnTeleport:Connect(function(State) if State == Enum.TeleportState.Started then Suite:Save(); if Suite.Ready then Suite:SaveRoutes() end; Suite:Release(); Suite:FinishWork() end end))

task.spawn(function()
	if setthreadidentity then setthreadidentity(2) end
	while not Suite.Dead do
		if Suite.Ready then
			if Suite.CatalogDirty and os.clock() >= (Suite.CatalogRetryAt or 0) then
				local Success, Failure = pcall(Suite.BuildCatalog, Suite)
				if not Success then Suite.CatalogDirty = true; Suite.CatalogRetryAt = os.clock() + 3; Suite.Failures.Catalog = tostring(Failure) else Suite.Failures.Catalog = nil end
			end
			for _, Method in {"DefenceStep", "WorkStep", "CombatStep", "UtilityStep", "CollectEsp"} do
				local Success, Failure = pcall(Suite[Method], Suite)
				if not Success then Suite.Failures[Method] = tostring(Failure); Suite.Status = Method .. ": " .. tostring(Failure); if Method == "WorkStep" then Suite:FinishWork("Work paused after an error"); Suite.NextWork = os.clock() + 3 end end
			end
			if Suite.RoutesAt and os.clock() >= Suite.RoutesAt then Suite:SaveRoutes() end
		end
		task.wait(0.05)
	end
end)

task.spawn(function()
	while not Suite.Dead do
		if Suite.Ready and (not Suite.DiscoveryComplete or Suite.DiscoveryRetry) then
			Suite.DiscoveryRetry = nil
			local Success, Failure = pcall(Suite.Discover, Suite)
			if not Success then Suite.DiscoveryStatus = "Native discovery: " .. tostring(Failure); Suite.Failures.Discovery = tostring(Failure) end
		end
		task.wait(Suite.DiscoveryComplete and 8 or 20)
	end
end)
