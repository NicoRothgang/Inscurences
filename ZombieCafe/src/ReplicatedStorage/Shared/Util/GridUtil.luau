--!strict
--[[
	GridUtil  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/GridUtil

	Umrechnung zwischen Grid-Feldern und Welt-Koordinaten.

	Konvention:
	  - origin = CFrame der hinteren linken Café-Ecke auf Höhe der Bodenoberfläche
	  - Felder sind 1-basiert: x läuft entlang +X, z entlang +Z
	  - Feld (1,1) liegt direkt an der Ecke, an der später die zwei Wände zusammentreffen
	  - rot = 0..3 (Vielfache von 90°)
]]

local GameConfig = require(script.Parent.Parent.Configs.GameConfig)

local CELL = GameConfig.Grid.CellSize

local GridUtil = {}
GridUtil.CellSize = CELL

-- Mittelpunkt einer (ggf. mehrfeldrigen) Fläche, deren linke hintere Zelle (x, z) ist
function GridUtil.CellCenter(origin: CFrame, x: number, z: number, sizeX: number?, sizeZ: number?): CFrame
	local sx = sizeX or 1
	local sz = sizeZ or 1
	return origin * CFrame.new((x - 1 + sx / 2) * CELL, 0, (z - 1 + sz / 2) * CELL)
end

-- Welche Zelle liegt unter einem Weltpunkt?
function GridUtil.WorldToCell(origin: CFrame, worldPosition: Vector3): (number, number)
	local localPosition = origin:PointToObjectSpace(worldPosition)
	return math.floor(localPosition.X / CELL) + 1, math.floor(localPosition.Z / CELL) + 1
end

-- Liegt die Fläche vollständig im Grid?
function GridUtil.IsInside(x: number, z: number, sizeX: number, sizeZ: number, gridX: number, gridZ: number): boolean
	return x >= 1 and z >= 1 and x + sizeX - 1 <= gridX and z + sizeZ - 1 <= gridZ
end

-- Größe nach Drehung (bei 90°/270° werden X und Z getauscht)
function GridUtil.RotatedSize(sizeX: number, sizeZ: number, rot: number): (number, number)
	if rot % 2 == 1 then
		return sizeZ, sizeX
	end
	return sizeX, sizeZ
end

-- Rotation als CFrame.
-- Modelle sind so gebaut, dass ihre Vorderseite in Richtung LookVector (-Z) zeigt.
-- rot 0 dreht sie um 180°, damit die Vorderseite in den Raum (+Z, zur Kamera) zeigt.
-- rot 1 -> Vorderseite nach -X, rot 2 -> nach -Z, rot 3 -> nach +X
function GridUtil.RotationCFrame(rot: number): CFrame
	return CFrame.Angles(0, math.rad(180 - 90 * (rot % 4)), 0)
end

return GridUtil
