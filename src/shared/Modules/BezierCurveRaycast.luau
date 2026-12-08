local newCast = {}
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local TakeDamage = game.ReplicatedStorage.Events:FindFirstChild("TakeDamage")
local PlayerTakeDamage = game.ReplicatedStorage.Events:WaitForChild("PlayerTakeDamage")

local function Bezier(a, b, c, t)
	return (1 - t)^2 * a + 2 * (1 - t) * t * b + t^2 * c
end

local function BezierDerivative(a, b, c, t)
	return 2 * (1 - t) * (b - a) + 2 * t * (c - b)
end

function newCast.cast(origin, endPosition, topPosition, playerUnit, object)
	-- Randomize topPosition Y
	local distance = (origin - endPosition).Magnitude
	topPosition = Vector3.new(topPosition.X, 0, topPosition.Z) + Vector3.new(math.random(1, 2), distance * 0.1, math.random(1, 2))

	local isHit = false
	local part = game.ReplicatedStorage.TempObjects:FindFirstChild(object):Clone()
	part.Parent = workspace.TempParts

	-- Handle Model vs Part
	local mainPart = part
	if part:IsA("Model") then
		if not part.PrimaryPart then
			local foundPart = part:FindFirstChild("Handle") or part:FindFirstChild("Main") or part:GetChildren()[1]
			if foundPart and foundPart:IsA("BasePart") then
				part.PrimaryPart = foundPart
			end
		end
		mainPart = part.PrimaryPart or part:GetChildren()[1]
	end

	-- Raycast parameters
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = {playerUnit, workspace.TempParts}

	local lastPosition = origin
	local startTime = tick()
	local flightDuration = distance * 0.003 -- Adjust this multiplier to control speed (lower = faster)

	local function handleHit(result, hitPosition)
		isHit = true

		-- Get the target's current position and calculate relative offset
		local targetPart = result.Instance
		local hitOffset = hitPosition - targetPart.Position

		-- Use the exact hit position from raycast
		if part:IsA("Model") then
			part:SetPrimaryPartCFrame(CFrame.new(hitPosition, hitPosition + (hitPosition - lastPosition).Unit))
		else
			part.Position = hitPosition
		end

		-- Create weld constraint IMMEDIATELY to prevent further movement desync
		local newWeld = Instance.new("WeldConstraint")
		newWeld.Part0 = targetPart
		newWeld.Part1 = mainPart
		newWeld.Parent = targetPart

		-- IMMEDIATE gap fix - force the spear to stick to the target's surface
		local connectionToTarget = targetPart.CFrame:ToObjectSpace(CFrame.new(hitPosition))

		-- Force the spear to maintain this relative position
		local connection
		connection = RunService.Heartbeat:Connect(function()
			if targetPart.Parent and mainPart.Parent then
				local newWorldPosition = targetPart.CFrame:ToWorldSpace(connectionToTarget).Position
				if part:IsA("Model") then
					part:SetPrimaryPartCFrame(CFrame.new(newWorldPosition, newWorldPosition + (hitPosition - lastPosition).Unit))
				else
					part.Position = newWorldPosition
				end
			else
				connection:Disconnect()
			end
		end)

		-- Disconnect the positioning loop after a short time (let weld take over)
		task.delay(0.1, function()
			if connection then
				connection:Disconnect()
			end
		end)

		-- Damage logic
		if result.Instance.Name ~= "Highlight" and result.Instance.Name ~= "MovePart" then
			if result.Instance.Name ~= "Scutum" then
				if result.Instance.Parent:FindFirstChild("Humanoid") then
					PlayerTakeDamage:FireServer(playerUnit:GetAttribute("unitid"), result.Instance.Parent) 
				elseif result.Instance.Parent:FindFirstChild("AnimationController") then
					TakeDamage:FireServer(playerUnit:GetAttribute("unitid"), result.Instance.Parent.Parent:GetAttribute("unitid"), result.Instance.Parent.Name)
				end
			end
		end

		-- Clean up after delay
		task.delay(15, function()
			if newWeld.Parent then
				newWeld:Destroy()
			end
			if part.Parent then
				part:Destroy()
			end
		end)
	end

	-- Use RunService for smooth frame-based movement
	local connection
	connection = RunService.Heartbeat:Connect(function()
		if isHit then
			connection:Disconnect()
			return
		end

		local elapsedTime = tick() - startTime
		local t = math.min(elapsedTime / flightDuration, 1) -- Normalize time to 0-1

		local currentPosition = Bezier(origin, topPosition, endPosition, t)
		local tangentDirection = BezierDerivative(origin, topPosition, endPosition, t)

		-- Improved raycast check with predictive targeting for moving units
		local direction = currentPosition - lastPosition
		if direction.Magnitude > 0 then
			-- Cast a slightly longer ray to catch fast-moving targets
			local extendedDirection = direction * 1.5
			local result = workspace:Raycast(lastPosition, extendedDirection, raycastParams)

			if result then
				-- For moving targets, try to predict where they'll be
				local targetPart = result.Instance
				local targetVelocity = Vector3.new(0, 0, 0)

				-- Try to get velocity from BodyVelocity or similar
				if targetPart.Parent:FindFirstChild("Humanoid") then
					local humanoid = targetPart.Parent.Humanoid
					targetVelocity = humanoid.MoveDirection * humanoid.WalkSpeed
				elseif targetPart:FindFirstChild("BodyVelocity") then
					targetVelocity = targetPart.BodyVelocity.Velocity
				elseif targetPart:FindFirstChild("AssemblyLinearVelocity") then
					targetVelocity = targetPart.AssemblyLinearVelocity
				end

				-- Predict where the target will be
				local deltaTime = 1/60 -- Predict one frame ahead
				local predictedPosition = result.Position + (targetVelocity * deltaTime)

				if targetPart.Name ~= "Highlight" and targetPart.Name ~= "MovePart" then
					handleHit(result, predictedPosition)
					connection:Disconnect()
					return
				end
			end
		end

		-- SPEAR ORIENTATION - improved to handle edge cases
		if tangentDirection.Magnitude > 0.0001 then
			local flightDirection = tangentDirection.Unit
			local rightVector

			-- Better axis selection for orientation
			if math.abs(flightDirection:Dot(Vector3.new(1, 0, 0))) < 0.9 then
				rightVector = Vector3.new(1, 0, 0):Cross(flightDirection).Unit
			else
				rightVector = Vector3.new(0, 0, 1):Cross(flightDirection).Unit
			end

			local upVector = flightDirection
			local lookVector = rightVector:Cross(upVector).Unit

			-- Set position and orientation together for better synchronization
			part.CFrame = CFrame.fromMatrix(currentPosition, rightVector, upVector, lookVector)
		else
			part.Position = currentPosition
		end

		lastPosition = currentPosition

		-- Check if we've reached the end of the trajectory
		if t >= 1 then
			connection:Disconnect()

			-- Handle case where spear reaches end without hitting anything
			if not isHit then
				-- Final position at end of trajectory

				part.Position = endPosition

				-- Clean up after delay even if no hit
				task.delay(15, function()
					if part.Parent then
						part:Destroy()
					end
				end)
			end
		end
	end)
end

return newCast