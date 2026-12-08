local AttackManager = {}
AttackManager.__index = AttackManager

function AttackManager.new(units, spacing)
	local self = setmetatable({}, AttackManager)
	self.Units = units
	self.Spacing = spacing
	return self
end

function AttackManager:findPosition(centerPosition, directionVector)
	local Positions = {}
	local Forward = directionVector.Unit
	local Right = Vector3.new(-Forward.X, 0, Forward.Z) -- Correct perpendicular

	local spacing = self.Spacing or 4

	for _, unit in pairs(self.Units) do
		local soldierCount = unit.NumberOfSoldiers
		local columns = 3
		local rows = math.ceil(soldierCount / columns)

		for i = 1, soldierCount do
			local row = math.floor((i - 1) / columns)
			local col = (i - 1) % columns

			-- Offset each soldier in grid formation
			local offset = (Right * ((col - (columns - 1) / 2) * spacing)) + (Forward * ((row - (rows - 1) / 2) * spacing))
			local finalPosition = centerPosition + offset

			table.insert(Positions, finalPosition)
		end
	end 

	return Positions
end

return AttackManager
