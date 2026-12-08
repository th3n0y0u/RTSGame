local UnitFunctions = {}
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Events = game.ReplicatedStorage:WaitForChild("Events")
local OnAttack = Events:WaitForChild("OnAttack")
local OnRout = Events:WaitForChild("OnRout")
local OnReform = Events:WaitForChild("OnReform")
local SupportedUnits = {}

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
	local closeToTarget = false
	
	while task.wait() do
		if PlayerUnit.isDead.Value == false then
			if player and PlayerUnit then
				if PlayerUnit.Values.Owner.Value == player then
					for i, Unit in pairs(workspace.Units:GetChildren()) do
						if Unit.isDead.Value == false then
							if Unit.Values.Owner.Value == player then
								if Unit ~= PlayerUnit then
									if (PlayerUnit.Highlight.Position - Unit.Highlight.Position).Magnitude <= PlayerUnit.Values.Range.Value then
										if Unit.isFlagBoosted.Value == false and table.find(SupportedUnits, Unit) == nil then
											Unit.isFlagBoosted.Value = true
											
											Unit.Values.MaxHP.Value += 25
											Unit.Values.MaxCohesion.Value *= 2
										end
									end
								end
							end
						end
					end
					
					for i, Unit in pairs(SupportedUnits) do
						if (PlayerUnit.Highlight.Position - Unit.Highlight.Position).Magnitude > PlayerUnit.Values.Range.Value then
							Unit.isFlagBoosted.Value = false

							Unit.Values.MaxHP.Value -= 25
							Unit.Values.MaxCohesion.Value /= 2 
						end
					end
				end
			end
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