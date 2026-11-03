--!strict
--[[
	CameraController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/CameraController

	Feste isometrische Kamera (CameraType = Scriptable):
	  - Blick schräg von oben (Pitch), 45° gedreht (Yaw), kleines FieldOfView -> fast orthografisch
	  - Pannen per Drag (Maus/Finger): Der angefasste Bodenpunkt bleibt unter dem Finger
	  - Zoomen per Mausrad / Pinch / Buttons, Drehen in 90°-Schritten
	  - Weiche Bewegung (exponentielles Lerp) + leichter Nachlauf nach dem Loslassen
	  - Der Fokuspunkt bleibt innerhalb der Grundstücksgrenzen (Plot-Attribute)

	Wartet auf das Player-Attribut "PlotIndex" und richtet sich dann auf das eigene Café aus.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Configs"):WaitForChild("GameConfig") :: ModuleScript)
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal") :: ModuleScript)
local InputController = require(script.Parent:WaitForChild("InputController") :: ModuleScript)

local CFG = GameConfig.Camera
local player = Players.LocalPlayer

local CameraController = {}

-- (plot: Model) – feuert, sobald die Kamera auf das eigene Grundstück ausgerichtet ist
CameraController.PlotReady = Signal.new()

local currentPlot: Model? = nil
local plotConnections: { RBXScriptConnection } = {}
local panEnabled = true
-- Optional: gibt true zurück, wenn ein Drag an dieser Stelle NICHT die Kamera bewegen soll
-- (z. B. weil im Bau-Modus ein Objekt gezogen wird)
local dragBlocker: ((Vector2) -> boolean)? = nil
-- Vorübergehende Kamera-Position (Raid-Szene)
local overrideActive = false
local savedFocus = Vector3.zero

-- Zielwerte (wohin die Kamera will)
local targetFocus = Vector3.zero
local targetDistance: number = CFG.DefaultDistance
local targetYaw: number = CFG.StartYaw
-- Aktuelle, geglättete Werte (was gerade gerendert wird)
local renderFocus = Vector3.zero
local renderDistance: number = CFG.DefaultDistance
local renderYaw: number = CFG.StartYaw

local velocity = Vector3.zero
local boundsMin = Vector3.new(-200, 0, -200)
local boundsMax = Vector3.new(200, 0, 200)
local groundY = 0

-- Drag-Zustand
local dragging = false
local dragAnchor = CFrame.identity
local dragStartFocus = Vector3.zero
local dragStartHit: Vector3? = nil
local lastDragTime = 0

---------------------------------------------------------------------
-- Mathe
---------------------------------------------------------------------
local function smoothing(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

local function buildCFrame(focus: Vector3, yaw: number, distance: number): CFrame
	return CFrame.new(focus)
		* CFrame.Angles(0, math.rad(yaw), 0)
		* CFrame.Angles(-math.rad(CFG.Pitch), 0, 0)
		* CFrame.new(0, 0, distance)
end

local function clampFocus(position: Vector3): Vector3
	return Vector3.new(
		math.clamp(position.X, boundsMin.X, boundsMax.X),
		groundY,
		math.clamp(position.Z, boundsMin.Z, boundsMax.Z)
	)
end

-- Schnittpunkt eines Bildschirmpunkts mit der Bodenebene – berechnet für eine beliebige
-- (auch noch nicht gerenderte) Kamera-CFrame. So bleibt das Pannen exakt, obwohl die
-- echte Kamera geglättet hinterherläuft.
local function screenToGroundFrom(cameraCFrame: CFrame, screenPosition: Vector2): Vector3?
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end
	local viewport = camera.ViewportSize
	if viewport.X <= 0 or viewport.Y <= 0 then
		return nil
	end
	local inset = GuiService:GetGuiInset()
	local point = screenPosition + inset
	local nx = (point.X / viewport.X) * 2 - 1
	local ny = 1 - (point.Y / viewport.Y) * 2
	local tanHalf = math.tan(math.rad(CFG.FieldOfView) / 2)
	local aspect = viewport.X / viewport.Y

	local direction = (
		cameraCFrame.LookVector
		+ cameraCFrame.RightVector * (nx * tanHalf * aspect)
		+ cameraCFrame.UpVector * (ny * tanHalf)
	).Unit

	if math.abs(direction.Y) < 1e-4 then
		return nil
	end
	local t = (groundY - cameraCFrame.Position.Y) / direction.Y
	if t <= 0 then
		return nil
	end
	return cameraCFrame.Position + direction * t
end

---------------------------------------------------------------------
-- Eingaben
---------------------------------------------------------------------
local function onDragBegan(screenPosition: Vector2)
	if not panEnabled then
		return
	end
	local blocker = dragBlocker
	if blocker and blocker(screenPosition) then
		return
	end
	dragAnchor = buildCFrame(targetFocus, targetYaw, targetDistance)
	dragStartFocus = targetFocus
	dragStartHit = screenToGroundFrom(dragAnchor, screenPosition)
	dragging = dragStartHit ~= nil
	velocity = Vector3.zero
	lastDragTime = os.clock()
end

local function onDragMoved(screenPosition: Vector2)
	local startHit = dragStartHit
	if not dragging or not startHit then
		return
	end
	local hit = screenToGroundFrom(dragAnchor, screenPosition)
	if not hit then
		return
	end
	local newFocus = clampFocus(dragStartFocus + (startHit - hit))

	local now = os.clock()
	local dt = now - lastDragTime
	if dt > 1 / 240 then
		local instantVelocity = (newFocus - targetFocus) / dt
		velocity = velocity:Lerp(instantVelocity, 0.4)
		lastDragTime = now
	end
	targetFocus = newFocus
end

local function onDragEnded(_screenPosition: Vector2)
	if not dragging then
		return
	end
	dragging = false
	dragStartHit = nil
	-- Finger stand am Ende still -> kein Nachlauf
	if os.clock() - lastDragTime > 0.08 then
		velocity = Vector3.zero
	elseif velocity.Magnitude > CFG.MaxInertiaSpeed then
		velocity = velocity.Unit * CFG.MaxInertiaSpeed
	end
end

---------------------------------------------------------------------
-- Pro Frame
---------------------------------------------------------------------
local cafeCameraActive = true

local function onRenderStep(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera or not cafeCameraActive then
		return
	end
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end

	-- Tastatur-Pannen
	local keyPan = InputController:GetKeyboardPan()
	if panEnabled and keyPan.Magnitude > 0 then
		local yawRad = math.rad(targetYaw)
		local forward = Vector3.new(-math.sin(yawRad), 0, -math.cos(yawRad))
		local right = Vector3.new(math.cos(yawRad), 0, -math.sin(yawRad))
		local move = (forward * keyPan.Y + right * keyPan.X).Unit
		local speed = CFG.KeyboardPanSpeed * (targetDistance / CFG.DefaultDistance)
		targetFocus = clampFocus(targetFocus + move * speed * dt)
		velocity = Vector3.zero
	elseif not dragging and velocity.Magnitude > 0.05 then
		-- Nachlauf
		targetFocus = clampFocus(targetFocus + velocity * dt)
		velocity *= math.exp(-CFG.InertiaDamping * dt)
	end

	local panRate = if dragging then CFG.DragSmoothing else CFG.PanSmoothing
	renderFocus = renderFocus:Lerp(targetFocus, smoothing(panRate, dt))
	renderDistance += (targetDistance - renderDistance) * smoothing(CFG.ZoomSmoothing, dt)
	renderYaw += (targetYaw - renderYaw) * smoothing(CFG.RotateSmoothing, dt)

	camera.FieldOfView = CFG.FieldOfView
	camera.CFrame = buildCFrame(renderFocus, renderYaw, renderDistance)
	camera.Focus = CFrame.new(renderFocus)
end

---------------------------------------------------------------------
-- Grundstück
---------------------------------------------------------------------
local function readBounds(plot: Model)
	local minValue = plot:GetAttribute("CameraBoundsMin")
	local maxValue = plot:GetAttribute("CameraBoundsMax")
	if typeof(minValue) == "Vector3" and typeof(maxValue) == "Vector3" then
		boundsMin = minValue
		boundsMax = maxValue
		groundY = minValue.Y
	end
end

local function bindPlot(plot: Model)
	for _, connection in plotConnections do
		connection:Disconnect()
	end
	table.clear(plotConnections)

	currentPlot = plot
	readBounds(plot)

	local focus = plot:GetAttribute("CameraFocus")
	local startFocus = if typeof(focus) == "Vector3" then focus else plot:GetPivot().Position
	targetFocus = clampFocus(startFocus)
	targetDistance = CFG.DefaultDistance
	targetYaw = CFG.StartYaw
	-- Sofort hinspringen (kein Flug quer über die Karte)
	renderFocus = targetFocus
	renderDistance = targetDistance
	renderYaw = targetYaw
	velocity = Vector3.zero

	table.insert(
		plotConnections,
		plot:GetAttributeChangedSignal("CameraBoundsMin"):Connect(function()
			if overrideActive then
				return
			end
			readBounds(plot)
			targetFocus = clampFocus(targetFocus)
		end)
	)

	CameraController.PlotReady:Fire(plot)
end

local function tryBindOwnPlot()
	local index = player:GetAttribute("PlotIndex")
	if typeof(index) ~= "number" then
		return
	end
	local plotsFolder = Workspace:WaitForChild("Plots", 30)
	if not plotsFolder then
		warn("[CameraController] Workspace/Plots nicht gefunden")
		return
	end
	local plot = plotsFolder:WaitForChild("Plot_" .. index, 30)
	if plot and plot:IsA("Model") then
		bindPlot(plot)
	end
end

---------------------------------------------------------------------
-- Öffentliche API
---------------------------------------------------------------------
function CameraController:GetPlot(): Model?
	return currentPlot
end

function CameraController:OnPlotReady(callback: (Model) -> ())
	local plot = currentPlot
	if plot then
		task.spawn(callback, plot)
	else
		CameraController.PlotReady:Once(callback)
	end
end

-- Bodenpunkt unter einer Bildschirmposition (mit der aktuell gerenderten Kamera) – z. B. für den Bau-Modus
function CameraController:ScreenToGround(screenPosition: Vector2): Vector3?
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end
	return screenToGroundFrom(camera.CFrame, screenPosition)
end

function CameraController:Rotate(direction: number)
	targetYaw += CFG.RotateStep * (if direction >= 0 then 1 else -1)
end

function CameraController:ZoomBy(factor: number)
	if factor ~= factor or factor <= 0 then
		return
	end
	targetDistance = math.clamp(targetDistance * factor, CFG.MinDistance, CFG.MaxDistance)
end

function CameraController:FocusOn(position: Vector3, distance: number?)
	targetFocus = clampFocus(position)
	velocity = Vector3.zero
	if distance then
		targetDistance = math.clamp(distance, CFG.MinDistance, CFG.MaxDistance)
	end
end

-- Pannen aus (z. B. wenn im Bau-Modus ein Objekt gezogen wird)
function CameraController:SetPanEnabled(value: boolean)
	panEnabled = value
	if not value then
		dragging = false
		dragStartHit = nil
		velocity = Vector3.zero
	end
end

-- Kamera vorübergehend woanders hinsetzen (z. B. Raid-Szene). ClearOverride kehrt zum Café zurück.

function CameraController:SetOverride(focus: Vector3, halfSize: Vector3, distance: number?)
	if not overrideActive then
		savedFocus = targetFocus
	end
	overrideActive = true
	boundsMin = focus - halfSize
	boundsMax = focus + halfSize
	groundY = focus.Y
	targetFocus = Vector3.new(focus.X, groundY, focus.Z)
	renderFocus = targetFocus
	targetDistance = math.clamp(distance or CFG.DefaultDistance, CFG.MinDistance, CFG.MaxDistance)
	renderDistance = targetDistance
	targetYaw = CFG.StartYaw
	renderYaw = targetYaw
	velocity = Vector3.zero
end

function CameraController:ClearOverride()
	if not overrideActive then
		return
	end
	overrideActive = false
	local plot = currentPlot
	if plot then
		readBounds(plot)
	end
	targetFocus = clampFocus(savedFocus)
	renderFocus = targetFocus
	targetDistance = CFG.DefaultDistance
	renderDistance = targetDistance
	velocity = Vector3.zero
end

-- Café-Kamera an/aus. Aus = normale Roblox-Kamera, die dem Avatar folgt (Zutaten-Welt).
function CameraController:SetCafeCameraActive(active: boolean)
	cafeCameraActive = active
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if active then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = CFG.FieldOfView
	else
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
end

function CameraController:IsCafeCameraActive(): boolean
	return cafeCameraActive
end

-- Aktuelle Kameradrehung in Grad (für Wand-Ausblendung)
function CameraController:GetYaw(): number
	return renderYaw
end

-- Funktion, die einzelne Drags vom Pannen ausnimmt (nil = alle Drags pannen)
function CameraController:SetDragBlocker(blocker: ((Vector2) -> boolean)?)
	dragBlocker = blocker
end

function CameraController:Start()
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = CFG.FieldOfView
	end

	InputController.DragBegan:Connect(onDragBegan)
	InputController.DragMoved:Connect(onDragMoved)
	InputController.DragEnded:Connect(onDragEnded)
	InputController.Zoom:Connect(function(factor: number)
		CameraController:ZoomBy(factor)
	end)
	InputController.Rotate:Connect(function(direction: number)
		CameraController:Rotate(direction)
	end)

	RunService:BindToRenderStep("CafeCamera", Enum.RenderPriority.Camera.Value + 1, onRenderStep)

	player:GetAttributeChangedSignal("PlotIndex"):Connect(tryBindOwnPlot)
	tryBindOwnPlot()
end

return CameraController
