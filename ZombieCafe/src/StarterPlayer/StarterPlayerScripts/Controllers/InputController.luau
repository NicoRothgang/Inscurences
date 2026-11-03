--!strict
--[[
	InputController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/InputController

	Vereinheitlicht Maus, Touch und Tastatur zu einfachen Signalen:
	  Tap(screenPos)          kurzer Klick / Tipp ohne Bewegung
	  DragBegan(screenPos)    Ziehen beginnt (Startposition)
	  DragMoved(screenPos)    Ziehen läuft
	  DragEnded(screenPos)    Ziehen endet
	  Zoom(factor)            < 1 = reinzoomen, > 1 = rauszoomen (Mausrad, Pinch, +/-)
	  Rotate(direction)       -1 / 1 (Q / E)

	Eingaben, die auf der UI beginnen (gameProcessed), werden ignoriert.
	Bildschirmpositionen sind GUI-Koordinaten (wie InputObject.Position).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Configs"):WaitForChild("GameConfig") :: ModuleScript)
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal") :: ModuleScript)

local DRAG_THRESHOLD: number = GameConfig.Input.DragThreshold
local WHEEL_STEP: number = GameConfig.Camera.WheelZoomStep
local KEY_ZOOM_STEP: number = GameConfig.Camera.ButtonZoomStep

local InputController = {}

InputController.Tap = Signal.new()
InputController.DragBegan = Signal.new()
InputController.DragMoved = Signal.new()
InputController.DragEnded = Signal.new()
InputController.Zoom = Signal.new()
InputController.Rotate = Signal.new()

type Pointer = {
	inputType: Enum.UserInputType,
	touch: InputObject?,
	start: Vector2,
	position: Vector2,
	dragging: boolean,
	allowTap: boolean,
}

local enabled = true
local pointer: Pointer? = nil
local touches: { [InputObject]: Vector2 } = {}
local touchCount = 0
local pinchActive = false
local lastPinchDistance = 0
local keysDown: { [Enum.KeyCode]: boolean } = {}

local PAN_KEYS: { [Enum.KeyCode]: Vector2 } = {
	[Enum.KeyCode.W] = Vector2.new(0, 1),
	[Enum.KeyCode.Up] = Vector2.new(0, 1),
	[Enum.KeyCode.S] = Vector2.new(0, -1),
	[Enum.KeyCode.Down] = Vector2.new(0, -1),
	[Enum.KeyCode.A] = Vector2.new(-1, 0),
	[Enum.KeyCode.Left] = Vector2.new(-1, 0),
	[Enum.KeyCode.D] = Vector2.new(1, 0),
	[Enum.KeyCode.Right] = Vector2.new(1, 0),
}

local function toVector2(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y)
end

---------------------------------------------------------------------
-- Ein-Zeiger-Logik (Maus oder ein Finger)
---------------------------------------------------------------------
local function beginPointer(position: Vector2, inputType: Enum.UserInputType, touch: InputObject?, allowTap: boolean)
	pointer = {
		inputType = inputType,
		touch = touch,
		start = position,
		position = position,
		dragging = false,
		allowTap = allowTap,
	}
end

local function movePointer(position: Vector2)
	local current = pointer
	if not current then
		return
	end
	current.position = position
	if not current.dragging and (position - current.start).Magnitude >= DRAG_THRESHOLD then
		current.dragging = true
		InputController.DragBegan:Fire(current.start)
	end
	if current.dragging then
		InputController.DragMoved:Fire(position)
	end
end

-- cancelled = true: kein Tap auslösen (z. B. zweiter Finger kam dazu)
local function endPointer(position: Vector2?, cancelled: boolean)
	local current = pointer
	if not current then
		return
	end
	pointer = nil
	local finalPosition = position or current.position
	if current.dragging then
		InputController.DragEnded:Fire(finalPosition)
	elseif not cancelled and current.allowTap then
		InputController.Tap:Fire(finalPosition)
	end
end

---------------------------------------------------------------------
-- Touch / Pinch
---------------------------------------------------------------------
local function getTwoTouches(): (Vector2?, Vector2?)
	local first: Vector2? = nil
	local second: Vector2? = nil
	for _, position in touches do
		if not first then
			first = position
		elseif not second then
			second = position
			break
		end
	end
	return first, second
end

local function updatePinch()
	local a, b = getTwoTouches()
	if not a or not b then
		return
	end
	local distance = (a - b).Magnitude
	if lastPinchDistance > 0 and distance > 0 then
		InputController.Zoom:Fire(lastPinchDistance / distance)
	end
	lastPinchDistance = distance
end

---------------------------------------------------------------------
-- Event-Handler
---------------------------------------------------------------------
local function onInputBegan(input: InputObject, gameProcessed: boolean)
	local inputType = input.UserInputType

	if inputType == Enum.UserInputType.Keyboard then
		if gameProcessed or not enabled then
			return
		end
		local key = input.KeyCode
		if PAN_KEYS[key] then
			keysDown[key] = true
		elseif key == Enum.KeyCode.Q then
			InputController.Rotate:Fire(-1)
		elseif key == Enum.KeyCode.E then
			InputController.Rotate:Fire(1)
		elseif key == Enum.KeyCode.Equals or key == Enum.KeyCode.KeypadPlus then
			InputController.Zoom:Fire(KEY_ZOOM_STEP)
		elseif key == Enum.KeyCode.Minus or key == Enum.KeyCode.KeypadMinus then
			InputController.Zoom:Fire(1 / KEY_ZOOM_STEP)
		end
		return
	end

	if gameProcessed or not enabled then
		return
	end

	if inputType == Enum.UserInputType.MouseButton1 or inputType == Enum.UserInputType.MouseButton2 then
		if pointer then
			return
		end
		-- Rechte Maustaste: nur ziehen, nie auswählen
		beginPointer(toVector2(input), inputType, nil, inputType == Enum.UserInputType.MouseButton1)
	elseif inputType == Enum.UserInputType.Touch then
		touches[input] = toVector2(input)
		touchCount += 1
		if touchCount == 1 and not pinchActive then
			beginPointer(toVector2(input), inputType, input, true)
		elseif touchCount >= 2 then
			-- Zweiter Finger: Ziehen/Tippen abbrechen, Pinch-Zoom starten
			endPointer(nil, true)
			pinchActive = true
			lastPinchDistance = 0
			updatePinch()
		end
	end
end

local function onInputChanged(input: InputObject, gameProcessed: boolean)
	local inputType = input.UserInputType

	if inputType == Enum.UserInputType.MouseMovement then
		local current = pointer
		if current and current.inputType ~= Enum.UserInputType.Touch then
			movePointer(toVector2(input))
		end
	elseif inputType == Enum.UserInputType.MouseWheel then
		if gameProcessed or not enabled then
			return
		end
		local direction = input.Position.Z
		if direction ~= 0 then
			InputController.Zoom:Fire(WHEEL_STEP ^ direction)
		end
	elseif inputType == Enum.UserInputType.Touch then
		if not touches[input] then
			return
		end
		touches[input] = toVector2(input)
		if pinchActive then
			updatePinch()
		else
			local current = pointer
			if current and current.touch == input then
				movePointer(toVector2(input))
			end
		end
	end
end

local function onInputEnded(input: InputObject, _gameProcessed: boolean)
	local inputType = input.UserInputType

	if inputType == Enum.UserInputType.Keyboard then
		keysDown[input.KeyCode] = nil
	elseif inputType == Enum.UserInputType.MouseButton1 or inputType == Enum.UserInputType.MouseButton2 then
		local current = pointer
		if current and current.inputType == inputType then
			endPointer(toVector2(input), false)
		end
	elseif inputType == Enum.UserInputType.Touch then
		if not touches[input] then
			return
		end
		touches[input] = nil
		touchCount = math.max(0, touchCount - 1)
		local current = pointer
		if current and current.touch == input then
			endPointer(toVector2(input), false)
		end
		if touchCount < 2 then
			lastPinchDistance = 0
		end
		if touchCount == 0 then
			-- Erst wenn alle Finger weg sind, wieder normales Ziehen erlauben (verhindert Sprünge)
			pinchActive = false
		end
	end
end

---------------------------------------------------------------------
-- Öffentliche API
---------------------------------------------------------------------

-- Gedrückte Pfeil-/WASD-Tasten als Richtung (x = rechts, y = vorwärts)
function InputController:GetKeyboardPan(): Vector2
	if not enabled or UserInputService:GetFocusedTextBox() then
		return Vector2.zero
	end
	local direction = Vector2.zero
	for key in keysDown do
		local vector = PAN_KEYS[key]
		if vector then
			direction += vector
		end
	end
	return direction
end

function InputController:IsDragging(): boolean
	local current = pointer
	return current ~= nil and current.dragging
end

-- Alle Welt-Eingaben an/aus (z. B. während ein Vollbild-Menü offen ist)
local menuEnabled = true
local worldEnabled = true

local function applyEnabled()
	enabled = menuEnabled and worldEnabled
	if not enabled then
		endPointer(nil, true)
		table.clear(keysDown)
	end
end

function InputController:SetEnabled(value: boolean)
	menuEnabled = value
	applyEnabled()
end

-- Café-Steuerung aus, solange man in der Zutaten-Welt mit dem Avatar unterwegs ist
function InputController:SetWorldEnabled(value: boolean)
	worldEnabled = value
	applyEnabled()
end

function InputController:IsEnabled(): boolean
	return enabled
end

function InputController:Start()
	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputChanged:Connect(onInputChanged)
	UserInputService.InputEnded:Connect(onInputEnded)
	UserInputService.WindowFocusReleased:Connect(function()
		endPointer(nil, true)
		table.clear(keysDown)
		table.clear(touches)
		touchCount = 0
		pinchActive = false
	end)
end

return InputController
