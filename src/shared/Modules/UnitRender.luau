local Render = {}
local AnimationsStored = {}
local CharacterParts = {"Torso", "Right Leg", "Right Arm", "Left Leg", "Left Arm", "Head"}
local ContentProvider = game:GetService("ContentProvider")
local player = game.Players.LocalPlayer
local Camera = workspace.CurrentCamera
-- Services
local ContentProvider = game:GetService("ContentProvider")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Variables
local Camera = workspace.CurrentCamera
local pooledUnits = {}
local MAX_RENDER_DISTANCE = 256
local RENDER_DISTANCE_SQUARED = MAX_RENDER_DISTANCE * MAX_RENDER_DISTANCE

Render.OwnerUnits = {}
Render.pooledSoldiers = Render.pooledSoldiers or {}

local function findUnit(id)
	for i, unit in pairs(workspace.Units:GetChildren()) do
		if unit:GetAttribute("unitid") == id then
			return unit
		end
	end
end

local function preLoadDrawAssets()
	for _, v in pairs(game.ReplicatedStorage.DrawSoldiers:GetChildren()) do
		for _, type in pairs(v:GetChildren()) do
			local drawTable = {}
			
			for _, part in pairs(type:GetChildren()) do
				if part:IsA("BasePart") then
					table.insert(drawTable, part)
				end
			end
			
			ContentProvider:PreloadAsync(drawTable)
		end
	end
end

local function preLoadUnitAnimations(unit)
	local animTable = {}
	
	for _, animation in pairs(unit.Animations:GetChildren()) do
		table.insert(animTable, animation)
	end
	
	ContentProvider:PreloadAsync(animTable)
end

local function findSoldier(object)
	local Target = nil
	
	if object then
		for _, Table in pairs(AnimationsStored) do
			if Table["SoldierID"] == object:GetAttribute("SoldierID") then
				Target = Table
			end
		end
	end
	
	return Target
end

local function findWeld(referenceSoldier, referencePart)
	for _, v in pairs(CharacterParts) do
		for _, weld in pairs(referenceSoldier[v]:GetChildren()) do
			if weld:IsA("Weld") or weld:IsA("Motor6D") then
				if weld.Name == referencePart.Name then
					return weld
				end
			end
		end
	end
end

function Render.findAniminTable(object, anim)
	local findTable = findSoldier(object)
	local Target = nil
	
	if findTable then
		for i, v in pairs(findTable.AnimsStored) do
			if v.Animation.Name == anim then
				Target = i
			end
		end
	end

	return Target
end

function Render.GetAnimationLength(anim, object)
	local findTable = findSoldier(object)
	local Target = nil
	
	if findTable then
		local findAnim = findTable.AnimsStored[Render.findAniminTable(object, anim)]

		if findAnim then
			Target = findAnim.Length
		end
	end
	
	return Target
end

local function poolUnit(unit)
	pooledUnits[unit] = true
end

-- Reconstructs and returns a unit
local function reconstructUnit(unitName, position, unitID)
	local unitTemplate = ReplicatedStorage.Units:FindFirstChild(unitName)
	local soldierTemplate = ReplicatedStorage.DrawSoldiers:FindFirstChild(unitName)
	if not unitTemplate or not soldierTemplate then return nil end

	local newUnit = unitTemplate:Clone()
	newUnit:SetPrimaryPartCFrame(CFrame.new(position))
	newUnit.Parent = workspace.Units

	for i = 1, newUnit.Values.MaxSoldiers.Value, 1 do
		local newSoldier = game.ReplicatedStorage.DrawSoldiers:FindFirstChild(newUnit.Name):FindFirstChild(newUnit.Name.."_FAR2"):Clone()
		local findAttachment = newUnit.MovePart:FindFirstChild(i)
		newSoldier.HumanoidRootPart.Position = Vector3.new(findAttachment.WorldCFrame.Position.X, findAttachment.WorldCFrame.Position.Y + (newSoldier.HumanoidRootPart.Size.Y) + (newSoldier["Right Leg"].Size.Y / 2), findAttachment.WorldCFrame.Position.Z)
		newSoldier.Parent = newUnit
		newSoldier.Name = i 
	end
	
	if findUnit(unitID) then
		local destroyUnit = findUnit(unitID)
		destroyUnit:Destroy()
	end
	
	newUnit.Values.Owner.Value = player
	newUnit.Values.CenterMass.Value = newUnit["5"]
	newUnit:SetAttribute("unitid", unitID) 
	
	return newUnit
end

function Render.checkInBoundsofPlayer()
	-- Throttle Variables
	local lastUpdate = Render._lastUpdate or 0
	local updateInterval = 0.2 -- Update every 0.2 seconds (5x per second)

	if tick() - lastUpdate < updateInterval then return end
	Render._lastUpdate = tick()

	local cameraPos = Camera.CFrame.Position
	local units = workspace.Units:GetChildren()

	
	for _, unit in pairs(units) do
		local isNearOwnerUnit = false
		if not unit:IsA("Model") or not unit.PrimaryPart then continue end
		
		if unit.Values.Owner.Value == player then
			table.insert(Render.OwnerUnits, unit)
		end
		
		local distSq = (cameraPos - unit.PrimaryPart.Position).Magnitude ^ 2
		if distSq > RENDER_DISTANCE_SQUARED then
			
			for _, ownerUnit in pairs(Render.OwnerUnits) do
				isNearOwnerUnit = (ownerUnit.Highlight.Position - unit.Highlight.Position).Magnitude > 16
			end
			
			if isNearOwnerUnit then continue end
			
			if table.find(Render.OwnerUnits, unit) then continue end 
			
			-- === Fade out and then pool ===
			task.defer(function()
				local TweenService = game:GetService("TweenService")
				local fadeTweenInfo = TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				local tweens = {}

				for _, part in pairs(unit:GetDescendants()) do
					if part:IsA("MeshPart") or part:IsA("Decal") then
						local goal = {Transparency = 1}
						local tween = TweenService:Create(part, fadeTweenInfo, goal)
						tween:Play()
						table.insert(tweens, tween)
					end
				end

				-- Wait for fade-out to finish before pooling
				task.wait(1)
				poolUnit(unit)
				
				for i, soldier in pairs(unit) do
					local newHumanoidReplacement = game.ReplicatedStorage.DrawSoldiers.HumanoidRootPart:Clone()
					
					newHumanoidReplacement.Parent = soldier
					newHumanoidReplacement.Position = soldier.HumanoidRootPart
					newHumanoidReplacement.SoldierUI.ImageLabel.Image = game.ReplicatedStorage.DrawSoldiers:FindFirstChild(unit.Name).FARIMAGES.SoldierImage.Value
					
					for i, part in pairs(soldier:GetChildren()) do
						if part:IsA("MeshPart") or part:IsA("Part") then
							part:Destroy()
						end
					end
				end
			end)
			
			continue
		end
		
		local _, isVisible = Camera:WorldToScreenPoint(unit.PrimaryPart.Position)
		local drawTable = ReplicatedStorage.DrawSoldiers:FindFirstChild(unit.Name)
		local hasVisibleSoldier = false
		if drawTable then
			for _, soldier in pairs(unit:GetChildren()) do
				if not soldier:IsA("Model") or not soldier.PrimaryPart then continue end

				local _, isSoldierVisible = Camera:WorldToScreenPoint(soldier.PrimaryPart.Position)

				-- Additional check: verify soldier parts are actually visible
				if isSoldierVisible then
					for _, v in pairs(soldier:GetDescendants()) do
						if v:IsA("Part") or v:IsA("MeshPart") then
							local partVisible = Camera:WorldToScreenPoint(v.Position)
							if not partVisible then
								isSoldierVisible = false
								break
							end
						end
					end
				end

				-- If any soldier is visible, the unit should keep animations running
				if isSoldierVisible then
					hasVisibleSoldier = true
					break -- No need to check other soldiers once we find one visible
				end
			end
		end

		if hasVisibleSoldier and drawTable then
			-- Cache LOD references
			local lodModels = {
				CLOSE = drawTable:FindFirstChild(unit.Name.."_CLOSE"),
				FAR1  = drawTable:FindFirstChild(unit.Name.."_FAR1"),
				FAR2  = drawTable:FindFirstChild(unit.Name.."_FAR2")
			}

			for _, soldier in pairs(unit:GetChildren()) do
				if not soldier:IsA("Model") or not soldier.PrimaryPart then continue end

				-- Distance-based LOD
				local dist = (cameraPos - soldier.PrimaryPart.Position).Magnitude
				local newLOD

				if dist < 8 then
					newLOD = "CLOSE"
				elseif dist < 24 then
					newLOD = "FAR1"
				else
					newLOD = "FAR2"
				end

				local lastLOD = soldier:GetAttribute("CurrentLOD")

				-- Update only if LOD has changed
				if newLOD ~= lastLOD then
					soldier:SetAttribute("CurrentLOD", newLOD)
					local referenceSoldier = lodModels[newLOD]

					if referenceSoldier then
						local assetsToPreload = {}

						for _, part in pairs(soldier:GetChildren()) do
							if part:IsA("MeshPart") then
								local referencePart = referenceSoldier:FindFirstChild(part.Name)

								if referencePart then
									if part.MeshId ~= referencePart.MeshId then
										table.insert(assetsToPreload, referencePart)
										local refSA = referencePart:FindFirstChildOfClass("SurfaceAppearance")
										if refSA then
											table.insert(assetsToPreload, refSA)
										end
									end
								else
									part:Destroy()
								end
							end
						end

						if #assetsToPreload > 0 then
							ContentProvider:PreloadAsync(assetsToPreload, function()
								for _, referencePart in pairs(referenceSoldier:GetChildren()) do
									if not referencePart:IsA("MeshPart") then continue end
									local part = soldier:FindFirstChild(referencePart.Name)
									if part then
										part:ApplyMesh(referencePart)
										part.TextureID = referencePart.TextureID
										part.Size = referencePart.Size

										local existingSA = part:FindFirstChildOfClass("SurfaceAppearance")
										if existingSA then
											existingSA:Destroy()
										end

										local refSA = referencePart:FindFirstChildOfClass("SurfaceAppearance")
										if refSA then
											refSA:Clone().Parent = part
										end
									end
								end
							end)
						end
					end
				end

				-- Play animations for all soldiers in the unit (since at least one soldier is visible)
				local findTable = findSoldier(soldier)
				if findTable then
					for _, animName in pairs(findTable.AnimstoPlay) do
						local anim = findTable.AnimsStored[Render.findAniminTable(soldier, animName)]
						if anim and not anim.IsPlaying then
							anim:Play()
						end
					end
				end
			end
		else
			-- No soldiers visible: Stop animations for the entire unit
			for _, soldier in pairs(unit:GetChildren()) do
				if not soldier:IsA("Model") then continue end
				local findTable = findSoldier(soldier)

				if findTable then
					for _, animName in pairs(findTable.AnimstoPlay) do
						local anim = findTable.AnimsStored[Render.findAniminTable(soldier, animName)]
						if anim and anim.IsPlaying then
							anim:Stop()
						end
					end
				end
			end
		end
	end

	for unit, _ in pairs(pooledUnits) do
		if unit and unit.PrimaryPart then
			local distSq = (cameraPos - unit.PrimaryPart.Position).Magnitude^2
			if distSq <= RENDER_DISTANCE_SQUARED then
				pooledUnits[unit] = nil
				reconstructUnit(unit.Name, unit.PrimaryPart.Position, unit:GetAttribute("unitid"))

				-- === Fade in ===
				task.defer(function()
					local reconstructed = workspace.Units:FindFirstChild(unit.Name)
					
					if reconstructed then
						local TweenService = game:GetService("TweenService")
						local fadeTweenInfo = TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

						for _, part in pairs(reconstructed:GetDescendants()) do
							if part:IsA("MeshPart") then
								part.Transparency = 1
								local goal = {Transparency = 0}
								TweenService:Create(part, fadeTweenInfo, goal):Play()
							elseif part:IsA("Decal") then
								part.Transparency = 1
								local goal = {Transparency = 0}
								TweenService:Create(part, fadeTweenInfo, goal):Play()
							end
						end
					end
				end)
				-- === End Fade in ===
			end
		end
	end
end

function Render.AddSoldier(object) 
	local newTable = {
		SoldierID = object:GetAttribute("SoldierID");
		AnimsStored = {};
		AnimstoPlay = {}
	}
	
	for _, anim in pairs(object.Parent.Animations:GetDescendants()) do
		if anim:IsA("Animation") then
			local loadAnim = object.AnimationController:LoadAnimation(anim)
			table.insert(newTable.AnimsStored, loadAnim)
		end
	end
	
	table.insert(AnimationsStored, newTable)
end

function Render.PlayAnim(anim, object) 
	local soldierTable = findSoldier(object)
		
	if soldierTable then
		local findAnim = soldierTable.AnimsStored[Render.findAniminTable(object, anim)]
		
		if findAnim then
			local isHighestPriority = true
			
			for _, anim in pairs(object.AnimationController:GetPlayingAnimationTracks()) do
				if object.isTakedown.Value == true then
					isHighestPriority = false
				end
			end
			
			findAnim:GetMarkerReachedSignal("Blink"):Connect(function(id)
				if isHighestPriority == true then
					object.Head.Eyes.Texture = id
				end
			end)
			
			findAnim:GetMarkerReachedSignal("MouthChange"):Connect(function(id)
				if isHighestPriority == true then
					object.Head.Mouth.Texture = id
				end
			end)
			
			findAnim:Play()
			
			table.insert(soldierTable.AnimstoPlay, anim)
		end
	end
end

function Render.StopAnim(anim, object)
	local soldierTable = findSoldier(object)

	if soldierTable then
		local findAnim = soldierTable.AnimsStored[Render.findAniminTable(object, anim)]
		
		if findAnim then
			findAnim:Stop() 
			
			table.remove(soldierTable.AnimstoPlay, table.find(soldierTable.AnimstoPlay, anim))
		end
	end
end

preLoadDrawAssets()
workspace.Units.ChildAdded:Connect(preLoadUnitAnimations)
return Render
