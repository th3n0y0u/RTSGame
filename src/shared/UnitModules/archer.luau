local UnitFunctions = {}
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Events = game.ReplicatedStorage:WaitForChild("Events")
local BezierRaycast = require(game.ReplicatedStorage.Modules.BezierCurveRaycast)
local OnAttack = Events:WaitForChild("OnAttack")
local OnRout = Events:WaitForChild("OnRout")
local OnReform = Events:WaitForChild("OnReform")

function UnitFunctions.Idle(player, PlayerUnit, idleAnimType, isIndivdualSoldier, target)
	local function soldierAnim(object)
		local playAnim = coroutine.wrap(function()
			for i, v in pairs(object.Humanoid:GetPlayingAnimationTracks()) do
				if string.find(v.Name, "IdleAnim") then
					v:Stop()
				end
			end

			local loadAnim = object.Humanoid.Animator:LoadAnimation(idleAnimType)

			loadAnim:Play()
		end)

		playAnim()
	end

	if isIndivdualSoldier == false then
		for i, soldier in pairs(PlayerUnit:GetChildren()) do
			if soldier:FindFirstChild("Humanoid") then	
				soldierAnim(soldier)
			end
		end
	else
		if target then
			soldierAnim(target)
		end
	end
end

function UnitFunctions.Attack(player, PlayerUnit)
	local Target = nil
	local onCooldown = false
	local FiredEvent = false
	
	while task.wait() do
		if PlayerUnit.isDead.Value == false then
			if player and PlayerUnit then
				if PlayerUnit.Values.Owner.Value == player then
					for i, Unit in pairs(workspace.Units:GetChildren()) do
						if Unit.isDead.Value == false then
							if Unit.Values.Owner.Value ~= player then
								if Target and Target.isDead.Value == false then
									if (PlayerUnit.Highlight.Position - Target.Highlight.Position).Magnitude > PlayerUnit.Values.Range.Value then
										Target = nil
									elseif (PlayerUnit.Highlight.Position - Unit.Highlight.Position).Magnitude < (PlayerUnit.Highlight.Position - Target.Highlight.Position).Magnitude then
										Target = Unit
									end
								else
									if Unit.isDead.Value == false then
										if (PlayerUnit.Highlight.Position - Unit.Highlight.Position).Magnitude <= PlayerUnit.Values.Range.Value then
											Target = Unit
										end
									else
										Target = nil
									end
								end
							end
						end
					end
				end
			end
			
			if Target then
				if (PlayerUnit.Highlight.Position - Target.Highlight.Position).Magnitude < PlayerUnit.Values.Range.Value then
					FiredEvent = true
				end
				
				if (PlayerUnit.isMoving.Value == true) then
					FiredEvent = false
				end
				
				if onCooldown == false then
					onCooldown = true
					
					if FiredEvent == true then
						for i, soldier in pairs(PlayerUnit:GetChildren()) do
							if soldier:FindFirstChild("Humanoid") then
								local Enemy = nil
								
								if Target:FindFirstChild(soldier.Name) then
									Enemy = Target:FindFirstChild(soldier.Name)
								else
									for i, enemySoldier in pairs(Target:GetChildren()) do
										if enemySoldier:IsA("Model") then
											if Enemy then
												if (soldier.HumanoidRootPart.Position - enemySoldier.HumanoidRootPart.Position).Magnitude > PlayerUnit.Values.Range.Value * 4 then
													Enemy = nil
												elseif (soldier.HumanoidRootPart.Position - enemySoldier.HumanoidRootPart.Position).Magnitude < (soldier.HumanoidRootPart.Position - Enemy.HumanoidRootPart.Position).Magnitude then
													Enemy = enemySoldier
												end
											else
												if (soldier.HumanoidRootPart.Position - enemySoldier.HumanoidRootPart.Position).Magnitude <= PlayerUnit.Values.Range.Value * 4  then
													Enemy = enemySoldier
												end
											end
										end
									end
								end
								
								local playAnim = coroutine.wrap(function()
									task.wait(math.random(1, 25) / 10) 
									local loadAnim = soldier.Humanoid.Animator:LoadAnimation(PlayerUnit.Animations.AttackAnim1)
									local loadAnim2 = soldier.Humanoid.Animator:LoadAnimation(PlayerUnit.Animations.ReloadAnim)
									
									local origin = soldier["Recurve Bow"].Arrow.Body.Position
									local endPosition = Enemy.HumanoidRootPart.Position + Vector3.new(math.random(-5, 5), -3, math.random(-5, 5))
									local topPosition = (origin + endPosition) / 2 + Vector3.new(0, (.5 * (origin - endPosition).Magnitude), 0)
									
									loadAnim:Play()
									wait(loadAnim.Length)
									soldier["Recurve Bow"].Arrow.Body.Transparency = 1
									soldier["Recurve Bow"].Arrow.Head.Transparency = 1
									local rayCast = coroutine.wrap(function()
										PlayerUnit.Values.Cohesion.Value -= .50
										BezierRaycast.cast(origin, endPosition, topPosition, PlayerUnit)
									end)
									
									rayCast()
									
									wait(.92)
									soldier["Recurve Bow"].Arrow.Body.Transparency = 0
									soldier["Recurve Bow"].Arrow.Head.Transparency = 0
									loadAnim2:Play()
								end)
								
								if Enemy then
									playAnim()
									local tweenInfo = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, 0, false, 0)
									TweenService:Create(soldier.HumanoidRootPart, tweenInfo, {CFrame = CFrame.lookAt(soldier.HumanoidRootPart.Position, Vector3.new(Target:FindFirstChild(soldier.Name).HumanoidRootPart.Position.X, soldier.HumanoidRootPart.Position.Y, Target:FindFirstChild(soldier.Name).HumanoidRootPart.Position.Z))}):Play()
								end	
							end
						end
					end
					
					if Target.isRouted == true then
						Target.Values.HP.Value -= PlayerUnit.Values.Damage.Value
					end
					
					if Target.isDead == true then
						Target = nil
					end
					
					wait(PlayerUnit.Values.Cooldown.Value)
					onCooldown = false
				end
			else
				if FiredEvent == true and PlayerUnit.isSelectable.Value == false then
					if Target == nil and PlayerUnit.isSelectable.Value == true then
						OnReform:Fire(player, PlayerUnit, PlayerUnit.Highlight.Position)
					end
				end
				
				FiredEvent = false
			end
		else 
			break
		end
	end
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
							repeat wait(.1)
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
						
						local Position = Vector3.new(PlayerUnit.MovePart.Position.X + math.random(-25, 25), PlayerUnit.MovePart.Position.Y, PlayerUnit.MovePart.Position.Z - math.abs(PlayerUnit.Values.Cohesion.Value - PlayerUnit.Values.MaxCohesion.Value))
						OnRout:Fire(player, PlayerUnit, Position)
					end
				end
			end
		end
	end)
end

function UnitFunctions.RegenCohesion(player, PlayerUnit)
	while task.wait(5) do
		if PlayerUnit.isDead.Value == false then
			if PlayerUnit.Values.Cohesion.Value < PlayerUnit.Values.MaxCohesion.Value then
				PlayerUnit.Values.Cohesion.Value += 1
			end
		else
			break
		end
	end
end

function UnitFunctions.RegenHealth(player, PlayerUnit)
	while task.wait(5) do
		if PlayerUnit.isDead.Value == false then
			local totalSoldiers = 0

			for i, soldier in pairs(PlayerUnit:GetChildren()) do
				if soldier:IsA("Model") then
					if soldier.isDead.Value == false then
						totalSoldiers += 1
					end
				end
			end

			if PlayerUnit.Values.HP.Value < (PlayerUnit.Values.MaxHP.Value / 8) * totalSoldiers then
				if PlayerUnit.Values.HP.Value < PlayerUnit.Values.MaxHP.Value then
					PlayerUnit.Values.HP.Value += 1

					for i, soldier in pairs(PlayerUnit:GetChildren()) do
						if soldier:IsA("Model") then
							if soldier.isDead.Value == false then
								if soldier.HP.Value < soldier.MaxHP.Value then
									soldier.HP.Value += .125
								end
							end
						end
					end
				end
			end
		else
			break
		end
	end 
end

function UnitFunctions.UnitDied(player, PlayerUnit)
	for i, soldier in pairs(PlayerUnit:GetChildren()) do
		if soldier:IsA("Model") then
			soldier.HP:GetPropertyChangedSignal("Value"):Connect(function()
				if soldier.HP.Value <= 0 then
					if soldier.isDead.Value == false then
						soldier.isDead.Value = true

						if PlayerUnit.Values.CenterMass.Value == soldier then
							local newCenterMass = nil

							for i, soldier2 in pairs(PlayerUnit:GetChildren()) do
								if soldier2:IsA("Model") and soldier2:FindFirstChild("isDead").Value == false then
									if newCenterMass then
										if (soldier.HumanoidRootPart.Position - soldier2.HumanoidRootPart.Position).Magnitude < (soldier.HumanoidRootPart.Position - newCenterMass.HumanoidRootPart.Position).Magnitude then
											newCenterMass = soldier2
										end
									else
										newCenterMass = soldier2
									end
								end
							end

							PlayerUnit.Values.CenterMass.Value = newCenterMass
						end

						for i, weapon in pairs(string.split(PlayerUnit.Values.Weapons.Value, ",")) do
							if soldier:FindFirstChild(weapon) then
								for i, part in pairs(soldier:FindFirstChild(weapon):GetDescendants()) do
									if part:IsA("BasePart") and part.Name ~= "Skirt" and part.Name ~= "BottomShield" then
										part.CanCollide = true
									end
								end
							end
						end

						task.wait()

						for i, v in pairs(soldier.Humanoid:GetPlayingAnimationTracks()) do
							v:Stop()
						end

						soldier.Animate.Enabled = false
						soldier.Humanoid.Health = 0

						pcall(function()
							soldier.HumanoidRootPart.CanCollide = true
							soldier.Torso.ShieldJoint:Destroy()
							soldier.Torso.WeaponJoint:Destroy()
							soldier.Torso.Weapon2Joint:Destroy()
						end)

						for index, joint in pairs(soldier:GetDescendants()) do
							if joint:IsA("BasePart") and joint.Name ~= "HumanoidRootPart" then
								joint.CollisionGroup = "Ragdolls"
							end

							if joint:IsA("Motor6D") and string.find(joint.Name, "Fake") == nil then
								local socket = Instance.new("BallSocketConstraint")
								local a1 = Instance.new("Attachment")
								local a2 = Instance.new("Attachment")
								a1.Parent = joint.Part0
								a2.Parent = joint.Part1
								socket.Parent = joint.Parent
								socket.Attachment0 = a1
								socket.Attachment1 = a2
								a1.CFrame = joint.C0
								a2.CFrame = joint.C1
								socket.LimitsEnabled = true
								socket.TwistLimitsEnabled = true
								joint:Destroy()
							end
						end 

						task.wait(30)
						soldier:Destroy() 
					end
				end
			end)
		end
	end


	PlayerUnit.Values.HP:GetPropertyChangedSignal("Value"):Connect(function()
		if PlayerUnit.Values.HP.Value <= 0 and PlayerUnit.isDead.Value == false then
			PlayerUnit.Values.HP.Value = 0
			PlayerUnit.isDead.Value = true

			for i, soldier in pairs(PlayerUnit:GetChildren()) do
				if soldier:IsA("Model") then
					soldier.HP.Value = 0
				end
			end
			task.wait(25)
			PlayerUnit:Destroy()
		end
	end)
end

return UnitFunctions 