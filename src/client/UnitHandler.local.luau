local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Movement = require(game.ReplicatedStorage.Modules.Movement)
local PathfindingService = require(game.ReplicatedStorage.Modules.FastFlow)
local UnitRender = require(game.ReplicatedStorage.Modules.UnitRender)
local BloodEngine = require(game.ReplicatedStorage.Modules.RaycastHitboxV4.BloodEngine)
local UnitFunctions = game.ReplicatedStorage:WaitForChild("UnitModules")
local Events = game.ReplicatedStorage:WaitForChild("Events")
local FindNearestSoldier = Events:WaitForChild("FindNearestSoldier")
local AssignNearestSoldier = Events:WaitForChild("AssignNearestSoldiers")
local OnMove = Events:WaitForChild("OnMove")
local OnHalt = Events:WaitForChild("OnHalt")
local OnTurn = Events:WaitForChild("OnTurn")
local OnFormation = Events:WaitForChild("OnFormation")
local OnCombine = Events:WaitForChild("OnCombine")
local OnSpawn = Events:WaitForChild("OnSpawn")
local OnRout = Events:WaitForChild("OnRout")
local OnReform = Events:WaitForChild("OnReform")
local OnDeath = Events:WaitForChild("OnDeath")
local OnChangeAttack = Events:WaitForChild("OnChangeAttack")
local PositionChanged = Events:WaitForChild("PositionChanged")
local HealthChanged = Events:WaitForChild("HealthChanged")
local CheckIfInBounds = Events:WaitForChild("CheckIfInBounds")
local OnAttack = Events:WaitForChild("OnAttack")
local TakeDamage = Events:WaitForChild("TakeDamage")

local visCool = false
Movement.CreateGrid()

local function findUnit(id)
	for i, unit in pairs(workspace.Units:GetChildren()) do
		if unit:GetAttribute("unitid") == id then
			return unit
		end
	end
end

local function moveSoldiers(unitIDS, randomNumberSet, moveBackandForth)
	local PlayerUnit = findUnit(bit32.extract(unitIDS, 0, 12))
	local Target = findUnit(bit32.extract(unitIDS, 12, 12))
	
	PlayerUnit.isAttacking.Value = true
	Target.isAttacking.Value = true
	
	if randomNumberSet then
		for i, soldier in pairs(PlayerUnit:GetChildren()) do
			if soldier:IsA("Model") then
				if soldier.HP.Value > 0 and soldier.isTakedown.Value == false then
					local splitString = string.split(randomNumberSet[tonumber(soldier.Name)], ",")
					local soldierSet = tonumber(splitString[1])
					local localTargetUnit = findUnit(tonumber(splitString[2]))
					
					if soldierSet then
						local X = bit32.extract(soldierSet, 0, 8)
						local Y = bit32.extract(soldierSet, 8, 8)
						local GRID_ID = bit32.extract(soldierSet, 16, 12)
						
						local moveToPoint = coroutine.wrap(function()
							local enemyPosition = nil
								
							if randomNumberSet[#randomNumberSet] == "isNoMove" then
								enemyPosition = soldier.HumanoidRootPart.Position
							else
								local GRID_POS = Movement.findPoint(GRID_ID)
								local DecodePos = Movement.DecodePosition(Vector2int16.new(X, Y))
								
								enemyPosition = Vector3.new(GRID_POS.X - DecodePos.X, soldier.HumanoidRootPart.Position.Y, GRID_POS.Y - DecodePos.Y)
							end

							local distanceThreshold = 1
							if (enemyPosition - soldier.HumanoidRootPart.Position).Magnitude > distanceThreshold then
								-- Use the lookAtPos CFrame directly or just the yaw
								Movement.MoveTo(soldier, enemyPosition, CFrame.Angles(0, 0, 0), 16, true)
							end
						end)

						if soldierSet then
							moveToPoint() 
						else
							soldier.Target.Value = nil
						end
					end
				end
			end
		end
	end
end

local function assignNearestSoldiers(unitIDS, randomNumberSet)
	local PlayerUnit = findUnit(bit32.extract(unitIDS, 0, 12))
	local Target = findUnit(bit32.extract(unitIDS, 12, 12))

	PlayerUnit.isAttacking.Value = true
	Target.isAttacking.Value = true

	if randomNumberSet then
		for i, soldier in pairs(PlayerUnit:GetChildren()) do
			if soldier:IsA("Model") then
				if soldier.HP.Value > 0 and soldier.isTakedown.Value == false then
					local splitString = string.split(randomNumberSet[tonumber(soldier.Name)], ",")
					local soldierSet = tonumber(splitString[1])
					local localTargetUnit = findUnit(tonumber(splitString[2]))
					local EnemySoldier = localTargetUnit:FindFirstChild(soldierSet)
					
					print("TESTD")
					if soldierSet then
						print("TEST")
						soldier.Target.Value = EnemySoldier
						EnemySoldier.Target.Value = soldier
						
						if soldier.Target.Value then
							print("TESKI")
							if soldier.Target.Value.isDead.Value == false then
								local targetCFrame = CFrame.lookAt(soldier.HumanoidRootPart.Position, EnemySoldier.HumanoidRootPart.Position)
								local tween = TweenService:Create(soldier.HumanoidRootPart, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {CFrame = targetCFrame})
								tween:Play()
							end
						end
					end
				end
			end
		end
	end
end

local function UpdateUnit(units)
	for _, unit in pairs(table.unpack(units)) do
		local unitApplied = unit.bitToSend
		local ClientUnit = findUnit(bit32.extract(unitApplied, 0, 12))
		local PositionChanged = bit32.extract(unitApplied, 12, 1) 
		
		if ClientUnit then
			if PositionChanged == 1 then
				if ClientUnit.isSelectable.Value == false then
					for i, soldier in pairs(ClientUnit:GetChildren()) do
						if soldier:IsA("Model") and soldier.isDead.Value == false then
							if soldier.isTakedown.Value == false then
								local findPosition = unit.SoldierBitstoSend[tonumber(soldier.Name)]
								local X = bit32.extract(findPosition, 0, 8)
								local Y = bit32.extract(findPosition, 8, 8)
								local GRID_ID = bit32.extract(findPosition, 16, 12)
								
								local moveToPoint = coroutine.wrap(function()
									local GRID_POS = Movement.findPoint(GRID_ID)
									local DecodePos = Movement.DecodePosition(Vector2int16.new(X, Y)) 

									local Attachment = ClientUnit.MovePart:FindFirstChild(soldier.Name)
									local orientation = Vector3.new(ClientUnit.MovePart.Orientation.X, ClientUnit.MovePart.Orientation.Y, ClientUnit.MovePart.Orientation.Z)

									local Position =  Vector3.new(GRID_POS.X - DecodePos.X, soldier.HumanoidRootPart.Position.Y, GRID_POS.Y - DecodePos.Y) --Vector3.new(Attachment.WorldCFrame.Position.X, soldier.HumanoidRootPart.Position.Y, Attachment.WorldCFrame.Position.Z)
									Movement.MoveTo(soldier, Position, orientation, 16, false)
								end)
								
								moveToPoint()
							end 
						end
					end
				end
			end
		end
	end
end

local function UpdateHealth(unit, soldierHealthTable, UnitHealth)
	local ClientUnit = findUnit(unit)
	
	ClientUnit.Values.HP.Value = UnitHealth
	
	for i, soldier in pairs(ClientUnit:GetChildren()) do
		if soldier:IsA("Model") then
			local health = soldierHealthTable[tonumber(soldier.Name)]
			
			if health then
				soldier.HP.Value = health
			end
		end
	end
end

local function UnitFormation(player, SelectedUnits, formation)
	local PacketToSend = {}
	local UNIT_BITS = 0b1111_1111_1111_1111
	local CHANGED_BITS = 0b1111_1111_1111_1000
	
	for i, unit in pairs(SelectedUnits) do
		local ID = bit32.extract(unit.bitToSend, 0, 12)
		local ClientUnit = findUnit(ID)
		
		if ClientUnit.isDead.Value == false then

			local UnitFunction = require(UnitFunctions:FindFirstChild(ClientUnit.Name))
			local newFormation = game.ReplicatedStorage.SoldierFormations:FindFirstChild(ClientUnit.Name):FindFirstChild(formation)
			local bitSend = 0
			local convertValue = 1
			bitSend += bit32.band(ClientUnit:GetAttribute("unitid"), UNIT_BITS)
			bitSend += bit32.band(bit32.lshift(convertValue, 12), CHANGED_BITS)
			
			unit["bitToSend"] = bitSend 
			
			if newFormation then
				for i, attachment in pairs(ClientUnit.MovePart:GetChildren()) do
					if attachment:IsA("Attachment") then
						if tonumber(attachment.Name) then
							if tonumber(attachment.Name) > 0  then
								attachment:Destroy() 
							end
						end
					end
				end

				for i, attachment in pairs(newFormation:GetChildren()) do
					local newAttachment = attachment:Clone()
					newAttachment.Parent = ClientUnit.MovePart
				end

				ClientUnit.MovePart.Transparency = 1
			end
		end
	end
	
	UpdateUnit(table.pack(PacketToSend))
end

local function UnitMove(Units)
	for _, Unit in pairs(Units) do
		local bitSent = Unit[1]
		local GridSent = Unit[2]
		local Orientation = Unit[3] -- new orientation from server

		local X = bit32.extract(bitSent, 0, 8)
		local Y = bit32.extract(bitSent, 8, 8)
		local UnitID = bit32.extract(bitSent, 16, 12)
		local GridID = bit32.extract(GridSent, 0, 12)
		local ClientUnit = findUnit(UnitID)

		ClientUnit.isAttacking.Value = false
		ClientUnit.isSelectable.Value = false

		local moveUnit = coroutine.wrap(function()
			local GRID_POS = Movement.findPoint(GridID)
			local DecodePos = Movement.DecodePosition(Vector2int16.new(X, Y))
			local position = Vector3.new(GRID_POS.X - DecodePos.X, 0, GRID_POS.Y - DecodePos.Y)

			-- Apply position AND orientation from server
			print(ClientUnit.MovePart.CFrame)
			ClientUnit.MovePart.CFrame = CFrame.new(position) * CFrame.Angles(0, math.rad(Orientation), 0)
			ClientUnit.Highlight.Attachment.Orientation = Vector3.new(0, 0, -90) -- optional, if your UI depends on it
			
			print(position)
			print(ClientUnit.MovePart.CFrame.Position)
			repeat task.wait() until (ClientUnit.Values.CenterMass.Value.HumanoidRootPart.Position - ClientUnit.MovePart.Position).Magnitude < 20
			ClientUnit.MovePart.Transparency = 1
			ClientUnit.MovePart.Beam.Enabled = false
		end)

		moveUnit()
	end
end

local function UnitTurn(SelectedUnits, bitposition)
	local X = bit32.extract(bitposition, 0, 8)
	local Y = bit32.extract(bitposition, 8, 8)
	local GridID = bit32.extract(bitposition, 16, 12)
	
	for i, unit in pairs(SelectedUnits) do
		local ID = bit32.extract(unit.bitToSend, 0, 12)
		local GRID_POS = Movement.findPoint(GridID)
		local DecodePos = Movement.DecodePosition(Vector2int16.new(X, Y))
		
		local position = Vector3.new(GRID_POS.X - DecodePos.X, 0, GRID_POS.Y - DecodePos.Y)
		local ClientUnit = findUnit(ID)

		if ClientUnit.isDead.Value == false then
			ClientUnit.MovePart.CFrame = CFrame.lookAt(ClientUnit.MovePart.Position, position)
			ClientUnit.MovePart.Transparency = 1
		end
	end

	UpdateUnit(table.pack(SelectedUnits))
end

local function UnitHalt(SelectedUnits)
	for i, unit in pairs(SelectedUnits) do
		print(unit)
		local ID = bit32.extract(unit.bitToSend, 0, 12)
		local ClientUnit = findUnit(ID)
		
		if ClientUnit.isDead.Value == false then
			local CentralPosition = unit.SoldierBitstoSend[tonumber(ClientUnit.Values.CenterMass.Value.Name)]
			local CentralX = bit32.extract(CentralPosition, 0, 8)
			local CentralY = bit32.extract(CentralPosition, 8, 8)
			local CentralGridID = bit32.extract(CentralPosition, 16, 12)
			local CENTRAL_GRID_POS = Movement.findPoint(CentralGridID)
			local CentralDecodePos = Movement.DecodePosition(Vector2int16.new(CentralX, CentralY))
			local CentralPosition = Vector3.new(CENTRAL_GRID_POS.X - CentralDecodePos.X, 0, CENTRAL_GRID_POS.Y - CentralDecodePos.Y) 
			local orientation = ClientUnit.MovePart.Orientation
			
			ClientUnit.isSelectable.Value = true
			print(CentralPosition)
			ClientUnit.MovePart.CFrame = CFrame.new(CentralPosition) * CFrame.Angles(0, ClientUnit.MovePart.Orientation.Y, 0)
			ClientUnit.MovePart.Transparency = 1
			
			for _, soldier in pairs(ClientUnit:GetChildren()) do
				if soldier:IsA("Model") then
					local runSoldier = coroutine.wrap(function()
						local newPosition = unit.SoldierBitstoSend[tonumber(soldier.Name)]
						local X = bit32.extract(newPosition, 0, 8)
						local Y = bit32.extract(newPosition, 8, 8)
						local GridID = bit32.extract(newPosition, 16, 12)
						local GRID_POS = Movement.findPoint(GridID)
						local DecodePos = Movement.DecodePosition(Vector2int16.new(X, Y))
						local Position = Vector3.new(GRID_POS.X - DecodePos.X, soldier.HumanoidRootPart.Position.Y, GRID_POS.Y - DecodePos.Y) 
						
						Movement.MoveTo(soldier, Position, orientation, 16, false)
					end)
					
					runSoldier()
				end
			end
		end
	end
	
	UpdateUnit(table.pack(SelectedUnits)) 
end

local function UnitCombine(unit1, unit2, previousNumber)
	local ClientUnit = findUnit(unit1.bitToSend)
	local ClientUnit2 = findUnit(unit2)
	
	if ClientUnit.Values.Owner.Value == ClientUnit2.Values.Owner.Value then
		for _, v in pairs(ClientUnit2:GetChildren()) do
			if v:IsA("Model") and v.isDead.Value == true then
				v.Parent = nil
			end
		end
		
		for _, v in pairs(ClientUnit:GetChildren()) do
			if v:IsA("Model") and v.isDead.Value == true then
				v.Parent = nil
			end
		end
		
		for i, v in pairs(previousNumber) do
			if ClientUnit:FindFirstChild(v) then
				ClientUnit:FindFirstChild(v).Name = i
			elseif ClientUnit2:FindFirstChild(v) then
				ClientUnit2:FindFirstChild(v).Name = i 
			end
		end
		
		for _, v in pairs(ClientUnit2:GetChildren()) do
			if v:IsA("Model") then
				v.Parent = ClientUnit
			end
		end
		
		ClientUnit2:Destroy()
		
		UpdateUnit(table.pack({unit1})) 
	end
end

local function UnitChangeAttack(SelectedUnits, attackPattern)
	for i, unit in pairs(SelectedUnits) do
		local ClientUnit = findUnit(unit)
		
		if ClientUnit.Values:FindFirstChild("AttackPattern") then
			ClientUnit.Values.AttackPattern.Value = attackPattern
		end
	end
end

local function SpawnUnit(player, unitType, unitID, unitPos)
	local newUnit = game.ReplicatedStorage.Units:FindFirstChild(unitType):Clone()
	
	for i = 1, newUnit.Values.MaxSoldiers.Value, 1 do
		local newSoldier = game.ReplicatedStorage.DrawSoldiers:FindFirstChild(unitType):FindFirstChild(unitType.."_FAR2"):Clone()
		local findAttachment = newUnit.MovePart:FindFirstChild(i)
		newSoldier.HumanoidRootPart.Position = Vector3.new(findAttachment.WorldCFrame.Position.X, findAttachment.WorldCFrame.Position.Y + (newSoldier.HumanoidRootPart.Size.Y) + (newSoldier["Right Leg"].Size.Y / 2), findAttachment.WorldCFrame.Position.Z)
		newSoldier.Parent = newUnit
		newSoldier.Name = i 
	end
	
	for _, v in pairs(newUnit:GetDescendants()) do
		if v:IsA("BasePart") then
			local newPathFindingModifier = Instance.new("PathfindingModifier", v)
			newPathFindingModifier.PassThrough = true
		end
	end
	
	newUnit:SetPrimaryPartCFrame(CFrame.new(unitPos.X, newUnit["1"].HumanoidRootPart.Size.Y + (newUnit["1"]["Right Leg"].Size.Y / 2) + .3, unitPos.Y))
	newUnit.Values.Owner.Value = player
	newUnit.Values.CenterMass.Value = newUnit["5"]
	newUnit:SetAttribute("unitid", unitID) 
	newUnit.Parent = workspace.Units
	
	for i, slot in pairs(player.Slots:GetChildren()) do
		if slot.Value == nil then
			slot.Value = newUnit
			break
		end
	end
end

local function RoutUnit(player, unit, position)
	local isMoving = false
	local ClientUnit = findUnit(unit)
	local UnitFunction = require(UnitFunctions:FindFirstChild(ClientUnit.Name))
	
	while task.wait(.1) do
		if ClientUnit.isRouted.Value == true then
			if isMoving == false then
				local newPos = Vector3.new(position.X + math.random(-25, 25), position.Y, position.Z - math.abs(ClientUnit.Values.Cohesion.Value - ClientUnit.Values.MaxCohesion.Value))
				local centerPos = nil
				position = newPos
				isMoving = true

				for i, soldier in pairs(ClientUnit:GetChildren()) do
					if soldier:IsA("Model") and soldier.isDead.Value == false then
						local moveToPoint = coroutine.wrap(function()
							local newPosition = Vector3.new(position.X + math.random(-200, 200), position.Y + math.random(-100, 100), position.Z + math.random(-200, 200))

							if ClientUnit.Values.CenterMass.Value == soldier then
								centerPos = newPosition
							end

							pcall(function() 
								Movement.MoveTo(soldier, newPosition, 16, false)
							end)

							UnitFunction.Idle(player, ClientUnit, ClientUnit.Animations.IdleAnim2, true, soldier)
						end)

						soldier.Humanoid.WalkSpeed = 24
						moveToPoint()
					end
				end

				repeat task.wait() until (centerPos - ClientUnit.Values.CenterMass.Value.HumanoidRootPart.Position).Magnitude < ClientUnit.Values.DistancetoPoint.Value or ClientUnit.isRouted.Value == false

				isMoving = false 
			end 
		else
			UnitFunction.Idle(player, unit, unit.Animations.IdleAnim2, false, nil)
			break
		end 
	end

	UpdateUnit(table.pack({{UnitID = ClientUnit:GetAttribute("unitid")}}), ClientUnit.Values.DistancetoPoint.Value, false) 
end

local function ReformUnit(player, unit, position)
	local ClientUnit = findUnit(unit)
	UpdateUnit(table.pack({{UnitID = ClientUnit:GetAttribute("unitid")}}), ClientUnit.Values.DistancetoPoint.Value, false) 
end

local function UnitDeath(attackerUnit, attackerSoldier, unit, soldierTarget)
	local AppliedUnit = findUnit(unit)

	local function soldierDeath(target)
		local soldier = AppliedUnit:FindFirstChild(target)

		-- If we have an attacker, perform takedown animation
		if attackerUnit and attackerSoldier then
			local attackerUnitObj = findUnit(attackerUnit)
			local attackerSoldierObj = attackerUnitObj:FindFirstChild(attackerSoldier)

			-- FIXED: Only check if neither soldier is already in takedown state
			-- Don't check HP values since both might be dead from simultaneous combat
			if attackerSoldierObj.isTakedown.Value == false and soldier.isTakedown.Value == false then
				if attackerSoldierObj.HP.Value > soldier.HP.Value then
					-- Mark both as in takedown state to prevent multiple takedowns
					attackerSoldierObj.isTakedown.Value = true
					soldier.isTakedown.Value = true

					print(unit, soldierTarget)
					local attackerHRP = attackerSoldierObj.HumanoidRootPart  -- Attacker
					local defenderHRP = soldier.HumanoidRootPart            -- Defender (target)

					-- STEP 1: Get the attacker's look angle (Yaw) - we want to base positioning on attacker
					local _, attackerYaw, _ = attackerHRP.CFrame:ToEulerAnglesYXZ()
					print(">>> Attacker Yaw (deg):", math.deg(attackerYaw))

					-- STEP 2: Find the direction defender is from the attacker's perspective
					local relative = attackerHRP.CFrame:ToObjectSpace(defenderHRP.CFrame)
					local dirX, dirZ = relative.X, relative.Z
					print(string.format(">>> Relative Pos to Attacker - X: %.2f, Z: %.2f", dirX, dirZ))

					-- STEP 3: Detect direction (using correct labels)
					local directionStr
					if math.abs(dirX) > math.abs(dirZ) then
						if dirX > 0 then
							directionStr = "Right"
						else
							directionStr = "Left"
						end
					else
						if dirZ > 0 then
							directionStr = "Forward"   -- Defender is in front of attacker
						else
							directionStr = "Backward"  -- Defender is behind attacker
						end
					end
					print(">>> Detected Direction:", directionStr)

					-- STEP 4: FIXED POSITIONING - Place defender 6 studs in front of attacker
					local attackerLookDirection = attackerHRP.CFrame.LookVector
					local defenderPosition = attackerHRP.Position 

					print("=== POSITIONING DEBUG ===")
					print(">>> Attacker Position:", attackerHRP.Position)
					print(">>> Attacker LookVector:", attackerLookDirection)
					print(">>> Calculated Defender Position:", defenderPosition)
					print(">>> Expected Distance:", (attackerHRP.Position - defenderPosition).Magnitude)
					print(">>> Current Defender Position (before move):", defenderHRP.Position)

					-- STEP 5: Apply new position and rotation to defender
					print(defenderHRP.CFrame)
					local defenderCFrame = defenderHRP.CFrame * CFrame.new(0, 0, 6)
					print(defenderCFrame)
					defenderHRP.CFrame = defenderCFrame

					-- Immediately check if it worked
					print(">>> Defender Position (immediately after):", defenderHRP.Position)
					print(">>> Actual Distance (immediately after):", (attackerHRP.Position - defenderHRP.Position).Magnitude)

					-- Check again after a small delay
					task.wait(0.1)
					print(">>> Defender Position (after 0.1s):", defenderHRP.Position)
					print(">>> Actual Distance (after 0.1s):", (attackerHRP.Position - defenderHRP.Position).Magnitude)

					-- Check if defender is anchored or has any constraints
					print(">>> Defender Anchored?", defenderHRP.Anchored)
					print(">>> Defender AssemblyLinearVelocity:", defenderHRP.AssemblyLinearVelocity)

					-- Stop target soldier animations
					for _, v in pairs(attackerSoldierObj.AnimationController:GetPlayingAnimationTracks()) do
						UnitRender.StopAnim(v.Name, attackerSoldierObj)
						v:Stop()
						v:Destroy()
					end

					for _, v in pairs(soldier.AnimationController:GetPlayingAnimationTracks()) do
						UnitRender.StopAnim(v.Name, soldier)
						v:Stop()
						v:Destroy()
					end

					local attackerTakedown = nil
					local targetTakedown = nil

					-- Load and play takedown animations for both soldiers
					if AppliedUnit.Values.AttackPattern.Value == "Spear Wall" then
						print("FDGJKDFKGJB")
						attackerTakedown = attackerSoldierObj.AnimationController:LoadAnimation(attackerUnitObj.Animations.TakedownAnimations.AttackerAnims.PilaTakedown:FindFirstChild("PilaTakedown"..directionStr))
						targetTakedown = soldier.AnimationController:LoadAnimation(AppliedUnit.Animations.TakedownAnimations.DefenderAnims.PilaTakedown:FindFirstChild("PilaTakedown"..directionStr))
					else
						attackerTakedown = attackerSoldierObj.AnimationController:LoadAnimation(attackerUnitObj.Animations.TakedownAnimations.AttackerAnims.GladiusTakedown:FindFirstChild("GladiusTakedown"..directionStr))
						targetTakedown = soldier.AnimationController:LoadAnimation(AppliedUnit.Animations.TakedownAnimations.DefenderAnims.GladiusTakedown:FindFirstChild("GladiusTakedown"..directionStr))
					end

					repeat task.wait() until attackerTakedown.Length > 0 and targetTakedown.Length > 0
					
					attackerTakedown:GetMarkerReachedSignal("Blink"):Connect(function(id)
						attackerSoldierObj.Head.Eyes.Texture = id
					end)

					attackerTakedown:GetMarkerReachedSignal("MouthChange"):Connect(function(id)
						attackerSoldierObj.Head.Mouth.Texture = id
					end)
					
					targetTakedown:GetMarkerReachedSignal("Blink"):Connect(function(id)
						soldier.Head.Eyes.Texture = id
					end)

					targetTakedown:GetMarkerReachedSignal("MouthChange"):Connect(function(id)
						soldier.Head.Mouth.Texture = id
					end)
					
					attackerTakedown:Play() 
					BloodEngine.ManageAnimationBlood(targetTakedown, soldier, soldier.Torso)
					--targetTakedown:Play()
					attackerTakedown:AdjustWeight(1)
					targetTakedown:AdjustWeight(1)

					spawn(function()
						wait(targetTakedown.Length - 0.1)

						print("Freezing defender animation...")

						targetTakedown:AdjustSpeed(0)
						print("Froze animation:", targetTakedown.Animation.Name)

						soldier.isDead.Value = true
						soldier.HP.Value = 0
					end)

					print(attackerTakedown.Length)
					task.wait(attackerTakedown.Length)

					-- Clean up attacker animation
					attackerTakedown:Stop()
					attackerSoldierObj.isTakedown.Value = false

					-- Now stop defender animations after attacker is done
					Movement.stopAnimations(soldier)
				end
			end
		end 

		-- Handle center mass reassignment
		if AppliedUnit.Values.CenterMass.Value == soldier then
			local newCenterMass = nil
			for i, soldier2 in pairs(AppliedUnit:GetChildren()) do
				if soldier2:IsA("Model") then
					if soldier2:FindFirstChild("isDead") and soldier2:FindFirstChild("isDead").Value == false then
						if newCenterMass then
							if (soldier.HumanoidRootPart.Position - soldier2.HumanoidRootPart.Position).Magnitude < (soldier.HumanoidRootPart.Position - newCenterMass.HumanoidRootPart.Position).Magnitude then
								newCenterMass = soldier2
							end
						end
					else
						newCenterMass = soldier2
					end
				end
			end

			pcall(function()
				AppliedUnit.Values.CenterMass.Value.HumanoidRootPart.WeldConstraint:Destroy()
				AppliedUnit.Values.CenterMass.Value = newCenterMass
				if newCenterMass then
					local newWeld = Instance.new("WeldConstraint", newCenterMass)
					newWeld.Part0 = newCenterMass.HumanoidRootPart
					newWeld.Part1 = AppliedUnit.Highlight 
				end
			end)
		end

		-- Clean up any remaining animations that aren't frozen takedowns
		for i, v in pairs(soldier.AnimationController:GetPlayingAnimationTracks()) do
			if not v.Animation.Name:find("Takedown") then
				v:Stop()
			end
		end

		-- Ensure HP is set to 0 for the DEFENDER (the soldier who actually died)
		soldier.isDead.Value = true
		soldier.HP.Value = 0
	end

	if AppliedUnit.isDead.Value == false then
		if soldierTarget and AppliedUnit:FindFirstChild(soldierTarget).isTakedown.Value == false then
			local soldier = AppliedUnit:FindFirstChild(soldierTarget)
			soldier.isDead.Value = true
			soldier.HP.Value = 0

			soldierDeath(soldierTarget)
		elseif soldierTarget == nil then
			pcall(function()
				AppliedUnit.Values.HP.Value = 0
				AppliedUnit.isDead.Value = true
				AppliedUnit.Highlight.Anchored = true
				if AppliedUnit.Values.CenterMass.Value and AppliedUnit.Values.CenterMass.Value:FindFirstChild("HumanoidRootPart") then
					AppliedUnit.Values.CenterMass.Value.HumanoidRootPart.WeldConstraint:Destroy()
				end
			end)

			for i, soldier in pairs(AppliedUnit:GetChildren()) do
				if soldier:IsA("Model") and soldier:FindFirstChild("HP") then
					soldier.HP.Value = 0
					soldierDeath(soldier.Name)
				end 
			end

			task.wait(25)
			AppliedUnit:Destroy()
		end
	end
end

local function rangeFunction(object, Target)
	local objectPos = object.Highlight.Position
	local TargetPos = Target.Highlight.Position

	local distance = (objectPos - TargetPos).Magnitude
	local inRange = distance <= object.Values.Range.Value
	local isClose = distance <= (object.Values.Range.Value / 2) 

	return inRange, isClose
end

local visCooldown = {}

CheckIfInBounds.OnClientEvent:Connect(function(PlayerUnit, targetList)
	local AppliedUnit = findUnit(PlayerUnit["UnitID"])
	local UnitFunction = require(UnitFunctions:FindFirstChild(PlayerUnit["TypeOfUnit"]))
	local appliedID = AppliedUnit:GetAttribute("unitid")
	local isSingularUnit = false

	if #targetList == 1 then
		isSingularUnit = true
	elseif #targetList > 1 then
		isSingularUnit = false
	end
	
	for _, unit in ipairs(targetList) do
		local TargettedUnit = findUnit(unit["UnitID"])
		local FiredEvent = false
		local closeToTarget = false

		if TargettedUnit and TargettedUnit.Values.Owner.Value ~= AppliedUnit.Values.Owner.Value then
			-- FIXED: Horizontal Unit Detection with proper debugging and validation

			local function detectHorizontalUnit(AppliedUnit, TargettedUnit, PlayerUnit, unit)
				-- Input validation
				if not AppliedUnit or not TargettedUnit or not PlayerUnit or not unit then
					return PlayerUnit["UnitID"], unit["UnitID"] -- Default fallback
				end

				-- Check if units have Highlight parts
				if not AppliedUnit.Highlight or not TargettedUnit.Highlight then
					return PlayerUnit["UnitID"], unit["UnitID"] -- Default fallback
				end

				-- Get range and closeness
				local inrange, closeness = rangeFunction(AppliedUnit, TargettedUnit)

				-- Extract look vectors with validation
				local look1 = AppliedUnit.Highlight.CFrame.LookVector
				local look2 = TargettedUnit.Highlight.CFrame.LookVector
				local up1 = AppliedUnit.Highlight.CFrame.UpVector
				local up2 = TargettedUnit.Highlight.CFrame.UpVector
				-- Calculate dot product for perpendicularity check
				local dotProduct = look1:Dot(look2)
				local isPerpendicular = math.abs(dotProduct) < 0.1
				local FlatPart, VerticalPart = nil, nil

				if isPerpendicular then
					-- Calculate ground normal (cross product)
					local groundNormal = look1:Cross(look2)
					
					if groundNormal.Magnitude < 0.001 then
						groundNormal = Vector3.new(0, 1, 0)
					else
						groundNormal = groundNormal.Unit
					end

					-- Ensure ground normal points upward
					if groundNormal.Y < 0 then
						groundNormal = -groundNormal
					end

					-- Calculate alignment with ground normal
					local alignment1 = up1:Dot(groundNormal)
					local alignment2 = up2:Dot(groundNormal)

					-- Determine which unit is more "flat" (horizontal)
					if alignment1 > alignment2 then
						FlatPart = PlayerUnit["UnitID"]
						VerticalPart = unit["UnitID"]
					else
						FlatPart = unit["UnitID"]
						VerticalPart = PlayerUnit["UnitID"]
					end
				end

				-- Apply defaults if not set
				FlatPart = FlatPart or PlayerUnit["UnitID"]
				VerticalPart = VerticalPart or unit["UnitID"]

				--print("DEBUG: Final assignment - FlatPart (Horizontal):", FlatPart, "VerticalPart:", VerticalPart)

				return FlatPart, VerticalPart
			end

			-- ALTERNATIVE: More robust detection method
			local function detectHorizontalUnitAlternative(AppliedUnit, TargettedUnit, PlayerUnit, unit)
				-- Input validation
				if not AppliedUnit or not TargettedUnit or not PlayerUnit or not unit then
					print("DEBUG ALT: Missing required units")
					return PlayerUnit["UnitID"], unit["UnitID"]
				end

				-- Try multiple methods to get orientation data
				local function getUnitOrientation(unitData, unitName)
					local orientation = nil
					local position = nil

					-- Method 1: Direct from unit data
					if unitData["Orientation"] then
						orientation = unitData["Orientation"]
						print("DEBUG ALT: Got", unitName, "orientation from data:", orientation)
					end

					-- Method 2: From Highlight CFrame
					if not orientation and unitData.Highlight then
						local cframe = unitData.Highlight.CFrame
						orientation = cframe.LookVector
						print("DEBUG ALT: Got", unitName, "orientation from Highlight:", orientation)
					end

					-- Method 3: Direct from orientation data (client-side)
					if not orientation and unitData["Orientation"] then
						local yRotation = unitData["Orientation"].Y
						orientation = Vector3.new(math.sin(yRotation), 0, math.cos(yRotation))
						print("DEBUG ALT: Got", unitName, "orientation from Y rotation:", orientation)
					end

					return orientation
				end

				local appliedOrientation = getUnitOrientation(AppliedUnit, "AppliedUnit")
				local targetOrientation = getUnitOrientation(TargettedUnit, "TargettedUnit")

				if not appliedOrientation or not targetOrientation then
					print("DEBUG ALT: Could not get orientations, using defaults")
					return PlayerUnit["UnitID"], unit["UnitID"]
				end

				-- Calculate angle between orientations
				local dotProduct = appliedOrientation:Dot(targetOrientation)
				local angle = math.acos(math.max(-1, math.min(1, dotProduct)))
				local angleDegrees = math.deg(angle)

				print("DEBUG ALT: Angle between units:", angleDegrees, "degrees")

				-- Check if units are roughly perpendicular (within 15 degrees of 90)
				local isPerpendicular = math.abs(angleDegrees - 90) < 15 or math.abs(angleDegrees - 270) < 15

				if isPerpendicular then
					-- Determine which unit should be horizontal based on Y-component of orientation
					-- Units with orientation closer to horizontal plane should be the HorizontalUnit
					local appliedYComponent = math.abs(appliedOrientation.Y)
					local targetYComponent = math.abs(targetOrientation.Y)

					print("DEBUG ALT: Y components - Applied:", appliedYComponent, "Target:", targetYComponent)

					if appliedYComponent < targetYComponent then
						-- AppliedUnit is more horizontal
						print("DEBUG ALT: AppliedUnit is more horizontal")
						return PlayerUnit["UnitID"], unit["UnitID"]
					else
						-- TargettedUnit is more horizontal
						print("DEBUG ALT: TargettedUnit is more horizontal")
						return unit["UnitID"], PlayerUnit["UnitID"]
					end
				else
					print("DEBUG ALT: Units not perpendicular, using default")
					return PlayerUnit["UnitID"], unit["UnitID"]
				end
			end

			-- USAGE: Replace your existing code with this
			local FlatPart, VerticalPart = detectHorizontalUnit(AppliedUnit, TargettedUnit, PlayerUnit, unit)

			-- OR try the alternative method if the first doesn't work:
			-- local FlatPart, VerticalPart = detectHorizontalUnitAlternative(AppliedUnit, TargettedUnit, PlayerUnit, unit)

			-- Cooldown logic
			if unit["typeOfAttack"] == "Melee" then
				if AppliedUnit.Values.AttackPattern.Value == "Infantry Charge" or AppliedUnit.Values.AttackPattern.Value == "Spear Wall" then
					if unit["isAttacking"] == true then
						if not visCooldown[appliedID] then
							visCooldown[appliedID] = true
							
							FindNearestSoldier:FireServer(appliedID, TargettedUnit:GetAttribute("unitid"), true, nil, AppliedUnit.Values.AttackPattern.Value)
							
							task.delay(2.5, function()
								visCooldown[appliedID] = nil
							end)
						end
					elseif unit["isAttacking"] == false then
						if not visCooldown[appliedID] then
							visCooldown[appliedID] = true
							
							if isSingularUnit == true then
								FindNearestSoldier:FireServer(appliedID, TargettedUnit:GetAttribute("unitid"), false, FlatPart, AppliedUnit.Values.AttackPattern.Value)
							else
								FindNearestSoldier:FireServer(appliedID, TargettedUnit:GetAttribute("unitid"), false, nil, AppliedUnit.Values.AttackPattern.Value)
							end 
							
							task.delay(2.5, function()
								visCooldown[appliedID] = nil
							end)
						end
					end
				end	
			elseif unit["typeOfAttack"] == "Spear" then
				if AppliedUnit.Values.AttackPattern.Value == "Spear Throw" then
					UnitFunction.SpearThrow(PlayerUnit["UnitID"], unit["UnitID"])
				end
			end
		end
	end
end)

OnAttack.OnClientEvent:Connect(function(unit)
	local AppliedUnit = findUnit(unit)
	local UnitFunction = require(UnitFunctions:FindFirstChild(AppliedUnit.Name))
	
	if UnitFunction and AppliedUnit then
		UnitFunction.Attack(unit)
	end
end)

TakeDamage.OnClientEvent:Connect(function(unit)
	local ClientUnit = findUnit(unit["UnitID"])

	ClientUnit.Values.HP.Value = unit["HP"]
	ClientUnit.Values.Cohesion.Value = unit["Cohesion"]

	for _, soldier in pairs(ClientUnit:GetChildren()) do
		if soldier:IsA("Model") then
			soldier.HP.Value = unit["HPofSoldiers"][tonumber(soldier.Name)] 
		end
	end
end)

workspace.Units.ChildAdded:Connect(function(child)
	local UnitFunction = require(UnitFunctions:FindFirstChild(child.Name))
	local NumberOfSoldiers = 0
	local Highlight = child:FindFirstChild("Highlight")

	if UnitFunction then
		local idleFunc = coroutine.wrap(function()
			UnitFunction.Idle(child.Values.Owner.Value, child, child.Animations:FindFirstChildWhichIsA("StringValue").Value, false, nil)
		end)

		local routFunc = coroutine.wrap(function()
			UnitFunction.Rout(child.Values.Owner.Value, child)
		end)

		for i, children in pairs(child:GetChildren()) do
			if children:FindFirstChild("AnimationController") then
				NumberOfSoldiers += 1
			end
		end

		local Divider = child.Values.MaxHP.Value / NumberOfSoldiers 
		
		for i = 1, NumberOfSoldiers, 1 do
			local soldier = child:FindFirstChild(i)
			soldier.MaxHP.Value = Divider
			soldier.HP.Value = Divider
			soldier:SetAttribute("SoldierID", math.random(1, 10000))
			UnitRender.AddSoldier(soldier)
		end
		
		local newWeld = Instance.new("WeldConstraint", Highlight)
		newWeld.Part0 = child.Values.CenterMass.Value.HumanoidRootPart
		newWeld.Part1 = Highlight
		
		idleFunc()
		routFunc() 
	end
end)

FindNearestSoldier.OnClientEvent:Connect(moveSoldiers)
AssignNearestSoldier.OnClientEvent:Connect(assignNearestSoldiers)
HealthChanged.OnClientEvent:Connect(UpdateHealth)
PositionChanged.OnClientEvent:Connect(UpdateUnit) 
OnDeath.OnClientEvent:Connect(UnitDeath)
OnMove.OnClientEvent:Connect(UnitMove)
OnChangeAttack.OnClientEvent:Connect(UnitChangeAttack)
OnCombine.OnClientEvent:Connect(UnitCombine)
OnFormation.OnClientEvent:Connect(UnitFormation)
OnTurn.OnClientEvent:Connect(UnitTurn)
OnHalt.OnClientEvent:Connect(UnitHalt)
OnSpawn.OnClientEvent:Connect(SpawnUnit)
OnRout.OnClientEvent:Connect(RoutUnit) 
OnReform.Event:Connect(ReformUnit)