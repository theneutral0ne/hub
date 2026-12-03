repeat task.wait() until game:IsLoaded()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local LocalPlayer = Players.LocalPlayer

while not LocalPlayer do
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LocalPlayer = Players.LocalPlayer
end

local Environment = getgenv and getgenv() or _G
local Slot = Environment.UniversalAimRuntime

if Slot and Slot.Current then
	Slot.Current.Unload()
end

if not Slot or Slot.HookVersion ~= 2 then
	local WallySource = Slot and Slot.WallySource
	if Slot then
		Slot.Current = nil
	end
	Slot = {HookVersion = 2, WallySource = WallySource}
	Environment.UniversalAimRuntime = Slot
end

assert(Drawing and Drawing.new, "This script requires Drawing support")

local Config = {
	Enabled = true,
	Method = "Silent",
	Activation = "RMB",
	Fov = 300,
	Distance = 5000,
	Smoothing = 0.2,
	HitChance = 100,
	HeadPriority = false,
	AutoFire = true,
	VisibleCheck = true,
	Sectioning = false,
	TeamCheck = true,
	Sticky = false,
	ShowFov = true,
	ShowLine = true,
	ShowBox = true,
	Highlights = false,
	HealthBars = false,
}

local State = {
	Running = true,
	Connections = {},
	Records = {},
	Drawings = {},
	Target = nil,
	Camera = workspace.CurrentCamera,
	Mouse = Vector2.zero,
	InputAllowed = false,
	Dirty = true,
	SearchAt = 0,
	SearchCursor = 1,
	SwitchAt = 0,
	FireAt = 0,
	ActiveTool = nil,
	UiInteracting = false,
	TouchSlider = nil,
	TouchDrag = nil,
	Focused = true,
	UiUntil = 0,
	ReleaseAt = 0,
	RenderName = "NeutralUniversalAim_" .. LocalPlayer.UserId,
}

local Raycast = workspace.Raycast
local Query = RaycastParams.new()
Query.FilterType = Enum.RaycastFilterType.Exclude
local Randomizer = Random.new()
local Window
local Gui
local OpenButton
local Controls = {}
local ValidateTarget

local function ClearTarget()
	State.Target = nil
	State.Dirty = true
	if State.Line then
		State.Line.Visible = false
	end
	if State.BoxLines then
		for _, Edge in State.BoxLines do
			Edge.Visible = false
		end
	end
end

local function ReleaseTool()
	local Tool = State.ActiveTool
	State.ActiveTool = nil
	if Tool and Tool.Parent then
		pcall(Tool.Deactivate, Tool)
	end
end

local function HideESP(Record)
	local ESP = Record.ESP
	if not ESP then
		return
	end
	if ESP.Highlight then
		ESP.Highlight.Enabled = false
	end
	if ESP.Background then
		ESP.Background.Visible = false
	end
	if ESP.Fill then
		ESP.Fill.Visible = false
	end
end

local function RemoveESP(Record)
	local ESP = Record.ESP
	if not ESP then
		return
	end
	if ESP.Highlight then
		ESP.Highlight:Destroy()
	end
	for _, Key in {"Background", "Fill"} do
		if ESP[Key] then
			pcall(function()
				ESP[Key]:Remove()
			end)
		end
	end
	Record.ESP = nil
end

function State.Unload()
	if not State.Running then
		return
	end
	State.Running = false
	ReleaseTool()
	if State.RenderBound then
		RunService:UnbindFromRenderStep(State.RenderName)
		State.RenderBound = false
	end
	if Slot.Current == State then
		Slot.Current = nil
	end
	for _, Connection in State.Connections do
		Connection:Disconnect()
	end
	for _, Record in State.Records do
		RemoveESP(Record)
		for _, Connection in Record.Connections do
			Connection:Disconnect()
		end
		for _, Connection in Record.CharacterConnections do
			Connection:Disconnect()
		end
		if Record.HealthConnection then
			Record.HealthConnection:Disconnect()
		end
	end
	for _, Object in State.Drawings do
		pcall(function()
			Object:Remove()
		end)
	end
	if State.Library then
		State.Library:Destroy()
	elseif Gui then
		Gui:Destroy()
	end
	State.Target = nil
	State.Redirect = nil
	table.clear(State.Records)
	table.clear(State.Connections)
	table.clear(State.Drawings)
end

Slot.Current = State

local function IsEligible(Record, AllowProtected)
	if not Record or Record.Player == LocalPlayer or Record.Player.Parent ~= Players then
		return false
	end
	local Character = Record.Character
	local Humanoid = Record.Humanoid
	if not Character or Character ~= Record.Player.Character or not Character.Parent or not Humanoid or Humanoid.Parent ~= Character or Humanoid.Health <= 0 then
		return false
	end
	if not AllowProtected and next(Record.ForceFields) then
		return false
	end
	if Config.TeamCheck and not LocalPlayer.Neutral and not Record.Player.Neutral and LocalPlayer.Team and Record.Player.Team == LocalPlayer.Team then
		return false
	end
	return true
end

local function GetScreenBounds(Record, Camera)
	local CameraFrame = Camera.CFrame
	local Minimum = Vector3.new(math.huge, math.huge, math.huge)
	local Maximum = Vector3.new(-math.huge, -math.huge, -math.huge)
	local Found = false
	for _, Part in Record.Parts do
		if Part.Parent ~= Record.Character or Part.Transparency >= 1 then
			continue
		end
		local Frame = CameraFrame:ToObjectSpace(Part.CFrame)
		local Half = Part.Size * 0.5
		local Right, Up, Look = Frame.RightVector, Frame.UpVector, Frame.LookVector
		local Extent = Vector3.new(
			math.abs(Right.X) * Half.X + math.abs(Up.X) * Half.Y + math.abs(Look.X) * Half.Z,
			math.abs(Right.Y) * Half.X + math.abs(Up.Y) * Half.Y + math.abs(Look.Y) * Half.Z,
			math.abs(Right.Z) * Half.X + math.abs(Up.Z) * Half.Y + math.abs(Look.Z) * Half.Z
		)
		Minimum = Minimum:Min(Frame.Position - Extent)
		Maximum = Maximum:Max(Frame.Position + Extent)
		Found = true
	end
	if not Found or Maximum.Z >= -0.05 then
		return nil
	end
	local Left, Top, Right, Bottom = math.huge, math.huge, -math.huge, -math.huge
	for Index = 0, 7 do
		local Point = Vector3.new(
			Index % 2 == 0 and Minimum.X or Maximum.X,
			math.floor(Index / 2) % 2 == 0 and Minimum.Y or Maximum.Y,
			Index < 4 and Minimum.Z or Maximum.Z
		)
		local Screen = Camera:WorldToViewportPoint(CameraFrame:PointToWorldSpace(Point))
		Left = math.min(Left, Screen.X)
		Top = math.min(Top, Screen.Y)
		Right = math.max(Right, Screen.X)
		Bottom = math.max(Bottom, Screen.Y)
	end
	local Viewport = Camera.ViewportSize
	if Right <= 0 or Left >= Viewport.X or Bottom <= 0 or Top >= Viewport.Y then
		return nil
	end
	Top = math.clamp(Top, 0, Viewport.Y)
	Bottom = math.clamp(Bottom, 0, Viewport.Y)
	if Bottom - Top < 3 then
		return nil
	end
	local X = Left >= 7 and Left - 7 or Right + 2
	return math.clamp(math.floor(X), 0, math.max(Viewport.X - 5, 0)), math.floor(Top), math.ceil(Bottom)
end

local function UpdateESP(Camera)
	if not Config.Highlights and not Config.HealthBars then
		if State.ESPActive then
			for _, Record in State.Records do
				RemoveESP(Record)
			end
			State.ESPActive = false
		end
		return
	end
	State.ESPActive = true
	for _, Record in State.Records do
		local ESP = Record.ESP
		if ESP and not Config.Highlights and ESP.Highlight then
			ESP.Highlight:Destroy()
			ESP.Highlight = nil
		end
		if ESP and not Config.HealthBars then
			for _, Key in {"Background", "Fill"} do
				if ESP[Key] then
					ESP[Key]:Remove()
					ESP[Key] = nil
				end
			end
		end
		local Root = Record.Root
		if not Camera or not IsEligible(Record, true) or not Root or Root.Parent ~= Record.Character or (Root.Position - Camera.CFrame.Position).Magnitude > Config.Distance then
			HideESP(Record)
			continue
		end
		ESP = ESP or {}
		Record.ESP = ESP
		if Config.Highlights then
			if not ESP.Highlight or ESP.Highlight.Parent ~= Record.Character then
				if ESP.Highlight then
					ESP.Highlight:Destroy()
				end
				local Highlight = Instance.new("Highlight")
				Highlight.Name = "NeutralPlayerHighlight"
				Highlight.Adornee = Record.Character
				Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				Highlight.FillColor = Color3.fromRGB(54, 211, 219)
				Highlight.OutlineColor = Color3.fromRGB(235, 245, 255)
				Highlight.FillTransparency = 0.75
				Highlight.OutlineTransparency = 0.15
				Highlight.Parent = Record.Character
				ESP.Highlight = Highlight
			end
			ESP.Highlight.Enabled = true
		end
		if not Config.HealthBars then
			continue
		end
		local Health = Record.Humanoid.Health
		local Maximum = Record.Humanoid.MaxHealth
		local X, Top, Bottom = GetScreenBounds(Record, Camera)
		if not X or Maximum <= 0 or Maximum ~= Maximum or Maximum == math.huge or Health ~= Health then
			if ESP.Background then
				ESP.Background.Visible = false
				ESP.Fill.Visible = false
			end
			continue
		end
		if not ESP.Background then
			ESP.Background = Drawing.new("Square")
			ESP.Background.Filled = true
			ESP.Background.Color = Color3.new(0, 0, 0)
			ESP.Background.Transparency = 0.65
			ESP.Background.ZIndex = 1
			ESP.Fill = Drawing.new("Square")
			ESP.Fill.Filled = true
			ESP.Fill.Transparency = 0.9
			ESP.Fill.ZIndex = 2
		end
		local Ratio = math.clamp(Health / Maximum, 0, 1)
		local Height = Bottom - Top
		local Filled = math.clamp((Height - 2) * Ratio, 0, Height - 2)
		ESP.Background.Position = Vector2.new(X, Top)
		ESP.Background.Size = Vector2.new(5, Height)
		ESP.Background.Visible = true
		ESP.Fill.Position = Vector2.new(X + 1, Bottom - 1 - Filled)
		ESP.Fill.Size = Vector2.new(3, Filled)
		ESP.Fill.Color = Color3.fromHSV(Ratio / 3, 1, 1)
		ESP.Fill.Visible = Filled > 0
	end
end

local function LockHeld()
	return Config.Activation == "Always" or Config.Activation == "E" and UserInputService.IsKeyDown(UserInputService, Enum.KeyCode.E) or Config.Activation == "RMB" and UserInputService.IsMouseButtonPressed(UserInputService, Enum.UserInputType.MouseButton2)
end

local function ProjectPoint(Point, MousePosition)
	local Screen, OnScreen = State.Camera.WorldToViewportPoint(State.Camera, Point)
	if not OnScreen or Screen.Z <= 0 then
		return nil
	end
	local Offset = Vector2.new(Screen.X, Screen.Y) - (MousePosition or State.Mouse)
	local Distance = Offset.Dot(Offset, Offset)
	if Distance > Config.Fov * Config.Fov then
		return nil
	end
	return Distance, Vector2.new(Screen.X, Screen.Y)
end

ValidateTarget = function(MousePosition)
	local Target = State.Target
	if not Target then
		return nil
	end
	if not Config.Enabled or not State.Camera or not IsEligible(Target.Record) or Target.Part.Parent ~= Target.Record.Character then
		ClearTarget()
		return nil
	end
	local Point = Target.Part.CFrame.PointToWorldSpace(Target.Part.CFrame, Target.Point)
	local Distance, Screen = ProjectPoint(Point, MousePosition)
	if not Distance or (Point - State.Camera.CFrame.Position).Magnitude > Config.Distance then
		ClearTarget()
		return nil
	end
	return Target, Point, Distance, Screen
end

local function IsClear(Origin, Point, Character, Params)
	local Direction = Point - Origin
	if Direction.Magnitude <= 0.001 then
		return false
	end
	local Result = Raycast(workspace, Origin, Direction + Direction.Unit * 0.05, Params or Query)
	return Result == nil or Result.Instance.IsDescendantOf(Result.Instance, Character)
end

local function IsBetter(Candidate, Current, Margin)
	if not Current then
		return true
	end
	if Config.HeadPriority and Candidate.Head ~= Current.Head then
		return Candidate.Head
	end
	return math.sqrt(Candidate.Distance) + Margin < math.sqrt(Current.Distance)
end

local SampleOffsets = {
	Vector3.zero,
	Vector3.new(-1, -1, -1), Vector3.new(1, -1, -1),
	Vector3.new(-1, 1, -1), Vector3.new(1, 1, -1),
	Vector3.new(-1, -1, 1), Vector3.new(1, -1, 1),
	Vector3.new(-1, 1, 1), Vector3.new(1, 1, 1),
	Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0),
	Vector3.new(0, 1, 0), Vector3.new(0, -1, 0),
	Vector3.new(0, 0, 1), Vector3.new(0, 0, -1),
}

local function EvaluatePart(Record, Part, Budget)
	local Samples = {}
	local Count = Config.Sectioning and #SampleOffsets or 1
	local HalfSize = Part.Size * 0.45
	for Index = 1, Count do
		local Point = HalfSize * SampleOffsets[Index]
		local WorldPoint = Part.CFrame:PointToWorldSpace(Point)
		local Distance = ProjectPoint(WorldPoint)
		if Distance then
			Samples[#Samples + 1] = {Point = Point, WorldPoint = WorldPoint, Distance = Distance}
		end
	end
	table.sort(Samples, function(A, B)
		return A.Distance < B.Distance
	end)
	for _, Sample in Samples do
		if Config.VisibleCheck then
			if Budget.Left <= 0 or os.clock() > Budget.Deadline then
				return nil
			end
			Budget.Left -= 1
			if not IsClear(State.Camera.CFrame.Position, Sample.WorldPoint, Record.Character) then
				continue
			end
		end
		return {Record = Record, Part = Part, Point = Sample.Point, Distance = Sample.Distance, Head = Part.Name == "Head", CheckedAt = os.clock()}
	end
	return nil
end

local function Search()
	State.Dirty = false
	local Now = os.clock()
	State.SearchAt = Now
	local Current = State.Target
	local Origin = State.Camera.CFrame.Position
	if Current then
		if not IsEligible(Current.Record) or Current.Part.Parent ~= Current.Record.Character or (Current.Part.Position - Origin).Magnitude > Config.Distance then
			Current = nil
		else
			local Point = Current.Part.CFrame:PointToWorldSpace(Current.Point)
			local Distance = ProjectPoint(Point)
			if not Distance or Config.VisibleCheck and not IsClear(Origin, Point, Current.Record.Character) then
				Current = nil
			else
				Current.Distance = Distance
				Current.CheckedAt = Now
			end
		end
	end
	local Candidates = {}
	local StickyRecord = Current and Config.Sticky and LockHeld() and Current.Record
	local Viewport = State.Camera.ViewportSize
	local ProjectionScale = Viewport.Y / (2 * math.tan(math.rad(State.Camera.FieldOfView) * 0.5))
	for _, Record in State.Records do
		if not IsEligible(Record) or StickyRecord and Record ~= StickyRecord then
			continue
		end
		for _, Part in Record.Parts do
			if Part.Parent ~= Record.Character or Current and Part == Current.Part then
				continue
			end
			local Delta = Part.Position - Origin
			if Delta:Dot(Delta) > Config.Distance * Config.Distance then
				continue
			end
			local Screen = State.Camera:WorldToViewportPoint(Part.Position)
			if Screen.Z <= 0 then
				continue
			end
			local Radius = Part.Size.Magnitude * ProjectionScale / math.max(Screen.Z, 0.01)
			local Offset = Vector2.new(Screen.X, Screen.Y) - State.Mouse
			local Distance = Offset:Dot(Offset)
			if Distance <= (Config.Fov + Radius) ^ 2 then
				Candidates[#Candidates + 1] = {Record = Record, Part = Part, Head = Part.Name == "Head", Distance = Distance}
			end
		end
	end
	table.sort(Candidates, function(A, B)
		if Config.HeadPriority and A.Head ~= B.Head then
			return A.Head
		end
		if A.Distance ~= B.Distance then
			return A.Distance < B.Distance
		end
		return A.Record.Player.UserId < B.Record.Player.UserId
	end)
	local Budget = {Left = 80, Deadline = os.clock() + 0.002}
	local Best = Current
	local Count = #Candidates
	local Start = Count > 0 and (State.SearchCursor - 1) % Count + 1 or 1
	for Offset = 0, Count - 1 do
		if Budget.Left <= 0 or os.clock() > Budget.Deadline then
			break
		end
		local Index = (Start + Offset - 1) % Count + 1
		local Candidate = Candidates[Index]
		local Result = EvaluatePart(Candidate.Record, Candidate.Part, Budget)
		State.SearchCursor = Index % Count + 1
		if Result and IsBetter(Result, Best, 0) then
			Best = Result
		end
	end
	if Best and Current and Best.Part ~= Current.Part then
		local PreferredHead = Config.HeadPriority and Best.Head and not Current.Head
		if not PreferredHead and (Now - State.SwitchAt < 0.15 or not IsBetter(Best, Current, 10)) then
			Best = Current
		end
	end
	if Best and (not State.Target or Best.Part ~= State.Target.Part) then
		State.SwitchAt = Now
	end
	State.Target = Best
end

local function WatchCharacter(Record, Character)
	RemoveESP(Record)
	for _, Connection in Record.CharacterConnections do
		Connection:Disconnect()
	end
	table.clear(Record.CharacterConnections)
	if Record.HealthConnection then
		Record.HealthConnection:Disconnect()
		Record.HealthConnection = nil
	end
	Record.Character = Character
	Record.Humanoid = nil
	Record.ForceFields = {}
	Record.Parts = {}
	if State.Target and State.Target.Record == Record then
		ClearTarget()
	end
	State.Dirty = true
	if not Character then
		return
	end
	for _, Child in Character:GetDescendants() do
		if Child:IsA("ForceField") then
			Record.ForceFields[Child] = true
		end
	end
	local function Refresh()
		local Parts = {}
		local Root
		for _, Child in Character:GetChildren() do
			if Child:IsA("BasePart") then
				if Child.Name == "HumanoidRootPart" then
					Root = Child
				else
					Parts[#Parts + 1] = Child
				end
			end
		end
		if #Parts == 0 and Root then
			Parts[1] = Root
		end
		Record.Parts = Parts
		Record.Root = Root or Parts[1]
		local Humanoid = Character:FindFirstChildOfClass("Humanoid")
		if Humanoid ~= Record.Humanoid then
			if Record.HealthConnection then
				Record.HealthConnection:Disconnect()
			end
			Record.Humanoid = Humanoid
			Record.HealthConnection = Humanoid and Humanoid.HealthChanged:Connect(function(Health)
				if Health <= 0 then
					HideESP(Record)
					if State.Target and State.Target.Record == Record then
						ClearTarget()
					end
				end
			end)
		end
		State.Dirty = true
	end
	Record.CharacterConnections[#Record.CharacterConnections + 1] = Character.ChildAdded:Connect(Refresh)
	Record.CharacterConnections[#Record.CharacterConnections + 1] = Character.ChildRemoved:Connect(Refresh)
	Record.CharacterConnections[#Record.CharacterConnections + 1] = Character.DescendantAdded:Connect(function(Child)
		if Child:IsA("ForceField") then
			Record.ForceFields[Child] = true
			State.Dirty = true
		end
	end)
	Record.CharacterConnections[#Record.CharacterConnections + 1] = Character.DescendantRemoving:Connect(function(Child)
		if Record.ForceFields[Child] then
			Record.ForceFields[Child] = nil
			State.Dirty = true
		end
	end)
	Refresh()
end
local function AddPlayer(Player)
	if State.Records[Player] then
		return
	end
	local Record = {Player = Player, Connections = {}, CharacterConnections = {}, Parts = {}}
	State.Records[Player] = Record
	Record.Connections[#Record.Connections + 1] = Player.CharacterAdded:Connect(function(Character)
		WatchCharacter(Record, Character)
	end)
	Record.Connections[#Record.Connections + 1] = Player.CharacterRemoving:Connect(function()
		WatchCharacter(Record, nil)
	end)
	for _, Property in {"Team", "Neutral"} do
		Record.Connections[#Record.Connections + 1] = Player:GetPropertyChangedSignal(Property):Connect(function()
			State.Dirty = true
		end)
	end
	WatchCharacter(Record, Player.Character)
end

local function IsOverUi(MousePosition)
	if not Gui or not Gui.Parent then
		return false
	end
	local Point = MousePosition - GuiService:GetGuiInset()
	local Objects = {OpenButton}
	if State.Library.Toggled then
		Objects[#Objects + 1] = Window.object
		for _, Control in {Controls.Method, Controls.Activation} do
			local Popup = Control.Root:FindFirstChild("DropContainer", true)
			if Popup then
				Objects[#Objects + 1] = Popup
			end
		end
	end
	for _, Object in Objects do
		local Ancestor = Object
		local Visible = true
		while Ancestor and Ancestor ~= Gui do
			if Ancestor:IsA("GuiObject") and not Ancestor.Visible then
				Visible = false
				break
			end
			Ancestor = Ancestor.Parent
		end
		if Visible and Point.X >= Object.AbsolutePosition.X and Point.X <= Object.AbsolutePosition.X + Object.AbsoluteSize.X and Point.Y >= Object.AbsolutePosition.Y and Point.Y <= Object.AbsolutePosition.Y + Object.AbsoluteSize.Y then
			return true
		end
	end
	return false
end

local Success, Failure = xpcall(function()
	local Source = Slot.WallySource
	if type(Source) ~= "string" then
		local Parts = {}
		for Index = 1, 4 do
			Parts[Index] = game:HttpGet("https://raw.githubusercontent.com/theneutral0ne/wally-modified/305b055f1e18f140d82a8debe509c99d31423805/wally-modified-parts/part" .. Index .. ".lua")
			if not State.Running then
				return
			end
		end
		Source = table.concat(Parts, "\n")
		local Count
		Source, Count = Source:gsub("(\n%s*)(UserInputService%.[%w]+:Connect%b())", "%1table.insert(Library.InternalConnections, %2)")
		assert(Count == 4, "Wally input cleanup points changed")
		Source, Count = Source:gsub("(Input = UserInputService.InputBegan:Connect%b())", "%1\n                table.insert(Library.InternalConnections, Input);")
		assert(Count == 1, "Wally dropdown cleanup point changed")
		Source, Count = Source:gsub("Library%.GlobalToggleConnection = UserInputService%.InputBegan:Connect%(function%(Key, Gpe%)", "Library.NativeToggleInput = function(Key, Gpe)", 1)
		assert(Count == 1, "Wally UI shortcut handler changed")
		Source, Count = Source:gsub("end%);%s*table%.insert%(Library%.InternalConnections, Library%.GlobalToggleConnection%);", "end;\nLibrary.GlobalToggleConnection = UserInputService.InputBegan:Connect(Library.NativeToggleInput);\ntable.insert(Library.InternalConnections, Library.GlobalToggleConnection);", 1)
		assert(Count == 1, "Wally UI shortcut connection changed")
		Source, Count = Source:gsub("if Key.KeyCode == Enum.KeyCode.RightControl then", "if Key.KeyCode == Enum.KeyCode.RightControl or Key.KeyCode == Enum.KeyCode.RightShift then", 1)
		assert(Count == 1, "Wally shortcut key binding changed")
		Source, Count = Source:gsub("if %(not Gpe%) then", "if not Gpe and not UserInputService:GetFocusedTextBox() then", 1)
		assert(Count == 1, "Wally shortcut input guard changed")
	end
	local Chunk, Failure = loadstring(Source, "NeutralUniversalWally")
	assert(Chunk, Failure)
	Slot.WallySource = Source
	local Library = Chunk()
	if not State.Running then
		Library:Destroy()
		return
	end
	State.Library = Library
	Window = Library:CreateWindow("Universal Aim", {itemspacing = 2, persistwindow = false, usehiddengui = true, togglestyle = "checkmark", underlinecolor = "rainbow"})
	Gui = Library.RootGui
	Gui.Name = "UniversalAim"
	Gui.DisplayOrder = 10000
	Gui.ResetOnSpawn = false
	Gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	local Aim = Window:Tab("Aim")
	local Tuning = Window:Tab("Tuning")
	local Visuals = Window:Tab("Visuals")
	local ESP = Window:Tab("ESP")
	local function Changed()
		State.Dirty = true
		if not Config.Enabled then
			ClearTarget()
			ReleaseTool()
		else
			ValidateTarget(UserInputService:GetMouseLocation())
		end
	end
	Aim:Section("Aim")
	Controls.Enabled = Aim:Toggle("Enabled", {location = Config, flag = "Enabled", default = Config.Enabled}, Changed)
	Controls.Method = Aim:Dropdown("Method", {location = Config, flag = "Method", list = {"Silent", "Camera", "Both"}}, Changed)
	Controls.Activation = Aim:Dropdown("Activation", {location = Config, flag = "Activation", list = {"RMB", "E", "Always"}}, Changed)
	Aim:Section("Targeting")
	for _, Entry in {{"Head priority", "HeadPriority"}, {"Visibility check", "VisibleCheck"}, {"Sticky target", "Sticky"}} do
		Controls[Entry[2]] = Aim:Toggle(Entry[1], {location = Config, flag = Entry[2], default = Config[Entry[2]]}, Changed)
	end
	Tuning:Section("Ranges and timing")
	local function SlideTouch(Input)
		local Slider = State.TouchSlider
		local Track = Slider.Control.Root:FindFirstChild("Container", true)
		local Inset = Track.ValueLabel.Size.X.Offset + 2
		local Ratio = math.clamp((Input.Position.X - Track.AbsolutePosition.X - Inset) / math.max(1, Track.AbsoluteSize.X - Inset), 0, 1)
		Slider.Control:Set(Slider.Min + (Slider.Max - Slider.Min) * Ratio)
	end
	for _, Entry in {{"FOV radius", "Fov", 50, 600, 1, 0}, {"Maximum range", "Distance", 50, 5000, 50, 0}, {"Camera smoothing", "Smoothing", 0.01, 1, 0.01, 2}, {"Redirect chance", "HitChance", 0, 100, 1, 0}} do
		local Control = Tuning:Slider(Entry[1], {location = Config, flag = Entry[2], min = Entry[3], max = Entry[4], default = Config[Entry[2]], precise = true, step = Entry[5], decimals = Entry[6]}, Changed)
		Controls[Entry[2]] = Control
		State.Connections[#State.Connections + 1] = Control.Root.InputBegan:Connect(function(Input)
			if Input.UserInputType == Enum.UserInputType.Touch then
				State.TouchSlider = {Input = Input, Control = Control, Min = Entry[3], Max = Entry[4]}
				State.UiInteracting = true
				SlideTouch(Input)
			end
		end)
	end
	Controls.AutoFire = Tuning:Toggle("Auto fire", {location = Config, flag = "AutoFire", default = Config.AutoFire}, Changed)
	Visuals:Section("Targeting")
	for _, Entry in {{"Team check", "TeamCheck"}, {"Partial-body samples", "Sectioning"}} do
		Controls[Entry[2]] = Visuals:Toggle(Entry[1], {location = Config, flag = Entry[2], default = Config[Entry[2]]}, Changed)
	end
	Visuals:Section("Drawings")
	for _, Entry in {{"FOV circle", "ShowFov"}, {"Target line", "ShowLine"}, {"Target box", "ShowBox"}} do
		Controls[Entry[2]] = Visuals:Toggle(Entry[1], {location = Config, flag = Entry[2], default = Config[Entry[2]]}, Changed)
	end
	Visuals:Button("Unload", State.Unload)
	ESP:Section("Player ESP")
	Controls.Highlights = ESP:Toggle("Player highlights", {location = Config, flag = "Highlights", default = Config.Highlights}, Changed)
	Controls.HealthBars = ESP:Toggle("Health bars", {location = Config, flag = "HealthBars", default = Config.HealthBars}, Changed)
	OpenButton = Library:Create("TextButton", {Name = "Launcher", Parent = Gui, Text = "Aim", Size = UDim2.fromOffset(48, 32), Position = UDim2.new(1, -12, 0, 12), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = Library.Options.btncolor, TextColor3 = Library.Options.textcolor, Font = Library.Options.font, TextSize = Library.Options.fontsize})
	State.Connections[#State.Connections + 1] = OpenButton.Activated:Connect(function()
		State.UiUntil = os.clock() + 0.15
		Library.NativeToggleInput({KeyCode = Enum.KeyCode.RightControl}, false)
	end)
	State.Connections[#State.Connections + 1] = Window.object.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.Touch and not State.TouchSlider then
			State.TouchDrag = {Input = Input, Start = Input.Position, Origin = Window.object.Position}
		end
	end)
	State.Connections[#State.Connections + 1] = UserInputService.InputBegan:Connect(function(Input, Processed)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 or Input.UserInputType == Enum.UserInputType.Touch then
			local Position = Input.UserInputType == Enum.UserInputType.Touch and Vector2.new(Input.Position.X, Input.Position.Y) or UserInputService:GetMouseLocation()
			if IsOverUi(Position) then
				State.UiInteracting = true
				State.UiUntil = os.clock() + 0.15
				ReleaseTool()
			end
		elseif not Processed and not UserInputService:GetFocusedTextBox() and (Input.KeyCode == Enum.KeyCode.RightShift or Input.KeyCode == Enum.KeyCode.RightControl) then
			State.UiUntil = os.clock() + 0.15
		end
	end)
	State.Connections[#State.Connections + 1] = UserInputService.InputChanged:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseMovement then
			State.Mouse = UserInputService:GetMouseLocation()
			if State.Circle then
				State.Circle.Position = State.Mouse
			end
			ValidateTarget(State.Mouse)
		end
		local Slider = State.TouchSlider
		if Slider and Input == Slider.Input then
			SlideTouch(Input)
		elseif State.TouchDrag and Input == State.TouchDrag.Input then
			local Offset = Input.Position - State.TouchDrag.Start
			Window:SetPosition(State.TouchDrag.Origin.X.Offset + Offset.X, State.TouchDrag.Origin.Y.Offset + Offset.Y)
		end
	end)
	State.Connections[#State.Connections + 1] = UserInputService.InputEnded:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 or Input.UserInputType == Enum.UserInputType.Touch then
			State.UiInteracting = false
		end
		if State.TouchSlider and Input == State.TouchSlider.Input then
			State.TouchSlider = nil
		end
		if State.TouchDrag and Input == State.TouchDrag.Input then
			State.TouchDrag = nil
		end
	end)
	State.Connections[#State.Connections + 1] = UserInputService.WindowFocusReleased:Connect(function()
		State.Focused = false
		State.InputAllowed = false
		State.UiInteracting = false
		State.TouchSlider = nil
		State.TouchDrag = nil
		ReleaseTool()
	end)
	State.Connections[#State.Connections + 1] = UserInputService.WindowFocused:Connect(function()
		State.Focused = true
	end)
	Window:SetPosition(20, 0)
	for _, Player in Players:GetPlayers() do
		AddPlayer(Player)
	end
	State.Connections[#State.Connections + 1] = Players.PlayerAdded:Connect(AddPlayer)
	State.Connections[#State.Connections + 1] = Players.PlayerRemoving:Connect(function(Player)
		local Record = State.Records[Player]
		if not Record then
			return
		end
		WatchCharacter(Record, nil)
		for _, Connection in Record.Connections do
			Connection:Disconnect()
		end
		State.Records[Player] = nil
		State.Dirty = true
	end)
	local Circle = Drawing.new("Circle")
	Circle.NumSides = 64
	Circle.Thickness = 1
	Circle.Filled = false
	Circle.Transparency = 1
	Circle.Color = Color3.fromRGB(54, 211, 219)
	State.Drawings[#State.Drawings + 1] = Circle
	State.Circle = Circle
	local Line = Drawing.new("Line")
	Line.Thickness = 1
	Line.Transparency = 1
	Line.Color = Circle.Color
	State.Drawings[#State.Drawings + 1] = Line
	State.Line = Line
	local BoxLines = {}
	State.BoxLines = BoxLines
	for Index = 1, 12 do
		local Edge = Drawing.new("Line")
		Edge.Thickness = 1
		Edge.Transparency = 0.8
		Edge.Color = Color3.fromRGB(255, 192, 83)
		BoxLines[Index] = Edge
		State.Drawings[#State.Drawings + 1] = Edge
	end
	local Corners = {Vector3.new(-1,-1,-1), Vector3.new(1,-1,-1), Vector3.new(1,1,-1), Vector3.new(-1,1,-1), Vector3.new(-1,-1,1), Vector3.new(1,-1,1), Vector3.new(1,1,1), Vector3.new(-1,1,1)}
	local Edges = {{1,2},{2,3},{3,4},{4,1},{5,6},{6,7},{7,8},{8,5},{1,5},{2,6},{3,7},{4,8}}
	local function UpdateCamera()
		State.Camera = workspace.CurrentCamera
		State.InputAllowed = false
		ClearTarget()
		local Ignored = {}
		if LocalPlayer.Character then
			Ignored[#Ignored + 1] = LocalPlayer.Character
		end
		if State.Camera then
			Ignored[#Ignored + 1] = State.Camera
		end
		Query.FilterDescendantsInstances = Ignored
	end
	State.Connections[#State.Connections + 1] = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(UpdateCamera)
	State.Connections[#State.Connections + 1] = LocalPlayer.CharacterAdded:Connect(UpdateCamera)
	State.Connections[#State.Connections + 1] = LocalPlayer.CharacterRemoving:Connect(function()
		ClearTarget()
		ReleaseTool()
		State.InputAllowed = false
	end)
	UpdateCamera()
	State.Connections[#State.Connections + 1] = RunService.Heartbeat:Connect(function()
		if not State.Running or not Config.Enabled or not State.Camera or not State.InputAllowed then
			return
		end
		if State.Dirty or os.clock() - State.SearchAt >= 1 / 30 then
			Search()
		end
	end)
	local Projected = {}
	local VisibleCorners = {}
	RunService:BindToRenderStep(State.RenderName, Enum.RenderPriority.Camera.Value + 1, function(DeltaTime)
		local Camera = State.Camera
		State.Mouse = UserInputService:GetMouseLocation()
		local LocalRecord = State.Records[LocalPlayer]
		local Alive = LocalRecord and LocalRecord.Character == LocalPlayer.Character and LocalRecord.Humanoid and LocalRecord.Humanoid.Health > 0
		local OverUi = IsOverUi(State.Mouse)
		State.InputAllowed = Config.Enabled and Camera ~= nil and Alive == true and State.Focused and os.clock() >= State.UiUntil and not GuiService.MenuIsOpen and not UserInputService:GetFocusedTextBox() and not OverUi and not State.UiInteracting and not State.TouchSlider and not State.TouchDrag
		Circle.Visible = Config.Enabled and Config.ShowFov and Camera ~= nil
		Circle.Position = State.Mouse
		Circle.Radius = Config.Fov
		Line.Visible = false
		for _, Edge in BoxLines do
			Edge.Visible = false
		end
		if State.ActiveTool and os.clock() >= State.ReleaseAt then
			ReleaseTool()
		end
		local Target, Point, Distance, Screen = ValidateTarget(State.Mouse)
		local Active = Target and State.InputAllowed and LockHeld() and os.clock() - Target.CheckedAt < 0.12
		if Active and Config.Method ~= "Silent" then
			local Alpha = 1 - (1 - Config.Smoothing) ^ (DeltaTime * 60)
			Camera.CFrame = Camera.CFrame:Lerp(CFrame.lookAt(Camera.CFrame.Position, Point), Alpha)
			Target, Point, Distance, Screen = ValidateTarget(State.Mouse)
		end
		UpdateESP(Camera)
		if not Camera or not Alive or not Target then
			ReleaseTool()
			return
		end
		if Config.ShowLine and Distance <= Config.Fov * Config.Fov then
			Line.From = State.Mouse
			Line.To = Screen
			Line.Visible = true
		end
		if Config.ShowBox then
			for Index, Corner in Corners do
				local Position, Visible = Camera:WorldToViewportPoint(Target.Part.CFrame:PointToWorldSpace(Target.Part.Size * Corner * 0.5))
				Projected[Index] = Vector2.new(Position.X, Position.Y)
				VisibleCorners[Index] = Visible and Position.Z > 0
			end
			for Index, Pair in Edges do
				local Edge = BoxLines[Index]
				if VisibleCorners[Pair[1]] and VisibleCorners[Pair[2]] then
					Edge.From = Projected[Pair[1]]
					Edge.To = Projected[Pair[2]]
					Edge.Visible = true
				end
			end
		end
		local Tool = Active and Config.AutoFire and LocalRecord.Character:FindFirstChildOfClass("Tool")
		if not Tool or not Tool.Enabled then
			ReleaseTool()
			return
		end
		if State.ActiveTool ~= Tool then
			ReleaseTool()
		end
		if os.clock() - State.FireAt >= 0.1 then
			State.FireAt = os.clock()
			if not Config.VisibleCheck or IsClear(Camera.CFrame.Position, Point, Target.Record.Character) then
				State.ActiveTool = Tool
				State.ReleaseAt = os.clock() + 0.03
				Tool:Activate()
			end
		end
	end)
	State.RenderBound = true
end, debug.traceback)

if not Success then
	State.Unload()
	error(Failure, 0)
end

if not State.Running then
	return
end

local function FiniteVector(Value)
	return typeof(Value) == "Vector3" and Value.X == Value.X and Value.Y == Value.Y and Value.Z == Value.Z and math.abs(Value.X) < math.huge and math.abs(Value.Y) < math.huge and math.abs(Value.Z) < math.huge
end

function State.Redirect(Method, Origin, Direction, Params)
	if not State.Running or not State.Target or not Config.Enabled or not State.Camera or not State.InputAllowed or Config.Method == "Camera" or Config.HitChance <= 0 then
		return nil
	end
	if not FiniteVector(Origin) or not FiniteVector(Direction) then
		return nil
	end
	local Length = Direction.Magnitude
	if Length < 20 or not LockHeld() then
		return nil
	end
	local LocalRecord = State.Records[LocalPlayer]
	if not LocalRecord or LocalRecord.Character ~= LocalPlayer.Character or not LocalRecord.Humanoid or LocalRecord.Humanoid.Health <= 0 then
		return nil
	end
	local MousePosition = UserInputService.GetMouseLocation(UserInputService)
	local Target, Point = ValidateTarget(MousePosition)
	if not Target or os.clock() - Target.CheckedAt > 0.12 then
		return nil
	end
	local NearCamera = (Origin - State.Camera.CFrame.Position).Magnitude <= 16
	local NearCharacter = LocalRecord.Root and (Origin - LocalRecord.Root.Position).Magnitude <= 12
	local MouseDirection = State.Camera.ViewportPointToRay(State.Camera, MousePosition.X, MousePosition.Y).Direction
	if not NearCamera and not NearCharacter or Direction.Dot(Direction, MouseDirection) / Length < 0.85 then
		return nil
	end
	local Delta = Point - Origin
	if Delta.Magnitude <= 0.001 or Delta.Magnitude > Length or Delta.Magnitude > Config.Distance then
		return nil
	end
	if Config.HitChance < 100 and Randomizer.NextNumber(Randomizer, 0, 100) >= Config.HitChance then
		return nil
	end
	if Config.VisibleCheck then
		if Method == "Raycast" then
			if Params ~= nil and typeof(Params) ~= "RaycastParams" then
				return nil
			end
			local Result = Raycast(workspace, Origin, Delta + Delta.Unit * 0.05, Params)
			if not Result or not Result.Instance.IsDescendantOf(Result.Instance, Target.Record.Character) then
				return nil
			end
		end
	end
	return Delta.Unit * Length, Target.Record.Character, Delta.Magnitude, Config.VisibleCheck
end

if not Slot.HookInstalled and hookmetamethod and getnamecallmethod then
	local Previous
	local CheckCaller = checkcaller
	local GetMethod = getnamecallmethod
	local SetMethod = setnamecallmethod
	local Native = {
		Raycast = Raycast,
		FindPartOnRay = workspace.FindPartOnRay,
		FindPartOnRayWithIgnoreList = workspace.FindPartOnRayWithIgnoreList,
		FindPartOnRayWithWhitelist = workspace.FindPartOnRayWithWhitelist,
	}
	local function Forward(Method, Self, ...)
		if GetMethod() ~= Method then
			if SetMethod then
				pcall(SetMethod, Method)
			end
			if GetMethod() ~= Method then
				return Native[Method](Self, ...)
			end
		end
		return Previous(Self, ...)
	end
	local Callback = function(Self, ...)
		local Method = GetMethod()
		local Current = Slot.Current
		if not Current or not Current.Running or Self ~= workspace or CheckCaller and CheckCaller() then
			return Previous(Self, ...)
		end
		if not Native[Method] then
			return Previous(Self, ...)
		end
		local Origin, Direction, Params = ...
		if Method ~= "Raycast" then
			if typeof(Origin) ~= "Ray" then
				return Previous(Self, ...)
			end
			Params = Direction
			Origin, Direction = Origin.Origin, Origin.Direction
		end
		if not Current.Redirect then
			return Previous(Self, ...)
		end
		local Valid, Redirect, Character, Distance, CheckVisibility = pcall(Current.Redirect, Method, Origin, Direction, Params)
		if not Valid or not Redirect then
			if not Valid and not Current.HookError then
				Current.HookError = tostring(Redirect)
				warn("Silent aim ray skipped: " .. Current.HookError)
			end
			return Forward(Method, Self, ...)
		end
		local Args = table.pack(...)
		if Method == "Raycast" then
			Args[2] = Redirect
		else
			if CheckVisibility then
				Args[1] = Ray.new(Origin, Redirect.Unit * (Distance + 0.05))
				local Found, Part = pcall(Native[Method], workspace, table.unpack(Args, 1, Args.n))
				if not Found or not Part or not Part.IsDescendantOf(Part, Character) then
					return Forward(Method, Self, ...)
				end
			end
			Args[1] = Ray.new(Origin, Redirect)
		end
		return Forward(Method, Self, table.unpack(Args, 1, Args.n))
	end
	local Installed, Result = pcall(hookmetamethod, game, "__namecall", newcclosure and newcclosure(Callback) or Callback)
	if Installed and type(Result) == "function" then
		Previous = Result
		Slot.HookInstalled = true
	else
		warn("Silent aim hook unavailable: " .. tostring(Result))
	end
end

if not Slot.HookInstalled then
	warn("Silent aim requires hookmetamethod and getnamecallmethod; camera aim remains available")
end
