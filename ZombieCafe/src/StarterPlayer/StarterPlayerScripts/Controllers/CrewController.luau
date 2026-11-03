--!strict
--[[
	CrewController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/CrewController

	Fenster "🏴 Crew" (geöffnet über den Reiter "🏴 Crew" in der 🏆 Rangliste) mit drei Reitern:
	  Meine Crew    – ohne Crew: Name + Symbol wählen und gründen
	                  mit Crew: Wochenpunkte, Wochenziele (Einsammeln), Mitglieder, Verlassen
	  Einladen      – Spieler auf diesem Server ohne Crew
	  Rangliste     – beste Crews dieser Woche
	Einladungen von anderen erscheinen als Nachfrage (Remote "CrewInvitation").
	Alle Daten kommen frisch vom Server (GetCrew), wenn das Fenster geöffnet oder etwas geändert wird.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Social = require(Shared:WaitForChild("Configs"):WaitForChild("Social") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)
local Net = require(Shared:WaitForChild("Net") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)

local player = Players.LocalPlayer

local CrewController = {}

local CREW_COLOR = Color3.fromRGB(150, 90, 200)

local window: any
local list: ScrollingFrame
local tabButtons: { [string]: TextButton } = {}
local currentTab = "crew"
local info: any = nil
local chosenIcon = Social.Crew.icons[1]
local nameText = ""

---------------------------------------------------------------------
-- Bausteine
---------------------------------------------------------------------
local order = 0
local function nextOrder(): number
	order += 1
	return order
end

local function text(message: string, height: number?)
	C.label({
		Text = message,
		Font = Theme.BodyFont,
		TextColor3 = Theme.Colors.TextMuted,
		TextWrapped = true,
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, -12, 0, height or 40),
		Parent = list,
	}, { maxTextSize = 18 })
end

local function row(title: string, buttonText: string?, buttonColor: Color3?, onClick: (() -> ())?, highlight: boolean?)
	local panel = C.panel({
		Name = "Row",
		LayoutOrder = nextOrder(),
		BackgroundColor3 = if highlight then Color3.fromRGB(226, 246, 214) else Theme.Colors.Panel,
		Size = UDim2.new(1, -12, 0, 52),
		Parent = list,
	}, 0.2)
	C.label({
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(if buttonText then 0.66 else 0.94, 0.7),
		Position = UDim2.fromScale(0.03, 0.15),
		Parent = panel,
	}, { maxTextSize = 20 })
	if buttonText and onClick then
		C.button({
			Text = buttonText,
			Color = buttonColor or Theme.Colors.Positive,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.985, 0.5),
			Size = UDim2.fromScale(0.28, 0.76),
			Parent = panel,
			OnClick = onClick,
		})
	end
end

local fetch: () -> ()

local function act(remote: string, ...: any)
	local args = table.pack(...)
	task.spawn(function()
		local ok = Request.Toast(remote, table.unpack(args, 1, args.n))
		if ok then
			fetch()
		end
	end)
end

---------------------------------------------------------------------
-- Reiter
---------------------------------------------------------------------
local function showCreate()
	text(("Gründe deine eigene Crew! Kostet 🧪 %d Toxin. Oder lass dich von einem Crew-Mitglied einladen."):format(info.createToxin or Social.Crew.createToxin), 48)
	local box: TextBox = C.new("TextBox", {
		Name = "NameBox",
		LayoutOrder = nextOrder(),
		Text = nameText,
		PlaceholderText = ("Crew-Name (%d–%d Zeichen)"):format(Social.Crew.nameMin, Social.Crew.nameMax),
		ClearTextOnFocus = false,
		Font = Theme.BodyFont,
		TextScaled = true,
		TextColor3 = Theme.Colors.Text,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.new(1, -12, 0, 44),
		Parent = list,
	}, { C.corner(0.2), C.padding(0.02), C.new("UITextSizeConstraint", { MaxTextSize = 22 }) })
	box:GetPropertyChangedSignal("Text"):Connect(function()
		nameText = box.Text
	end)
	local icons = C.new("Frame", {
		Name = "Icons",
		BackgroundTransparency = 1,
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, -12, 0, 44),
		Parent = list,
	}, { C.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }) })
	for index, icon in Social.Crew.icons do
		C.button({
			Text = icon,
			Color = if icon == chosenIcon then Theme.Colors.Primary else Theme.Colors.Neutral,
			Size = UDim2.new(1 / #Social.Crew.icons, -4, 1, 0),
			LayoutOrder = index,
			Parent = icons,
			OnClick = function()
				chosenIcon = icon
				CrewController:Render()
			end,
		})
	end
	row(("%s Crew gründen"):format(chosenIcon), ("🧪 %d"):format(info.createToxin or Social.Crew.createToxin), CREW_COLOR, function()
		act("CrewCreate", nameText, chosenIcon)
	end)
end

local function showCrew()
	local crew = info.crew
	if not crew then
		showCreate()
		return
	end
	text(("%s %s  ·  %d / %d Mitglieder  ·  ⭐ %s Wochenpunkte"):format(
		crew.icon,
		crew.name,
		#crew.members,
		Social.Crew.maxMembers,
		NumberFormat.Compact(crew.points)
	), 34)
	-- Wochenziele
	local claimable = false
	for tier, goal in Social.Crew.goals do
		local reached = crew.points >= goal.points
		local claimed = tier <= crew.claimed
		claimable = claimable or (reached and not claimed)
		local status = if claimed then "✔" elseif reached then "🎁" else "🔒"
		row(("%s Ziel %d: ⭐ %s  →  🧪 %d + Cash"):format(status, tier, NumberFormat.Compact(goal.points), goal.toxin), nil, nil, nil, reached)
	end
	if claimable then
		row("Belohnungen bereit!", "🎁 Einsammeln", Theme.Colors.Positive, function()
			act("CrewClaim")
		end, true)
	end
	text("Punkte gibt es für Gäste bedienen, Kochen, Sammeln, Eier, Überfälle, Helfen und den Boss. Neue Woche = neue Ziele.", 48)
	-- Mitglieder
	for _, member in crew.members do
		local label = ("%s %s%s"):format(if member.online then "🟢" else "⚪", member.name, if member.isOwner then "  👑" else "")
		if crew.isOwner and member.userId ~= player.UserId then
			row(label, "✖ Entfernen", Theme.Colors.Danger, function()
				UIController:Confirm(("%s aus der Crew entfernen?"):format(member.name), function()
					act("CrewKick", member.userId)
				end, "Entfernen")
			end)
		else
			row(label)
		end
	end
	row("Crew verlassen", "🚪 Verlassen", Theme.Colors.Danger, function()
		UIController:Confirm("Crew wirklich verlassen?", function()
			act("CrewLeave")
		end, "Verlassen")
	end)
end

local function showInvite()
	if not info.crew then
		text("Erst eine Crew gründen oder beitreten – dann kannst du hier einladen.")
		return
	end
	if #info.invitable == 0 then
		text("Gerade ist niemand ohne Crew auf diesem Server.")
		return
	end
	for _, other in info.invitable do
		row(other.name, "📨 Einladen", CREW_COLOR, function()
			act("CrewInvite", other.userId)
		end)
	end
end

local function showBoard()
	if #info.board == 0 then
		text("Diese Woche hat noch keine Crew Punkte gesammelt.")
		return
	end
	for rank, entry in info.board do
		local medal = if rank == 1 then "🥇" elseif rank == 2 then "🥈" elseif rank == 3 then "🥉" else ("#%d"):format(rank)
		row(("%s  %s %s  ·  ⭐ %s"):format(medal, entry.icon, entry.name, NumberFormat.Compact(entry.points)), nil, nil, nil, info.crew ~= nil and entry.name == info.crew.name)
	end
end

function CrewController:Render()
	if not window or not window:IsOpen() then
		return
	end
	for id, button in tabButtons do
		button.BackgroundColor3 = if id == currentTab then Theme.Colors.Primary else Theme.Colors.Neutral
	end
	C.clear(list)
	order = 0
	if not info then
		text("Lade Crew …")
		return
	end
	if currentTab == "invite" then
		showInvite()
	elseif currentTab == "board" then
		showBoard()
	else
		showCrew()
	end
end

fetch = function()
	task.spawn(function()
		local ok, _, result = Request.Call("GetCrew")
		if ok and type(result) == "table" then
			info = result
			CrewController:Render()
		end
	end)
end

function CrewController:Open()
	window:Open()
	CrewController:Render()
	fetch()
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function CrewController:Init()
	window = Window.new("Crew", "🏴 Crew", { color = CREW_COLOR })
	local tabBar = C.new("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0.12),
		Parent = window.content,
	}, {
		C.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0.015, 0),
		}),
	})
	for index, tab in { { "crew", "🏴 Meine Crew" }, { "invite", "📨 Einladen" }, { "board", "🏆 Rangliste" } } do
		tabButtons[tab[1]] = C.button({
			Name = tab[1],
			Text = tab[2],
			Color = Theme.Colors.Neutral,
			Size = UDim2.fromScale(0.31, 1),
			LayoutOrder = index,
			Parent = tabBar,
			OnClick = function()
				currentTab = tab[1]
				CrewController:Render()
				fetch()
			end,
		})
	end
	list = C.new("ScrollingFrame", {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0, 0.15),
		Size = UDim2.fromScale(1, 0.85),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Colors.Outline,
		Parent = window.content,
	}, {
		C.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }),
		C.new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4) }),
	})
end

function CrewController:Start()
	Net.Event("CrewInvitation").OnClientEvent:Connect(function(invite: any)
		if type(invite) ~= "table" then
			return
		end
		UIController:Confirm(
			("%s %s lädt dich in die Crew „%s %s“ ein."):format("📨", tostring(invite.from), tostring(invite.icon), tostring(invite.name)),
			function()
				act("CrewRespond", invite.crewId, true)
			end,
			"Beitreten"
		)
	end)
end

return CrewController
