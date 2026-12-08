local Unit = {}
Unit.UnitPositions = {}
Unit.PositionChanged = false
Unit.HPChanged = false

local PositionChanged = game.ReplicatedStorage.Events.PositionChanged

local COORD_MULTIPLIER = 5 -- Numbers have accuracy within 0.2
local ORIENTATION_MULTIPLIER = 100 -- Numbers have accuracy within 0.01

function Unit:GetPosition()
	local unit = Unit:FindUnit(self.unitid)
	
	return {
		self.Hash;
		self.Orientation;
		self.X;
		self.Z;
	}
end

function Unit:FindUnit(ID)
	for _, unit in pairs(Unit.UnitPositions) do
		if unit["UnitID"] == ID then
			return unit
		end
	end
end

function Unit:Remove(ID)
	for _, unit in pairs(Unit.UnitPositions) do
		if unit["UnitID"] == ID then
			table.remove(Unit.UnitPositions, unit)
		end
	end
end

function Unit.EncodePositioningData(Hash, Orientation, X, Z)
	-- Orientation has range [0, 2pi)

	Orientation = math.floor(ORIENTATION_MULTIPLIER * Orientation + 0.5)
	X = math.floor(COORD_MULTIPLIER * X + 0.5)
	Z = math.floor(COORD_MULTIPLIER * Z + 0.5)

	return {
		Vector2int16.new(Hash, Orientation),
		Vector2int16.new(X, Z)
	}
end

function Unit.DecodePositioningData(PositioningData)
	local Block1 = PositioningData[1]
	local Block2 = PositioningData[2]

	local Hash = Block1.X
	local Orientation = Block1.Y / ORIENTATION_MULTIPLIER 
	local X = Block2.X / COORD_MULTIPLIER 
	local Z = Block2.Y / COORD_MULTIPLIER 

	return {Hash, Orientation, X, Z}
end 

return Unit
