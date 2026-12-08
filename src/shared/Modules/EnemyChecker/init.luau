module = {}
local CELL_POINTS = {}
local cellSize = nil
local Units = require(game.ServerScriptService.UnitEncoder)
module.cells = {}
module.unitToCell = {}

module.CELL_X = 1
module.CELL_Y = 2
module.CELL_Z = 3

local cell_X, cell_Y, cell_Z = 48, 48, 48 
local CELL_X, CELL_Y, CELL_Z = 48, 48, 48
module.cellSize = nil

-- Set the size of your swarm module (must be > 0)
function module.setCellSize(size)
	if module.cellSize ~= nil then
		warn("Cell size already set; setCellSize() will be ignored.")
		return
	end
	assert(type(size) == "number" and size > 0, "cellSize must be a positive number")
	module.cellSize = size
	cell_X, cell_Y, cell_Z = size, size, size -- Keep grid cells synchronized with cellSize
end

-- Helper: normalize a decoded position into {x,y,z} numbers (safe)
local function normalizePos(decoded)
	if not decoded then return {0, 0, 0} end

	-- Handle different return formats from DecodePositioningData
	if type(decoded) == "table" then
		-- If it's a Vector3
		if decoded.X and decoded.Y and decoded.Z then
			return {decoded.X, decoded.Y, decoded.Z}
		end
		-- If it's array-like
		if type(decoded[1]) == "number" then
			return {
				decoded[1] or 0,
				decoded[2] or 0,
				decoded[3] or 0
			}
		end
		-- If it has named keys
		return {
			decoded.x or 0,
			decoded.y or 0,
			decoded.z or 0
		}
	end

	return {0, 0, 0}
end

-- Convert a position Vector-like or decoded table into cell coordinates {x,y,z}
function module.calculateCell(unit)
	if module.cellSize == nil then
		error("setCellSize() must be called before calculateCell()", 2)
	end

	-- More robust position extraction
	local pivot
	if unit["Position"] and unit["Orientation"] then
		pivot = Units.DecodePositioningData({ unit["Orientation"], unit["Position"] })
	elseif unit["Position"] then
		-- Try just position if orientation not available
		pivot = Units.DecodePositioningData({ unit["Position"] })
	else
		warn("Unit missing position data:", unit)
		return {0, 0, 0}
	end

	local pos = normalizePos(pivot)

	-- Use consistent floor division for all coordinates
	local cx = math.floor(pos[1] / module.cellSize)
	local cy = math.floor(pos[2] / module.cellSize)
	local cz = math.floor(pos[3] / module.cellSize)

	return { cx, cy, cz }
end

local function cellToKey(cell)
	return tostring(cell[module.CELL_X]) .. "," .. tostring(cell[module.CELL_Y]) .. "," .. tostring(cell[module.CELL_Z])
end

local function keyToCell(key)
	local parts = string.split(key, ",")
	if #parts >= 3 then
		return { tonumber(parts[1]), tonumber(parts[2]), tonumber(parts[3]) }
	end
	return {0, 0, 0}
end

-- Remove unit reference from a given cell array, and clean up empty cells table entry
function module.deleteUnitFromCell(unit, cell)
	if not cell then return end
	local key = cellToKey(cell)
	local list = module.cells[key]
	if not list then return end

	for i = #list, 1, -1 do
		if list[i] == unit then
			table.remove(list, i)
			break
		end
	end

	-- If cell array empty, remove it to keep module.cells small
	if #list == 0 then
		module.cells[key] = nil
	end
end

function module.deleteUnit(unit)
	local cell = module.unitToCell[unit]
	if not cell then return end
	module.deleteUnitFromCell(unit, cell)
	module.unitToCell[unit] = nil
end

-- Update / insert a unit into the correct cell (call whenever unit moves/spawns/dies)
function module.updateUnitCell(unit)
	if module.cellSize == nil then
		error("setCellSize() must be called before updateUnitCell()", 2)
	end

	local prev = module.unitToCell[unit]
	local cur = module.calculateCell(unit)

	-- Fast compare - fixed to handle nil values properly
	if prev and cur and prev[1] == cur[1] and prev[2] == cur[2] and prev[3] == cur[3] then
		return -- unchanged
	end

	-- Remove from previous
	if prev then
		module.deleteUnitFromCell(unit, prev)
	end

	-- Insert into current
	local key = cellToKey(cur)
	if not module.cells[key] then
		module.cells[key] = {}
	end
	table.insert(module.cells[key], unit)
	module.unitToCell[unit] = cur
end

-- Fixed: Return list of keys around originCell that are within 'searchRadius' (in world units)
local function getNearbyKeys(originCell, searchRadius)
	if not (module.cellSize and originCell) then
		warn("getNearbyKeys prerequisites not met - cellSize:", module.cellSize, "originCell:", originCell)
		return {}
	end

	local keys = {}
	local cellRadius = math.ceil(searchRadius / module.cellSize)

	local ox, oy, oz = originCell[1], originCell[2], originCell[3]

	-- Fixed: Ensure we're checking a reasonable number of cells
	for x = ox - cellRadius, ox + cellRadius do
		for y = oy - cellRadius, oy + cellRadius do
			for z = oz - cellRadius, oz + cellRadius do
				local key = tostring(x) .. "," .. tostring(y) .. "," .. tostring(z)
				table.insert(keys, key)
			end
		end
	end

	return keys
end

-- Fixed distance calculation functions
local function distance2D(posA, posB)
	local dx = posA[1] - posB[1]
	local dz = posA[3] - posB[3]
	return math.sqrt(dx * dx + dz * dz)
end

local function distance3D(posA, posB)
	local dx = posA[1] - posB[1]
	local dy = (posA[2] or 0) - (posB[2] or 0)
	local dz = posA[3] - posB[3]
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Improved findClosestUnit with better error handling and debugging
function module.findClosestUnit(originUnit, meleeRange, spearMinRange, spearMaxRange, compareFunc, filterFunc, unitOwner)
	-- Defensively coerce numeric ranges
	meleeRange = tonumber(meleeRange) or 0
	spearMinRange = tonumber(spearMinRange) or 0
	spearMaxRange = tonumber(spearMaxRange) or 0

	-- Quick early exits
	if not originUnit then 
		warn("findClosestUnit: originUnit is nil")
		return {} 
	end
	if module.cellSize == nil then 
		error("setCellSize() must be called before findClosestUnit()", 2) 
	end

	-- Decode origin position with better error handling
	local originDecoded
	local success, error_msg = pcall(function()
		originDecoded = Units.DecodePositioningData({ originUnit["Orientation"], originUnit["Position"] })
	end)

	if not success then
		warn("Failed to decode origin position:", error_msg)
		return {}
	end

	local originPos = normalizePos(originDecoded)


	-- Compute origin cell and neighborhood to search
	local originCell = module.calculateCell(originUnit)

	local maxRange = math.max(meleeRange, spearMaxRange)
	local nearbyKeys = getNearbyKeys(originCell, maxRange)
	
	local meleeTargets = {}
	local spearTargets = {}
	local unitsChecked = 0

	local function getDistanceSafely(unit)
		local success, unitDecoded = pcall(function()
			return Units.DecodePositioningData({ unit["Orientation"], unit["Position"] })
		end)

		if not success then
			warn("Failed to decode unit position:", unitDecoded)
			return math.huge
		end

		local unitPos = normalizePos(unitDecoded)

		-- Prefer compareFunc result if valid numeric
		if compareFunc then
			local ok2, cmp = pcall(function()
				return compareFunc(originUnit, unit, originPos, unitPos)
			end)
			if ok2 and type(cmp) == "number" and cmp == cmp then -- not NaN
				return math.abs(cmp)
			end
		end

		return distance2D(originPos, unitPos)
	end

	local function checkAndAssignTarget(unit)
		if unit == originUnit then return end

		unitsChecked = unitsChecked + 1

		-- Apply filter if provided
		if filterFunc then
			local unitID = unit["UnitID"] or unit.UnitID or "unknown"
			if not filterFunc(unitID, unitOwner) then
				return
			end
		end

		local distance = getDistanceSafely(unit)

		-- Debug output
		if unitsChecked <= 5 then -- Only show first few to avoid spam
			--print("Unit", unitsChecked, "distance:", distance, "melee range:", meleeRange, "spear range:", spearMinRange, "-", spearMaxRange)
		end

		-- Melee priority
		if distance <= meleeRange then
			unit["typeOfAttack"] = "Melee"
			unit["calculatedDistance"] = distance
			table.insert(meleeTargets, unit)
			return
		end

		-- Spear check (only if origin can throw spears)
		local canThrowSpears = originUnit["AttackPattern"] == "Spear Throw" or originUnit.AttackPattern == "Spear Throw"
		if canThrowSpears and distance >= spearMinRange and distance <= spearMaxRange then
			unit["typeOfAttack"] = "Spear"
			unit["calculatedDistance"] = distance
			table.insert(spearTargets, unit)
			return
		end
	end

	-- Iterate only nearby cells
	local cellsWithUnits = 0
	for _, key in ipairs(nearbyKeys) do
		local list = module.cells[key]
		if list and #list > 0 then
			cellsWithUnits = cellsWithUnits + 1
			for _, unit in ipairs(list) do
				local ok, err = pcall(function()
					checkAndAssignTarget(unit)
				end)
				if not ok then
					warn("Error checking unit during findClosestUnit:", err)
				end
			end
		end
	end

	-- Stable sort by stored distance
	local function sortByDistance(a, b)
		local da = a["calculatedDistance"] or getDistanceSafely(a)
		local db = b["calculatedDistance"] or getDistanceSafely(b)
		return da < db
	end

	table.sort(meleeTargets, sortByDistance)
	table.sort(spearTargets, sortByDistance)

	if #meleeTargets > 0 then
		return meleeTargets
	elseif #spearTargets > 0 then
		return spearTargets
	else
		return {}
	end
end

-- Rest of the functions remain the same but with better error handling
function module.CreateGrid()
	local Target = workspace:WaitForChild("Baseplate")
	local startingCorner = (Target.CFrame * CFrame.new(Target.Size.X / 2, Target.Size.Y / 2, Target.Size.Z / 2))

	local function createCell(Position, Factor)
		local newPos = Position - Vector3.new(0, 0, cell_Z * Factor)
		table.insert(CELL_POINTS, {Vector2int16.new(newPos.X, newPos.Z), #CELL_POINTS + 1})
	end

	for d = 1, math.floor(Target.Size.X / cell_X), 1 do
		for i = 1, Target.Size.Z / cell_Z, 1 do
			createCell((startingCorner - Vector3.new(cell_X * d, 0, 0)), i)
		end
	end 
end

function module.findNearestPoint(Position)
	if #CELL_POINTS == 0 then
		warn("No cell points available")
		return nil
	end

	local nearestPoint = CELL_POINTS[1]
	local shortestDistanceSquared = math.huge

	for _, point in pairs(CELL_POINTS) do
		local dx = Position.X - point[1].X
		local dy = Position.Y - point[1].Y
		local distanceSquared = dx * dx + dy * dy

		if distanceSquared < shortestDistanceSquared then
			shortestDistanceSquared = distanceSquared
			nearestPoint = point
		end
	end

	return nearestPoint
end

function module.EncodePosition(Position)
	local returnPosition = Vector2int16.new(0, 0)
	local x = 0
	local y = 0

	if Position.X > 0 then
		x = Position.X + (CELL_X / 2)
	elseif Position.X < 0 then
		x = -Position.X
	elseif Position.X == 0 then
		x = CELL_X / 2
	end

	if Position.Y > 0 then
		y = Position.Y + (CELL_Z / 2)
	elseif Position.Y < 0 then
		y = -Position.Y
	elseif Position.Y == 0 then
		y = CELL_Z / 2
	end

	returnPosition = Vector2int16.new(x, y)
	return returnPosition
end

return module