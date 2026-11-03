--!strict
--[[
	GridPath  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/GridPath

	A*-Wegsuche auf dem Café-Grid (4 Richtungen). Felder mit Objekten sind blockiert.
	Ergebnisse werden pro "Version" der Belegung gecacht – ändert sich das Café,
	wird eine neue Version verwendet und der Cache verworfen.
]]

export type Cell = { x: number, z: number }

local GridPath = {}

local function key(x: number, z: number): number
	return x * 1000 + z
end

local DIRECTIONS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- blocked: { [key] = true }, start/goal sind immer erlaubt (auch wenn blockiert)
function GridPath.Find(sizeX: number, sizeZ: number, blocked: { [number]: any }, start: Cell, goal: Cell): { Cell }?
	if start.x == goal.x and start.z == goal.z then
		return { start }
	end
	local startKey = key(start.x, start.z)
	local goalKey = key(goal.x, goal.z)

	local open: { number } = { startKey }
	local inOpen: { [number]: boolean } = { [startKey] = true }
	local cameFrom: { [number]: number } = {}
	local gScore: { [number]: number } = { [startKey] = 0 }
	local fScore: { [number]: number } = { [startKey] = math.abs(start.x - goal.x) + math.abs(start.z - goal.z) }

	while #open > 0 do
		-- Knoten mit kleinstem f (Grids sind klein, lineare Suche genügt)
		local bestIndex = 1
		for i = 2, #open do
			if fScore[open[i]] < fScore[open[bestIndex]] then
				bestIndex = i
			end
		end
		local current = table.remove(open, bestIndex) :: number
		inOpen[current] = nil

		if current == goalKey then
			local path: { Cell } = {}
			local node: number? = current
			while node do
				table.insert(path, 1, { x = node // 1000, z = node % 1000 })
				node = cameFrom[node]
			end
			return path
		end

		local cx, cz = current // 1000, current % 1000
		for _, direction in DIRECTIONS do
			local nx, nz = cx + direction[1], cz + direction[2]
			local neighbor = key(nx, nz)
			if nx >= 1 and nz >= 1 and nx <= sizeX and nz <= sizeZ and (not blocked[neighbor] or neighbor == goalKey) then
				local tentative = gScore[current] + 1
				if tentative < (gScore[neighbor] or math.huge) then
					cameFrom[neighbor] = current
					gScore[neighbor] = tentative
					fScore[neighbor] = tentative + math.abs(nx - goal.x) + math.abs(nz - goal.z)
					if not inOpen[neighbor] then
						inOpen[neighbor] = true
						table.insert(open, neighbor)
					end
				end
			end
		end
	end
	return nil
end

-- Entfernt Zwischenpunkte auf geraden Strecken (weniger Stopps beim Laufen)
function GridPath.Simplify(path: { Cell }): { Cell }
	if #path <= 2 then
		return path
	end
	local result = { path[1] }
	for i = 2, #path - 1 do
		local previous, current, nextCell = path[i - 1], path[i], path[i + 1]
		local dx1, dz1 = current.x - previous.x, current.z - previous.z
		local dx2, dz2 = nextCell.x - current.x, nextCell.z - current.z
		if dx1 ~= dx2 or dz1 ~= dz2 then
			table.insert(result, current)
		end
	end
	table.insert(result, path[#path])
	return result
end

-- Cache-Objekt
function GridPath.NewCache(): any
	return { version = -1, entries = {} }
end

function GridPath.FindCached(cache: any, version: number, sizeX: number, sizeZ: number, blocked: { [number]: any }, start: Cell, goal: Cell): { Cell }?
	if cache.version ~= version then
		cache.version = version
		cache.entries = {}
	end
	local cacheKey = ("%d,%d>%d,%d"):format(start.x, start.z, goal.x, goal.z)
	local cached = cache.entries[cacheKey]
	if cached ~= nil then
		return if cached == false then nil else cached
	end
	local path = GridPath.Find(sizeX, sizeZ, blocked, start, goal)
	local simplified = if path then GridPath.Simplify(path) else nil
	cache.entries[cacheKey] = simplified or false
	return simplified
end

return GridPath
