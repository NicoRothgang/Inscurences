--!strict
--[[
	EffectsController  (ModuleScript)
	Pfad: StarterPlayer/StarterPlayerScripts/Controllers/EffectsController

	"Juicy"-Effekte und Feinschliff:
	  - Effekte vom Server (Remote "Effect"): +Cash / +XP / +Toxin-Popups, Glitzern, Rauch,
	    Infektions-Wolke, Treffer, Sounds
	  - Sounds (Configs/Sounds) über SoundService
	  - Wände zwischen Kamera und Café werden durchsichtig (wenn die Kamera gedreht ist)
	  - Haustiere (Attribut "Bob") hüpfen leicht

	Öffentlich nutzbar (z. B. Raid-Szene):
	  EffectsController:Popup(position, text, color)
	  EffectsController:Burst(position, kind)        kind = "Sparkle" | "Smoke" | "Infect"
	  EffectsController:PlaySound(name)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sounds = require(Shared:WaitForChild("Configs"):WaitForChild("Sounds") :: ModuleScript)
local NumberFormat = require(Shared:WaitForChild("Util"):WaitForChild("NumberFormat") :: ModuleScript)
local Net = require(Shared:WaitForChild("Net") :: ModuleScript)

local UIFolder = script.Parent:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local C = require(UIFolder:WaitForChild("Components") :: ModuleScript)
local CameraController = require(script.Parent:WaitForChild("CameraController") :: ModuleScript)

local EffectsController = {}

local effectsFolder: Folder
local soundCache: { [string]: Sound } = {}

---------------------------------------------------------------------
-- Sounds
---------------------------------------------------------------------
function EffectsController:PlaySound(name: string)
	local config = Sounds[name]
	if not config then
		return
	end
	local sound = soundCache[name]
	if not sound then
		local newSound = Instance.new("Sound")
		newSound.Name = "SFX_" .. name
		newSound.SoundId = config.id
		newSound.Volume = config.volume
		newSound.PlaybackSpeed = config.pitch or 1
		newSound.Parent = SoundService
		soundCache[name] = newSound
		sound = newSound
	end
	pcall(function()
		SoundService:PlayLocalSound(sound :: Sound)
	end)
end

---------------------------------------------------------------------
-- Popups & Partikel
---------------------------------------------------------------------
local function anchorPart(position: Vector3): Part
	local part = Instance.new("Part")
	part.Name = "FX"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Position = position
	part.Parent = effectsFolder
	return part
end

function EffectsController:Popup(position: Vector3, text: string, color: Color3?)
	local part = anchorPart(position)
	local gui: BillboardGui = C.new("BillboardGui", {
		Size = UDim2.new(5, 0, 1.4, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		StudsOffsetWorldSpace = Vector3.zero,
		Adornee = part,
		Parent = part,
	})
	local label = C.label({
		Text = text,
		TextColor3 = color or Theme.Colors.Cash,
		Size = UDim2.fromScale(1, 1),
		Parent = gui,
	}, { maxTextSize = 40, outline = true })
	C.bump(label, 0.4)
	local info = TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.8), { TextTransparency = 1 }):Play()
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		TweenService:Create(stroke, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.8), { Transparency = 1 }):Play()
	end
	task.delay(1.4, function()
		part:Destroy()
	end)
end

function EffectsController:Burst(position: Vector3, kind: string)
	local part = anchorPart(position)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 0
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Lifetime = NumberRange.new(0.6, 1.2)
	emitter.Speed = NumberRange.new(4, 8)
	emitter.Drag = 3
	if kind == "Sparkle" then
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 240, 120))
		emitter.Size = NumberSequence.new(0.8)
		emitter.LightEmission = 1
	elseif kind == "Infect" then
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(120, 230, 80))
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 4) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		emitter.LightEmission = 0.5
		emitter.Lifetime = NumberRange.new(1, 1.6)
	else
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(60, 55, 55))
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 3) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	end
	emitter.Parent = part
	emitter:Emit(if kind == "Infect" then 30 else 18)
	task.delay(2.5, function()
		part:Destroy()
	end)
end

local function onEffect(kind: string, data: any)
	if type(data) ~= "table" then
		data = {}
	end
	local position = if typeof(data.position) == "Vector3" then data.position else nil
	if kind == "cash" and position then
		local amount = tonumber(data.amount) or 0
		local tip = tonumber(data.tip) or 0
		EffectsController:Popup(position, ("+💰%s"):format(NumberFormat.Compact(amount)), Theme.Colors.Cash)
		if tip > 0 then
			task.delay(0.3, function()
				EffectsController:Popup(position + Vector3.new(0, 1.2, 0), ("Trinkgeld +%d"):format(tip), Theme.Colors.Positive)
			end)
		end
		EffectsController:PlaySound("Cash")
	elseif kind == "xp" and position then
		EffectsController:Popup(position + Vector3.new(0, 1, 0), ("+%d XP"):format(tonumber(data.amount) or 0), Theme.Colors.XPFill)
	elseif kind == "toxin" and position then
		EffectsController:Popup(position, ("+🧪%d"):format(tonumber(data.amount) or 0), Theme.Colors.Toxin)
		EffectsController:PlaySound("Collect")
	elseif kind == "sparkle" and position then
		EffectsController:Burst(position, "Sparkle")
		EffectsController:PlaySound("Collect")
	elseif kind == "smoke" and position then
		EffectsController:Burst(position, "Smoke")
		EffectsController:PlaySound("Burnt")
	elseif kind == "infect" and position then
		EffectsController:Burst(position, "Infect")
		EffectsController:Popup(position + Vector3.new(0, 2, 0), "🧟", Theme.Colors.Toxin)
		EffectsController:PlaySound("Infect")
		EffectsController:PlaySound("Groan")
	elseif kind == "hit" and position then
		EffectsController:Popup(position, "💥", Theme.Colors.Danger)
		EffectsController:PlaySound("Hit")
	elseif kind == "sound" and type(data.name) == "string" then
		EffectsController:PlaySound(data.name)
	end
end

---------------------------------------------------------------------
-- Wände ausblenden
---------------------------------------------------------------------
local fadedParts: { [BasePart]: boolean } = {}

local function updateWalls()
	local plot = CameraController:GetPlot()
	local camera = Workspace.CurrentCamera
	if not plot or not camera then
		return
	end
	local cafe = plot:FindFirstChild("Cafe")
	local structure = cafe and cafe:FindFirstChild("Structure")
	local walls = structure and structure:FindFirstChild("Walls")
	local origin = plot:GetAttribute("CafeOrigin")
	if not walls or typeof(origin) ~= "CFrame" then
		return
	end
	-- Blickrichtung der Kamera im Café-Raum
	local offset = origin:VectorToObjectSpace(camera.CFrame.Position - camera.Focus.Position)
	local hideBack = offset.Z < 0
	local hideLeft = offset.X < 0
	for _, part in walls:GetChildren() do
		if part:IsA("BasePart") then
			local side = part:GetAttribute("WallSide")
			local hide = (side == "Back" and hideBack) or (side == "Left" and hideLeft)
			if hide ~= (fadedParts[part] == true) then
				part.LocalTransparencyModifier = if hide then 0.8 else 0
				fadedParts[part] = if hide then true else nil
			end
		end
	end
	for part in fadedParts do
		if not part.Parent then
			fadedParts[part] = nil
		end
	end
end

---------------------------------------------------------------------
-- Haustiere
---------------------------------------------------------------------
type Pet = { model: Model, base: CFrame, key: string }
local pets: { [Model]: Pet } = {}

local function petKey(model: Model): string
	return ("%s|%s|%s"):format(tostring(model:GetAttribute("GridX")), tostring(model:GetAttribute("GridZ")), tostring(model:GetAttribute("Rot")))
end

local function updatePets(time: number)
	local plot = CameraController:GetPlot()
	local cafe = plot and plot:FindFirstChild("Cafe")
	local objects = cafe and cafe:FindFirstChild("Objects")
	if not objects then
		return
	end
	for _, model in objects:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("Bob") then
			local pet = pets[model]
			local key = petKey(model)
			if not pet or pet.key ~= key then
				-- Neu oder vom Server verschoben: aktuelle Position ist die neue Basis
				pet = { model = model, base = model:GetPivot(), key = key }
				pets[model] = pet
			end
			local hop = math.abs(math.sin(time * 2.2)) * 0.25
			model:PivotTo((pet :: Pet).base * CFrame.new(0, hop, 0) * CFrame.Angles(0, math.sin(time * 0.7) * 0.25, 0))
		end
	end
	for model in pets do
		if not model.Parent then
			pets[model] = nil
		end
	end
end

---------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------
function EffectsController:Init()
	effectsFolder = Instance.new("Folder")
	effectsFolder.Name = "LocalEffects"
	effectsFolder.Parent = Workspace
end

function EffectsController:Start()
	Net.Event("Effect").OnClientEvent:Connect(onEffect)
	Net.Event("Notify").OnClientEvent:Connect(function(_message: any, kind: any)
		if kind == "levelup" then
			EffectsController:PlaySound("LevelUp")
		elseif kind == "error" then
			EffectsController:PlaySound("Error")
		end
	end)

	local accumulator = 0
	RunService.RenderStepped:Connect(function(dt: number)
		accumulator += dt
		if accumulator >= 0.15 then
			accumulator = 0
			updateWalls()
		end
		updatePets(os.clock())
	end)
end

return EffectsController
