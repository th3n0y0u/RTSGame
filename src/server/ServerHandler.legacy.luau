local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ContentService = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local DataManager = require(game.ServerScriptService.DataManager)
local Units = require(game.ServerScriptService.UnitEncoder)
local SwarmModule = require(game.ReplicatedStorage.Modules.EnemyChecker)
local RaycastHitbox = require(game.ReplicatedStorage.Modules.RaycastHitboxV4)
local FlowManager = require(game.ReplicatedStorage.Modules.UnitsAttackFlowManager)
local ServerWalkManager = require(game.ReplicatedStorage.Modules.Movement.ServerMovement)
local Events = game.ReplicatedStorage:WaitForChild("Events")
local OnMove = Events:WaitForChild("OnMove")
local OnHalt = Events:WaitForChild("OnHalt")
local OnTurn = Events:WaitForChild("OnTurn")
local OnFormation = Events:WaitForChild("OnFormation")
local OnCombine = Events:WaitForChild('OnCombine')
local OnSpawn = Events:WaitForChild("OnSpawn")
local OnRout = Events:WaitForChild("OnRout")
local FindNearestSoldier = Events:WaitForChild("FindNearestSoldier")
local AssignSoldierTargets = Events:WaitForChild("AssignNearestSoldiers")
local OnChangeAttack = Events:WaitForChild("OnChangeAttack")
local PositionChanged = Events:WaitForChild("PositionChanged")
local HealthChanged = Events:WaitForChild("HealthChanged")
local CheckIfInBounds = Events:WaitForChild("CheckIfInBounds")
local TakeDamage = Events:WaitForChild("TakeDamage")
local PlayerTakeDamage = Events:WaitForChild("PlayerTakeDamage")
local OnDeath = Events:WaitForChild("OnDeath")
local OnPlayerAttack = Events:WaitForChild("OnPlayerAttack")
local OnPlayerEquip = Events:WaitForChild("OnPlayerEquip")
local OnPlayerBlock = Events:WaitForChild("OnPlayerBlock")
local OnPlayerTakedown = Events:WaitForChild("OnPlayerTakedown")
local OnAttack = Events:WaitForChild("OnAttack")
local totalTime = os.clock()
local AttackController = {}
local activeRepositions = {}
local engagementLocks = {}
local pendingCallbacks = {}

SwarmModule.CreateGrid()
SwarmModule.setCellSize(15)

local function filterFunc(unit, Owner)
	local AppliedUnit = Units:FindUnit(unit)
	local result = false

	if AppliedUnit then
		if AppliedUnit["Player"] ~= Owner then
			if AppliedUnit["HP"] > 0 then
				result = true
			else
				result = false
			end
		else
			result = false
		end
	end

	return result
end

local function getPivotDistance(unit, target)
	local AppliedUnit1 = Units:FindUnit(unit["UnitID"])
	local AppliedUnit2 = Units:FindUnit(target["UnitID"]) 

	if AppliedUnit1 and AppliedUnit2 then
		local DecodePos1 = Units.DecodePositioningData({AppliedUnit1["Orientation"], AppliedUnit1["Position"]})
		local DecodePos2 = Units.DecodePositioningData({AppliedUnit2["Orientation"], AppliedUnit2["Position"]})

		local position1 = Vector3.new(DecodePos1[3], 0, DecodePos1[4])
		local position2 = Vector3.new(DecodePos2[3], 0, DecodePos2[4]) 

		local distance = (position1 - position2).Magnitude

		return distance
	end
	return math.huge -- so it’s ignored if missing
end

local function areAllFalse(tbl)
	for _, value in pairs(tbl) do
		if value == true then
			return false
		end
	end
	return true
end

local function createMonitoredTable(callback)
	local actualTable = {}
	local proxy = {}

	local meta = {
		__index = function(t, key)
			return actualTable[key]
		end,
		__newindex = function(t, key, value)
			actualTable[key] = value
			if callback then
				callback(key, value)
			end
		end,
		__pairs = function(t)
			return pairs(actualTable)
		end
	}

	setmetatable(proxy, meta)
	return proxy
end

local function GetTime(Distance, Speed)
	local TimeCalculated = Distance / Speed
	return TimeCalculated
end

local function TweenPosition(Index, Key, startPos, endPos, Time, AppliedUnit)
	local startTime = tick()
	local startCFrame = CFrame.new(startPos.X, 0, startPos.Y)
	local endCFrame = CFrame.new(endPos.X, 0, endPos.Y)
	local RunConnection = nil

	RunConnection = RunService.Heartbeat:Connect(function()
		-- Cancel tween if unit starts attacking
		if AppliedUnit["isAttacking"] or AppliedUnit["isHalting"] then
			RunConnection:Disconnect()
			AppliedUnit["MovingSoldiers"][Key] = false 
			return
		end
		
	    AppliedUnit["MovingSoldiers"][Key] = true

		local currentTime = tick()
		local alpha = math.clamp((currentTime - startTime) / Time, 0, 1)
		local current = startCFrame:Lerp(endCFrame, alpha)
		Index[Key] = Vector2int16.new(current.Position.X, current.Position.Z)

		if alpha >= 1 then
			RunConnection:Disconnect()
			AppliedUnit["MovingSoldiers"][Key] = false
		end
	end)
end

local function findHitbox(id, index)
	for _, v in pairs(workspace.TempParts:GetChildren()) do
		if v.Name == "Hitbox" then
			if v:FindFirstChild("Value").Value == id..", "..index then
				return v
			end
		end
	end
end

local function PlayerEquip(player, weaponChoosen)
	local weapons = string.split(player.Character.Weapons.Value, ",")
	local String = ""

	if player.Character.Humanoid.MoveDirection.Magnitude > 0 then
		String = "Upper"
	end

	if player.Character.isEquipped.Value == false then
		local AnimationFolder = player.Character.PlayerAnimations:FindFirstChild("NormalAnimations")
		local EquipAnim = player.Character.Humanoid.Animator:LoadAnimation(AnimationFolder:FindFirstChild("PlayerEquipSword"..String))

		EquipAnim:Play()

		EquipAnim:GetMarkerReachedSignal("Transparency"):Connect(function()
			player.Character.isEquipped.Value = true
		end)
	elseif player.Character.isEquipped.Value == true then
		local AnimationFolder = player.Character.PlayerAnimations:FindFirstChild("NormalAnimations")
		local UnEquipAnim = player.Character.Humanoid.Animator:LoadAnimation(AnimationFolder:FindFirstChild("PlayerUnEquipSword"..String))

		UnEquipAnim:Play()

		UnEquipAnim:GetMarkerReachedSignal("Transparency"):Connect(function()
			player.Character.isEquipped.Value = false
		end)
	end
end

local function RecieveBack(player, playerChar, targetPlayer, targetisPlayer)
	if playerChar and targetPlayer then
		if targetisPlayer then
			playerChar.HumanoidRootPart.Anchored = false
			playerChar.isTakedown.Value = false
			targetPlayer.HumanoidRootPart.Anchored = false
			targetPlayer.isTakedown.Value = false
			targetPlayer.Humanoid.Health = 0
		else
			local splitString = string.split(targetPlayer, ",")
			local Unit = Units:FindUnit(tonumber(splitString[1]))
			Unit["HPofSoldiers"][tonumber(splitString[2])] = 0
			playerChar.HumanoidRootPart.Anchored = false
		end
	end
end

local function PlayerTakedown(player, targetPlayer, targetisPlayer)
	if player and targetPlayer then
		if targetisPlayer then
			if (player.HumanoidRootPart - targetPlayer.HumanoidRootPart).Magnitude < 10 then
				player.HumanoidRootPart.Anchored = true
				targetPlayer.HumanoidRootPart.Anchored = true

				OnPlayerTakedown:FireAllClients(player, targetPlayer, targetisPlayer)
			end
		else
			OnPlayerTakedown:FireAllClients(player, targetPlayer, targetisPlayer)
		end
	end
end

local function PlayerAttack(player, direction)
	local checkNearestUnit = {}
	local hitbox = RaycastHitbox.new(player.Character[player.Character.Weapons.Value])
	local attackAnim = nil
	local attackSound = game.ReplicatedStorage.Sounds:FindFirstChild("SwordAttack"..direction)
	hitbox.DetectionMode = RaycastHitbox.DetectionMode.PartMode
	hitbox.Visualizer = true

	if player.Character.isAttacking.Value == false then
		player.Character.isAttacking.Value = true

		if player.Character.Humanoid.MoveDirection.Magnitude > 0 then
			attackAnim = player.Character.Humanoid.Animator:LoadAnimation(player.Character.PlayerAnimations.SwordAnimations["PlayerAttack"..direction.."Upper"])
		else
			attackAnim = player.Character.Humanoid.Animator:LoadAnimation(player.Character.PlayerAnimations.SwordAnimations["PlayerAttack"..direction])
		end

		for _, Unit in pairs(Units.UnitPositions) do
			local Position = Units.DecodePositioningData({Unit["Orientation"], Unit["Position"]})

			if (player.Character.HumanoidRootPart.Position - Vector3.new(Position[3], 0, Position[4])).Magnitude < 25 then 
				table.insert(checkNearestUnit, Unit)
			end
		end

		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = {workspace.PlayerCharacters, workspace.TempParts}
		params.CollisionGroup = "Raycasts"

		local raycastResult = workspace:Raycast(player.Character.HumanoidRootPart.Position, player.Character.HumanoidRootPart.CFrame.LookVector * 10, params)

		if raycastResult then
			local hitBoxStringValue = raycastResult.Instance:FindFirstChild("Value")

			if hitBoxStringValue then
				local String = string.split(hitBoxStringValue.Value, ",")

				local Unit = Units:FindUnit(tonumber(String[1]))
				local SoldierIndex = String[2]

				if Unit["HPofSoldiers"][tonumber(SoldierIndex)] - 15 <= 0 then
					PlayerTakedown(player.Character, hitBoxStringValue.Value, false)

					player.Character.isAttacking.Value = false
					return
				end 
			elseif game.Players:GetPlayerFromCharacter(raycastResult.Instance.Parent) then
				local enemyChar = raycastResult.Instance.Parent

				if enemyChar.isBlocking == false then
					if enemyChar.Humanoid.Health - 15 <= 0 then
						PlayerTakedown(player.Character, enemyChar, true)

						player.Character.isAttacking.Value = false
						return
					end
				else
					local direction = (raycastResult.Instance.Parent.HumanoidRootPart.Position - player.Character.HumanoidRootPart.Position).Unit
					local dot = player.Character.HumanoidRootPart.CFrame.LookVector:Dot(direction)

					if dot < 0 then
						if enemyChar.Humanoid.Health - 15 <= 0 then
							PlayerTakedown(player.Character, enemyChar, true)

							player.Character.isAttacking.Value = false
							return
						end
					end
				end
			end
		end

		hitbox.OnHit:Connect(function(raycastResult)
			if raycastResult then
				local hitBoxStringValue = raycastResult:FindFirstChild("Value")

				if hitBoxStringValue then
					local String = string.split(hitBoxStringValue.Value, ",")

					local Unit = Units:FindUnit(tonumber(String[1]))
					local SoldierIndex = String[2]

					if Unit["HPofSoldiers"][tonumber(SoldierIndex)] - 15 <= 0 then
						PlayerTakedown(player.Character, hitBoxStringValue.Value, false)
					else
						Unit["HP"] -= 15
						Unit["HPofSoldiers"][tonumber(SoldierIndex)] -= 15
						HealthChanged:FireAllClients(Unit["UnitID"], Unit["HPofSoldiers"], Unit["HP"])
						OnPlayerAttack:FireAllClients(player.Character, Unit["UnitID"]..","..SoldierIndex)
					end
				elseif game.Players:GetPlayerFromCharacter(raycastResult.Parent) then
					local enemyChar = raycastResult.Parent

					if enemyChar.isBlocking == false then
						if enemyChar.Humanoid.Health - 15 <= 0 then
							PlayerTakedown(player.Character, enemyChar, true)
						else
							enemyChar.Humanoid:TakeDamage(15)
							OnPlayerAttack:FireAllClients(player.Character, enemyChar)
						end
					else
						local direction = (raycastResult.Parent.HumanoidRootPart.Position - player.Character.HumanoidRootPart.Position).Unit
						local dot = player.Character.HumanoidRootPart.CFrame.LookVector:Dot(direction)

						if dot < 0 then
							if enemyChar.Humanoid.Health - 15 <= 0 then
								PlayerTakedown(player.Character, enemyChar, true)
							else
								enemyChar.Humanoid:TakeDamage(15)
							end
						end
					end
				end
			end
		end)

		attackAnim:Play()
		attackSound:Play()
		hitbox:HitStart()
		wait(attackAnim.Length)
		player.Character.isAttacking.Value = false
		hitbox:HitStop()
	end
end

local function PlayerBlock(player, direction)
	local weapons = string.split(player.Character.Weapons.Value, ",")
	local newConnection = nil

	-- Make sure blocking status is explicitly set
	if not player.Character.isBlocking.Value then
		-- Begin blocking
		if player.Character.isEquipped.Value == true then
			player.Character.isBlocking.Value = true

			local blockAnim
			local directionAnimSet = player.Character.PlayerAnimations.SwordAnimations
			local directionKey = "PlayerBlock" .. direction .. "Upper"

			blockAnim = player.Character.Humanoid.Animator:LoadAnimation(directionAnimSet[directionKey])
			blockAnim.Name = directionKey -- So it can be found later
			blockAnim:Play()

			task.delay(blockAnim.Length - 0.01, function()
				if player.Character.isBlocking.Value then
					blockAnim:AdjustSpeed(0)
				end
			end)

			newConnection = player.Character.Humanoid:GetPropertyChangedSignal("Health"):Connect(function()
				if player.Character.isBlocking.Value then
					blockAnim:Stop()
					player.Character.isBlocking.Value = false
				end
				if newConnection then newConnection:Disconnect() end
			end)
		else
			-- Not equipped, do nothing
		end
	else
		-- Stop blocking
		player.Character.isBlocking.Value = false

		for _, animation in pairs(player.Character.Humanoid.Animator:GetPlayingAnimationTracks()) do
			if animation.Name:find("Block") then
				animation:AdjustSpeed(1)
				animation:Stop()
			end
		end

		if newConnection then
			newConnection:Disconnect()
			newConnection = nil
		end
	end
end

local function UnitFormation(player, SelectedUnits, formation)
	local isOwnerSelectedUnits = {}
	local X_BITS = 0b0000_0000_1111_1111_1111_1111_1111
	local Y_BITS = 0b1111_1111_1111_1111_1111_1111_1111
	local GRID_ID_BITS = 0b1111_1111_1111_1111_0000_0000_0000

	for i, Unit in pairs(SelectedUnits) do
		for i, Unit in pairs(SelectedUnits) do
			local UnitApplied = Units:FindUnit(Unit)
			local UnitApplied = Units:FindUnit(Unit)
			local DecodePos = Units.DecodePositioningData({UnitApplied["Orientation"], UnitApplied["Position"]})
			local unitType = game.ReplicatedStorage.SoldierFormations:FindFirstChild(UnitApplied["TypeOfUnit"]) 
			local idBits = 0
			local ID_BITS = 0b1111_1111_1111_1111
			local CHANGED_BITS = 0b1111_1111_1111_1000
			local UnitPacketToSend = {
				bitToSend = nil;
				SoldierBitstoSend = nil;
			}

			if UnitApplied.Player == player then
				local convertValue = 1
				UnitApplied["Formation"] = formation

				for i = 1, UnitApplied["NumberOfSoldiers"], 1 do
					local moveSoldier = coroutine.wrap(function()
						local UnitAttach = unitType:FindFirstChild(UnitApplied["Formation"]):FindFirstChild(i)

						-- Use the NEW orientation (yaw) and target position
						local targetUnitCFrame = CFrame.new(DecodePos[3], 0, DecodePos[4]) * CFrame.Angles(0, DecodePos[2], 0)
						local soldierCFrame = targetUnitCFrame * UnitAttach.CFrame

						local CurrentSoldierPosition = Vector3.new(UnitApplied["PositionsofSoldiers"][i].X, 0, UnitApplied["PositionsofSoldiers"][i].Y)
						local Distance = (CurrentSoldierPosition - soldierCFrame.Position).Magnitude 
						local Time = GetTime(Distance, 16)
						local Hitbox = findHitbox(UnitApplied["UnitID"], i)

						local SoldierBitSend = 0

						ServerWalkManager.MoveTo(UnitApplied["PositionsofSoldiers"], i, UnitApplied["PositionsofSoldiers"][i], Vector2int16.new(soldierCFrame.Position.X, soldierCFrame.Position.Z), Time, UnitApplied)
						task.wait(Time)
						UnitApplied["PositionsofSoldiers"][i] = Vector2int16.new(soldierCFrame.Position.X, soldierCFrame.Position.Z)
					end)

					if UnitApplied["HPofSoldiers"][i] > 0 then
						moveSoldier()
					end
				end

				idBits += bit32.band(bit32.lshift(convertValue, 12), CHANGED_BITS)
				idBits += bit32.band(Unit, ID_BITS)
				UnitPacketToSend.bitToSend = idBits
				table.insert(isOwnerSelectedUnits, UnitPacketToSend)
			end
		end
	end

	OnFormation:FireAllClients(player, isOwnerSelectedUnits, formation)
end

local function UnitTurn(player, SelectedUnits, position)
	local isOwnerSelectedUnits = {}
	local nearestPoint = SwarmModule.findNearestPoint(Vector2int16.new(position.X, position.Z)) 
	local bitToSend = 0
	local Grid_X = math.floor((nearestPoint[1].X - position.X) + 0.5)
	local Grid_Y = math.floor((nearestPoint[1].Y - position.Z) + 0.5)
	local bitPosition = SwarmModule.EncodePosition(Vector2int16.new(Grid_X, Grid_Y))
	local X_BITS = 0b0000_0000_1111_1111_1111_1111_1111
	local Y_BITS = 0b1111_1111_1111_1111_1111_1111_1111
	local GRID_ID_BITS = 0b1111_1111_1111_1111_0000_0000_0000

	bitToSend += bit32.band(bitPosition.X, X_BITS)
	bitToSend += bit32.band(bit32.lshift(bitPosition.Y, 8), Y_BITS) 
	bitToSend += bit32.band(bit32.lshift(nearestPoint[2], 16), GRID_ID_BITS)

	for i, Unit in pairs(SelectedUnits) do
		local UnitApplied = Units:FindUnit(Unit)
		local DecodePos = Units.DecodePositioningData({UnitApplied["Orientation"], UnitApplied["Position"]})
		local unitType = game.ReplicatedStorage.SoldierFormations:FindFirstChild(UnitApplied["TypeOfUnit"]) 
		local idBits = 0
		local ID_BITS = 0b1111_1111_1111_1111
		local CHANGED_BITS = 0b1111_1111_1111_1000
		local UnitPacketToSend = {
			bitToSend = nil;
			SoldierBitstoSend = {}
		}

		if UnitApplied.Player == player then
			local convertValue = 1
			local _, yaw, _ = CFrame.lookAt(Vector3.new(DecodePos[3], 0, DecodePos[4]), position):ToOrientation()
			local EncodePos = Units.EncodePositioningData(0, math.deg(yaw), DecodePos[3], DecodePos[4])
			UnitApplied["Orientation"] = EncodePos[1]

			for i = 1, UnitApplied["NumberOfSoldiers"], 1 do
				local moveSoldier = coroutine.wrap(function()
					local UnitAttach = unitType:FindFirstChild(UnitApplied["Formation"]):FindFirstChild(i)

					-- Use the NEW orientation (yaw) and target position
					local targetUnitCFrame = CFrame.lookAt(Vector3.new(DecodePos[3], 0, DecodePos[4]), position)
					local soldierCFrame = targetUnitCFrame * UnitAttach.CFrame

					-- DEBUG PART: Shows position AND orientation
					local debugPart = Instance.new("Part")
					debugPart.Anchored = true
					debugPart.CanCollide = false
					debugPart.BrickColor = BrickColor.Blue()
					debugPart.Size = Vector3.new(1, 1, 2) -- rectangular to show forward
					debugPart.CFrame = soldierCFrame -- applies both position and orientation
					debugPart.Parent = workspace.TempParts

					local CurrentSoldierPosition = Vector3.new(UnitApplied["PositionsofSoldiers"][i].X, 0, UnitApplied["PositionsofSoldiers"][i].Y)
					local Distance = (CurrentSoldierPosition - soldierCFrame.Position).Magnitude 
					local Time = GetTime(Distance, 16)
					local Hitbox = findHitbox(UnitApplied["UnitID"], i)

					local nearestPoint = SwarmModule.findNearestPoint(soldierCFrame.Position)
					local Grid_X = math.floor((nearestPoint[1].X - soldierCFrame.Position.X) + 0.5)
					local Grid_Y = math.floor((nearestPoint[1].Y - soldierCFrame.Position.Y) + 0.5) 
					local bitPosition = SwarmModule.EncodePosition(Vector2int16.new(Grid_X, Grid_Y))
					local SoldierBitSend = 0

					SoldierBitSend += bit32.band(bitPosition.X, X_BITS)
					SoldierBitSend += bit32.band(bit32.lshift(bitPosition.Y, 8), Y_BITS)
					SoldierBitSend += bit32.band(bit32.lshift(nearestPoint[2], 16), GRID_ID_BITS)
					table.insert(UnitPacketToSend.SoldierBitstoSend, SoldierBitSend)

					ServerWalkManager.MoveTo(UnitApplied["PositionsofSoldiers"], i, UnitApplied["PositionsofSoldiers"][i], Vector2int16.new(soldierCFrame.Position.X, soldierCFrame.Position.Z), Time, UnitApplied)
					task.wait(Time)
					UnitApplied["PositionsofSoldiers"][i] = Vector2int16.new(soldierCFrame.Position.X, soldierCFrame.Position.Z)
				end)

				if UnitApplied["HPofSoldiers"][i] > 0 then
					moveSoldier()
				end
			end

			idBits += bit32.band(bit32.lshift(convertValue, 12), CHANGED_BITS)
			idBits += bit32.band(Unit, ID_BITS)
			UnitPacketToSend.bitToSend = idBits
			table.insert(isOwnerSelectedUnits, UnitPacketToSend)
		end
	end

	OnTurn:FireAllClients(isOwnerSelectedUnits, bitToSend)
end


local function UnitHalt(player, SelectedUnits)
	local isOwnerSelectedUnits = {}
	local X_BITS = 0xFF          -- 8 bits: positions 0-7
	local Y_BITS = 0xFF00        -- 8 bits: positions 8-15  
	local GRID_ID_BITS = 0xFFF0000  -- 12 bits: positions 16-27

	local ID_BITS = 0b1111_1111_1111_1111
	local CHANGED_BITS = 0b1111_1111_1111_1000

	for _, Unit in pairs(SelectedUnits) do
		local UnitApplied = Units:FindUnit(Unit)
		local convertValue = 1
		local idBits = 0
		local UnitPacketToSend = {
			bitToSend = nil;
			SoldierBitstoSend = {}
		}

		if UnitApplied.Player == player then
			local CenterMass = UnitApplied.CenterMass
			local hitbox = findHitbox(UnitApplied["UnitID"], CenterMass)
			local PositionofCenter = UnitApplied.PositionsofSoldiers[CenterMass]
			local VectorPosition = Vector3.new(PositionofCenter.X, hitbox.Size.Y / 2, PositionofCenter.Y)
			local UnitDecoded = Units.DecodePositioningData({UnitApplied["Position"], UnitApplied["Orientation"]})
			local currentPosition = Vector3.new(UnitDecoded[3], 0, UnitDecoded[4])
			local EncodedPosition = Units.EncodePositioningData(0, UnitDecoded[2], VectorPosition.X, VectorPosition.Z)

			UnitApplied["isHalting"] = true
			TweenPosition(UnitApplied, "Position", UnitApplied["Position"], EncodedPosition[2], GetTime((currentPosition - VectorPosition).Magnitude, 16), UnitApplied)

			for i, soldierPosition in pairs(UnitApplied["PositionsofSoldiers"]) do
				local runPosition = coroutine.wrap(function()
					local CurrentSoldierPosition = Vector3.new(UnitApplied["PositionsofSoldiers"][i].X, 0, UnitApplied["PositionsofSoldiers"][i].Y)
					local UnitAttach = game.ReplicatedStorage.SoldierFormations:FindFirstChild(UnitApplied.TypeOfUnit):FindFirstChild(UnitApplied["Formation"]):FindFirstChild(i)
					local targetUnitCFrame = CFrame.new(VectorPosition) * CFrame.Angles(0, math.rad(UnitDecoded[2]), 0)
					local soldierCFrame = targetUnitCFrame * UnitAttach.CFrame
					local Distance = (CurrentSoldierPosition - soldierCFrame.Position).Magnitude 
					local Time = GetTime(Distance, 16)
					local nearestPoint = SwarmModule.findNearestPoint(soldierCFrame.Position)
					local Grid_X = math.floor((nearestPoint[1].X - soldierCFrame.Position.X) + 0.5)
					local Grid_Y = math.floor((nearestPoint[1].Y - soldierCFrame.Position.Z) + 0.5)  
					local bitPosition = SwarmModule.EncodePosition(Vector2int16.new(Grid_X, Grid_Y))
					local BitSend = 0

					BitSend += bit32.band(bitPosition.X, X_BITS)
					BitSend += bit32.band(bit32.lshift(bitPosition.Y, 8), Y_BITS)
					BitSend += bit32.band(bit32.lshift(nearestPoint[2], 16), GRID_ID_BITS)
					table.insert(UnitPacketToSend.SoldierBitstoSend, BitSend)
					ServerWalkManager.MoveTo(UnitApplied["PositionsofSoldiers"], i, UnitApplied["PositionsofSoldiers"][i], Vector2int16.new(soldierCFrame.Position.X, soldierCFrame.Position.Z), Time, UnitApplied)
				end)

				if UnitApplied["HPofSoldiers"][i] > 0 then
					runPosition()
				end
			end 

			idBits += bit32.band(bit32.lshift(convertValue, 12), CHANGED_BITS)
			idBits += bit32.band(Unit, ID_BITS)
			UnitPacketToSend.bitToSend = idBits
			table.insert(isOwnerSelectedUnits, UnitPacketToSend)
		end
	end

	OnHalt:FireAllClients(isOwnerSelectedUnits)
end

local function UnitMove(player, SelectedUnits, OriginPos)
	local PacketSent = {}
	local OriginUnit = Units:FindUnit(SelectedUnits[1])
	local OriginUnitPosition = Units.DecodePositioningData({OriginUnit["Orientation"], OriginUnit["Position"]})

	for i, PlayerUnit in pairs(SelectedUnits) do
		local UnitApplied = Units:FindUnit(PlayerUnit)
		local UnitPosition = Units.DecodePositioningData({UnitApplied["Orientation"], UnitApplied["Position"]})
		local Distance_X = UnitPosition[3] - OriginUnitPosition[3]
		local Distance_Y = UnitPosition[4] - OriginUnitPosition[4] 

		local newCFrame 
		local position 

		if #SelectedUnits > 1 then
			print("TEST2")
			newCFrame = CFrame.new(OriginPos.X, 0, OriginPos.Z) * CFrame.new(Distance_X, 0, Distance_Y)
			position = newCFrame.Position
		else
			print("TEST")
			position = Vector3.new(OriginPos.X, 0, OriginPos.Z)
		end

		if UnitApplied["HP"] > 0 then
			local TargetPos = Vector3.new(UnitApplied.PositionsofSoldiers[UnitApplied.CenterMass].X, 3.3, UnitApplied.PositionsofSoldiers[UnitApplied.CenterMass].Y) 
			local _, yaw, _ = CFrame.lookAt(TargetPos, position):ToOrientation()
			local Y = math.deg(yaw)

			if UnitApplied.Player == player then
				local nearestPoint = SwarmModule.findNearestPoint(Vector2int16.new(position.X, position.Z))
				local bitToSend = 0
				local GridIDToSend = 0

				local X_BITS = 0b0000_0000_1111_1111_1111_1111_1111
				local Y_BITS = 0b1111_1111_1111_1111_1111_1111_1111
				local ID_BITS = 0b1111_1111_1111_1111_0000_0000_0000
				local GRID_ID_BITS = 0b1111_1111_1111_1111_1111

				local Grid_X = math.floor((nearestPoint[1].X - position.X) + 0.5)
				local Grid_Y = math.floor((nearestPoint[1].Y - position.Z) + 0.5)
				local bitPosition = SwarmModule.EncodePosition(Vector2int16.new(Grid_X, Grid_Y))

				local function moveToPoint(unit)
					local function GetTime(Distance, Speed)
						local TimeCalculated = Distance / Speed
						return TimeCalculated
					end

					local unitType = game.ReplicatedStorage.SoldierFormations:FindFirstChild(UnitApplied["TypeOfUnit"]) 
					local EncodedPosition = Units.EncodePositioningData(0, Y, position.X, position.Z)
					local currentPosition = Vector3.new(UnitApplied["Position"].X, 0, UnitApplied["Position"].Y)
					TweenPosition(UnitApplied, "Position", UnitApplied["Position"], EncodedPosition[2], GetTime((currentPosition - position).Magnitude, 16), UnitApplied)
					UnitApplied["Orientation"] = EncodedPosition[1]

					for i = 1, UnitApplied["NumberOfSoldiers"], 1 do
						local moveSoldier = coroutine.wrap(function()
							local UnitAttach = unitType:FindFirstChild(UnitApplied["Formation"]):FindFirstChild(i)
							local soldierCFrame = CFrame.new(position.X, 0, position.Z) * CFrame.Angles(0, yaw, 0) * UnitAttach.CFrame
							local CurrentSoldierPosition = Vector3.new(UnitApplied["PositionsofSoldiers"][i].X, 0, UnitApplied["PositionsofSoldiers"][i].Y)
							local Distance = (CurrentSoldierPosition - soldierCFrame.Position).Magnitude 
							local Time = GetTime(Distance, 16)

							local newPart = Instance.new("Part")
							newPart.Anchored = true
							newPart.CanCollide = false
							newPart.BrickColor = BrickColor.Blue()
							newPart.Position = soldierCFrame.Position
							newPart.Parent = workspace

							local Hitbox = findHitbox(UnitApplied["UnitID"], i)
							ServerWalkManager.MoveTo(UnitApplied["PositionsofSoldiers"], i, UnitApplied["PositionsofSoldiers"][i], Vector2int16.new(soldierCFrame.Position.X, soldierCFrame.Position.Z), Time, UnitApplied)
							task.wait(Time)
							UnitApplied["PositionsofSoldiers"][i] = Vector2int16.new(soldierCFrame.X, soldierCFrame.Z)
						end)

						if UnitApplied["HPofSoldiers"][i] > 0 then
							moveSoldier()
						end
					end

					UnitApplied.PositionChanged = true
				end

				moveToPoint(UnitApplied)
				bitToSend += bit32.band(bitPosition.X, X_BITS)
				bitToSend += bit32.band(bit32.lshift(bitPosition.Y, 8), Y_BITS) 
				bitToSend += bit32.band(bit32.lshift(PlayerUnit, 16), ID_BITS)

				GridIDToSend += bit32.band(nearestPoint[2], GRID_ID_BITS)

				table.insert(PacketSent, {bitToSend, GridIDToSend, Y})
			end
		end
	end

	print(OriginPos)
	OnMove:FireAllClients(PacketSent)
end

local function UnitCombine(player, unit1, unit2)
	local UnitApplied = Units:FindUnit(unit1)
	local UnitApplied2 = Units:FindUnit(unit2)

	local UnitAppliedPos = Units.DecodePositioningData({Vector2int16.new(UnitApplied["Orientation"]), Vector2int16.new(UnitApplied["Position"])})
	local Unit2AppliedPos = Units.DecodePositioningData({Vector2int16.new(UnitApplied2["Orientation"]), Vector2int16.new(UnitApplied2["Position"])})

	if UnitApplied.Player == player and UnitApplied2.Player == player then
		if UnitApplied.TypeOfUnit == UnitApplied2.TypeOfUnit then
			if (Vector3.new(UnitAppliedPos.X, 0, UnitAppliedPos.Z) - Vector3.new(Unit2AppliedPos.X, 0, Unit2AppliedPos.Z)).Magnitude < 50 then
				local numberOfSoldiers = 0
				local bitToSend = 0
				local convertValue = 1
				local unitType = game.ReplicatedStorage.SoldierFormations:FindFirstChild(UnitApplied["TypeOfUnit"]) 
				local UnitPosition = Units.DecodePositioningData({UnitApplied["Orientation"], UnitApplied["Position"]})
				local position = CFrame.new(UnitPosition[3], 0, UnitPosition[4]) * CFrame.Angles(0, UnitPosition[2], 0)
				local yaw = UnitPosition[2]
				local currentSoldiersKeep = {}
				local soldiersToAdd = {}
				local currentSoldiersKeepHP = {}
				local soldiersToAddHP = {}
				local previousNumber = {}
				local UnitPacketToSend = {
					bitToSend = nil;
					SoldierBitstoSend = {}
				}

				local ID_BITS = 0b1111_1111_1111_1111
				local CHANGED_BITS = 0b1111_1111_1111_1000
				local X_BITS = 0b0000_0000_1111_1111_1111_1111_1111
				local Y_BITS = 0b1111_1111_1111_1111_1111_1111_1111
				local ID_BITS = 0b1111_1111_1111_1111_0000_0000_0000
				local GRID_ID_BITS = 0b1111_1111_1111_1111_1111

				for i = 1, UnitApplied["NumberOfSoldiers"], 1 do
					numberOfSoldiers += 1
					if UnitApplied["HPofSoldiers"][i] > 0 then
						table.insert(currentSoldiersKeep, UnitApplied["PositionofSoldiers"][i])
						table.insert(currentSoldiersKeepHP, UnitApplied["HPofSoldiers"][i])
						table.insert(previousNumber, i)
					end
				end

				for i = 1, UnitApplied2["NumberOfSoldiers"], 1 do
					numberOfSoldiers += 1
					if UnitApplied2["HPofSoldiers"][i] > 0 then
						table.insert(soldiersToAdd, UnitApplied2["PositionofSoldiers"][i])
						table.insert(soldiersToAdd, UnitApplied2["HPofSoldiers"][i])
						table.insert(previousNumber, i)
					end
				end

				if numberOfSoldiers <= game.ReplicatedStorage.Units:FindFirstChild(UnitApplied["TypeOfUnit"]).Values.MaxSoldiers then
					for i, soldier in pairs(currentSoldiersKeep) do
						UnitApplied["PositionsofSoldiers"][i] = soldier
					end

					for i, soldier in pairs(soldiersToAdd) do
						UnitApplied["PositionsofSoldiers"][i] = soldier
					end

					for i, soldier in pairs(currentSoldiersKeepHP) do
						UnitApplied["HPofSoldiers"][i] = soldier
					end

					for i, soldier in pairs(soldiersToAddHP) do
						UnitApplied["HPofSoldiers"][i] = soldier
					end

					for i = 1, UnitApplied["NumberOfSoldiers"], 1 do
						local moveSoldier = coroutine.wrap(function()
							local UnitAttach = unitType:FindFirstChild(UnitApplied["Formation"]):FindFirstChild(i)
							local soldierCFrame = CFrame.new(position.X, 0, position.Z) * CFrame.Angles(0, yaw, 0) * UnitAttach.CFrame
							local CurrentSoldierPosition = Vector3.new(UnitApplied["PositionsofSoldiers"][i].X, 0, UnitApplied["PositionsofSoldiers"][i].Y)
							local Distance = (CurrentSoldierPosition - soldierCFrame.Position).Magnitude 
							local Time = GetTime(Distance, 16)

							local nearestPoint = SwarmModule.findNearestPoint(soldierCFrame.Position)
							local Grid_X = math.floor((nearestPoint[1].X - soldierCFrame.Position.X) + 0.5)
							local Grid_Y = math.floor((nearestPoint[1].Y - soldierCFrame.Position.Z) + 0.5)  
							local bitPosition = SwarmModule.EncodePosition(Vector2int16.new(Grid_X, Grid_Y))
							local BitSend = 0

							BitSend += bit32.band(bitPosition.X, X_BITS)
							BitSend += bit32.band(bit32.lshift(bitPosition.Y, 8), Y_BITS)
							BitSend += bit32.band(bit32.lshift(nearestPoint[2], 16), GRID_ID_BITS)
							
							local Hitbox = findHitbox(UnitApplied["UnitID"], i)
							ServerWalkManager.MoveTo(UnitApplied["PositionsofSoldiers"], i, UnitApplied["PositionsofSoldiers"][i], Vector2int16.new(soldierCFrame.Position.X, soldierCFrame.Position.Z), Time, UnitApplied)
							table.insert(UnitPacketToSend.SoldierBitstoSend, BitSend)
							task.wait(Time)
							UnitApplied["PositionsofSoldiers"][i] = Vector2int16.new(soldierCFrame.X, soldierCFrame.Z)
						end)

						moveSoldier()
					end

					bitToSend += bit32.band(bit32.lshift(convertValue, 12), CHANGED_BITS)
					bitToSend += bit32.band(unit1, ID_BITS)
					UnitPacketToSend.bitToSend = bitToSend

					OnCombine:FireAllClients(UnitPacketToSend, unit2, previousNumber)		
					Units:Remove(unit2) 
				end
			end
		end
	end
end

local function UnitChangeAttack(player, SelectedUnits, attackPattern)
	local isOwnerSelectedUnits = {}

	for i, Unit in pairs(SelectedUnits) do
		for i, Unit in pairs(SelectedUnits) do
			local UnitApplied = Units:FindUnit(Unit)

			if UnitApplied.Player == player then
				UnitApplied.AttackPattern = attackPattern
				table.insert(isOwnerSelectedUnits, Unit)
			end
		end
	end

	OnChangeAttack:FireAllClients(isOwnerSelectedUnits, attackPattern)
end

local function SpawnUnit(player, unitType)
	local newId = math.random(1, 1000)
	local unit = game.ReplicatedStorage.Units:FindFirstChild(unitType)
	local EncodedPosition = Units.EncodePositioningData(math.random(0, 25), 0, math.random(0, 25), 0) 

	local function createHitBox(position, unit, i)
		local findSoldier = game.ReplicatedStorage.DrawSoldiers:FindFirstChild(unit["TypeOfUnit"])["heavy_infantry_CLOSE"]
		local newHitBox = Instance.new("Part", workspace.TempParts)
		local newStringValue = Instance.new("StringValue", newHitBox)
		local orientation, size = findSoldier:GetBoundingBox()

		newStringValue.Value = unit["UnitID"]..", "..i
		newHitBox.Transparency = 1
		newHitBox.Size = Vector3.new(size.X, size.Y, size.Z * 2)
		newHitBox.Name = "Hitbox"
		newHitBox.CollisionGroup = "Raycasts"
		newHitBox.Position = Vector3.new(position.X, size.Y / 2, position.Y)
		newHitBox.Anchored = true
	end 

	local newUnit = {
		Orientation = EncodedPosition[1];
		Position = EncodedPosition[2];
		Player = player;
		PositionsofSoldiers = {};
		TypeOfUnit = unitType;
		HP = unit.Values.HP.Value;
		Cohesion = unit.Values.Cohesion.Value;
		NumberOfSoldiers = unit.Values.MaxSoldiers.Value; 
		Formation = "Double Line";
		AttackPattern = "Spear Wall";
		CenterMass = 5;
		HPofSoldiers = {};
		AttackingUnits = {};
		MovingSoldiers = {};
		UnitID = nil;
		PositionChanged = false;
		UpdatePositions = false;
		isAttacking = false;
		onCooldown = false;
		changedTarget = false;
		isHalting = false;
	}

	for _, Unit in pairs(Units.UnitPositions) do
		if Unit["UnitID"] == newId then
			newId = math.random(1, 1000)
		end
	end 

	local Slot = Instance.new("IntValue")
	Slot.Name = "Slot"..#player.Slots:GetChildren() 
	Slot.Value = newId
	Slot.Parent = player.Slots

	newUnit["UnitID"] = newId 
	table.insert(Units.UnitPositions, newUnit)

	for i = 1, unit.Values.MaxSoldiers.Value, 1 do
		local UnitAttach = unit.MovePart:FindFirstChild(i)
		local newSoldierCFrame = CFrame.new(newUnit["Position"].X, 0, newUnit["Position"].Y) * CFrame.new(UnitAttach.CFrame.Position.X, 0, UnitAttach.CFrame.Position.Z)

		table.insert(newUnit["HPofSoldiers"], unit.Values.HP.Value / unit.Values.MaxSoldiers.Value)
		table.insert(newUnit["PositionsofSoldiers"], Vector2int16.new(newSoldierCFrame.Position.X, newSoldierCFrame.Position.Z))
		table.insert(newUnit["MovingSoldiers"], true)
		createHitBox(newUnit["PositionsofSoldiers"][i], newUnit, i)
	end
	
	local originalMovingSoldiers = newUnit["MovingSoldiers"]
	newUnit["MovingSoldiers"] = createMonitoredTable(function(key, value)
		if value == false and areAllFalse(newUnit["MovingSoldiers"]) then
			-- All soldiers finished moving, trigger pending callback
			if pendingCallbacks[newUnit] then
				pendingCallbacks[newUnit]()
				pendingCallbacks[newUnit] = nil
			end
		end
	end)
 
	-- Copy the original values into the monitored table
	for i, v in ipairs(originalMovingSoldiers) do
		newUnit["MovingSoldiers"][i] = v
	end

	OnSpawn:FireAllClients(player, unitType, newUnit["UnitID"], newUnit["Position"])
end

local function RoutUnit(player, unit, position) 
	if unit.Player == player then
		OnRout:FireAllClients(player, unit, position)
	end
end

local function checkInBounds(unit)
	local AppliedUnit = Units:FindUnit(unit)
	local cellRadiusInRange = game.ReplicatedStorage.Units:FindFirstChild(AppliedUnit["TypeOfUnit"]).Values.Range.Value

	local Targets = SwarmModule.findClosestUnit(AppliedUnit, cellRadiusInRange, 50, 75, getPivotDistance, filterFunc, AppliedUnit["Player"])

	if #Targets > 0 then
		AppliedUnit["changedTarget"] = false

		for _, v in pairs(Targets) do
			if not table.find(AppliedUnit.AttackingUnits, v["UnitID"]) or AppliedUnit["UpdatePositions"] == true then
				print("TESTSDGTDFH")
				AppliedUnit["changedTarget"] = true
			end
		end

		if AppliedUnit["changedTarget"] == true then
			for _, TargetUnit in pairs(Targets) do
				table.insert(AppliedUnit.AttackingUnits, TargetUnit["UnitID"])
			end
		end

		CheckIfInBounds:FireAllClients(AppliedUnit, Targets)
	else
		if AppliedUnit["isAttacking"] == true then
			AppliedUnit.isAttacking = false
		end
	end
end

local function initiateCooldown(unit)
	if unit["onCooldown"] == false then
		unit["onCooldown"] = true
		OnAttack:FireAllClients(unit["UnitID"])
		task.wait(game.ReplicatedStorage.Units:FindFirstChild(unit["TypeOfUnit"]).Values.Cooldown.Value)
		unit["onCooldown"] = false
	end
end

local function assignSoldierTargets(player, unit, enemyUnits, moveBackandForth, HorizontalUnit)
	local AppliedUnit = Units:FindUnit(unit)

	if not AppliedUnit then
		return
	end

	print("Starting soldier targeting assignment")
	if typeof(enemyUnits) ~= "table" then
		enemyUnits = {enemyUnits}
	end

	local setTargets = {}
	local UnitIDBitsToSend = 0

	-- Bit masks
	local unitID_BITS   = 0b0000_0000_0000_1111_1111_1111
	local enemyID_BITS  = 0b1111_1111_1111_0000_0000_0000
	local SOLDIER_BITS  = 0b1111_1111_1111_1111_1111_1111_1111_0000

	-- Helper function
	local function validatePosition(pos)
		if pos == nil then return Vector3.zero end
		if typeof(pos) == "Vector3" then
			if pos.X ~= pos.X or pos.Y ~= pos.Y or pos.Z ~= pos.Z then
				print("WARNING: NaN detected in position, using zero")
				return Vector3.zero
			end
			if not (math.abs(pos.X) < 1e6 and math.abs(pos.Y) < 1e6 and math.abs(pos.Z) < 1e6) then
				return Vector3.zero
			end
			return pos
		end
		return Vector3.zero
	end

	-- Step 1: Collect all available enemy soldiers with HP > 0
	local availableEnemySoldiers = {}

	for enemyUnitIndex, enemyUnit in pairs(enemyUnits) do
		local TargetUnit = Units:FindUnit(enemyUnit)
		if TargetUnit then
			for j = 1, TargetUnit["NumberOfSoldiers"] do
				if TargetUnit["PositionsofSoldiers"][j] and TargetUnit["HPofSoldiers"][j] and TargetUnit["HPofSoldiers"][j] > 0 then
					local enemySoldierPos = Vector3.new(TargetUnit["PositionsofSoldiers"][j].X, 0, TargetUnit["PositionsofSoldiers"][j].Y)
					table.insert(availableEnemySoldiers, {
						unitID = enemyUnit,
						unitIndex = enemyUnitIndex,
						soldierIndex = j,
						position = enemySoldierPos,
						assignedCount = 0 -- Track how many soldiers are targeting this enemy
					})
				end
			end
		end
	end

	-- Step 2: Create attacking soldiers list with HP > 0
	local attackingSoldiers = {}
	for i = 1, AppliedUnit["NumberOfSoldiers"] do
		if AppliedUnit["HPofSoldiers"][i] and AppliedUnit["HPofSoldiers"][i] > 0 then
			local soldierPos = Vector3.new(AppliedUnit["PositionsofSoldiers"][i].X, 0, AppliedUnit["PositionsofSoldiers"][i].Y)
			table.insert(attackingSoldiers, {
				soldierIndex = i,
				position = soldierPos,
				assignedTarget = nil
			})
		end
	end

	-- Early exit checks
	if #attackingSoldiers == 0 then
		print("DEBUG: No attacking soldiers with HP > 0")
		return
	end

	if #availableEnemySoldiers == 0 then
		print("DEBUG: No enemy soldiers with HP > 0")
		return
	end

	print("DEBUG: Found", #attackingSoldiers, "attacking soldiers and", #availableEnemySoldiers, "enemy soldiers")

	-- SIMPLE NEAREST-NEIGHBOR ASSIGNMENT WITH LOAD BALANCING
	-- Each soldier gets their nearest enemy, but we balance assignments if attackers outnumber defenders

	for _, attacker in ipairs(attackingSoldiers) do
		local nearestEnemy = nil
		local nearestDistance = math.huge

		-- Find the nearest enemy that's still alive
		for _, enemy in ipairs(availableEnemySoldiers) do
			-- Verify enemy is still alive
			local enemyUnit = Units:FindUnit(enemy.unitID)
			if enemyUnit and enemyUnit["HPofSoldiers"][enemy.soldierIndex] and 
				enemyUnit["HPofSoldiers"][enemy.soldierIndex] > 0 then

				local distance = (attacker.position - enemy.position).Magnitude

				-- Prefer enemies with fewer attackers assigned (load balancing)
				-- If distances are very close (within 10%), prefer less-targeted enemy
				if distance < nearestDistance * 0.9 then
					-- This enemy is significantly closer
					nearestDistance = distance
					nearestEnemy = enemy
				elseif distance < nearestDistance * 1.1 and enemy.assignedCount < (nearestEnemy and nearestEnemy.assignedCount or math.huge) then
					-- Distance is similar, but this enemy has fewer attackers
					nearestDistance = distance
					nearestEnemy = enemy
				end
			end
		end

		if nearestEnemy then
			attacker.assignedTarget = {
				unitID = nearestEnemy.unitID,
				soldierIndex = nearestEnemy.soldierIndex,
				position = nearestEnemy.position
			}
			nearestEnemy.assignedCount = nearestEnemy.assignedCount + 1

			print("DEBUG: Soldier", attacker.soldierIndex, "→ Enemy soldier", nearestEnemy.soldierIndex, 
				"(Unit", nearestEnemy.unitID, ") Distance:", math.floor(nearestDistance * 10) / 10,
				"Attackers on target:", nearestEnemy.assignedCount)
		else
			print("DEBUG: Soldier", attacker.soldierIndex, "could not find valid target")
		end
	end

	-- Build the setTargets table and send to clients
	for _, attacker in ipairs(attackingSoldiers) do
		if attacker.assignedTarget then
			local i = attacker.soldierIndex
			local targetUnit = attacker.assignedTarget.unitID
			local targetSoldier = attacker.assignedTarget.soldierIndex

			setTargets[i] = targetSoldier .. "," .. targetUnit
		end
	end

	-- Send targeting data
	if next(setTargets) then
		UnitIDBitsToSend += bit32.band(unit, unitID_BITS)
		UnitIDBitsToSend += bit32.band(bit32.lshift(enemyUnits[1], 12), enemyID_BITS)

		AssignSoldierTargets:FireAllClients(UnitIDBitsToSend, setTargets)
		print("DEBUG: Sent targeting assignments for", #attackingSoldiers, "soldiers")

		-- Debug: Show assignment summary
		local assignmentCounts = {}
		for _, enemy in ipairs(availableEnemySoldiers) do
			if enemy.assignedCount > 0 then
				table.insert(assignmentCounts, string.format("Enemy %d (Unit %d): %d attackers", 
					enemy.soldierIndex, enemy.unitID, enemy.assignedCount))
			end
		end
		print("Assignment summary:", table.concat(assignmentCounts, " | "))
	else
		print("DEBUG: No targeting assignments to send")
	end
end

local function pointToNearestSoldier(player, unit, enemyUnits, moveBackandForth, HorizontalUnit)
	-- IMMEDIATE DEBUG CHECK
	local AppliedUnit = Units:FindUnit(unit)

	-- STOP ALL MOVEMENT IMMEDIATELY IF CHANGEDTARGET IS FALSE
	if AppliedUnit["changedTarget"] ~= true then
		print("TEST")
		-- Cancel ALL existing tweens 
		assignSoldierTargets(player, unit, enemyUnits, moveBackandForth, HorizontalUnit)
		initiateCooldown(AppliedUnit)
		return
	end

	if typeof(enemyUnits) ~= "table" then
		enemyUnits = {enemyUnits}
	end

	local setPositions = {}
	local UnitIDBitsToSend = 0

	-- Bit masks
	local unitID_BITS   = 0b0000_0000_0000_1111_1111_1111
	local enemyID_BITS  = 0b1111_1111_1111_0000_0000_0000
	local X_BITS        = 0b0000_0000_1111_1111_1111_1111_1111_1111
	local Y_BITS        = 0b1111_1111_1111_1111_1111_1111_1111_1111
	local GRID_ID_BITS  = 0b1111_1111_1111_1111_0000_0000_0000_1111
	local SOLDIER_BITS  = 0b1111_1111_1111_1111_1111_1111_1111_0000

	-- Configuration constants
	local MAX_ENGAGEMENT_DISTANCE = 25  
	local MIN_ENGAGEMENT_DISTANCE = 3.0
	local FORMATION_DISTANCE      = 2.0

	-- Helper functions with NaN protection
	local function validatePosition(pos)
		if pos == nil then return Vector3.zero end
		if typeof(pos) == "Vector3" then
			if pos.X ~= pos.X or pos.Y ~= pos.Y or pos.Z ~= pos.Z then
				print("WARNING: NaN detected in position, using zero")
				return Vector3.zero
			end
			if not (math.abs(pos.X) < 1e6 and math.abs(pos.Y) < 1e6 and math.abs(pos.Z) < 1e6) then
				return Vector3.zero
			end
			return pos
		end
		return Vector3.zero
	end

	local function safeVector3(x, y, z)
		y = (y == y) and y or 0  
		x = (x == x) and x or 0
		z = (z == z) and z or 0
		return Vector3.new(x, y, z)
	end

	local function calculateDirectionToEnemies(attackerPos, avgEnemyPos)
		local dirToEnemies = (avgEnemyPos - attackerPos)
		local magnitude = dirToEnemies.Magnitude

		if magnitude < 0.001 then
			local unitOrientation = AppliedUnit["Orientation"]
			return Vector3.new(math.sin(unitOrientation.Y), 0, math.cos(unitOrientation.Y))
		end

		return dirToEnemies / magnitude
	end

	local function calculatePerpendicularVector(direction)
		local rightVector = Vector3.new(-direction.Z, 0, direction.X)

		if rightVector.Magnitude < 0.001 then
			return Vector3.new(1, 0, 0)
		end

		return rightVector.Unit
	end

	-- Calculate average enemy positions
	local enemyPositions = {}
	local totalEnemyPos = Vector3.zero
	local validEnemyCount = 0

	for _, enemyUnit in pairs(enemyUnits) do
		local TargetUnit = Units:FindUnit(enemyUnit)
		if TargetUnit then
			local targetDecoded = Units.DecodePositioningData({TargetUnit["Orientation"], TargetUnit["Position"]})
			local targetPos = validatePosition(Vector3.new(targetDecoded[3], 0, targetDecoded[4]))
			table.insert(enemyPositions, targetPos)
			totalEnemyPos = totalEnemyPos + targetPos
			validEnemyCount = validEnemyCount + 1
		end
	end

	if validEnemyCount == 0 then
		initiateCooldown(AppliedUnit)
		return
	end

	local avgEnemyPos = totalEnemyPos / validEnemyCount
	local attackerDecoded = Units.DecodePositioningData({AppliedUnit["Orientation"], AppliedUnit["Position"]})
	local attackerPos = validatePosition(Vector3.new(attackerDecoded[3], 0, attackerDecoded[4]))

	-- Calculate average distance to enemies
	local function calculateAverageDistanceToEnemies(attackerPos, enemyUnits)
		local totalDistance = 0
		local enemyCount = 0

		for _, enemyUnit in pairs(enemyUnits) do
			local TargetUnit = Units:FindUnit(enemyUnit)
			if TargetUnit then
				local targetDecoded = Units.DecodePositioningData({TargetUnit["Orientation"], TargetUnit["Position"]})
				local targetPos = validatePosition(Vector3.new(targetDecoded[3], 0, targetDecoded[4]))
				totalDistance = totalDistance + (attackerPos - targetPos).Magnitude
				enemyCount = enemyCount + 1
			end
		end

		return enemyCount > 0 and (totalDistance / enemyCount) or 0
	end

	local avgDistanceToEnemies = calculateAverageDistanceToEnemies(attackerPos, enemyUnits)

	-- Get unit type for formation offsets
	local unitType = game.ReplicatedStorage.Units:FindFirstChild(AppliedUnit["TypeOfUnit"])
	if not unitType or not unitType.MovePart then
		print("ERROR: Unit type or MovePart not found for", AppliedUnit["TypeOfUnit"])
		initiateCooldown(AppliedUnit)
		return
	end

	-- MAIN FORMATION MOVEMENT FUNCTION
	local function performFormationMovement()
		local dirToEnemies = calculateDirectionToEnemies(attackerPos, avgEnemyPos)
		local rightVector = calculatePerpendicularVector(dirToEnemies)

		-- Calculate engagement center
		local distanceToMove = math.min(avgDistanceToEnemies * 0.4, avgDistanceToEnemies - MIN_ENGAGEMENT_DISTANCE)
		distanceToMove = math.max(0, distanceToMove)
		local engagementCenter = attackerPos + (dirToEnemies * distanceToMove)

		local function calculateSoldierFormationPosition(formationIndex, totalAliveSoldiers, unitAttach)
			local formationOffset = unitAttach.CFrame.Position
			local distanceScale = math.min(1.5, avgDistanceToEnemies / MAX_ENGAGEMENT_DISTANCE)
			local scaledFormationDistance = FORMATION_DISTANCE * distanceScale

			local soldierPosition = engagementCenter + 
				(rightVector * formationOffset.X) +
				(Vector3.new(0, 1, 0) * formationOffset.Y) +
				(dirToEnemies * formationOffset.Z)

			return soldierPosition
		end

		local function encodeGridPosition(worldPosition, targetPosition)
			local nearestPoint = SwarmModule.findNearestPoint(targetPosition)
			if not nearestPoint or not nearestPoint[1] then
				print("ERROR: Could not find nearest point for position:", targetPosition)
				return nil
			end

			local Grid_X = math.floor((nearestPoint[1].X - targetPosition.X) + 0.5)
			local Grid_Y = math.floor((nearestPoint[1].Y - targetPosition.Z) + 0.5)

			Grid_X = math.max(-32768, math.min(32767, Grid_X))
			Grid_Y = math.max(-32768, math.min(32767, Grid_Y))

			return SwarmModule.EncodePosition(Vector2int16.new(Grid_X, Grid_Y))
		end

		-- Collect all attachments with their side (left/right) and forward position
		local allAttachments = {}
		for i = 1, AppliedUnit["NumberOfSoldiers"] do
			local attachment = unitType.MovePart:FindFirstChild(tostring(i))
			if attachment then
				local attachPos = attachment.CFrame.Position
				local forwardness = attachPos.X * dirToEnemies.X + attachPos.Z * dirToEnemies.Z
				local sideways = attachPos.X * rightVector.X + attachPos.Z * rightVector.Z

				table.insert(allAttachments, {
					index = i,
					attachment = attachment,
					forwardness = forwardness,
					sideways = sideways,
					position = attachPos
				})
			end
		end

		-- Group attachments by side (left, center, right)
		local leftAttachments = {}
		local centerAttachments = {}
		local rightAttachments = {}

		for _, attach in ipairs(allAttachments) do
			if attach.sideways < -0.5 then
				table.insert(leftAttachments, attach)
			elseif attach.sideways > 0.5 then
				table.insert(rightAttachments, attach)
			else
				table.insert(centerAttachments, attach)
			end
		end

		-- Sort each group by forwardness (most forward first)
		local function sortByForward(a, b) return a.forwardness > b.forwardness end
		table.sort(leftAttachments, sortByForward)
		table.sort(centerAttachments, sortByForward)
		table.sort(rightAttachments, sortByForward)

		-- Assign alive soldiers to forward positions ON THEIR SIDE ONLY
		local aliveSoldiers = {}
		local leftIndex, centerIndex, rightIndex = 1, 1, 1

		for i = 1, AppliedUnit["NumberOfSoldiers"] do
			if AppliedUnit["HPofSoldiers"][i] and AppliedUnit["HPofSoldiers"][i] > 0 then
				-- Find which side this soldier originally belongs to
				local originalAttach = unitType.MovePart:FindFirstChild(tostring(i))
				if originalAttach then
					local attachPos = originalAttach.CFrame.Position
					local sideways = attachPos.X * rightVector.X + attachPos.Z * rightVector.Z

					local targetAttachment = nil

					if sideways < -0.5 and leftIndex <= #leftAttachments then
						targetAttachment = leftAttachments[leftIndex]
						leftIndex = leftIndex + 1
					elseif sideways > 0.5 and rightIndex <= #rightAttachments then
						targetAttachment = rightAttachments[rightIndex]
						rightIndex = rightIndex + 1
					elseif centerIndex <= #centerAttachments then
						targetAttachment = centerAttachments[centerIndex]
						centerIndex = centerIndex + 1
					end

					if targetAttachment then
						table.insert(aliveSoldiers, {
							index = i,
							attachment = targetAttachment.attachment
						})
						print("🎯 Soldier", i, "assigned to attachment", targetAttachment.index, "on same side")
					end
				end
			end
		end

		print("DEBUG: Assigned", #aliveSoldiers, "alive soldiers to FORWARD positions ON THEIR SIDE")
		local totalAliveSoldiers = #aliveSoldiers

		if totalAliveSoldiers == 0 then
			assignSoldierTargets(player, unit, enemyUnits, moveBackandForth, HorizontalUnit)
			initiateCooldown(AppliedUnit)
			return
		end

		-- Process soldiers and move them
		local processedSoldiers = 0
		local soldierMoveData = {}

		for formationIndex, soldierData in ipairs(aliveSoldiers) do
			local i = soldierData.index
			local UnitAttach = soldierData.attachment

			local soldierPosData = AppliedUnit["PositionsofSoldiers"][i]
			local currentSoldierPos = Vector3.new(soldierPosData.X, 0, soldierPosData.Y)

			-- Calculate target using current formation index (compresses formation naturally)
			local targetPosition = calculateSoldierFormationPosition(formationIndex, totalAliveSoldiers, UnitAttach)

			local Distance = (currentSoldierPos - targetPosition).Magnitude
			if Distance < 0.1 then
				continue
			end

			local bitPosition = encodeGridPosition(currentSoldierPos, targetPosition)
			if not bitPosition then
				continue
			end

			local nearestPoint = SwarmModule.findNearestPoint(targetPosition)
			if nearestPoint and nearestPoint[1] then
				local Grid_X = math.floor((nearestPoint[1].X - targetPosition.X) + 0.5)
				local Grid_Y = math.floor((nearestPoint[1].Y - targetPosition.Z) + 0.5)

				local bitToSend = 0
				bitToSend += bit32.band(bitPosition.X, X_BITS)
				bitToSend += bit32.band(bit32.lshift(bitPosition.Y, 8), Y_BITS) 
				bitToSend += bit32.band(bit32.lshift(nearestPoint[2], 16), GRID_ID_BITS)

				setPositions[i] = bitToSend .. ",TBD"
				processedSoldiers = processedSoldiers + 1

				if Distance > 0.1 then
					table.insert(soldierMoveData, {
						soldierIndex = i,
						currentPos = soldierPosData,
						targetPos = Vector2int16.new(targetPosition.X, targetPosition.Z),
						time = GetTime(Distance, 16)
					})
					print("QUEUED MOVEMENT: Soldier", i, "moving", Distance, "studs")
				end
			end
		end

		-- Execute movements
		if #soldierMoveData > 0 then
			for _, moveData in ipairs(soldierMoveData) do
				local Hitbox = findHitbox(AppliedUnit["UnitID"], moveData.soldierIndex)
				if Hitbox then
					ServerWalkManager.MoveTo(
						AppliedUnit["PositionsofSoldiers"],
						moveData.soldierIndex,
						moveData.currentPos,
						moveData.targetPos,
						moveData.time,
						AppliedUnit,
						true
					)
				end
			end
		end

		AppliedUnit["isAttacking"] = true

		if processedSoldiers > 0 then
			UnitIDBitsToSend += bit32.band(unit, unitID_BITS)
			UnitIDBitsToSend += bit32.band(bit32.lshift(enemyUnits[1], 12), enemyID_BITS)

			FindNearestSoldier:FireAllClients(UnitIDBitsToSend, setPositions, moveBackandForth)

			if areAllFalse(AppliedUnit["MovingSoldiers"]) then
				task.spawn(function()
					assignSoldierTargets(player, unit, enemyUnits, moveBackandForth, HorizontalUnit)
					initiateCooldown(AppliedUnit)
				end)
			else
				pendingCallbacks[AppliedUnit] = function()
					assignSoldierTargets(player, unit, enemyUnits, moveBackandForth, HorizontalUnit)
					initiateCooldown(AppliedUnit)
				end
			end
		else
			assignSoldierTargets(player, unit, enemyUnits, moveBackandForth, HorizontalUnit)
			initiateCooldown(AppliedUnit)
		end
	end

	performFormationMovement()
end 

local function findNearestSoldier(player, unit, enemyUnits, moveBackandForth, HorizontalUnit)
	if typeof(enemyUnits) ~= "table" then
		enemyUnits = { enemyUnits }
	end

	local AppliedUnit = Units:FindUnit(unit)
	if not AppliedUnit then 
		return 
	end

	local setPositions = {}
	local targetPositions = {}

	-- BIT MASK CONSTANTS (kept exactly as-is)
	local unitID_BITS = 0x0FFF
	local enemyID_BITS = 0xFFF000
	local X_BITS = 0x00FFFFFF
	local Y_BITS = 0xFFFFFFFF
	local GRID_ID_BITS = 0xFFFF000F
	local SOLDIER_BITS = 0xFFFFFFF0

	-- POSITION VALIDATION
	local function validatePosition(pos)
		if pos == nil then return Vector3.zero end
		if typeof(pos) == "Vector3" then
			if not (math.abs(pos.X) < 1e6 and math.abs(pos.Y) < 1e6 and math.abs(pos.Z) < 1e6) then
				return Vector3.zero
			end
			return pos
		end
		return Vector3.zero
	end

	-- DIRECTION CALCULATION
	local function safeDirection(from, to)
		local delta = to - from
		if delta.Magnitude < 0.001 then
			return Vector3.new(0, 0, -1)
		end
		return delta.Unit
	end

	-- GET ALL VALID ENEMY SOLDIERS
	local function getAllEnemySoldierPositions()
		local allEnemySoldiers = {}
		for _, enemyUnitID in ipairs(enemyUnits) do
			local enemyUnit = Units:FindUnit(enemyUnitID)
			if enemyUnit then
				for soldierIdx = 1, enemyUnit["NumberOfSoldiers"] do
					if enemyUnit["HPofSoldiers"][soldierIdx] > 0 then
						local enemyPos = enemyUnit["PositionsofSoldiers"][soldierIdx]
						table.insert(allEnemySoldiers, {
							unitID = enemyUnitID,
							soldierIdx = soldierIdx,
							position = Vector3.new(enemyPos.X, 0, enemyPos.Y),
							used = false
						})
					end
				end
			end
		end

		return allEnemySoldiers
	end

	-- POSITION SOLDIERS NEXT TO TARGETS WITH SPACING TO AVOID BLOBBING
	local function positionSoldiersNextToTargets(attackerUnit, allEnemySoldiers, meleeDistance, attackerUnitCenter, enemyUnitCenter)
		local soldierPositions = {}
		local targetAssignments = {}

		meleeDistance = meleeDistance or 0.4
		local unitToUnitDirection = safeDirection(attackerUnitCenter, enemyUnitCenter)
		local battleLineDirection = Vector3.new(-unitToUnitDirection.Z, 0, unitToUnitDirection.X)

		local numSoldiers = attackerUnit["NumberOfSoldiers"]
		local spacing = 1.0  -- spacing to prevent blobbing
		local lineStart = -(numSoldiers - 1) * spacing * 0.5
		local frontLineCenter = attackerUnitCenter + (unitToUnitDirection * 2.5)

		-- Initial positions with spacing
		for ourSoldierIdx = 1, numSoldiers do
			if attackerUnit["HPofSoldiers"][ourSoldierIdx] > 0 then
				local lineOffset = lineStart + (ourSoldierIdx - 1) * spacing
				soldierPositions[ourSoldierIdx] = frontLineCenter + (battleLineDirection * lineOffset)
			end
		end

		-- UNIQUE ENEMY ASSIGNMENT
		local enemyCount = #allEnemySoldiers
		for ourSoldierIdx = 1, numSoldiers do
			if attackerUnit["HPofSoldiers"][ourSoldierIdx] > 0 then
				local closestDist = math.huge
				local closestEnemyIndex = nil

				-- Find closest unassigned enemy
				for enemyIndex, enemySoldier in ipairs(allEnemySoldiers) do
					if not enemySoldier.used then
						local dist = (soldierPositions[ourSoldierIdx] - enemySoldier.position).Magnitude
						if dist < closestDist then
							closestDist = dist
							closestEnemyIndex = enemyIndex
						end
					end
				end

				if closestEnemyIndex then
					-- Assign enemy soldier
					local targetEnemy = allEnemySoldiers[closestEnemyIndex]
					targetEnemy.used = true
					targetAssignments[ourSoldierIdx] = {
						unitID = targetEnemy.unitID,
						soldierIdx = targetEnemy.soldierIdx,
						position = targetEnemy.position
					}
				else
					-- Fallback: spread extra soldiers in front of enemy line
					local lineSpacing = 1.0
					local lineCenter = enemyUnitCenter
					local fallbackOffset = ((ourSoldierIdx - 1) - (numSoldiers - 1) * 0.5) * lineSpacing
					local fallbackPos = lineCenter + (battleLineDirection * fallbackOffset)
					targetAssignments[ourSoldierIdx] = {
						soldierIdx = 0,
						position = fallbackPos
					}
				end
			end
		end

		-- Oscillation and final adjustments
		local midpoint = attackerUnitCenter + (unitToUnitDirection * ((enemyUnitCenter - attackerUnitCenter).Magnitude * 0.5))
		for ourSoldierIdx = 1, numSoldiers do
			if attackerUnit["HPofSoldiers"][ourSoldierIdx] > 0 then
				local soldierPosition = soldierPositions[ourSoldierIdx]

				if moveBackandForth and targetAssignments[ourSoldierIdx] then
					local oscillationMagnitude = 0.1
					local oscillation = math.sin(tick() * 2 + ourSoldierIdx) * oscillationMagnitude
					local oscillatedPos = soldierPosition + (battleLineDirection * oscillation)

					-- Ensure soldier stays in front of target
					local toTarget = targetAssignments[ourSoldierIdx].position - oscillatedPos
					if toTarget:Dot(unitToUnitDirection) > 0 then
						soldierPosition = oscillatedPos
					end
				end

				-- Prevent soldiers from going behind any enemy soldier
				for _, enemySoldier in pairs(allEnemySoldiers) do
					local toEnemy = enemySoldier.position - soldierPosition
					if toEnemy:Dot(unitToUnitDirection) < 0 then
						soldierPosition = enemySoldier.position - (unitToUnitDirection * 0.1)
					end
				end

				soldierPositions[ourSoldierIdx] = soldierPosition
			end
		end

		return soldierPositions, targetAssignments
	end

	-- MAIN LOOP
	for _, enemyUnit in ipairs(enemyUnits) do
		local TargetUnit = Units:FindUnit(enemyUnit)
		if not TargetUnit then continue end

		local attackerDecoded = Units.DecodePositioningData({AppliedUnit["Orientation"], AppliedUnit["Position"]})
		local targetDecoded = Units.DecodePositioningData({TargetUnit["Orientation"], TargetUnit["Position"]})
		local attackerPos = validatePosition(Vector3.new(attackerDecoded[3], 0, attackerDecoded[4]))
		local targetPos = validatePosition(Vector3.new(targetDecoded[3], 0, targetDecoded[4]))

		local allEnemySoldiers = getAllEnemySoldierPositions()
		local soldierPositions, targetAssignments = positionSoldiersNextToTargets(
			AppliedUnit, allEnemySoldiers, 0.1, attackerPos, targetPos
		)

		for i = 1, AppliedUnit["NumberOfSoldiers"] do
			if AppliedUnit["HPofSoldiers"][i] > 0 and soldierPositions[i] then
				local finalPos = soldierPositions[i]

				if targetAssignments[i] then
					local targetPos = targetAssignments[i].position
					local distanceToTarget = (finalPos - targetPos).Magnitude
					if distanceToTarget > 0.6 then
						local directionToTarget = safeDirection(finalPos, targetPos)
						finalPos = targetPos - (directionToTarget * 0.4)
					end
				end

				local finalPos2D = Vector2.new(finalPos.X, finalPos.Z)
				local worldPos = Vector2int16.new(math.floor(finalPos2D.X + 0.5), math.floor(finalPos2D.Y + 0.5))
				local nearestPoint = SwarmModule.findNearestPoint(worldPos)

				if nearestPoint and nearestPoint[1] then
					local Grid_X = math.floor((nearestPoint[1].X - worldPos.X) + 0.5)
					local Grid_Y = math.floor((nearestPoint[1].Y - worldPos.Y) + 0.5)
					local bitPosition = SwarmModule.EncodePosition(Vector2int16.new(Grid_X, Grid_Y))
					local Distance = (Vector3.new(AppliedUnit["PositionsofSoldiers"][i].X, 0, AppliedUnit["PositionsofSoldiers"][i].Y) - Vector3.new(worldPos.X, 0, worldPos.Y)).Magnitude 
					local Time = GetTime(Distance, 16)

					local bitToSend = bit32.band(bitPosition.X, X_BITS) +
						bit32.band(bit32.lshift(bitPosition.Y, 8), Y_BITS) +
						bit32.band(bit32.lshift(nearestPoint[2], 16), GRID_ID_BITS)

					if targetAssignments[i] then
						bitToSend = bitToSend + bit32.band(
							bit32.lshift(targetAssignments[i].soldierIdx, 28), 
							SOLDIER_BITS
						)
						setPositions[i] = bitToSend..","..targetAssignments[i].unitID
					else
						setPositions[i] = bitToSend..","..enemyUnit
					end

					AppliedUnit["PositionsofSoldiers"][i] = worldPos

					local Hitbox = findHitbox(AppliedUnit["UnitID"], i)
					if Hitbox then
						ServerWalkManager.MoveTo(AppliedUnit["PositionsofSoldiers"], i, AppliedUnit["PositionsofSoldiers"][i], Vector2int16.new(worldPos.X, worldPos.Z), Time, AppliedUnit)
					end
				end
			end 
		end 

		AppliedUnit["isAttacking"] = true

		if #setPositions > 0 then 
			local UnitIDBitsToSend = bit32.band(unit, unitID_BITS) + bit32.band(bit32.lshift(enemyUnit, 12), enemyID_BITS)

			initiateCooldown(AppliedUnit)
			FindNearestSoldier:FireAllClients(UnitIDBitsToSend, setPositions, moveBackandForth)
		end
	end
end

local function takeDamage(player, attackingunit, attackingSoldier, unit, targettedSoldier)
	local AppliedUnit = Units:FindUnit(unit)
	local AttackingAppliedUnit = Units:FindUnit(attackingunit)
	local unitType = game.ReplicatedStorage.Units:FindFirstChild(AttackingAppliedUnit["TypeOfUnit"])

	if AppliedUnit and AttackingAppliedUnit then
		if AttackingAppliedUnit["HPofSoldiers"][tonumber(attackingSoldier)] > 0 then
			local attackingSoldier2DPosition = AttackingAppliedUnit["PositionsofSoldiers"][tonumber(attackingSoldier)]
			local defendingSoldier2DPosition = AppliedUnit["PositionsofSoldiers"][tonumber(targettedSoldier)]
			local attackerPosition = Vector3.new(attackingSoldier2DPosition.X, 0, attackingSoldier2DPosition.Y)
			local defenderPosition = Vector3.new(defendingSoldier2DPosition.X, 0, defendingSoldier2DPosition.Y)

			if (attackerPosition - defenderPosition).Magnitude <= 15 then
				Units.HPChanged = true

				AppliedUnit["HP"] -= (unitType.Values.Damage.Value / 8)
				AppliedUnit["Cohesion"] -= 1
				AppliedUnit["HPofSoldiers"][tonumber(targettedSoldier)] -= (unitType.Values.Damage.Value / 8) 

				if AppliedUnit["HPofSoldiers"][tonumber(targettedSoldier)] <= 0 then
					print("=== FIRING ONDEATH ===")
					print("attackingunit being sent:", attackingunit)
					print("attackingSoldier being sent:", attackingSoldier) 
					print("unit (defender) being sent:", unit)
					print("targettedSoldier being sent:", targettedSoldier)

					OnDeath:FireAllClients(attackingunit, attackingSoldier, unit, targettedSoldier)

					local checkIt = coroutine.wrap(function()
						task.wait(unitType.Values.SavedTakedownLength.saved.Value)

						if AppliedUnit["isAttacking"] then
							AppliedUnit["changedTarget"] = true
							AppliedUnit["UpdatePositions"] = true

							if AppliedUnit["AttackPattern"] == "Spear Wall" then
								print("TESTST")
								pointToNearestSoldier(player, attackingunit, {unit}, false, nil)
							else
								findNearestSoldier(player, attackingunit, {unit}, false, nil)
							end
						end
					end)

					checkIt()
				elseif AppliedUnit["HP"] <= 0 then
					for _, soldier in pairs(AppliedUnit["HPofSoldiers"]) do
						soldier = 0
						OnDeath:FireAllClients(attackingunit, attackingSoldier, unit, targettedSoldier)
					end
				end 
			end
		end

		local SendTable = {
			UnitID = AppliedUnit["UnitID"],
			HP = AppliedUnit["HP"],
			Cohesion = AppliedUnit["Cohesion"],
			HPofSoldiers = AppliedUnit["HPofSoldiers"]
		}

		AppliedUnit["UpdatePositions"] = false
		TakeDamage:FireAllClients(SendTable) 
	end
end

local function playerTakeDamage(player, playerUnit, char)
	if game.Players:GetPlayerFromCharacter(char) then
		local AppliedUnit = Units:FindUnit(playerUnit)
		local unitType = game.ReplicatedStorage.Units:FindFirstChild(AppliedUnit["TypeOfUnit"])

		char.Humanoid:TakeDamage(unitType.Values.Damage.Value / 8)
	end
end

local function SendPositions() 
	local PacketToSend = {}
	local UNIT_BITS = 0b1111_1111_1111_1111
	local CHANGED_BITS = 0b1111_1111_1111_1000
	local X_BITS =  0b0000_0000_1111_1111_1111_1111_1111
	local Y_BITS = 0b1111_1111_1111_1111_1111_1111_1111
	local GRID_ID_BITS = 0b1111_1111_1111_1111_0000_0000_0000 

	for _, Unit in pairs(Units.UnitPositions) do
		if Unit.PositionChanged == true and Unit.isAttacking == false then
			local UnitPacketToSend = {
				bitToSend = nil;
				SoldierBitstoSend = {}
			}

			local bitSend = 0
			local convertValue = 1
			bitSend += bit32.band(Unit.UnitID, UNIT_BITS)
			bitSend += bit32.band(bit32.lshift(convertValue, 12), CHANGED_BITS)

			for i, soldierPosition in pairs(Unit.PositionsofSoldiers) do
				local nearestPoint = SwarmModule.findNearestPoint(soldierPosition)
				local Grid_X = math.floor((nearestPoint[1].X - soldierPosition.X) + 0.5)
				local Grid_Y = math.floor((nearestPoint[1].Y - soldierPosition.Y) + 0.5) 
				local bitPosition = SwarmModule.EncodePosition(Vector2int16.new(Grid_X, Grid_Y))
				local SoldierBitSend = 0

				SoldierBitSend += bit32.band(bitPosition.X, X_BITS)
				SoldierBitSend += bit32.band(bit32.lshift(bitPosition.Y, 8), Y_BITS)
				SoldierBitSend += bit32.band(bit32.lshift(nearestPoint[2], 16), GRID_ID_BITS)
				table.insert(UnitPacketToSend.SoldierBitstoSend, SoldierBitSend)
			end

			UnitPacketToSend["bitToSend"] = bitSend
			PacketToSend[#PacketToSend + 1] = UnitPacketToSend
			Unit.PositionChanged = false
		end

		SwarmModule.updateUnitCell(Unit)
		checkInBounds(Unit["UnitID"])
	end

	if #PacketToSend > 0 then
		PositionChanged:FireAllClients(table.pack(PacketToSend))
	end 
end

FindNearestSoldier.OnServerEvent:Connect(function(player, unit, enemyUnits, moveBackandForth, HorizontalUnit, AttackFormation)
	if AttackFormation == "Spear Wall" then
		pointToNearestSoldier(player, unit, enemyUnits, moveBackandForth, HorizontalUnit)
	elseif AttackFormation == "Infantry Charge" then
		findNearestSoldier(player, unit, enemyUnits, moveBackandForth, HorizontalUnit) 
	end
end)

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(char)
		char.Parent = workspace.PlayerCharacters

		for i, v in pairs(char:GetDescendants()) do
			if v:IsA("MeshPart") or v:IsA("Part") then
				v.CollisionGroup = "Players"
			end
		end
	end)
end)

RunService.Heartbeat:Connect(function(dt)
	totalTime += dt

	if totalTime >= 0.1 then
		SendPositions()

		totalTime = 0
	end
end)

OnPlayerTakedown.OnServerEvent:Connect(RecieveBack)
OnPlayerBlock.OnServerEvent:Connect(PlayerBlock)
OnPlayerEquip.OnServerEvent:Connect(PlayerEquip)
OnPlayerAttack.OnServerEvent:Connect(PlayerAttack)
TakeDamage.OnServerEvent:Connect(takeDamage)
PlayerTakeDamage.OnServerEvent:Connect(playerTakeDamage)
OnChangeAttack.OnServerEvent:Connect(UnitChangeAttack)
OnCombine.OnServerEvent:Connect(UnitCombine)
OnFormation.OnServerEvent:Connect(UnitFormation)
OnTurn.OnServerEvent:Connect(UnitTurn)
OnHalt.OnServerEvent:Connect(UnitHalt)
OnMove.OnServerEvent:Connect(UnitMove)
OnSpawn.OnServerEvent:Connect(SpawnUnit)
OnRout.OnServerEvent:Connect(RoutUnit)