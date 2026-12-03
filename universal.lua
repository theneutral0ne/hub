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

if not Slot then
	Slot = {}
	Environment.UniversalAimRuntime = Slot
end

if Slot.Current then
	Slot.Current.Unload()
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
	Slider = nil,
	Drag = nil,
	Focused = true,
	UiUntil = 0,
	ReleaseAt = 0,
	PlayerPage = 1,
	RenderName = "NeutralUniversalAim_" .. LocalPlayer.UserId,
}

local Raycast = workspace.Raycast
local Query = RaycastParams.new()
Query.FilterType = Enum.RaycastFilterType.Exclude
local Randomizer = Random.new()
local Window
local Gui
local OpenButton
local PlayerPanel
local Controls = {}
local RefreshPlayers
local ValidateTarget
local PageLabel
local Palette = {
	Control = Color3.fromRGB(35, 40, 60),
	Text = Color3.fromRGB(239, 244, 255),
	Blue = Color3.fromRGB(80, 160, 255),
	Cyan = Color3.fromRGB(54, 211, 219),
	Green = Color3.fromRGB(79, 213, 146),
	Purple = Color3.fromRGB(175, 126, 255),
	Amber = Color3.fromRGB(255, 192, 83),
	Red = Color3.fromRGB(246, 110, 132),
}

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
	if State.CameraConnection then
		State.CameraConnection:Disconnect()
	end
	for _, Record in State.Records do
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
	if Gui then
		Gui:Destroy()
	end
	State.Target = nil
	State.Redirect = nil
	table.clear(State.Records)
	table.clear(State.Connections)
	table.clear(State.Drawings)
end

Slot.Current = State

local function IsEligible(Record)
	if not Record or Record.Player == LocalPlayer or Record.Whitelist or Record.Player.Parent ~= Players then
		return false
	end
	local Character = Record.Character
	local Humanoid = Record.Humanoid
	if not Character or Character ~= Record.Player.Character or not Character.Parent or not Humanoid or Humanoid.Parent ~= Character or Humanoid.Health <= 0 then
		return false
	end
	if next(Record.ForceFields) then
		return false
	end
	if Config.TeamCheck and not LocalPlayer.Neutral and not Record.Player.Neutral and LocalPlayer.Team and Record.Player.Team == LocalPlayer.Team then
		return false
	end
	return true
end

local function LockHeld()
	return Config.Activation == "Always" or Config.Activation == "E" and UserInputService:IsKeyDown(Enum.KeyCode.E) or Config.Activation == "RMB" and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
end

local function ProjectPoint(Point, MousePosition)
	local Screen, OnScreen = State.Camera:WorldToViewportPoint(Point)
	if not OnScreen or Screen.Z <= 0 then
		return nil
	end
	local Offset = Vector2.new(Screen.X, Screen.Y) - (MousePosition or State.Mouse)
	local Distance = Offset:Dot(Offset)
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
	local Point = Target.Part.CFrame:PointToWorldSpace(Target.Point)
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
	return Result == nil or Result.Instance:IsDescendantOf(Character)
end

local function IsBetter(Candidate, Current, Margin)
	if not Current then
		return true
	end
	if Candidate.Record.Priority ~= Current.Record.Priority then
		return Candidate.Record.Priority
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
		if A.Record.Priority ~= B.Record.Priority then
			return A.Record.Priority
		end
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
		local HigherPriority = Best.Record.Priority and not Current.Record.Priority
		local PreferredHead = Best.Record.Priority == Current.Record.Priority and Config.HeadPriority and Best.Head and not Current.Head
		if not HigherPriority and not PreferredHead and (Now - State.SwitchAt < 0.15 or not IsBetter(Best, Current, 10)) then
			Best = Current
		end
	end
	if Best and (not State.Target or Best.Part ~= State.Target.Part) then
		State.SwitchAt = Now
	end
	State.Target = Best
end

local function WatchCharacter(Record, Character)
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
				if Health <= 0 and State.Target and State.Target.Record == Record then
					ClearTarget()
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

local function Create(Class, Properties, Parent)
	local Object = Instance.new(Class)
	for Key, Value in Properties do
		Object[Key] = Value
	end
	Object.Parent = Parent
	return Object
end

local function Button(Text, Parent, Accent)
	Accent = Accent or Palette.Blue
	local Object = Create("TextButton", {
		Size = UDim2.new(1, 0, 0.145, 0),
		BackgroundColor3 = Accent:Lerp(Palette.Control, 0.82),
		BorderSizePixel = 0,
		TextColor3 = Palette.Text,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		Text = Text,
		AutoButtonColor = true,
	}, Parent)
	Create("UICorner", {CornerRadius = UDim.new(0, 6)}, Object)
	Create("UIStroke", {Color = Accent, Transparency = 0.6, Thickness = 1}, Object)
	Create("Frame", {
		Size = UDim2.new(0, 3, 0.6, 0),
		Position = UDim2.new(0, 0, 0.2, 0),
		BackgroundColor3 = Accent,
		BorderSizePixel = 0,
	}, Object)
	Object.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 or Input.UserInputType == Enum.UserInputType.Touch then
			State.UiUntil = os.clock() + 0.15
		end
	end)
	return Object
end

local function AddToggle(Text, Key, Parent, Accent)
	local Object = Button("", Parent, Accent)
	Object.Name = Key
	local function Refresh()
		Object.Text = Text .. ": " .. (Config[Key] and "ON" or "OFF")
		Object.BackgroundColor3 = Accent:Lerp(Palette.Control, Config[Key] and 0.48 or 0.9)
	end
	Object.Activated:Connect(function()
		Config[Key] = not Config[Key]
		State.Dirty = true
		if Key == "Enabled" then
			ClearTarget()
			ReleaseTool()
		end
		if State.Target then
			ValidateTarget(UserInputService:GetMouseLocation())
		end
		Refresh()
	end)
	Refresh()
	Controls[Key] = Refresh
end

local function AddSlider(Text, Key, Minimum, Maximum, Step, Format, Parent, Accent)
	local Row = Create("Frame", {
		Name = Key .. "Slider",
		Size = UDim2.new(1, 0, 0.23, 0),
		BackgroundTransparency = 1,
	}, Parent)
	local Label = Create("TextLabel", {
		Name = "Value",
		Size = UDim2.new(1, 0, 0.43, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = Palette.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, Row)
	local Bar = Create("TextButton", {
		Name = "Input",
		Size = UDim2.new(1, 0, 0.5, 0),
		Position = UDim2.fromScale(0, 0.48),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
	}, Row)
	local Track = Create("Frame", {
		Size = UDim2.new(1, -12, 0, 6),
		Position = UDim2.new(0, 6, 0.5, -3),
		BorderSizePixel = 0,
		BackgroundColor3 = Accent:Lerp(Palette.Control, 0.83),
	}, Bar)
	local Fill = Create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BorderSizePixel = 0,
		BackgroundColor3 = Accent,
	}, Track)
	local Knob = Create("Frame", {
		Size = UDim2.fromOffset(12, 12),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		BorderSizePixel = 0,
		BackgroundColor3 = Palette.Text,
	}, Track)
	Create("UICorner", {CornerRadius = UDim.new(1, 0)}, Knob)
	local function Set(Position)
		if Track.AbsoluteSize.X <= 0 then
			return
		end
		local Ratio = math.clamp((Position.X - Track.AbsolutePosition.X) / Track.AbsoluteSize.X, 0, 1)
		Config[Key] = math.clamp(math.floor((Minimum + (Maximum - Minimum) * Ratio) / Step + 0.5) * Step, Minimum, Maximum)
		Controls[Key]()
		State.Dirty = true
		if State.Target then
			ValidateTarget(UserInputService:GetMouseLocation())
		end
	end
	Controls[Key] = function()
		local Ratio = (Config[Key] - Minimum) / (Maximum - Minimum)
		Label.Text = Text .. ": " .. string.format(Format, Config[Key])
		Fill.Size = UDim2.fromScale(Ratio, 1)
		Knob.Position = UDim2.fromScale(Ratio, 0.5)
	end
	Bar.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 or Input.UserInputType == Enum.UserInputType.Touch then
			State.Slider = {Input = Input, Set = Set}
			Set(Input.Position)
		end
	end)
	Controls[Key]()
end

RefreshPlayers = function()
	local Rows = {}
	for _, Record in State.Records do
		if Record.Row then
			Rows[#Rows + 1] = Record
		end
	end
	table.sort(Rows, function(A, B)
		return A.Player.Name:lower() < B.Player.Name:lower()
	end)
	local Pages = math.max(math.ceil(#Rows / 5), 1)
	State.PlayerPage = math.clamp(State.PlayerPage, 1, Pages)
	for Index, Record in Rows do
		Record.Row.LayoutOrder = Index
		Record.Row.Visible = math.ceil(Index / 5) == State.PlayerPage
	end
	if PageLabel then
		PageLabel.Text = "Players " .. #Rows .. "  |  " .. State.PlayerPage .. " / " .. Pages
	end
end

local function AddPlayer(Player)
	if State.Records[Player] then
		return
	end
	local Record = {Player = Player, Connections = {}, CharacterConnections = {}, Parts = {}, Priority = false, Whitelist = false}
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
	if Player ~= LocalPlayer then
		local Row = Create("Frame", {
			Name = Player.Name,
			Size = UDim2.new(1, 0, 0.2, -4),
			BackgroundColor3 = Palette.Control,
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
		}, PlayerPanel)
		Create("UICorner", {CornerRadius = UDim.new(0, 6)}, Row)
		local Name = Create("TextLabel", {
			Size = UDim2.new(0.48, -12, 1, 0),
			Position = UDim2.fromOffset(10, 0),
			BackgroundTransparency = 1,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.GothamMedium,
			TextSize = 12,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = Palette.Text,
		}, Row)
		local Priority = Button("", Row, Palette.Green)
		Priority.Size = UDim2.new(0.24, -4, 0.8, 0)
		Priority.Position = UDim2.fromScale(0.5, 0.1)
		local Whitelist = Button("", Row, Palette.Red)
		Whitelist.Size = Priority.Size
		Whitelist.Position = UDim2.fromScale(0.75, 0.1)
		Record.Row = Row
		Record.Refresh = function()
			Name.Text = Player.DisplayName .. "  @" .. Player.Name
			Priority.Text = Record.Priority and "Priority: ON" or "Priority: OFF"
			Whitelist.Text = Record.Whitelist and "Ignore: ON" or "Ignore: OFF"
			Priority.BackgroundColor3 = Palette.Green:Lerp(Palette.Control, Record.Priority and 0.45 or 0.87)
			Whitelist.BackgroundColor3 = Palette.Red:Lerp(Palette.Control, Record.Whitelist and 0.45 or 0.87)
		end
		Priority.Activated:Connect(function()
			Record.Priority = not Record.Priority
			State.Dirty = true
			Record.Refresh()
		end)
		Whitelist.Activated:Connect(function()
			Record.Whitelist = not Record.Whitelist
			if Record.Whitelist and State.Target and State.Target.Record == Record then
				ClearTarget()
			end
			State.Dirty = true
			Record.Refresh()
		end)
		Record.Connections[#Record.Connections + 1] = Player:GetPropertyChangedSignal("DisplayName"):Connect(Record.Refresh)
		Record.Refresh()
	end
	RefreshPlayers()
end

local Success, Failure = xpcall(function()
	Gui = Create("ScreenGui", {Name = "UniversalAim", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 10000, ZIndexBehavior = Enum.ZIndexBehavior.Sibling}, nil)
	local Parent = gethui and gethui() or game:GetService("CoreGui")
	local Parented = pcall(function()
		Gui.Parent = Parent
	end)
	if not Parented then
		Gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	end
	Window = Create("Frame", {
		Name = "Window",
		Size = UDim2.fromOffset(620, 400),
		Position = UDim2.fromOffset(24, 70),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Active = true,
	}, Gui)
	Create("UICorner", {CornerRadius = UDim.new(0, 10)}, Window)
	Create("UIGradient", {
		Rotation = 25,
		Color = ColorSequence.new(Color3.fromRGB(32, 35, 57), Color3.fromRGB(16, 22, 36)),
	}, Window)
	Create("UIStroke", {Color = Palette.Purple, Transparency = 0.35, Thickness = 1}, Window)
	local Header = Create("TextLabel", {
		Name = "Header",
		Size = UDim2.new(1, -58, 0, 44),
		Position = UDim2.fromOffset(16, 0),
		BackgroundTransparency = 1,
		Text = "NEUTRAL  /  UNIVERSAL AIM",
		TextColor3 = Palette.Text,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		Active = true,
	}, Window)
	local Minimize = Button("−", Window, Palette.Red)
	Minimize.Name = "Minimize"
	Minimize.Size = UDim2.fromOffset(30, 28)
	Minimize.Position = UDim2.new(1, -42, 0, 8)
	OpenButton = Button("Aim", Gui, Palette.Purple)
	OpenButton.Name = "Open"
	OpenButton.Size = UDim2.fromOffset(56, 32)
	OpenButton.Position = UDim2.new(1, -68, 0, 70)
	OpenButton.Visible = false
	local Pages = {}
	local Tabs = {}
	for Index, Entry in {{"Aim", Palette.Cyan}, {"Visuals", Palette.Purple}, {"Players", Palette.Amber}} do
		local Name, Accent = Entry[1], Entry[2]
		local Tab = Button(Name, Window, Accent)
		Tab.Name = Name .. "Tab"
		Tab.Size = UDim2.new(1 / 3, -24, 0, 30)
		Tab.Position = UDim2.new((Index - 1) / 3, 14, 0, 46)
		Tabs[Name] = Tab
		local Page = Create("Frame", {
			Name = Name .. "Page",
			Size = UDim2.new(1, -28, 1, -138),
			Position = UDim2.fromOffset(14, 88),
			BackgroundTransparency = 1,
			Visible = Index == 1,
		}, Window)
		Pages[Name] = Page
		Tab.Activated:Connect(function()
			for PageName, PageObject in Pages do
				PageObject.Visible = PageName == Name
				Tabs[PageName].BackgroundColor3 = PageName == Name and Accent:Lerp(Palette.Control, 0.48) or Palette.Control
			end
		end)
	end
	Tabs.Aim.BackgroundColor3 = Palette.Cyan:Lerp(Palette.Control, 0.48)
	local Columns = {}
	for _, Name in {"Aim", "Visuals"} do
		Columns[Name] = {}
		for Index = 1, 2 do
			local Column = Create("Frame", {
				Name = Index == 1 and "Left" or "Right",
				Size = UDim2.new(0.5, -7, 1, 0),
				Position = UDim2.fromScale((Index - 1) * 0.5, 0) + UDim2.fromOffset(Index == 2 and 7 or 0, 0),
				BackgroundTransparency = 1,
			}, Pages[Name])
			Create("UIListLayout", {Padding = UDim.new(0.026, 0), SortOrder = Enum.SortOrder.LayoutOrder}, Column)
			Columns[Name][Index] = Column
		end
	end
	PlayerPanel = Create("Frame", {
		Name = "Rows",
		Size = UDim2.new(1, 0, 1, -34),
		BackgroundTransparency = 1,
	}, Pages.Players)
	Create("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder}, PlayerPanel)
	PageLabel = Create("TextLabel", {
		Name = "PageLabel",
		Size = UDim2.new(1, -100, 0, 26),
		Position = UDim2.new(0, 50, 1, -26),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextColor3 = Palette.Text,
		TextSize = 12,
	}, Pages.Players)
	for _, Entry in {{"Previous", "‹", -1}, {"Next", "›", 1}} do
		local Pager = Button(Entry[2], Pages.Players, Palette.Amber)
		Pager.Name = Entry[1]
		Pager.Size = UDim2.fromOffset(40, 26)
		Pager.Position = UDim2.new(Entry[3] == 1 and 1 or 0, Entry[3] == 1 and -40 or 0, 1, -26)
		Pager.Activated:Connect(function()
			State.PlayerPage += Entry[3]
			RefreshPlayers()
		end)
	end
	State.Status = Create("TextLabel", {
		Name = "Status",
		Size = UDim2.new(1, -128, 0, 26),
		Position = UDim2.new(0, 16, 1, -36),
		BackgroundTransparency = 1,
		Text = "Ready · Right Shift / Right Ctrl",
		TextColor3 = Palette.Cyan,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, Window)
	local Unload = Button("Unload", Window, Palette.Red)
	Unload.Name = "Unload"
	Unload.Size = UDim2.fromOffset(88, 26)
	Unload.Position = UDim2.new(1, -102, 1, -36)
	Unload.Activated:Connect(State.Unload)
	local function ToggleMenu()
		Window.Visible = not Window.Visible
		OpenButton.Visible = not Window.Visible
		State.Slider = nil
		State.Drag = nil
		State.UiUntil = os.clock() + 0.15
	end
	Minimize.Activated:Connect(ToggleMenu)
	OpenButton.Activated:Connect(ToggleMenu)
	Header.InputBegan:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 or Input.UserInputType == Enum.UserInputType.Touch then
			State.Drag = {Input = Input, Start = Input.Position, Origin = Window.Position}
		end
	end)
	AddToggle("Enabled", "Enabled", Columns.Aim[1], Palette.Green)
	local Method = Button("Method: " .. Config.Method, Columns.Aim[1], Palette.Purple)
	Method.Name = "Method"
	Method.Activated:Connect(function()
		Config.Method = Config.Method == "Silent" and "Camera" or Config.Method == "Camera" and "Both" or "Silent"
		Method.Text = "Method: " .. Config.Method
	end)
	local Activation = Button("Activation: " .. Config.Activation, Columns.Aim[1], Palette.Amber)
	Activation.Name = "Activation"
	Activation.Activated:Connect(function()
		Config.Activation = Config.Activation == "RMB" and "E" or Config.Activation == "E" and "Always" or "RMB"
		Activation.Text = "Activation: " .. Config.Activation
	end)
	AddToggle("Head priority", "HeadPriority", Columns.Aim[1], Palette.Red)
	AddToggle("Visibility", "VisibleCheck", Columns.Aim[1], Palette.Cyan)
	AddToggle("Sticky target", "Sticky", Columns.Aim[1], Palette.Blue)
	AddSlider("FOV", "Fov", 50, 600, 1, "%d px", Columns.Aim[2], Palette.Cyan)
	AddSlider("Range", "Distance", 50, 5000, 50, "%d studs", Columns.Aim[2], Palette.Green)
	AddSlider("Smoothing", "Smoothing", 0.01, 1, 0.01, "%.2f", Columns.Aim[2], Palette.Purple)
	AddSlider("Redirect chance", "HitChance", 0, 100, 1, "%d%%", Columns.Aim[2], Palette.Amber)
	AddToggle("Team check", "TeamCheck", Columns.Visuals[1], Palette.Green)
	AddToggle("Partial-body samples", "Sectioning", Columns.Visuals[1], Palette.Purple)
	AddToggle("Auto fire", "AutoFire", Columns.Visuals[1], Palette.Red)
	AddToggle("FOV circle", "ShowFov", Columns.Visuals[2], Palette.Cyan)
	AddToggle("Target line", "ShowLine", Columns.Visuals[2], Palette.Amber)
	AddToggle("Target box", "ShowBox", Columns.Visuals[2], Palette.Blue)
	State.Connections[#State.Connections + 1] = UserInputService.InputBegan:Connect(function(Input, Processed)
		if not Processed and not UserInputService:GetFocusedTextBox() and (Input.KeyCode == Enum.KeyCode.RightShift or Input.KeyCode == Enum.KeyCode.RightControl) then
			ToggleMenu()
		end
	end)
	State.Connections[#State.Connections + 1] = UserInputService.InputChanged:Connect(function(Input)
		local Pointer = Input.UserInputType == Enum.UserInputType.MouseMovement
		if Pointer then
			State.Mouse = UserInputService:GetMouseLocation()
			if State.Circle then
				State.Circle.Position = State.Mouse
			end
			ValidateTarget(State.Mouse)
		end
		if State.Slider and (Pointer and State.Slider.Input.UserInputType == Enum.UserInputType.MouseButton1 or Input == State.Slider.Input) then
			State.Slider.Set(Input.Position)
		elseif State.Drag and (Pointer and State.Drag.Input.UserInputType == Enum.UserInputType.MouseButton1 or Input == State.Drag.Input) then
			local Delta = Input.Position - State.Drag.Start
			local Position = State.Drag.Origin
			local Viewport = State.Camera and State.Camera.ViewportSize or Vector2.new(800, 600)
			Window.Position = UDim2.fromOffset(math.clamp(Position.X.Offset + Delta.X, 0, math.max(Viewport.X - Window.AbsoluteSize.X, 0)), math.clamp(Position.Y.Scale * Viewport.Y + Position.Y.Offset + Delta.Y, 0, math.max(Viewport.Y - Window.AbsoluteSize.Y, 0)))
		end
	end)
	State.Connections[#State.Connections + 1] = UserInputService.InputEnded:Connect(function(Input)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 or State.Slider and Input == State.Slider.Input or State.Drag and Input == State.Drag.Input then
			State.Slider = nil
			State.Drag = nil
		end
	end)
	State.Connections[#State.Connections + 1] = UserInputService.WindowFocusReleased:Connect(function()
		State.Focused = false
		State.InputAllowed = false
		ReleaseTool()
	end)
	State.Connections[#State.Connections + 1] = UserInputService.WindowFocused:Connect(function()
		State.Focused = true
	end)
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
		if Record.Row then
			Record.Row:Destroy()
		end
		State.Records[Player] = nil
		RefreshPlayers()
		State.Dirty = true
	end)
	local Circle = Drawing.new("Circle")
	Circle.NumSides = 64
	Circle.Thickness = 1
	Circle.Filled = false
	Circle.Transparency = 1
	Circle.Color = Palette.Cyan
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
		Edge.Color = Palette.Amber
		BoxLines[Index] = Edge
		State.Drawings[#State.Drawings + 1] = Edge
	end
	local Corners = {Vector3.new(-1,-1,-1), Vector3.new(1,-1,-1), Vector3.new(1,1,-1), Vector3.new(-1,1,-1), Vector3.new(-1,-1,1), Vector3.new(1,-1,1), Vector3.new(1,1,1), Vector3.new(-1,1,1)}
	local Edges = {{1,2},{2,3},{3,4},{4,1},{5,6},{6,7},{7,8},{8,5},{1,5},{2,6},{3,7},{4,8}}
	local function Resize()
		if State.Camera then
			local Viewport = State.Camera.ViewportSize
			Window.Size = UDim2.fromOffset(math.min(620, math.max(Viewport.X - 24, 280)), math.min(400, math.max(Viewport.Y - 24, 240)))
			Window.Position = UDim2.fromOffset(math.clamp(Window.Position.X.Offset, 0, math.max(Viewport.X - Window.AbsoluteSize.X, 0)), math.clamp(Window.Position.Y.Scale * Viewport.Y + Window.Position.Y.Offset, 0, math.max(Viewport.Y - Window.AbsoluteSize.Y, 0)))
		end
	end
	local function UpdateCamera()
		if State.CameraConnection then
			State.CameraConnection:Disconnect()
		end
		State.Camera = workspace.CurrentCamera
		State.InputAllowed = false
		ClearTarget()
		local Ignored = {}
		if LocalPlayer.Character then
			Ignored[#Ignored + 1] = LocalPlayer.Character
		end
		if State.Camera then
			Ignored[#Ignored + 1] = State.Camera
			State.CameraConnection = State.Camera:GetPropertyChangedSignal("ViewportSize"):Connect(Resize)
		end
		Query.FilterDescendantsInstances = Ignored
		Resize()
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
		local OverUi = Window.Visible and State.Mouse.X >= Window.AbsolutePosition.X and State.Mouse.X <= Window.AbsolutePosition.X + Window.AbsoluteSize.X and State.Mouse.Y >= Window.AbsolutePosition.Y and State.Mouse.Y <= Window.AbsolutePosition.Y + Window.AbsoluteSize.Y
		State.InputAllowed = Config.Enabled and Camera ~= nil and Alive == true and State.Focused and os.clock() >= State.UiUntil and not GuiService.MenuIsOpen and not UserInputService:GetFocusedTextBox() and not OverUi and not State.Slider and not State.Drag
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
		local Status = not Config.Enabled and "Disabled" or Target and "Target: " .. Target.Record.Player.DisplayName or "Ready · Right Shift / Right Ctrl"
		if State.Status.Text ~= Status then
			State.Status.Text = Status
		end
		if not Camera or not Alive or not Target then
			ReleaseTool()
			return
		end
		local Active = State.InputAllowed and LockHeld() and os.clock() - Target.CheckedAt < 0.12
		if Active and Config.Method ~= "Silent" then
			local Alpha = 1 - (1 - Config.Smoothing) ^ (DeltaTime * 60)
			Camera.CFrame = Camera.CFrame:Lerp(CFrame.lookAt(Camera.CFrame.Position, Point), Alpha)
			Target, Point, Distance, Screen = ValidateTarget(State.Mouse)
			if not Target then
				ReleaseTool()
				return
			end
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

local function FiniteVector(Value)
	return typeof(Value) == "Vector3" and Value.X == Value.X and Value.Y == Value.Y and Value.Z == Value.Z and math.abs(Value.X) < math.huge and math.abs(Value.Y) < math.huge and math.abs(Value.Z) < math.huge
end

function State.Redirect(Method, Origin, Direction, Params)
	if not State.Running or not Config.Enabled or not State.Camera or not State.InputAllowed or Config.Method == "Camera" or not LockHeld() or Config.HitChance <= 0 then
		return nil
	end
	if not FiniteVector(Origin) or not FiniteVector(Direction) then
		return nil
	end
	local Length = Direction.Magnitude
	local LocalRecord = State.Records[LocalPlayer]
	if not LocalRecord or LocalRecord.Character ~= LocalPlayer.Character or not LocalRecord.Humanoid or LocalRecord.Humanoid.Health <= 0 then
		return nil
	end
	local MousePosition = UserInputService:GetMouseLocation()
	local Target, Point = ValidateTarget(MousePosition)
	if not Target or os.clock() - Target.CheckedAt > 0.12 then
		return nil
	end
	local NearCamera = (Origin - State.Camera.CFrame.Position).Magnitude <= 16
	local NearCharacter = LocalRecord.Root and (Origin - LocalRecord.Root.Position).Magnitude <= 12
	local MouseDirection = State.Camera:ViewportPointToRay(MousePosition.X, MousePosition.Y).Direction
	if Length < 20 or not NearCamera and not NearCharacter or Direction.Unit:Dot(MouseDirection) < 0.85 then
		return nil
	end
	local Delta = Point - Origin
	if Delta.Magnitude <= 0.001 or Delta.Magnitude > Length or Delta.Magnitude > Config.Distance then
		return nil
	end
	if Config.HitChance < 100 and Randomizer:NextNumber(0, 100) >= Config.HitChance then
		return nil
	end
	if Config.VisibleCheck then
		if Method == "Raycast" then
			if Params ~= nil and typeof(Params) ~= "RaycastParams" then
				return nil
			end
			local Result = Raycast(workspace, Origin, Delta + Delta.Unit * 0.05, Params)
			if not Result or not Result.Instance:IsDescendantOf(Target.Record.Character) then
				return nil
			end
		end
	end
	return Delta.Unit * Length, Target.Record.Character, Delta.Magnitude, Config.VisibleCheck
end

if not Slot.HookInstalled and hookmetamethod and getnamecallmethod then
	local Previous
	local CheckCaller = checkcaller
	local Legacy = {
		FindPartOnRay = workspace.FindPartOnRay,
		FindPartOnRayWithIgnoreList = workspace.FindPartOnRayWithIgnoreList,
		FindPartOnRayWithWhitelist = workspace.FindPartOnRayWithWhitelist,
	}
	local Callback = function(Self, ...)
		local Current = Slot.Current
		if not Current or not Current.Running or Self ~= workspace or CheckCaller and CheckCaller() then
			return Previous(Self, ...)
		end
		local Method = getnamecallmethod()
		if Method ~= "Raycast" and Method ~= "FindPartOnRay" and Method ~= "FindPartOnRayWithIgnoreList" and Method ~= "FindPartOnRayWithWhitelist" then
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
		local Redirect, Character, Distance, CheckVisibility
		if Current.Redirect then
			Redirect, Character, Distance, CheckVisibility = Current.Redirect(Method, Origin, Direction, Params)
		end
		if not Redirect then
			return Previous(Self, ...)
		end
		local Args = table.pack(...)
		if Method == "Raycast" then
			Args[2] = Redirect
		else
			if CheckVisibility then
				Args[1] = Ray.new(Origin, Redirect.Unit * (Distance + 0.05))
				local Valid, Part = pcall(Legacy[Method], workspace, table.unpack(Args, 1, Args.n))
				if not Valid or not Part or not Part:IsDescendantOf(Character) then
					return Previous(Self, ...)
				end
			end
			Args[1] = Ray.new(Origin, Redirect)
		end
		return Previous(Self, table.unpack(Args, 1, Args.n))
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
