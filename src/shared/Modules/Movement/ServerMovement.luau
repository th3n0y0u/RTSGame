local Movement = {}

local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
local TweenService = game:GetService("TweenService")

-- Flocking parameters (match client)
local SEPARATION_RADIUS = 10
local COHESION_WEIGHT = 2
local SEPARATION_WEIGHT = 3
local ALIGNMENT_WEIGHT = 1.0

-- Movement tracking
local currentMovements = {}

-- Compute flocking offset (match client logic)
local function findFlockOffset(selfKey, Index, otherKeys)
	local originPos = Vector2.new(Index[selfKey].X, Index[selfKey].Y)
	local Separation = Vector2.zero
	local Alignment = Vector2.zero
	local Cohesion = Vector2.zero
	local nearby = 0

	for _, key in ipairs(otherKeys) do
		local otherVal = Index[key]
		if otherVal then
			local otherPos = Vector2.new(otherVal.X, otherVal.Y)
			local diff = originPos - otherPos
			local distance = diff.Magnitude
			if distance > 0 and distance < SEPARATION_RADIUS then
				Separation += diff.Unit / distance
				Alignment += (otherPos - originPos).Unit
				Cohesion += otherPos
				nearby += 1
			end
		end
	end

	if nearby > 0 then
		local central = Cohesion / nearby
		Separation /= nearby
		Alignment /= nearby
		Cohesion = (central - originPos)
		if Cohesion.Magnitude > 0 then
			Cohesion = Cohesion.Unit
		end
	end

	return Separation * SEPARATION_WEIGHT + Alignment * ALIGNMENT_WEIGHT + Cohesion * COHESION_WEIGHT
end

-- Hitbox lookup
local function findHitbox(id, index)
	if not workspace:FindFirstChild("TempParts") then
		warn("TempParts not found in workspace")
		return nil
	end

	for _, v in pairs(workspace.TempParts:GetChildren()) do
		if v.Name == "Hitbox" and v:FindFirstChild("Value") then
			local expectedValue = tostring(id) .. ", " .. tostring(index)
			if v.Value.Value == expectedValue then
				return v
			end
		end
	end

	warn("Hitbox not found for:", tostring(id) .. ", " .. tostring(index))
	return nil
end

-- Enhanced pathfinding (match client logic)
local function findPathWithFallbacks(startPos, targetPos)
	local pathConfigs = {
		{
			AgentRadius = 1.5,
			AgentCanJump = false,
			AgentCanClimb = false,
		},
		{
			AgentRadius = 1,
			AgentCanJump = false,
			AgentCanClimb = false,
		},
		{
			AgentRadius = 1,
			AgentCanJump = true,
			AgentCanClimb = false,
		},
		{
			AgentRadius = 0.5,
			AgentCanJump = true,
			AgentCanClimb = true,
		}
	}

	local targetVariations = {
		targetPos,
		targetPos + Vector3.new(math.random(-3, 3), 0, math.random(-3, 3)),
		targetPos + Vector3.new(math.random(-5, 5), 0, math.random(-5, 5)),
	}

	for _, config in ipairs(pathConfigs) do
		for _, targetVariation in ipairs(targetVariations) do
			local path = PathfindingService:CreatePath(config)

			local success, _ = pcall(function()
				path:ComputeAsync(startPos, targetVariation)
			end)

			if success and path.Status == Enum.PathStatus.Success then
				local waypoints = path:GetWaypoints()
				if #waypoints > 0 then
					return waypoints, targetVariation
				end
			end
		end
	end

	-- Fallback to direct path
	return {
		{Position = startPos, Action = Enum.PathWaypointAction.Walk},
		{Position = Vector3.new(targetPos.X, startPos.Y, targetPos.Z), Action = Enum.PathWaypointAction.Walk}
	}, targetPos
end

local function GetTime(Distance, Speed)
	return Distance / Speed
end

-- Cleanup function
local function fullCleanup(Key)
	for i = #currentMovements, 1, -1 do
		local movement = currentMovements[i]
		if movement.Key == Key then
			if movement.Connection then
				movement.Connection:Disconnect()
			end
			for _, tween in ipairs(movement.Tweens) do
				if tween.PlaybackState == Enum.PlaybackState.Playing then
					tween:Cancel()
				end
			end
			movement.Active = false
			table.remove(currentMovements, i)
		end
	end
end

function Movement.MoveTo(Index, Key, startPos, endPos, Time, AppliedUnit, isAttacking)
	-- Check HP at the beginning - don't start movement if unit is dead
	if (AppliedUnit["HP"] and AppliedUnit["HP"] <= 0) or 
		(AppliedUnit["HPofSoldiers"] and AppliedUnit["HPofSoldiers"][Key] and AppliedUnit["HPofSoldiers"][Key] <= 0) then
		warn("Cannot move unit - HP is below 0")
		return
	end

	-- Cleanup any existing movement
	fullCleanup(Key)

	-- Find hitbox
	local hitbox = findHitbox(AppliedUnit["UnitID"], Key)
	if not hitbox then
		warn("Cannot move unit - hitbox not found")
		return
	end

	local hitboxY = hitbox.Position.Y
	local start3D = Vector3.new(startPos.X, hitboxY + 2, startPos.Y)
	local end3D = Vector3.new(endPos.X, hitboxY, endPos.Y)

	-- If attacking, ignore all offsets and just tween straight
	if isAttacking then
		local distance = (hitbox.Position - end3D).Magnitude
		local tweenTime = math.max(GetTime(distance, 16), 0.05)
		local tweenInfo = TweenInfo.new(tweenTime, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)
		local tween = TweenService:Create(hitbox, tweenInfo, {Position = end3D})

		table.insert(currentMovements, {Key = Key, Tweens = {tween}, Active = true, Connection = nil})
		tween:Play()
		tween.Completed:Connect(function()
			hitbox.Position = end3D
			Index[Key] = Vector2int16.new(math.floor(end3D.X), math.floor(end3D.Z))
			for i = #currentMovements, 1, -1 do
				if currentMovements[i].Key == Key then
					table.remove(currentMovements, i)
					break
				end
			end
		end)
		return
	end

	-- ---------------------------------------------
	-- BELOW: NORMAL MOVEMENT LOGIC (with flocking, waypoints, path retries)
	-- Keep everything from the previous version intact
	-- ---------------------------------------------

	local Speed = 16
	local MIN_TWEEN_TIME = 0.05
	local currentPosition = hitbox.Position
	local currentIndex = 1

	local walkSet = {Key = Key, Tweens = {}, Active = true, Connection = nil}
	table.insert(currentMovements, walkSet)

	local otherKeys = {}
	for k, _ in pairs(Index) do
		if k ~= Key then table.insert(otherKeys, k) end
	end

	local lastFlockUpdate = 0
	local FLOCK_UPDATE_INTERVAL = 0.1
	local cachedFlockOffset = Vector3.new(0, 0, 0)
	local PATH_CORRECTION_STRENGTH = 0.3
	local MAX_DEVIATION_DISTANCE = 5
	local PATH_RETRY_INTERVAL = 0.5
	local lastPathAttempt = 0
	local MAX_PATH_RETRIES = 5
	local retryCount = 0
	local waypointData = {}

	local function buildWaypointData(waypoints)
		local data = {}
		local pos = hitbox.Position
		for i, waypoint in ipairs(waypoints) do
			local targetPosition = Vector3.new(waypoint.Position.X, hitboxY, waypoint.Position.Z)
			local distance = (pos - targetPosition).Magnitude
			data[i] = {
				position = targetPosition,
				originalPosition = targetPosition,
				distance = distance,
				time = math.max(GetTime(distance, Speed), MIN_TWEEN_TIME)
			}
			pos = targetPosition
		end
		return data
	end

	local function tryPath()
		local waypoints, finalTarget = findPathWithFallbacks(hitbox.Position, end3D)
		if waypoints and #waypoints > 0 then
			waypointData = buildWaypointData(waypoints)
			currentIndex = 1
			retryCount = 0
			return true
		else
			retryCount += 1
			if retryCount >= MAX_PATH_RETRIES then
				warn("Movement failed - no path found after " .. MAX_PATH_RETRIES .. " retries. Teleporting to target.")
				fullCleanup(Key)
				hitbox.Position = end3D
				Index[Key] = Vector2int16.new(math.floor(end3D.X), math.floor(end3D.Z))
			end
			return false
		end
	end

	if not tryPath() then return end

	local function playNextTween()
		if not walkSet.Active then return end
		if not waypointData[currentIndex] then
			local currentTime = tick()
			if currentTime - lastPathAttempt >= PATH_RETRY_INTERVAL then
				lastPathAttempt = currentTime
				if not tryPath() then return end
			else return end
		end

		local waypointInfo = waypointData[currentIndex]
		local originalTarget = waypointInfo.originalPosition
		local distance = waypointInfo.distance
		local time = waypointInfo.time

		if distance < 0.05 then
			currentIndex += 1
			playNextTween()
			return
		end

		local currentTime = tick()
		if currentTime - lastFlockUpdate > FLOCK_UPDATE_INTERVAL then
			local flockOffset = findFlockOffset(Key, Index, otherKeys)
			local clampedFlockOffset = Vector3.new(
				math.clamp(flockOffset.X, -3, 3),
				0,
				math.clamp(flockOffset.Y, -3, 3)
			)
			local currentPos = hitbox.Position
			local toOriginalPath = originalTarget - currentPos
			local distanceToPath = Vector3.new(toOriginalPath.X, 0, toOriginalPath.Z).Magnitude
			local pathCorrectionForce = Vector3.new(0, 0, 0)
			if distanceToPath > MAX_DEVIATION_DISTANCE then
				pathCorrectionForce = toOriginalPath.Unit * PATH_CORRECTION_STRENGTH * 2
			elseif distanceToPath > 2 then
				pathCorrectionForce = toOriginalPath.Unit * PATH_CORRECTION_STRENGTH
			end
			cachedFlockOffset = clampedFlockOffset + pathCorrectionForce
			lastFlockUpdate = currentTime
		end

		local adjustedTarget = originalTarget + cachedFlockOffset
		if currentIndex == #waypointData then
			cachedFlockOffset = Vector3.new(
				math.clamp(cachedFlockOffset.X, -1, 1),
				0,
				math.clamp(cachedFlockOffset.Z, -1, 1)
			)
			adjustedTarget = end3D
		end

		local tweenInfo = TweenInfo.new(time, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)
		local tween = TweenService:Create(hitbox, tweenInfo, {Position = adjustedTarget})
		table.insert(walkSet.Tweens, tween)
		tween:Play()

		local startTime = currentTime
		local startPos2D = Vector2.new(currentPosition.X, currentPosition.Z)
		local endPos2D = Vector2.new(adjustedTarget.X, adjustedTarget.Z)
		local invTime = 1 / time

		local frameSkip = 0
		local FRAME_SKIP_COUNT = 2

		walkSet.Connection = RunService.Heartbeat:Connect(function()
			if not walkSet.Active then return end
			frameSkip += 1
			if frameSkip < FRAME_SKIP_COUNT then return end
			frameSkip = 0

			if (AppliedUnit["HP"] and AppliedUnit["HP"] <= 0) or 
				(AppliedUnit["HPofSoldiers"] and AppliedUnit["HPofSoldiers"][Key] and AppliedUnit["HPofSoldiers"][Key] <= 0) or
				AppliedUnit["isAttacking"] then
				fullCleanup(Key)
				return
			end

			if AppliedUnit["isHalting"] then
				fullCleanup(Key)
				AppliedUnit["isHalting"] = false
				return
			end

			AppliedUnit.PositionChanged = true
			local alpha = math.clamp((tick() - startTime) * invTime, 0, 1)
			local current = startPos2D:Lerp(endPos2D, alpha)
			Index[Key] = Vector2int16.new(current.X, current.Y)
		end)

		tween.Completed:Connect(function()
			if not walkSet.Active then return end
			if walkSet.Connection then
				walkSet.Connection:Disconnect()
				walkSet.Connection = nil
			end

			currentPosition = originalTarget
			currentIndex += 1

			if currentIndex > #waypointData then
				walkSet.Active = false
				hitbox.Position = end3D
				Index[Key] = Vector2int16.new(math.floor(end3D.X), math.floor(end3D.Z))
				for i = #currentMovements, 1, -1 do
					if currentMovements[i].Key == Key then
						table.remove(currentMovements, i)
						break
					end
				end
				return
			end

			playNextTween()
		end)
	end

	playNextTween()
end


return Movement