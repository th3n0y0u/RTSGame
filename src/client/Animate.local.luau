local RunService = game:GetService("RunService")

-- Track which characters have already been processed
local processedCharacters = {}

function setUpAnims(PlayerChar)
	local isRunning = false
	-- Prevent duplicate setup
	if processedCharacters[PlayerChar] then
		return
	end
	
	processedCharacters[PlayerChar] = true

	-- Clean up tracking when character is removed
	PlayerChar.AncestryChanged:Connect(function()
		if not PlayerChar.Parent then
			processedCharacters[PlayerChar] = nil
		end
	end)

	local AnimsFolder = PlayerChar:WaitForChild("PlayerAnimations")
	local Animations = { 
		PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.NormalAnimations.PlayerWalkRight);
		PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.NormalAnimations.PlayerWalkLeft);
		PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.NormalAnimations.PlayerWalkForward);
		PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.NormalAnimations.PlayerWalkBackward);
		PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.NormalAnimations.PlayerIdle)
	}

	--anim:GetMarkerReachedSignal("FootStep"):Connect(function()
	--game.ReplicatedStorage.Sounds.FootStep:Play()
	--end)
	
	Animations[5]:GetMarkerReachedSignal("Blink"):Connect(function(id)
		PlayerChar.Head.Eyes.Texture = id
	end)

	Animations[5]:GetMarkerReachedSignal("MouthChange"):Connect(function(id)
		PlayerChar.Head.Mouth.Texture = id
	end)

	local function changeAnims()
		-- Stop all currently playing animations
		for _, anim in ipairs(Animations) do
			anim:Stop(0.2) -- Fade out over 0.2 seconds
		end

		if PlayerChar.isEquipped.Value == true then
			Animations = { 
				PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.SwordAnimations.PlayerWalkSwordRight),
				PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.SwordAnimations.PlayerWalkSwordLeft),
				PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.SwordAnimations.PlayerWalkSwordForward),
				PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.SwordAnimations.PlayerWalkSwordBackward),
				PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.SwordAnimations.PlayerSwordIdle)
			}
		else
			Animations = { 
				PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.NormalAnimations.PlayerWalkRight),
				PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.NormalAnimations.PlayerWalkLeft),
				PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.NormalAnimations.PlayerWalkForward),
				PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.NormalAnimations.PlayerWalkBackward),
				PlayerChar.Humanoid.Animator:LoadAnimation(AnimsFolder.NormalAnimations.PlayerIdle)
			}
		end

		-- Play new animations
		for _, v in pairs(Animations) do
			v:Play(0, 0.01, 0)
		end
	end

	PlayerChar.isEquipped:GetPropertyChangedSignal("Value"):Connect(changeAnims)

	-- Now play the initial animations
	for _, v in pairs(Animations) do
		v:Play(0, 0.01, 0)
	end

	local function movementFunc()
		local Direction = PlayerChar.HumanoidRootPart.CFrame:VectorToObjectSpace(PlayerChar.Humanoid.MoveDirection)
		local Forward = math.abs(math.clamp(Direction.Z, -1, 0))
		local Backward = math.abs(math.clamp(Direction.Z, 0, 1))
		local Right = math.abs(math.clamp(Direction.X, 0, 1))
		local Left = math.abs(math.clamp(Direction.X, -1, 0))

		for _, v in pairs(Animations) do
			if v.isPlaying == false then
				v:Play(0, 0.01, 0)
			end
		end

		if Direction.Z / 16 < 0.1 then
			Animations[1]:AdjustWeight(Right)
			Animations[2]:AdjustWeight(Left)
			Animations[3]:AdjustWeight(Forward)
			Animations[4]:AdjustWeight(Backward)
			Animations[1]:AdjustSpeed(Direction.Magnitude)
			Animations[2]:AdjustSpeed(Direction.Magnitude)
			Animations[3]:AdjustSpeed(Direction.Magnitude)
			Animations[4]:AdjustSpeed(Direction.Magnitude)
			Animations[5]:AdjustSpeed(0.001)
			Animations[5]:AdjustWeight(0.001)
		else
			Animations[1]:AdjustWeight(Right)
			Animations[2]:AdjustWeight(Left)
			Animations[3]:AdjustWeight(Forward)
			Animations[4]:AdjustWeight(Backward)
			Animations[1]:AdjustSpeed((Direction.Magnitude) * -1)
			Animations[2]:AdjustSpeed((Direction.Magnitude) * -1)
			Animations[3]:AdjustSpeed((Direction.Magnitude) * -1)
			Animations[4]:AdjustSpeed((Direction.Magnitude) * -1)
			Animations[5]:AdjustSpeed(0.001)
			Animations[5]:AdjustWeight(0.001)
		end

		if Direction.Magnitude < 0.1 then
			Animations[5]:AdjustSpeed(1)
			Animations[5]:AdjustWeight(1)
		end
	end

	RunService.RenderStepped:Connect(function()
		task.defer(movementFunc)
	end)
end

local function setupPlayerAnims(player)
	-- Connect to future character spawns
	player.CharacterAdded:Connect(setUpAnims)

	-- Handle current character if it exists
	if player.Character then
		setUpAnims(player.Character)
	end
end

for _, player in pairs(game.Players:GetPlayers()) do
	if not processedCharacters[player.Character] then
		setupPlayerAnims(player)
	end
end

game.Players.PlayerAdded:Connect(setupPlayerAnims)