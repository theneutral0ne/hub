local Environment = getgenv and getgenv() or _G
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Player = Players.LocalPlayer
while not Player do
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	Player = Players.LocalPlayer
end
local Previous = Environment.BeyondNenSuite
local MiningSession = Environment.BeyondNenMiningSession or {}
Environment.BeyondNenMiningSession = MiningSession
local ChestSession = Environment.BeyondNenChestSession or {}
Environment.BeyondNenChestSession = ChestSession
local MeditationSession = Environment.BeyondNenMeditationSession or {}
Environment.BeyondNenMeditationSession = MeditationSession
local Preferences = Previous and {Range = Previous.RangeUnit == "Studs" and Previous.Range or 40, Depth = Previous.Depth, SelectedQuest = Previous.SelectedQuest, SelectedOres = Previous.SelectedOres or Previous.SelectedOre, AutoRoll = Previous.AutoRoll}
if Previous then
	Previous:Destroy()
end
local SettingsFile = "beyond-nen-settings-" .. game.PlaceId .. "-" .. Player.UserId .. ".json"
if not Preferences and type(readfile) == "function" then
	local Read, Source = pcall(readfile, SettingsFile)
	if Read then
		local Decoded, Data = pcall(HttpService.JSONDecode, HttpService, Source)
		if Decoded and type(Data) == "table" then
			Preferences = {}
			if type(Data.AutoRoll) == "boolean" then
				Preferences.AutoRoll = Data.AutoRoll
			end
			if type(Data.Range) == "number" and Data.Range == Data.Range and math.abs(Data.Range) < math.huge then
				Preferences.Range = math.clamp(math.round(Data.Range), 1, 100)
			end
			if type(Data.Depth) == "number" and Data.Depth == Data.Depth and math.abs(Data.Depth) < math.huge then
				Preferences.Depth = math.clamp(math.round(Data.Depth * 2) / 2, 1, 50)
			end
			if type(Data.SelectedQuest) == "string" and Data.SelectedQuest:match("^[%w_]+$") then
				Preferences.SelectedQuest = Data.SelectedQuest
			end
			if type(Data.SelectedOres) == "table" then
				Preferences.SelectedOres = Data.SelectedOres
			elseif type(Data.SelectedOre) == "string" then
				Preferences.SelectedOres = Data.SelectedOre
			end
		end
	end
end
if Environment.BeyondNenBareAura then
	Environment.BeyondNenBareAura.Enabled = false
end
local Suite = {
	Version = "2026-11-30.48",
	Flags = {Aura = false, Pvp = false, Farm = false, Boss = false, Ore = false, Chest = false, Meditate = false, Merchant = false},
	Range = Preferences and Preferences.Range or 40,
	RangeUnit = "Studs",
	Depth = Preferences and Preferences.Depth or 6.5,
	AutoRoll = not Preferences or Preferences.AutoRoll ~= false,
	HasCrazySlots = false,
	SelectedQuest = Preferences and Preferences.SelectedQuest or "Automatic",
	SelectedOres = {},
	OreOptions = {"All ores", "Aluminium", "Charged Crystal", "Frost Stone", "Gold", "Iron", "Lime Stone", "Nen Crystal", "Ocean Crystal", "Refined Stone", "Ruby"},
	OreRanks = {["Aluminium"] = 2, ["Charged Crystal"] = 5, ["Frost Stone"] = 5, ["Gold"] = 3, ["Iron"] = 3, ["Lime Stone"] = 1, ["Nen Crystal"] = 4, ["Ocean Crystal"] = 5, ["Refined Stone"] = 2, ["Ruby"] = 3},
	QuestOptions = {{Id = "Automatic", Label = "Automatic", Level = 0}},
	QuestChoices = {},
	QuestOptionsDirty = true,
	Native = {},
	Connections = {},
	Quests = {},
	Boards = {
		["Whale Island Beach Quest Board"] = {Position = Vector3.new(-5716.7832, 362.685913, 1344.11572), Level = 40, Quests = {["KillSandyStorm"] = true, ["KillBeachWarrior"] = true, ["KillBeachKing"] = true, ["KillBeachBrawler"] = true}, NpcPosition = Vector3.new(-5715.65625, 359.485107, 1336.04248)},
		["Mines Quest Board"] = {Position = Vector3.new(-2215.36572, -656.75116, -7205.76123), Level = 25, Quests = {["KillZombie"] = true, ["KillStoneSoldier"] = true, ["KillMoleRat"] = true, ["KillGreenGoblin"] = true, ["KillBigZombie"] = true, ["KillStoneEye"] = true}, NpcPosition = Vector3.new(-2223.22534, -660.021484, -7206.05469)},
		["Deep Forest Quest Board"] = {Position = Vector3.new(-3301.77808, 159.428024, -2021.42297), Level = 60, Quests = {["KillLostHunter"] = true, ["KillFoxBearHunter"] = true}, NpcPosition = Vector3.new(-3295.45386, 156.632751, -2018.16028)},
		["Volcanic Area Quest Board"] = {Position = Vector3.new(-2225.19653, 383.544189, -2667.99487), Level = 75, Quests = {["KillDrakolith"] = true, ["KillCrimsonSwordsman"] = true, ["KillFireSpirits"] = true, ["KillFlameWorshipper"] = true, ["KillVolcanoWarrior"] = true}, NpcPosition = Vector3.new(-2227.7312, 379.918671, -2676.77393)},
		["Blick Castle Quest board"] = {Position = Vector3.new(-3702.84766, 551.350281, 419.952728), Level = 25, Quests = {["KillBlackBlick"] = true, ["KillPortMarksman"] = true, ["KillPortInvader"] = true}, NpcPosition = Vector3.new(-3696.91919, 548.260925, 420.271576)},
		["Whale Island Town Quest Board"] = {Position = Vector3.new(-835.994751, 270.993347, -316.78421), Level = 1, Quests = {["KillForestBrawler"] = true, ["KillCaveBrawler"] = true}, NpcPosition = Vector3.new(-845.434021, 267.817017, -317.579498)},
		["Farm Quest Board"] = {Position = Vector3.new(-2161.12891, 198.001801, -891.045959), Level = 15, Quests = {["KillFarmKeeper"] = true, ["KillChiefFarmer"] = true, ["KillAngryFarmer"] = true, ["KillFoxBear"] = true}, NpcPosition = Vector3.new(-2154.46973, 195.470062, -885.903625)},
		["Swamp Quest board"] = {Position = Vector3.new(-4444.13086, -36.5091095, -2976.69482), Level = 65, Quests = {["KillMasterOfTheSwamp"] = true, ["KillPurpleViper"] = true, ["KillSwampViper"] = true}, NpcPosition = Vector3.new(-4438.43506, -39.8316002, -2966.10962)},
		["Crimson Camp Quest Board"] = {Position = Vector3.new(-1946.78101, 283.337006, 197.196045), Level = 10, Quests = {["KillPhantomRaider"] = true, ["KillCrimsonFlame"] = true}, NpcPosition = Vector3.new(-1946.00916, 280.169495, 189.772217)}
	},
	Blocked = {},
	Visits = {},
	Spawns = {},
	Offers = {},
	Enemies = {},
	BossVisits = {},
	BossTimers = {},
	BossSites = {},
	BossDamage = {},
	BossSignals = {["Frost Fang"] = "FrostFang", ["Tempest Master"] = "TempestMaster", ["The Last Kurta"] = "LastKurta"},
	NextBossStream = 0,
	Ores = {},
	OreConnections = {},
	OreSites = {
		{Name = "Iron", Position = Vector3.new(-1891.45166, -655.232239, -6687.85547)},
		{Name = "Refined Stone", Position = Vector3.new(-2335.55005, -664.435852, -6742.98828)},
		{Name = "Iron", Position = Vector3.new(-2880.0686, -697.493347, -7305.46533)},
		{Name = "Gold", Position = Vector3.new(-2875.40723, -754.752319, -7268.646)},
		{Name = "Iron", Position = Vector3.new(-2917.14136, -774.16156, -7271.57666)},
		{Name = "Refined Stone", Position = Vector3.new(-2572.87598, -740.015869, -6562.71582)},
		{Name = "Iron", Position = Vector3.new(-1820.87805, -554.738647, -6589.32715)},
		{Name = "Refined Stone", Position = Vector3.new(-2852.07715, -725.535645, -6629.19092)},
		{Name = "Ruby", Position = Vector3.new(-2843.36206, -672.689514, -6915.24023)},
		{Name = "Refined Stone", Position = Vector3.new(-2834.15845, -735.189514, -6880.8252)},
		{Name = "Ocean Crystal", Position = Vector3.new(-1859.62744, -618.359497, -6658.19043)},
		{Name = "Lime Stone", Position = Vector3.new(-2678.27466, -744.798523, -6682.56445)},
		{Name = "Refined Stone", Position = Vector3.new(-2623.78882, -761.862244, -6657.96338)},
		{Name = "Iron", Position = Vector3.new(-2837.08911, -677.904419, -7386.92822)},
		{Name = "Refined Stone", Position = Vector3.new(-2504.21924, -761.862244, -6694.41553)},
		{Name = "Refined Stone", Position = Vector3.new(-1863.77173, -618.120972, -6685.77881)},
		{Name = "Lime Stone", Position = Vector3.new(-2213.27637, -616.782654, -6705.50195)},
		{Name = "Refined Stone", Position = Vector3.new(-2471.63989, -722.477966, -6657.10889)},
		{Name = "Refined Stone", Position = Vector3.new(-2433.58667, -721.236267, -6693.86377)},
		{Name = "Refined Stone", Position = Vector3.new(-2771.68823, -772.348633, -6710.55615)},
		{Name = "Ruby", Position = Vector3.new(-2761.53589, -749.736755, -7148.36328)},
		{Name = "Refined Stone", Position = Vector3.new(-2187.79224, -670.552429, -6591.92529)},
		{Name = "Aluminium", Position = Vector3.new(-2767.09692, -674.763428, -7098.37354)},
		{Name = "Refined Stone", Position = Vector3.new(-2788.51147, -672.689514, -6904.5752)},
		{Name = "Iron", Position = Vector3.new(-2799.17334, -733.66156, -7300.43701)},
		{Name = "Gold", Position = Vector3.new(-2091.17554, -711.484924, -6553.1582)},
		{Name = "Aluminium", Position = Vector3.new(-2261.48413, -613.751526, -6575.92627)},
		{Name = "Refined Stone", Position = Vector3.new(-1972.4021, -695.457642, -6463.95947)},
		{Name = "Refined Stone", Position = Vector3.new(-2927.09399, -785.683594, -6894.31641)},
		{Name = "Ruby", Position = Vector3.new(-1839.01465, -718.614685, -6478.78369)},
		{Name = "Charged Crystal", Position = Vector3.new(-2917.56616, -716.122192, -6602.80078)},
		{Name = "Refined Stone", Position = Vector3.new(-2617.22144, -670.980713, -6476.92383)},
		{Name = "Refined Stone", Position = Vector3.new(-2911.38403, -761.603271, -6660.98145)},
		{Name = "Lime Stone", Position = Vector3.new(-2425.78125, -668.379089, -6495.72559)},
		{Name = "Iron", Position = Vector3.new(-2890.89526, -779.16156, -7092.82715)},
		{Name = "Iron", Position = Vector3.new(-2219.81885, -664.039001, -7307.91553)},
		{Name = "Iron", Position = Vector3.new(-2301.49976, -625.076172, -7321.71045)},
		{Name = "Aluminium", Position = Vector3.new(-2059.55762, -628.607605, -7158.19238)},
		{Name = "Lime Stone", Position = Vector3.new(-2096.229, -625.521606, -7117.27197)},
		{Name = "Refined Stone", Position = Vector3.new(-1896.02588, -628.607605, -7127.0625)},
		{Name = "Refined Stone", Position = Vector3.new(-2338.0481, -609.082397, -7166.48096)},
		{Name = "Aluminium", Position = Vector3.new(-2102.97876, -614.625732, -7044.25391)},
		{Name = "Iron", Position = Vector3.new(-2385.07422, -640.146545, -7343.41113)},
		{Name = "Refined Stone", Position = Vector3.new(-2434.98877, -598.83136, -7374.54492)},
		{Name = "Iron", Position = Vector3.new(-2495.93042, -694.49115, -7182.00391)},
		{Name = "Iron", Position = Vector3.new(-2431.17212, -732.13147, -6924.30811)},
		{Name = "Lime Stone", Position = Vector3.new(-2159.2251, -642.124878, -6926.15479)},
		{Name = "Refined Stone", Position = Vector3.new(-2530.54199, -683.552246, -7043.53125)},
		{Name = "Refined Stone", Position = Vector3.new(-2499.70752, -683.552246, -6967.05859)},
		{Name = "Refined Stone", Position = Vector3.new(-2134.10693, -636.70874, -6875.53076)},
		{Name = "Lime Stone", Position = Vector3.new(-1876.41748, -601.927307, -6852.60449)},
		{Name = "Aluminium", Position = Vector3.new(-2591.63354, -719.903564, -6913.13232)},
		{Name = "Iron", Position = Vector3.new(-2577.79492, -689.438904, -6944.27393)},
		{Name = "Aluminium", Position = Vector3.new(-2597.38403, -764.112244, -6851.51074)},
		{Name = "Refined Stone", Position = Vector3.new(-2589.95117, -742.236206, -6888.10596)},
		{Name = "Iron", Position = Vector3.new(-2189.79443, -640.246094, -6794.69336)},
		{Name = "Aluminium", Position = Vector3.new(-1905.10742, -643.626282, -6806.26221)},
		{Name = "Iron", Position = Vector3.new(-2018.27966, -583.575562, -6406.29395)},
		{Name = "Refined Stone", Position = Vector3.new(-2569.24023, -738.87616, -6461.01758)},
		{Name = "Lime Stone", Position = Vector3.new(-2486.11841, -739.551208, -6454.95508)},
		{Name = "Gold", Position = Vector3.new(-2402.91357, -661.94043, -6461.05566)},
		{Name = "Iron", Position = Vector3.new(-3056.30322, -604.976379, -7418.60205)},
		{Name = "Gold", Position = Vector3.new(-3036.7915, -773.476807, -7070.47607)},
		{Name = "Iron", Position = Vector3.new(-3021.60864, -772.886047, -6989.74414)},
		{Name = "Refined Stone", Position = Vector3.new(-2383.58765, -727.516541, -6395.04297)},
		{Name = "Ruby", Position = Vector3.new(-2384.2876, -727.516541, -6366.60498)},
		{Name = "Aluminium", Position = Vector3.new(-2172.6897, -731.722839, -6375.67236)},
		{Name = "Lime Stone", Position = Vector3.new(-2912.02222, -675.99939, -6174.56738)},
		{Name = "Aluminium", Position = Vector3.new(-2842.84058, -654.439758, -6348.85986)},
		{Name = "Refined Stone", Position = Vector3.new(-2551.10889, -653.075256, -6368.09033)},
		{Name = "Refined Stone", Position = Vector3.new(-2553.59009, -653.075256, -6335.62402)},
		{Name = "Iron", Position = Vector3.new(-2233.35205, -698.925232, -6378.64697)},
		{Name = "Iron", Position = Vector3.new(-3077.52295, -662.65094, -7338.87842)},
		{Name = "Refined Stone", Position = Vector3.new(-3075.18726, -707.399719, -7107.48779)},
		{Name = "Aluminium", Position = Vector3.new(-3078.93018, -711.985474, -6851.66211)},
		{Name = "Aluminium", Position = Vector3.new(-3107.16455, -711.985474, -6841.60596)},
		{Name = "Iron", Position = Vector3.new(-3131.17798, -661.09729, -6812.46533)},
		{Name = "Refined Stone", Position = Vector3.new(-3090.87354, -709.002319, -6683.83301)},
		{Name = "Iron", Position = Vector3.new(-3120.86157, -697.520813, -6708.68994)},
		{Name = "Iron", Position = Vector3.new(-3062.02856, -725.138611, -6291.2168)},
		{Name = "Lime Stone", Position = Vector3.new(-2303.07251, -599.305298, -6170.10352)},
		{Name = "Iron", Position = Vector3.new(-2455.53247, -615.908264, -6109.42041)},
		{Name = "Refined Stone", Position = Vector3.new(-2852.01318, -654.439758, -6322.85352)},
		{Name = "Lime Stone", Position = Vector3.new(-2728.80273, -687.096985, -6314.07178)},
		{Name = "Aluminium", Position = Vector3.new(-2594.17236, -663.561646, -6275.82764)},
		{Name = "Refined Stone", Position = Vector3.new(-2307.07446, -691.524902, -6284.76367)},
		{Name = "Iron", Position = Vector3.new(-3201.22559, -622.453735, -7206.2334)},
		{Name = "Iron", Position = Vector3.new(-2952.49023, -729.138611, -6177.52441)},
		{Name = "Aluminium", Position = Vector3.new(-2993.28979, -713.46405, -6141.4292)},
		{Name = "Lime Stone", Position = Vector3.new(-2494.8772, -715.528931, -6246.03711)},
		{Name = "Refined Stone", Position = Vector3.new(-2644.07788, -673.422546, -6245.22363)}
	},
	OreBlocked = {},
	OreVisits = {},
	MiningSession = MiningSession,
	ChestSession = ChestSession,
	MeditationSession = MeditationSession,
	Chests = {},
	ChestSeen = {},
	ChestUnconfirmed = {},
	NextMine = 0,
	Parts = {},
	Epoch = 0,
	NextQuest = 0,
	NextStream = 0,
	Status = "Waiting for native systems",
	SettingsStatus = Preferences and "Settings loaded" or "Using default settings",
	CombatStatus = "Aura off",
	Dead = false
}
local Selection = Preferences and Preferences.SelectedOres
if type(Selection) == "string" then
	Selection = {Selection}
end
if type(Selection) == "table" then
	for Key, Value in Selection do
		local Name = type(Key) == "number" and Value or Key
		if (type(Key) == "number" or Value == true) and table.find(Suite.OreOptions, Name) then
			Suite.SelectedOres[Name] = true
		end
	end
end
if type(Selection) ~= "table" or next(Selection) ~= nil and next(Suite.SelectedOres) == nil or Suite.SelectedOres["All ores"] then
	Suite.SelectedOres = {["All ores"] = true}
end
Environment.BeyondNenSuite = Suite

function Suite.SaveSettings(Self)
	Self.SaveAt = nil
	if type(writefile) ~= "function" then
		Self.SettingsStatus = "writefile unavailable; settings cannot persist"
		return
	end
	local Saved, Failure = pcall(function()
		writefile(SettingsFile, HttpService:JSONEncode({Range = Self.Range, Depth = Self.Depth, SelectedQuest = Self.SelectedQuest, SelectedOres = Self.SelectedOres, AutoRoll = Self.AutoRoll}))
	end)
	Self.SettingsStatus = Saved and "Settings saved" or "Settings save failed: " .. tostring(Failure)
end

function Suite.StopMovement(Self)
	Self.Goal = nil
	Self.EffectiveDepth = nil
	Self.FarmMode = nil
	Self.PositionPlan = nil
	if Self.PartConnection then
		Self.PartConnection:Disconnect()
		Self.PartConnection = nil
	end
	if Self.Velocity then
		Self.Velocity:Destroy()
		Self.Velocity = nil
	end
	if Self.Gyro then
		Self.Gyro:Destroy()
		Self.Gyro = nil
	end
	for Part, CanCollide in Self.Parts do
		if Part.Parent then
			Part.CanCollide = CanCollide
		end
	end
	table.clear(Self.Parts)
	if Self.Humanoid and Self.Humanoid.Parent then
		Self.Humanoid.PlatformStand = Self.PlatformStand
		Self.Humanoid.AutoRotate = Self.AutoRotate
	end
	Self.Humanoid = nil
	Self.MovingCharacter = nil
end

function Suite.Destroy(Self)
	if Self.Dead then
		return
	end
	Self.Dead = true
	Self:SaveSettings()
	for Key in Self.Flags do
		Self.Flags[Key] = false
	end
	Self.Epoch += 1
	Self:StopChest()
	Self:StopMeditation()
	Self:StopMerchant()
	Self:StopMining()
	Self:StopMovement()
	if Self.ToolConnection then
		Self.ToolConnection:Disconnect()
	end
	for _, Connection in Self.Connections do
		Connection:Disconnect()
	end
	table.clear(Self.Enemies)
	table.clear(Self.BossTimers)
	table.clear(Self.BossDamage)
	Self.BossTarget, Self.BossFocus = nil, nil
	table.clear(Self.Ores)
	for _, Connection in Self.OreConnections do
		Connection:Disconnect()
	end
	table.clear(Self.OreConnections)
	if Self.QuestConnection then
		Self.QuestConnection:Disconnect()
	end
	if Self.InventoryConnection then
		Self.InventoryConnection:Disconnect()
	end
	if Self.MerchantGui then
		Self.MerchantGui:Destroy()
	end
	if Self.Library then
		if Self.Controls and Self.Controls.Quest then
			Self.Controls.Quest:Refresh({"Automatic"})
		end
		Self.Library:Destroy()
	elseif Self.Gui then
		Self.Gui:Destroy()
	end
	if Environment.BeyondNenSuite == Self then
		Environment.BeyondNenSuite = nil
	end
end

function Suite.Character(Self)
	local Character = Player.Character
	local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
	local Root = Character and Character:FindFirstChild("HumanoidRootPart")
	local Health = Character and Character:GetAttribute("Health")
	if not Humanoid or Humanoid.Health <= 0 or not Root or Character:GetAttribute("S_Dead") ~= nil or type(Health) == "number" and Health <= 0 then
		return nil
	end
	return Character, Root, Humanoid
end

function Suite.Enemy(Self, Model, Wanted, BossOnly)
	if not Model or not Model.Parent or not Model:IsDescendantOf(workspace) or Model == Player.Character or Players:GetPlayerFromCharacter(Model) then
		return nil
	end
	local Name = Model:GetAttribute("NpcName") or Model.Name
	if Wanted and Name ~= Wanted and Model.Name ~= Wanted then
		return nil
	end
	if Model:GetAttribute("non_hit_npc") or Model:GetAttribute("Dialog") or Model:GetAttribute("SafeZone") or Model:GetAttribute("S_Dead") ~= nil or Model:GetAttribute("Respawning") == true then
		return nil
	end
	local Definition = Self.Native.Npcs[Name] or Self.Native.Npcs[Model.Name]
	if BossOnly then
		local Owner = Model:GetAttribute("ExamBossOwner")
		if not Definition or Definition.Boss ~= true or Owner ~= nil and Owner ~= Player.UserId then
			return nil
		end
	end
	if Model:GetAttribute("NPC") ~= true and Model:GetAttribute("Monster") ~= true then
		return nil
	end
	if not Definition and Model:GetAttribute("Monster") ~= true then
		return nil
	end
	local Humanoid = Model:FindFirstChildOfClass("Humanoid")
	local Root = Model:FindFirstChild("HumanoidRootPart")
	local Health = Model:GetAttribute("Health")
	if not Root or not Root:IsA("BasePart") then
		return nil
	end
	if type(Health) == "number" then
		if Health <= 0 then
			return nil
		end
	elseif not Humanoid or Humanoid.Health <= 0 then
		return nil
	end
	return Root
end

function Suite.PlayerEnemy(Self, Model)
	local Other = Model and Players:GetPlayerFromCharacter(Model)
	if not Other or Other == Player or Other.Parent ~= Players or Other.Character ~= Model or not Model:IsDescendantOf(workspace) or not Player.Character then
		return nil
	end
	local Party = Player:GetAttribute("party_id")
	local Team = Player:GetAttribute("GladiatorTeam")
	if Party ~= nil and Party == Other:GetAttribute("party_id") or (Team == 1 or Team == 2) and Team == Other:GetAttribute("GladiatorTeam") then
		return nil
	end
	if Model:GetAttribute("non_hit_npc") or Model:GetAttribute("SpawnProtected") or Model:GetAttribute("S_Dead") ~= nil or Model:GetAttribute("Respawning") == true then
		return nil
	end
	local Humanoid = Model:FindFirstChildOfClass("Humanoid")
	local Root = Model:FindFirstChild("HumanoidRootPart")
	local Health = Model:GetAttribute("Health")
	if not Root or not Root:IsA("BasePart") or not Humanoid or Humanoid.Health <= 0 or type(Health) == "number" and Health <= 0 or Self.Native.PvpProtection.Blocks(Player.Character, Model) then
		return nil
	end
	return Root
end

function Suite.Definition(Self, Id)
	if Self.Quests[Id] ~= nil then
		return Self.Quests[Id] or nil
	end
	local Module = Self.Native.QuestModules:FindFirstChild(Id)
	local Success, Definition = pcall(require, Module)
	Self.Quests[Id] = Success and type(Definition) == "table" and Definition or false
	return Self.Quests[Id] or nil
end

function Suite.Move(Self, Root, Position, Facing)
	Self.Goal = Self:Underground(Position, Facing.Y)
	Self.Facing = Facing
	return Root.Position.Y <= Self.Goal.Y + 0.25 and (Root.Position - Self.Goal).Magnitude <= 3
end

function Suite.HoldPosition(Self)
	Self.FarmTarget = nil
	Self.EffectiveDepth = nil
	Self.FarmMode = nil
	Self.PositionPlan = nil
	local Character, Root = Self:Character()
	if (Self.Flags.Farm or Self.Flags.Boss or Self.Flags.Ore) and Character and Self.MovingCharacter == Character then
		Self.Goal = Root.Position
		Self.Facing = Root.Position + Root.CFrame.LookVector
	else
		Self:StopMovement()
	end
end

function Suite.EquippedWeapon(Self, Character)
	local Tool = Character:FindFirstChildOfClass("Tool")
	local Weapon = Tool and Self.Native.Adapters.equippedWeapon(Character)
	if Weapon and Self.Native.Moves.m1(Weapon, 1) then
		return Weapon, Tool
	end
end

function Suite.RememberQuestWeapon(Self)
	local Character = Self:Character()
	if not Self.Ready or not (Self.Flags.Farm or Self.Flags.Boss) or Self.QuestWeapon or not Character then
		return
	end
	local Weapon, Tool = Self:EquippedWeapon(Character)
	if Weapon and not Self.Native.Pickaxes.Tools[Tool.Name] then
		Self.QuestWeapon = {Name = Tool.Name, WeaponName = Tool:GetAttribute("WeaponName"), UUID = Tool:GetAttribute("UUID")}
	end
end

function Suite.Underground(Self, Position, ReferenceY)
	local Origin = Vector3.new(Position.X, ReferenceY + 4, Position.Z)
	local Hit = workspace:Raycast(Origin, Vector3.new(0, -4096, 0), Self.GroundParams)
	if not Hit then
		Hit = workspace:Raycast(Position, Vector3.new(0, 4096, 0), Self.GroundParams)
	end
	local Ceiling = Hit and Hit.Position.Y - 4
	return Vector3.new(Position.X, math.min(Position.Y, Ceiling or Position.Y), Position.Z), Ceiling
end

function Suite.CombatPosition(Self, Target, Root)
	local TargetRoot = Target:FindFirstChild("HumanoidRootPart")
	local Anchor = TargetRoot.Position
	local Name, ModelName = Target:GetAttribute("NpcName"), Target.Name
	if not Self.Flags.Ore and (Self.Flags.Farm or Self.Flags.Boss) and (Name == "Mole Rat" or ModelName == "Mole Rat" or Name == "Frost Fang" or ModelName == "Frost Fang") then
		Self.FarmMode = "Above"
		return Anchor + Vector3.new(0, 10.5, 0), -10.5
	end
	if Self.Flags.Boss and not Self.Flags.Ore and Self.BossTarget == Target then
		local Height = (Name == "Beach King" or ModelName == "Beach King" or Name == "Sandy Storm" or ModelName == "Sandy Storm") and 5 or math.min(Self.Depth, math.max(0.5, Self.Range - 0.25))
		local Chart = Self.BossDamage[ModelName]
		if not Chart then
			local PlayerGui = Player:FindFirstChild("PlayerGui")
			local Display = PlayerGui and PlayerGui:FindFirstChild(ModelName .. "_HealthDisplay")
			local Boss = Display and Display:FindFirstChild("Boss")
			local Frame = Display and Display:FindFirstChild("Frame")
			local Rows = Boss and Boss:FindFirstChild("Players") or Frame and Frame:FindFirstChild("Show")
			local Bar = Boss and Boss:FindFirstChild("Bar")
			local Label = Bar and Bar:FindFirstChild("HealthText") or Frame and Frame:FindFirstChild("HealthLabel")
			local Health, MaxHealth
			if Label and Label:IsA("TextLabel") then
				Health, MaxHealth = Label.Text:match("^HP:%s*(%d+)/(%d+)$")
			end
			local Snapshot = {}
			for _, Row in Rows and Rows:GetChildren() or {} do
				if Boss and Row.Name:sub(1, 2) == "P_" then
					local Percent = Row:FindFirstChild("Percent")
					Snapshot[Row.Name:sub(3)] = Percent and Percent:IsA("TextLabel") and tonumber(Percent.Text:match("^([%d.]+)%%$") or "") or nil
				elseif not Boss and Row:IsA("TextLabel") and Row.Name ~= "Title" then
					Snapshot[Row.Name] = tonumber(Row.Text:match(":%s*([%d.]+)%%$") or "")
				end
			end
			Self:BossChart(ModelName, true, tonumber(Health) or Target:GetAttribute("Health"), tonumber(MaxHealth) or Target:GetAttribute("BaseMaxHealth"), Snapshot)
			Chart = Self.BossDamage[ModelName] or {Model = Target, Players = {}}
			Self.BossDamage[ModelName] = Chart
		end
		if Chart.Model == Target then
			for Name, Contribution in Chart.Players do
				local Other = Players:FindFirstChild(Name)
				local Character = Other and Other.Character
				local OtherRoot = Character and Character:FindFirstChild("HumanoidRootPart")
				local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
				local Health = Character and Character:GetAttribute("Health")
				if Other and Other ~= Player and Contribution.ActiveUntil and os.clock() < Contribution.ActiveUntil and Character == Contribution.Character and Character:IsDescendantOf(workspace) and Humanoid and Humanoid.Health > 0 and (type(Health) ~= "number" or Health > 0) and Character:GetAttribute("S_Dead") == nil and Character:GetAttribute("Respawning") ~= true and OtherRoot and OtherRoot:IsA("BasePart") and (OtherRoot.Position - Anchor).Magnitude <= 400 then
					local Position = Self:Underground(Anchor - Vector3.new(0, Height, 0), Anchor.Y)
					if (Position - Anchor).Magnitude <= Self.Range and not workspace:Raycast(Position, Anchor - Position, Self.SightParams) then
						Self.FarmMode = "Below"
						return Position, Anchor.Y - Position.Y
					end
					break
				end
			end
		end
		Self.FarmMode = "Above"
		return Anchor + Vector3.new(0, Height, 0), -Height
	end
	local Plan = Self.PositionPlan
	local Now = os.clock()
	if Plan and Plan.Target == Target and Plan.Range == Self.Range and Plan.Depth == Self.Depth and Now < Plan.Next then
		local Position = Anchor + Plan.Offset
		if Plan.Mode == "Below" or Plan.Mode == "Blocked" then
			Position = Self:Underground(Position, Anchor.Y)
		end
		Self.FarmMode = Plan.Mode
		return Position, Anchor.Y - Position.Y
	end
	local Radius = math.max(0.5, Self.Range - 0.25)
	local Gap = math.min(math.max(3, Self.Depth), Radius)
	local Ring = math.min(6, Radius * 0.6)
	local Preferred = Self:Underground(Anchor - Vector3.new(0, Self.Depth, 0), Anchor.Y)
	local Candidates = {
		{Preferred, "Below", 0},
		{Self:Underground(Anchor - Vector3.new(0, math.min(Self.Depth, Radius * 0.5), 0), Anchor.Y), "Below", 20},
		{Anchor + Vector3.new(0, Gap, 0), "Above", 40},
		{Anchor + Vector3.new(0, math.min(3, Radius), 0), "Above", 45}
	}
	for _, Direction in {Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1)} do
		table.insert(Candidates, {Self:Underground(Preferred + Direction * Ring, Anchor.Y), "Below", 10})
		table.insert(Candidates, {Anchor + Direction * Gap, "Side", 60})
	end
	local Best, BestScore
	for _, Candidate in Candidates do
		local Position, Mode, Penalty = table.unpack(Candidate)
		local Offset = Position - Anchor
		if Offset.Magnitude <= Self.Range and not workspace:Raycast(Position, Anchor - Position, Self.SightParams) then
			local Score = Penalty + (Root.Position - Position).Magnitude * 0.15
			if Plan and Plan.Target == Target and Plan.Mode == Mode and (Plan.Offset - Offset).Magnitude < 1 then
				Score -= 2
			end
			if not BestScore or Score < BestScore then
				Best, BestScore = Candidate, Score
			end
		end
	end
	if Plan and Plan.Target == Target and Plan.Range == Self.Range and Plan.Depth == Self.Depth and Plan.Mode ~= "Blocked" and Now < Plan.SwitchAt then
		local Current = Anchor + Plan.Offset
		if Plan.Mode == "Below" then
			Current = Self:Underground(Current, Anchor.Y)
		end
		if (Anchor - Current).Magnitude <= Self.Range and not workspace:Raycast(Current, Anchor - Current, Self.SightParams) then
			Best = {Current, Plan.Mode}
		end
	end
	local Position = Best and Best[1] or Preferred
	local Mode = Best and Best[2] or "Blocked"
	local SwitchAt = Plan and Plan.Target == Target and Plan.Mode == Mode and Plan.SwitchAt or Now + 0.6
	Self.PositionPlan = {Target = Target, Offset = Position - Anchor, Mode = Mode, Range = Self.Range, Depth = Self.Depth, Next = Now + 0.2, SwitchAt = SwitchAt}
	Self.FarmMode = Mode
	return Position, Anchor.Y - Position.Y
end

function Suite.ChooseEnemy(Self, Root, Wanted, Radius, SkipProtected)
	local Best, BestDistance
	for Model in Self.Enemies do
		local TargetRoot = Self:Enemy(Model, Wanted)
		if TargetRoot and (not SkipProtected or not Model:GetAttribute("SpawnProtected")) then
			local Distance = (TargetRoot.Position - Root.Position).Magnitude
			if not BestDistance or Distance < BestDistance then
				Best = Model
				BestDistance = Distance
			end
		end
	end
	return BestDistance and BestDistance <= Radius and Best or nil, BestDistance, Best
end

function Suite.BossChart(Self, Name, Action, Health, MaxHealth, Contributor, Percent)
	local Definition = type(Name) == "string" and Self.Native.Npcs[Name]
	if Self.Dead or not Definition or Definition.Boss ~= true then
		return
	end
	if Action == false then
		Self.BossDamage[Name] = nil
		return
	end
	if Action ~= true and Action ~= "Update" then
		return
	end
	if type(Health) ~= "number" or Health ~= Health or math.abs(Health) == math.huge or type(MaxHealth) ~= "number" or MaxHealth ~= MaxHealth or MaxHealth <= 0 or MaxHealth == math.huge then
		return
	end
	if Health <= 0 then
		Self.BossDamage[Name] = nil
		return
	end
	local Model
	for Candidate in Self.Enemies do
		if Candidate.Name == Name and Self:Enemy(Candidate, nil, true) then
			if Model then
				Self.BossDamage[Name] = nil
				return
			end
			Model = Candidate
		end
	end
	local Chart = Self.BossDamage[Name]
	local Reset = not Chart or not Chart.Health or Action == true or Chart.Model ~= Model or Health > Chart.Health or MaxHealth ~= Chart.MaxHealth
	if Reset then
		Chart = {Model = Model, Players = {}}
		Self.BossDamage[Name] = Chart
	end
	Chart.Health, Chart.MaxHealth = Health, MaxHealth
	local Entries = Action == true and type(Contributor) == "table" and Contributor or type(Contributor) == "string" and {[Contributor] = Percent} or {}
	for Username, Value in Entries do
		if type(Value) ~= "number" and type(Value) ~= "string" then
			continue
		end
		Value = tonumber(Value)
		if type(Username) ~= "string" or not Value or Value ~= Value or Value < 0 or Value == math.huge then
			continue
		end
		local Row = Chart.Players[Username] or {}
		if not Reset and Action == "Update" and Value > (Row.Percent or 0) + 0.000001 then
			local Other = Players:FindFirstChild(Username)
			Row.ActiveUntil = os.clock() + 6
			Row.Character = Other and Other.Character
		elseif Value == 0 then
			Row.ActiveUntil = nil
		end
		Row.Percent = Value
		Chart.Players[Username] = Row
	end
end

function Suite.BossStep(Self, Root)
	local Target = Self.BossTarget
	local TargetRoot = Self:Enemy(Target, nil, true)
	if not TargetRoot then
		local Distance
		Target = nil
		for Model in Self.Enemies do
			local CandidateRoot = Self:Enemy(Model, nil, true)
			if CandidateRoot then
				local Length = (CandidateRoot.Position - Root.Position).Magnitude
				if not Distance or Length < Distance then
					Target, TargetRoot, Distance = Model, CandidateRoot, Length
				end
			end
		end
	end
	local Now = os.clock()
	local Focus = Self.BossFocus
	if Focus and (Now >= Focus.Until or workspace:GetAttribute(Focus.Signal .. "Alive") ~= true) then
		Self.BossVisits[Focus.Name] = Now + 20
		Focus = nil
	end
	if Target then
		Focus = nil
	elseif not Focus then
		local Distance
		for Name, Signal in Self.BossSignals do
			local Position = workspace:GetAttribute(Signal .. "SpawnPosition")
			if workspace:GetAttribute(Signal .. "Alive") == true and typeof(Position) == "Vector3" and Now >= (Self.BossVisits[Name] or 0) then
				local Length = (Position - Root.Position).Magnitude
				if not Distance or Length < Distance then
					Focus = {Name = Name, Signal = Signal, Position = Position, Until = Now + 8}
					Distance = Length
				end
			end
		end
	end
	if Target ~= Self.BossTarget or Focus ~= Self.BossFocus then
		Self.Epoch += 1
		Self.BossTarget, Self.BossFocus = Target, Focus
		Self.FarmTarget = nil
		Self.PositionPlan = nil
	end
	if TargetRoot then
		Self.FarmTarget = Target
		Self.Goal, Self.EffectiveDepth = Self:CombatPosition(Target, Root)
		Self.Facing = TargetRoot.Position
		Self.Status = "Boss farm · " .. Target.Name
		return true
	end
	if Focus then
		local Position = workspace:GetAttribute(Focus.Signal .. "SpawnPosition")
		if typeof(Position) == "Vector3" then
			Focus.Position = Position
		end
		local Height = math.min(Self.Depth, math.max(0.5, Self.Range - 0.25))
		Self.Goal = Focus.Position + Vector3.new(0, Height, 0)
		Self.Facing = Focus.Position
		Self.FarmMode = "Above"
		Self.EffectiveDepth = -Height
		Self.Status = "Loading living boss · " .. Focus.Name
		Self.CombatStatus = "Waiting for the boss model"
	end
	if not Self.BossStreaming and Now >= Self.NextBossStream then
		local Positions, Cooldowns = table.clone(Self.BossSites), {}
		local ServerTime = workspace:GetServerTimeNow()
		for Part in Self.BossTimers do
			if Part.Parent and Part.Parent.Name == "BossRespawnTimers" and Part.Parent.Parent == workspace then
				local At = Part:GetAttribute("RespawnAt")
				if type(At) == "number" and At > ServerTime then
					Cooldowns[Part:GetAttribute("BossName") or Part.Name] = true
				end
			else
				Self.BossTimers[Part] = nil
			end
		end
		for Name, Spawns in Self.Spawns do
			local Definition = Self.Native.Npcs[Name]
			if Definition and Definition.Boss == true then
				for Spawn in Spawns do
					if Spawn.Parent and typeof(Spawn.Value) == "Vector3" then
						Positions[Name] = Spawn.Value
						break
					end
				end
			end
		end
		local Name, Position, Score
		if Focus then
			Name, Position = Focus.Name, Focus.Position
		else
			for Candidate, Point in Positions do
				local Signal = Self.BossSignals[Candidate]
				local Visit = Self.BossVisits[Candidate] or 0
				if not Cooldowns[Candidate] and (not Signal or workspace:GetAttribute(Signal .. "Alive") == true) and Now >= Visit then
					local Cost = Visit * 100000 + (Point - Root.Position).Magnitude
					if not Score or Cost < Score then
						Name, Position, Score = Candidate, Point, Cost
					end
				end
			end
		end
		Self.NextBossStream = Now + 2
		if Position then
			Self.BossVisits[Name] = Now + 20
			Self.BossStreaming = true
			task.spawn(function()
				pcall(Player.RequestStreamAroundAsync, Player, Position, 2)
				Self.BossStreaming = nil
			end)
		end
	end
	return Focus ~= nil
end

function Suite.QuestRequest(Self, Service, Method, Arguments)
	if Self.Pending or os.clock() < Self.NextQuest then
		return
	end
	local Token = {At = os.clock(), Board = Self.Board, Offer = Self.Offers[Arguments[1]]}
	local Epoch = Self.Epoch
	Self.Pending = Token
	Self.NextQuest = os.clock() + 2
	task.spawn(function()
		local Success, Completed, Response = pcall(function()
			return Service[Method](Service, table.unpack(Arguments)):await()
		end)
		if Self.Dead or Self.Pending ~= Token then
			return
		end
		Self.Pending = nil
		if Self.Epoch ~= Epoch or not Self.Flags.Farm then
			return
		end
		if Method == "repeat_quest" and Self.Offers[Arguments[1]] == Token.Offer then
			Self.Offers[Arguments[1]] = nil
		end
		if not Success or Completed == false or Response == false then
			Self.Status = "Quest request declined: " .. tostring(not Success and Completed or Response)
			Self.NextQuest = os.clock() + 5
			if Token.Board and Method ~= "repeat_quest" then
				Self.Blocked[Token.Board.Name] = os.clock() + 20
			end
		elseif Method == "repeat_quest" then
			Self.RepeatAcceptedUntil = os.clock() + 1
			local State = Self.ActiveQuests[Arguments[1]]
			local Definition = Self:Definition(Arguments[1])
			local Stage = Definition and type(State) == "table" and Definition.STAGES[tonumber(State.stage) or 1]
			Self.RepeatAwait = (not Stage or (tonumber(State.stage_progress) or 0) >= (Stage.needs or 0)) and {Id = Arguments[1], At = os.clock()} or nil
		end
	end)
end

function Suite.FarmStep(Self, Character, Root)
	local PreviousTarget = Self.FarmTarget
	Self.FarmTarget = nil
	Self.EffectiveDepth = nil
	Self.FarmMode = nil
	if Self.Pending then
		if os.clock() - Self.Pending.At > 15 then
			Self.Pending = nil
			Self.NextQuest = os.clock() + 5
			Self.Status = "Quest response timed out; retrying shortly"
		end
		return
	end
	if Self.RepeatAwait then
		local Awaiting = Self.RepeatAwait
		local State = Self.ActiveQuests[Awaiting.Id]
		local Definition = Self:Definition(Awaiting.Id)
		local Stage = Definition and type(State) == "table" and Definition.STAGES[tonumber(State.stage) or 1]
		if Stage and (tonumber(State.stage_progress) or 0) < (Stage.needs or 0) then
			Self.RepeatAwait = nil
		elseif os.clock() - Awaiting.At < 5 then
			Self.Status = "Waiting for repeated quest data: " .. Awaiting.Id
			Self:HoldPosition()
			return
		else
			Self.RepeatAwait = nil
		end
	end
	local Level = Player:GetAttribute("Level") or 1
	local Active = Self.ActiveQuests
	local Selection = Self.SelectedQuest
	if Selection ~= "Automatic" then
		local Choice = Self.QuestChoices[Selection]
		if not Choice or Level < Choice.Level then
			Self.Status = Choice and string.format("Selected quest requires level %d", Choice.Level) or "Selected quest is not available"
			Self:HoldPosition()
			return
		end
	end
	local Best, BestScore
	for QuestId, Choice in Self.QuestChoices do
		local Board = Choice.Board
		if Level >= Choice.Level and (Active[QuestId] or os.clock() >= (Self.Blocked[Board.Name] or 0)) and (Selection == QuestId or Selection == "Automatic" and not Choice.Boss) then
			local Definition = Self:Definition(QuestId)
			local Score = Board.Level * 1000000 + (Definition.XP_REWARD or 0) / math.max(1, Definition.STAGES[1].needs or 1) - (Root.Position - Board.Position).Magnitude * 0.01
			if not BestScore or Score > BestScore then
				Best = Choice
				BestScore = Score
			end
		end
	end
	local Current = Self.QuestId and Active[Self.QuestId]
	local CurrentDefinition = type(Current) == "table" and Self:Definition(Self.QuestId)
	local CurrentStage = CurrentDefinition and CurrentDefinition.STAGES[tonumber(Current.stage) or 1]
	local Id
	if Selection == "Automatic" and CurrentStage and (tonumber(Current.stage_progress) or 0) >= (CurrentStage.needs or 0) and (not Self.Offers[Self.QuestId] or Best and Best.Id == Self.QuestId) then
		Id = Self.QuestId
	elseif Best and type(Active[Best.Id]) == "table" then
		Id = Best.Id
	end
	Self.QuestId = Id
	if not Id then
		if not Best then
			Self.Status = Selection == "Automatic" and "No eligible repeatable kill quest" or "Selected quest is waiting for a retry"
			Self:HoldPosition()
			return
		end
		Self.Board = Best.Board
		if Self.Offers[Best.Id] then
			Self.Status = "Repeating quest: " .. Best.Id
			Self:HoldPosition()
			Self:QuestRequest(Self.Native.Quests, "repeat_quest", {Best.Id})
			return
		end
		local Story = Self.Native.Story.GetByBoardName(Best.Board.Name)
		local State = Story and Player:GetAttribute(Self.Native.Story.StateAttribute(Story.BoardId))
		if Story and (State == nil or State == "Intro") then
			local Npc = Self.Native.World:FindFirstChild("BetterDialogNpcs")
			Npc = Npc and Npc:FindFirstChild(Story.Npc)
			local Position = Npc and Npc:IsA("Model") and Npc:GetPivot().Position or Best.Board.NpcPosition
			Self.Status = "Unlocking board: " .. Story.Npc
			if not Position then
				Self.Blocked[Best.Board.Name] = os.clock() + 20
				return
			end
			if Self:Move(Root, Position - Vector3.new(0, 5, 0), Position) then
				Self:QuestRequest(Self.Native.StoryService, "unlock", {Story.BoardId})
			end
			return
		end
		Self.Status = "Claiming quest: " .. Best.Id
		if Self:Move(Root, Best.Board.Position - Vector3.new(0, 5, 0), Best.Board.Position) then
			if Character:HasTag("InCombat") then
				Self.Status = "Waiting to leave combat before claiming"
			else
				Self:QuestRequest(Self.Native.Quests, "get_quest", {Best.Id, "yes"})
			end
		end
		return
	end
	local Definition = Self:Definition(Id)
	local State = Active[Id]
	local Stage = Definition and Definition.STAGES[tonumber(State.stage) or 1]
	local Progress = tonumber(State.stage_progress) or 0
	Self.Board = Self.QuestChoices[Id].Board
	if not Stage or not Definition.KILL_TARGET then
		Self.Status = "Waiting for quest stage data"
		Self:HoldPosition()
		return
	end
	if Progress >= (Stage.needs or 0) then
		if Self.Offers[Id] then
			Self.Status = "Repeating quest: " .. Id
			Self:HoldPosition()
			Self:QuestRequest(Self.Native.Quests, "repeat_quest", {Id})
			return
		end
		if not Self.CompletionWait or Self.CompletionWait.Id ~= Id then
			Self.CompletionWait = {Id = Id, At = os.clock()}
		end
		if os.clock() - Self.CompletionWait.At < 1 then
			Self.Status = "Waiting for repeat offer: " .. Id
			Self:HoldPosition()
			return
		end
		Self.Status = "Collecting quest reward: " .. Id
		if Self.Board and Self:Move(Root, Self.Board.Position - Vector3.new(0, 5, 0), Self.Board.Position) then
			Self:QuestRequest(Self.Native.Quests, "collect", {Id})
		end
		return
	end
	Self.CompletionWait = nil
	Self.Status = string.format("%s · %d/%d", Definition.KILL_TARGET, Progress, Stage.needs or 0)
	local Target = PreviousTarget
	local TargetRoot = Self:Enemy(Target, Definition.KILL_TARGET)
	if not TargetRoot or (TargetRoot.Position - Root.Position).Magnitude > 1200 then
		Target = Self:ChooseEnemy(Root, Definition.KILL_TARGET, 1200)
	end
	if Target then
		Self.SpawnTarget = nil
		TargetRoot = Self:Enemy(Target)
		local Position, Depth = Self:CombatPosition(Target, Root)
		Self.FarmTarget = Target
		Self.EffectiveDepth = Depth
		Self.Goal = Position
		Self.Facing = TargetRoot.Position
		return
	end
	Self.PositionPlan = nil
	local Position, Distance, Key
	local Spawns = Self.Spawns[Definition.KILL_TARGET]
	if Self.SpawnTarget and Self.SpawnTarget.Key.Parent and Self.SpawnTarget.Key.Name == Definition.KILL_TARGET then
		Key = Self.SpawnTarget.Key
		Position = Key.Value
	elseif Spawns then
		for Spawn in Spawns do
			if Spawn.Parent then
				local Cost = (Root.Position - Spawn.Value).Magnitude + math.max(0, (Self.Visits[Spawn] or 0) - os.clock()) * 250
				if not Distance or Cost < Distance then
					Position = Spawn.Value
					Distance = Cost
					Key = Spawn
				end
			end
		end
	end
	if not Position then
		Self.Status = "No replicated spawn for " .. Definition.KILL_TARGET
		Self:HoldPosition()
		return
	end
	Self.SpawnTarget = Self.SpawnTarget and Self.SpawnTarget.Key == Key and Self.SpawnTarget or {Key = Key}
	Self.Status = "Loading spawn: " .. Definition.KILL_TARGET
	if Self:Move(Root, Position - Vector3.new(0, 5, 0), Position) then
		Self.SpawnTarget.ArrivedAt = Self.SpawnTarget.ArrivedAt or os.clock()
		if os.clock() - Self.SpawnTarget.ArrivedAt >= 2 then
			Self.Visits[Key] = os.clock() + 12
			Self.SpawnTarget = nil
		end
	end
	if os.clock() >= Self.NextStream and (Root.Position - Position).Magnitude < 300 then
		Self.NextStream = os.clock() + 5
		task.spawn(function()
			pcall(Player.RequestStreamAroundAsync, Player, Position, 2)
		end)
	end
end

function Suite.StopMining(Self)
	local Session = Self.MiningSession
	if Session.Owner ~= Self then
		return Session.Owner == nil
	end
	if Session.Stopped and not Session.Pending then
		table.clear(Session)
		return true
	end
	Session.Cancelled = true
	if Session.Stopped or Session.Stopping or os.clock() < (Session.RetryAt or 0) then
		return false
	end
	Session.Stopping = true
	task.spawn(function()
		local Success, Accepted, Result = pcall(function()
			return Self.Native.Material:StopMine():await()
		end)
		Session.Stopping = false
		if Success and Accepted and Result ~= false then
			Session.Stopped = true
			Self:StopMining()
		else
			Session.RetryAt = os.clock() + 2
			Self.MiningFailure = "StopMine failed: " .. tostring(if Success then Result else Accepted)
		end
	end)
	return Session.Owner == nil
end

function Suite.Ore(Self, Model)
	if not Model or not Model:IsA("Model") or not Model.Parent or not Model:IsDescendantOf(workspace) or Model:GetAttribute("IsMaterial") ~= true or not (Self.SelectedOres["All ores"] or Self.SelectedOres[Model.Name]) then
		return nil
	end
	local Main = Model.PrimaryPart or Model:FindFirstChild("Main")
	if Main and Main:IsA("BasePart") and Main:IsDescendantOf(Model) and Self.Native.MinesArea.Contains(Main.Position) then
		return Main
	end
end

function Suite.FindTool(Self, Character, Kind)
	if Kind == "Pickaxe" then
		local Equipped = Self.Native.Pickaxes.Find(Character)
		if Equipped then
			return Equipped
		end
	end
	local Best, Speed
	for _, Container in {Character, Player:FindFirstChildOfClass("Backpack")} do
		for _, Tool in Container:GetChildren() do
			if Tool:IsA("Tool") then
				if type(Kind) == "table" then
					if Kind.UUID and Tool:GetAttribute("UUID") == Kind.UUID then
						return Tool
					end
					if Tool.Name == Kind.Name and Tool:GetAttribute("WeaponName") == Kind.WeaponName then
						if not Kind.UUID then
							return Tool
						end
						Best = Best or Tool
					end
				elseif Kind == "Fists" then
					if Tool:GetAttribute("WeaponName") == "Fists" or Tool.Name == "Fists" then
						return Tool
					end
				else
					local Definition = Self.Native.Pickaxes.Tools[Tool.Name]
					if Definition and (not Speed or Definition.Speed > Speed) then
						Best, Speed = Tool, Definition.Speed
					end
				end
			end
		end
	end
	return Best
end

function Suite.EquipTool(Self, Character, Tool)
	local Gate = Self.Native.ToolSwapGate
	if Self.ToolCharacter ~= Character then
		if Self.ToolConnection then
			Self.ToolConnection:Disconnect()
		end
		Self.ToolCharacter = Character
		Self.ToolSwaps = Gate.new(Gate.Cooldown, os.clock)
		Self.ToolConnection = Character.ChildAdded:Connect(function(Equipped)
			if Equipped:IsA("Tool") then
				Self.ToolSwaps:Note(Gate.KindOf(Equipped))
				Self.SwapUntil = os.clock() + Gate.ServerCooldown
			end
		end)
		local Equipped = Character:FindFirstChildOfClass("Tool")
		if Equipped then
			Self.ToolSwaps:Note(Gate.KindOf(Equipped))
		end
	end
	if not Tool or not Tool.Parent or Tool.Parent ~= Character and Tool.Parent ~= Player:FindFirstChildOfClass("Backpack") then
		Self.Status = "Waiting for a pickaxe in the hotbar/backpack"
		return false
	end
	if Gate.Locked(Character, workspace:GetServerTimeNow()) or Character:GetAttribute("CritActive") == true or os.clock() < (Self.SwapUntil or 0) then
		Self.Status = "Waiting for the native tool swap lock"
		return false
	end
	if Tool.Parent == Character then
		return true
	end
	if Character:GetAttribute("Mining") == true or Self.MiningSession.Owner or Self.Attacking then
		Self.Status = "Finishing the current action before swapping tools"
		return false
	end
	if Character:GetAttribute("in_vehicle") or Character:GetAttribute("Driving") or Character:GetAttribute("CarryingQuestProp") ~= nil or Character:HasTag("InCombat") and not Gate.IsCombatTool(Tool) then
		Self.Status = "Waiting for native tool equip eligibility"
		return false
	end
	if Self.ToolSwaps:Remaining(Gate.KindOf(Tool)) > 0 then
		Self.Status = "Waiting for the native tool swap cooldown"
		return false
	end
	Character:FindFirstChildOfClass("Humanoid"):UnequipTools()
	Tool.Parent = Character
	Self.Status = "Equipping " .. Tool.Name
	return false
end

function Suite.OreStep(Self, Character, Root)
	local Session = Self.MiningSession
	if Session.Owner and Session.Owner ~= Self then
		Session.Owner:StopMining()
		Self.Status = "Waiting for the previous mining session to stop"
		Self:HoldPosition()
		return
	end
	if Self.OreCharacter ~= Character then
		Self.OreCharacter = Character
		Self.BeforeMining = Character:FindFirstChildOfClass("Tool")
	end
	Self.FarmTarget = nil
	Self.FarmMode = nil
	Self.PositionPlan = nil
	Self.CombatStatus = "Combat paused during ore farming"
	if not next(Self.SelectedOres) then
		Self.OreTarget = nil
		Self.OreSite = nil
		Self:StopMining()
		Self.Status = "No ores selected"
		Self:HoldPosition()
		return
	end
	local Ore = Self.OreTarget
	local Main = Self:Ore(Ore)
	if not Main or Ore:GetAttribute("BeingHit") == true and Session.Ore ~= Ore or os.clock() < (Self.OreBlocked[Ore] or 0) then
		Self.OreTarget = nil
		Self.OreAttemptAt = nil
		Ore, Main = nil, nil
	end
	if Session.Owner and (Session.Cancelled or Session.Ore ~= Ore or not Self.Native.Pickaxes.Has(Character)) and not Self:StopMining() then
		Self.Status = "Stopping the previous mining action"
		Self:HoldPosition()
		return
	end
	if not Session.Owner then
		local Distance, Rank
		Ore, Main = nil, nil
		for Model in Self.Ores do
			local Part = Self:Ore(Model)
			if Part and Model:GetAttribute("BeingHit") ~= true and os.clock() >= (Self.OreBlocked[Model] or 0) then
				local Current = (Part.Position - Root.Position).Magnitude
				local Priority = Self.OreRanks[Model.Name] or 0
				if not Rank or Priority > Rank or Priority == Rank and Current < Distance then
					Ore, Main, Distance, Rank = Model, Part, Current, Priority
				end
			end
		end
		if Self.OreTarget ~= Ore then
			Self.OreAttemptAt = nil
		end
		Self.OreTarget = Ore
	end
	if not Self:EquipTool(Character, Self:FindTool(Character, "Pickaxe")) then
		Self:HoldPosition()
		return
	end
	if not Main then
		local Site = Self.OreSite
		if Site and os.clock() >= Self.OreVisits[Site] then
			Self.OreVisits[Site] = os.clock() + 20
			Site = nil
		end
		if not Site then
			local Distance, Rank, Visit
			for Index, Seed in Self.OreSites do
				local Checked = Self.OreVisits[Index] or 0
				if (Self.SelectedOres["All ores"] or Self.SelectedOres[Seed.Name]) and Self.Native.MinesArea.Contains(Seed.Position) and os.clock() >= Checked then
					local Current = (Seed.Position - Root.Position).Magnitude
					local Priority = Self.OreRanks[Seed.Name] or 0
					if not Visit or Checked < Visit or Checked == Visit and (Priority > Rank or Priority == Rank and Current < Distance) then
						Site, Distance, Rank, Visit = Index, Current, Priority, Checked
					end
				end
			end
			if Site then
				Self.OreVisits[Site] = os.clock() + 3
			end
		end
		Self.OreSite = Site
		Self.Status = "Checking saved mine locations for loaded ores"
		if Site then
			local Position = Self.OreSites[Site].Position
			Self.Goal = Position - Vector3.new(0, 6.5, 0)
			Self.Facing = Position
			if os.clock() >= Self.NextStream then
				Self.NextStream = os.clock() + 2
				task.spawn(function()
					pcall(Player.RequestStreamAroundAsync, Player, Position, 2)
				end)
			end
		else
			Self:HoldPosition()
		end
		return
	end
	Self.OreSite = nil
	Self.Goal = Main.Position - Vector3.new(0, 6.5, 0)
	Self.Facing = Main.Position
	Self.Status = "Mining " .. Ore.Name
	if Session.Owner then
		if Session.Pending or Session.Stopping then
			Self.Status ..= " · waiting for the mining request"
			return
		end
		if Character:GetAttribute("Mining") == true then
			Self.OreAttemptAt = nil
			return
		end
		if os.clock() < Self.NextMine then
			Self.Status ..= " · waiting for Mining state"
			return
		end
		Self:StopMining()
		Self.NextMine = os.clock() + 0.5
		return
	end
	if (Root.Position - Self.Goal).Magnitude > 0.75 or os.clock() < Self.NextMine or Self.Attacking then
		return
	end
	if Character:GetAttribute("Mining") == true then
		Session.Owner = Self
		Self:StopMining()
		return
	end
	Self.OreAttemptAt = Self.OreAttemptAt or os.clock()
	if os.clock() - Self.OreAttemptAt > 8 then
		Self.OreBlocked[Ore] = os.clock() + 10
		Self.OreTarget = nil
		Self.Status = "Mining did not start; checking another ore"
		return
	end
	Session.Owner, Session.Ore = Self, Ore
	Session.Pending, Session.Cancelled = true, false
	Self.NextMine = os.clock() + 1
	task.spawn(function()
		local Success, Accepted, Result = pcall(function()
			return Self.Native.Material:Mine():await()
		end)
		Session.Pending = false
		if Session.Cancelled and Character:GetAttribute("Mining") == true then
			Session.Stopped = nil
		end
		if not Success or not Accepted or Result == false then
			Self.MiningFailure = "Mine failed: " .. tostring(if Success then Result else Accepted)
			Session.Cancelled = true
		else
			Self.MiningFailure = nil
		end
		if Session.Cancelled or Self.Dead or not Self.Flags.Ore or Player.Character ~= Character or Self.OreTarget ~= Ore then
			Self:StopMining()
		end
	end)
end

function Suite.Step(Self)
	if not Self.Ready then
		return
	end
	if not Self.Flags.Farm and not Self.Flags.Boss then
		Self.QuestWeapon = nil
	end
	if not Self.Flags.Boss and (Self.BossTarget or Self.BossFocus) then
		Self.BossTarget, Self.BossFocus = nil, nil
		Self.FarmTarget = nil
		Self.PositionPlan = nil
		Self.Epoch += 1
	end
	if not Self.Flags.Farm and not Self.Flags.Boss and not Self.Flags.Ore and not Self.Flags.Chest and not Self.Flags.Meditate and not Self.ChestState and not Self.MeditationState and not Self.OreCharacter and Self.ToolConnection then
		Self.ToolConnection:Disconnect()
		Self.ToolConnection = nil
		Self.ToolCharacter = nil
	end
	if Self.QuestOptionsDirty then
		Self.QuestOptionsDirty = false
		local Choices = {}
		for Name, Board in Self.Boards do
			Board.Name = Name
			for Id in Board.Quests do
				local Definition = Self:Definition(Id)
				if Definition and Definition.KILL_TARGET and #Definition.STAGES == 1 and not Definition.CAN_ONLY_BE_DONE_ONCE then
					local Level = math.max(Board.Level, Definition.LEVEL_REQUIREMENT or 0)
					if not Choices[Id] or Level < Choices[Id].Level then
						local Npc = Self.Native.Npcs[Definition.KILL_TARGET]
						Choices[Id] = {Id = Id, Label = string.format("%s · Lv %d", Definition.STAGES[1].label or Definition.KILL_TARGET, Level), Level = Level, Board = Board, Boss = Npc and Npc.Boss == true or false}
					end
				end
			end
		end
		local Options = {}
		for _, Choice in Choices do
			table.insert(Options, Choice)
		end
		table.sort(Options, function(A, B)
			return A.Level < B.Level or A.Level == B.Level and A.Label < B.Label
		end)
		table.insert(Options, 1, {Id = "Automatic", Label = "Automatic", Level = 0})
		Self.QuestChoices = Choices
		Self.QuestOptions = Options
	end
	local Data = Player:FindFirstChild("Data")
	local Slot = Player:GetAttribute("SelectedSlot") or Data and Data:GetAttribute("SelectedSlot") or 1
	if Self.Slot ~= Slot then
		if Self.Slot ~= nil then
			Self.QuestWeapon = nil
		end
		Self.Slot = Slot
		Self.Epoch += 1
		Self:StopChest()
		Self:StopMeditation()
		table.clear(Self.ChestSeen)
		Self.QuestId = nil
		Self.FarmTarget = nil
		Self.BossTarget, Self.BossFocus = nil, nil
		table.clear(Self.BossVisits)
		table.clear(Self.BossDamage)
		Self.OreTarget = nil
		Self.OreAttemptAt = nil
		Self:StopMining()
		Self.Pending = nil
		Self.SpawnTarget = nil
		Self.CompletionWait = nil
		Self.RepeatAwait = nil
		table.clear(Self.Offers)
		Self:StopMovement()
		if Self.QuestConnection then
			Self.QuestConnection:Disconnect()
		end
		Self.ActiveQuests = Self.Native.Data.get(Slot, "PlayerData", "ActiveQuests") or {}
		Self.QuestConnection = Self.Native.Data.listen(Slot, "PlayerData", "ActiveQuests"):Connect(function(Quests)
			if not Self.Dead and Self.Slot == Slot then
				Self.ActiveQuests = Quests or {}
				Self.NextQuest = math.min(Self.NextQuest, os.clock() + 0.25)
			end
		end)
		if Self.InventoryConnection then
			Self.InventoryConnection:Disconnect()
		end
		local function UpdateRollOwnership(Inventory)
			if Self.Dead or Self.Slot ~= Slot then
				return
			end
			Self.HasCrazySlots = false
			for _, Entry in Inventory or {} do
				if type(Entry) == "table" and tonumber(Entry.item_id) == 24 and (tonumber(Entry.quantity) or 1) > 0 then
					Self.HasCrazySlots = true
					break
				end
			end
		end
		Self.InventoryConnection = Self.Native.Data.listen(Slot, "PlayerData", "Inventory"):Connect(UpdateRollOwnership)
		UpdateRollOwnership(Self.Native.Data.get(Slot, "PlayerData", "Inventory"))
	end
	if GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox() then
		Self.Status = "Paused while a menu or text field is open"
		Self:StopChest()
		Self:StopMeditation()
		Self:StopMining()
		Self:HoldPosition()
		return
	end
	if not Self.Flags.Aura and not Self.Flags.Pvp and not Self.Flags.Farm and not Self.Flags.Boss and not Self.Flags.Ore and not Self.Flags.Chest and not Self.Flags.Meditate and not Self.MeditationSession.Owner and not Self.ChestState and not Self.ChestSession.Pending and not Self.OreCharacter then
		Self.Status = "Automation off"
		Self.CombatStatus = "Aura off"
		Self:StopMining()
		Self:StopMovement()
		return
	end
	local Character, Root, Humanoid = Self:Character()
	if not Character then
		Self.Status = "Waiting for a living character"
		Self.CombatStatus = "Combat paused"
		Self:StopMining()
		Self:StopMovement()
		return
	end
	if Self.MeditationSession.Owner and (Self.MeditationSession.Owner ~= Self or not Self.Flags.Meditate or Self.Flags.Chest) then
		Self.MeditationSession.Owner:StopMeditation()
		Self.Status = "Waiting for meditation to stop"
		Self.CombatStatus = "Combat paused during meditation cleanup"
		Self:StopMovement()
		return
	end
	if Self.Flags.Chest or Self.ChestState or Self.ChestSession.Pending or Self.BeforeChest then
		Self.FarmTarget = nil
		Self.CombatStatus = "Combat paused during Auto Chest"
		Self:StopMovement()
		Self:ChestStep(Character, Root)
		return
	end
	if Self.Flags.Meditate then
		Self.FarmTarget = nil
		Self.CombatStatus = "Combat paused during Auto Meditate"
		Self:StopMovement()
		Self:MeditateStep(Character, Root, Humanoid)
		return
	end
	if Character:GetAttribute("meditating") == true then
		Self.Status = "Stop meditation before resuming other automation"
		Self.CombatStatus = "Combat paused during meditation"
		Self:StopMovement()
		return
	end
	if Self.Flags.Ore then
		Self:OreStep(Character, Root)
		return
	end
	Self:RememberQuestWeapon()
	if Self.OreCharacter then
		Self.OreTarget = nil
		Self.FarmTarget = nil
		if not Self:StopMining() then
			Self.Status = "Stopping mining before resuming combat"
			Self:HoldPosition()
			return
		end
	end
	local Tool
	if (Self.Flags.Farm or Self.Flags.Boss) and Self.QuestWeapon then
		Tool = Self:FindTool(Character, Self.QuestWeapon)
		if not Tool then
			Self.Status = "Waiting for " .. Self.QuestWeapon.Name .. " in the hotbar/backpack"
			Self.CombatStatus = "Quest weapon not loaded"
			Self:HoldPosition()
			return
		end
	elseif Self.OreCharacter then
		Tool = Self.BeforeMining
		if (Self.Flags.Farm or Self.Flags.Boss or Self.Flags.Aura or Self.Flags.Pvp) and (not Tool or Self.Native.Pickaxes.Tools[Tool.Name]) then
			Tool = Self:FindTool(Character, "Fists")
		end
	end
	if Tool and Tool.Parent and not Self:EquipTool(Character, Tool) then
		Self:HoldPosition()
		return
	end
	if Self.OreCharacter then
		Self.OreCharacter = nil
		Self.BeforeMining = nil
		Self:StopMovement()
	end
	if not Self.Flags.Aura and not Self.Flags.Pvp and not Self.Flags.Farm and not Self.Flags.Boss then
		Self.Status = "Automation off"
		Self.CombatStatus = "Aura off"
		Self:StopMovement()
		return
	end
	if not Self:EquippedWeapon(Character) then
		Self.Status = "Equip a combat weapon"
		Self.CombatStatus = "No equipped combat weapon"
		Self:HoldPosition()
		return
	end
	if Self.Flags.Boss and Self:BossStep(Root) then
		return
	end
	if Self.Flags.Farm then
		Self:FarmStep(Character, Root)
	else
		Self.Status = Self.Flags.Boss and "Waiting for a living boss" or Self.Flags.Pvp and "Player aura active" or "Quest autofarm off"
		Self.FarmTarget = nil
		Self:StopMovement()
	end
	if Self.Flags.Farm and not Self.FarmTarget then
		Self.CombatStatus = "Combat waiting for the quest target"
	end
end

function Suite.AttackStep(Self)
	if Self.Dead or not Self.Ready or Self.Attacking or Self.Flags.Ore or Self.Flags.Chest or Self.Flags.Meditate or Self.MeditationSession.Owner or Self.ChestState or Self.ChestSession.Pending or GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox() then
		return
	end
	local Character, Root = Self:Character()
	if not Character or Character:GetAttribute("meditating") == true then
		return
	end
	local Weapon, Tool = Self:EquippedWeapon(Character)
	if not Weapon then
		return
	end
	if (Self.Flags.Farm or Self.Flags.Boss) and not Self.Flags.Ore and Self.QuestWeapon and (Self:FindTool(Character, Self.QuestWeapon) ~= Tool or os.clock() < (Self.SwapUntil or 0) or Self.MiningSession.Owner) then
		return
	end
	if Tool:GetAttribute("skill_set") == "Crazy Slots" or Tool:GetAttribute("WeaponName") == "Crazy Slots" then
		if os.clock() < (Self.RollUntil or 0) or Character:HasTag("UsingSkill") then
			return
		end
		if Self.AutoRoll and os.clock() >= (Self.NextRoll or 0) and not Self.MiningSession.Owner and Character:GetAttribute("Mining") ~= true and os.clock() >= (Self.SwapUntil or 0) and not Self.Native.ToolSwapGate.Locked(Character, workspace:GetServerTimeNow()) then
			Self.NextRoll = os.clock() + 1
			if not Self.Native.RollButtons then
				local Loaded, Buttons, Library = pcall(function()
					return require(Player.PlayerScripts.Client.Controllers.SkillsController.skill_buttons), require(ReplicatedStorage.SecondaryShared.SkillLibrary)
				end)
				if Loaded and not Self.Dead and type(Buttons) == "table" and type(Buttons.cast_touch) == "function" and type(Library) == "table" and type(Library.GetData) == "function" then
					Self.Native.RollButtons, Self.Native.SkillLibrary = Buttons, Library
				end
			end
			if Self.Dead or not Self.AutoRoll or Self.Flags.Ore or Self.Flags.Chest or Self.Flags.Meditate or Self.MeditationSession.Owner or Player.Character ~= Character or Tool.Parent ~= Character or GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox() then
				return
			end
			local Main = Player.PlayerGui:FindFirstChild("Main")
			local Buttons = Main and Main:FindFirstChild("SkillButtons")
			local Button = Buttons and Buttons:FindFirstChild("Roulette")
			local Cooldown = Button and Button:FindFirstChild("CD")
			if Self.Native.RollButtons and Button and not Button:GetAttribute("Locked") and Cooldown and not Cooldown.Visible then
				local Loaded, Data = pcall(Self.Native.SkillLibrary.GetData, "Roulette", Character)
				if Self.Dead or not Self.AutoRoll or Self.Flags.Ore or Self.Flags.Chest or Self.Flags.Meditate or Self.MeditationSession.Owner or Player.Character ~= Character or Tool.Parent ~= Character or GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox() or Self.MiningSession.Owner or Character:GetAttribute("Mining") == true then
					return
				end
				if Loaded and Data and (not Data.Condition or Data.Condition(Character) ~= false) then
					local Resource, Cost
					if type(Data.Cost) == "string" then
						Resource, Cost = Data.Cost:match("^([^_]+)_(.+)$")
					end
					Cost = tonumber(Cost)
					if (not Cost or (Player:GetAttribute(Resource) or 0) >= Cost) and (Resource == "CurrentStamina" or (Player:GetAttribute("CurrentStamina") or 0) >= (tonumber(Data.StaminaCost) or 0)) then
						Self.NextRoll = os.clock() + 2
						Self.RollUntil = os.clock() + 1.25
						if pcall(Self.Native.RollButtons.cast_touch, "Roulette") then
							Self.CombatStatus = "Rolling Crazy Slots"
							return
						end
						Self.RollUntil = nil
					end
				end
			end
		end
	end
	if Self.Flags.Ore or Self.Flags.Chest or Self.Flags.Meditate or Self.MeditationSession.Owner or not (Self.Flags.Aura or Self.Flags.Pvp or Self.Flags.Farm or Self.Flags.Boss) then
		return
	end
	local Radius = Self.Range
	local BossActive = Self.Flags.Boss and (Self.BossTarget or Self.BossFocus) ~= nil
	local Mode = BossActive and "Boss" or Self.Flags.Farm and "Farm" or "Aura"
	local Target, TargetRoot, Distance, Closest
	if Mode == "Boss" then
		Target = Self.BossTarget
		TargetRoot = Self:Enemy(Target, nil, true)
		if not TargetRoot or Self.FarmTarget ~= Target then
			return
		end
	elseif Mode == "Farm" then
		Target = Self.FarmTarget
	else
		if Self.Flags.Pvp then
			for _, Other in Players:GetPlayers() do
				local Model = Other.Character
				local CandidateRoot = Self:PlayerEnemy(Model)
				if CandidateRoot then
					local Separation = CandidateRoot.Position - Root.Position
					local Length = Separation.Magnitude
					if Length <= Radius and (not Distance or Length < Distance) and not workspace:Raycast(Root.Position, Separation, Self.SightParams) then
						Target = Model
						Distance = Length
						Mode = "Pvp"
					end
				end
			end
		end
		if not Target and Self.Flags.Aura then
			Target, Distance, Closest = Self:ChooseEnemy(Root, nil, Radius, true)
		end
	end
	if not Target then
		if Mode == "Farm" then
			Self.CombatStatus = "Combat waiting for the quest target"
		elseif Closest then
			Self.CombatStatus = string.format("%s: %.1f away · %.1f reach", Closest.Name, Distance, Radius)
		elseif Self.Flags.Pvp then
			Self.CombatStatus = "No visible, eligible player in range"
		else
			Self.CombatStatus = "No loaded hostile NPC found"
		end
		return
	end
	if Mode ~= "Pvp" then
		TargetRoot = TargetRoot or Self:Enemy(Target)
		if not TargetRoot then
			return
		end
		if Target:GetAttribute("SpawnProtected") then
			Self.CombatStatus = "Tracking " .. Target.Name .. " · temporarily protected"
			return
		end
		if (TargetRoot.Position - Root.Position).Magnitude > Radius then
			Self.CombatStatus = "Approaching " .. Target.Name
			return
		end
		if workspace:Raycast(Root.Position, TargetRoot.Position - Root.Position, Self.SightParams) then
			Self.CombatStatus = (Self.Flags.Farm or BossActive) and "Attack obstructed · finding a clear position" or "Attack obstructed by the map"
			return
		end
	end
	Self.CombatStatus = Weapon .. " → " .. Target.Name
	Self.Attacking = true
	local Epoch = Self.Epoch
	Self.Native.Attack:FireServer(1, "M1", 1)
	task.wait()
	local CurrentCharacter, CurrentRoot = Self:Character()
	local CurrentWeapon, CurrentTool
	if CurrentCharacter then
		CurrentWeapon, CurrentTool = Self:EquippedWeapon(CurrentCharacter)
	end
	TargetRoot = if Mode == "Pvp" then Self:PlayerEnemy(Target) else Self:Enemy(Target)
	local Enabled = Self.Flags[Mode] and not Self.Flags.Chest and not Self.ChestState and not Self.Flags.Meditate and not Self.MeditationSession.Owner
	if Mode == "Boss" then
		Enabled = Enabled and not Self.Flags.Ore and Self.BossTarget == Target and Self.FarmTarget == Target and Self:Enemy(Target, nil, true) ~= nil
	elseif Mode == "Farm" then
		Enabled = Enabled and not Self.Flags.Ore and not (Self.Flags.Boss and (Self.BossTarget or Self.BossFocus)) and Self.FarmTarget == Target
	else
		Enabled = Enabled and not Self.Flags.Ore and not Self.Flags.Farm and not (Self.Flags.Boss and (Self.BossTarget or Self.BossFocus))
	end
	if not Self.Dead and Epoch == Self.Epoch and Enabled and CurrentCharacter == Character and CurrentTool == Tool and CurrentWeapon == Weapon and TargetRoot and not Target:GetAttribute("SpawnProtected") and (TargetRoot.Position - CurrentRoot.Position).Magnitude <= Self.Range and not workspace:Raycast(CurrentRoot.Position, TargetRoot.Position - CurrentRoot.Position, Self.SightParams) and not GuiService.MenuIsOpen and not UserInputService:GetFocusedTextBox() then
		Self.Native.HitClaim:FireServer(1, Target)
	end
	task.wait(0.05)
	Self.Attacking = false
	return true
end

function Suite.ChestCount(Self, Name)
	local Native = Self.Native.Chest
	local Base, Blessing = Native.Blessings.Parse(Name)
	local Total = 0
	for _, Entry in Self.Native.Data.get(Self.Slot, "PlayerData", "Inventory") or {} do
		local Id = Entry.item_id
		local Item = Native.Items[Id] or Native.Items[tostring(Id)] or tonumber(Id) and Native.Items[string.format("%03d", tonumber(Id))]
		if Item and Item.ItemName == Base and Native.Blessings.Normalize(Base, Entry.Blessing) == Blessing then
			Total += math.max(0, tonumber(Entry.quantity) or 1)
		end
	end
	return Total
end

function Suite.ChestCheck(Self, State)
	local Character = Self:Character()
	local Data = Player:FindFirstChild("Data")
	local Slot = Player:GetAttribute("SelectedSlot") or Data and Data:GetAttribute("SelectedSlot") or 1
	assert(not Self.Dead and Self.Flags.Chest and not State.Cancelled and Character == State.Character and Slot == State.Slot, "Chest action cancelled")
	assert(not GuiService.MenuIsOpen and not UserInputService:GetFocusedTextBox(), "Close the menu or text field before opening chests")
	if State.Chest and State.Chest.Parent then
		assert(State.Chest:GetAttribute("Owner") == Player.UserId and (State.Chest:GetPivot().Position - State.Root.Position).Magnitude <= 12, "Placed chest is no longer owned or nearby")
	end
end

function Suite.ChestWait(Self, State, Seconds, Predicate)
	local Until = os.clock() + Seconds
	repeat
		Self:ChestCheck(State)
		local Value = Predicate()
		if Value then
			return Value
		end
		task.wait(0.1)
	until os.clock() >= Until
end

function Suite.ChestCall(Self, State, Remote, ...)
	Self:ChestCheck(State)
	local Session = Self.ChestSession
	local Request = {Name = Remote.Name}
	Session.Pending = Request
	local Success, Result, Reason = pcall(Remote.InvokeServer, Remote, ...)
	if Request.Name == "OpenChest" and Success and Result then
		Session.OpenedChest = State.Chest
	end
	if Session.Pending == Request then
		Session.Pending = nil
	end
	Self:ChestCheck(State)
	assert(Success, tostring(Result))
	return Result, Reason
end

function Suite.StopChest(Self)
	local State = Self.ChestState
	if State then
		State.Cancelled = true
		return
	end
	if Self.ChestFault then
		Self.ChestSession.OpenedChest = nil
	end
	local Before = Self.BeforeChest
	if Before and Player.Character == Before.Character and Self.Slot == Before.Slot and Before.Tool and Before.Tool.Parent then
		local Current = Before.Character:FindFirstChildOfClass("Tool")
		if not Current or Self.Native.Chest and Self.Native.Chest.Names[Current.Name] and Self.Native.Chest.Names[Current.Name].Type == "Chest" then
			local Humanoid = Before.Character:FindFirstChildOfClass("Humanoid")
			if Humanoid and Humanoid.Health > 0 then
				pcall(Humanoid.EquipTool, Humanoid, Before.Tool)
			end
		end
	end
	Self.BeforeChest = nil
end

function Suite.ChestStep(Self, Character, Root)
	local Session = Self.ChestSession
	if Self.ChestState or Session.Pending or Session.Owner and Session.Owner ~= Self and Session.Owner.ChestState then
		Self.Status = Session.Pending and "Auto Chest · waiting for " .. Session.Pending.Name .. " response; no duplicate request" or "Auto Chest · finishing the previous action"
		return
	end
	if not Self.Flags.Chest then
		Self:StopChest()
		return
	end
	if Self.BeforeChest and (Self.BeforeChest.Character ~= Character or Self.BeforeChest.Slot ~= Self.Slot) then
		Self:StopChest()
	end
	if Self.ChestFault then
		Self.Status = "Auto Chest · " .. Self.ChestFault .. " · toggle off/on to retry"
		return
	end
	if os.clock() < (Self.NextChest or 0) then
		return
	end
	Self.NextChest = os.clock() + 0.5
	if Self.MiningSession.Owner and Self.MiningSession.Owner ~= Self then
		Self.MiningSession.Owner:StopMining()
	end
	if not Self:StopMining() or Character:GetAttribute("Mining") == true then
		Self.Status = "Auto Chest · waiting for mining to stop"
		return
	end
	if not Self.Native.Chest then
		local Shared = ReplicatedStorage.Shared
		local Knit = require(ReplicatedStorage.Packages.knit)
		local Services = ReplicatedStorage.Packages._Index["sleitnick_knit@1.7.0"].knit.Services
		local Native = {
			Items = require(Shared.Data.InventoryItems.ItemList),
			Blessings = require(Shared.Data.AccessoryBlessings),
			OreSell = require(Shared.Data.OreSellData),
			GearSell = require(Shared.Data.GearSellData),
			PlaceConfig = require(Shared.PlaceConfig),
			RF = Services.ChestService.RF,
			InventoryRF = Services.InventoryService.RF,
			MerchantRF = Services.MerchantService.RF,
			Names = {}
		}
		for _, Item in Native.Items do
			if type(Item) == "table" and type(Item.ItemName) == "string" then
				Native.Names[Item.ItemName] = Item
			end
		end
		local Loaded, Claim = pcall(Knit.GetController, "ChestClaimController")
		Native.Claim = Loaded and Claim or nil
		table.insert(Self.Connections, Services.NotificationService.RE.SendNotification.OnClientEvent:Connect(function(Message)
			local State = Self.ChestState
			local Claim = State and State.Claim
			if Self.Dead or not Self.Flags.Chest or not Claim or State.Cancelled or type(Message) ~= "string" then
				return
			end
			local Text = Message:gsub("<.->", ""):gsub("—", "-"):gsub("–", "-"):gsub("%s+", " "):match("^%s*(.-)%s*$")
			local Expected = "Your " .. Claim.Name .. " stack is full - it stays in the chest"
			if Text == Expected or Text == Expected .. "." then
				Claim.Full = true
			end
		end))
		Self.Native.Chest = Native
	end
	local Native = Self.Native.Chest
	if not Native.PlaceConfig.IsMainPlace then
		Self.Status = "Auto Chest · chests can only be placed in the main world"
		return
	end
	local State = {Character = Character, Root = Root, Slot = Self.Slot}
	if Session.Slot and Session.Slot ~= Self.Slot and (Session.Chest or Session.Placement) then
		Self.Status = "Auto Chest · return to the original save slot to finish its chest"
		return
	end
	if Session.Placement then
		local Placement = Session.Placement
		for Chest in Self.Chests do
			if not Placement.Existing[Chest] and Chest.Parent and Chest:GetAttribute("Owner") == Player.UserId and Chest:GetAttribute("PickupItem") == Placement.Name and (Chest:GetPivot().Position - Placement.Position).Magnitude <= 10 and Self:ChestCount(Placement.Name) < Placement.Before then
				Session.Chest = Chest
				Session.Placement = nil
				break
			end
		end
		if Session.Placement then
			Self.Status = "Auto Chest · waiting for the previous placement to replicate; no new chest"
			return
		end
	end
	if Session.Chest and Session.Chest.Parent then
		if Session.Chest:GetAttribute("Owner") ~= Player.UserId or (Session.Chest:GetPivot().Position - Root.Position).Magnitude > 12 then
			Self.Status = "Auto Chest · return to the current chest before opening another"
			return
		end
		State.Chest = Session.Chest
	else
		Session.Chest = nil
		local OpenId = Native.Claim and Native.Claim:GetOpenChestId()
		for Chest in Self.Chests do
			if Chest.Parent and Chest:GetAttribute("Owner") == Player.UserId and not Self.ChestSeen[Chest] and (Chest:GetPivot().Position - Root.Position).Magnitude <= 12 then
				if not State.Chest or Chest == Session.OpenedChest then
					State.Chest = Chest
				end
				if OpenId and OpenId == (Chest:GetAttribute("ChestId") or Chest:GetAttribute("Id")) then
					State.Chest = Chest
					break
				end
			end
		end
	end
	if not State.Chest then
		local Held = Character:FindFirstChildOfClass("Tool")
		for Uuid, Entry in Self.Native.Data.get(Self.Slot, "PlayerData", "Inventory") or {} do
			local Id = Entry.item_id
			local Item = Native.Items[Id] or Native.Items[tostring(Id)] or tonumber(Id) and Native.Items[string.format("%03d", tonumber(Id))]
			if Item and Item.Type == "Chest" and Item.ChestType and (tonumber(Entry.quantity) or 1) > 0 and (Item.ChestRarity ~= "Mythical" or Player:GetAttribute("IsHunter") == true) then
				State.Uuid, State.Item = tostring(Uuid), Item
				if Held and Held.Name == Item.ItemName then
					break
				end
			end
		end
		if not State.Item then
			Self.Status = "Auto Chest · no usable inventory chests or nearby owned chests"
			return
		end
		if Character:HasTag("InCombat") or Self.Native.ToolSwapGate.Locked(Character, workspace:GetServerTimeNow()) then
			Self.Status = "Auto Chest · waiting to equip a chest outside combat"
			return
		end
	end
	Self.BeforeChest = Self.BeforeChest or {Character = Character, Slot = Self.Slot, Tool = Character:FindFirstChildOfClass("Tool")}
	Session.Chest = State.Chest
	Session.Slot = Self.Slot
	Self.ChestState, Session.Owner = State, Self
	task.spawn(function()
		local Success, Failure = pcall(function()
			Self:ChestCheck(State)
			if not State.Chest then
				Self.Status = "Auto Chest · equipping " .. State.Item.ItemName
				local Identity = {UUID = State.Uuid, Name = State.Item.ItemName}
				local Tool = Self:FindTool(Character, Identity)
				if not Tool then
					Self:ChestCall(State, Native.InventoryRF.put_in_hotbar_backpack, State.Uuid)
					Tool = Self:ChestWait(State, 8, function() return Self:FindTool(Character, Identity) end)
				end
				assert(Tool, "Chest tool did not load; free a hotbar/backpack slot")
				assert(Self:ChestWait(State, 8, function()
					Tool = Self:FindTool(Character, Identity)
					return Tool and Self:EquipTool(Character, Tool) and Character:FindFirstChildOfClass("Tool") == Tool
				end), "Chest equip was not confirmed")
				local Params = RaycastParams.new()
				Params.FilterType = Enum.RaycastFilterType.Exclude
				Params.FilterDescendantsInstances = {Character, Self.Native.World:FindFirstChild("Chests")}
				Params.RespectCanCollide = true
				local Direction = Root.CFrame.LookVector
				local Wall = workspace:Raycast(Root.Position, Direction * 9, Params)
				local Position = Root.Position + Direction * (Wall and math.clamp(Wall.Distance - 4, 0, 5) or 5)
				local Ground = workspace:Raycast(Position + Vector3.new(0, 3, 0), Vector3.new(0, -56, 0), Params)
				assert(Ground and (Ground.Position - Root.Position).Magnitude < 10, "Stand on safe ground before placing chests")
				local Existing = table.clone(Self.Chests)
				local Before = Self:ChestCount(State.Item.ItemName)
				Self.Status = "Auto Chest · placing " .. State.Item.ItemName
				Session.Placement = {Name = State.Item.ItemName, Before = Before, Position = Ground.Position, Existing = Existing}
				local Accepted = Self:ChestCall(State, Native.RF.PlaceChest, CFrame.new(Ground.Position))
				if Accepted == false then
					Session.Placement = nil
					error("Chest placement was declined")
				end
				assert(Self:ChestWait(State, 12, function()
					for Chest in Self.Chests do
						if not Existing[Chest] and Chest.Parent and Chest:GetAttribute("Owner") == Player.UserId and Chest:GetAttribute("PickupItem") == State.Item.ItemName and (Chest:GetPivot().Position - Ground.Position).Magnitude <= 10 then
							State.Chest = Chest
							Session.Chest = Chest
							break
						end
					end
					return State.Chest and Self:ChestCount(State.Item.ItemName) < Before
				end), "Placement/consumption was not confirmed; no second chest was placed")
				Session.Placement = nil
			end
			local Chest = State.Chest
			assert(Chest.Parent, "Placed chest disappeared before opening")
			State.Retry = true
			State.Id = Self:ChestWait(State, 5, function()
				if not Chest.Parent then
					State.Retry = nil
					error("Chest disappeared before its ID was confirmed; no repeat placement")
				end
				return Chest:GetAttribute("ChestId") or Chest:GetAttribute("Id")
			end)
			assert(type(State.Id) == "string", "Placed chest has no replicated ID")
			if (Chest:GetAttribute("OwnerOpened") ~= true and Chest:GetAttribute("OpenedAt") == nil or not Chest:FindFirstChild("Items")) and Session.OpenedChest ~= Chest then
				Self.Status = "Auto Chest · requesting opened contents"
				local Accepted, Reason = Self:ChestCall(State, Native.RF.OpenChest, State.Id)
				assert(Accepted, "OpenChest declined: " .. tostring(Reason or Accepted) .. "; retrying the same chest")
			end
			local Items = Self:ChestWait(State, 12, function()
				if not Chest.Parent then
					State.Retry = nil
				end
				assert(Chest.Parent, "Chest disappeared before contents were confirmed; no repeat placement")
				return (Chest:GetAttribute("OwnerOpened") == true or Chest:GetAttribute("OpenedAt") ~= nil) and Chest:FindFirstChild("Items")
			end)
			if not Items then
				if Session.OpenedChest == Chest then
					Session.OpenedChest = nil
				end
				error("Opened contents have not replicated; retrying the same chest")
			end
			State.Retry = nil
			local Seen = {}
			while true do
				local QuietUntil = os.clock() + 0.75
				repeat
					Self:ChestCheck(State)
					local Entry
					for _, Candidate in Items:GetChildren() do
						if not Seen[Candidate] then
							Entry = Candidate
							break
						end
					end
					if not Entry then
						task.wait(0.1)
						continue
					end
					Seen[Entry] = true
					local Name = Entry.Name
					local Base = Native.Blessings.Parse(Name)
					local Item = Native.Names[Base]
					local Replacement = 0
					while Item and not Self.ChestUnconfirmed[Name] and Chest.Parent and Entry.Parent == Items do
						Self:ChestCheck(State)
						local Quantity = tonumber(Entry:GetAttribute("Quantity")) or 1
						local Owned = Self:ChestCount(Name)
						if Quantity <= 0 then
							break
						end
						Self.Status = "Auto Chest · claiming " .. Name
						local Claim = {Name = Name}
						State.Claim = Claim
						Self:ChestCall(State, Native.RF.TakeItem, State.Id, Name)
						local Received = Self:ChestWait(State, 5, function()
							local Remaining = Entry.Parent == Items and (tonumber(Entry:GetAttribute("Quantity")) or 1) or 0
							return Remaining < Quantity and Self:ChestCount(Name) - Owned == Quantity - Remaining and Quantity - Remaining
						end)
						State.Claim = nil
						if Received then
							Replacement = math.max(0, Replacement - Received)
							task.wait(0.2)
							continue
						end
						local Remaining = Entry.Parent == Items and (tonumber(Entry:GetAttribute("Quantity")) or 1) or 0
						if not Claim.Full or Replacement > 0 or Owned <= 0 or Owned % 1 ~= 0 or Quantity % 1 ~= 0 or Self:ChestCount(Name) ~= Owned or Remaining ~= Quantity then
							Self.ChestUnconfirmed[Name] = true
							warn("Auto Chest: transfer not confirmed for " .. Name .. "; inventory preserved, no sale for this item until toggled again")
							break
						end
						local Needed = math.min(Quantity, Owned)
						local Method = Native.OreSell.IsSellable(Base) and "sellItem" or Native.GearSell.IsSellable(Item) and "sellGear"
						local Npcs = Self.Native.World:FindFirstChild("BetterDialogNpcs")
						local Vendor = Npcs and Npcs:FindFirstChild(Method == "sellItem" and "Ores Merchant" or Native.GearSell.NpcName)
						local VendorRoot = Vendor and Vendor:IsA("Model") and (Vendor:FindFirstChild("HumanoidRootPart") or Vendor.PrimaryPart)
						local Nearby = VendorRoot and (VendorRoot.Position - Root.Position).Magnitude <= 16
						if Method == "sellGear" and not Nearby then
							local Store = Self.Native.World:FindFirstChild("MerchantStore")
							for _, Merchant in Store and Store:GetChildren() or {} do
								local Part = Merchant:IsA("Model") and (Merchant:FindFirstChild("HumanoidRootPart") or Merchant.PrimaryPart)
								if Part and Merchant.Name ~= "Black Merchant" and (Part.Position - Root.Position).Magnitude <= 16 then
									Nearby = true
									break
								end
							end
						end
						if not Method or not Nearby then
							Self.ChestUnconfirmed[Name] = true
							break
						end
						Self.Status = "Auto Chest · selling " .. Needed .. " " .. Name .. " from server-confirmed full stack (" .. Owned .. ")"
						Self:ChestCall(State, Native.MerchantRF[Method], Name, Needed)
						Self:ChestWait(State, 5, function() return Self:ChestCount(Name) <= Owned - Needed end)
						local After = Self:ChestCount(Name)
						if After == Owned then
							Self.ChestUnconfirmed[Name] = true
							warn("Auto Chest: sale not confirmed for " .. Name .. "; skipping this item until toggled again")
							break
						end
						assert(Owned - After == Needed, "Unexpected inventory change during sale; no repeated sale")
						assert(Chest.Parent and Entry.Parent == Items, "Chest reward disappeared after sale")
						Replacement = Needed
					end
					QuietUntil = os.clock() + 0.75
				until os.clock() >= QuietUntil
				State.Retry = true
				Self.Status = "Auto Chest · closing the current chest"
				if Native.Claim and Native.Claim:GetOpenChestId() == State.Id then
					Native.Claim:Close()
				end
				local Closed = Self:ChestCall(State, Native.RF.CloseChest, State.Id)
				assert(Closed ~= false or not Chest.Parent, "Chest close was declined; retrying the same chest")
				local Unseen = false
				for _, Entry in Items:GetChildren() do
					if not Seen[Entry] then
						Unseen = true
						break
					end
				end
				if Unseen then
					State.Retry = nil
					continue
				end
				if #Items:GetChildren() > 0 then
					State.Retry = nil
					break
				end
				Self.Status = "Auto Chest · waiting for the empty chest to finish; no new chest"
				local Retired = Self:ChestWait(State, 12, function()
					if not Chest.Parent or Chest:GetAttribute("Looted") == true then
						return true
					end
					if #Items:GetChildren() > 0 then
						return "More"
					end
				end)
				assert(Retired, "Waiting for the empty chest to finish; no new chest")
				State.Retry = nil
				if Retired == true then
					break
				end
			end
			Self.ChestSeen[Chest] = true
			if Session.Chest == Chest then
				Session.Chest = nil
				Session.Slot = nil
			end
			if Session.OpenedChest == Chest then
				Session.OpenedChest = nil
			end
			Self.Status = "Auto Chest · finished chest; capped or unsellable rewards left alone"
		end)
		if (Self.Dead or not Self.Flags.Chest or State.Cancelled) and Native.Claim and State.Id and Native.Claim:GetOpenChestId() == State.Id then
			pcall(Native.Claim.Close, Native.Claim)
		end
		if not Success and Self.Flags.Chest and not Self.Dead and not State.Cancelled then
			if not State.Retry then
				Self.ChestFault = tostring(Failure)
			end
			Self.Status = "Auto Chest · " .. tostring(Failure)
		end
		Self.ChestState = nil
		if Session.Owner == Self then
			Session.Owner = nil
		end
		if not Self.Flags.Chest or Self.Dead then
			Self:StopChest()
		end
		Self.NextChest = os.clock() + (State.Retry and 2 or 0.5)
	end)
end

function Suite.StopMeditation(Self)
	if Self.MeditationState then
		Self.MeditationState.Cancelled = true
	end
end

function Suite.MeditationCheck(Self, State)
	local Data = Player:FindFirstChild("Data")
	local Slot = Player:GetAttribute("SelectedSlot") or Data and Data:GetAttribute("SelectedSlot") or 1
	assert(not Self.Dead and Self.Flags.Meditate and not Self.Flags.Chest and not State.Cancelled and Self:Character() == State.Character and Slot == State.Slot, "Meditation cancelled")
	assert(not GuiService.MenuIsOpen and not UserInputService:GetFocusedTextBox(), "Meditation paused for a menu or text field")
end

function Suite.MeditateStep(Self, Character, Root, Humanoid)
	local Session = Self.MeditationSession
	if Self.MeditationState then
		return
	end
	if Self.MeditationFault then
		Self.Status = "Auto Meditate · " .. Self.MeditationFault .. " · toggle off/on to retry"
		return
	end
	if Self.MiningSession.Owner and Self.MiningSession.Owner ~= Self then
		Self.MiningSession.Owner:StopMining()
	end
	if not Self:StopMining() or Character:GetAttribute("Mining") == true then
		Self.Status = "Auto Meditate · waiting for mining to stop"
		return
	end
	local State = {Character = Character, Slot = Self.Slot, Tool = Character:FindFirstChildOfClass("Tool")}
	Self.MeditationState, Session.Owner = State, Self
	task.spawn(function()
		local Success, Failure = pcall(function()
			if not Self.Native.Meditation then
				assert(type(fireproximityprompt) == "function", "Executor must support fireproximityprompt to start meditation")
				local Data = ReplicatedStorage.Shared.Data
				local Services = ReplicatedStorage.Packages._Index["sleitnick_knit@1.7.0"].knit.Services
				local Controller = require(ReplicatedStorage.Packages.knit).GetController("MeditationController")
				local Loaded, Values = pcall(debug.getupvalues or getupvalues, Controller.KnitStart)
				assert(Loaded and type(Values) == "table", "Executor must support getupvalues for the native meditation controller")
				local Native = {
					Controller = Controller,
					Timing = require(Data.MeditationConfig),
					Games = require(Data.MeditationGames),
					Reel = require(Data.FishingReel),
					Fishing = require(Data.FishingConfig),
					Items = require(Data.InventoryItems.ItemList),
					RF = Services.MeditationService.RF,
					Inventory = Services.InventoryService.RF
				}
				for _, Value in Values do
					if type(Value) == "table" then
						if type(Value.resolve) == "function" and type(Value.show) == "function" and type(Value.hide) == "function" then
							Native.Keys = Value
						elseif type(Value.setHolding) == "function" and type(Value.resolveCircle) == "function" then
							Native.Input = Value
						end
					end
				end
				assert(Native.Keys and Native.Input, "Native meditation minigame state was not found")
				local function Prompt(Id, Kind, Options)
					local Current = Self.MeditationState
					if not Current or Current.Cancelled or not Self.Flags.Meditate or Current.Character ~= Player.Character or Current.Character:GetAttribute("meditating") ~= true or type(Id) ~= "number" or Id ~= Id or math.abs(Id) == math.huge or type(Options) ~= "table" then
						return
					end
					if Current.Prompt and Current.Prompt.Id == Id and Current.Prompt.Kind == Kind then
						return
					end
					if Kind == "Keys" or Native.Games.Games[Kind] then
						Current.Prompt = {Id = Id, Kind = Kind, Options = Options, At = os.clock(), Inputs = 0, NextInput = 0}
					end
				end
				table.insert(Self.Connections, Services.MeditationService.RE.KeyPrompt.OnClientEvent:Connect(function(Id, Window)
					Prompt(Id, "Keys", {Window = Window})
				end))
				table.insert(Self.Connections, Services.MeditationService.RE.GamePrompt.OnClientEvent:Connect(Prompt))
				table.insert(Self.Connections, RunService.Heartbeat:Connect(function()
					local Current = Self.MeditationState
					local Event = Current and Current.Prompt
					if not Event or Event.Done or not pcall(Self.MeditationCheck, Self, Current) or Current.Character:GetAttribute("meditating") ~= true then
						return
					end
					local Active = Event.Kind == "Keys" and Native.Keys.active or Native.Input.active
					if type(Active) ~= "table" or Active.id ~= Event.Id then
						return
					end
					local Now = os.clock()
					local Age = Now - Event.At
					local Action, Value
					if Event.Kind == "Keys" or Event.Kind == "Circles" then
						local Rules = Event.Kind == "Keys" and Native.Timing or Native.Games.Games.Circles
						local Window = tonumber(Event.Options.Window) or Rules.PromptWindow or Rules.Window
						local Delay = Event.Kind == "Keys" and math.max(Rules.MinReaction, Window / 2) or math.max(Rules.MinReaction, Window - Rules.HitEarly / 2)
						if Age > Window + (Rules.PromptGrace or Rules.HitLate) then
							Event.Done = true
						elseif Age >= Delay then
							Action, Value = Event.Kind == "Keys" and Native.Keys.resolve or Native.Input.resolveCircle, true
							Event.Done = true
						end
					elseif Event.Kind == "Charge" then
						if not Active.pressAt and Age < (tonumber(Event.Options.Window) or Native.Games.Games.Charge.StartWindow) then
							Action, Value = Native.Input.setHolding, true
						elseif Active.pressAt and not Active.done then
							local Target = tonumber(Event.Options.Target) or 0.5
							local Width = tonumber(Event.Options.Width) or Native.Games.Games.Charge.Width
							if Native.Games.ChargeValue(Now - Active.pressAt) >= math.clamp(Target + Width / 2, 0, 1) then
								Action, Value = Native.Input.setHolding, false
								Event.Done = true
							end
						end
					elseif Event.Kind == "Reel" and Now >= Event.NextInput then
						Event.NextInput = Now + 1 / Native.Fishing.MaxMessagesPerSecond
						if not Active.reel then
							if Age < (tonumber(Event.Options.Window) or Native.Games.Games.Reel.StartWindow) then
								Action, Value = Native.Input.setHolding, true
							end
						else
							local Elapsed = Now - Active.start
							Native.Reel.Advance(Active.reel, Elapsed)
							local Left, Width = Native.Reel.GoalSpan(Active.reel, Elapsed)
							local Cursor = Native.Reel.BarLeft(Active.reel.Value) + Native.Fishing.Bar.Width / 2
							if Elapsed > Active.reel.Tier.Time + Native.Games.Games.Reel.Slack or Event.Inputs >= Native.Games.MaxInputsPerPrompt then
								Event.Done = true
							elseif Cursor < Left + Width * 0.35 and not Active.holding then
								Action, Value = Native.Input.setHolding, true
							elseif Cursor > Left + Width * 0.65 and Active.holding then
								Action, Value = Native.Input.setHolding, false
							end
						end
					end
					if Action then
						Event.Inputs += 1
						local Sent, Error = pcall(Action, Value)
						if not Sent then
							Self.MeditationFault = tostring(Error)
							Current.Cancelled = true
						end
					end
				end))
				Self.Native.Meditation = Native
			end
			local Native = Self.Native.Meditation
			while true do
				Self:MeditationCheck(State)
				if Character:GetAttribute("meditating") == true then
					Self.Status = "Auto Meditate · training " .. tostring(Player:GetAttribute("MeditationTechnique") or "select a technique") .. " · Nen EXP " .. tostring(Player:GetAttribute("NenMeditation") or 0)
					task.wait(0.25)
					continue
				end
				State.Prompt = nil
				local Mat, PlacementUntil
				while not Mat do
					Self:MeditationCheck(State)
					local Folder = workspace:FindFirstChild("MeditationParts")
					for _, Part in Folder and Folder:GetChildren() or {} do
						if Part.Name == Player.Name and Part:IsA("BasePart") and Part:GetAttribute("placed") == true then
							Mat = Part
							break
						end
					end
					if Mat then
						break
					end
					if PlacementUntil then
						assert(os.clock() < PlacementUntil, "Placed meditation mat did not replicate; no repeat placement")
						task.wait(0.1)
						continue
					end
					local Uuid
					for Key, Entry in Self.Native.Data.get(State.Slot, "PlayerData", "Inventory") or {} do
						local Id = Entry.item_id
						local Item = Native.Items[Id] or Native.Items[tostring(Id)] or tonumber(Id) and Native.Items[string.format("%03d", tonumber(Id))]
						if Item and Item.ItemName == "Meditation Mat" and (tonumber(Entry.quantity) or 1) > 0 then
							Uuid = tostring(Key)
							break
						end
					end
					assert(Uuid, "No meditation mat in this save slot's inventory")
					local Identity = {Name = "Meditation Mat", UUID = Uuid}
					local Tool = Self:FindTool(Character, Identity)
					if not Tool then
						Self:MeditationCheck(State)
						Native.Inventory.put_in_hotbar_backpack:InvokeServer(Uuid)
						Self:MeditationCheck(State)
						local Until = os.clock() + 8
						repeat
							Self:MeditationCheck(State)
							Tool = Self:FindTool(Character, Identity)
							if not Tool then
								task.wait(0.1)
							end
						until Tool or os.clock() >= Until
					end
					assert(Tool, "Meditation mat tool did not load; free a hotbar/backpack slot")
					local Until = os.clock() + 8
					while not Self:EquipTool(Character, Tool) do
						Self:MeditationCheck(State)
						assert(os.clock() < Until, "Meditation mat equip was not confirmed")
						task.wait(0.1)
					end
					local Params = RaycastParams.new()
					Params.FilterType = Enum.RaycastFilterType.Exclude
					Params.FilterDescendantsInstances = {Character, Folder, workspace:FindFirstChild("Effects"), workspace:FindFirstChild("Humanoids")}
					Params.RespectCanCollide = true
					local Ground = workspace:Raycast(Root.Position + Vector3.new(0, Native.Timing.MatEdgeMargin, 0), Vector3.new(0, -10, 0), Params)
					assert(Ground and Ground.Normal.Y > 0.95 and not Ground.Instance:HasTag("VehiclePart") and not Ground.Instance:HasTag("OceanPlaceShip"), "Stand on safe, level ground to place your meditation mat")
					Self.Status = "Auto Meditate · placing your mat"
					Self:MeditationCheck(State)
					local Accepted = Native.RF.PlaceCarpet:InvokeServer(Ground.Position)
					Self:MeditationCheck(State)
					assert(Accepted ~= false, "Meditation mat placement was declined")
					Humanoid:UnequipTools()
					PlacementUntil = os.clock() + 5
				end
				Self:MeditationCheck(State)
				assert((Root.Position - Mat.Position).Magnitude <= 15, "Your placed meditation mat is too far away; move closer or pack it up")
				if not Native.Timing.IsOnMat(Mat, Root.Position) then
					Root.CFrame += Mat.Position + Vector3.new(0, Humanoid.HipHeight + Root.Size.Y / 2 + Mat.Size.Y / 2, 0) - Root.Position
					Root.AssemblyLinearVelocity, Root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
				end
				local Prompt = Mat:FindFirstChild("MeditatePrompt") or Mat:WaitForChild("MeditatePrompt", 5)
				local Until = os.clock() + 5
				while Prompt and Prompt.Parent and (not Prompt.Enabled or Prompt.MaxActivationDistance < (Root.Position - Mat.Position).Magnitude) and os.clock() < Until do
					Self:MeditationCheck(State)
					task.wait(0.1)
				end
				Self:MeditationCheck(State)
				assert(Prompt and Prompt.Parent and Prompt:IsA("ProximityPrompt") and Prompt.Enabled and Prompt.MaxActivationDistance >= (Root.Position - Mat.Position).Magnitude and Native.Timing.IsOnMat(Mat, Root.Position), "The native meditate prompt is not ready")
				Self.Status = "Auto Meditate · starting meditation"
				fireproximityprompt(Prompt)
				local Until = os.clock() + 5
				repeat
					task.wait(0.1)
				until Character:GetAttribute("meditating") == true or os.clock() >= Until
				Self:MeditationCheck(State)
				assert(Character:GetAttribute("meditating") == true, "Meditation start was not confirmed; no repeated prompt")
			end
		end)
		State.Prompt = nil
		if Self.Native.Meditation and Player.Character == Character then
			pcall(Self.Native.Meditation.Controller.on_unequip)
			local Until = os.clock() + 5
			while Character:GetAttribute("meditating") == true and os.clock() < Until do
				task.wait(0.1)
			end
			local Data = Player:FindFirstChild("Data")
			local Slot = Player:GetAttribute("SelectedSlot") or Data and Data:GetAttribute("SelectedSlot") or 1
			local Current = Character:FindFirstChildOfClass("Tool")
			if Slot == State.Slot and Character:GetAttribute("meditating") ~= true and Self:Character() == Character and State.Tool and State.Tool.Parent and (not Current or Current.Name == "Meditation Mat") then
				pcall(Humanoid.EquipTool, Humanoid, State.Tool)
			end
		end
		if not Success and not Self.Dead and Self.Flags.Meditate and not State.Cancelled then
			Self.MeditationFault = tostring(Failure)
			Self.Status = "Auto Meditate · " .. Self.MeditationFault
		end
		Self.MeditationState = nil
		if Session.Owner == Self then
			Session.Owner = nil
		end
	end)
end

function Suite.StopMerchant(Self)
	Self.MerchantRevision = (Self.MerchantRevision or 0) + 1
	Self.MerchantOffer = nil
	Self.MerchantRefresh = true
	Self.NextMerchant = 0
	if Self.MerchantGui then
		Self.MerchantGui.Enabled = false
		Self.MerchantMarker.Enabled = false
		Self.MerchantMarker.Adornee = nil
	end
	if Self.MerchantAnchor then
		Self.MerchantAnchor:Destroy()
		Self.MerchantAnchor = nil
	end
end

function Suite.UpdateMerchant(Self)
	if Self.Dead or not Self.Flags.Merchant then
		return
	end
	local Now = os.clock()
	if Now < (Self.NextMerchant or 0) then
		return
	end
	Self.NextMerchant = Now + 1
	if not Self.MerchantGui then
		local Library = Self.Library
		Self.MerchantGui = Library:Create("ScreenGui", {Name = "BeyondNenMerchant", Parent = Self.Gui.Parent, DisplayOrder = 1000001, ResetOnSpawn = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets, ZIndexBehavior = Enum.ZIndexBehavior.Sibling})
		local Panel = Library:Create("Frame", {Name = "Indicator", Parent = Self.MerchantGui, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.new(0.9, 0, 0, 138), BackgroundColor3 = Color3.fromRGB(18, 21, 29), BackgroundTransparency = 0.08, BorderSizePixel = 0})
		Library:Create("UISizeConstraint", {Parent = Panel, MaxSize = Vector2.new(380, 138)})
		Library:Create("UICorner", {Parent = Panel, CornerRadius = UDim.new(0, 9)})
		Library:Create("UIStroke", {Parent = Panel, Color = Color3.fromRGB(123, 95, 175), Transparency = 0.3})
		Library:Create("TextLabel", {Name = "Title", Parent = Panel, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 18), BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Color3.fromRGB(195, 181, 222), Text = "BLACK MERCHANT", AutoLocalize = false})
		Self.MerchantLabel = Library:Create("TextLabel", {Name = "Availability", Parent = Panel, Position = UDim2.fromOffset(12, 29), Size = UDim2.new(1, -24, 0, 24), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 19, Text = "CHECKING", AutoLocalize = false})
		Self.MerchantDetail = Library:Create("TextLabel", {Name = "Details", Parent = Panel, Position = UDim2.fromOffset(12, 57), Size = UDim2.new(1, -24, 0, 74), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Color3.fromRGB(218, 222, 233), TextWrapped = true, AutoLocalize = false})
		Self.MerchantMarker = Library:Create("BillboardGui", {Name = "BlackMerchantWaypoint", Parent = Self.MerchantGui, Size = UDim2.fromOffset(210, 48), StudsOffsetWorldSpace = Vector3.new(0, 5, 0), AlwaysOnTop = true, Enabled = false})
		Self.MerchantMarkerLabel = Library:Create("TextLabel", {Parent = Self.MerchantMarker, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.fromRGB(200, 166, 255), TextStrokeTransparency = 0.25, AutoLocalize = false})
	end
	Self.MerchantGui.Enabled = true
	if not Self.MerchantService then
		local Packages = ReplicatedStorage:FindFirstChild("Packages")
		local Index = Packages and Packages:FindFirstChild("_Index")
		local Package = Index and Index:FindFirstChild("sleitnick_knit@1.7.0")
		local Knit = Package and Package:FindFirstChild("knit")
		local Services = Knit and Knit:FindFirstChild("Services")
		Self.MerchantService = Services and Services:FindFirstChild("BlackMerchantService")
	end
	local Service = Self.MerchantService
	if Service then
		local RF = Service:FindFirstChild("RF")
		local Remote = RF and RF:FindFirstChild("GetOffer")
		if Remote and Remote:IsA("RemoteFunction") and not Self.MerchantQuery and (Self.MerchantRefresh or Now - (Self.MerchantLastQuery or -math.huge) >= 30) and Now - (Self.MerchantLastQuery or -math.huge) >= 5 then
			Self.MerchantQuery = true
			Self.MerchantRefresh = false
			Self.MerchantLastQuery = Now
			local Revision = Self.MerchantRevision or 0
			task.spawn(function()
				local Success, Offer = pcall(Remote.InvokeServer, Remote)
				Self.MerchantQuery = nil
				if not Self.Dead and Self.Flags.Merchant and Revision == (Self.MerchantRevision or 0) then
					if Success and type(Offer) == "table" and (Offer.ok == true or Offer.closed == true) then
						Self.MerchantOffer = {Open = Offer.ok == true and Offer.closed ~= true, At = os.clock()}
					else
						Self.MerchantOffer = nil
					end
					Self.NextMerchant = 0
				end
			end)
		end
	end
	local Position = workspace:GetAttribute("BlackMerchantPosition")
	if typeof(Position) ~= "Vector3" or Position.X ~= Position.X or Position.Y ~= Position.Y or Position.Z ~= Position.Z or math.max(math.abs(Position.X), math.abs(Position.Y), math.abs(Position.Z)) == math.huge then
		Position = nil
		local World = workspace:FindFirstChild("World")
		local Store = World and World:FindFirstChild("MerchantStore")
		local Merchant = Store and Store:FindFirstChild("Black Merchant")
		local Root = Merchant and Merchant:IsA("Model") and (Merchant:FindFirstChild("HumanoidRootPart") or Merchant.PrimaryPart)
		if Root and Root:IsA("BasePart") then
			Position = Root.Position
		end
	end
	local Offer = Self.MerchantOffer
	local Confirmed = Offer and Now - Offer.At < 45
	local Status = Confirmed and (Offer.Open and "AVAILABLE" or "CLOSED") or (Position and "LOCATION FOUND" or "UNCONFIRMED")
	Self.MerchantLabel.Text = Status
	Self.MerchantLabel.TextColor3 = Confirmed and (Offer.Open and Color3.fromRGB(107, 231, 159) or Color3.fromRGB(244, 157, 126)) or Color3.fromRGB(224, 200, 135)
	local Detail = Position and string.format("X %.0f / Y %.0f / Z %.0f", Position.X, Position.Y, Position.Z) or "Location not replicated or loaded"
	if Position then
		if not Self.MerchantAnchor then
			Self.MerchantAnchor = Instance.new("Part")
			Self.MerchantAnchor.Name = "BeyondNenMerchantAnchor"
			Self.MerchantAnchor.Anchored = true
			Self.MerchantAnchor.CanCollide = false
			Self.MerchantAnchor.CanTouch = false
			Self.MerchantAnchor.CanQuery = false
			Self.MerchantAnchor.CastShadow = false
			Self.MerchantAnchor.Transparency = 1
			Self.MerchantAnchor.Size = Vector3.new(1, 1, 1)
			Self.MerchantAnchor.Parent = workspace
		end
		Self.MerchantAnchor.Position = Position
		Self.MerchantMarker.Adornee = Self.MerchantAnchor
		local Character = Player.Character
		local Root = Character and Character:FindFirstChild("HumanoidRootPart")
		local Distance = Root and string.format("%.0f studs", (Root.Position - Position).Magnitude) or ""
		Self.MerchantMarkerLabel.Text = "Black Merchant\n" .. Distance
		if Distance ~= "" then
			Detail ..= " · " .. Distance
		end
	else
		Self.MerchantMarker.Adornee = nil
		if Self.MerchantAnchor then
			Self.MerchantAnchor:Destroy()
			Self.MerchantAnchor = nil
		end
	end
	Self.MerchantMarker.Enabled = Position ~= nil
	local Restock = workspace:GetAttribute("BlackMerchantRestockAt")
	if type(Restock) == "number" and Restock == Restock and math.abs(Restock) < math.huge then
		local Remaining = math.max(0, math.ceil(Restock - workspace:GetServerTimeNow()))
		Detail ..= Remaining > 0 and string.format("\nNext restock %02d:%02d", math.floor(Remaining / 60), Remaining % 60) or "\nRestock update pending"
	else
		Detail ..= "\nRestock time unavailable"
	end
	if not Confirmed then
		Detail ..= "\nAvailability not confirmed"
	end
	Self.MerchantDetail.Text = Detail
end

do
	local function Changed()
		Suite.MerchantRevision = (Suite.MerchantRevision or 0) + 1
		Suite.MerchantOffer = nil
		Suite.MerchantRefresh = true
		Suite.NextMerchant = 0
	end
	for _, Attribute in {"BlackMerchantPosition", "BlackMerchantRestockAt"} do
		table.insert(Suite.Connections, workspace:GetAttributeChangedSignal(Attribute):Connect(Changed))
	end
	table.insert(Suite.Connections, RunService.Heartbeat:Connect(function()
		if not Suite.Library or not Suite.Flags.Merchant or os.clock() < (Suite.NextMerchant or 0) then
			return
		end
		if Suite.MerchantService and not Suite.MerchantOfferConnection then
			local RE = Suite.MerchantService:FindFirstChild("RE")
			local Event = RE and RE:FindFirstChild("OfferChanged")
			if Event and Event:IsA("RemoteEvent") then
				Suite.MerchantOfferConnection = Event.OnClientEvent:Connect(Changed)
				table.insert(Suite.Connections, Suite.MerchantOfferConnection)
			end
		end
		Suite:UpdateMerchant()
	end))
end


local Ui = {QuestIds = {}, QuestLabels = {}, Controls = {}}
do
	local Loaded, Library = pcall(function()
		local Source = Environment.BeyondNenWallySource
		if type(Source) ~= "string" then
			local Parts = {}
			for Index = 1, 4 do
				Parts[Index] = game:HttpGet("https://raw.githubusercontent.com/theneutral0ne/wally-modified/305b055f1e18f140d82a8debe509c99d31423805/wally-modified-parts/part" .. Index .. ".lua")
				if Suite.Dead then
					return
				end
			end
			Source = table.concat(Parts, "\n")
			local Count
			Source, Count = Source:gsub("(\n%s*)(UserInputService%.[%w]+:Connect%b())", "%1table.insert(Library.InternalConnections, %2)")
			assert(Count == 4, "Wally input cleanup points changed")
			Source, Count = Source:gsub("Library%.GlobalToggleConnection = UserInputService%.InputBegan:Connect%(function%(Key, Gpe%)", "Library.NativeToggleInput = function(Key, Gpe)", 1)
			assert(Count == 1, "Wally UI shortcut handler changed")
			Source, Count = Source:gsub("end%);%s*table%.insert%(Library%.InternalConnections, Library%.GlobalToggleConnection%);", "end;\nLibrary.GlobalToggleConnection = UserInputService.InputBegan:Connect(Library.NativeToggleInput);\ntable.insert(Library.InternalConnections, Library.GlobalToggleConnection);", 1)
			assert(Count == 1, "Wally UI shortcut connection changed")
			Source = Source:gsub("if Key.KeyCode == Enum.KeyCode.RightControl then", "if Key.KeyCode == Enum.KeyCode.RightControl or Key.KeyCode == Enum.KeyCode.RightShift then", 1)
			Source = Source:gsub("if %(not Gpe%) then", "if not Gpe and not UserInputService:GetFocusedTextBox() then", 1)
		end
		local Chunk, Failure = loadstring(Source, "BeyondNenWally")
		assert(Chunk, Failure)
		Environment.BeyondNenWallySource = Source
		return Chunk()
	end)
	if Suite.Dead then
		return Suite
	end
	if not Loaded then
		Suite:Destroy()
		error("Wally UI failed to load: " .. tostring(Library), 0)
	end
	Suite.Library = Library
	local Built, Failure = pcall(function()
		local Window = Library:CreateWindow("Beyond Nen", {itemspacing = 2, persistwindow = false, usehiddengui = true, togglestyle = "checkmark"})
		Suite.Controls = Ui.Controls
		Suite.Gui = Library.RootGui
		Suite.Gui.Name = "BeyondNenSuite"
		Suite.Gui.ResetOnSpawn = false
		Suite.Gui.DisplayOrder = 1000000
		Suite.Gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
		local Main = Window:Tab("Main")
		local Misc = Window:Tab("Misc")
		Main:Section("Combat")
		for _, Entry in {{"Aura", "NPC kill aura", Main}, {"Pvp", "Player kill aura", Main}, {"Farm", "Quest autofarm", Main}, {"Boss", "Boss farm", Main}, {"Ore", "Ore autofarm", Main}, {"Chest", "Auto Chest", Misc}, {"Meditate", "Auto Meditate", Misc}} do
			local Key, Label, Tab = table.unpack(Entry)
			if Key == "Farm" then
				Main:Section("Quest and boss farming")
			elseif Key == "Ore" then
				Main:Section("Mining")
			end
			Ui.Controls[Key] = Tab:Toggle(Label, {location = Suite.Flags, flag = Key, default = Suite.Flags[Key]}, function()
				Suite.Epoch += 1
				if Key == "Meditate" then
					Suite:StopMeditation()
					Suite.MeditationFault = nil
					Suite.FarmTarget = nil
					Suite:StopMovement()
				end
				if Key == "Chest" then
					Suite:StopChest()
					Suite.ChestFault = nil
					table.clear(Suite.ChestSeen)
					table.clear(Suite.ChestUnconfirmed)
					Suite.FarmTarget = nil
					Suite:StopMovement()
				end
				if Key == "Farm" or Key == "Boss" then
					if not Suite.Flags.Farm and not Suite.Flags.Boss then
						Suite.QuestWeapon = nil
					end
					Suite:RememberQuestWeapon()
				end
				if Key == "Boss" then
					Suite.BossTarget, Suite.BossFocus = nil, nil
					table.clear(Suite.BossVisits)
					Suite.NextBossStream = 0
				end
				if Key == "Ore" or not Suite.Flags.Ore and (Key == "Boss" or Key == "Farm" and not (Suite.BossTarget or Suite.BossFocus)) then
					Suite.FarmTarget = nil
					Suite.CompletionWait = nil
					if Key == "Ore" then
						Suite.OreTarget = nil
						Suite.OreAttemptAt = nil
						Suite:StopMining()
					end
					Suite:StopMovement()
				end
			end)
			if Key == "Pvp" then
				Ui.Controls.Range = Main:Slider("Attack range", {location = Suite, flag = "Range", min = 1, max = 100, default = Suite.Range, precise = true, decimals = 0, step = 1}, function()
					Suite.SaveAt = os.clock() + 0.75
				end)
				Ui.Controls.AutoRoll = Main:Toggle("Auto roll Crazy Slots", {location = Suite, flag = "AutoRoll", default = Suite.AutoRoll}, function()
					Suite.NextRoll = 0
					Suite.SaveAt = os.clock() + 0.75
				end)
				Ui.Controls.AutoRoll:SetVisible(false)
			elseif Key == "Farm" then
				Ui.Controls.Quest = Main:Dropdown("Quest", {flag = "QuestChoice", list = {"Automatic"}}, function(Value)
					local Id = Ui.QuestIds[Value] or "Automatic"
					if Suite.SelectedQuest ~= Id then
						Suite.SelectedQuest = Id
						Suite.Epoch += 1
						Suite.QuestId = nil
						Suite.SpawnTarget = nil
						Suite.CompletionWait = nil
						Suite.RepeatAwait = nil
						if not Suite.Flags.Ore and not (Suite.Flags.Boss and (Suite.BossTarget or Suite.BossFocus)) then
							Suite:HoldPosition()
						end
						Suite.NextQuest = math.max(Suite.NextQuest, os.clock() + 0.25)
						Suite.SaveAt = os.clock() + 0.75
					end
				end)
			elseif Key == "Boss" then
				Ui.Controls.Depth = Main:Slider("Farm depth / boss height", {location = Suite, flag = "Depth", min = 1, max = 50, default = Suite.Depth, precise = true, decimals = 1, step = 0.5}, function()
					Suite.SaveAt = os.clock() + 0.75
				end)
			elseif Key == "Ore" then
				Ui.Controls.OreChoice = Main:MultiSelectList("Ores", {flag = "OreChoice", list = Suite.OreOptions, default = Suite.SelectedOres, sort = false, maxVisibleRows = 5}, function(Value)
					local Selected, Count = {}, 0
					for _, Name in Suite.OreOptions do
						if Value[Name] == true then
							Selected[Name] = true
							Count += 1
						end
					end
					if Selected["All ores"] then
						if Suite.SelectedOres["All ores"] and Count > 1 and Count < #Suite.OreOptions then
							Selected["All ores"] = nil
						else
							Selected = {["All ores"] = true}
						end
					end
					Ui.Controls.OreChoice:Clear(false)
					Ui.Controls.OreChoice:SetMany(Selected, true, false)
					local Changed = false
					for _, Name in Suite.OreOptions do
						if Selected[Name] ~= Suite.SelectedOres[Name] then
							Changed = true
							break
						end
					end
					if not Changed then
						return
					end
					Suite.SelectedOres = Selected
					local Ore = Suite.OreTarget or Suite.MiningSession.Ore
					if Ore and not (Selected["All ores"] or Selected[Ore.Name]) then
						Suite.OreTarget = nil
						Suite.OreAttemptAt = nil
						Suite:StopMining()
						if Suite.Flags.Ore then
							Suite:HoldPosition()
						end
					end
					Suite.OreSite = nil
					table.clear(Suite.OreVisits)
					Suite.SaveAt = os.clock() + 0.75
				end)
			end
		end
		Ui.Controls.Merchant = Misc:Toggle("Black Merchant locator", {location = Suite.Flags, flag = "Merchant", default = false}, function()
			if Suite.Flags.Merchant then
				Suite.NextMerchant = 0
				Suite.MerchantRefresh = true
				Suite:UpdateMerchant()
			else
				Suite:StopMerchant()
			end
		end)
		Ui.Status = Main:Label("Waiting for native systems", {height = 80, textSize = 11})
		Ui.SettingsStatus = Misc:Label(Suite.SettingsStatus, {height = 44, textSize = 11})
		Misc:Label("Range, depth, quest, ore and auto-roll settings save. Farms and auras start off on rejoin.", {height = 56, textSize = 11})
		Ui.Controls.Unload = Misc:Button("Unload", function()
			Suite:Destroy()
		end)
		local Launcher = Library:Create("TextButton", {Name = "Launcher", Parent = Suite.Gui, Text = "BN", Size = UDim2.fromOffset(48, 44), Position = UDim2.new(1, -12, 0, 12), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = Library.Options.btncolor, TextColor3 = Library.Options.textcolor, Font = Library.Options.font, TextSize = Library.Options.fontsize})
		table.insert(Suite.Connections, Launcher.Activated:Connect(function()
			Library.NativeToggleInput({KeyCode = Enum.KeyCode.RightControl}, false)
		end))
		local Touch, Slider, Drag, Start, Origin
		local function Slide(Input)
			local Track = Slider.Root:FindFirstChild("Container", true)
			local Ratio = math.clamp((Input.Position.X - Track.AbsolutePosition.X - 42) / math.max(1, Track.AbsoluteSize.X - 42), 0, 1)
			Slider:Set(Slider == Ui.Controls.Range and 1 + 99 * Ratio or 1 + 49 * Ratio)
		end
		for _, Control in {Ui.Controls.Range, Ui.Controls.Depth} do
			table.insert(Suite.Connections, Control.Root.InputBegan:Connect(function(Input)
				if Input.UserInputType == Enum.UserInputType.Touch then
					Touch, Slider = Input, Control
					Slide(Input)
				end
			end))
		end
		table.insert(Suite.Connections, Window.object.InputBegan:Connect(function(Input)
			if Input.UserInputType == Enum.UserInputType.Touch then
				Drag, Start, Origin = Input, Input.Position, Window.object.Position
			end
		end))
		table.insert(Suite.Connections, UserInputService.InputChanged:Connect(function(Input)
			if Input == Touch then
				Slide(Input)
			elseif Input == Drag then
				local Offset = Input.Position - Start
				Window:SetPosition(Origin.X.Offset + Offset.X, Origin.Y.Offset + Offset.Y)
			end
		end))
		table.insert(Suite.Connections, UserInputService.InputEnded:Connect(function(Input)
			if Input == Touch then
				Touch, Slider = nil, nil
			end
			if Input == Drag then
				Drag = nil
			end
		end))
		table.insert(Suite.Connections, UserInputService.WindowFocusReleased:Connect(function()
			Touch, Slider, Drag = nil, nil, nil
		end))
		Window:Center()
	end)
	if not Built then
		Suite:Destroy()
		error("Wally UI setup failed: " .. tostring(Failure), 0)
	end
end


table.insert(Suite.Connections, Player.OnTeleport:Connect(function(State)
	if State == Enum.TeleportState.Started then
		Suite:SaveSettings()
	end
end))
table.insert(Suite.Connections, Player.CharacterRemoving:Connect(function()
	Suite.Epoch += 1
	Suite:StopChest()
	Suite:StopMeditation()
	Suite.NextRoll, Suite.RollUntil = nil, nil
	Suite:StopMining()
	Suite.OreTarget = nil
	Suite.BeforeMining = nil
	Suite.OreCharacter = nil
	if Suite.ToolConnection then
		Suite.ToolConnection:Disconnect()
		Suite.ToolConnection = nil
	end
	Suite.ToolCharacter = nil
	Suite.ToolSwaps = nil
	Suite.SwapUntil = nil
	Suite.FarmTarget = nil
	Suite.BossTarget, Suite.BossFocus = nil, nil
	Suite:StopMovement()
end))
table.insert(Suite.Connections, RunService.PreSimulation:Connect(function()
	if not Suite.Goal or Suite.Flags.Chest or Suite.ChestState or Suite.Flags.Meditate or Suite.MeditationSession.Owner or not (Suite.Flags.Farm or Suite.Flags.Boss or Suite.Flags.Ore) then
		return
	end
	local Character, Root, Humanoid = Suite:Character()
	if not Character or Suite.MovingCharacter ~= Character then
		Suite:StopMovement()
		return
	end
	Humanoid.PlatformStand = true
	Humanoid.AutoRotate = false
	for Part in Suite.Parts do
		if Part.Parent then
			Part.CanCollide = false
		end
	end
	local TargetRoot = Suite.FarmTarget and Suite:Enemy(Suite.FarmTarget)
	if Suite.FarmTarget then
		local Weapon = Suite:EquippedWeapon(Character)
		if TargetRoot and Weapon then
			Suite.Goal, Suite.EffectiveDepth = Suite:CombatPosition(Suite.FarmTarget, Root)
			Suite.Facing = TargetRoot.Position
		else
			Suite:HoldPosition()
			TargetRoot = nil
		end
	end
	local Goal = Suite.Goal
	local Surface = Suite.Flags.Ore or Suite.Flags.Boss and (Suite.BossTarget or Suite.BossFocus) or TargetRoot and (Suite.FarmMode == "Above" or Suite.FarmMode == "Side") and Vector3.new(TargetRoot.Position.X - Root.Position.X, 0, TargetRoot.Position.Z - Root.Position.Z).Magnitude <= 12
	local Position = Goal
	if not Surface then
		local Height
		Position, Height = Suite:Underground(Goal, Suite.Facing.Y)
		if not Height then
			Position = Vector3.new(Goal.X, math.min(Goal.Y, Root.Position.Y), Goal.Z)
			if os.clock() >= Suite.NextStream then
				Suite.NextStream = os.clock() + 2
				task.spawn(function()
					pcall(Player.RequestStreamAroundAsync, Player, Suite.Facing, 2)
				end)
			end
		end
	end
	local Facing = (Suite.FarmTarget or Suite.Flags.Ore and Suite.OreTarget) and Suite.Facing or Vector3.new(Suite.Facing.X, Position.Y, Suite.Facing.Z)
	local Direction = Facing - Position
	local Up = Direction.Magnitude > 0.01 and math.abs(Direction.Unit.Y) > 0.98 and Vector3.new(0, 0, 1) or Vector3.yAxis
	local Frame = Direction.Magnitude > 0.01 and CFrame.lookAt(Position, Facing, Up) or Root.CFrame.Rotation + Position
	Root.CFrame = Frame
	Root.AssemblyLinearVelocity = Vector3.zero
	Root.AssemblyAngularVelocity = Vector3.zero
	Suite.Gyro.CFrame = Frame
end))
local NextUi = 0
local LastStatus, LastSettingsStatus
table.insert(Suite.Connections, RunService.Heartbeat:Connect(function()
	if os.clock() < NextUi then
		return
	end
	NextUi = os.clock() + 0.15
	if Ui.Controls.AutoRoll:GetVisible() ~= Suite.HasCrazySlots then
		Ui.Controls.AutoRoll:SetVisible(Suite.HasCrazySlots)
	end
	if Suite.SaveAt and os.clock() >= Suite.SaveAt then
		Suite:SaveSettings()
	end
	if Ui.OptionsSource ~= Suite.QuestOptions then
		Ui.OptionsSource = Suite.QuestOptions
		Ui.SelectedQuest = nil
		table.clear(Ui.QuestIds)
		table.clear(Ui.QuestLabels)
		local Labels = {}
		for _, Choice in Suite.QuestOptions do
			Ui.QuestIds[Choice.Label] = Choice.Id
			Ui.QuestLabels[Choice.Id] = Choice.Label
			table.insert(Labels, Choice.Label)
		end
		Ui.Controls.Quest:Refresh(Labels)
	end
	if Ui.SelectedQuest ~= Suite.SelectedQuest then
		Ui.SelectedQuest = Suite.SelectedQuest
		Ui.Controls.Quest:Set(Ui.QuestLabels[Suite.SelectedQuest] or Suite.SelectedQuest, false)
	end
	if Suite.RepeatAcceptedUntil then
		if os.clock() < Suite.RepeatAcceptedUntil and not next(Suite.Offers) then
			local PlayerGui = Player:FindFirstChild("PlayerGui")
			local Prompt = PlayerGui and PlayerGui:FindFirstChild("RepeatQuestPrompt")
			local Frame = Prompt and Prompt:FindFirstChild("RepeatQuestFrame")
			if Frame then
				Frame.Visible = false
			end
		else
			Suite.RepeatAcceptedUntil = nil
		end
	end
	local Status = Suite.Status .. "\n" .. Suite.CombatStatus
	if Suite.Flags.Chest or Suite.ChestState or Suite.ChestSession.Pending then
		Status ..= "\nOther automation paused for chests"
	elseif Suite.Flags.Meditate or Suite.MeditationSession.Owner then
		Status ..= "\nOther automation paused for meditation"
	elseif Suite.Flags.Ore and Suite.Flags.Farm then
		Status ..= "\nQuest farm paused during ore farming"
	end
	if not Suite.Flags.Chest and not Suite.ChestState and Suite.Flags.Boss and Suite.Flags.Farm and (Suite.BossTarget or Suite.BossFocus) and not Suite.Flags.Ore then
		Status ..= "\nQuest farm paused for the boss"
	end
	if not Suite.Flags.Chest and not Suite.ChestState and Suite.Flags.Ore and Suite.Flags.Boss then
		Status ..= "\nBoss farm paused during ore farming"
	end
	if not Suite.Flags.Chest and not Suite.ChestState and Suite.Flags.Pvp and (Suite.Flags.Ore or Suite.Flags.Farm or Suite.BossTarget or Suite.BossFocus) then
		Status ..= "\nPlayer aura paused during farming"
	end
	if Suite.MiningFailure and Suite.Flags.Ore then
		Status ..= "\n" .. Suite.MiningFailure
	end
	if Suite.FarmMode then
		Status ..= "\nPosition: " .. Suite.FarmMode
	end
	if Suite.LastDecisionAt and os.clock() - Suite.LastDecisionAt < 3 then
		Status ..= "\nServer: " .. Suite.LastDecision
	end
	if Status ~= LastStatus then
		LastStatus = Status
		Ui.Status:Refresh(Status)
	end
	if Suite.SettingsStatus ~= LastSettingsStatus then
		LastSettingsStatus = Suite.SettingsStatus
		Ui.SettingsStatus:Refresh(Suite.SettingsStatus)
	end
end))

task.spawn(function()
	if setthreadidentity then
		setthreadidentity(2)
	end
	local Loaded, Error = pcall(function()
		while not game:IsLoaded() and not Suite.Dead do
			task.wait(0.25)
		end
		if Suite.Dead then
			return
		end
		local Combat = ReplicatedStorage:WaitForChild("Combat", 30)
		local Packages = ReplicatedStorage:WaitForChild("Packages", 30)
		local Common = ReplicatedStorage:WaitForChild("Common", 30)
		local PlayerScripts = Player:WaitForChild("PlayerScripts", 30)
		local Client = PlayerScripts and PlayerScripts:WaitForChild("Client", 30)
		local Shared = ReplicatedStorage:WaitForChild("Shared", 30)
		assert(Combat and Packages and Common and Client and Shared, "Native game modules are not loaded")
		assert(ReplicatedStorage:WaitForChild("SecondaryShared", 30), "Combat dependencies are not loaded")
		Suite.Native.Moves = require(Combat.Moves)
		Suite.Native.Adapters = require(Combat.Adapters)
		Suite.Native.Npcs = require(ReplicatedStorage:WaitForChild("NpcDataLibrary", 30))
		local SitesLoaded, Sites = pcall(require, Shared.Data:FindFirstChild("MapBossPoints"))
		if SitesLoaded and type(Sites) == "table" then
			for _, Site in Sites do
				local Name = type(Site.Label) == "string" and Site.Label:gsub(" %b()$", "")
				local Definition = Name and Suite.Native.Npcs[Name]
				if Definition and Definition.Boss == true and typeof(Site.Position) == "Vector3" then
					Suite.BossSites[Name] = Site.Position
				end
			end
		end
		Suite.Native.Story = require(Shared.Data.StorylineBoardConfig)
		Suite.Native.Pickaxes = require(Shared.Data.Pickaxes)
		Suite.Native.MinesArea = require(Shared.Data.MinesArea)
		Suite.Native.ToolSwapGate = require(ReplicatedStorage.SecondaryShared.ToolSwapGate)
		Suite.Native.PvpProtection = require(Shared.PvpProtection)
		local Knit = require(Packages.knit)
		Suite.Native.QuestModules = Common:WaitForChild("QuestsHandlers", 30)
		Suite.Native.Data = require(Client.Controllers.DataController)
		Suite.Native.World = workspace:WaitForChild("World", 30)
		if Suite.Dead then
			return
		end
		assert(Suite.Native.World and Suite.Native.QuestModules, "Quest world is not loaded")
		local Map = Suite.Native.World:WaitForChild("Map", 30)
		if Suite.Dead then
			return
		end
		assert(Map, "Map geometry is not loaded")
		Suite.SightParams = RaycastParams.new()
		Suite.SightParams.FilterType = Enum.RaycastFilterType.Include
		Suite.SightParams.FilterDescendantsInstances = {Map, workspace.Terrain}
		Suite.SightParams.RespectCanCollide = true
		Suite.GroundParams = RaycastParams.new()
		Suite.GroundParams.FilterType = Enum.RaycastFilterType.Include
		Suite.GroundParams.FilterDescendantsInstances = {Map, workspace.Terrain}
		local Rooms = Suite.Native.World:FindFirstChild("Rooms")
		if Rooms then
			Suite.GroundParams:AddToFilter(Rooms)
		end
		Suite.GroundParams.IgnoreWater = true
		Suite.GroundParams.RespectCanCollide = true
		local function Track(Object)
			if Object.Parent and Object.Parent.Name == "Chests" and Object.Parent.Parent == Suite.Native.World then
				Suite.Chests[Object] = true
			end
			local Model = Object:IsA("Humanoid") and Object.Parent or Object
			if Model and Model:IsA("Model") and (Model:GetAttribute("NPC") == true or Model:GetAttribute("Monster") == true or Model:FindFirstChildOfClass("Humanoid")) then
				Suite.Enemies[Model] = true
			end
			Model = Object:IsA("Model") and Object or Object.Parent
			if Object:IsA("Model") and Object.Parent == workspace and not Suite.OreConnections[Object] then
				Suite.OreConnections[Object] = Object:GetAttributeChangedSignal("IsMaterial"):Connect(function()
					Track(Object)
				end)
			end
			if Model and Model:IsA("Model") and Model:GetAttribute("IsMaterial") == true then
				Suite.Ores[Model] = true
			end
			if Object:IsA("BasePart") and Object.Parent and Object.Parent.Name == "BossRespawnTimers" and Object.Parent.Parent == workspace then
				Suite.BossTimers[Object] = true
			end
		end
		table.insert(Suite.Connections, workspace.DescendantAdded:Connect(Track))
		table.insert(Suite.Connections, workspace.DescendantRemoving:Connect(function(Object)
			Suite.Chests[Object] = nil
			Suite.ChestSeen[Object] = nil
			Suite.BossTimers[Object] = nil
			if Object:IsA("Model") then
				local Chart = Suite.BossDamage[Object.Name]
				if Chart and Chart.Model == Object then
					Suite.BossDamage[Object.Name] = nil
				end
				Suite.Enemies[Object] = nil
				Suite.Ores[Object] = nil
				Suite.OreBlocked[Object] = nil
				if Suite.OreConnections[Object] then
					Suite.OreConnections[Object]:Disconnect()
					Suite.OreConnections[Object] = nil
				end
			end
		end))
		local Chests = Suite.Native.World:FindFirstChild("Chests")
		if Chests then
			for _, Chest in Chests:GetChildren() do
				Track(Chest)
			end
		end
		for _, Object in workspace:GetChildren() do
			Track(Object)
			if Object.Name == "Humanoids" then
				for _, Model in Object:GetChildren() do
					Track(Model)
				end
			end
		end
		local Timers = workspace:FindFirstChild("BossRespawnTimers")
		if Timers then
			for _, Timer in Timers:GetChildren() do
				Track(Timer)
			end
		end
		local Spawns = ReplicatedStorage:WaitForChild("NpcSpawnPoints", 20)
		if Suite.Dead then
			return
		end
		if Spawns then
			local function AddSpawn(Spawn)
				if Spawn:IsA("Vector3Value") then
					Suite.Spawns[Spawn.Name] = Suite.Spawns[Spawn.Name] or {}
					Suite.Spawns[Spawn.Name][Spawn] = true
				end
			end
			for _, Spawn in Spawns:GetChildren() do
				AddSpawn(Spawn)
			end
			table.insert(Suite.Connections, Spawns.ChildAdded:Connect(AddSpawn))
			table.insert(Suite.Connections, Spawns.ChildRemoved:Connect(function(Spawn)
				if Suite.Spawns[Spawn.Name] then
					Suite.Spawns[Spawn.Name][Spawn] = nil
				end
				Suite.Visits[Spawn] = nil
			end))
		end
		local Boards = Suite.Native.World:FindFirstChild("Quest Boards")
		if Boards then
			local function UpdatePaper(Paper)
				local Id = Paper:GetAttribute("Quest")
				local Model = Paper:FindFirstAncestorOfClass("Model")
				if type(Id) == "string" and Model and Model.Parent == Boards then
					local Board = Suite.Boards[Model.Name]
					if not Board then
						Board = {Position = Model:GetPivot().Position, Level = Model:GetAttribute("LevelRequirement") or 1, Quests = {}}
						Suite.Boards[Model.Name] = Board
					end
					if not Board.Quests[Id] then
						Board.Quests[Id] = true
						Suite.QuestOptionsDirty = true
					end
				end
			end
			for _, Paper in Boards:GetDescendants() do
				UpdatePaper(Paper)
			end
			table.insert(Suite.Connections, Boards.DescendantAdded:Connect(UpdatePaper))
		end
		while not Suite.Dead do
			local Success = pcall(function()
				Suite.Native.Quests = Knit.GetService("QuestsService")
				Suite.Native.StoryService = Knit.GetService("StorylineBoardService")
				Suite.Native.Material = Knit.GetService("MaterialService")
			end)
			if Success then
				break
			end
			task.wait(0.5)
		end
		if Suite.Dead then
			return
		end
		if Suite.Native.Quests.RepeatQuestOffer then
			table.insert(Suite.Connections, Suite.Native.Quests.RepeatQuestOffer:Connect(function(Id)
				if type(Id) == "string" then
					table.clear(Suite.Offers)
					Suite.Offers[Id] = os.clock()
					Suite.RepeatAcceptedUntil = nil
				end
			end))
		end
		local Net = ReplicatedStorage:WaitForChild("CombatNet", 30)
		if Suite.Dead then
			return
		end
		assert(Net, "Combat remotes are not loaded")
		Suite.Native.Attack = Net:WaitForChild("Attack", 30)
		Suite.Native.HitClaim = Net:WaitForChild("HitClaim", 30)
		if Suite.Dead then
			return
		end
		assert(Suite.Native.Attack and Suite.Native.HitClaim, "Attack remotes are not loaded")
		local Display = ReplicatedStorage.SecondaryShared:FindFirstChild("BossHealthDisplay")
		local Communicate = Display and Display:FindFirstChild("Communicate")
		if Communicate and Communicate:IsA("RemoteEvent") then
			table.insert(Suite.Connections, Communicate.OnClientEvent:Connect(function(Name, Action, Health, MaxHealth, Contributor, Percent)
				Suite:BossChart(Name, Action, Health, MaxHealth, Contributor, Percent)
			end))
		end
		table.insert(Suite.Connections, Net.Decision.OnClientEvent:Connect(function(Id, Accepted, Reason)
			if not Accepted then
				Suite.LastDecision = tostring(Reason or "Rejected")
				Suite.LastDecisionAt = os.clock()
			end
		end))
		Suite.Ready = true
		Suite.Status = "Ready"

	end)
	if not Loaded then
		Suite.Status = "Initialization failed: " .. tostring(Error)
		return
	end
	while not Suite.Dead do
		local Success, Error = pcall(Suite.Step, Suite)
		if not Success then
			Suite.Status = "Paused: " .. tostring(Error)
			Suite:HoldPosition()
		end
		if Suite.Dead then
			break
		end
		if Suite.Goal and not Suite.MovingCharacter then
			local Character, Root, Humanoid = Suite:Character()
			if Character then
				Suite.MovingCharacter = Character
				Suite.Humanoid = Humanoid
				Suite.PlatformStand = Humanoid.PlatformStand
				Suite.AutoRotate = Humanoid.AutoRotate
				local function AddPart(Part)
					if Part:IsA("BasePart") then
						Suite.Parts[Part] = Part.CanCollide
						Part.CanCollide = false
					end
				end
				for _, Part in Character:GetDescendants() do
					AddPart(Part)
				end
				Suite.PartConnection = Character.DescendantAdded:Connect(AddPart)
				Suite.Velocity = Instance.new("BodyVelocity")
				Suite.Velocity.Name = "BeyondNenFloat"
				Suite.Velocity.MaxForce = Vector3.new(9e9, 9e9, 9e9)
				Suite.Velocity.Velocity = Vector3.zero
				Suite.Velocity.Parent = Root
				Suite.Gyro = Instance.new("BodyGyro")
				Suite.Gyro.Name = "BeyondNenFacing"
				Suite.Gyro.P = 9e4
				Suite.Gyro.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
				Suite.Gyro.CFrame = Root.CFrame
				Suite.Gyro.Parent = Root
			end
		end
		task.wait((Suite.Flags.Aura or Suite.Flags.Pvp or Suite.Flags.Farm or Suite.Flags.Boss or Suite.Flags.Ore or Suite.Flags.Chest or Suite.Flags.Meditate or Suite.MeditationSession.Owner or Suite.ChestState) and 0.1 or 0.5)
	end
end)

task.spawn(function()
	if setthreadidentity then
		setthreadidentity(2)
	end
	while not Suite.Dead do
		local Success, Sent = pcall(Suite.AttackStep, Suite)
		if not Success then
			Suite.Attacking = false
			Suite.CombatStatus = "Attack error: " .. tostring(Sent)
		end
		if not Success or not Sent then
			task.wait(0.05)
		end
	end
end)
