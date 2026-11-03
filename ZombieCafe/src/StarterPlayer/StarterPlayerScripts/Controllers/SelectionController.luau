--!strict
--[[
	SelectionController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/SelectionController

	Auswahl per Klick/Tap:
	  - Raycast von der Kamera durch den Tap-Punkt
	  - Vom getroffenen Part aufwärts bis zum ersten Model mit dem CollectionService-Tag "Selectable"
	  - Hervorhebung per Highlight, Kontext-Menü mit Name (Attribut "DisplayName"),
	    Beschreibung (Attribut "Description") und Aktionen
	  - Tap ins Leere hebt die Auswahl auf

	Spätere Phasen liefern Aktionen über Action-Provider:
	  SelectionController:RegisterActionProvider(function(model)
	      if model:GetAttribute("ObjectType") == "Stove" then
	          return { { label = "Kochen", callback = function() ... end } }
	      end
	      return nil
	  end)
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal") :: ModuleScript)

local InputController = require(script.Parent:WaitForChild("InputController") :: ModuleScript)
local UIController = require(script.Parent:WaitForChild("UIController") :: ModuleScript)
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme") :: ModuleScript)

local SELECTABLE_TAG = "Selectable"
local RAY_LENGTH = 5000

-- Gleiche Struktur wie UIController.MenuAction
type MenuAction = {
	label: string,
	color: Color3?,
	callback: () -> (),
}
type ActionProvider = (Model) -> { MenuAction }?
type TapHandler = (Model) -> boolean
type InfoProvider = (Model) -> string?

local SelectionController = {}

-- (model: Model?) – nil = Auswahl aufgehoben
SelectionController.SelectionChanged = Signal.new()

local enabled = true
local selected: Model? = nil
local selectedConnection: RBXScriptConnection? = nil
local providers: { ActionProvider } = {}
local tapHandlers: { TapHandler } = {}
local infoProviders: { InfoProvider } = {}
local highlight: Highlight

local function findSelectable(instance: Instance?): Model?
	local current = instance
	while current and current ~= Workspace do
		if current:IsA("Model") and CollectionService:HasTag(current, SELECTABLE_TAG) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function collectActions(model: Model): { MenuAction }
	local actions: { MenuAction } = {}
	for _, provider in providers do
		local ok, result = pcall(provider, model)
		if ok and type(result) == "table" then
			for _, action in result do
				table.insert(actions, action)
			end
		elseif not ok then
			warn("[SelectionController] Fehler im Action-Provider: " .. tostring(result))
		end
	end
	return actions
end

function SelectionController:GetSelected(): Model?
	return selected
end

function SelectionController:Select(model: Model)
	if selected == model then
		return
	end
	if selectedConnection then
		selectedConnection:Disconnect()
		selectedConnection = nil
	end
	selected = model

	highlight.Adornee = model
	highlight.Enabled = true
	highlight.FillTransparency = 0.35
	TweenService:Create(highlight, Theme.Tween.Fade, { FillTransparency = 0.78 }):Play()

	-- Objekt verschwindet (z. B. verkauft) -> Auswahl aufheben
	selectedConnection = model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(Workspace) then
			SelectionController:Clear()
		end
	end)

	SelectionController:Refresh()
	SelectionController.SelectionChanged:Fire(model)
end

-- Kontext-Menü des ausgewählten Objekts neu aufbauen (z. B. nach Zustandswechsel)
function SelectionController:Refresh()
	local model = selected
	if not model then
		return
	end
	local title = model:GetAttribute("DisplayName")
	local description = model:GetAttribute("Description")
	local lines = {}
	if type(description) == "string" then
		table.insert(lines, description)
	end
	for _, provider in infoProviders do
		local ok, text = pcall(provider, model)
		if ok and type(text) == "string" and text ~= "" then
			table.insert(lines, text)
		end
	end
	UIController:ShowContextMenu({
		title = if type(title) == "string" then title else model.Name,
		description = table.concat(lines, "\n"),
		actions = collectActions(model),
		onClosed = function()
			if selected == model then
				SelectionController:Clear(true)
			end
		end,
	})
end

-- fromMenu = true: Das Menü hat sich selbst geschlossen, nicht erneut schließen
function SelectionController:Clear(fromMenu: boolean?)
	if not selected then
		return
	end
	selected = nil
	if selectedConnection then
		selectedConnection:Disconnect()
		selectedConnection = nil
	end
	highlight.Adornee = nil
	highlight.Enabled = false
	if not fromMenu then
		UIController:HideContextMenu()
	end
	SelectionController.SelectionChanged:Fire(nil)
end

-- Auswahl an/aus (z. B. im Bau-Modus)
function SelectionController:SetEnabled(value: boolean)
	enabled = value
	if not value then
		self:Clear()
	end
end

function SelectionController:RegisterActionProvider(provider: ActionProvider)
	table.insert(providers, provider)
end

-- Direkte Aktion beim Antippen (true = erledigt, kein Kontext-Menü)
-- first = true: dieser Handler wird vor allen anderen gefragt (z. B. beim Besuchen)
function SelectionController:RegisterTapHandler(handler: TapHandler, first: boolean?)
	if first then
		table.insert(tapHandlers, 1, handler)
	else
		table.insert(tapHandlers, handler)
	end
end

-- Zusätzliche Info-Zeile im Kontext-Menü
function SelectionController:RegisterInfoProvider(provider: InfoProvider)
	table.insert(infoProviders, provider)
end

local function onTap(screenPosition: Vector2)
	if not enabled then
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {}
	local result = Workspace:Raycast(ray.Origin, ray.Direction * RAY_LENGTH, params)

	local model = if result then findSelectable(result.Instance) else nil
	if model then
		for _, handler in tapHandlers do
			local ok, handled = pcall(handler, model)
			if not ok then
				warn("[SelectionController] Fehler im Tap-Handler: " .. tostring(handled))
			elseif handled then
				SelectionController:Clear()
				return
			end
		end
		SelectionController:Select(model)
	else
		SelectionController:Clear()
	end
end

function SelectionController:Init()
	highlight = Instance.new("Highlight")
	highlight.Name = "SelectionHighlight"
	highlight.FillColor = Theme.Colors.Highlight
	highlight.OutlineColor = Theme.Colors.Highlight
	highlight.FillTransparency = 0.78
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Parent = Workspace.CurrentCamera
end

function SelectionController:Start()
	InputController.Tap:Connect(onTap)
end

return SelectionController
