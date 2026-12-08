local Movement = {}
local CELL_POINTS = {}
local currentMovements = {}
local currentAnimations = {}
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
-- Pre-calculate constants
local MATH_PI = math.pi
local ARRIVAL_THRESHOLD = 0.5
local DIRECTION_THRESHOLD = 0.05
local HITBOX_CORRECTION_THRESHOLD = 15
local MIN_CORRECTION_DISTANCE = 0.5
local MAX_CORRECTION_TIME = 1.0

-- Reusable objects to reduce garbage collection
local tempVector3 = Vector3.new()
local tempCFrame = CFrame.new()
local cell_X, cell_Y, cell_Z = 48, 48, 48

-- Helper: cleanup a movement record
local function cleanupMovement(movementRecord)
	if movementRecord.Tween then movementRecord.Tween:Cancel() end
	if movementRecord.Heartbeat then movementRecord.Heartbeat:Disconnect() end
	if movementRecord.Connection then movementRecord.Connection:Disconnect() end
	if movementRecord.Target and movementRecord.Target.isMoving then
		movementRecord.Target.isMoving.Value = false
	end
end

-- Helper: find soldier's animation table
local function findAnimTable(Object)
	for _, v in pairs(currentAnimations) do
		if v[1] == Object:GetAttribute("SoldierID") then
			return v
		end
	end
end

-- Helper: setup animations if they don't exist
local function setUpAnims(Object)
	local newAnimTable = {Animations = {}, Object:GetAttribute("SoldierID")}
	if Object.Parent:FindFirstChild("Animations") then
		for _, v in pairs(Object.Parent.Animations:GetDescendants()) do
			if v:IsA("Animation") and string.find(v.Name, "Walk") then
				local splitString = string.split(v.Name, "Walk")
				newAnimTable.Animations[splitString[1]..splitString[2]] = Object.AnimationController:LoadAnimation(v)
			end
		end
	end
	for _, v in pairs(newAnimTable.Animations) do v:Play(0, 0.01, 0) end
	table.insert(currentAnimations, newAnimTable)
end

-- Helper: stop all animations for a soldier
function Movement.stopAnimations(Object)
	local AnimationsTable = findAnimTable(Object)
	if AnimationsTable and AnimationsTable.Animations then
		for _, animTrack in pairs(AnimationsTable.Animations) do
			animTrack:AdjustWeight(0)
		end
	end
end

-- Helper: find hitbox by soldier ID and name
local function findHitbox(id, index)
	for _, v in pairs(workspace.TempParts:GetChildren()) do
		if v.Name == "Hitbox" and v:FindFirstChild("Value") then
			if v.Value.Value == id..", "..index then
				return v
			end
		end
	end
end

-- Fixed orientation calculation function
local function calculateOrientation(fromPosition, toPosition, orientationInput)
	local targetRotation = 0

	if orientationInput then
		local orientationType = typeof(orientationInput)

		if orientationType == "number" then
			-- Direct angle in radians
			targetRotation = orientationInput

		elseif orientationType == "CFrame" then
			-- Extract Y rotation from CFrame properly
			local _, yRot, _ = orientationInput:ToEulerAnglesYXZ()
			targetRotation = yRot

		elseif orientationType == "Vector3" then
			-- Check if it's a direction vector (unit length) or a position
			if math.abs(orientationInput.Magnitude - 1) < 0.1 then
				-- It's a direction vector - convert to angle
				targetRotation = math.atan2(orientationInput.X, orientationInput.Z)
			else
				-- It's a position to look at
				local lookDirection = (orientationInput - fromPosition).Unit
				targetRotation = math.atan2(lookDirection.X, lookDirection.Z)
			end
		end
	else
		-- Default: face the direction of movement
		local moveDirection = (toPosition - fromPosition).Unit
		targetRotation = math.atan2(moveDirection.X, moveDirection.Z)
	end

	return targetRotation
end

function Movement.MoveTo(Object, Location, Orientation, Speed, isAttacking)
	-- Services
	local RunService = game:GetService("RunService")
	local TweenService = game:GetService("TweenService")

	-- Validate input
	if not (Location and Object and Object.PrimaryPart and Object.HumanoidRootPart) then
		warn("[MoveTo] Invalid input parameters!")
		return
	end

	if Object:GetAttribute("FreezeMovement") then return end

	-- Check for isTakedown at function start
	if Object.isTakedown and Object.isTakedown.Value then
		return
	end

	-- Cache references
	local primaryPart = Object.PrimaryPart
	local humanoidRootPart = Object.HumanoidRootPart
	local objectParent = Object.Parent
	local baseSpeed = Speed or 16
	local invBaseSpeed = 1 / baseSpeed
	local initialDistance = (Location - humanoidRootPart.Position).Magnitude
	local TURN_SPEED = math.rad(720) -- 360 degrees per second
	local TURN_THRESHOLD = math.rad(1) -- 5 degrees threshold for considering turn complete
	local ARRIVAL_THRESHOLD = ARRIVAL_THRESHOLD or 3

	if initialDistance < ARRIVAL_THRESHOLD then return end

	-- Cancel existing movements for this object
	for i = #currentMovements, 1, -1 do
		local movement = currentMovements[i]
		if movement.Target == Object then
			if movement.Tween then
				movement.Tween:Cancel()
				movement.Tween:Destroy()
			end
			if movement.Heartbeat then
				movement.Heartbeat:Disconnect()
			end
			Movement.stopAnimations(Object)
			cleanupMovement(movement)
			table.remove(currentMovements, i)
		end
	end

	-- Setup animations
	local AnimationsTable = findAnimTable(Object)
	if not AnimationsTable then
		setUpAnims(Object)
		AnimationsTable = findAnimTable(Object)
	end

	local anims = AnimationsTable and AnimationsTable["Animations"]
	local pilaForward, pilaBackward, pilaLeft, pilaRight
	if anims then
		pilaForward = anims["PilaForward"]
		pilaBackward = anims["PilaBackward"]
		pilaLeft = anims["PilaLeft"]
		pilaRight = anims["PilaRight"]

		for _, animTrack in pairs(anims) do
			if not animTrack.IsPlaying then animTrack:Play() end
			animTrack:AdjustWeight(0)
			animTrack:AdjustSpeed(1)
		end

		if pilaForward then pilaForward:AdjustWeight(1) end
	end

	-- Determine movement and final rotations
	local direction = (Location - primaryPart.Position)
	local movementRotation = math.atan2(-direction.X, -direction.Z)
	local finalRotation
	if Orientation then
		local orientationType = typeof(Orientation)
		if orientationType == "number" then
			finalRotation = Orientation
		elseif orientationType == "CFrame" then
			local _, yRot, _ = Orientation:ToEulerAnglesYXZ()
			finalRotation = yRot
		elseif orientationType == "Vector3" then
			finalRotation = math.atan2(Orientation.X, Orientation.Z)
		end
	else
		finalRotation = movementRotation
	end

	-- Helper function to update animations
	-- Movement record
	local movementRecord = {
		Target = Object,
		Heartbeat = nil,
		isActive = true,
		DesiredPosition = Location,
		DesiredRotationY = movementRotation,
		FinalRotationY = finalRotation,
		isTurning = true,
		isMoving = false,
		Tween = nil,
		lastHitboxCheck = 0
	}

	local function updateAnimations()
		if not anims then return end

		local currentPos = primaryPart.Position
		local movementVector = (movementRecord.DesiredPosition - currentPos).Unit
		local lookVector = primaryPart.CFrame.LookVector

		local forwardDot = lookVector:Dot(movementVector)
		local rightDot = primaryPart.CFrame.RightVector:Dot(movementVector)

		if pilaForward then pilaForward:AdjustWeight(math.max(0, forwardDot)) end
		if pilaBackward then pilaBackward:AdjustWeight(math.max(0, -forwardDot)) end
		if pilaLeft then pilaLeft:AdjustWeight(math.max(0, -rightDot)) end
		if pilaRight then pilaRight:AdjustWeight(math.max(0, rightDot)) end
	end

	local isSelectableValue = objectParent:FindFirstChild("isSelectable")
	local lastIsSelectable = isSelectableValue and isSelectableValue.Value
	local unitid = objectParent:GetAttribute("unitid")
	local objectName = Object.Name
	local isAttackingValue = objectParent:FindFirstChild("isAttacking")
	local lastIsAttacking = isAttackingValue and isAttackingValue.Value

	-- Helper function to get current Y rotation
	local function getCurrentYRotation()
		local _, yRot, _ = primaryPart.CFrame:ToEulerAnglesYXZ()
		return yRot
	end

	-- Helper function to calculate shortest rotation difference
	local function getRotationDifference(current, target)
		local diff = (target - current) % (2 * math.pi)
		return diff > math.pi and diff - 2 * math.pi or diff
	end

	-- Helper function to cleanup movement
	local function cleanupCurrentMovement()
		movementRecord.isActive = false
		if movementRecord.Heartbeat then
			movementRecord.Heartbeat:Disconnect()
			movementRecord.Heartbeat = nil
		end
		Movement.stopAnimations(Object)

		-- Remove from currentMovements table
		for i = #currentMovements, 1, -1 do
			if currentMovements[i] == movementRecord then
				table.remove(currentMovements, i)
				break
			end
		end
	end

	-- Heartbeat to handle movement & rotation together
	movementRecord.Heartbeat = RunService.Heartbeat:Connect(function(deltaTime)
		if not movementRecord.isActive then return end

		-- Check for isTakedown within the loop
		if Object.isTakedown and Object.isTakedown.Value then
			print("TEST23")
			cleanupCurrentMovement()
			return
		end

		local currentPos = primaryPart.Position
		local currentRot = getCurrentYRotation()

		-- Throttled hitbox check (check every 0.1 seconds)
		movementRecord.lastHitboxCheck = movementRecord.lastHitboxCheck + deltaTime
		if movementRecord.lastHitboxCheck >= 0.1 then
			movementRecord.lastHitboxCheck = 0

			-- Replace this section in your hitbox correction code:
			-- The issue is in the hitbox correction section around line 170-200
			-- Replace this section in your hitbox correction code:

			local hitbox = findHitbox(unitid, objectName)
			if hitbox and primaryPart then
				local dist = (hitbox.Position - primaryPart.Position).Magnitude
				if dist > 0.5 and not Object:GetAttribute("CorrectingToHitbox") then
					Object:SetAttribute("CorrectingToHitbox", true)

					-- PROBLEM: The correction is making the soldier move AWAY from the hitbox
					-- Instead, we should move the soldier TO the hitbox position

					-- Simply set the correction target to the hitbox position
					local correctionTarget = Vector3.new(
						hitbox.Position.X,
						primaryPart.Position.Y, -- Keep current Y position
						hitbox.Position.Z
					)
					movementRecord.DesiredPosition = correctionTarget

					-- FIX: The rotation calculation here should match the original calculation
					-- Use the same formula as the initial movementRotation calculation
					local newDirection = Vector3.new(
						correctionTarget.X - currentPos.X,
						0, -- Don't include Y in rotation calculation
						correctionTarget.Z - currentPos.Z
					)

					-- CHANGE THIS LINE to match the original rotation calculation:
					-- OLD: movementRecord.DesiredRotationY = math.atan2(-newDirection.X, -newDirection.Z)
					-- NEW: Use the same formula as line 62 in your original code
					movementRecord.DesiredRotationY = math.atan2(-newDirection.X, -newDirection.Z)

					-- If your soldiers are facing the wrong way during correction, try:
					-- movementRecord.DesiredRotationY = math.atan2(newDirection.X, newDirection.Z)

					-- Reset to turning phase if we need to reorient
					local rotDiff = getRotationDifference(currentRot, movementRecord.DesiredRotationY)
					if math.abs(rotDiff) > TURN_THRESHOLD then
						movementRecord.isTurning = true
						movementRecord.isMoving = false
					end

					Object:SetAttribute("CorrectingToHitbox", false)
				end
			end
		end

		-- Handle turning phase
		if movementRecord.isTurning then
			local targetRot = movementRecord.DesiredRotationY
			local rotDiff = getRotationDifference(currentRot, targetRot)

			if math.abs(rotDiff) > TURN_THRESHOLD then
				-- Smooth rotation with smaller steps
				local rotStep = math.min(math.abs(rotDiff), TURN_SPEED * deltaTime) * math.sign(rotDiff)
				local newRot = currentRot + rotStep
				primaryPart.CFrame = CFrame.new(currentPos) * CFrame.Angles(0, newRot, 0)
			else
				-- Turning complete, start moving
				movementRecord.isTurning = false
				movementRecord.isMoving = true
				-- Set exact rotation to prevent drift
				primaryPart.CFrame = CFrame.new(currentPos) * CFrame.Angles(0, targetRot, 0)
			end
			return
		end

		-- Handle movement phase
		if movementRecord.isMoving then
			local targetPos = movementRecord.DesiredPosition
			local delta = targetPos - currentPos
			local distanceToTarget = delta.Magnitude

			if distanceToTarget > ARRIVAL_THRESHOLD then
				local moveStep = math.min(baseSpeed * deltaTime, distanceToTarget)
				local moveDir = delta.Unit
				local newPos = currentPos + (moveDir * moveStep)

				primaryPart.CFrame = CFrame.new(newPos) * CFrame.Angles(0, getCurrentYRotation(), 0)
				updateAnimations()
			else
				-- Reached destination - snap to final position
				primaryPart.CFrame = CFrame.new(targetPos) * CFrame.Angles(0, getCurrentYRotation(), 0)
				cleanupCurrentMovement()
				return
			end
		end

		-- Selectable transition
		if isSelectableValue then
			local currentSelectable = isSelectableValue.Value
			if lastIsSelectable == false and currentSelectable == true then
				cleanupCurrentMovement()
				return
			end
			lastIsSelectable = currentSelectable
		end

		-- Attacking check
		if isAttackingValue then
			local currentIsAttacking = isAttackingValue.Value
			if lastIsAttacking == false and currentIsAttacking == true then
				cleanupCurrentMovement()
				return
			end
			lastIsAttacking = currentIsAttacking
		end
	end)

	table.insert(currentMovements, movementRecord)
end

function Movement.CleanupAll()
	for i = #currentMovements, 1, -1 do
		cleanupMovement(currentMovements[i])
		currentMovements[i] = nil
	end
	currentMovements = {}
end

function Movement.CreateGrid()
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

function Movement.findNearestPoint(Position)
	local nearestPoint = CELL_POINTS[1]
	if not nearestPoint then return nil end

	local POS = Vector3.new(Position.X, 0, Position.Y)
	local shortestDistance = math.huge

	for _, point in pairs(CELL_POINTS) do
		local CELL_POS = Vector3.new(point[1].X, 0, point[1].Y)
		local distance = (POS - CELL_POS).Magnitude

		if distance < shortestDistance then
			shortestDistance = distance
			nearestPoint = point
		end
	end

	return nearestPoint
end

function Movement.findPoint(ID)
	local point = CELL_POINTS[tonumber(ID)]
	return point and point[1] or nil
end

function Movement.DecodePosition(Position)
	local returnPosition = Vector2int16.new(0, 0)
	local x = 0
	local y = 0

	if Position.X > cell_X / 2 then
		x = Position.X - (cell_X / 2)
	elseif Position.X < cell_X / 2 then
		x = -Position.X
	elseif Position.X == cell_X / 2 then
		x = 0
	end

	if Position.Y > cell_Z / 2 then
		y = Position.Y - (cell_Z / 2)
	elseif Position.Y < cell_Z / 2 then
		y = -Position.Y
	elseif Position.Y == cell_Z / 2 then
		y = 0
	end

	returnPosition = Vector2int16.new(x, y)

	return returnPosition
end

return Movement