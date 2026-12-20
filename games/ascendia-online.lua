local Environment = getgenv and getgenv() or _G
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
while not game:IsLoaded() or not Players.LocalPlayer or not Players.LocalPlayer:FindFirstChild("PlayerGui") do task.wait() end
local Player = Players.LocalPlayer
local Previous = Environment.AscendiaSuite
if Previous then Previous:Destroy() end
local Suite = {
	Version = "1.12.0", Flags = {}, Settings = {Quest = "Automatic", FarmDepth = 6.5, TravelSpeed = 20, SpeedMultiplier = 1, MeleeRange = 25, RangedSpeedMultiplier = 1, FarmBuffs = true},
	Native = {}, Hooks = {}, Connections = {}, Attributes = {}, Mobs = {}, Controls = {}, Labels = {}, Visited = {}, QuestChoices = {}, Failures = {}, QuestBackoff = {}, QuestReceipts = {}, Rates = {Sent = {}, Allowed = {}, Hits = {}},
	Counts = {UseSent = 0, Allowed = 0, Rejected = 0, FireSent = 0, HitSent = 0, HitReplies = 0, ExplicitHitAccepts = 0, HpDecreases = 0, Redirected = 0, Queries = 0, DashBypasses = 0, DashSent = 0, DashAllowed = 0, DashRejected = 0, UseAttempts = 0, LocalGates = 0},
	Chests = {}, Buffs = Previous and Previous.Buffs or {}, ChestStatus = "Chest collection off", BuffStatus = "Farm buffs off",
	BossTimers = {}, BossProfiles = {}, BossCleared = {}, BossAreas = {}, BossBackoff = {}, QuestRemovals = {}, RootHalls = {}, TowerChecks = {}, TowerMobs = {},
	Status = "Loading native systems", CombatStatus = "Combat off", FarmStatus = "Farm off", LastReply = "None", NextAttack = 0, NextQuest = 0, NextEquip = 0,
	SettingsFile = "ascendia-settings-" .. game.PlaceId .. "-" .. Player.UserId .. ".json"
}
Environment.AscendiaSuite = Suite
local Bounds = {FarmDepth = {1, 50}, TravelSpeed = {10, 350}, SpeedMultiplier = {1, 2}, MeleeRange = {5, 30}, RangedSpeedMultiplier = {1, 3}}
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
for Key, Limit in Bounds do Suite.Settings[Key] = math.clamp(Suite.Settings[Key], Limit[1], Limit[2]) end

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

function Suite.CanAct(Self, IgnoreCombatStates)
	local Character = Self:Character()
	if not Self.Ready or not Character or Self.Dead then return false end
	if Player:GetAttribute("InCreator") or Player:GetAttribute("InSlotMenu") or Player:GetAttribute("ChoosingSlot") or GuiService.MenuIsOpen then return false end
	if Self.Native.Menu.IsOpen and not ((Self.Flags.Quest or Self.Flags.Boss or Self.Flags.Chests) and Player:GetAttribute("MenuTab") == "Inventory") then return false end
	if Character:GetAttribute("Mounted") or Character:GetAttribute("MountBusy") or Character:GetAttribute("WingFlying") then return false end
	return IgnoreCombatStates == true or not Self.Native.State.Has(Character, "Stunned") and not Self.Native.State.Has(Character, "DodgeCooldown")
end

function Suite.OwnAttribute(Self, Object, Key, Value)
	local Saved = Self.Attributes[Object]
	if not Saved then Saved = {}; Self.Attributes[Object] = Saved end
	local Entry = Saved[Key]
	local Current = Object:GetAttribute(Key)
	if not Entry then
		Entry = {Previous = Current}
		Saved[Key] = Entry
	elseif Current ~= Entry.Written then
		Entry.Previous = Current
	end
	Entry.Written = Value
	if Current ~= Value then Object:SetAttribute(Key, Value) end
end

function Suite.RestoreAttribute(Self, Object, Key)
	local Saved = Self.Attributes[Object]
	local Entry = Saved and Saved[Key]
	if not Entry then return end
	if Object:GetAttribute(Key) == Entry.Written then Object:SetAttribute(Key, Entry.Previous) end
	Saved[Key] = nil
	if not next(Saved) then Self.Attributes[Object] = nil end
end

function Suite.UpdateOwnership(Self)
	local Automatic = Self.Flags.Aura or Self.Flags.Quest or Self.Flags.Boss
	for _, Key in {"AutoM1", "AutoSkills"} do
		if Automatic then Self:OwnAttribute(Player, Key, false) else Self:RestoreAttribute(Player, Key) end
	end
	local Delay = Self:AttackDelay()
	if Automatic and Self:SpeedScale() > 1 and Delay then
		Self:OwnAttribute(Player, "DebugNoCooldowns", true)
		Self:OwnAttribute(Player, "DebugAttackSpeed", Delay)
		if Self.LastAttackAt then Self.NextAttack = Self.LastAttackAt + Delay end
	else
		Self:RestoreAttribute(Player, "DebugNoCooldowns")
		Self:RestoreAttribute(Player, "DebugAttackSpeed")
	end
end

function Suite.Destroy(Self)
	if Self.Dead then return end
	Self:CancelRootHalls()
	Self:BuffStep(true)
	Self.Dead = true
	task.spawn(function()
		if setthreadidentity then setthreadidentity(2) end
		for Index = 1, 100 do
			local Pending = false
			for _, Entry in Self.Buffs do if Entry.Owned or Entry.Pending then Pending = true; break end end
			if not Pending or Environment.AscendiaSuite and Environment.AscendiaSuite ~= Self then return end
			Self:BuffStep(true)
			task.wait(0.1)
		end
	end)
	Self:Save()
	Self:StopTravel()
	for _, Connection in Self.Connections do Connection:Disconnect() end
	for _, Hook in Self.Hooks do if Hook.Object[Hook.Key] == Hook.Wrapper then Hook.Object[Hook.Key] = Hook.Previous end end
	for Object, Saved in table.clone(Self.Attributes) do for Key in table.clone(Saved) do Self:RestoreAttribute(Object, Key) end end
	if setthreadidentity then setthreadidentity(8) end
	if Self.Overlay then Self.Overlay:Destroy() end
	if Self.Library then Self.Library:Destroy() end
	if Environment.AscendiaSuite == Self then Environment.AscendiaSuite = nil end
end

Suite.BoardSeeds = {
	["Plateau"] = Vector3.new(2409.45508, 63.4491806, -75.5949097),
	["Beach"] = Vector3.new(804.404846, 7.32830858, 62.4880447),
	["Town"] = Vector3.new(1602.27393, 8.75, -728.917175)
}

function Suite.Track(Self, Object)
	if Object:IsA("Model") and not Self.Mobs[Object] then Self.Mobs[Object] = {} end
end

function Suite.Hostile(Self, Model)
	if not Model or not Model.Parent or not Model:IsA("Model") or Model == Player.Character then return end
	if Players:GetPlayerFromCharacter(Model) or not Self.Alive or not Model:IsDescendantOf(Self.Alive) then return end
	if Model:GetAttribute("Summoned") or Model:GetAttribute("Summon") or Model:GetAttribute("Owner") ~= nil or Model:GetAttribute("OwnerUserId") ~= nil then return end
	local Mobs = Self.Alive:FindFirstChild("Mobs")
	if not Model:GetAttribute("MobType") and not (Mobs and Model:IsDescendantOf(Mobs)) or Model:GetAttribute("Friendly") or Model:GetAttribute("NonCombat") then return end
	local Humanoid = Model:FindFirstChildOfClass("Humanoid")
	local Root = Model:FindFirstChild("HumanoidRootPart")
	if not Humanoid or Humanoid.Health <= 0 or not Root or not Root:IsA("BasePart") or (Model:GetAttribute("IFramesUntil") or 0) > workspace:GetServerTimeNow() then return end
	return Root, Humanoid
end

function Suite.Contact(Self, Model, Origin)
	local Root = Model:FindFirstChild("HumanoidRootPart")
	local Box = Model:FindFirstChild("Hurtbox")
	if Box and Box:IsA("BasePart") then
		local Local = Box.CFrame:PointToObjectSpace(Origin)
		local Half = Box.Size / 2
		return Box.CFrame:PointToWorldSpace(Vector3.new(math.clamp(Local.X, -Half.X, Half.X), math.clamp(Local.Y, -Half.Y, Half.Y), math.clamp(Local.Z, -Half.Z, Half.Z)))
	end
	return Root and Root.Position
end

function Suite.Visible(Self, Origin, Part)
	if not Part or not Part.Parent then return false end
	local Ignore = {Player.Character}
	for _, Name in {"ClientVFX", "Mounts"} do local Object = workspace:FindFirstChild(Name); if Object then table.insert(Ignore, Object) end end
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = Ignore
	local Model = Part:FindFirstAncestorOfClass("Model")
	for _ = 1, 8 do
		local Hit = workspace:Raycast(Origin, Part.Position - Origin, Params)
		if not Hit or Model and Hit.Instance:IsDescendantOf(Model) then return true end
		if Hit.Instance.Transparency < 0.9 then return false end
		table.insert(Ignore, Hit.Instance)
		Params.FilterDescendantsInstances = Ignore
	end
	return false
end

function Suite.Closest(Self, Origin, Range, Mob, IgnoreVisibility, UndergroundOnly)
	local Target, Distance = nil, Range
	for Model in Self.Mobs do
		local Root = Self:Hostile(Model)
		if Root and (not Mob or (Model:GetAttribute("MobType") or Model.Name) == Mob) and (not UndergroundOnly or Self:FarmPosition(Model)) then
			local Point = Self:Contact(Model, Origin)
			local Cost = (Point - Origin).Magnitude
			if Cost <= Distance and (IgnoreVisibility or not Self.Profile or Self.Profile.Projectile and Self:Visible(Origin, Root) or not Self.Profile.Projectile and Self:ClearPath(Model, Origin)) then Target, Distance = Model, Cost end
		end
	end
	return Target, Distance
end

function Suite.StopTravel(Self, RestorePosition)
	local Travel = Self.Travel
	Self.Travel = nil
	if not Travel then return end
	if RestorePosition ~= false and Travel.Below and Travel.Root.Parent and Player.Character == Travel.Character and Travel.Humanoid.Health > 0 then
		local Position = Travel.Root.Position
		if Travel.Above then
			Position = Vector3.new(Position.X, math.max(Position.Y, Travel.Surface + Travel.Humanoid.HipHeight + Travel.Root.Size.Y / 2 + 0.2), Position.Z)
		else
			local Safe, Found = Self:GroundPoint(Travel.Root.Position + Vector3.new(0, (Travel.Depth or 0) + 4, 0))
			if Found and Position.Y < Safe.Y then Position = Safe elseif not Found then Position = Travel.Start.Position end
		end
		local Facing = Travel.Start.LookVector
		Facing = Vector3.new(Facing.X, 0, Facing.Z)
		if Facing.Magnitude < 0.1 then Facing = Vector3.new(0, 0, -1) end
		Travel.Root.CFrame = CFrame.lookAt(Position, Position + Facing)
	end
	if Travel.Orientation then Travel.Orientation:Destroy() end
	for _, Object in {Travel.Velocity, Travel.Attachment} do Object:Destroy() end
	for Part, Value in Travel.Collisions do if Part.Parent then Part.CanCollide = Value end end
	if Travel.Humanoid.Parent then Travel.Humanoid.AutoRotate = Travel.AutoRotate end
	if Travel.Root.Parent then Travel.Root.AssemblyLinearVelocity, Travel.Root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero end
end

function Suite.Move(Self, Point, Face, Target, UndergroundDepth, Above)
	local Character, Root, Humanoid = Self:Character()
	if not Character then return end
	if Self.Travel and Self.Travel.Character ~= Character then Self:StopTravel() end
	if not Self.Travel then
		local Attachment = Instance.new("Attachment")
		Attachment.Name = "AscendiaFarmAttachment"
		Attachment.Parent = Root
		local Velocity = Instance.new("LinearVelocity")
		Velocity.Name = "AscendiaFarmFloat"
		Velocity.Attachment0 = Attachment
		Velocity.RelativeTo = Enum.ActuatorRelativeTo.World
		Velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		Velocity.VectorVelocity = Vector3.zero
		Velocity.ForceLimitsEnabled = false
		Velocity.Parent = Root
		Self.Travel = {Character = Character, Root = Root, Humanoid = Humanoid, AutoRotate = Humanoid.AutoRotate, Start = Root.CFrame, Attachment = Attachment, Velocity = Velocity, Collisions = {}}
	end
	local Travel = Self.Travel
	if UndergroundDepth then
		if not Travel.Underground or Travel.Target ~= Target or not Target and (Point - Travel.Point).Magnitude > 1 then
			local Ground = Self:GroundY(Root.Position, Root.Position.Y + math.max(Travel.Depth or 0, UndergroundDepth))
			Travel.ProbeTop = math.max(Travel.ProbeTop or Root.Position.Y, Ground or Root.Position.Y)
			Travel.CruiseY = math.min(Root.Position.Y, Point.Y, Ground and Ground - 6.5 or math.huge)
			Travel.Stage = Self.Flags.CFrameTeleport and "Teleport" or "Down"
			Travel.ProbeAt = nil
		end
		Travel.Depth, Travel.Below = UndergroundDepth, true
	else
		Travel.CruiseY, Travel.Stage = nil, nil
	end
	Travel.Underground = UndergroundDepth ~= nil
	Travel.Above = Above == true
	local Ground = Target and Self.Mobs[Target] and Self.Mobs[Target].Ground
	Travel.Surface = Ground and Ground.Y or Point.Y + (UndergroundDepth or 0)
	Travel.ProbeTop = math.max(Travel.ProbeTop or Travel.Surface, Travel.Surface)
	Self.Travel.Point, Self.Travel.Face, Self.Travel.Target = Point, Face, Target
end

function Suite.Hold(Self, Surface)
	local Character, Root = Self:Character()
	if not Character then return end
	local Ground = Surface or Self:GroundY(Root.Position, Root.Position.Y + (Self.Travel and Self.Travel.Depth or 0))
	local Point = Vector3.new(Root.Position.X, Ground and math.min(Root.Position.Y, Ground - 6.5) or Root.Position.Y, Root.Position.Z)
	Self:Move(Point, nil, nil, 6.5)
end

function Suite.Cover(Self)
	local Character, Root = Self:Character()
	local Body = Self.BodyBounds
	if not Body or Body.Character ~= Character or os.clock() >= Body.At then
		local Frame, Size = Character:GetBoundingBox()
		local Center = Root.CFrame:PointToObjectSpace(Frame.Position)
		Body = {Character = Character, Clearance = math.max(1, -Center.Z + Size.Z / 2, Center.Y + Size.Y / 2) + 0.5, At = os.clock() + 0.5}
		Self.BodyBounds = Body
	end
	return Body.Clearance
end

function Suite.Stream(Self, Point)
	if Self.StreamPending or Self.StreamAt and os.clock() < Self.StreamAt then return end
	Self.StreamAt, Self.StreamPending = os.clock() + 2, true
	task.spawn(function()
		if not Self.Dead and (Self.Flags.Quest or Self.Flags.Boss or Self.ChestTarget) then
			local Success, Failure = pcall(Player.RequestStreamAroundAsync, Player, Point, 1)
			Self.Failures.Stream = not Success and tostring(Failure) or nil
		end
		Self.StreamPending = false
	end)
end

function Suite.FarmPosition(Self, Target)
	local TargetRoot = Self:Hostile(Target)
	if not TargetRoot or not Self.Profile then return end
	if Self.Flags.Quest and Self.TowerMobs[Target:GetAttribute("MobType")] then
		if Player:GetAttribute("InDungeon") ~= "RootHalls" then return nil, "Tower quests require native Root Halls entry" end
		local Empty, Reason = Self:TowerEmpty()
		if not Empty then return nil, Reason end
		local Copy = Self.RootHalls.Copy
		if not Copy or not Copy:IsDescendantOf(workspace) then return nil, "Root Halls copy has not loaded" end
		local Frame, Size = Copy:GetBoundingBox()
		local Point = Frame:PointToObjectSpace(TargetRoot.Position)
		if math.abs(Point.X) > Size.X / 2 + 4 or math.abs(Point.Y) > Size.Y / 2 + 4 or math.abs(Point.Z) > Size.Z / 2 + 4 then return nil, "Target is outside the entered Root Halls copy" end
	end
	local Box = Target:FindFirstChild("Hurtbox")
	if not Box or not Box:IsA("BasePart") then Box = TargetRoot end
	local Half = Box.Size / 2
	local Extent = math.abs(Box.CFrame.RightVector.Y) * Half.X + math.abs(Box.CFrame.UpVector.Y) * Half.Y + math.abs(Box.CFrame.LookVector.Y) * Half.Z
	local Bottom = Box.Position - Vector3.new(0, Extent, 0)
	local Record = Self.Mobs[Target] or {}
	local Cached = Record.Ground
	if not Cached or (Cached.Point - Bottom).Magnitude > 2 or os.clock() >= Cached.At then
		local Ground = Self:GroundY(Bottom, nil, 0.5)
		if not Ground or Ground < Bottom.Y and math.abs(Box.CFrame.UpVector.Y) < 0.99 then
			local CenterGround = Self:GroundY(Box.Position, nil, 0.5)
			if CenterGround and (not Ground or CenterGround > Bottom.Y) then Ground = CenterGround end
		end
		Cached = {Point = Bottom, Y = Ground, At = os.clock() + 0.1}
		Record.Ground = Cached
	end
	if not Cached.Y then Self:Stream(Bottom); return nil, "Terrain has not loaded" end
	local Clearance = Self:Cover()
	local Limit = math.max(0.5, Self:Reach() - 0.5)
	local Depth = math.clamp(Self.Settings.FarmDepth, 1, math.max(1, Limit))
	local Mob = Target:GetAttribute("MobType")
	if Mob == "Vorgath" or Mob == "Bramwell" then
		local Blocked, Reason = Self:TowerOccupied(Mob, TargetRoot.Position, Target)
		if Blocked then return nil, Reason end
		local Top = Box.Position + Vector3.new(0, Extent, 0)
		local Position = Top + Vector3.new(0, Depth, 0)
		local Area = Self.Native.Regions.At(TargetRoot.Position)
		if Self.Native.Regions.At(Position + Vector3.new(0, Clearance, 0)) ~= Area then return nil, "Farm height would expose the character outside the boss area" end
		if not Self:ClearPath(Target, Position) then return nil, "Intervening ceiling blocks the above-boss position" end
		return Position, Depth, TargetRoot, Top, true
	end
	local Guide = Record.Guide
	if Guide and os.clock() < Guide.At and (Guide.Bottom - Bottom).Magnitude < 0.25 and Guide.Setting == Self.Settings.FarmDepth and Guide.Range == Limit and Guide.Ground == Cached.Y and Guide.Cover == Clearance then return Guide.Position, Guide.Depth or Guide.Reason, TargetRoot, Bottom end
	local Position = Vector3.new(Bottom.X, math.min(Bottom.Y - Depth, Cached.Y - Clearance), Bottom.Z)
	if (Self:Contact(Target, Position) - Position).Magnitude > Limit then
		local Near = Vector3.new(Bottom.X, math.min(Bottom.Y - 1, Cached.Y - Clearance), Bottom.Z)
		if (Self:Contact(Target, Near) - Near).Magnitude > Limit then return nil, "No reachable underground position" end
		local Low, High = 1, Depth
		for Index = 1, 10 do
			local Middle = (Low + High) / 2
			local Point = Vector3.new(Bottom.X, math.min(Bottom.Y - Middle, Cached.Y - Clearance), Bottom.Z)
			if (Self:Contact(Target, Point) - Point).Magnitude <= Limit then Low = Middle else High = Middle end
		end
		Position = Vector3.new(Bottom.X, math.min(Bottom.Y - Low, Cached.Y - Clearance), Bottom.Z)
	end
	if not Self:ClearPath(Target, Position) then
		local Near = Vector3.new(Bottom.X, math.min(Bottom.Y - 1, Cached.Y - Clearance), Bottom.Z)
		if not Self:ClearPath(Target, Near) then
			Record.Guide = {At = os.clock() + 0.2, Bottom = Bottom, Setting = Self.Settings.FarmDepth, Range = Limit, Ground = Cached.Y, Cover = Clearance, Reason = "Intervening geometry blocks the covered position"}
			return nil, Record.Guide.Reason
		end
		local Low, High = Near.Y, Position.Y
		for Index = 1, 8 do
			local Middle = (Low + High) / 2
			if Self:ClearPath(Target, Vector3.new(Bottom.X, Middle, Bottom.Z)) then Low = Middle else High = Middle end
		end
		Position = Vector3.new(Bottom.X, Low, Bottom.Z)
	end
	Record.Guide = {At = os.clock() + 0.2, Bottom = Bottom, Setting = Self.Settings.FarmDepth, Range = Limit, Ground = Cached.Y, Cover = Clearance, Position = Position, Depth = Bottom.Y - Position.Y}
	return Position, Bottom.Y - Position.Y, TargetRoot, Bottom
end

function Suite.TravelGround(Self, Point, Reference)
	local Travel = Self.Travel
	local Ground = Self:GroundY(Point, Reference, 0.5)
	local Top = math.max(Reference, Travel.ProbeTop or Reference)
	if not Ground and Top > Reference + 0.5 then Ground = Self:GroundY(Point, Top, 0.5) end
	if not Ground and (not Travel.RecoverAt or os.clock() >= Travel.RecoverAt) then
		Travel.RecoverAt = os.clock() + 0.5
		for _, Lift in {32, 128, 512, 2048} do
			Ground = Self:GroundY(Point, Top + Lift, 0.5)
			if Ground then break end
		end
	end
	if Ground then Travel.ProbeTop = math.max(Travel.ProbeTop or Ground, Ground) end
	return Ground
end

function Suite.TravelInfo(Self)
	local Travel = Self.Travel
	if not Travel then return "Travel idle" end
	return string.format("Travel: %s · %s · %.0f studs left\nY %.1f → %.1f · probe %.1f", Travel.Reason or "Moving", Travel.Stage or "Direct", (Travel.Point - Travel.Root.Position).Magnitude, Travel.Root.Position.Y, Travel.Point.Y, Travel.ProbeTop or Travel.Root.Position.Y)
end

function Suite.StepTravel(Self, Delta)
	local Travel = Self.Travel
	if not Travel then return end
	local Entry = Self.RootHalls
	if Entry.Action then
		if not (Self.Flags.Boss or Self.Flags.Quest and (Entry.QuestMob or Entry.Action == "Leave" and Entry.Leaving)) or Player.Character ~= Entry.Character or Travel.Humanoid.Health <= 0 or Self.Dead then Self:CancelRootHalls(); Self:StopTravel(false); return end
		if Player:GetAttribute("PortalAt") ~= Entry.PortalAt or Player:GetAttribute("InDungeon") ~= Entry.Dungeon then Self:StopTravel(false) end
		return
	end
	if not (Self.Flags.Quest or Self.Flags.Boss or Self.Flags.Chests and Self.ChestTarget) or not Self:CanAct(true) or Player.Character ~= Travel.Character or not Travel.Root.Parent then Self:StopTravel(); return end
	if Travel.Target then
		Self:Weapon()
		local Point, Depth, TargetRoot, Face, Above = Self:FarmPosition(Travel.Target)
		if Point then
			Travel.Point, Travel.Depth, Travel.Face, Travel.Below = Point, Depth, Face, true
			Travel.Above = Above == true
			Travel.Surface = Self.Mobs[Travel.Target].Ground.Y
			Travel.ProbeTop = math.max(Travel.ProbeTop or Travel.Surface, Travel.Surface)
		else
			local Surface = Travel.Above and Travel.Surface
			Travel.Target, Self.FarmTarget = nil, nil
			Travel.Point, Travel.Face = Travel.Root.Position, nil
			if Surface then Self.Target, Self.ShotPart = nil, nil; Self:Hold(Surface) end
		end
	end
	for _, Part in Travel.Character:GetDescendants() do
		if Part:IsA("BasePart") then
			if Travel.Collisions[Part] == nil then Travel.Collisions[Part] = Part.CanCollide end
			Part.CanCollide = false
		end
	end
	Travel.Humanoid.AutoRotate = false
	Travel.Root.AssemblyLinearVelocity, Travel.Root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
	if not Self:CanAct() then Travel.Reason = Self.Native.State.Has(Player.Character, "Stunned") and "Stunned" or "Dodge cooldown"; return end
	Travel.Reason = nil
	local Goal = Travel.Point
	local Clearance = math.max(Travel.Target and 0 or 6.5, Self:Cover())
	local Teleport = Self.Flags.CFrameTeleport == true
	if Travel.Teleport ~= Teleport then
		Travel.Teleport, Travel.ProbeAt = Teleport, nil
		Travel.Stage = Teleport and "Teleport" or Travel.Underground and "Down" or nil
		Travel.CruiseY = math.min(Travel.CruiseY or Travel.Root.Position.Y, Travel.Root.Position.Y, Goal.Y)
	end
	if Travel.Underground then
		local Offset = Vector3.new(Goal.X - Travel.Root.Position.X, 0, Goal.Z - Travel.Root.Position.Z)
		local Horizontal = Offset.Magnitude
		if not Travel.ProbeAt or os.clock() >= Travel.ProbeAt then
			Travel.ProbeAt = os.clock() + 0.1
			local Reference = math.max(Travel.Root.Position.Y + (Travel.Depth or 0), Travel.Surface)
			local Ahead = Travel.Root.Position
			if Horizontal > 0.05 then Ahead += Offset.Unit * math.min(Horizontal, Self.Settings.TravelSpeed * 0.25 + 4) end
			Travel.GroundY = Self:TravelGround(Travel.Root.Position, Reference)
			Travel.AheadY = Self:TravelGround(Ahead, Reference)
			Travel.GoalY = Self:GroundY(Goal, Travel.Surface, 0.5)
		end
		if not Travel.GoalY and Horizontal < 128 then Self:Stream(Vector3.new(Goal.X, Travel.Surface, Goal.Z)) end
		if Travel.GoalY then Goal = Vector3.new(Goal.X, Travel.Above and Goal.Y or math.min(Goal.Y, Travel.GoalY - Clearance), Goal.Z) else Goal = Vector3.new(Goal.X, math.min(Goal.Y, Travel.Root.Position.Y, Travel.CruiseY), Goal.Z) end
		if not Teleport then
			local Following = Travel.Target ~= nil and Horizontal <= 4
			local Ceiling = math.min(Travel.GroundY or math.huge, Travel.AheadY or math.huge) - math.max(Clearance, Following and 0 or 6.5)
			if Horizontal > 0.05 and not (Travel.Above and Following) and (Travel.Root.Position.Y > Ceiling + 0.05 or Travel.Stage == "Up" and not Following) then
				Travel.CruiseY = math.min(Travel.CruiseY, Goal.Y, Ceiling)
				Travel.Stage = "Down"
			end
			if Travel.Stage == "Down" and Travel.Root.Position.Y <= Travel.CruiseY + 0.05 then Travel.Stage = "Across" end
			if Travel.Stage == "Across" and Horizontal <= 0.05 and Travel.GoalY then Travel.Stage = "Up" end
			if Travel.Stage == "Down" then Goal = Vector3.new(Travel.Root.Position.X, Travel.CruiseY, Travel.Root.Position.Z) elseif Travel.Stage == "Across" then Goal = Vector3.new(Goal.X, Travel.CruiseY, Goal.Z) end
		end
	end
	local Offset = Goal - Travel.Root.Position
	local Distance = Offset.Magnitude
	if Distance <= 0.05 then Travel.Reason = Travel.Underground and not Travel.GoalY and "Loading destination terrain" or "Holding position" end
	local Position = Travel.Root.Position
	if Teleport then Position = Goal elseif Distance > 0.05 then Position += Offset.Unit * math.min(Distance, Self.Settings.TravelSpeed * math.min(Delta, 0.1)) end
	if Teleport and not Travel.GoalY and Travel.Underground then Travel.Reason = "Loading destination terrain"; Self:Stream(Vector3.new(Goal.X, Travel.Surface, Goal.Z)) end
	if Travel.Underground and not Teleport and not (Travel.Above and Travel.Stage == "Up") then
		local Horizontal = Vector3.new(Position.X - Travel.Root.Position.X, 0, Position.Z - Travel.Root.Position.Z).Magnitude
		if Horizontal > 0.05 then
			local Steps = math.ceil(Horizontal / 4)
			for Index = 1, Steps do
				local Sample = Travel.Root.Position:Lerp(Position, Index / Steps)
				local Ground = Self:TravelGround(Sample, math.max(Travel.Root.Position.Y + (Travel.Depth or 0), Sample.Y, Travel.Surface))
				if not Ground then
					Travel.Reason = "Crossing open span"
					Self:Stream(Vector3.new(Sample.X, Travel.ProbeTop, Sample.Z))
				elseif Sample.Y > Ground - Clearance then
					Travel.Reason = "Descending below terrain"
					Travel.CruiseY = math.min(Travel.CruiseY, Ground - Clearance)
					Travel.Stage = "Down"
					Position = Travel.Root.Position
					Position -= Vector3.new(0, math.min(math.max(0, Position.Y - Travel.CruiseY), Self.Settings.TravelSpeed * math.min(Delta, 0.1)), 0)
					break
				end
			end
		end
	end
	local Face = Travel.Face or Travel.Point
	local Melee = Travel.Target ~= nil and Self.Profile ~= nil and not Self.Profile.Projectile
	local Frame
	if Melee and (Face - Position).Magnitude > 0.1 then
		local Direction = (Face - Position).Unit
		Frame = CFrame.lookAt(Position, Face, math.abs(Direction.Y) > 0.95 and Vector3.new(0, 0, 1) or Vector3.new(0, 1, 0))
	else
		Face = Vector3.new(Face.X, Position.Y, Face.Z)
		local Facing = Vector3.new(Travel.Start.LookVector.X, 0, Travel.Start.LookVector.Z)
		if Facing.Magnitude < 0.1 then Facing = Vector3.new(0, 0, -1) end
		Frame = (Face - Position).Magnitude > 0.1 and CFrame.lookAt(Position, Face) or CFrame.lookAt(Position, Position + Facing)
	end
	if Melee and not Travel.Orientation then
		local Orientation = Instance.new("AlignOrientation")
		Orientation.Name = "AscendiaFarmFacing"
		Orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
		Orientation.Attachment0 = Travel.Attachment
		Orientation.RigidityEnabled = true
		Orientation.Parent = Travel.Root
		Travel.Orientation = Orientation
	end
	if Travel.Orientation then Travel.Orientation.Enabled = Melee; Travel.Orientation.CFrame = Frame.Rotation end
	Travel.Root.CFrame = Frame
end

function Suite.MapCast(Self, Origin, Direction)
	if not Self.GroundParams or os.clock() >= Self.GroundParamsAt then
		Self.GroundParams = Self.Native.Ground.Params()
		local Filter = Self.GroundParams.FilterDescendantsInstances
		for _, Name in {"Dungeons", "IgrisHalls"} do local Folder = workspace:FindFirstChild(Name); if Folder then table.insert(Filter, Folder) end end
		local Tower = workspace:FindFirstChild("TowerGrounds")
		local Collision = Tower and Tower:FindFirstChild("Collision")
		if Collision then table.insert(Filter, Collision) end
		local Caves = workspace:FindFirstChild("VesperaCaves")
		for _, Cave in Caves and Caves:GetChildren() or {} do
			local Collision = Cave:FindFirstChild("Collision")
			if Collision then table.insert(Filter, Collision) end
		end
		Self.GroundParams.FilterDescendantsInstances = Filter
		Self.GroundParams.RespectCanCollide = true
		Self.GroundParamsAt = os.clock() + 1
	end
	return workspace:Raycast(Origin, Direction, Self.GroundParams)
end

function Suite.ClearPath(Self, Target, Origin)
	local Point = Self:Contact(Target, Origin)
	return Point ~= nil and Self:MapCast(Origin, Point - Origin) == nil
end

function Suite.GroundY(Self, Point, Reference, Lift)
	local Origin = Vector3.new(Point.X, math.max(Point.Y, Reference or Point.Y) + (Lift or 128), Point.Z)
	local Hit = Self:MapCast(Origin, Vector3.new(0, -4096, 0))
	return Hit and Hit.Position.Y
end

function Suite.GroundPoint(Self, Point)
	local Character, Root, Humanoid = Self:Character()
	if not Character then return Point end
	local Ground = Self:GroundY(Point)
	return Ground and Vector3.new(Point.X, Ground + Humanoid.HipHeight + Root.Size.Y / 2 + 0.2, Point.Z) or Point, Ground ~= nil
end

function Suite.Predict(Self, Origin, Position, Velocity, Speed, Gravity, Range)
	if Speed <= 0 or (Position - Origin).Magnitude > Range then return end
	local Acceleration = Vector3.new(0, math.max(0, Gravity), 0)
	local Maximum = math.min(Range / Speed * 1.8 + 0.2, 8)
	local LastTime, LastError = 0, (Position - Origin).Magnitude ^ 2
	for Index = 1, 80 do
		local Time = Maximum * Index / 80
		local Offset = Position - Origin + Velocity * Time + Acceleration * (0.5 * Time * Time)
		local Error = Offset:Dot(Offset) - Speed * Speed * Time * Time
		if Error <= 0 and LastError > 0 then
			local Low, High = LastTime, Time
			for _ = 1, 16 do
				local Middle = (Low + High) / 2
				local Trial = Position - Origin + Velocity * Middle + Acceleration * (0.5 * Middle * Middle)
				if Trial:Dot(Trial) > Speed * Speed * Middle * Middle then Low = Middle else High = Middle end
			end
			local Flight = (Low + High) / 2
			local Launch = Position - Origin + Velocity * Flight + Acceleration * (0.5 * Flight * Flight)
			local Travel = 0
			for Step = 1, 12 do Travel += (Launch / Flight - Acceleration * (Flight * (Step - 0.5) / 12)).Magnitude * Flight / 12 end
			if Travel > Range then return end
			return Launch.Unit, Flight
		end
		LastTime, LastError = Time, Error
	end
end

function Suite.AimPart(Self, Model, Origin)
	if not Self:Hostile(Model) then return end
	for _, Name in {"Head", "UpperTorso", "Torso", "LowerTorso", "HumanoidRootPart", "LeftUpperArm", "RightUpperArm", "LeftUpperLeg", "RightUpperLeg"} do
		local Part = Model:FindFirstChild(Name, true)
		if Part and Part:IsA("BasePart") and Self:Visible(Origin, Part) then return Part end
	end
end

function Suite.Weapon(Self)
	local Data = Player:FindFirstChild("Data")
	local Equipment = Data and Data:FindFirstChild("Equipment")
	local Equipped = Equipment and Equipment:FindFirstChild("Weapon")
	local Name = Equipped and Equipped.Value
	local Character = Player.Character
	local Form = Character and Character:GetAttribute("StandOut")
	if Name ~= Self.WeaponName or Character ~= Self.WeaponCharacter or Form ~= Self.WeaponForm then
		Self.WeaponName = Name
		Self.WeaponCharacter, Self.WeaponForm = Character, Form
		Self.WeaponRevision = (Self.WeaponRevision or 0) + 1
		Self.Profile = Name and Self.Native.Weapons.GetByName(Name) or nil
		Self.Target, Self.ShotPart, Self.ProjectileSpeed, Self.Timing, Self.LastAttackAt = nil, nil, nil, nil, nil
		Self.NativeUntil, Self.LastAim, Self.NextAttack, Self.NextEquip = nil, nil, 0, 0
		for _, History in Self.Rates do table.clear(History) end
	end
	return Self.Profile
end

function Suite.Reach(Self)
	local Profile = Self.Profile
	if not Profile then return 0 end
	if Profile.Projectile then
		local Range = math.max(1, Profile.Projectile.Range or 120)
		return Range
	end
	return math.clamp(Self.Settings.MeleeRange, 5, 30)
end

function Suite.SpeedScale(Self)
	if Self.Profile and Self.Profile.Projectile then return Self.Flags.RangedSpeedTest and math.clamp(Self.Settings.RangedSpeedMultiplier, 1, 3) or 1 end
	return math.clamp(Self.Settings.SpeedMultiplier, 1, 2)
end

function Suite.AttackDelay(Self)
	local Timing = Self.Timing
	if not Timing or Timing.Character ~= Player.Character or Timing.Weapon ~= Self.WeaponName then return end
	local Flow = Player:GetAttribute("Flow") or 0
	local Interval = Timing.Interval * math.max(1 + Timing.Flow, 0.01) / math.max(1 + Flow, 0.01)
	local Spine = Self.Native.SkillData.Get("SpineImplant").AttackSpeed
	Interval *= (Timing.Spine and Spine or 1) / (Player.Character:GetAttribute("SpineImplant") == true and Spine or 1)
	return math.max(0.05, Interval / Self:SpeedScale())
end

function Suite.AttackRates(Self)
	local Values = {}
	for Key, History in Self.Rates do
		while History[1] and History[1] < os.clock() - 4 do table.remove(History, 1) end
		Values[Key] = #History / 4
	end
	return Values
end

function Suite.Attack(Self)
	if Self.RootHalls.QuestMob and not Self:TowerEmpty() then Self.Target, Self.ShotPart = nil, nil; Self.CombatStatus = Self.TowerQuestStatus; return end
	if Self.RootHalls.Busy then Self.Target, Self.ShotPart = nil, nil; Self.CombatStatus = "Waiting for Root Halls travel or arrival"; return end
	local Character, Root, Humanoid = Self:Character()
	if Self.ChestTarget then Self.Target = nil; Self.CombatStatus = "Collecting owned chest"; return end
	if not Self:CanAct() then Self.Target = nil; Self.CombatStatus = "Paused: character or menu state"; return end
	local Profile = Self:Weapon()
	if not Profile then Self.Target = nil; Self.CombatStatus = "Equip a weapon"; return end
	if (Character:GetAttribute("StandOut") == "DemonMark") ~= (Self.WeaponName == "DemonClaws") or Self.WeaponName == "DemonClaws" and Character:GetAttribute("StandSummoned") ~= true then Self.Target, Self.ShotPart = nil, nil; Self.CombatStatus = "Waiting for Demon Mark equipment replication"; return end
	for _, Entry in Self.Buffs do if Entry.Character == Character and Entry.Pending then Self.CombatStatus = "Waiting for farm buff state"; return end end
	local Automatic = Self.Flags.Aura or Self.Flags.Quest or Self.Flags.Boss
	if not Automatic then Self.Target = nil; Self.CombatStatus = "Combat off"; return end
	if Self.BossFocus and not Self.FarmTarget then Self.Target = nil; Self.CombatStatus = "Preparing boss quests or loading the boss"; return end
	if (Self.Flags.Quest or Self.Flags.Boss) and not Self.FarmMob and not Self.Flags.Aura then Self.Target = nil; Self.CombatStatus = "Waiting for a quest target"; return end
	local Target = Self.FarmTarget and Self:Hostile(Self.FarmTarget) and Self.FarmTarget or nil
	if (Self.Flags.Quest or Self.Flags.Boss) and Self.FarmMob then
		Target = Target or Self:Closest(Root.Position, Self:Reach(), Self.FarmMob, false, true)
	else
		Target = Target or Self:Closest(Root.Position, Self:Reach())
	end
	if Target then
		local Point = Self:Contact(Target, Root.Position)
		if (Point - Root.Position).Magnitude > Self:Reach() + 0.1 or (Self.Flags.Quest or Self.Flags.Boss) and not Self:FarmPosition(Target) then Target = nil end
	end
	Self.Target = Target
	if not Target then Self.ShotPart = nil; Self.CombatStatus = "No eligible enemy in equipped weapon range"; return end
	if (Self.Flags.Quest or Self.Flags.Boss) then
		if Self.Travel and Self.Travel.Above then
			if Self.Travel.Target ~= Target or (Root.Position - Self.Travel.Point).Magnitude > 1.5 then Self.CombatStatus = "Moving above the tower boss"; return end
		elseif not Self.Travel or not Self.Travel.GroundY or Root.Position.Y + Self:Cover() > Self.Travel.GroundY + 0.05 then Self.CombatStatus = "Moving to a covered underground position"; return end
	end
	local TargetRoot, TargetHumanoid = Self:Hostile(Target)
	if Profile.Projectile then
		local Origin = Root.Position + Vector3.new(0, 1.2, 0)
		Self.ShotPart = Self:AimPart(Target, Origin, false)
		if not Self.ShotPart then Self.CombatStatus = "Target is obstructed"; return end
	else
		Self.ShotPart = nil
		if not Self:ClearPath(Target, Root.Position) then Self.CombatStatus = "Intervening floor or wall blocks the target"; return end
	end
	if not Self.Native.State.Has(Character, "WeaponEquipped") then
		if os.clock() >= Self.NextEquip then Self.NextEquip = os.clock() + 1.5; Self.Native.Weapon.Equip(Self.Native.Stand.IsOut()) end
		Self.CombatStatus = "Drawing " .. Self.WeaponName
		return
	end
	if not Self.Travel and Humanoid.MoveDirection.Magnitude < 0.1 then
		local Face = Vector3.new(TargetRoot.Position.X, Root.Position.Y, TargetRoot.Position.Z)
		if (Face - Root.Position).Magnitude > 0.1 then Root.CFrame = CFrame.lookAt(Root.Position, Face) end
	end
	local Record = Self.Mobs[Target]
	if Record then
		if Record.Health and TargetHumanoid.Health < Record.Health then Self.Counts.HpDecreases += 1 end
		Record.Health = TargetHumanoid.Health
	end
	Self.CombatStatus = Self.WeaponName .. " → " .. (Target:GetAttribute("MobType") or Target.Name) .. " · " .. math.floor(TargetHumanoid.Health) .. " HP"
	if os.clock() < Self.NextAttack then return end
	local Delay = Self:SpeedScale() > 1 and Self:AttackDelay() or nil
	Delay = Delay or 0.05
	Self.NextAttack = os.clock() + Delay
	Self.AttackCalling = true
	Self.Counts.UseAttempts += 1
	local Before = Self.Counts.UseSent
	local Success, Failure = pcall(Self.Native.Weapon.Use)
	Self.AttackCalling = false
	if Success and Before == Self.Counts.UseSent then Self.Counts.LocalGates += 1 end
	if not Success then Self.Failures.Attack = tostring(Failure) end
end

function Suite.Initialize(Self)
	if setthreadidentity then setthreadidentity(2) end
	local Modules = ReplicatedStorage:WaitForChild("Modules", 30)
	assert(Modules, "Modules have not loaded")
	local Controllers = Modules:WaitForChild("Controllers", 30)
	local Data = Modules:WaitForChild("Data", 30)
	local Packages = Modules:WaitForChild("Packages", 30)
	assert(Controllers and Data and Packages, "Native module folders have not loaded")
	for Key, Module in {
		Weapon = Controllers:WaitForChild("WeaponController", 20), Hitbox = Controllers:WaitForChild("HitboxController", 20), Menu = Controllers:WaitForChild("Menu", 20), Stand = Controllers:WaitForChild("Stand", 20),
		Movement = Controllers:WaitForChild("MovementController", 20),
		Skills = Controllers:WaitForChild("Skills", 20), SkillData = Data:WaitForChild("Skills", 20),
		MobData = Data:WaitForChild("Mobs", 20),
		Regions = Data:WaitForChild("Regions", 20),
		Ground = Modules:WaitForChild("Services", 20):WaitForChild("MapGround", 20),
		Weapons = Data:WaitForChild("Weapons", 20), Quests = Data:WaitForChild("Quests", 20), State = Packages:WaitForChild("StateService", 20), Net = Packages:WaitForChild("NetRay", 20)
	} do
		assert(Module, Key .. " module unavailable")
		Self.Native[Key] = require(Module)
		if Self.Dead then return end
	end
	local RequestModule = Packages.NetRay:WaitForChild("Client", 20):WaitForChild("RequestClient", 20)
	Self.Native.RequestClass = require(RequestModule)
	if Self.Dead then return end
	local Quests = Self.Native.Quests
	for _, Mob in Quests.Boards.RootHalls and Quests.Boards.RootHalls.Mobs or {} do Self.TowerMobs[Mob] = true end
	for Id, Definition in Quests.Definitions do
		if Definition.Enabled ~= false and not Definition.Miniboss and Definition.Objective.Kind == "Defeat" and Quests.OnThisFloor(Id) and not Self:BossProfile(Definition.Objective.Mob) then
			Self.QuestChoices[Definition.Name] = Id
		end
	end
	Self.Catalog = {"Automatic"}
	for Name in Self.QuestChoices do table.insert(Self.Catalog, Name) end
	table.sort(Self.Catalog, function(Left, Right)
		if Left == Right then return false end
		if Left == "Automatic" then return true end
		if Right == "Automatic" then return false end
		local A, B = Quests.Definitions[Self.QuestChoices[Left]], Quests.Definitions[Self.QuestChoices[Right]]
		return A.LevelRequirement == B.LevelRequirement and Left < Right or A.LevelRequirement < B.LevelRequirement
	end)
	if Self.Settings.Quest ~= "Automatic" and not Self.QuestChoices[Self.Settings.Quest] then Self.Settings.Quest = "Automatic" end
	Self.QuestRequest = Self.Native.Net:RegisterRequestEvent("Quests", {timeout = 8})
	Self.ChestRequest = Self.Native.Net:RegisterRequestEvent("QuestChest", {timeout = 10})
	if Self.Dead then return end
	assert(Self.QuestRequest, "Quests request interface unavailable")
	assert(Self.ChestRequest, "Chest request interface unavailable")
	Self:InstallHooks()
	table.insert(Self.Connections, Self.Native.Skills.Feedback:Connect(function(Id, Success, Message)
		local Entry = Self.Buffs[Id]
		if Entry and Entry.Pending and not Success then
			Entry.Pending, Entry.Next = nil, os.clock() + 5
			Self.Failures.Buffs = tostring(Message or "Buff declined")
		elseif Entry and Entry.Pending and Success then Self.Failures.Buffs = nil end
	end))
	Self.Ready = true
	Self.Status = "Native controllers ready"
end

function Suite.InstallHooks(Self)
	local Weapon, Hitbox, RequestClass = Self.Native.Weapon, Self.Native.Hitbox, Self.Native.RequestClass
	local OriginalAim = Weapon.GetAim
	local AimWrapper = function(Character, Range, ...)
		local Origin, Direction = OriginalAim(Character, Range, ...)
		if Self.Dead or Character ~= Player.Character or not Self:CanAct() or not Self.Profile or not Self.Profile.Projectile then return Origin, Direction end
		local Part
		if (Self.Flags.Aura or (Self.Flags.Quest or Self.Flags.Boss)) and Self.Target and Self:Hostile(Self.Target) then
			Part = Self.ShotPart
			if not Part or not Part.Parent or not Part:IsDescendantOf(Self.Target) or not Self:Visible(Origin, Part) then Part = Self:AimPart(Self.Target, Origin, false) end
		end
		if not Part or not Part.Parent then return Origin, Direction end
		local Profile = Self.Profile.Projectile
		local Speed = Self.ProjectileSpeed or (Profile.Speed or 120) * (1 + (Player:GetAttribute("ProjectileSpeedBonus") or 0))
		local Model = Part:FindFirstAncestorOfClass("Model")
		local TargetRoot = Model and Model:FindFirstChild("HumanoidRootPart")
		local Velocity = TargetRoot and TargetRoot.AssemblyLinearVelocity or Part.AssemblyLinearVelocity
		local Aim, Flight = Self:Predict(Origin, Part.Position, Velocity, Speed, Profile.Gravity or 0, math.min(Range, Profile.Range or Range))
		if not Aim then return Origin, Direction end
		Self.Counts.Redirected += 1
		Self.LastAim = {Part = Part.Name, Target = Model and Model.Name, Flight = Flight, Speed = Speed, Gravity = Profile.Gravity or 0}
		return Origin, Aim
	end
	Weapon.GetAim = AimWrapper
	table.insert(Self.Hooks, {Object = Weapon, Key = "GetAim", Previous = OriginalAim, Wrapper = AimWrapper})
	local OriginalQuery = Hitbox.Spawn
	local QueryWrapper = function(Character, Config, ...)
		if Self.Dead or Character ~= Player.Character or not Self:CanAct() or not Self.Profile or Self.Profile.Projectile or not Self.NativeUntil or os.clock() > Self.NativeUntil or not (Self.Flags.Aura or (Self.Flags.Quest or Self.Flags.Boss)) or type(Config) ~= "table" or Config.debugDuration ~= 0.3 then return OriginalQuery(Character, Config, ...) end
		if Self.RootHalls.QuestMob and not Self:TowerEmpty() then return {} end
		Self.Counts.Queries += 1
		local Range = Self:Reach()
		local Query = table.clone(Config)
		Query.size = Vector3.new(Range * 2, Range * 2, Range * 2)
		Query.offset = CFrame.new()
		local Targets = OriginalQuery(Character, Query, ...)
		local Root = Character:FindFirstChild("HumanoidRootPart")
		local Eligible = {}
		for _, Model in Targets do
			local Part = Self:Hostile(Model)
			if Part and not ((Self.Flags.Quest or Self.Flags.Boss) and Self:TowerOccupied(Model:GetAttribute("MobType"), Part.Position, Model)) and (not Self.BossFocus or Model == Self.FarmTarget) and (Self:Contact(Model, Root.Position) - Root.Position).Magnitude <= Range and Self:ClearPath(Model, Root.Position) then table.insert(Eligible, Model) end
		end
		table.sort(Eligible, function(Left, Right)
			if Left == Right then return false end
			if Left == Self.Target then return true end
			if Right == Self.Target then return false end
			return (Self:Contact(Left, Root.Position) - Root.Position).Magnitude < (Self:Contact(Right, Root.Position) - Root.Position).Magnitude
		end)
		local Maximum = Self.Flags.Multi and 32 or 1
		for Index = #Eligible, Maximum + 1, -1 do Eligible[Index] = nil end
		return Eligible
	end
	Hitbox.Spawn = QueryWrapper
	table.insert(Self.Hooks, {Object = Hitbox, Key = "Spawn", Previous = OriginalQuery, Wrapper = QueryWrapper})
	local OriginalRequest = RequestClass.Request
	local RequestWrapper = function(Object, Data, ...)
		if not Self.Dead and Object.Name == "CastSkill" and type(Data) == "table" and Self.BuffCalling == Data.Action then
			local Entry = Self.Buffs[Data.Action]
			if Entry and Entry.Pending then Entry.Sent = true end
			return OriginalRequest(Object, Data, ...)
		end
		if Self.Dead or (Object.Name ~= "WeaponRequest" and Object.Name ~= "Dodge") or type(Data) ~= "table" then return OriginalRequest(Object, Data, ...) end
		local Action = Object.Name == "Dodge" and "Dodge" or Data.Request
		local Started, Character, OwnCall, Revision = os.clock(), Player.Character, Self.AttackCalling == true, Self.WeaponRevision
		if Action == "Use" then
			Self.Counts.UseSent += 1
			table.insert(Self.Rates.Sent, Started)
			if OwnCall then Self.NativeUntil = Started + 3; Self.LastAttackAt = Started end
		elseif Action == "Fire" then
			Self.Counts.FireSent += 1
		elseif Action == "HitConfirm" then
			Self.Counts.HitSent += 1
			table.insert(Self.Rates.Hits, Started)
		elseif Action == "Dodge" then
			Self.Counts.DashSent += 1
		end
		local Sequence = Self.Counts.UseSent
		local Promise = OriginalRequest(Object, Data, ...)
		Promise:andThen(function(Reply)
			if Self.Dead then return end
			if type(Reply) == "table" then
				local Summary = {Action = Action}
				for _, Key in {"allowed", "ok", "pending", "reason", "message", "attackSpeed", "swingSpeed", "combo"} do
					local Value = Reply[Key]
					if type(Value) == "string" or type(Value) == "boolean" or type(Value) == "number" then Summary[Key] = Value end
				end
				Self.LastReply = HttpService:JSONEncode(Summary)
				if Action == "Use" then
					if Reply.allowed == true then
						Self.Counts.Allowed += 1
						table.insert(Self.Rates.Allowed, os.clock())
						if Reply.weapon == Self.WeaponName and Character == Player.Character and Revision == Self.WeaponRevision and type(Reply.attackSpeed) == "number" and Reply.attackSpeed > 0 and Reply.attackSpeed < math.huge and (not Self.Timing or Sequence >= Self.Timing.Sequence) then
							Self.Timing = {Weapon = Reply.weapon, Character = Character, Interval = Reply.attackSpeed, Flow = Player:GetAttribute("Flow") or 0, Spine = Character:GetAttribute("SpineImplant") == true, Sequence = Sequence}
							if OwnCall and Self:SpeedScale() > 1 then Self.NextAttack = Started + Self:AttackDelay() end
						end
						if Reply.weapon == Self.WeaponName and Character == Player.Character and Revision == Self.WeaponRevision and type(Reply.projectileSpeed) == "number" then Self.ProjectileSpeed = Reply.projectileSpeed end
					else
						Self.Counts.Rejected += 1
					end
				elseif Action == "HitConfirm" then
					Self.Counts.HitReplies += 1
					if Reply.ok == true or Reply.allowed == true then Self.Counts.ExplicitHitAccepts += 1 end
				elseif Action == "Dodge" then
					if Reply.allowed == true then Self.Counts.DashAllowed += 1 else Self.Counts.DashRejected += 1 end
				end
			end
		end, function(Failure)
			if not Self.Dead then Self.Failures.WeaponRequest = tostring(Failure) end
		end)
		return Promise
	end
	RequestClass.Request = RequestWrapper
	table.insert(Self.Hooks, {Object = RequestClass, Key = "Request", Previous = OriginalRequest, Wrapper = RequestWrapper})
	local Movement = Self.Native.Movement
	local OriginalDodge = Movement.Dodge
	local DodgeWrapper = function(Controller, Direction, ...)
		local Character = Controller.Character
		if Self.Dead or not Self.Flags.Dash or Character ~= Player.Character or not Self:CanAct() then return OriginalDodge(Controller, Direction, ...) end
		local Stamina = Character:GetAttribute("Stamina")
		local Maximum = Character:GetAttribute("MaxStamina") or 100
		local Bonus = Player:GetAttribute("DashStaminaBonus")
		local Cost = Maximum * 0.15 * math.clamp(1 - (type(Bonus) == "number" and Bonus or 0), 0.25, 1)
		if (Player:GetAttribute("CombatUntil") or 0) <= workspace:GetServerTimeNow() then Cost *= 0.5 end
		if type(Stamina) ~= "number" or Stamina >= Cost then return OriginalDodge(Controller, Direction, ...) end
		Self:OwnAttribute(Character, "Stamina", Cost)
		local Results = table.pack(pcall(OriginalDodge, Controller, Direction, ...))
		Self:RestoreAttribute(Character, "Stamina")
		if not Results[1] then error(Results[2], 0) end
		if Results[2] == true then Self.Counts.DashBypasses += 1 end
		return table.unpack(Results, 2, Results.n)
	end
	Movement.Dodge = DodgeWrapper
	table.insert(Self.Hooks, {Object = Movement, Key = "Dodge", Previous = OriginalDodge, Wrapper = DodgeWrapper})
end

function Suite.BossProfile(Self, Mob)
	if type(Mob) ~= "string" then return end
	local Profile = Self.BossProfiles[Mob]
	if Profile == nil then
		local Definition = Self.Native.MobData.GetByName(Mob)
		Profile = Definition and (Definition.boss or Definition.miniboss) and Definition or false
		Self.BossProfiles[Mob] = Profile
	end
	return Profile or nil
end

function Suite.BossChoice(Self, Root)
	Self.TowerStatus = nil
	local Previous = Self.BossFocus
	local Inside = Player:GetAttribute("InDungeon") == "RootHalls"
	local Room = Inside and Self.RootHalls.Room and Self.RootHalls.Room.Box
	local SkipBramwell = not Inside and Self.RootHalls.Cleared
	local Time = os.clock()
	for Mob, Retry in Self.BossBackoff do
		if Time >= Retry.Until then Self.BossBackoff[Mob] = nil else Self.TowerStatus = "Skipping " .. Mob .. " · " .. Retry.Reason end
	end
	if Previous and Previous.Model then
		local Humanoid = Previous.Model:FindFirstChildOfClass("Humanoid")
		if Humanoid and Humanoid.Health <= 0 and Previous.Timer and Self.BossTimers[Previous.Timer] then
			Self.BossCleared[Previous.Timer] = Previous.Timer:GetAttribute("RespawnAt") or 0
		end
	end
	local Best, Cost, Loaded, Known = nil, nil, {}, {}
	for Model in Self.Mobs do
		local Part = Self:Hostile(Model)
		local Mob = Model:GetAttribute("MobType")
		local InRoom = not Inside or Self.RootHalls.QuestMob and Mob ~= "Bramwell" or Mob == "Bramwell" and Room and Part and Part.Position.X >= Room[1] and Part.Position.X <= Room[3] and Part.Position.Z >= Room[2] and Part.Position.Z <= Room[4]
		if Part and InRoom and Mob ~= "Lazy" and not (Mob == "Bramwell" and SkipBramwell) and Self:BossProfile(Mob) then
			Known[Mob] = true
			local Timer, Distance
			for Entry in Self.BossTimers do
				local Position = Entry:GetAttribute("Position")
				if Entry:GetAttribute("MobType") == Mob and typeof(Position) == "Vector3" then
					local Cost = (Part.Position - Position).Magnitude
					if not Distance or Cost < Distance then Timer, Distance = Entry, Cost end
				end
			end
			if Timer then Loaded[Timer] = true end
			if Self.BossBackoff[Mob] then continue end
			if Mob == "Bramwell" or Mob == "Vorgath" then
				local Goal, Reason = Self:FarmPosition(Model)
				if not Goal then Self.BossBackoff[Mob] = {Until = Time + 3, Reason = Reason or "No usable farming position"}; Self.TowerStatus = "Skipping " .. Mob .. " · " .. Self.BossBackoff[Mob].Reason; continue end
			end
			local Same = Previous and (Previous.Model == Model or Timer and Previous.Timer == Timer or Previous.Area and Previous.Mob == Mob)
			local Value = Same and -1 or (Part.Position - Root.Position).Magnitude
			if not Cost or Value < Cost then Best, Cost = {Mob = Mob, Model = Model, Timer = Timer, Position = Part.Position}, Value end
		end
	end
	for Timer in Self.BossTimers do
		local Mob, Position = Timer:GetAttribute("MobType"), Timer:GetAttribute("Position")
		if type(Mob) == "string" then Known[Mob] = true end
		local Alive, Respawn = Timer:GetAttribute("Alive"), Timer:GetAttribute("RespawnAt") or 0
		local Cleared = Self.BossCleared[Timer]
		local InRoom = not Inside or Self.RootHalls.QuestMob and Mob ~= "Bramwell" or Mob == "Bramwell" and Room and typeof(Position) == "Vector3" and Position.X >= Room[1] and Position.X <= Room[3] and Position.Z >= Room[2] and Position.Z <= Room[4]
		local InArea = true
		if Mob == "Bramwell" or Mob == "Vorgath" then
			local Id = typeof(Position) == "Vector3" and Self.Native.Regions.At(Position)
			local Region = Id and Self.Native.Regions.Get(Id)
			InArea = Region and Region.Box and (Mob ~= "Bramwell" or Id:match("^BossHollow%d+$"))
		end
		if Cleared and (Alive == false or Respawn ~= Cleared) then Self.BossCleared[Timer] = nil; Cleared = nil end
		if InRoom and InArea and Mob ~= "Lazy" and not (Mob == "Bramwell" and SkipBramwell) and not Self.BossBackoff[Mob] and not Loaded[Timer] and not Cleared and typeof(Position) == "Vector3" and (Alive == true or not Timer:GetAttribute("NoRespawn") and Respawn > 0 and Respawn <= workspace:GetServerTimeNow()) and Self:BossProfile(Mob) then
			local Value = Previous and Previous.Timer == Timer and -1 or (Position - Root.Position).Magnitude
			if not Cost or Value < Cost then Best, Cost = {Mob = Mob, Timer = Timer, Position = Position}, Value end
		end
	end
	if not Inside and Self.Native.Quests.Floor == 1 and not Self.BossBackoff.Bramwell and not Player:GetAttribute("InDungeon") and Player:GetAttribute("InVespera") == nil and not Self.RootHalls.Cleared and (Self.RootHalls.Next or 0) <= os.clock() then
		local Areas = ReplicatedStorage:FindFirstChild("QuestAreas")
		Areas = Areas and Areas:FindFirstChild("Vorgath")
		local Gate = Areas and Areas:FindFirstChild("TowerGate")
		if Gate and Gate:IsA("Vector3Value") then
			local Value = Previous and Previous.Entry and -1 or (Gate.Value - Root.Position).Magnitude
			if not Cost or Value < Cost then Best, Cost = {Mob = "Bramwell", Entry = true, Position = Gate.Value}, Value end
		end
	end
	if Best then return Best end
	for Area in Self.BossAreas do
		local Mob = Area.Parent and Area.Parent.Name
		local Visited = Self.Visited[Area]
		local Point = Area.Value
		local InRoom = not Inside or Self.RootHalls.QuestMob and Mob ~= "Bramwell" or Mob == "Bramwell" and Room and Point.X >= Room[1] and Point.X <= Room[3] and Point.Z >= Room[2] and Point.Z <= Room[4]
		local InArea = true
		if Mob == "Bramwell" or Mob == "Vorgath" then
			local Id = Self.Native.Regions.At(Point)
			local Region = Id and Self.Native.Regions.Get(Id)
			InArea = Region and Region.Box and (Mob ~= "Bramwell" or Id:match("^BossHollow%d+$"))
		end
		if InRoom and InArea and Mob ~= "Lazy" and not (Mob == "Bramwell" and SkipBramwell) and not Self.BossBackoff[Mob] and not Known[Mob] and Self:BossProfile(Mob) and (not Visited or os.clock() - Visited >= 30 or Previous and Previous.Area == Area and os.clock() - Visited < 3) then
			local Value = Previous and Previous.Area == Area and -1 or (Area.Value - Root.Position).Magnitude
			if not Cost or Value < Cost then Best, Cost = {Mob = Mob, Area = Area, Position = Area.Value}, Value end
		end
	end
	return Best
end

function Suite.QuestEpoch(Self, Id)
	local Quests = Self.Native.Quests
	local Definition = Quests.Definitions[Id]
	local Time = workspace:GetServerTimeNow()
	return Definition and Definition.Miniboss and -Quests.MinibossHour(Time) or Quests.Window(Time)
end

function Suite.QuestInventory(Self)
	local Data = Player:FindFirstChild("Data")
	local Progression = Data and Data:FindFirstChild("Progression")
	local Level = Progression and Progression:FindFirstChild("Level")
	local Folder = Data and Data:FindFirstChild("Quests")
	local Active, Taken = Folder and Folder:FindFirstChild("Active"), Folder and Folder:FindFirstChild("Taken")
	if not Active or not Taken or not Level then return end
	for Id, Receipt in table.clone(Self.QuestReceipts) do
		if Active:FindFirstChild(Id) or os.clock() >= Receipt.Until or Receipt.Window ~= Self:QuestEpoch(Id) then Self.QuestReceipts[Id] = nil end
	end
	for Id, Until in table.clone(Self.QuestRemovals) do
		if not Active:FindFirstChild(Id) or os.clock() >= Until then Self.QuestRemovals[Id] = nil end
	end
	local Occupied = 0
	for _, Entry in Active:GetChildren() do
		local Definition = Self.Native.Quests.Definitions[Entry.Name]
		if Entry:IsA("ValueBase") and not Self.QuestRemovals[Entry.Name] and (not Definition or not Definition.Outside) then Occupied += 1 end
	end
	for _ in Self.QuestReceipts do Occupied += 1 end
	return Active, Taken, Level, Occupied
end

function Suite.QuestAction(Self, Action, Id, Depth)
	if Self.QuestPending or os.clock() < Self.NextQuest then return end
	if (Self.QuestBackoff[Id] or 0) > os.clock() then return end
	local Pending = {Id = Id, Action = Action, Window = Self:QuestEpoch(Id)}
	Self.QuestPending, Self.NextQuest = Pending, os.clock() + 0.75
	Self.QuestRequest:Request({Action = Action, Id = Id}):andThen(function(Reply)
		if Self.Dead or Self.QuestPending ~= Pending then return end
		Self.QuestPending = nil
		if Reply and Reply.ok then
			Self.QuestBackoff[Id] = nil
			if Action == "Take" then Self.QuestReceipts[Id] = {Window = Pending.Window, Until = os.clock() + 8}
			else Self.QuestRemovals[Id] = os.clock() + 8; Self.QuestReceipts[Id] = nil end
			Self.Failures.Quest = nil
		else
			local Message = tostring(Reply and Reply.message or "Quest request declined")
			Self.Failures.Quest = Message
			if Depth and Message:lower():find("quest board", 1, true) then
				Self.BoardDepth, Self.NextQuest = math.max(6.5, Depth - 3), os.clock() + 1.5
			else Self.QuestBackoff[Id] = os.clock() + 15 end
		end
	end, function(Failure)
		if Self.QuestPending == Pending then Self.QuestPending = nil end
		if not Self.Dead then Self.QuestBackoff[Id] = os.clock() + 15; Self.Failures.Quest = tostring(Failure) end
	end)
end

function Suite.Scout(Self, Point, AllowRise)
	local _, Root = Self:Character()
	local Ground = Self:GroundY(Point, nil, 0.5)
	local Height = Ground and Ground - 6.5 or math.min(Point.Y - 6.5, Root.Position.Y)
	local Goal = Vector3.new(Point.X, AllowRise and Height or math.min(Height, Root.Position.Y), Point.Z)
	Self:Move(Goal, nil, nil, Ground and Ground - Goal.Y or 6.5)
	if Vector3.new(Point.X - Root.Position.X, 0, Point.Z - Root.Position.Z).Magnitude < 128 then Self:Stream(Point) end
	return Ground and (Goal - Root.Position).Magnitude < 8, Ground ~= nil
end

function Suite.TraceTowerSight(Self, Origin, Point, Ignore, Params, Budget, Occluders, CameraPath)
	local Filter = table.clone(Ignore)
	Params.FilterDescendantsInstances = Filter
	for Index = 1, 8 do
		if Budget.Count >= 1024 or (Point - Origin).Magnitude > 15000 then return nil end
		Budget.Count += 1
		local Hit = workspace:Raycast(Origin, Point - Origin, Params)
		if not Hit then return true end
		local Part = Hit.Instance
		if not Part then return nil end
		if Part:IsA("Terrain") then Occluders[Part] = {Terrain = true}; return false, Hit.Position end
		if Part:IsA("BasePart") and Part.Transparency <= 0.05 and Part.Material ~= Enum.Material.Glass and (not CameraPath or Part.CanCollide) then
			Occluders[Part] = {Frame = Part.CFrame, Size = Part.Size, Transparency = Part.Transparency, Material = Part.Material, CanQuery = Part.CanQuery}
			return false, Hit.Position
		end
		table.insert(Filter, Part)
		Params.FilterDescendantsInstances = Filter
	end
	return nil
end

function Suite.TowerOccupied(Self, Mob, Point, Target)
	if Mob ~= "Vorgath" and Mob ~= "Bramwell" then return false end
	local Id = Self.Native.Regions.At(Point)
	local Region = Self.Native.Regions.Get(Id)
	if not Region or not Region.Box or Mob == "Bramwell" and not Id:match("^BossHollow%d+$") then Self.TowerStatus = "Boss area bounds are unavailable · staying hidden"; return true, Self.TowerStatus end
	local Character, Root = Self:Character()
	if not Character then return true, "Character bounds are unavailable · staying hidden" end
	local Depth = math.clamp(Self.Settings.FarmDepth, 1, math.max(1, Self:Reach() - 0.5))
	local Destination = Point + Vector3.new(0, Depth, 0)
	local Box = Target and (Target:FindFirstChild("Hurtbox") or Target:FindFirstChild("HumanoidRootPart"))
	if Box and Box:IsA("BasePart") then
		local Half = Box.Size / 2
		local Extent = math.abs(Box.CFrame.RightVector.Y) * Half.X + math.abs(Box.CFrame.UpVector.Y) * Half.Y + math.abs(Box.CFrame.LookVector.Y) * Half.Z
		Destination = Box.Position + Vector3.new(0, Extent + Depth, 0)
	end
	local Record = Target and Self.Mobs[Target]
	if not Record or not Record.Ground or not Record.Ground.Y then Self:Stream(Destination) end
	local Facing = Vector3.new(Root.CFrame.LookVector.X, 0, Root.CFrame.LookVector.Z)
	if Facing.Magnitude < 0.1 then Facing = Vector3.new(0, 0, -1) end
	local Pose = Self.Profile and Self.Profile.Projectile and CFrame.lookAt(Destination, Destination + Facing) or CFrame.lookAt(Destination, Destination - Vector3.new(0, 1, 0), Vector3.new(0, 0, 1))
	local Poses = {Pose}
	if Self.Travel and Self.Travel.Above and Self.Travel.Target == Target and Root.Position.Y > Self.Travel.Surface then table.insert(Poses, Root.CFrame) end
	local Bounds, Size = Character:GetBoundingBox()
	local Half = Vector3.new(math.ceil(Size.X / 2 + 0.5), math.ceil(Size.Y / 2 + 0.5), math.ceil(Size.Z / 2 + 0.5))
	local Points = {}
	for _, Frame in Poses do
		local Low, High
		for X = -1, 1, 2 do for Y = -1, 1, 2 do for Z = -1, 1, 2 do
			local Corner = Bounds:PointToWorldSpace(Vector3.new(Half.X * X, Half.Y * Y, Half.Z * Z))
			local Position = Frame:PointToWorldSpace(Root.CFrame:PointToObjectSpace(Corner))
			Low = Low and Vector3.new(math.min(Low.X, Position.X), math.min(Low.Y, Position.Y), math.min(Low.Z, Position.Z)) or Position
			High = High and Vector3.new(math.max(High.X, Position.X), math.max(High.Y, Position.Y), math.max(High.Z, Position.Z)) or Position
		end end end
		Low = Vector3.new(math.floor(Low.X / 4) * 4 - 1, math.floor(Low.Y / 4) * 4 - 1, math.floor(Low.Z / 4) * 4 - 1)
		High = Vector3.new(math.ceil(High.X / 4) * 4 + 1, math.ceil(High.Y / 4) * 4 + 1, math.ceil(High.Z / 4) * 4 + 1)
		table.insert(Points, (Low + High) / 2)
		for _, X in {Low.X, High.X} do for _, Y in {Low.Y, High.Y} do for _, Z in {Low.Z, High.Z} do table.insert(Points, Vector3.new(X, Y, Z)) end end end
	end
	local Key = Mob .. "/" .. Id
	local Time = os.clock()
	local Check = Self.TowerChecks[Key] or {Observers = {}}
	local Same = Check.Points and #Check.Points == #Points
	if Same then for Index, Position in Points do if (Position - Check.Points[Index]).Magnitude > 0.05 then Same = false; break end end end
	if Same and Check.At and Time < Check.At then if Check.Blocked then Self.TowerStatus = Check.Reason end; return Check.Blocked, Check.Reason end
	local Others = Players:GetPlayers()
	local Ignore = {Character}
	if Self.Alive then table.insert(Ignore, Self.Alive) end
	for _, Other in Others do if Other.Character then table.insert(Ignore, Other.Character) end end
	for _, Name in {"ClientVFX", "ClientEffects", "Mounts", "Summons", "AttackRings", "QuestChestFX"} do local Folder = workspace:FindFirstChild(Name); if Folder then table.insert(Ignore, Folder) end end
	local Params = RaycastParams.new()
	Params.FilterType, Params.IgnoreWater, Params.RespectCanCollide = Enum.RaycastFilterType.Exclude, true, false
	local Budget = Self.TowerRayBudget
	if not Budget or Time >= Budget.Until then Budget = {Count = 0, Until = Time + 0.1}; Self.TowerRayBudget = Budget end
	local Blocked, Reason, Observed, Unknown = false, nil, 0, 0
	local DefaultZoom = game:GetService("StarterPlayer").CameraMaxZoomDistance
	for Other, Cached in Check.Observers do if Time >= Cached.Until then Check.Observers[Other] = nil end end
	for _, Other in Others do
		if Other ~= Player then
			local OtherCharacter = Other.Character
			local Anchor
			for _, Name in {"Head", "HumanoidRootPart", "UpperTorso", "Torso"} do
				local Part = OtherCharacter and OtherCharacter:FindFirstChild(Name)
				if Part and Part:IsA("BasePart") and Part:IsDescendantOf(workspace) then Anchor = Part; break end
			end
			if Anchor then
				Observed += 1
				local Eye = Anchor.Position + (Anchor.Name == "Head" and Vector3.zero or Vector3.new(0, 1.5, 0))
				local Zoom = math.max(0, math.min(DefaultZoom, Other.CameraMaxZoomDistance or DefaultZoom))
				if Other:GetAttribute("InDungeon") or Other:GetAttribute("InVespera") then Zoom = math.min(Zoom, 20) end
				local Cached = Check.Observers[Other]
				local Hidden = Cached and #Cached.Points == #Points and Time < Cached.Until and (Cached.Eye - Eye).Magnitude < 0.05 and Cached.Zoom == Zoom
				if Hidden then for Index, Position in Points do if (Position - Cached.Points[Index]).Magnitude > 0.05 then Hidden = false; break end end end
				if Hidden then
					for Part, Data in Cached.Occluders do
						if not Part:IsDescendantOf(workspace) or not Data.Terrain and (Part.CFrame ~= Data.Frame or Part.Size ~= Data.Size or Part.Transparency ~= Data.Transparency or Part.Material ~= Data.Material or Part.CanQuery ~= Data.CanQuery) then Hidden = false; break end
					end
				end
				if not Hidden then
					local Delta = Destination - Eye
					local Forward = Vector3.new(Delta.X, 0, Delta.Z)
					Forward = Forward.Magnitude > 0.01 and Forward.Unit or Vector3.new(0, 0, -1)
					local Side, Up = Vector3.new(-Forward.Z, 0, Forward.X), Vector3.new(0, 1, 0)
					local Origins, Occluders = {}, {}
					for _, Position in Points do
						local Clear = Self:TraceTowerSight(Eye, Position, Ignore, Params, Budget, Occluders)
						if Clear ~= false then Blocked, Reason = true, Clear and (Other.DisplayName or Other.Name or "Another player") .. " could see the farming character" or "Sightline data is incomplete · staying hidden"; break end
					end
					if Blocked then break end
					for _, Distance in {math.min(6, Zoom), Zoom} do
						for _, Direction in {Forward, -Forward, Side, -Side, Up, -Up, (Side + Up).Unit, (-Side + Up).Unit} do
							local Clear, Hit = Self:TraceTowerSight(Eye, Eye + Direction * Distance, Ignore, Params, Budget, Occluders, true)
							if Clear == nil then Blocked, Reason = true, "Camera visibility could not be confirmed · staying hidden"; break end
							local Origin = Clear and Eye + Direction * Distance or Eye + Direction * math.max(0, (Hit - Eye).Magnitude - 0.5)
							if (Origin - Eye).Magnitude > 0.5 then table.insert(Origins, Origin) end
						end
						if Blocked then break end
					end
					if Blocked then break end
					for _, Origin in Origins do
						for _, Position in Points do
							local Clear = Self:TraceTowerSight(Origin, Position, Ignore, Params, Budget, Occluders)
							if Clear ~= false then Blocked, Reason = true, Clear and (Other.DisplayName or Other.Name or "Another player") .. " could see the farming character" or "Sightline data is incomplete · staying hidden"; break end
						end
						if Blocked then break end
					end
					if Blocked then break end
					local Until = Time + 0.5
					for _, Data in Occluders do if Data.Terrain then Until = Time + 0.1; break end end
					Check.Observers[Other] = {Eye = Eye, Zoom = Zoom, Points = Points, Until = Until, Occluders = Occluders}
				end
			elseif not Other:GetAttribute("InCreator") and not Other:GetAttribute("InSlotMenu") and not Other:GetAttribute("ChoosingSlot") then
				Unknown += 1
			end
		end
	end
	if Blocked then
		Check.ClearAt, Check.WasBlocked = nil, true
	elseif Check.WasBlocked then
		Check.ClearAt = Check.ClearAt or Time + 2
		if Time < Check.ClearAt then Blocked, Reason = true, "Waiting for sightlines to remain blocked" else Check.ClearAt, Check.WasBlocked = nil, nil end
	end
	Check.At, Check.Points, Check.Blocked, Check.Reason = Time + 0.1, Points, Blocked, Reason
	Self.TowerChecks[Key] = Check
	Self.TowerSightStatus = Mob .. " · " .. Observed .. " loaded observer(s) checked · " .. Unknown .. " unloaded player(s) uncheckable" .. (Blocked and " · " .. Reason or "")
	if Blocked then Self.TowerStatus = Reason end
	return Blocked, Reason
end

function Suite.TowerEmpty(Self)
	local Time = os.clock()
	local Check = Self.TowerQuestCheck or {}
	if Check.At and Time < Check.At then return not Check.Blocked, Check.Reason end
	local Halls = Self.Native.Regions.Get("RootHalls")
	local Gate = Self.Native.Regions.Get("TowerGate")
	if not Halls or not Halls.Box or not Gate or not Gate.Box then Self.TowerQuestStatus = "Tower bounds are unavailable · skipping tower quests"; return false, Self.TowerQuestStatus end
	local Tower = workspace:FindFirstChild("TowerGrounds")
	Tower = Tower and Tower:FindFirstChild("Tower")
	local Frame, Size
	if Tower and Tower:IsA("Model") and Tower:FindFirstChildWhichIsA("BasePart", true) then Frame, Size = Tower:GetBoundingBox() end
	local Blocked, Reason = false, nil
	for _, Other in Players:GetPlayers() do
		if Other ~= Player then
			local Name = Other.DisplayName or Other.Name or "Another player"
			if Other:GetAttribute("InDungeon") == "RootHalls" then Blocked, Reason = true, Name .. " is in Root Halls"; break end
			local Character = Other.Character
			local Anchor
			for _, Name in {"HumanoidRootPart", "Head", "UpperTorso", "Torso"} do
				local Part = Character and Character:FindFirstChild(Name)
				if Part and Part:IsA("BasePart") and Part:IsDescendantOf(workspace) then Anchor = Part; break end
			end
			if Anchor then
				local Point = Anchor.Position
				local Box = Halls and Halls.Box
				local InHalls = Box and Point.X >= Box[1] and Point.X <= Box[3] and Point.Z >= Box[2] and Point.Z <= Box[4]
				Box = Gate.Box
				local InTower = Point.X >= Box[1] and Point.X <= Box[3] and Point.Z >= Box[2] and Point.Z <= Box[4]
				if Frame then
					local Local = Frame:PointToObjectSpace(Point)
					InTower = InTower or math.abs(Local.X) <= Size.X / 2 + 2 and math.abs(Local.Z) <= Size.Z / 2 + 2 and math.abs(Local.Y) <= Size.Y / 2 + 6
				end
				if InHalls or InTower then Blocked, Reason = true, Name .. " is in the tower · skipping tower quests"; break end
			elseif not Other:GetAttribute("InCreator") and not Other:GetAttribute("InSlotMenu") and not Other:GetAttribute("ChoosingSlot") then
				Blocked, Reason = true, "Cannot confirm the tower is empty · " .. Name .. " has no loaded position"
				break
			end
		end
	end
	if Blocked then Check.ClearAt, Check.WasBlocked = nil, true elseif Check.WasBlocked then
		Check.ClearAt = Check.ClearAt or Time + 2
		if Time < Check.ClearAt then Blocked, Reason = true, "Waiting for the tower to remain empty" else Check.ClearAt, Check.WasBlocked = nil, nil end
	end
	Check.At, Check.Blocked, Check.Reason = Time + 0.1, Blocked, Reason
	Self.TowerQuestCheck, Self.TowerQuestStatus = Check, Reason or "No other player detected in the tower"
	return not Blocked, Reason
end

function Suite.CancelRootHalls(Self)
	local Entry = Self.RootHalls
	if Entry.Action and (Player:GetAttribute("PortalAt") ~= Entry.PortalAt or Player:GetAttribute("InDungeon") ~= Entry.Dungeon) then Self:StopTravel(false) end
	if Entry.Prompt then pcall(Entry.Prompt.InputHoldEnd, Entry.Prompt) end
	if Entry.FloorAdded then Entry.FloorAdded:Disconnect() end
	if Entry.FloorRemoved then Entry.FloorRemoved:Disconnect() end
	for Part in Entry.Floors or {} do Self.Visited[Part] = nil end
	Entry.Copy, Entry.Floors, Entry.FloorFolder, Entry.FloorAdded, Entry.FloorRemoved, Entry.BoardReady, Entry.QuestMob = nil, nil, nil, nil, nil, nil, nil
	Entry.LoadUntil, Entry.SearchUntil = nil, nil
	Entry.Prompt, Entry.Action, Entry.Busy, Entry.Character, Entry.Room = nil, nil, nil, nil, nil
end

function Suite.RootHallsStep(Self, Boss, QuestMob)
	local Entry = Self.RootHalls
	if not (Self.Flags.Boss or Self.Flags.Quest and (QuestMob or Entry.QuestMob or Entry.Leaving)) or Self.Native.Quests.Floor ~= 1 then Self:CancelRootHalls(); return false end
	local Character, Root = Self:Character()
	local Inside = Player:GetAttribute("InDungeon") == "RootHalls"
	local Time = os.clock()
	if Entry.Action then
		if Character ~= Entry.Character then Self:CancelRootHalls(); Entry.Next = Time + 5; return false end
		local Changed = Player:GetAttribute("PortalAt") ~= Entry.PortalAt or Player:GetAttribute("InDungeon") ~= Entry.Dungeon
		if not (Entry.QuestMob and Self.Flags.Quest or not Entry.QuestMob and (Self.Flags.Boss or Self.Flags.Quest and Entry.Action == "Leave" and Entry.Leaving)) then Self:CancelRootHalls(); return false end
		if Entry.QuestMob and Entry.Action == "Enter" and not Changed and Time < Entry.HoldUntil and not Self:TowerEmpty() then Self:CancelRootHalls(); Self.FarmStatus = Self.TowerQuestStatus; return false end
		if Entry.Prompt and (Changed or Time >= Entry.HoldUntil or not Entry.Prompt.Parent or not Entry.Prompt.Enabled) then
			pcall(Entry.Prompt.InputHoldEnd, Entry.Prompt)
			Entry.Prompt = nil
		end
		if Changed then Self:StopTravel(false) end
		if Changed and Inside == (Entry.Action == "Enter") and Player:GetAttribute("PortalArrived") ~= Entry.Arrived then
			local Entered = Entry.Action == "Enter"
			local Quest = Entry.QuestMob
			Self:CancelRootHalls()
			Entry.QuestMob = Entered and Quest or nil
			Entry.InsideAt, Entry.ExitPoint, Entry.Target = Entered and Time or nil, Entered and Root.Position or nil, nil
			Entry.Leaving, Entry.SearchUntil, Entry.Skipped = nil, nil, nil
			if not Entered then Entry.Next = Time + 30 end
			Self.BossFocus, Self.FarmTarget, Self.Target = nil, nil, nil
			Self.Failures.RootHalls = nil
			Self.FarmStatus = Entered and (Quest and "Root Halls arrival confirmed · loading tower quests" or "Root Halls arrival confirmed · loading Bramwell") or "Root Halls exit confirmed · resuming other farms"
			return true
		end
		if Time >= Entry.Until then
			if Changed then
				Self.FarmStatus = "Waiting for Root Halls portal arrival confirmation"
				Self.Failures.RootHalls = "Dungeon state changed but PortalArrived has not advanced"
				return true
			end
			Self:CancelRootHalls()
			Entry.Next = Time + 30
			Self.Failures.RootHalls = "Root Halls prompt did not confirm a portal transition; retrying after backoff"
			return false
		end
		Entry.Busy = true
		Self.FarmStatus = Entry.Action == "Enter" and "Holding Root Halls gate / waiting for entry" or "Holding Root Halls exit / waiting for return"
		return true
	end
	Entry.Busy = false
	if QuestMob then Entry.QuestMob = QuestMob
	elseif Boss then
		if Inside and Entry.QuestMob and Boss.Mob ~= "Bramwell" then Entry.Leaving = true end
		Entry.QuestMob = nil
	elseif Entry.QuestMob then
		if Inside then Entry.Leaving = true else Entry.QuestMob = nil end
	end
	if Entry.QuestMob and not Self:TowerEmpty() then
		Self.FarmTarget, Self.Target, Self.ShotPart = nil, nil, nil
		if Inside then Entry.Leaving = true else Self:CancelRootHalls(); Self:Hold(); Self.FarmStatus = Self.TowerQuestStatus; return true end
	end
	if Inside then
		if not Entry.InsideAt then Entry.Cleared = nil end
		Entry.InsideAt = Entry.InsideAt or Time
		Entry.ExitPoint = Entry.ExitPoint or Root.Position
		if not Entry.Room then
			local Distance
			for _, Region in Self.Native.Regions.List do
				if Region.Id:match("^BossHollow%d+$") then
					local Box = Region.Box
					local Point = Vector3.new((Box[1] + Box[3]) / 2, (Region.YMin + Region.YMax) / 2, (Box[2] + Box[4]) / 2)
					local Cost = (Point - Entry.ExitPoint).Magnitude
					if not Distance or Cost < Distance then Entry.Room, Distance = Region, Cost end
				end
			end
		end
		if Entry.QuestMob and not Entry.Leaving then
			local Copy = Entry.Copy
			if not Copy or not Copy:IsDescendantOf(workspace) then
				Copy, Entry.BoardReady = nil, nil
				local Dungeons = workspace:FindFirstChild("Dungeons")
				local Distance
				for _, Model in Dungeons and Dungeons:GetChildren() or {} do
					if Model:IsA("Model") then
						local Cost = (Model:GetPivot().Position - Entry.ExitPoint).Magnitude
						if not Distance or Cost < Distance then Copy, Distance = Model, Cost end
					end
				end
				Entry.Copy = Copy
			end
			local Floors = Copy and Copy:FindFirstChild("Floors")
			if Floors ~= Entry.FloorFolder then
				if Entry.FloorAdded then Entry.FloorAdded:Disconnect() end
				if Entry.FloorRemoved then Entry.FloorRemoved:Disconnect() end
				for Part in Entry.Floors or {} do Self.Visited[Part] = nil end
				Entry.FloorFolder, Entry.Floors = Floors, {}
				if Floors then
					local Parts = Entry.Floors
					for _, Part in Floors:GetDescendants() do if Part:IsA("BasePart") then Entry.Floors[Part] = true end end
					Entry.FloorAdded = Floors.DescendantAdded:Connect(function(Part) if Part:IsA("BasePart") then Parts[Part] = true end end)
					Entry.FloorRemoved = Floors.DescendantRemoving:Connect(function(Part) Parts[Part], Self.Visited[Part] = nil, nil end)
				end
			end
			local Board = Copy and Copy:FindFirstChild("QuestBoard")
			if Board and Board:IsA("Model") and Board:GetAttribute("BoardId") == "RootHalls" and Board:FindFirstChildWhichIsA("BasePart", true) then Entry.BoardReady, Entry.LoadUntil = true, nil; Self.BoardSeeds.RootHalls = Board:GetBoundingBox().Position end
			if Entry.BoardReady then Entry.Target = nil; return false end
			Self:Stream(Copy and Copy:GetPivot().Position or Entry.ExitPoint)
			Self:Hold()
			Entry.LoadUntil = Entry.LoadUntil or Time + 12
			if Time < Entry.LoadUntil then Entry.Busy = true; Self.FarmStatus = "Loading the entered copy's Root Halls quest board"; return true end
			Entry.Leaving = true
			Self.Failures.RootHalls = "Root Halls quest board did not load; returning through the native exit"
		end
		if not Entry.QuestMob then
			if Entry.Target and Entry.Target.Health <= 0 then Entry.Cleared, Entry.Leaving = true, true end
			if Entry.Room and not Entry.Leaving then
				local Box = Entry.Room.Box
				local Model = Boss and Boss.Mob == "Bramwell" and Boss.Model or Entry.Target and Entry.Target.Parent
				if not Model then
					for Candidate in Self.Mobs do
						local Part = Self:Hostile(Candidate)
						if Part and Candidate:GetAttribute("MobType") == "Bramwell" and Part.Position.X >= Box[1] and Part.Position.X <= Box[3] and Part.Position.Z >= Box[2] and Part.Position.Z <= Box[4] then Model = Candidate; break end
					end
				end
				local Part = Model and Model:FindFirstChild("HumanoidRootPart")
				local Retry = Self.BossBackoff.Bramwell
				local Blocked, Reason
				if Retry then Blocked, Reason = true, Retry.Reason elseif Part then Blocked, Reason = Self:TowerOccupied("Bramwell", Part.Position, Model) end
				if Blocked then
					Entry.Leaving, Entry.Skipped, Entry.SearchUntil = true, true, nil
					Self.BossBackoff.Bramwell = {Until = Time + 3, Reason = Reason}
					Self.BossFocus, Self.FarmTarget, Self.Target, Self.ShotPart = nil, nil, nil, nil
					Self.TowerStatus = "Skipping Bramwell · " .. Reason
				end
			end
			if not Entry.Leaving and Boss and Boss.Mob == "Bramwell" and Boss.Model then
				local Point, Box = Boss.Position, Entry.Room and Entry.Room.Box
				if not Box or Point.X >= Box[1] and Point.X <= Box[3] and Point.Z >= Box[2] and Point.Z <= Box[4] then Entry.Target = Boss.Model:FindFirstChildOfClass("Humanoid"); return false end
			end
			if not Entry.Leaving then
				local Point, Distance
				local Areas = ReplicatedStorage:FindFirstChild("QuestAreas")
				Areas = Areas and Areas:FindFirstChild("Bramwell")
				for _, Area in Areas and Areas:GetChildren() or {} do
					if Area:IsA("Vector3Value") then
						local Cost = (Area.Value - Root.Position).Magnitude
						if not Distance or Cost < Distance then Point, Distance = Area.Value, Cost end
					end
				end
				if not Point and Entry.Room then
					local Region, Box = Entry.Room, Entry.Room.Box
					Point = Vector3.new((Box[1] + Box[3]) / 2, (Region.YMin + Region.YMax) / 2, (Box[2] + Box[4]) / 2)
				end
				if Point then
					Self:Stream(Point)
					local Arrived = Self:Scout(Point, true)
					if Arrived and not Entry.SearchUntil then Entry.SearchUntil = Time + 12 end
				else
					Self:Hold()
					Entry.SearchUntil = Entry.SearchUntil or Time + 12
				end
				if not Entry.SearchUntil or Time < Entry.SearchUntil then
					Entry.Busy, Self.BossFocus = true, nil
					Self.FarmStatus = "Loading Bramwell's Hollow · waiting for the live boss"
					return true
				end
				Entry.Leaving = true
				Self.Failures.RootHalls = "No live Bramwell appeared at the loaded boss area; returning through the exit"
			end
		end
	else
		Entry.InsideAt, Entry.ExitPoint, Entry.Target, Entry.Leaving, Entry.Skipped = nil, nil, nil, nil, nil
		Entry.Room = nil
		if Player:GetAttribute("InDungeon") ~= nil or Player:GetAttribute("InVespera") ~= nil or (Entry.Next or 0) > Time or not Entry.QuestMob and (Entry.Cleared or Self.BossBackoff.Bramwell or Boss and Boss.Mob ~= "Bramwell") then return false end
	end
	if Inside and Entry.Leaving and (Entry.Next or 0) > Time then Entry.Busy = true; Self:Hold(); Self.FarmStatus = "Waiting to retry the Root Halls exit"; return true end
	Entry.Busy = true
	Self.Target = nil
	local Container = Inside and workspace:FindFirstChild("Dungeons") or workspace:FindFirstChild("TowerGrounds")
	if Inside and Container then
		local Copy, Distance
		for _, Model in Container:GetChildren() do
			if Model:IsA("Model") then
				local Cost = (Model:GetPivot().Position - Entry.ExitPoint).Magnitude
				if not Distance or Cost < Distance then Copy, Distance = Model, Cost end
			end
		end
		Container = Copy
	elseif Container then Container = Container:FindFirstChild("Tower") end
	local Prompt = Container and Container:FindFirstChild(Inside and "LeaveRootHalls" or "EnterRootHalls", true)
	local Parent = Prompt and Prompt:IsA("ProximityPrompt") and Prompt.Parent
	local Point
	if Parent then
		if Parent:IsA("Attachment") then Point = Parent.WorldPosition elseif Parent:IsA("BasePart") then Point = Parent.Position elseif Parent:IsA("Model") then Point = Parent:GetPivot().Position end
	end
	if not Point then
		if Inside then Point = Entry.ExitPoint else
			local Areas = ReplicatedStorage:FindFirstChild("QuestAreas")
			Areas = Areas and Areas:FindFirstChild("Vorgath")
			local Gate = Areas and Areas:FindFirstChild("TowerGate")
			if Gate and Gate:IsA("Vector3Value") then Point = Gate.Value end
		end
		if Point then
			Self:Scout(Point, true)
			Self:Stream(Point)
			if Vector3.new(Point.X - Root.Position.X, 0, Point.Z - Root.Position.Z).Magnitude < 32 then Entry.LoadUntil = Entry.LoadUntil or Time + 12 end
		elseif not Inside then
			Self:CancelRootHalls()
			Entry.Next = Time + 5
			return false
		else Self:Hold(); Entry.LoadUntil = Entry.LoadUntil or Time + 12 end
		Self.FarmStatus = Inside and "Loading the native Root Halls exit" or "Travelling below the tower to load EnterRootHalls"
		if Entry.LoadUntil and Time >= Entry.LoadUntil then Self:CancelRootHalls(); Entry.LoadUntil, Entry.Next = nil, Time + 30; Self.Failures.RootHalls = "Native Root Halls prompt has not loaded; retrying after backoff" end
		return true
	end
	local Reach = Prompt.MaxActivationDistance
	if not Prompt.Enabled or Reach <= 0 then
		Entry.LoadUntil = Entry.LoadUntil or Time + 12
		Self:Hold()
		Self.FarmStatus = "Waiting for the Root Halls prompt to become enabled"
		if Time >= Entry.LoadUntil then Self:CancelRootHalls(); Entry.LoadUntil, Entry.Next = nil, Time + 30; Self.Failures.RootHalls = "Root Halls prompt is disabled; native requirements remain enforced" end
		return true
	end
	Entry.LoadUntil = nil
	local Depth = math.min(6.5, math.max(0.5, Reach - 1))
	local Ground = Self:GroundY(Point, nil, 0.5)
	local Goal = Vector3.new(Point.X, math.min(Point.Y - Depth, Ground and Ground - 6.5 or Point.Y - Depth), Point.Z)
	if (Prompt.RequiresLineOfSight or (Goal - Point).Magnitude >= Reach) and Vector3.new(Point.X - Root.Position.X, 0, Point.Z - Root.Position.Z).Magnitude <= math.max(1, Reach * 0.5) then Goal = Point - Vector3.new(0, math.min(2, Reach * 0.5), 0); Depth = nil end
	Self:Move(Goal, Point, nil, Depth)
	Self.FarmStatus = Inside and "Travelling to the Root Halls exit" or "Travelling to the Root Halls entry prompt"
	if (Root.Position - Point).Magnitude > math.max(0, Reach - 0.25) or (Root.Position - Goal).Magnitude > 1 then return true end
	Entry.Action, Entry.Prompt, Entry.Character = Inside and "Leave" or "Enter", Prompt, Character
	Entry.PortalAt, Entry.Arrived, Entry.Dungeon = Player:GetAttribute("PortalAt"), Player:GetAttribute("PortalArrived"), Player:GetAttribute("InDungeon")
	Entry.HoldUntil, Entry.Until = Time + math.max(0, Prompt.HoldDuration) + 0.15, Time + math.max(0, Prompt.HoldDuration) + 12
	local Success, Failure = pcall(Prompt.InputHoldBegin, Prompt)
	if not Success then Self:CancelRootHalls(); Entry.Next = Time + 30; Self.Failures.RootHalls = tostring(Failure) end
	return true
end

function Suite.QuestStep(Self)
	Self.FarmTarget, Self.FarmMob = nil, nil
	if not Self.Flags.Boss then Self.BossFocus = nil end
	if not (Self.Flags.Quest or Self.Flags.Boss) or not Self:CanAct(true) then Self:CancelRootHalls(); Self:StopTravel(); Self.FarmStatus = (Self.Flags.Quest or Self.Flags.Boss) and "Farm paused: character or menu state" or "Farm off"; return end
	if not Self:CanAct() then Self:CancelRootHalls(); Self:Hold(); Self.FarmStatus = "Holding underground while combat is disabled"; return end
	local Character, Root = Self:Character()
	if Self.Travel and Self.Travel.Above and Self.Travel.Target then
		local Part = Self.Travel.Target:FindFirstChild("HumanoidRootPart")
		if Part then
			local Blocked, Reason = Self:TowerOccupied(Self.Travel.Target:GetAttribute("MobType"), Part.Position, Self.Travel.Target)
			if Blocked then Self.BossFocus, Self.Target, Self.ShotPart = nil, nil, nil; Self:Hold(Self.Travel.Surface); Self.FarmStatus = Reason end
		end
	end
	if not Self.Profile then Self:Hold(); Self.FarmStatus = "Equip a weapon for farming"; return end
	local Active, Taken, Level, Occupied = Self:QuestInventory()
	if not Active then Self:Hold(); Self.FarmStatus = "Waiting for replicated quest data"; return end
	local Boss = Self.Flags.Boss and Self:BossChoice(Root) or nil
	Self.BossFocus = Boss
	local Inside = Player:GetAttribute("InDungeon") == "RootHalls"
	if not Self.QuestPending and (Boss or Self.RootHalls.Action or Self.RootHalls.Leaving or Inside and not Self.RootHalls.QuestMob) and Self:RootHallsStep(Boss, Self.RootHalls.Action and Self.RootHalls.QuestMob or nil) then return end
	if not Boss and not Self.Flags.Quest then Self:Hold(); Self.FarmStatus = Self.TowerStatus or "Boss farm waiting for an available boss or miniboss"; return end
	if Self.QuestPending then Self:Hold(); Self.FarmStatus = "Waiting for quest " .. (Self.QuestPending.Action == "Abandon" and "abandonment" or "acceptance"); return end
	if Boss and Boss.Area then
		local Arrived, Ground = Self:Scout(Boss.Position, true)
		if (Arrived or not Ground and Vector3.new(Boss.Position.X - Root.Position.X, 0, Boss.Position.Z - Root.Position.Z).Magnitude < 32) and (not Self.Visited[Boss.Area] or os.clock() - Self.Visited[Boss.Area] >= 30) then Self.Visited[Boss.Area] = os.clock() end
		Self.FarmStatus = "Checking " .. Boss.Mob .. " spawn area · waiting for a live boss"
		return
	end
	local Quests = Self.Native.Quests
	local Window = Quests.Window(workspace:GetServerTimeNow())
	local SelectedId = not Boss and Self.Settings.Quest ~= "Automatic" and Self.QuestChoices[Self.Settings.Quest] or nil
	local Selected = SelectedId and Quests.Definitions[SelectedId]
	if not Boss and Self.Settings.Quest ~= "Automatic" and not Selected then Self:Hold(); Self.FarmStatus = "Selected quest is unavailable"; return end
	local Groups, Seen = {}, {}
	if Boss then Groups[Boss.Mob] = {Mob = Boss.Mob, Active = {}, Offers = {}, Rank = 0, Level = 0, Main = {Definition = {Tier = "Boss"}}} end
	local Ranks = {F = 1, C = 2, B = 3, A = 4, S = 5}
	local function Add(Id, Definition, IsActive, BoardId, Point)
		if not Definition or Definition.Enabled == false or (not Boss and Definition.Miniboss) or Definition.Objective.Kind ~= "Defeat" or not Quests.OnThisFloor(Id) then return end
		if Seen[Id] or Boss and Definition.Objective.Mob ~= Boss.Mob then return end
		if not Boss and Self:BossProfile(Definition.Objective.Mob) then return end
		Seen[Id] = true
		if Selected and Definition.Objective.Mob ~= Selected.Objective.Mob then return end
		local Mob = Definition.Objective.Mob
		local Group = Groups[Mob]
		if not Group then Group = {Mob = Mob, Tower = Self.TowerMobs[Mob] == true, Active = {}, Offers = {}, Rank = 0, Level = 0}; Groups[Mob] = Group end
		local Rank = Ranks[Definition.Tier] or 0
		local Row = {Id = Id, Definition = Definition, Board = BoardId, Point = Point, Rank = Rank}
		table.insert(IsActive and Group.Active or Group.Offers, Row)
		if Rank > Group.Rank or Rank == Group.Rank and Definition.LevelRequirement > Group.Level then Group.Rank, Group.Level, Group.Main = Rank, Definition.LevelRequirement, Row end
	end
	for _, Entry in Active:GetChildren() do
		local Definition = Quests.Definitions[Entry.Name]
		if Entry:IsA("ValueBase") and not Self.QuestRemovals[Entry.Name] and Definition and type(Entry.Value) == "number" and Entry.Value < Definition.Objective.Count then Add(Entry.Name, Definition, true) end
	end
	for Id in Self.QuestReceipts do Add(Id, Quests.Definitions[Id], true) end
	local Boards = Quests.BoardModels()
	if Boss or Occupied < Quests.MaxActive then
		for BoardId, Board in Quests.Boards do
			if (Board.Floor or 1) == Quests.Floor then
				local Model = Boards[BoardId]
				local Frame = Model and Model:FindFirstChildWhichIsA("BasePart", true) and Model:GetBoundingBox()
				local Point = Frame and Frame.Position or Self.BoardSeeds[BoardId]
				if Frame then Self.BoardSeeds[BoardId] = Point end
					if Point or Boss or BoardId == "RootHalls" then
					local Offers = table.clone(Quests.Offers(Window, BoardId))
					if Boss then for _, Id in Quests.MinibossOffers(Quests.MinibossHour(workspace:GetServerTimeNow()), BoardId) do table.insert(Offers, Id) end end
					for _, Id in Offers do
						local Definition = Quests.Definitions[Id]
						local Previous = Taken:FindFirstChild(Id)
						if Definition and (Boss or Definition.LevelRequirement <= Level.Value) and not Active:FindFirstChild(Id) and not Self.QuestReceipts[Id] and (not Previous or Previous.Value ~= Self:QuestEpoch(Id)) and (Boss or not Self.QuestBackoff[Id] or os.clock() >= Self.QuestBackoff[Id]) then Add(Id, Definition, false, BoardId, Point) end
					end
				end
			end
		end
	end
	for Model in Self.Mobs do
		local Group = Groups[Model:GetAttribute("MobType") or Model.Name]
		if Group and Self:Hostile(Model) then
			Group.Known = true
			local Position, Reason = Self:FarmPosition(Model)
			if Position then Group.Safe = true elseif Reason == "Terrain has not loaded" then Group.Unknown = true end
		end
	end
	local Best, Score
	local TowerReason
	for _, Group in Groups do
		local Available = true
		if Group.Tower then
			local Empty, Reason = Self:TowerEmpty()
			Available = Empty and (Inside or (Self.RootHalls.Next or 0) <= os.clock())
			if not Available then TowerReason = Reason or "Tower entry is waiting to retry" end
		end
		if Available and (Boss or Group.Tower or Group.Safe or not Group.Known or Group.Unknown) then
			local Value = Group.Rank * 100000000 + Group.Level * 10000 + math.min(#Group.Active, 3) * 100
			if Self.BundleMob == Group.Mob and #Group.Active > 0 then Value += 500000 end
			if not Score or Value > Score then Best, Score = Group, Value end
		end
	end
	if not Best then
		if Inside and Self.RootHalls.QuestMob and Self:RootHallsStep(nil) then return end
		Self:Hold()
		Self.FarmStatus = TowerReason or (next(Groups) and "No enemy has a reachable, covered underground position" or Occupied >= Quests.MaxActive and "Quest slots full · existing quests kept" or "No eligible offered combat quest · refresh in " .. math.ceil(Quests.SecondsLeft(workspace:GetServerTimeNow())) .. "s")
		return
	end
	Self.BundleMob = Best.Mob
	if not Boss and (Best.Tower or Inside and Self.RootHalls.QuestMob) then
		if Self:RootHallsStep(nil, Best.Tower and Best.Mob or nil) then return end
		if Best.Tower then
			local Board = Self.RootHalls.Copy and Self.RootHalls.Copy:FindFirstChild("QuestBoard")
			if Board and Board:FindFirstChildWhichIsA("BasePart", true) then
				Boards.RootHalls = Board
				local Point = Board:GetBoundingBox().Position
				for _, Offer in Best.Offers do if Offer.Board == "RootHalls" then Offer.Point = Point end end
			end
		end
	end
	table.sort(Best.Offers, function(Left, Right)
		local ABlocked, BBlocked = (Self.QuestBackoff[Left.Id] or 0) > os.clock(), (Self.QuestBackoff[Right.Id] or 0) > os.clock()
		if ABlocked ~= BBlocked then return not ABlocked end
		if Left.Rank ~= Right.Rank then return Left.Rank > Right.Rank end
		local A, B = Left.Point and (Left.Point - Root.Position).Magnitude or math.huge, Right.Point and (Right.Point - Root.Position).Magnitude or math.huge
		return A == B and Left.Id < Right.Id or A < B
	end)
	local Offer = #Best.Active < Quests.MaxActive and Best.Offers[1] or nil
	if Offer and (Boss or Occupied < Quests.MaxActive) then
		if not Offer.Point then
			if Boss then Self:Scout(Boss.Position, true) else Self:Hold() end
			Self.FarmStatus = "Loading " .. Offer.Board .. " quest board"
			return
		end
		local Nearest, Distance = Quests.NearestBoard(Root.Position)
		local CloseBoard = Nearest and Boards[Nearest]
		local Reach = Self.BoardDepth and Self.BoardDepth + 1 or Quests.BoardReach - 1
		local OfferedHere = Nearest and (table.find(Quests.Offers(Window, Nearest), Offer.Id) or Boss and table.find(Quests.MinibossOffers(Quests.MinibossHour(workspace:GetServerTimeNow()), Nearest), Offer.Id))
		local InRange = CloseBoard and CloseBoard:FindFirstChildWhichIsA("BasePart", true) and OfferedHere and Distance <= Reach
		local Depth = math.min(Quests.BoardReach - 2, Self.BoardDepth or Quests.BoardReach - 2)
		local Goal = InRange and Root.Position or Offer.Point - Vector3.new(0, Depth, 0)
		Self:Move(Goal, Offer.Point, nil, Depth)
		Self.FarmStatus = (InRange and "Collecting " or "Going below board for ") .. Best.Mob .. " quests · " .. Occupied .. "/" .. Quests.MaxActive .. " slots"
		if InRange and os.clock() >= Self.NextQuest then
			if (Self.QuestBackoff[Offer.Id] or 0) > os.clock() then Self.FarmStatus = "Waiting to retry " .. Offer.Definition.Name; return end
			if Boss and Occupied >= Quests.MaxActive then
				local Drop, Cost
				local Candidates = {}
				for _, Entry in Active:GetChildren() do if Entry:IsA("ValueBase") then Candidates[Entry.Name] = Entry.Value end end
				for Id in Self.QuestReceipts do Candidates[Id] = Candidates[Id] or 0 end
				for Id, Progress in Candidates do
					local Definition = Quests.Definitions[Id]
					if Definition and not Definition.Outside and Definition.Objective.Kind == "Defeat" and Definition.Objective.Mob ~= Boss.Mob and type(Progress) == "number" and Progress < Definition.Objective.Count and not Self.QuestRemovals[Id] and (not Self.QuestBackoff[Id] or os.clock() >= Self.QuestBackoff[Id]) then
						local Value = (Definition.Miniboss and 1000 or 0) + Progress / Definition.Objective.Count * 100 + (Ranks[Definition.Tier] or 0)
						if not Cost or Value < Cost then Drop, Cost = Id, Value end
					end
				end
				if Drop then Self:QuestAction("Abandon", Drop, Depth); Self.FarmStatus = "Making room for " .. Boss.Mob .. " quests"
				else Self.FarmStatus = "Boss quests need a slot · keeping noncombat/completed quests" end
			else Self:QuestAction("Take", Offer.Id, Depth) end
		end
		return
	end
	Self.FarmMob = Best.Mob
	local Target
	if Boss then Target = Boss.Model else Target = Self:Closest(Root.Position, math.huge, Best.Mob, true, true) end
	local PositionFailure
	if Target then
		local Goal, Depth, _, Face, Above = Self:FarmPosition(Target)
		if Goal then
			Self.FarmTarget = Target
			Self:Move(Goal, Face, Target, Depth, Above)
			Self.FarmStatus = Best.Mob .. " · " .. #Best.Active .. " quest(s) · " .. Best.Main.Definition.Tier .. " rank" .. string.format(Above and " · %.1f above hitbox" or " · %.1f below hitbox", Depth)
			return
		end
		PositionFailure = Depth
	end
	if Boss then Self:Scout(Boss.Position, true); Self.FarmStatus = Boss.Mob .. " · " .. (PositionFailure or "loading boss spawn"); return end
	local Areas = ReplicatedStorage:FindFirstChild("QuestAreas")
	Areas = Areas and Areas:FindFirstChild(Best.Mob)
	local Spawns = Areas and Areas:GetChildren() or {}
	if Best.Tower then for Part in Self.RootHalls.Floors or {} do table.insert(Spawns, Part) end end
	local Area, Point, Cost
	local Frame, Size
	if Best.Tower and Self.RootHalls.Copy then Frame, Size = Self.RootHalls.Copy:GetBoundingBox() end
	for _, Entry in Spawns do
		if (Entry:IsA("Vector3Value") or Best.Tower and Entry:IsA("BasePart")) and (not Self.Visited[Entry] or os.clock() - Self.Visited[Entry] > 20) then
			local Position = Entry:IsA("Vector3Value") and Entry.Value or Entry.Position + Vector3.new(0, (math.abs(Entry.CFrame.RightVector.Y) * Entry.Size.X + math.abs(Entry.CFrame.UpVector.Y) * Entry.Size.Y + math.abs(Entry.CFrame.LookVector.Y) * Entry.Size.Z) / 2 + 0.5, 0)
			local Local = Frame and Frame:PointToObjectSpace(Position)
			if not Best.Tower or Local and math.abs(Local.X) <= Size.X / 2 + 2 and math.abs(Local.Y) <= Size.Y / 2 + 2 and math.abs(Local.Z) <= Size.Z / 2 + 2 then
				local Distance = (Position - Root.Position).Magnitude
				if not Cost or Distance < Cost then Area, Point, Cost = Entry, Position, Distance end
			end
		end
	end
	if Area then
		local Arrived, Ground = Self:Scout(Point, Best.Tower)
		if Arrived then Self.Visited[Area] = os.clock() end
		Self.FarmStatus = (Ground and "Searching " or "Loading terrain for ") .. Best.Mob .. " spawn area"
	else
		Self:Hold()
		if Best.Tower and Self.RootHalls.Copy then Self:Stream(Self.RootHalls.Copy:GetPivot().Position) end
		Self.FarmStatus = "Waiting for safe " .. Best.Mob .. " respawns or spawn areas"
	end
end

function Suite.ChestStep(Self)
	if Self.RootHalls.QuestMob and not Self:TowerEmpty() then Self.ChestTarget = nil; Self.ChestStatus = "Chest collection yielding to tower quest exit"; return false end
	if Self.RootHalls.Busy then Self.ChestTarget = nil; Self.ChestStatus = "Chest collection waiting for Root Halls travel"; return false end
	local Character, Root = Self:Character()
	if not Self.Flags.Chests or not Self:CanAct(true) then
		if Self.ChestTarget then
			Self.ChestTarget = nil
			if (Self.Flags.Quest or Self.Flags.Boss) and Self:CanAct(true) then Self:Hold() else Self:StopTravel() end
		end
		Self.ChestStatus = Self.Flags.Chests and "Chest collection paused" or "Chest collection off"
		return false
	end
	local Target, Record, Distance
	for Model, Entry in Self.Chests do
		local Part = Model.PrimaryPart
		if Model.Parent == Self.ChestFolder and Model:GetAttribute("OwnerUserId") == Player.UserId and type(Model:GetAttribute("ChestId")) == "string" and Model:GetAttribute("OpenedAt") == nil and not Model:GetAttribute("Gone") and Part and not Entry.Accepted and (not Entry.Backoff or os.clock() >= Entry.Backoff) and (not Self.ChestPending or Self.ChestPending.Model == Model) then
			local Cost = (Part.Position - Root.Position).Magnitude
			if not Distance or Cost < Distance then Target, Record, Distance = Model, Entry, Cost end
		end
	end
	if not Target then
		if Self.ChestTarget then
			Self.ChestTarget = nil
			if (Self.Flags.Quest or Self.Flags.Boss) and Self:CanAct(true) then Self:Hold() else Self:StopTravel() end
		end
		Self.ChestStatus = "No unclaimed owned chest is ready"
		return false
	end
	Self.ChestTarget, Self.FarmTarget, Self.FarmMob, Self.Target = Target, nil, nil, nil
	local Point = Target.PrimaryPart.Position
	local Depth = math.min(6.5, Self.Native.Quests.ChestReach - 2)
	local Ground = Self:GroundY(Point, nil, 0.5)
	local Goal = Vector3.new(Point.X, math.min(Point.Y - Depth, Ground and Ground - math.max(Depth, Self:Cover()) or Root.Position.Y), Point.Z)
	Self:Move(Goal, nil, nil, Depth)
	Self.ChestStatus = "Approaching owned chest · " .. math.floor(Distance) .. " studs"
	if Self.ChestPending then Self.ChestStatus = "Waiting for chest acknowledgement"; return true end
	if not Ground then Self:Stream(Point); return true end
	if Record.Next and os.clock() < Record.Next then return true end
	if Distance > Self.Native.Quests.ChestReach - 1 or workspace:GetServerTimeNow() - (Target:GetAttribute("SpawnedAt") or 0) < 2 then return true end
	local Reveal = Target:GetAttribute("RevealOnLook") == true and Target:GetAttribute("RevealedAt") == nil
	local Id = Target:GetAttribute("ChestId")
	local Pending = {Model = Target}
	Self.ChestPending = Pending
	Record.Next = os.clock() + 2
	local Payload = {Id = Id}
	if Reveal then Payload.Reveal = true end
	Self.ChestStatus = Reveal and "Revealing owned chest" or "Opening owned chest"
	Self.ChestRequest:Request(Payload):andThen(function(Reply)
		if Self.Dead or Self.ChestPending ~= Pending then return end
		Self.ChestPending = nil
		if Reply and Reply.ok then
			Self.Failures.Chest = nil
			if not Reveal then Record.Accepted = true; Self.Counts.ChestsOpened = (Self.Counts.ChestsOpened or 0) + 1 end
		else
			Record.Backoff = os.clock() + 5
			Self.Failures.Chest = tostring(Reply and Reply.message or "Chest opening declined")
		end
	end, function(Failure)
		if Self.ChestPending == Pending then Self.ChestPending = nil end
		if not Self.Dead then Record.Backoff = os.clock() + 5; Self.Failures.Chest = tostring(Failure) end
	end)
	return true
end

function Suite.BuffStep(Self, Stopping)
	local Character, Root, Humanoid = Self:Character()
	if not Self.Ready or not Character then return end
	local Skills, Data = Self.Native.Skills, Self.Native.SkillData
	local TargetRoot, TargetHumanoid = Self:Hostile(Self.FarmTarget)
	local Travel = Self.Travel
	local Positioned = Travel and (Travel.Above and Travel.Target == Self.FarmTarget and (Root.Position - Travel.Point).Magnitude <= 1.5 or not Travel.Above and Travel.GroundY and Root.Position.Y + Self:Cover() <= Travel.GroundY + 0.05)
	local Combat = not Stopping and (Self.Flags.Quest or Self.Flags.Boss) and Self.Settings.FarmBuffs and not Self.ChestTarget and Self:CanAct() and TargetRoot and TargetHumanoid.Health > 1 and Positioned and (Self:Contact(Self.FarmTarget, Root.Position) - Root.Position).Magnitude <= Self:Reach() and not Self:TowerOccupied(Self.FarmTarget:GetAttribute("MobType"), TargetRoot.Position, Self.FarmTarget)
	if Combat then Self.BuffCombatAt = os.clock() end
	local Status = {}
	for _, Id in {"KarmaAwakening", "SpineImplant", "DemonMark"} do
		local Definition = Data.Get(Id)
		local Entry = Self.Buffs[Id]
		if not Entry or Entry.Character ~= Character then Entry = {Character = Character, Next = 0}; Self.Buffs[Id] = Entry end
		local Active = Character:GetAttribute(Definition.ToggleAttribute) == true
		if Id == "DemonMark" then Active = Active and Character:GetAttribute("StandOut") == Id end
		if Entry.Pending then
			if Active == Entry.Pending.On then
				Entry.Owned = Entry.Pending.On
				if not Entry.Pending.On and Id ~= "DemonMark" then Entry.Next = math.max(Entry.Next, os.clock() + 8) end
				Entry.Pending = nil
			elseif os.clock() >= Entry.Pending.Until then
				Entry.Pending, Entry.Next = nil, os.clock() + 8
			end
		end
		if Entry.Owned and not Active and not Entry.Pending then Entry.Owned, Entry.Next = false, os.clock() + (Id == "DemonMark" and 0 or 8) end
		local Desired = Active
		local Health = Humanoid.Health / math.max(1, Humanoid.MaxHealth)
		local Stamina = (Character:GetAttribute("Stamina") or 0) / math.max(1, Character:GetAttribute("MaxStamina") or 100)
		local Cost = Definition.OffCost or 0
		if Id == "SpineImplant" and Skills.Has("ImSpecial") and not Skills.IsDisabled("ImSpecial") and Player:GetAttribute("Lineage") == Data.Get("ImSpecial").Lineage then Cost *= Data.Get("ImSpecial").OffCostScale end
		local Idle = os.clock() - (Self.BuffCombatAt or -math.huge)
		if Active and Entry.Owned then
			if Stopping or not (Self.Flags.Quest or Self.Flags.Boss) or not Self.Settings.FarmBuffs then Desired = false
			elseif Id == "KarmaAwakening" or Id == "DemonMark" then Desired = Combat or Idle < 1.5
			else Desired = Stamina > math.max(Definition.MinStamina, Definition.StaminaDrain * 2) and (Combat or Idle < 8) end
			if not Desired and Cost > 0 and Health <= Cost + 0.05 then Desired = true; table.insert(Status, Definition.Name .. ": health too low for safe deactivation") end
		elseif not Active and Combat and Skills.Has(Id) and not Skills.IsDisabled(Id) and not Data.LockedByForm(Character, Id) and (not Definition.Lineage or Definition.Lineage == Player:GetAttribute("Lineage")) and (not Definition.Blessing or Definition.Blessing == Player:GetAttribute("Blessing")) then
			if Id == "KarmaAwakening" then
				local Time, Maximum = Player:GetAttribute(Definition.MeterTime), Player:GetAttribute(Definition.MeterMax)
				Desired = type(Time) == "number" and type(Maximum) == "number" and Time >= math.max(Definition.MinTime, Maximum * 0.5)
			elseif Id == "DemonMark" then
				local Time, Maximum = Player:GetAttribute(Definition.MeterTime), Player:GetAttribute(Definition.MeterMax)
				Desired = Character:GetAttribute("StandOut") == nil and Character:GetAttribute("StandSummoned") ~= true and type(Time) == "number" and type(Maximum) == "number" and Maximum >= Definition.MeterMin and Time >= Definition.MeterMin and (Self:Contact(Self.FarmTarget, Root.Position) - Root.Position).Magnitude <= math.clamp(Self.Settings.MeleeRange, 5, 30)
			else
				Desired = not Character:GetAttribute("HeavenlyRestriction") and Character:GetAttribute("BlessingForm") ~= "HeavenlyRestriction" and Health >= math.max(0.8, Cost * 2 + 0.25) and Stamina >= 0.9 and (Player:GetAttribute("SpineImplantReadyAt") or 0) <= workspace:GetServerTimeNow()
			end
		end
		if Desired ~= Active and not Entry.Pending and (Stopping or os.clock() >= Entry.Next) and Skills.GetCooldown(Id) <= 0 and Skills.CanAfford(Id) then
			Entry.Pending, Entry.Next = {On = Desired, Until = os.clock() + 5}, os.clock() + 2
			Entry.Sent, Self.BuffCalling = false, Id
			local Success, Failure = pcall(Skills.Cast, Id)
			Self.BuffCalling = nil
			if not Entry.Sent then Entry.Pending, Entry.Next = nil, os.clock() + 1 end
			if not Success then Entry.Pending = nil; Self.Failures.Buffs = tostring(Failure) end
		end
		if Active then
			table.insert(Status, Definition.Name .. (Entry.Owned and " managed" or " manually active") .. (Id == "DemonMark" and " · " .. string.format("%.1fs", Player:GetAttribute(Definition.MeterTime) or 0) or ""))
		elseif Id == "DemonMark" and Skills.Has(Id) and (Self.Flags.Quest or Self.Flags.Boss) and Self.Settings.FarmBuffs then
			table.insert(Status, Entry.Pending and (Entry.Pending.On and "Demon Mark activating" or "Demon Mark dismissing") or "Demon Mark · meter " .. string.format("%.1f/%.0fs", Player:GetAttribute(Definition.MeterTime) or 0, Definition.MeterMin) .. " needed · cooldown " .. string.format("%.1fs", Skills.GetCooldown(Id)))
		end
	end
	Self.BuffStatus = #Status > 0 and table.concat(Status, " · ") or (Self.Flags.Quest or Self.Flags.Boss) and Self.Settings.FarmBuffs and "Farm buffs waiting for combat or recovery" or "Farm buffs off"
end

if setthreadidentity then setthreadidentity(8) end
local Parts = {}
for Index = 1, 4 do
	Parts[Index] = game:HttpGet("https://raw.githubusercontent.com/theneutral0ne/wally-modified/305b055f1e18f140d82a8debe509c99d31423805/wally-modified-parts/part" .. Index .. ".lua")
	if Suite.Dead or Environment.AscendiaSuite ~= Suite then return end
end
local Source = table.concat(Parts, "\n")
Source = Source:gsub("(\n%s*)(UserInputService%.[%w]+:Connect%b())", "%1table.insert(Library.InternalConnections, %2)")
Source = Source:gsub("Library%.GlobalToggleConnection = UserInputService%.InputBegan:Connect%(function%(Key, Gpe%)", "Library.NativeToggleInput = function(Key, Gpe)", 1)
Source = Source:gsub("end%);%s*table%.insert%(Library%.InternalConnections, Library%.GlobalToggleConnection%);", "end;\nLibrary.GlobalToggleConnection = UserInputService.InputBegan:Connect(Library.NativeToggleInput);\ntable.insert(Library.InternalConnections, Library.GlobalToggleConnection);", 1)
Source = Source:gsub("if Key.KeyCode == Enum.KeyCode.RightControl then", "if Key.KeyCode == Enum.KeyCode.RightControl or Key.KeyCode == Enum.KeyCode.RightShift then", 1)
Source = Source:gsub("if %(not Gpe%) then", "if not Gpe and not UserInputService:GetFocusedTextBox() then", 1)
Source = Source:gsub("math%.max%(48, math%.floor%(%(Available / TabCount%) %+ 0%.5%)%)", "math.max(1, math.floor(Available / TabCount))", 1)
local Chunk, Failure = loadstring(Source, "AscendiaWally")
assert(Chunk, Failure)
Suite.Library = Chunk()
local Library = Suite.Library
local Window = Library:CreateWindow("Ascendia Online", {itemspacing = 2, persistwindow = false, usehiddengui = true, togglestyle = "checkmark"})
Library.RootGui.Name = "AscendiaSuite"
Library.RootGui.ResetOnSpawn = false
Library.RootGui.DisplayOrder = 1000000
Library.RootGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
local Main = Window:Tab("Main")
local Tests = Window:Tab("Tests")
local Misc = Window:Tab("Misc")
Main:Section("Kill aura")
for _, Row in {
	{"Aura", "Kill aura (equipped weapon)", Main}, {"Multi", "Multi target", Main}, {"Chests", "Collect owned chests", Misc}, {"Dash", "Infinite dash", Misc}
} do
	local Key, Label, Tab = table.unpack(Row)
	Suite.Flags[Key] = false
	Suite.Controls[Key] = Tab:Toggle(Label, {location = Suite.Flags, flag = Key, default = false}, function()
		Suite.Target, Suite.ShotPart = nil, nil
	end)
end
for _, Row in {{"SpeedMultiplier", "Attack speed", 1, 2, 0.1, 1}, {"MeleeRange", "Range (melee studs)", 5, 30, 1, 0}} do
	local Key, Label, Minimum, Maximum, Step, Decimals = table.unpack(Row)
	Suite.Controls[Key] = Main:Slider(Label, {location = Suite.Settings, flag = Key, default = Suite.Settings[Key], min = Minimum, max = Maximum, step = Step, decimals = Decimals, precise = true}, function() Suite.SaveAt = os.clock() + 0.5 end)
end
Main:Label("Attack speed multiplies your native buffed speed. 1x keeps normal timing. Melee range and multi target also apply to both farms.", {height = 65, textSize = 11})
Main:Section("Farming")
Suite.Controls.FarmBuffs = Main:Toggle("Use Karma / Spine / Demon Mark", {location = Suite.Settings, flag = "FarmBuffs", default = Suite.Settings.FarmBuffs}, function() Suite.SaveAt = os.clock() + 0.5 end)
Suite.Flags.Boss = false
Suite.Controls.Boss = Main:Toggle("Boss farm", {location = Suite.Flags, flag = "Boss", default = false}, function() if not Suite.RootHalls.QuestMob then Suite:CancelRootHalls() end; table.clear(Suite.BossBackoff); Suite.BossFocus, Suite.FarmTarget, Suite.FarmMob, Suite.Target = nil, nil, nil, nil end)
Suite.Flags.Quest = false
Suite.Controls.Quest = Main:Toggle("Quest autofarm", {location = Suite.Flags, flag = "Quest", default = false}, function() if not Suite.Flags.Quest and Suite.RootHalls.QuestMob then Suite:CancelRootHalls() end; Suite.Target, Suite.ShotPart = nil, nil end)
Suite.Controls.QuestChoice = Main:Dropdown("Quest", {flag = "QuestChoice", list = {"Automatic"}}, function(Value)
	if not Suite.CatalogApplied then return end
	Suite.Settings.Quest = Value
	Suite.FarmTarget, Suite.FarmMob = nil, nil
	Suite.SaveAt = os.clock() + 0.5
end)
Main:Section("Shared farm settings")
Main:Label("Tower quests require an empty tower across all levels. If occupancy cannot be verified, those quests are skipped. Automatic selection continues with other available quests.", {height = 75, textSize = 11})
Suite.Controls.FarmDepth = Main:Slider("Farm depth (studs)", {location = Suite.Settings, flag = "FarmDepth", default = Suite.Settings.FarmDepth, min = 1, max = 50, precise = true, step = 0.5, decimals = 1}, function() Suite.SaveAt = os.clock() + 0.5 end)
Suite.Controls.TravelSpeed = Main:Slider("Travel speed (studs/sec)", {location = Suite.Settings, flag = "TravelSpeed", default = Suite.Settings.TravelSpeed, min = 10, max = 350, precise = true, step = 1, decimals = 0}, function() Suite.SaveAt = os.clock() + 0.5 end)
Main:Label("Vorgath and Bramwell use depth as height above their hitboxes. Loaded players are checked for head and camera sightlines through doorways and nearby levels; unloaded players are uncheckable. Blocked bosses are skipped and retried. Root Halls entry/exit is automatic. Lazy Golem is excluded.", {height = 135, textSize = 11})
Suite.Labels.Combat = Main:Label(Suite.CombatStatus, {height = 45, textSize = 11})
Suite.Labels.Speed = Main:Label("Attack rate: waiting for attacks", {height = 65, textSize = 11})
Suite.Labels.Farm = Main:Label(Suite.FarmStatus, {height = 100, textSize = 11})
Tests:Section("Travel")
Suite.Flags.CFrameTeleport = false
Suite.Controls.CFrameTeleport = Tests:Toggle("CFrame teleport", {location = Suite.Flags, flag = "CFrameTeleport", default = false}, function() if Suite.Travel then Suite.Travel.ProbeAt = nil end end)
Tests:Label("Both farms and chest collection teleport when enabled. Float and noclip stay active. Unloaded destinations are approached at the current depth until their ground loads.", {height = 75, textSize = 11})
Tests:Section("Ranged attack speed")
Suite.Flags.RangedSpeedTest = false
Suite.Controls.RangedSpeedTest = Tests:Toggle("Test faster ranged attacks", {location = Suite.Flags, flag = "RangedSpeedTest", default = false}, function() Suite.NextAttack = 0 end)
Suite.Controls.RangedSpeedMultiplier = Tests:Slider("Ranged attack speed", {location = Suite.Settings, flag = "RangedSpeedMultiplier", default = Suite.Settings.RangedSpeedMultiplier, min = 1, max = 3, precise = true, step = 0.1, decimals = 1}, function() Suite.SaveAt = os.clock() + 0.5 end)
Tests:Label("Enable kill aura or either farm to use this test. Ranged weapons use their full projectile range. This changes requested cadence; allowed attacks and damage still depend on the server.", {height = 85, textSize = 11})
Misc:Label("Collects only your owned quest chests and pauses quest travel while approaching. Opens through the native chest request, including the reveal stage.", {height = 75, textSize = 11})
Main:Label("Karma saves its meter between fights. Spine waits for health/stamina and switches off before stamina runs dry; its health penalty still applies. Demon Mark uses claws in melee range, rests between fights, and returns to your weapon while its meter or cooldown recovers.", {height = 115, textSize = 11})
Suite.Labels.Chests = Misc:Label(Suite.ChestStatus, {height = 55, textSize = 11})
Suite.Labels.Buffs = Main:Label(Suite.BuffStatus, {height = 65, textSize = 11})
Suite.Labels.Tests = Tests:Label("No test requests yet", {height = 100, textSize = 11})
Suite.Labels.Status = Misc:Label(Suite.Status, {height = 75, textSize = 11})
Misc:Button("Copy diagnostics", function()
	local Character = Player.Character
	local Timing = Suite.Timing
	local Text = "Ascendia " .. Suite.Version .. "\n" .. Suite.Status .. "\n" .. Suite.CombatStatus .. "\n" .. Suite.FarmStatus .. "\n" .. Suite:TravelInfo() .. "\nWeapon: " .. tostring(Suite.WeaponName) .. "\nNative swing interval: " .. tostring(Timing and Timing.Interval) .. "s; multiplier " .. Suite.Settings.SpeedMultiplier .. "x; active cadence " .. Suite:SpeedScale() .. "x\n" .. Suite.ChestStatus .. "\n" .. Suite.BuffStatus .. "\nRates (last 4s): " .. HttpService:JSONEncode(Suite:AttackRates()) .. "\nCounts: " .. HttpService:JSONEncode(Suite.Counts) .. "\nLast reply: " .. Suite.LastReply .. "\nAim: " .. HttpService:JSONEncode(Suite.LastAim or {}) .. "\nStamina: " .. tostring(Character and Character:GetAttribute("Stamina")) .. "/" .. tostring(Character and Character:GetAttribute("MaxStamina")) .. "\nFailures: " .. HttpService:JSONEncode(Suite.Failures) .. "\nHP decreases are observed replication, not attribution. Faster ranged attacks remain a test."
	Text ..= "\nTower sight: " .. (Suite.TowerSightStatus or "Not checked") .. "\nTower skip: " .. (Suite.TowerStatus or "None")
	Text ..= "\nTower quest occupancy: " .. (Suite.TowerQuestStatus or "Not checked")
	if setclipboard then setclipboard(Text) else print(Text) end
end)
Misc:Button("Stop all", function() for Key in Suite.Flags do Suite.Controls[Key]:Set(false) end end)
Misc:Button("Unload", function() Suite:Destroy() end)
Misc:Label("Infinite dash bypasses the native dash stamina gate only. It keeps normal dash cooldowns and does not refill stamina for abilities.", {height = 65, textSize = 11})
Misc:Label("Right Shift / Right Control toggles this window. Settings save where file APIs are supported. Automation always starts off.", {height = 65, textSize = 11})
Suite.Overlay = Instance.new("ScreenGui")
Suite.Overlay.Name = "AscendiaOverlay"
Suite.Overlay.IgnoreGuiInset = true
Suite.Overlay.ResetOnSpawn = false
Suite.Overlay.DisplayOrder = 999999
Suite.Overlay.Parent = Library.RootGui.Parent
local Open = Instance.new("TextButton")
Open.Name = "Open"
Open.Text = "Ascendia"
Open.Size = UDim2.fromOffset(88, 30)
Open.Position = UDim2.new(1, -96, 0, 60)
Open.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
Open.TextColor3 = Color3.new(1, 1, 1)
Open.Parent = Suite.Overlay
table.insert(Suite.Connections, Open.Activated:Connect(function()
	if setthreadidentity then setthreadidentity(8) end
	Library.NativeToggleInput({KeyCode = Enum.KeyCode.RightControl}, false)
end))
local NextUi = 0
table.insert(Suite.Connections, RunService.RenderStepped:Connect(function()
	if Suite.Dead then return end
	if setthreadidentity then setthreadidentity(8) end
	Open.Visible = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	if os.clock() < NextUi then return end
	NextUi = os.clock() + 0.25
	if Suite.Catalog and not Suite.CatalogApplied then
		Suite.Controls.QuestChoice:Refresh(Suite.Catalog)
		Suite.Controls.QuestChoice:Set(Suite.Settings.Quest, false)
		Suite.CatalogApplied = true
	end
	Suite.Labels.Combat:Refresh(Suite.CombatStatus)
	local Rates = Suite:AttackRates()
	local Delay = Suite:AttackDelay()
	Suite.Labels.Speed:Refresh(string.format("%.1fx requested · %.2fs interval\n%.1f/s sent · %.1f/s allowed · %.1f/s hit reports\nLocal gates: %d · refused: %d", Suite:SpeedScale(), Delay or 0, Rates.Sent, Rates.Allowed, Rates.Hits, Suite.Counts.LocalGates, Suite.Counts.Rejected))
	Suite.Labels.Farm:Refresh(Suite.FarmStatus .. "\n" .. Suite:TravelInfo())
	Suite.Labels.Chests:Refresh(Suite.ChestStatus)
	Suite.Labels.Buffs:Refresh(Suite.BuffStatus)
	Suite.Labels.Status:Refresh(Suite.Status .. (next(Suite.Failures) and "\n" .. HttpService:JSONEncode(Suite.Failures) or ""))
	local Counts = Suite.Counts
	Suite.Labels.Tests:Refresh("Use sent " .. Counts.UseSent .. " · allowed " .. Counts.Allowed .. " · declined " .. Counts.Rejected .. "\nHit reports " .. Counts.HitSent .. " · replies " .. Counts.HitReplies .. "\nObserved HP decreases " .. Counts.HpDecreases .. "\n" .. Suite.LastReply)
end))

table.insert(Suite.Connections, RunService.PreSimulation:Connect(function(Delta)
	if setthreadidentity then setthreadidentity(2) end
	local Success, Failure = pcall(Suite.StepTravel, Suite, Delta)
	if not Success then Suite.Failures.Movement = tostring(Failure); Suite:StopTravel() end
end))
task.spawn(function()
	if setthreadidentity then setthreadidentity(2) end
	local Success, Failure = pcall(Suite.Initialize, Suite)
	if Suite.Dead then return end
	if not Success then
		Suite.Ready = false
		Suite.Status = "Native initialization failed; re-execute after the game finishes loading"
		Suite.Failures.Initialize = tostring(Failure)
		for _, Hook in Suite.Hooks do if Hook.Object[Hook.Key] == Hook.Wrapper then Hook.Object[Hook.Key] = Hook.Previous end end
		table.clear(Suite.Hooks)
		return
	end
	local NextFarm, NextWorld = 0, 0
	while not Suite.Dead and Environment.AscendiaSuite == Suite do
		if setthreadidentity then setthreadidentity(2) end
		local TickOk, TickFailure = pcall(function()
			if os.clock() >= NextWorld then
				NextWorld = os.clock() + 1
				local Bosses = ReplicatedStorage:FindFirstChild("BossSpawns")
				if Bosses ~= Suite.BossFolder then
					if Suite.BossAdded then Suite.BossAdded:Disconnect() end
					if Suite.BossRemoved then Suite.BossRemoved:Disconnect() end
					Suite.BossFolder = Bosses
					table.clear(Suite.BossTimers)
					table.clear(Suite.BossCleared)
					if Bosses then
						for _, Timer in Bosses:GetChildren() do Suite.BossTimers[Timer] = true end
						Suite.BossAdded = Bosses.ChildAdded:Connect(function(Timer) Suite.BossTimers[Timer] = true end)
						Suite.BossRemoved = Bosses.ChildRemoved:Connect(function(Timer) Suite.BossTimers[Timer], Suite.BossCleared[Timer] = nil, nil end)
						table.insert(Suite.Connections, Suite.BossAdded)
						table.insert(Suite.Connections, Suite.BossRemoved)
					end
				end
				local Chests = workspace:FindFirstChild("QuestChests")
				local Areas = ReplicatedStorage:FindFirstChild("QuestAreas")
				if Areas ~= Suite.BossAreaFolder then
					if Suite.BossAreaAdded then Suite.BossAreaAdded:Disconnect() end
					if Suite.BossAreaRemoved then Suite.BossAreaRemoved:Disconnect() end
					Suite.BossAreaFolder = Areas
					for Area in Suite.BossAreas do Suite.Visited[Area] = nil end
					table.clear(Suite.BossAreas)
					if Areas then
						for _, Area in Areas:GetDescendants() do if Area:IsA("Vector3Value") then Suite.BossAreas[Area] = true end end
						Suite.BossAreaAdded = Areas.DescendantAdded:Connect(function(Area) if Area:IsA("Vector3Value") then Suite.BossAreas[Area] = true end end)
						Suite.BossAreaRemoved = Areas.DescendantRemoving:Connect(function(Area) Suite.BossAreas[Area], Suite.Visited[Area] = nil, nil end)
						table.insert(Suite.Connections, Suite.BossAreaAdded)
						table.insert(Suite.Connections, Suite.BossAreaRemoved)
					end
				end
				if Chests ~= Suite.ChestFolder then
					if Suite.ChestAdded then Suite.ChestAdded:Disconnect() end
					if Suite.ChestRemoved then Suite.ChestRemoved:Disconnect() end
					Suite.ChestFolder = Chests
					table.clear(Suite.Chests)
					if Chests then
						for _, Model in Chests:GetChildren() do if Model:IsA("Model") then Suite.Chests[Model] = {} end end
						Suite.ChestAdded = Chests.ChildAdded:Connect(function(Model) if Model:IsA("Model") then Suite.Chests[Model] = {} end end)
						Suite.ChestRemoved = Chests.ChildRemoved:Connect(function(Model) Suite.Chests[Model] = nil end)
						table.insert(Suite.Connections, Suite.ChestAdded)
						table.insert(Suite.Connections, Suite.ChestRemoved)
					end
				end
				local Alive = workspace:FindFirstChild("Alive")
				if Alive ~= Suite.Alive then
					if Suite.Added then Suite.Added:Disconnect() end
					if Suite.Removed then Suite.Removed:Disconnect() end
					Suite.Alive = Alive
					table.clear(Suite.Mobs)
					if Alive then
						for _, Object in Alive:GetDescendants() do Suite:Track(Object) end
						Suite.Added = Alive.DescendantAdded:Connect(function(Object) Suite:Track(Object) end)
						Suite.Removed = Alive.DescendantRemoving:Connect(function(Object) Suite.Mobs[Object] = nil end)
						table.insert(Suite.Connections, Suite.Added)
						table.insert(Suite.Connections, Suite.Removed)
					end
				end
			end
			Suite:Weapon()
			Suite:UpdateOwnership()
			if os.clock() >= NextFarm then
				NextFarm = os.clock() + 0.25
				if not Suite:ChestStep() then Suite:QuestStep() end
				Suite:BuffStep()
			end
			Suite:Attack()
			if Suite.SaveAt and os.clock() >= Suite.SaveAt then Suite:Save() end
		end)
		if not TickOk then Suite.Failures.Worker = tostring(TickFailure); Suite:StopTravel() end
		task.wait(0.05)
	end
end)
