local UnitFunctions = {}
local HitBoxes = {}
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Events = game.ReplicatedStorage:WaitForChild("Events")
local OnRout = Events:WaitForChild("OnRout")
local OnReform = Events:WaitForChild("OnReform")
local OnAttackChange = Events:WaitForChild("OnChangeAttack")
local TakeDamage = Events:WaitForChild("TakeDamage")
local rayCast = require(game.ReplicatedStorage.Modules.RaycastHitboxV4)
local BezierRaycast = require(game.ReplicatedStorage.Modules.BezierCurveRaycast)
local Movement = require(game.ReplicatedStorage.Modules.Movement)
local UnitRender = require(game.ReplicatedStorage.Modules.UnitRender)
local BloodEngine = require(game.ReplicatedStorage.Modules.RaycastHitboxV4.BloodEngine)
local UpdateFrequency = 10
local UpdateTime = 0
local totalTime = os.clock()

local function findUnit(id)
	for i, unit in pairs(workspace.Units:GetChildren()) do
		if unit:GetAttribute("unitid") == id then
			return unit
		end
	end
end

local function resetRotation(PlayerUnit, Target)
	if Target then
		for i, soldier in pairs(PlayerUnit:GetChildren()) do
			if soldier:IsA("Model") and soldier.isDead.Value == false then
				local lookatPos = CFrame.lookAt(soldier.HumanoidRootPart.Position, Vector3.new(Target.Highlight.Position.X, soldier.HumanoidRootPart.Position.Y, Target.Highlight.Position.Z))
				local sx, sy, sz, m00, m01, m02, m10, m11, m12, m20, m21, m22 = lookatPos:GetComponents()
				local X = math.atan2(-m12, m22)
				local Y = math.asin(m02)
				local Z = math.atan2(-m01, m00)
				
				local tweenInfo = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, 0, false, 0)
				TweenService:Create(soldier.HumanoidRootPart, tweenInfo, {Orientation = Vector3.new(math.deg(X), math.deg(Y), 0)}):Play()
			end
		end
	end
end

function UnitFunctions.Idle(player, PlayerUnit, idleAnimType, isSoldier, target)
	local function soldierAnim(object)
		if object.isTakedown.Value == false then
			for i, v in pairs(object.AnimationController:GetPlayingAnimationTracks()) do
				if string.find(v.Name, "Idle") then
					UnitRender.StopAnim(v.Name, object)
				end
			end
			
			UnitRender.PlayAnim(idleAnimType, object)
		end
	end 
	
	if isSoldier == false then
		for i, soldier in pairs(PlayerUnit:GetChildren()) do
			if soldier:FindFirstChild("AnimationController") and soldier.isTakedown.Value == false then
				local weapons = string.split(PlayerUnit.Values.Weapons.Value, ",")
				
				for i, weapon in pairs(weapons) do
					local soldierWeapon = soldier:FindFirstChild(weapon)
					
					if soldierWeapon then
						local newHitBox = rayCast.new(soldierWeapon)		
						local newTable = {soldier, newHitBox}
						
						table.insert(HitBoxes, newTable)
					end
				end
				
				soldierAnim(soldier)
			end
		end
	else
		if target then
			if target.isTakedown.Value == false then
				soldierAnim(target)
			end
		end
	end
end

function UnitFunctions.Attack(PlayerUnit)
	local AppliedUnit = findUnit(PlayerUnit)

	for _, soldier in pairs(AppliedUnit:GetChildren()) do
		if soldier:IsA("Model") then
			if soldier.isTakedown.Value == false and soldier.HP.Value > 0 then
				local newRaycastParams = RaycastParams.new()
				newRaycastParams.CollisionGroup = "Raycasts"

				local newRaycast = rayCast.new(soldier.Pila, newRaycastParams)
				newRaycast.DetectionMode = rayCast.DetectionMode.PartMode
				newRaycast.Visualizer = true

				newRaycast.OnHit:Connect(function(raycastResult)
					if raycastResult then
						if raycastResult.Name == "Hitbox" then
							local splitString = string.split(raycastResult:FindFirstChild("Value").Value, ",")

							if splitString[1] then
								local hitUnit = splitString[1]
								local hitClientUnit = findUnit(tonumber(splitString[1]))
								local hitSoldier = hitClientUnit:FindFirstChild(tonumber(splitString[2]))

								if hitClientUnit.Values.Owner.Value ~= AppliedUnit.Values.Owner.Value then
									-- Check if hit soldier is in takedown state - if so, end function immediately
									if hitSoldier.isTakedown.Value == true then
										return -- Exit immediately, don't play hit animation
									end

									local tableToHit = hitSoldier:GetDescendants()

									for i, v in pairs(tableToHit) do
										if v:IsA("MeshPart") or v:IsA("Part") then
											if v.Name == "BloodSpeck" or v.Transparency == 1 then
												print("TEST")
												table.remove(tableToHit, table.find(tableToHit, v))
											end
										end
									end

									local attackerHRP = soldier.HumanoidRootPart
									local targetHRP = hitSoldier.HumanoidRootPart

									local origin = soldier.Pila.Position
									local direction = (targetHRP.Position - origin).Unit * 20 

									local rayParams = RaycastParams.new()
									rayParams.FilterDescendantsInstances = {tableToHit}
									rayParams.FilterType = Enum.RaycastFilterType.Include

									local result = workspace:Raycast(origin, direction, rayParams)

									print(result) 
									if result and result.Instance then
										if result.Position and result.Instance.Name ~= "Scutum" then
											local pos = result.Position
											local normal = result.Normal

											-- Orient so Y+ points along the surface normal
											local surfaceCFrame = CFrame.lookAt(pos, pos + normal) * CFrame.Angles(math.rad(-90), 0, 0)

											-- Push it slightly out so it's on top, not inside
											local thickness = 0.1 -- match your splatter's depth
											surfaceCFrame = surfaceCFrame * CFrame.new(0, thickness/2, 0)

											BloodEngine.NewParticle(surfaceCFrame, result.Instance)
										end
									end

									-- STEP 1: Get the attacker's look angle (Yaw)
									local _, attackerYaw, _ = attackerHRP.CFrame:ToEulerAnglesYXZ()
									print(">>> Attacker Yaw (deg):", math.deg(attackerYaw))

									-- STEP 2: Find the direction attacker is from the target's perspective
									local relative = targetHRP.CFrame:ToObjectSpace(attackerHRP.CFrame)
									local dirX, dirZ = relative.X, relative.Z
									print(string.format(">>> Relative Pos to Target - X: %.2f, Z: %.2f", dirX, dirZ))

									-- STEP 3: Detect direction (FORWARD and BACKWARD flipped)
									local directionStr
									if math.abs(dirX) > math.abs(dirZ) then
										if dirX > 0 then
											directionStr = "Right"
										else
											directionStr = "Left"
										end
									else
										if dirZ > 0 then
											directionStr = "Backward"  -- <-- flipped label
										else
											directionStr = "Forward"  -- <-- flipped label
										end
									end

									-- Store original speeds and set to 0 (exclude takedown animations)
									local stoppedAnimations = {}

									for _, animTrack in pairs(hitSoldier.AnimationController:GetPlayingAnimationTracks()) do
										-- Skip takedown animations to prevent interference
										if not animTrack.Animation.Name:find("Takedown") then
											-- Immediately cancel walk animations if isAttacking is true
											if hitSoldier.Parent.isAttacking and hitSoldier.Parent.isAttacking.Value == true and  string.find(animTrack.animation.Name, "Walk") then
												UnitRender.StopAnim(animTrack.Name, hitSoldier)
											else
												-- Store the animation info for restarting later (non-walk animations)
												table.insert(stoppedAnimations, {
													animation = animTrack.Animation,
													speed = animTrack.Speed,
													priority = animTrack.Priority,
													isLooped = animTrack.Looped  -- FIXED: Added isLooped property
												})
												UnitRender.StopAnim(animTrack.Name, hitSoldier)
											end
										end
									end

									UnitRender.PlayAnim("PilaHit"..directionStr, hitSoldier)

									TakeDamage:FireServer(PlayerUnit, soldier.Name, tonumber(splitString[1]), tonumber(splitString[2]))

									-- Add this debug right before the FireServer call:
									print("=== ATTACK FUNCTION DEBUG (CLIENT) ===")
									print("PlayerUnit (attacking unit):", PlayerUnit)
									print("soldier.Name (attacking soldier):", soldier.Name)
									print("splitString[1] (defending unit):", tonumber(splitString[1]))
									print("splitString[2] (defending soldier):", tonumber(splitString[2]))
									print("Attacking unit HP:", findUnit(PlayerUnit).Values.HP.Value)
									print("Defending unit HP:", findUnit(tonumber(splitString[1])).Values.HP.Value)
									-- Run the takedown check loop during the animation length
									local startTime = tick()
									local animationLength = UnitRender.GetAnimationLength("PilaHit"..directionStr, hitSoldier)

									local function restartAnimations()
										UnitRender.StopAnim("PilaHitLeft", hitSoldier)  -- FIXED: Changed from soldier to hitSoldier
										UnitRender.StopAnim("PilaHitRight", hitSoldier)
										UnitRender.StopAnim("PilaHitBackward", hitSoldier)
										UnitRender.StopAnim("PilaHitForward", hitSoldier)
										
										-- Restart all the animations that were stopped (excluding walk animations if isAttacking is true)
										for _, animInfo in pairs(stoppedAnimations) do
											-- Don't restart walk animations if isAttacking is true
											if not (hitSoldier.Parent.isAttacking and hitSoldier.Parent.isAttacking.Value == true and  string.find(animInfo.animation.Name, "Walk")) then
												if not string.find(animInfo.animation.Name, "Hit") then
													local newTrack = hitSoldier.AnimationController:LoadAnimation(animInfo.animation)
													newTrack.Looped = animInfo.isLooped
													newTrack.Priority = animInfo.priority 
													UnitRender.PlayAnim(newTrack.Name, hitSoldier)  -- FIXED: Changed from soldier to hitSoldier
													newTrack:AdjustSpeed(animInfo.speed)
												end
											end
										end
									end

									while tick() - startTime < animationLength do
										if hitSoldier.isTakedown.Value == true then
											-- Stop hit animation and restart other animations
											restartAnimations()
											return -- Exit early, don't proceed with normal cleanup
										end
										task.wait(0.1) -- Check every 0.1 seconds
									end

									-- Only proceed with normal cleanup if we reached here (no takedown occurred)
									restartAnimations()
								end
							end
						end
					end
				end)
				
				local function playAttack()
					print(soldier)
					task.wait(math.random(1, 10) / 15)

					local playAnim = nil
					if soldier.isTakedown.Value == false then
						if AppliedUnit.Values.AttackPattern.Value == "Spear Wall" then
							playAnim = "PilaAttack"
						else
							local allAttacks = {}
							for _, v in pairs(AppliedUnit.Animations.GladiusAnimations:GetChildren()) do
								if string.find(v.Name, "GladiusAttack") then
									if not string.find(v.Name, "Upper") then
										table.insert(allAttacks, v)
									end
								end
							end
							playAnim = allAttacks[math.random(1, #allAttacks)].Name
						end

						local soldierTarget = soldier.Target.Value
						if soldierTarget and soldierTarget:FindFirstChild("HumanoidRootPart") then
							local lookAtPos = CFrame.lookAt(
								soldier.HumanoidRootPart.Position, 
								Vector3.new(soldierTarget.HumanoidRootPart.Position.X, soldier.HumanoidRootPart.Position.Y, soldierTarget.HumanoidRootPart.Position.Z)
							)
							TweenService:Create(soldier.HumanoidRootPart, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, 0, false, 0), {CFrame = lookAtPos}):Play()
						end

						UnitRender.PlayAnim(playAnim, soldier)
						newRaycast:HitStart()

						-- Optimized waiting logic with hit animation pause
						local remainingTime = UnitRender.GetAnimationLength(playAnim, soldier)
						local animController = soldier.AnimationController
						local lastCheck = tick()

						while remainingTime > 0 do
							local currentTime = tick()
							local deltaTime = currentTime - lastCheck

							-- Check for hit animations using cached reference
							local hitAnimPlaying = false
							local playingTracks = animController:GetPlayingAnimationTracks()
							for i = 1, #playingTracks do
								if string.find(playingTracks[i].Animation.Name, "PilaHit", 1, true) then
									hitAnimPlaying = true
									break
								end
							end

							-- Only subtract time if no hit animation is playing
							if not hitAnimPlaying then
								remainingTime = remainingTime - deltaTime
							end

							lastCheck = currentTime
							task.wait(0.05)
						end

						newRaycast:HitStop()
						UnitRender.StopAnim(playAnim, soldier)
					end
				end

				-- Check and execute attack
				if soldier.Target.Value then
					local target = soldier.Target.Value
					if target:FindFirstChild("HumanoidRootPart") then
						local distance = (soldier.HumanoidRootPart.Position - target.HumanoidRootPart.Position).Magnitude
						print(distance)
						if distance <= 35 then
							task.spawn(playAttack) -- Use task.spawn instead of coroutine.wrap
						end
					end
				end
			end
		end
	end
end

function UnitFunctions.SpearThrow(PlayerUnit, TargetUnit)
	local AppliedUnit = findUnit(PlayerUnit)
	local TargettedUnit = findUnit(TargetUnit)
	AppliedUnit.Values.AttackPattern.Value = "Infantry Charge"

	-- Collect all valid enemy soldiers
	local availableTargets = {}
	for _, t in ipairs(TargettedUnit:GetChildren()) do
		if t:IsA("Model") then
			table.insert(availableTargets, t)
		end
	end

	-- Collect all valid soldiers from AppliedUnit
	local soldiers = {}
	for _, soldier in ipairs(AppliedUnit:GetChildren()) do
		if soldier:IsA("Model") then
			table.insert(soldiers, soldier)
		end
	end

	-- Now iterate through soldiers with proper indexing
	for soldierIndex, soldier in ipairs(soldiers) do
		-- Use soldierIndex instead of i for proper target distribution
		local targetIndex = ((soldierIndex - 1) % #availableTargets) + 1
		local Target = availableTargets[targetIndex]

		local runAttack = coroutine.wrap(function()
			local playAnim = "PilaThrow"
			local animationLength = UnitRender.GetAnimationLength(playAnim, soldier) 
			local TargetPosition = Target.HumanoidRootPart.Position
			repeat task.wait() until playAnim.Length > 0
			
			UnitRender.PlayAnim(playAnim, soldier)  
			local getAnimation = soldier.AnimationController:GetPlayingAnimationTracks()[playAnim]
			getAnimation:GetMarkerReachedSignal("ReachedThrow"):Connect(function()
				soldier.Pila.Transparency = 1
				BezierRaycast.cast(
					soldier.Pila.Position,
					TargetPosition,
					(soldier.Pila.Position + TargetPosition) / 2,
					AppliedUnit,
					soldier.Pila.Name
				)
			end) 
			
			task.wait(animationLength)
		end)

		local lookAtPos = CFrame.lookAt(
			soldier.HumanoidRootPart.Position, 
			Vector3.new(
				Target.HumanoidRootPart.Position.X, 
				soldier.HumanoidRootPart.Position.Y, 
				Target.HumanoidRootPart.Position.Z
			)
		)
		TweenService:Create(
			soldier.HumanoidRootPart, 
			TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, 0, false, 0), 
			{CFrame = lookAtPos}
		):Play()
		runAttack()
	end 

	OnAttackChange:FireServer({PlayerUnit}, "Infantry Charge")
	UnitFunctions.Idle(game.Players.LocalPlayer, AppliedUnit, "GladiusIdle", false, nil)
end

function UnitFunctions.Rout(player, PlayerUnit)
	PlayerUnit.Values.Cohesion:GetPropertyChangedSignal("Value"):Connect(function()
		if PlayerUnit and player then
			if PlayerUnit.Values.Owner.Value == player then
				if PlayerUnit.isRouted.Value == false then
					if PlayerUnit.Values.Cohesion.Value <= 0 then
						PlayerUnit.isRouted.Value = true

						local routFlag = coroutine.wrap(function()
							PlayerUnit.Highlight.RoutGui.Enabled = true
							repeat task.wait(0.1)
								for i = 0, 1, 0.1 do
									PlayerUnit.Highlight.RoutGui.Frame.Flag.ImageTransparency = i
									wait(0.05)
								end
								wait(0.05)
								for i = 1, 0, -0.1 do
									PlayerUnit.Highlight.RoutGui.Frame.Flag.ImageTransparency = i
									wait(0.05)
								end
							until PlayerUnit.isRouted.Value == false
							
							PlayerUnit.Highlight.RoutGui.Enabled = false
						end)
						
						routFlag()
						
						UnitFunctions.Idle(player, PlayerUnit, PlayerUnit.Animations.RunAnim, false, nil)
						local Position = Vector3.new(PlayerUnit.MovePart.Position.X + math.random(-25, 25), PlayerUnit.MovePart.Position.Y, PlayerUnit.MovePart.Position.Z - math.abs(PlayerUnit.Values.Cohesion.Value - PlayerUnit.Values.MaxCohesion.Value))
						OnRout:Fire(player, PlayerUnit, Position)
					end
				end
			end
		end
	end)
end

return UnitFunctions 