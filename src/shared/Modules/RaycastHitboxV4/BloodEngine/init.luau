local BloodEngine = {}
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local overlay = require(game.ReplicatedStorage.Modules.OverlayModule)
local tweenInfo = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
local tweenInfo2 = TweenInfo.new(2.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)

local MAX_PARTICLES = 200
local MAX_SPLATTERS = 150

local particlePool = {}
local splatterPool = {}
local activeParticles = {}
local activeSplatters = {}

local ReplicatedStorage = game.ReplicatedStorage
local TempObjects = ReplicatedStorage.TempObjects
local workspaceTemp = workspace.TempParts
local splatterTemplates = TempObjects.BloodSplatterEffects:GetChildren()

-- Cached
local UP_VECTOR = Vector3.new(0, 1, 0)
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- Max distance blood can spawn from the camera
local MAX_BLOOD_DISTANCE = 50 

-- Helper: check if a position is visible and within range
local function isVisibleAndClose(worldPos)
	if not Camera then return false end
	local screenPos, onScreen = Camera:WorldToViewportPoint(worldPos)
	if not onScreen then
		return false
	end
	local distance = (Camera.CFrame.Position - worldPos).Magnitude
	return distance <= MAX_BLOOD_DISTANCE
end

local function getParticle()
	for i, particle in ipairs(particlePool) do
		if not particle.Parent then
			particle.Parent = workspaceTemp
			return particle
		end
	end
	if #particlePool < MAX_PARTICLES then
		local newParticle = TempObjects.BloodParticle:Clone()
		newParticle.Parent = workspaceTemp
		table.insert(particlePool, newParticle)
		return newParticle
	end
	return nil -- none available
end

local function getSplatter(isCharacter)
	for i, splatter in ipairs(splatterPool) do
		if not splatter.Parent then
			splatter.Parent = workspaceTemp
			return splatter
		end
	end
	if #splatterPool < MAX_SPLATTERS then
		local template = isCharacter and splatterTemplates[math.random(1,#splatterTemplates)] or TempObjects.BloodSplatter
		local newSplatter = template:Clone()
		newSplatter.Parent = workspaceTemp
		table.insert(splatterPool, newSplatter)
		return newSplatter
	end
	return nil -- none available
end

function BloodEngine.NewParticle(CFrameOrigin, originPart)
	if not CFrameOrigin then return end
	if not isVisibleAndClose(CFrameOrigin.Position) then return end

	for i = 1, 4 do
		task.spawn(function()
			local newBloodParticle = getParticle()
			if not newBloodParticle then return end
			newBloodParticle.CFrame = CFrameOrigin
			newBloodParticle.Transparency = 0

			local originPos = CFrameOrigin.Position
			local normalDir = CFrameOrigin.LookVector
			local spread = Vector3.new((math.random() - 0.5) * 2, math.random(), (math.random() - 0.5) * 2).Unit
			local direction = (normalDir + spread).Unit
			local distance = 6

			local rayParams = RaycastParams.new()
			rayParams.FilterType = Enum.RaycastFilterType.Exclude
			rayParams.FilterDescendantsInstances = {workspaceTemp}

			local raycast = workspace:Raycast(originPos, direction * distance, rayParams)
			local targetPos, hitPart

			if raycast then
				targetPos = CFrame.lookAt(raycast.Position, raycast.Position + raycast.Normal) * CFrame.Angles(math.rad(-90), 0, 0)
				targetPos *= CFrame.new(0, 0.05, 0)
				hitPart = raycast.Instance
			else
				local calculatedPos = originPos + direction * distance
				local downwardRay = workspace:Raycast(calculatedPos, Vector3.new(0, -50, 0), rayParams)
				if downwardRay then
					targetPos = CFrame.lookAt(downwardRay.Position, downwardRay.Position + downwardRay.Normal) * CFrame.Angles(math.rad(-90), 0, 0)
					targetPos *= CFrame.new(0, 0.05, 0)
					hitPart = downwardRay.Instance
				else
					targetPos = CFrame.new(originPos + direction * distance)
					hitPart = workspace.Baseplate
				end
			end

			-- Arc animation
			task.spawn(function()
				local lifetime = 0.4
				local steps = 20
				local peakHeight = math.random(1, 1.5)

				for step = 0, steps do
					local t = step / steps
					local arcY = -4 * peakHeight * (t - 0.5)^2 + peakHeight
					local pos = originPos:Lerp(targetPos.Position, t) + Vector3.new(0, arcY, 0)
					newBloodParticle.CFrame = CFrame.new(pos)
					task.wait(lifetime / steps)
				end
				-- instead of destroy, just hide
				newBloodParticle.Parent = nil
			end)

			-- Splatter placement
			local parent = hitPart and hitPart.Parent
			if parent and (parent:FindFirstChild("AnimationController") or parent:FindFirstChild("Humanoid")) then
				
				local splatterDecal = game.ReplicatedStorage.TempObjects.BloodSplatterEffects:GetChildren()[math.random(1,#game.ReplicatedStorage.TempObjects.BloodSplatterEffects:GetChildren())]
				
				local overlay, overlayInstance:BasePart = overlay.new("Low")
				overlayInstance.CFrame = targetPos
				overlayInstance.Anchored = false
				overlayInstance.Size = Vector3.new(splatterDecal.Size.X, 0, splatterDecal.Size.Z) 
				overlayInstance.Transparency = 1
				
				overlayInstance:SetAttribute("Offset", 0.001)
				overlayInstance.Name = "BloodSplatterPart"
				overlayInstance.Parent = workspace.TempParts

				local weld = Instance.new("WeldConstraint")
				weld.Part0 = hitPart
				weld.Part1 = overlayInstance
				weld.Parent = hitPart
				
				overlay:Update()
				
				splatterDecal:FindFirstChildWhichIsA("Decal"):Clone().Parent = overlay.overlay
			else
				local splatter = getSplatter(false)
				if not splatter then return end
				splatter.Anchored = true
				splatter.Size = Vector3.new(0.1, 0.112, 0.1)
				splatter.CFrame = targetPos

				TweenService:Create(splatter, tweenInfo, {Size = Vector3.new(1.913, 0.112, 1.913)}):Play()
				task.delay(20, function()
					if splatter.Parent then
						TweenService:Create(splatter, tweenInfo, {Size = Vector3.new(0.01, 0.112, 0.01)}):Play()
						task.wait(0.5)
						splatter.Parent = nil -- recycle
					end
				end)
			end
		end)
	end
end

function BloodEngine.ManageAnimationBlood(loadedAnimation, soldier, partTarget)
	loadedAnimation:GetMarkerReachedSignal("HeavyBloodSplatterBegin"):Connect(function(location)
		local splitString = string.split(location, ",")
		local CFrameLocation = partTarget.CFrame * CFrame.new(tonumber(splitString[1]), tonumber(splitString[2]), tonumber(splitString[3])) * CFrame.Angles(tonumber(splitString[4]), tonumber(splitString[5]), tonumber(splitString[6]))
		
		local newSplatter = game.ReplicatedStorage.TempObjects.BloodEffects.HeavyBloodSplatter:Clone()
		newSplatter.Parent = soldier.HumanoidRootPart
		newSplatter.CFrame = CFrameLocation
	end)
	
	loadedAnimation:GetMarkerReachedSignal("HeavyBloodSplatterEnd"):Connect(function()
		local splatter = soldier.HumanoidRootPart:FindFirstChild("HeavyBloodSplatter")
		
		if splatter then
			splatter.ParticleEmitter:Clear()
			splatter:Destroy()
		end
	end)
	
	loadedAnimation:GetMarkerReachedSignal("SoldierDeathPool"):Connect(function(location)
		local splatterDecal = game.ReplicatedStorage.TempObjects.BloodEffects.BloodPool:Clone()
		local splitString = string.split(location, ",") 
		local CFrameLocation = partTarget.CFrame * CFrame.new(tonumber(splitString[1]), tonumber(splitString[2]), tonumber(splitString[3])) * CFrame.Angles(tonumber(splitString[4]), tonumber(splitString[5]), tonumber(splitString[6]))
		
		local overlay, overlayInstance:BasePart = overlay.new("Low")
		overlayInstance.CFrame = CFrameLocation
		overlayInstance.Anchored = false
		overlayInstance.Size = Vector3.new(splatterDecal.Size.X, 0, splatterDecal.Size.Z) 
		overlayInstance.Transparency = 1

		overlayInstance:SetAttribute("Offset", 0.001)
		overlayInstance.Name = "BloodSplatterPart"
		overlayInstance.Parent = workspace.TempParts
		
		splatterDecal.Parent = overlayInstance
		TweenService:Create(splatterDecal, tweenInfo2, {Transparency = 0}):Play()
		TweenService:Create(overlayInstance, tweenInfo2, {Size = overlay.Size * 2}):Play()
	end)
	
	loadedAnimation:Play()
end

return BloodEngine
