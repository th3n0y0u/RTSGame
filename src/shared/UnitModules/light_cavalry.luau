local UnitFunctions = {}
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Events = game.ReplicatedStorage:WaitForChild("Events")
local OnAttack = Events:WaitForChild("OnAttack")
local OnRout = Events:WaitForChild("OnRout")
local OnReform = Events:WaitForChild("OnReform")

function UnitFunctions.Idle(player, PlayerUnit, idleAnimType, isIndivdualSoldier, target)
	local function soldierAnim(object)
		local playAnim = coroutine.wrap(function()
			for i, v in pairs(object.Humanoid:GetPlayingAnimationTracks()) do
				if string.find(v.Name, "IdleAnim") or string.find(v.Name, "ChargeAnim") then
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
	local closeToTarget = false
	
	while task.wait() do
		if PlayerUnit.isDead.Value == false then
			if player and PlayerUnit then
				if PlayerUnit.Values.Owner.Value == player then
					for i, Unit in pairs(workspace.Units:GetChildren()) do
						if Unit.isDead.Value == false then
							if Unit.Values.Owner.Value ~= player then
								if Target and Target.isDead.Value == false then
									if (PlayerUnit.Highlight.Position - Target.Highlight.Position).Magnitude > PlayerUnit.Values.ChargeRange.Value then
										Target = nil
									elseif (PlayerUnit.Highlight.Position - Unit.Highlight.Position).Magnitude < (PlayerUnit.Highlight.Position - Target.Highlight.Position).Magnitude then
										Target = Unit
									end
								else
									if Unit.isDead.Value == false then
										if (PlayerUnit.Highlight.Position - Unit.Highlight.Position).Magnitude <= PlayerUnit.Values.ChargeRange.Value then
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
				PlayerUnit.isSelectable.Value = true
				
				local totalDamage = 0
				local dragHighlight = coroutine.wrap(function()
					repeat wait(.1)
						local HumanoidRootPart = PlayerUnit.Values.CenterMass.Value.HumanoidRootPart
						PlayerUnit.Highlight.CFrame = CFrame.new(HumanoidRootPart.RootAttachment.WorldCFrame.Position) * CFrame.Angles(math.rad(HumanoidRootPart.Orientation.X), math.rad(HumanoidRootPart.Orientation.Y), math.rad(HumanoidRootPart.Orientation.Z)) 
						PlayerUnit.MovePart.Attachment.Orientation = Vector3.new(0, 0, 90)
						PlayerUnit.Highlight.Attachment.Orientation = Vector3.new(0, -180, 90)
					until PlayerUnit.isCharging.Value == false 
				end)
				
				if PlayerUnit.isDead.Value == false then
					if (PlayerUnit.Highlight.Position - Target.Highlight.Position).Magnitude < PlayerUnit.Values.ChargeRange.Value and (PlayerUnit.Highlight.Position - Target.Highlight.Position).Magnitude > PlayerUnit.Values.Range.Value then
						if PlayerUnit.isCharging.Value == false and FiredEvent == false and PlayerUnit.onCooldown.Value == false then
							PlayerUnit.isCharging.Value = true
							PlayerUnit.isSelectable.Value = true
							
							dragHighlight()
							
							for i, soldier in pairs(PlayerUnit:GetChildren()) do
								if soldier:IsA("Model") and soldier.isDead.Value == false then
									local moveToPoint = coroutine.wrap(function()
										local Enemy = nil
										
										if Target then
											local raycastParams = RaycastParams.new()
											local blacklistedParts = {}
											raycastParams.FilterType = Enum.RaycastFilterType.Exclude
											raycastParams.FilterDescendantsInstances = {PlayerUnit}
											
											for i, unit in pairs(workspace.Units:GetChildren()) do
												if unit.Values.Owner.Value == PlayerUnit.Values.Owner.Value then
													table.insert(blacklistedParts, unit)
												else
													table.insert(blacklistedParts, unit.Highlight)
													table.insert(blacklistedParts, unit.MovePart)
												end
												
												raycastParams.FilterDescendantsInstances = {PlayerUnit, blacklistedParts}
											end

											local result = workspace:Raycast(soldier.Horse.HorseBody.CFrame.Position, soldier.Horse.HorseBody.CFrame.LookVector * PlayerUnit.Values.ChargeRange.Value, raycastParams)
											local newRay = Ray.new(soldier.Horse.HorseBody.CFrame.Position, soldier.Horse.HorseBody.CFrame.LookVector * PlayerUnit.Values.ChargeRange.Value)
											
											if result and result.Instance then
												if result.Instance.Parent:FindFirstChild("Humanoid") then
													Enemy = result.Instance.Parent
												elseif result.Instance.Parent.Parent:FindFirstChild("Humanoid") then
													Enemy = result.Instance.Parent.Parent
												end
											else
												local EndPoint = newRay.Origin + newRay.Direction.magnitude * newRay.Direction.Unit
												
												for i, enemySoldier in pairs(Target:GetChildren()) do
													if enemySoldier:IsA("Model") then
														if Enemy then
															if (EndPoint - enemySoldier.HumanoidRootPart.Position).Magnitude < (EndPoint - Enemy.HumanoidRootPart.Position).Magnitude then
																Enemy = enemySoldier
															end
														else
															Enemy = enemySoldier
														end
													end
												end
											end
											
											if Enemy then
												local setNumber = math.random(-2, 2)
												
												repeat task.wait(.1)
													soldier.Humanoid:MoveTo(Vector3.new(Enemy.HumanoidRootPart.Position.X, soldier.HumanoidRootPart.Position.Y, Enemy.HumanoidRootPart.Position.Z + setNumber))
												until (soldier.HumanoidRootPart.Position - Enemy.HumanoidRootPart.Position).Magnitude < 12 or Target == nil or PlayerUnit.isSelectable.Value == false or soldier.isDead.Value == false 
											end
											
											local partsinBox = workspace:GetPartBoundsInBox(CFrame.new(soldier.Pila.Blade.Position), Vector3.new(20, 20, 20))
											local hitEnemies = {}
											local trueHit = false
											
											for i, part in pairs(partsinBox) do
												if part:IsDescendantOf(Target) then
													trueHit = true
													
													if part.Parent:FindFirstChild("Humanoid") then
														if table.find(hitEnemies, part.Parent) == nil then
															table.insert(hitEnemies, part.Parent)
														end
													elseif part.Parent.Parent:FindFirstChild("Humanoid") then
														if table.find(hitEnemies, part.Parent.Parent) == nil then
															table.insert(hitEnemies, part.Parent.Parent)
														end
													end
												end
											end

											if trueHit == true then
												PlayerUnit.Values.Cohesion.Value -= 20

												for i, hitEnemy in pairs(hitEnemies) do
													if hitEnemy.isDead.Value == false then
														hitEnemy.HP -= PlayerUnit.Values.ChargeDamage.Value
														totalDamage += PlayerUnit.Values.ChargeDamage.Value
													end
												end
											end
										end
									end)
									
									local playAnim = coroutine.wrap(function()
										UnitFunctions.Idle(player, PlayerUnit, PlayerUnit.Animations.ChargeAnim, false, nil)
									end)
									
									repeat task.wait() until soldier:FindFirstChild("HumanoidRootPart")
									
									Target.Values.HP.Value -= totalDamage
									playAnim()
									moveToPoint()
								end
							end
							
							repeat task.wait() until (PlayerUnit.Highlight.Position - Target.Highlight.Position).Magnitude < 12
							
							PlayerUnit.isCharging.Value = false
							PlayerUnit.onCooldown.Value = true
							
							UnitFunctions.Idle(player, PlayerUnit, PlayerUnit.Animations.IdleAnim2, false, nil)
							
							local onCoolDown = coroutine.wrap(function()
								task.wait(15)
								PlayerUnit.onCooldown.Value = false
							end)
							
							onCoolDown()
						end
					elseif (PlayerUnit.Highlight.Position - Target.Highlight.Position).Magnitude < PlayerUnit.Values.Range.Value then
						FiredEvent = true
						closeToTarget = true
						PlayerUnit.isSelectable.Value = true

						if PlayerUnit.isCharging.Value == false then
							for i, soldier in pairs(PlayerUnit:GetChildren()) do
								if soldier:IsA("Model") and soldier.isDead.Value == false then
									local moveToPoint = coroutine.wrap(function()
										local Enemy = soldier.Target
										task.wait(math.random(1, 25) / 10)

										if Target then
											local findTarget = coroutine.wrap(function()
												if Target:FindFirstChild(soldier.Name) then
													Enemy.Value = Target:FindFirstChild(soldier.Name)
												end
												
												while task.wait() do
													pcall(function()
														for i, enemySoldier in pairs(Target:GetChildren()) do
															if enemySoldier:IsA("Model") then
																if Enemy.Value then
																	if Enemy.Value.isDead.Value == true then
																		print(soldier)
																		Enemy.Value = nil
																	end
																end
																
																if enemySoldier.isDead.Value == false then
																	if Enemy.Value then
																		if (soldier.HumanoidRootPart.Position - enemySoldier.HumanoidRootPart.Position).Magnitude > PlayerUnit.Values.Range.Value * 4 then
																			Enemy.Value = nil
																		elseif (soldier.HumanoidRootPart.Position - enemySoldier.HumanoidRootPart.Position).Magnitude < (soldier.HumanoidRootPart.Position - Enemy.Value.HumanoidRootPart.Position).Magnitude then
																			Enemy.Value = enemySoldier
																		end
																	else
																		if (soldier.HumanoidRootPart.Position - enemySoldier.HumanoidRootPart.Position).Magnitude <= PlayerUnit.Values.Range.Value * 4 then 
																			Enemy.Value = enemySoldier
																		end
																	end
																end
															end
														end
													end)
												end
											end)
											
											findTarget()
											
											if Enemy.Value then
												local tweenInfo = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, 0, false, 0)

												soldier.HumanoidRootPart.AlignOrientation.Attachment0 = soldier.HumanoidRootPart.RootAttachment
												soldier.HumanoidRootPart.AlignOrientation.Attachment1 = Enemy.Value.HumanoidRootPart.RootAttachment

												repeat task.wait()
													if Enemy.Value and soldier.isDead.Value == false then
														soldier.Humanoid:MoveTo(Vector3.new(Enemy.Value.HumanoidRootPart.Position.X + math.random(-5, 5), Enemy.Value.HumanoidRootPart.Position.Y, Enemy.Value.HumanoidRootPart.Position.Z + math.random(-5, 5)))
														soldier.Humanoid.MoveToFinished:Wait()
													else
														break
													end	
												until (soldier.HumanoidRootPart.Position - Enemy.Value.HumanoidRootPart.Position).Magnitude < 7.5 or Enemy.Value == nil or PlayerUnit.isSelectable.Value == false
											else
												soldier.HumanoidRootPart.AlignOrientation.Attachment0 = nil
												soldier.HumanoidRootPart.AlignOrientation.Attachment1 = nil 
											end
										end
									end)

									local playAnim = coroutine.wrap(function()
										local canPlay = true
										
										for i, v in pairs(soldier.Humanoid:GetPlayingAnimationTracks()) do
											if v.Name == "IdleAnim" then
												canPlay = false
											end
										end
										
										if canPlay == true then
											local loadAnim = soldier.Humanoid.Animator:LoadAnimation(PlayerUnit.Animations.EquipSword)
											repeat task.wait() until loadAnim.Length > 0
											local length = loadAnim.Length
											loadAnim:Play()
											task.wait(length)
											UnitFunctions.Idle(player, PlayerUnit, PlayerUnit.Animations.IdleAnim, false, nil)
										end
									end)

									repeat task.wait() until soldier:FindFirstChild("HumanoidRootPart")

									playAnim()
									moveToPoint()
								end
							end
						end
					end
				end
				
				if (PlayerUnit.isMoving.Value == true) then
					FiredEvent = false
				end
				
				if onCooldown == false then
					onCooldown = true
					
					if FiredEvent == true then
						for i, soldier in pairs(PlayerUnit:GetChildren()) do
							if soldier:FindFirstChild("Humanoid") and soldier.isDead.Value == false then
								local playAnim = coroutine.wrap(function()
									local Enemy = soldier.Target
									task.wait(math.random(1, 25) / 10) 
									
									if soldier.isDead.Value == false and Enemy.Value then
										local attackAnimNum = math.random(1, 2)
										local loadAnim = nil
										
										if attackAnimNum == 1 then
											loadAnim = soldier.Humanoid.Animator:LoadAnimation(PlayerUnit.Animations.AttackAnim1)
										elseif attackAnimNum == 2 then
											loadAnim = soldier.Humanoid.Animator:LoadAnimation(PlayerUnit.Animations.AttackAnim2)
										end
										
										loadAnim:Play()

										if Enemy.Value then
											if Enemy.Value.isDead.Value == false then
												Enemy.Value.HP.Value -= (PlayerUnit.Values.Damage.Value + (PlayerUnit.Values.Cohesion.Value / 15)) / 8
												Target.Values.HP.Value -= (PlayerUnit.Values.Damage.Value + (PlayerUnit.Values.Cohesion.Value / 15)) / 8
												totalDamage += (PlayerUnit.Values.Damage.Value + (PlayerUnit.Values.Cohesion.Value / 15)) / 8
												PlayerUnit.Values.Cohesion.Value -= 1
											end
										end
									end
								end)
								
								playAnim()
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
				PlayerUnit.Values.Cohesion.Value += 2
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
						local idleAnim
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

						for index, joint in pairs(soldier:GetDescendants()) do
							if joint:IsA("BasePart") then
								joint.CollisionGroup = "Ragdolls"
							end
						end
						
						pcall(function()
							soldier.HumanoidRootPart.AlignOrientation:Destroy()
						end)

						local playAnim = coroutine.wrap(function()
							for i, v in pairs(soldier.Humanoid:GetPlayingAnimationTracks()) do
								if string.find(v.Name, "IdleAnim") then
									idleAnim = v.Name
								end
							end

							if idleAnim == "IdleAnim2" then
								local deathAnim = soldier.Humanoid.Animator:LoadAnimation(PlayerUnit.Animations.HorseDeath2)
								local idleDeathAnim = soldier.Humanoid.Animator:LoadAnimation(PlayerUnit.Animations.HorseDeathIdle2)
								repeat wait() until deathAnim.Length > 0
								deathAnim:Play()
								task.wait(deathAnim.Length)
								idleDeathAnim:Play()
								deathAnim:Stop()
							elseif idleAnim == "IdleAnim" then
								local deathAnim = soldier.Humanoid.Animator:LoadAnimation(PlayerUnit.Animations.HorseDeath1)
								local idleDeathAnim = soldier.Humanoid.Animator:LoadAnimation(PlayerUnit.Animations.HorseDeathIdle1)
								repeat wait() until deathAnim.Length > 0
								deathAnim:Play()
								task.wait(deathAnim.Length)
								idleDeathAnim:Play()
								deathAnim:Stop()
							end
						end)

						playAnim()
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