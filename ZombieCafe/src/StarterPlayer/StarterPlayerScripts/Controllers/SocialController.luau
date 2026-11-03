--!strict
--[[
	SocialController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/SocialController

	Fenster "🏆 Rangliste" (Knopf oben links):
	  Dieser Server – alle Spieler hier, mit "Besuchen"
	  Weltweit      – globale Bestenliste (nur im veröffentlichten Spiel)
	Besuchen: Die Kamera fliegt zum Café des anderen Spielers. Unten erscheint eine Leiste
	mit ❤️ Like und 🏠 Zurück. Im fremden Café kann man nichts verändern, aber helfen:
	Wartende Gäste antippen = mehr Geduld für den Gast, Trinkgeld für den Helfer (HelpCustomer).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local Window = require(UIFolder:WaitForChild("Window") :: ModuleScript)
local Request = require(UIFolder:WaitForChild("Request") :: ModuleScript)
local CameraController = require(script.Parent:WaitForChild("CameraController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local SelectionController = require(script.Parent:WaitForChild("SelectionController") :: ModuleScript)
local MultiplayerController = require(script.Parent:WaitForChild("MultiplayerController") :: ModuleScript)
local EffectsController = require(script.Parent:WaitForChild("EffectsController") :: ModuleScript)
local CrewController = require(script.Parent:WaitForChild("CrewController") :: ModuleScript)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local SocialController = {}

local BOARD_COLOR = Color3.fromRGB(240, 180, 40)

local window: any
local list: ScrollingFrame
local tabButtons: { [string]: TextButton } = {}
local currentTab = "friends" -- Freunde zuerst: von dort aus besucht man am häufigsten
local lastBoard: any = nil

local visitBar: Frame
local visitTitle: TextLabel
local visitingUserId: number? = nil

---------------------------------------------------------------------
-- Besuchen
---------------------------------------------------------------------
local function findPlot(userId: number): Model?
	local plots = Workspace:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == userId then
			return plot
		end
	end
	return nil
end

function SocialController:StopVisit()
	if not visitingUserId then
		return
	end
	visitingUserId = nil
	visitBar.Visible = false
	CameraController:ClearOverride()
	UIController:SetBottomBarVisible(true)
	UIController:SetSideBarVisible(true)
end

function SocialController:Visit(userId: number, name: string)
	local plot = findPlot(userId)
	if not plot then
		UIController:ShowToast("Dieses Café ist gerade nicht erreichbar", "warning")
		return
	end
	local minBounds = plot:GetAttribute("CameraBoundsMin")
	local maxBounds = plot:GetAttribute("CameraBoundsMax")
	local focus = plot:GetAttribute("CameraFocus")
	if typeof(minBounds) ~= "Vector3" or typeof(maxBounds) ~= "Vector3" or typeof(focus) ~= "Vector3" then
		return
	end
	window:Close()
	SelectionController:Clear()
	visitingUserId = userId
	CameraController:SetOverride(focus, (maxBounds - minBounds) / 2, nil)
	UIController:SetBottomBarVisible(false)
	UIController:SetSideBarVisible(false)
	visitTitle.Text = ("🏠 Café von %s\n🤝 Wartende Gäste antippen = helfen"):format(name)
	visitBar.Visible = true
	C.popIn(visitBar)
end

local function buildVisitBar()
	local gui = C.new("ScreenGui", {
		Name = "VisitBar",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 5,
		Parent = playerGui,
	})
	visitBar = C.panel({
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromScale(0.62, 0.13),
		Visible = false,
		Parent = gui,
	}, 0.3)
	C.sizeLimit(Vector2.new(620, 86)).Parent = visitBar
	visitTitle = C.label({
		Name = "Title",
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.5, 0.6),
		Position = UDim2.fromScale(0.04, 0.2),
		Parent = visitBar,
	}, { maxTextSize = 26 })
	C.button({
		Name = "Like",
		Text = "❤️ Like",
		Color = Theme.Colors.Danger,
		Size = UDim2.fromScale(0.2, 0.7),
		Position = UDim2.fromScale(0.55, 0.15),
		Parent = visitBar,
		OnClick = function()
			local target = visitingUserId
			if target then
				Request.Toast("LikeCafe", target)
			end
		end,
	})
	C.button({
		Name = "Back",
		Text = "🏠 Zurück",
		Color = Theme.Colors.Positive,
		Size = UDim2.fromScale(0.2, 0.7),
		Position = UDim2.fromScale(0.77, 0.15),
		Parent = visitBar,
		OnClick = function()
			SocialController:StopVisit()
		end,
	})
end

---------------------------------------------------------------------
-- Rangliste
---------------------------------------------------------------------
local function boardRow(order: number, entry: any, canVisit: boolean)
	local isMe = entry.userId == player.UserId
	local panel = C.panel({
		Name = "Row",
		LayoutOrder = order,
		BackgroundColor3 = if isMe then Color3.fromRGB(255, 236, 170) else Theme.Colors.Panel,
		Size = UDim2.new(1, -12, 0, 56),
		Parent = list,
	}, 0.2)
	local medal = if order == 1 then "🥇" elseif order == 2 then "🥈" elseif order == 3 then "🥉" else ("#%d"):format(order)
	C.label({ Text = medal, Size = UDim2.fromScale(0.1, 0.8), Position = UDim2.fromScale(0.01, 0.1), Parent = panel }, { maxTextSize = 26 })
	C.label({
		Text = entry.name .. (if isMe then " (du)" else "") .. (if entry.crew then ("\n%s"):format(tostring(entry.crew)) else ""),
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.29, 0.7),
		Position = UDim2.fromScale(0.12, 0.15),
		Parent = panel,
	}, { maxTextSize = 22 })
	local parts = { ("⭐ Lv %d"):format(entry.level) }
	if (entry.rebirths or 0) > 0 then
		table.insert(parts, ("♻️ %d"):format(entry.rebirths))
	end
	if entry.likes then
		table.insert(parts, ("❤️ %s"):format(NumberFormat.Compact(entry.likes)))
	end
	C.label({
		Text = table.concat(parts, "   "),
		Font = Theme.BodyFont,
		TextColor3 = Theme.Colors.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.22, 0.6),
		Position = UDim2.fromScale(0.42, 0.2),
		Parent = panel,
	}, { maxTextSize = 18 })
	if canVisit and not isMe then
		-- Geschenk und Tausch (nur Spieler auf diesem Server)
		C.button({
			Text = "🎁",
			Color = Color3.fromRGB(230, 90, 140),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.715, 0.5),
			Size = UDim2.fromScale(0.08, 0.75),
			Parent = panel,
			OnClick = function()
				window:Close()
				MultiplayerController:OpenGift(entry.userId, entry.name)
			end,
		})
		C.button({
			Text = "🔄",
			Color = Color3.fromRGB(70, 160, 230),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.805, 0.5),
			Size = UDim2.fromScale(0.08, 0.75),
			Parent = panel,
			OnClick = function()
				MultiplayerController:RequestTrade(entry.userId)
			end,
		})
		C.button({
			Text = "👀 Besuchen",
			Color = Theme.MenuColors.Build,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.985, 0.5),
			Size = UDim2.fromScale(0.17, 0.75),
			Parent = panel,
			OnClick = function()
				SocialController:Visit(entry.userId, entry.name)
			end,
		})
	end
end

local function info(order: number, text: string)
	C.label({
		Text = text,
		Font = Theme.BodyFont,
		TextColor3 = Theme.Colors.TextMuted,
		TextWrapped = true,
		LayoutOrder = order,
		Size = UDim2.new(1, -12, 0, 44),
		Parent = list,
	}, { maxTextSize = 18 })
end

-- Freunde: online in diesem Spiel (dieser oder anderer Server) – besuchen bzw. hinreisen
local friendsCache: { any }? = nil
local friendsError: string? = nil
local function fetchFriends(onDone: () -> ())
	task.spawn(function()
		local ok, result = pcall(function()
			return player:GetFriendsOnline(100)
		end)
		if ok and type(result) == "table" then
			friendsCache = result
			friendsError = nil
		else
			friendsCache = {}
			friendsError = "Freundesliste konnte nicht geladen werden (in Studio normal)."
		end
		onDone()
	end)
end

local function friendRow(order: number, friend: any)
	local userId = friend.VisitorId
	local name = friend.DisplayName or friend.UserName or "?"
	local here = Players:GetPlayerByUserId(userId)
	local inGame = friend.PlaceId == game.PlaceId and type(friend.GameId) == "string"
	local panel = C.panel({ Name = "Friend", LayoutOrder = order, Size = UDim2.new(1, -12, 0, 56), Parent = list }, 0.2)
	C.bold({
		Text = name,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.45, 0.5),
		Position = UDim2.fromScale(0.03, 0.08),
		Parent = panel,
	}, 22, 2.5)
	C.label({
		Text = if here then "🟢 Auf deinem Server" elseif inGame then "🟡 Spielt Zombie-Café (anderer Server)" else "⚪ Online, in einem anderen Spiel",
		TextColor3 = C.NAVY:Lerp(Color3.new(1, 1, 1), 0.25),
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.55, 0.36),
		Position = UDim2.fromScale(0.03, 0.56),
		Parent = panel,
	}, { maxTextSize = 16 })
	if here then
		C.button({
			Text = "👀 Besuchen",
			Color = Theme.MenuColors.Build,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.985, 0.5),
			Size = UDim2.fromScale(0.3, 0.75),
			Parent = panel,
			OnClick = function()
				SocialController:Visit(userId, name)
			end,
		})
	elseif inGame then
		C.button({
			Text = "🚀 Hinreisen",
			Color = Theme.Colors.Positive,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.985, 0.5),
			Size = UDim2.fromScale(0.3, 0.75),
			Parent = panel,
			OnClick = function()
				UIController:Confirm(("Auf den Server von %s wechseln? Dein Spielstand wird vorher gespeichert."):format(name), function()
					Request.Toast("JoinFriend", userId, friend.GameId)
				end, "Hinreisen")
			end,
		})
	end
end

local function renderFriends()
	local friends = friendsCache
	if not friends then
		info(1, "Lade Freunde …")
		return
	end
	-- zuerst auf diesem Server, dann in diesem Spiel, dann der Rest
	local sorted = table.clone(friends)
	local function rank(friend: any): number
		if Players:GetPlayerByUserId(friend.VisitorId) then
			return 0
		elseif friend.PlaceId == game.PlaceId then
			return 1
		end
		return 2
	end
	table.sort(sorted, function(a, b)
		return rank(a) < rank(b)
	end)
	for order, friend in sorted do
		friendRow(order, friend)
	end
	if #sorted == 0 then
		info(999, friendsError or "Gerade ist keiner deiner Roblox-Freunde online.")
	elseif friendsError then
		info(999, friendsError)
	end
	info(1000, "Tipp: Über „Hinreisen“ kommst du auf den Server deines Freundes. Auf demselben Server kannst du sein Café direkt besuchen und Gästen helfen.")
end

local function render()
	for id, button in tabButtons do
		button.BackgroundColor3 = if id == currentTab then Theme.Colors.Primary else Theme.Colors.Neutral
	end
	C.clear(list)
	if currentTab == "friends" then
		renderFriends()
		return
	end
	local board = lastBoard
	if not board then
		info(1, "Lade Rangliste …")
		return
	end
	if currentTab == "server" then
		for order, entry in board.server or {} do
			boardRow(order, entry, true)
		end
		if #(board.server or {}) <= 1 then
			info(99, "Gerade ist niemand sonst auf diesem Server. Lade Freunde ein, dann könnt ihr euch gegenseitig besuchen!")
		end
	else
		for order, entry in board.global or {} do
			boardRow(order, entry, false)
		end
		if board.globalError then
			info(999, board.globalError)
		end
	end
end

local function fetch()
	task.spawn(function()
		local ok, _, board = Request.Call("GetLeaderboard")
		if ok and type(board) == "table" then
			lastBoard = board
			if window:IsOpen() then
				render()
			end
		end
	end)
end

local function build()
	window = Window.new("Leaderboard", "🏆 Freunde & Rangliste", { color = BOARD_COLOR })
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
	for order, tab in { { "friends", "🤝 Freunde" }, { "server", "👥 Server" }, { "global", "🌍 Weltweit" } } do
		tabButtons[tab[1]] = C.button({
			Name = tab[1],
			Text = tab[2],
			Color = Theme.Colors.Neutral,
			Size = UDim2.fromScale(0.235, 1),
			LayoutOrder = order,
			Parent = tabBar,
			OnClick = function()
				currentTab = tab[1]
				render()
				if tab[1] == "friends" then
					fetchFriends(function()
						if window:IsOpen() and currentTab == "friends" then
							render()
						end
					end)
				end
			end,
		})
	end
	-- Crews haben ein eigenes Fenster
	C.button({
		Name = "crew",
		Text = "🏴 Crew",
		Color = Color3.fromRGB(150, 90, 200),
		Size = UDim2.fromScale(0.235, 1),
		LayoutOrder = 4,
		Parent = tabBar,
		OnClick = function()
			window:Close()
			CrewController:Open()
		end,
	})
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

function SocialController:Open()
	window:Open()
	render()
	fetch()
	if currentTab == "friends" then
		fetchFriends(function()
			if window:IsOpen() and currentTab == "friends" then
				render()
			end
		end)
	end
end

function SocialController:Init()
	build()
	buildVisitBar()
end

-- Beim Besuchen: Tipps im fremden Café abfangen. Wartende Gäste -> helfen, alles andere ignorieren.
local function onVisitTap(model: Model): boolean
	local owner = visitingUserId
	if not owner then
		return false
	end
	if model:GetAttribute("Kind") == "Customer" and model:GetAttribute("OwnerUserId") == owner then
		if model:GetAttribute("State") ~= "Waiting" then
			UIController:ShowToast("Nur wartenden Gästen kann man helfen", "info")
		elseif model:GetAttribute("Helped") == true then
			UIController:ShowToast("Diesem Gast wurde schon geholfen", "info")
		else
			local customerId = model:GetAttribute("CustomerId")
			task.spawn(function()
				local ok, message, extra = Request.Call("HelpCustomer", owner, customerId)
				if message then
					UIController:ShowToast(message, if ok then "success" else "warning")
				end
				if ok and type(extra) == "table" and typeof(extra.position) == "Vector3" then
					EffectsController:Popup(extra.position + Vector3.new(0, 4, 0), "🤝", Theme.Colors.Positive)
				end
			end)
		end
	end
	return true
end

function SocialController:Start()
	SelectionController:RegisterTapHandler(onVisitTap, true)
	UIController:AddSideButton("Leaderboard", "🏆", BOARD_COLOR, 2, function()
		SocialController:Open()
	end)
	-- Besuchtes Café verschwindet (Spieler verlässt das Spiel): zurück nach Hause
	Players.PlayerRemoving:Connect(function(other)
		if visitingUserId == other.UserId then
			SocialController:StopVisit()
			UIController:ShowToast("Der Besitzer hat das Spiel verlassen", "info")
		end
	end)
end

return SocialController
