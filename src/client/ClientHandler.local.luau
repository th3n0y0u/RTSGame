local player = game.Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local Mouse = player:GetMouse()
local Camera = workspace.CurrentCamera
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Events = game.ReplicatedStorage:WaitForChild("Events")
local SmartBone = require(game.ReplicatedStorage.Modules.SmartBone)
local UnitRender = require(game.ReplicatedStorage.Modules.UnitRender)
local UnitFunctions = game.ReplicatedStorage:WaitForChild("UnitModules")
local OnMove = Events:WaitForChild("OnMove")
local OnHalt = Events:WaitForChild("OnHalt")
local OnTurn = Events:WaitForChild("OnTurn")
local OnFormation = Events:WaitForChild("OnFormation")
local OnChangeAttack = Events:WaitForChild("OnChangeAttack")
local OnCombine = Events:WaitForChild("OnCombine")
local OnBloodFire = Events:WaitForChild("OnBloodFire")
local OnSpawn = Events:WaitForChild("OnSpawn")
local OnPlayerAttack = Events:WaitForChild("OnPlayerAttack")
local OnPlayerBlock = Events:WaitForChild("OnPlayerBlock")
local OnPlayerEquip = Events:WaitForChild("OnPlayerEquip")
local OnPlayerTakedown = Events:WaitForChild("OnPlayerTakedown")
local MainUI = player.PlayerGui:WaitForChild("MainUI")
local TakedownUI = player.PlayerGui:WaitForChild("TakedownUI")
--local BloodEngine = require(game.ReplicatedStorage.Modules.RaycastHitboxHandler.BloodEngine)
local X, Y, Z = Camera.CFrame:ToOrientation()

local FormationBooleans = {
	isMove = false;
	isHalt = false;
	isTurn = false;
	isFormation = false;
	isCombine = false;
	isKeepFormation = false
}

local menuOpened = false
local weaponsOpened = false
local Equipped = false
local FormationSet = nil
local AttackSet = nil
local SelectedUnits = {}
local SlotsConnections = {}

local totalTime = os.clock()
local lowEnd = 0
local highEnd = 7
local hoveredCard = nil
local currentlyHoveredSlot = nil
local debounce = false
local debounce2 = false
local cardDebounce = false

local deadZone = 20
local scrollCooldown = 0.25
local cardSpacing = 0.05
local cardCenterX = 0.366
local cardCenterY = 0.196

local lastHoveredIndex = nil
local lastScrollTime = 0
local cardDebounce = false
local mouseOverUI = false

local highEnd = 7 -- Adjust accordingly
local selectedCards = {} -- table to hold permanently selected cards

character.Archivable = true

local function roundToTenth(num)
	return math.floor(num * 10 + 0.5) / 10
end

local function Cinematic(Folder)
	local CurrentCameraCFrame = workspace.CurrentCamera.CFrame
	local FrameTime = 0
	local Connection

	player.Character.Humanoid.AutoRotate = false
	Camera.CameraType = Enum.CameraType.Scriptable


	Connection = RunService.RenderStepped:Connect(function(DT)
		FrameTime += (DT * 60) 
		-- This will convert the seconds passed (DT) to the frame of the camera we need.
		-- Then it adds it to the total amount of time passed since the animation started

		local NeededFrame = Folder.Frames:FindFirstChild(tonumber(math.ceil(FrameTime)))

		if NeededFrame then
			Camera.CFrame = player.Character.HumanoidRootPart.CFrame * NeededFrame.Value 
		else
			Connection:Disconnect()
			TweenService:Create(Camera, TweenInfo.new(.5, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, 0), {CFrame  = CurrentCameraCFrame}):Play()
			player.Character.Humanoid.AutoRotate = true
			Camera.CameraType = Enum.CameraType.Custom 
		end
	end)
end

local function radiateCircle(object)
	local newFrame = Instance.new("Frame", MainUI.WeaponsFrame)
	local newUICorner = Instance.new("UICorner", newFrame)
	newFrame.Size = UDim2.new(object.Size.X.Scale, 0, object.Size.Y.Scale, 0)
	newFrame.Position = UDim2.new(object.Position.X.Scale, 0, object.Position.Y.Scale, 0)
	newFrame.BackgroundTransparency = 0.5
	newFrame.BackgroundColor3 = Color3.new(109, 109, 109)
	newFrame.ZIndex = 0
	newUICorner.CornerRadius = UDim.new(0, 64)
	newFrame:TweenSizeAndPosition(UDim2.new(object.Size.X.Scale + 0.178, 0, object.Size.Y.Scale + 0.07, 0), UDim2.new(object.Position.X.Scale - 0.1, 0, object.Position.Y.Scale - 0.034, 0), Enum.EasingDirection.InOut, Enum.EasingStyle.Quad, 0.5)
	TweenService:Create(newFrame, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, 0, false, 0), {Transparency = 1}):Play()
	task.wait(0.5)
	newFrame:Destroy()
end

function resizeCustomLoadingBar(sizeRatio, clipping, top)
	clipping:TweenSize(UDim2.new(sizeRatio, clipping.Size.X.Offset, clipping.Size.Y.Scale, clipping.Size.Y.Offset), Enum.EasingDirection.InOut, Enum.EasingStyle.Quad, 0.5, false, nil)
	top:TweenSize(UDim2.new((sizeRatio > 0 and 1 / sizeRatio) or 0, top.Size.X.Offset, top.Size.Y.Scale, top.Size.Y.Offset), Enum.EasingDirection.InOut, Enum.EasingStyle.Quad, 0.5, false, nil)
end

local activeTweens = {}

local function resizeYCustomLoadingBar(sizeRatio, clipping, top)
	sizeRatio = math.clamp(sizeRatio, 0.001, 1)

	-- cancel old tweens
	if activeTweens[clipping] then activeTweens[clipping]:Cancel() end
	if activeTweens[top] then activeTweens[top]:Cancel() end

	local tweenTime = 0.5
	local easingStyle = Enum.EasingStyle.Quad
	local easingDirection = Enum.EasingDirection.InOut

	-- current size ratio (extract from UI object’s current size)
	local currentRatio = clipping.Size.Y.Scale
	local tween = TweenService:Create(
		-- dummy NumberValue used just to tween ratio smoothly
		Instance.new("NumberValue"),
		TweenInfo.new(tweenTime, easingStyle, easingDirection),
		{ Value = sizeRatio }
	)

	local valueObj = tween.Instance
	valueObj.Value = currentRatio

	tween.Completed:Connect(function()
		valueObj:Destroy()
		activeTweens[clipping] = nil
		activeTweens[top] = nil
	end)

	-- step updates both UI objects smoothly
	valueObj.Changed:Connect(function(val)
		local newRatio = math.clamp(val, 0.001, 1)

		clipping.Size = UDim2.new(clipping.Size.X.Scale, clipping.Size.X.Offset, newRatio, clipping.Size.Y.Offset)
		clipping.Position = UDim2.new(0, 0, 1 - newRatio, 0)

		local inv = (newRatio > 0 and 1 / newRatio) or 0
		top.Size = UDim2.new(top.Size.X.Scale, top.Size.X.Offset, inv, top.Size.Y.Offset)
		top.Position = UDim2.new(0, 0, -inv + 1, 0)
	end)

	activeTweens[clipping] = tween
	activeTweens[top] = tween

	tween:Play()
end

local function selectUnit(Unit)
	local slotCard = MainUI.Slots:FindFirstChild(Unit:GetAttribute("unitid"))
	
	if Unit:FindFirstChild("Outline") == nil then
		local newHighlight = Instance.new("Highlight", Unit)
		newHighlight.Name = "Outline"
		newHighlight.OutlineColor = Color3.new(1, 1, 1)
		newHighlight.FillColor = Color3.new(0.333333, 1, 0)
		newHighlight.Adornee = Unit
		
		if FormationBooleans["isCombine"] == true and #SelectedUnits > 0 then
			OnCombine:FireServer(Unit, SelectedUnits[#SelectedUnits])
			local tableNumber = table.find(SelectedUnits, SelectedUnits[#SelectedUnits]) 
			table.remove(SelectedUnits, tableNumber) 
		end
		
		table.insert(SelectedUnits, (Unit:GetAttribute("unitid")))
	else
		local tableNumber = table.find(SelectedUnits, Unit:GetAttribute("unitid"))
		table.remove(SelectedUnits, tableNumber)
		Unit:FindFirstChild("Outline"):Destroy()
	end
end

local function findUnit(id)
	for i, unit in pairs(workspace.Units:GetChildren()) do
		if unit:GetAttribute("unitid") == id then
			return unit
		end
	end
end

local function findSlot(player, id)
	for i, slot in pairs(player.Slots:GetChildren()) do
		if slot.Value == id then
			return slot
		end
	end
end

local function grabPosition(angle)
	local x = math.cos(angle) * 1
	local y =  math.sin(angle) * 1

	if x < .1 and x > -.1 then
		x = 0
	end

	if y < .1 and y > -.1 then
		y = 0
	end

	return x, y
end

local function setUpRadialButtons(path, type)
	local Table = {}
	-- Removed old fullCircle variable here

	MainUI.SelectionButtons:ClearAllChildren()

	for i, Unit in pairs(SelectedUnits) do
		local ClientUnit = findUnit(Unit)

		for i, formation in pairs(path:FindFirstChild(ClientUnit.Name):GetChildren()) do
			if not table.find(Table, formation.Name) then
				local formationImage = game.ReplicatedStorage.UIInfo:FindFirstChild(type):FindFirstChild(formation.Name)
				table.insert(Table, formation.Name..","..formationImage.Value)
			end
		end
	end

	for i, formation in pairs(Table) do
		local connectInfo = nil
		local newButton = Instance.new("ImageButton")
		newButton.Size = UDim2.new(0.06, 0, 0.106, 0)
		newButton.Name = string.split(formation, ",")[1]
		newButton.Image = string.split(formation, ",")[2]
		newButton.Position = UDim2.new(0.13, 0, 0.75, 0)
		newButton.BackgroundTransparency = 1
		newButton.Parent = MainUI.SelectionButtons

		if type == "Formation" then
			newButton.MouseButton1Down:Connect(function()
				FormationSet = newButton.Name
				OnFormation:FireServer(SelectedUnits, FormationSet)
			end) 
		elseif type == "AttackPatterns" then
			newButton.MouseButton1Down:Connect(function()
				AttackSet = newButton.Name
				OnChangeAttack:FireServer(SelectedUnits, AttackSet)
			end)
		end
		
		newButton:GetPropertyChangedSignal("GuiState"):Connect(function()
			if newButton.GuiState == Enum.GuiState.Hover then
				local ButtonInfo = game.ReplicatedStorage.UIInfo:FindFirstChild(type):FindFirstChild(newButton.Name)

				if ButtonInfo then
					MainUI.InfoFrame:FindFirstChild("Name").Text = ButtonInfo.Name
					MainUI.InfoFrame.Desc.Text = ButtonInfo.Info.Value
				end
				
				MainUI.InfoFrame.Visible = true

				connectInfo = RunService.RenderStepped:Connect(function()
					MainUI.InfoFrame.Position = UDim2.new(0, Mouse.X, 0, Mouse.Y - 25)
				end)

		    elseif newButton.GuiState == Enum.GuiState.Idle then
				MainUI.InfoFrame.Visible = false

				if connectInfo then
					connectInfo:Disconnect()
				end
			end
		end)
	end

	-- NEW RADIAL BUTTON POSITIONING HERE:
	local totalSpread = (2 * math.pi) / 3  -- 120 degrees spread
	local startAngle = -totalSpread / 2    -- start at -60 degrees

	local numButtons = #MainUI.SelectionButtons:GetChildren()

	for i, button in pairs(MainUI.SelectionButtons:GetChildren()) do
		local fraction = (i - 1) / (numButtons - 1)
		local angle = startAngle + fraction * totalSpread

		local calculatedPositionX, calculatedPositionY = grabPosition(angle)

		button:TweenPosition(UDim2.new(
			button.Position.X.Scale + (calculatedPositionX / 9), 0,
			button.Position.Y.Scale + (calculatedPositionY / 9), 0
			))
	end
end

OnPlayerAttack.OnClientEvent:Connect(function(playerChar, targetPlayer)
	if playerChar and targetPlayer then
		local targetChar
		
		if targetPlayer then
			if typeof(targetPlayer) == "string" then
				local splitString = string.split(targetPlayer)
				local Unit = findUnit(tonumber(splitString[1]))
				local Soldier = Unit:FindFirstChild(tonumber(splitString[2]))
				targetChar = Soldier
			else
				targetChar = targetPlayer
			end
			
			local attackerHRP = playerChar.HumanoidRootPart
			local targetHRP = targetChar.HumanoidRootPart
			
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
			
			if directionStr then
				local hitAnim = nil
				
				if typeof(targetPlayer) == "string" then
					if targetChar.isMoving.Value == false then
						local hitAnim = targetChar.AnimationController:LoadAnimation(targetChar.Parent.Animations.GladiusAnimations["GladiusHit"..directionStr])
					else
						local hitAnim = targetChar.AnimationController:LoadAnimation(targetChar.Parent.Animations.GladiusAnimations["GladiusHit"..directionStr.."Upper"])
					end
				else
					if targetChar.Humanoid.MoveDirection == 0 then
						local hitAnim = targetChar.Humanoid.Animator:LoadAnimation(targetChar.Parent.PlayerAnimations.SwordAnimations["PlayerHit"..directionStr])
					elseif targetChar.Humanoid.MoveDirection > 0 then
						local hitAnim = targetChar.Humanoid.Animator:LoadAnimation(targetChar.Parent.PlayerAnimations.SwordAnimations["PlayerHit"..directionStr.."Upper"])
					end
				end
				
				hitAnim:GetMarkerReachedSignal("Blink"):Connect(function(id)
					targetChar.Head.Eyes.Texture = id
				end)

				hitAnim:GetMarkerReachedSignal("MouthChange"):Connect(function(id)
					targetChar.Head.Mouth.Texture = id 
				end)
				hitAnim.Looped = false
				hitAnim:Play()
			end
		end
	end
end)

OnPlayerTakedown.OnClientEvent:Connect(function(playerChar, targetPlayer, targetisPlayer)
	if player and targetPlayer then
		local attackerHRP = playerChar.HumanoidRootPart
		local targetHRP = nil

		if targetisPlayer then
			targetHRP = targetPlayer.HumanoidRootPart
		else
			local splitString = string.split(targetPlayer, ",")
			local unit = findUnit(tonumber(splitString[1]))
			local soldier = unit:FindFirstChild(tonumber(splitString[2]))
			targetHRP = soldier.HumanoidRootPart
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
		print(">>> Detected Direction:", directionStr)

		-- STEP 4: Determine angle offset (radians)
		local angleOffset = ({
			Forward = math.rad(180),
			Backward = 0,
			Left = math.rad(90),
			Right = math.rad(-90)
		})[directionStr]

		-- STEP 5: Final rotation = attackerYaw + directionOffset
		local finalYaw = attackerYaw + angleOffset
		print(">>> Final Yaw (deg):", math.deg(finalYaw))

		-- STEP 6: Compute position 5 studs in front of attacker
		local finalPosition = (attackerHRP.CFrame * CFrame.new(0, 0, -5)).Position
		print(">>> Final Position:", finalPosition)

		-- STEP 7: Apply to target
		local finalCFrame = CFrame.new(finalPosition) * CFrame.Angles(0, finalYaw, 0)
		
		if targetisPlayer then
			targetPlayer.HumanoidRootPart.CFrame = finalCFrame
			
			for _, v in pairs(targetPlayer.Humanoid.Animator:GetPlayingAnimationTracks()) do
				v:Stop()
			end
		else
			local splitString = string.split(targetPlayer, ",")
			local unit = findUnit(tonumber(splitString[1]))
			local soldier = unit:FindFirstChild(tonumber(splitString[2]))
			soldier.HumanoidRootPart.CFrame = finalCFrame
			
			for _, v in pairs(soldier.AnimationController:GetPlayingAnimationTracks()) do
				v:Stop()
			end
		end
		
		if player.Character == playerChar or player.Character == targetPlayer then
			MainUI.Enabled = false
			TakedownUI.Top.Visible = true
			TakedownUI.Bottom.Visible = true
			TakedownUI.Top:TweenPosition(UDim2.new(0, 0, 0, 0), Enum.EasingDirection.InOut, Enum.EasingStyle.Quad, 1)
			TakedownUI.Bottom:TweenPosition(UDim2.new(0, 0, 0.9, 0), Enum.EasingDirection.InOut, Enum.EasingStyle.Quad, 1)
		end
		
		if targetisPlayer then
			local playerTakedown = playerChar.Humanoid.Animator:LoadAnimation(game.ReplicatedStorage.TakedownAnims.AttackerAnims.GladiusTakedown.Shield:FindFirstChild("SwordTakedown"..directionStr))
			local targetPlayerTakedown = targetPlayer.Humanoid.Animator:LoadAnimation(game.ReplicatedStorage.TakedownAnims.AttackerAnims.GladiusTakedown.Shield:FindFirstChild("SwordTakedown"..directionStr))
			
			repeat task.wait() until playerTakedown.Length > 0 and targetPlayerTakedown.Length > 0

			playerTakedown:Play()
			targetPlayerTakedown:Play()
			
			if player.Character == playerChar or player.Character == targetPlayer then
				Cinematic(game.ReplicatedStorage.TakedownAnims.AttackerAnims.GladiusTakedown.CameraAnimations:FindFirstChild("SwordTakedown"..directionStr))
			end

			local targetEnd = coroutine.wrap(function()
				task.wait(targetPlayerTakedown.Length - 0.01)
				targetPlayerTakedown:AdjustSpeed(0)
			end)

			targetEnd() 
			task.wait(playerTakedown.Length)
			TakedownUI.Top:TweenPosition(UDim2.new(0, 0, -0.1, 0), Enum.EasingDirection.InOut, Enum.EasingStyle.Quad, 1)
			TakedownUI.Bottom:TweenPosition(UDim2.new(0, 0, 1, 0), Enum.EasingDirection.InOut, Enum.EasingStyle.Quad, 1)
			task.wait(1)
			MainUI.Enabled = true
		else
			local splitString = string.split(targetPlayer, ",")
			local unit = findUnit(tonumber(splitString[1])) 
			local soldier = unit:FindFirstChild(tonumber(splitString[2]))
			local playerTakedown = playerChar.Humanoid.Animator:LoadAnimation(game.ReplicatedStorage.TakedownAnims.AttackerAnims.GladiusTakedown.Shield:FindFirstChild("SwordTakedown"..directionStr))
			local targetPlayerTakedown = soldier.AnimationController:LoadAnimation(game.ReplicatedStorage.TakedownAnims.DefenderAnims.GladiusTakedown.Shield:FindFirstChild("SwordTakedown"..directionStr))
			
			repeat task.wait() until playerTakedown.Length > 0 and targetPlayerTakedown.Length > 0
			
			playerTakedown:Play()
			targetPlayerTakedown:Play()
			
			if player.Character == playerChar or player.Character == targetPlayer then
				Cinematic(game.ReplicatedStorage.TakedownAnims.AttackerAnims.GladiusTakedown.CameraAnimations:FindFirstChild("SwordTakedown"..directionStr))
			end
			
			local targetEnd = coroutine.wrap(function()
				task.wait(targetPlayerTakedown.Length - 0.01)
				targetPlayerTakedown:AdjustSpeed(0)
			end)
			
			targetEnd()
			task.wait(playerTakedown.Length)
			soldier.isDead = true
			TakedownUI.Top:TweenPosition(UDim2.new(0, 0, -0.1, 0), Enum.EasingDirection.InOut, Enum.EasingStyle.Quad, 1)
			TakedownUI.Bottom:TweenPosition(UDim2.new(0, 0, 1, 0), Enum.EasingDirection.InOut, Enum.EasingStyle.Quad, 1)
			task.wait(1)
			MainUI.Enabled = true
		end
		
		OnPlayerTakedown:FireServer(playerChar, targetPlayer, targetisPlayer)
	end
end)

UserInputService.InputBegan:Connect(function(keyCode, gameProcessed)
	if not gameProcessed then
		if keyCode.UserInputType == Enum.UserInputType.MouseButton1 then
			if Mouse.Target then
				if Mouse.Target.Parent:FindFirstChild("isSelectable") then
					if Mouse.Target.Parent.Values.Owner.Value == player then
						if Mouse.Target.Parent.isRouted.Value == false and Mouse.Target.Parent.isDead.Value == false then
							if Mouse.Target.Name ~= "MovePart" then 
								selectUnit(Mouse.Target.Parent)
							end
						end
					end
				end
			end
			
			if FormationBooleans["isMove"] == true then
				if Mouse.Hit.Position then
					if Mouse.Target.Name ~= "Highlight" and Mouse.Target.Name ~= "MovePart" and Mouse.Target.Parent.Parent ~= workspace.Units then
						if #SelectedUnits > 0 then
							print("TEST")
							for i, UnitID in pairs(SelectedUnits) do
								local unit = findUnit(UnitID)
								
								local MovePart = unit:FindFirstChild("MovePart")
								MovePart.Transparency = 0.5
								MovePart.Beam.Enabled = true
							end
							
							OnMove:FireServer(SelectedUnits, Mouse.Hit.Position)
						end
					end
				end
			end
			 
			if FormationBooleans["isTurn"] == true then
				if #SelectedUnits > 0 then
					if Mouse.Target.Name ~= "Highlight" and Mouse.Target.Name ~= "MovePart" then
						print("TEST2")
						OnTurn:FireServer(SelectedUnits, Mouse.Hit.Position)
					end
				end
			end
			
			if FormationBooleans["isCombine"] == true and #SelectedUnits > 0 then
				for i, unit in pairs(workspace.Units:GetChildren()) do
					if table.find(SelectedUnits, unit) == nil then
						if unit.Values.Owner.Value == player then
							local isClose = false
							local Highlight = nil

							if unit:FindFirstChild("CombineOutline") == nil then
								local Highlight = Instance.new("Highlight", unit)
								Highlight.Name = "CombineOutline"
							else
								Highlight = unit:FindFirstChild("CombineOutline")
							end

							for i, selectedunit in pairs(SelectedUnits) do
								local SelectedAppliedUnit = findUnit(selectedunit)

								if (SelectedAppliedUnit.Values.CenterMass.Value.HumanoidRootPart.Position - unit.Values.CenterMass.Value.HumanoidRootPart.Position).Magnitude < 50 then
									break 
								end
							end

							if isClose and Highlight then
								Highlight.FillColor = Color3.new(0, 0.666667, 1)
							else
								Highlight.FillColor = Color3.new(1, 0, 0)
							end
						end
					end
				end
			end

			if FormationBooleans["isCombine"] == false and #SelectedUnits > 0 then
				for i, unit in pairs(workspace.Units:GetChildren()) do
					if unit:FindFirstChild("CombineOutline") then
						unit.CombineOutline:Destroy()
					end
				end
			end

			if FormationBooleans["isHalt"] == true then
				if #SelectedUnits > 0 then
					OnHalt:FireServer(SelectedUnits)
				end
			end
		elseif keyCode.UserInputType == Enum.UserInputType.MouseButton2 then
			if Equipped == true then
				local Direction = nil
				
				if MainUI.Down.Visible == true then
					Direction = "Down"
				elseif MainUI.Up.Visible == true then
					Direction = "Up"
				elseif MainUI.Left.Visible == true or MainUI.Right.Visible == true then
					Direction = "Mid"
				end
				
				if Direction then
					OnPlayerBlock:FireServer(Direction)
				end
			end
		elseif keyCode.KeyCode == Enum.KeyCode.Tab then
			if debounce2 == false then
				if menuOpened == true then
					debounce2 = true
					menuOpened = false
					game.Lighting.ColorCorrection.Saturation = -0.1
					resizeCustomLoadingBar(0, MainUI.Menu.Clipping, MainUI.Menu.Clipping.Top)
					
					for _, v in pairs(MainUI:GetChildren()) do
						if v.Name ~= "SelectionButtons" and v.Name ~= "InfoFrame" then
							v.Visible = true
						end
					end
					
					wait(0.5)
					MainUI.Menu.Visible = false
					debounce2 = false
				elseif menuOpened == false then
					debounce2 = true
					menuOpened = true
					
					for _, v in pairs(MainUI:GetChildren()) do
						if v.Name ~= "Menu" and v.Name ~= "SelectionButtons" and v.Name ~= "InfoFrame" then
							v.Visible = false
						elseif v.Name ~= "SelectionButtons" and v.Name ~= "InfoFrame" then
							v.Visible = true
						end
					end
					
					game.Lighting.ColorCorrection.Saturation = -1
					resizeCustomLoadingBar(1, MainUI.Menu.Clipping, MainUI.Menu.Clipping.Top)
					wait(0.5)
					debounce2 = false
				end
			end
		elseif keyCode.KeyCode == Enum.KeyCode.One then
			if Equipped == true then
				Equipped = false
				MainUI.WeaponsFrame.AttackButton.Visible = false
				OnPlayerEquip:FireServer("Gladius")
			elseif Equipped == false then
				Equipped = true
				MainUI.WeaponsFrame.AttackButton.Visible = true
				OnPlayerEquip:FireServer("Gladius")
			end
		elseif keyCode.KeyCode == Enum.KeyCode.F then
			if Equipped == true then
				if player.Character.isAttacking.Value == false then
					local Direction = nil
					
					if MainUI.Down.Visible == true then
						Direction = "Down"
					elseif MainUI.Up.Visible == true then
						Direction = "Up"
					elseif MainUI.Left.Visible == true then
						Direction = "Left"
					elseif MainUI.Right.Visible == true then
						Direction = "Right"
					end
					
					local radiate = coroutine.wrap(function()
						radiateCircle(MainUI.WeaponsFrame.AttackButton)
					end)
					
					local coolDown = coroutine.wrap(function()
						TweenService:Create(MainUI.WeaponsFrame.AttackButton.Cooldown ,TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, 0, false, 0), {TextTransparency = 0}):Play()
						local testAnim = player.Character.Humanoid.Animator:LoadAnimation(player.Character.PlayerAnimations.SwordAnimations["PlayerAttack"..Direction])
						
						repeat task.wait() until testAnim.Length > 0 

						for i = roundToTenth(testAnim.Length), 0, -0.1 do 
							task.wait(0.1)
							print(string.format("%.1f", i))
							MainUI.WeaponsFrame.AttackButton.Cooldown.Text = string.format("%.1f", i).."s"
						end

						TweenService:Create(MainUI.WeaponsFrame.AttackButton.Cooldown ,TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, 0, false, 0), {TextTransparency = 1}):Play()
					end)

					radiate()
					coolDown()
					
					if Direction then
						OnPlayerAttack:FireServer(Direction)
					end
				end
			end
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		OnPlayerBlock:FireServer()
	end
end)

OnBloodFire.OnClientEvent:Connect(function(part, position)
	--BloodEngine.Init(part, position)
end)

for _, button in pairs(MainUI:GetChildren()) do
	if button:IsA("ImageButton") then
		local connectInfo = nil
		
		button:GetPropertyChangedSignal("GuiState"):Connect(function()
			if button.GuiState == Enum.GuiState.Hover then
				local ButtonInfo = game.ReplicatedStorage.UIInfo.ButtonInfo:FindFirstChild(button.Name)
				MainUI.InfoFrame:FindFirstChild("Name").Text = ButtonInfo.Value
				MainUI.InfoFrame.Desc.Text = ButtonInfo.Info.Value
				MainUI.InfoFrame.Visible = true
				
				connectInfo = RunService.RenderStepped:Connect(function()
					MainUI.InfoFrame.Position = UDim2.new(0, Mouse.X, 0, Mouse.Y - 25)
				end)
			elseif button.GuiState == Enum.GuiState.Idle then
				MainUI.InfoFrame.Visible = false
				
				if connectInfo then
					connectInfo:Disconnect()
				end
			end
		end)
		
		button.MouseButton1Down:Connect(function()
			local variableBoolean = FormationBooleans["is"..button.Name]
			
			if variableBoolean == false then
				FormationBooleans["is"..button.Name] = true
				
				for i, boolean in pairs(FormationBooleans) do
					if i ~= "is"..button.Name then
						FormationBooleans[i] = false
					end
				end
			else
				for i, boolean in pairs(FormationBooleans) do
					FormationBooleans[i] = false
				end
			end
			
			if FormationBooleans["isFormation"] == true then
				if #SelectedUnits > 0 then
					setUpRadialButtons(game.ReplicatedStorage.SoldierFormations, "Formation")
				end
			end

			if FormationBooleans["isKeepFormation"] == true then
				if #SelectedUnits > 0 then
					setUpRadialButtons(game.ReplicatedStorage.AttackPatterns, "AttackPatterns") 
				end
			end
		end)
	end
end

for _, button in pairs(MainUI.Menu.Clipping.Top:GetChildren()) do
	if button:IsA("ImageButton") then
		button.MouseEnter:Connect(function()
			button.ImageColor3 = Color3.fromRGB(115, 115, 115)
		end)

		button.MouseLeave:Connect(function()
			button.ImageColor3 = Color3.fromRGB(255, 255, 255)
		end)
	end
end

MainUI.TextButton.MouseButton1Down:Connect(function()
	game.ReplicatedStorage.Events.OnSpawn:FireServer("heavy_infantry")
end)

workspace.Units.ChildAdded:Connect(function(slot)
	if slot ~= nil and slot.Values.Owner.Value == player then
		local function changedSlotValue()
			local SlotUI = MainUI.Slots:FindFirstChild(slot:GetAttribute("unitid"))
			local healthRatio = slot.Values.HP.Value / slot.Values.MaxHP.Value
			local cohesionRatio = slot.Values.Cohesion.Value / slot.Values.MaxCohesion.Value

			resizeCustomLoadingBar(healthRatio, SlotUI.Background.HealthBar.Clipping, SlotUI.Background.HealthBar.Clipping.Top)
			resizeCustomLoadingBar(cohesionRatio, SlotUI.Background.CohesionBar.Clipping, SlotUI.Background.CohesionBar.Clipping.Top)

			SlotUI.Background.HealthBar.TotalHealth.Text = slot.Values.HP.Value.."/"..slot.Values.MaxHP.Value

			if SlotsConnections[slot.Name] == nil then
				local newConnection = SlotUI.MouseButton1Down:Connect(function()
					if player.Slots:FindFirstChild(SlotUI.Name) then
						selectUnit(player.Slots:FindFirstChild(SlotUI.Name).Value)
					end
				end)

				SlotsConnections[slot.Name] = newConnection
			end
		end
		
		for _, v in pairs(MainUI.Slots:GetChildren()) do
			if v.Name == "Slot" then
				v:Destroy()
			end
		end
		
		local number = string.split(findSlot(player, slot:GetAttribute("unitid")).Name, "t")[2]
		local GuiService = game:GetService("GuiService")

		-- Assume slot and MainUI are defined externally
		local function updateCardWheel(centerIndex)
			local children = MainUI.Slots:GetChildren()
			table.sort(children, function(a, b)
				return tonumber(a.Name) < tonumber(b.Name)
			end)

			for i, slot in ipairs(children) do
				local offset = i - centerIndex
				local distance = math.abs(offset)

				local rotation = offset * 18
				local xPos = cardCenterX + (cardSpacing * offset)
				local yPos = cardCenterY + distance * 0.03
				print(typeof(slot.Name))
				local Unit = findUnit(tonumber(slot.Name))
				
				-- If selected, move up by 0.05
				if Unit:FindFirstChild("Outline") == nil then
					yPos -= 0.15
				end

				slot:TweenPosition(
					UDim2.new(xPos, 0, yPos, 0),
					Enum.EasingDirection.InOut,
					Enum.EasingStyle.Quad,
					0.25
				)

				slot.Rotation = rotation
				slot.ZIndex = 50 - distance
				slot.BackgroundColor3 = (i == centerIndex) and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(200, 200, 200)
				slot.Active = (i == centerIndex)
			end
		end

		-- Cloning logic
		if #MainUI.Slots:GetChildren() < highEnd then
			local slotIndex = #MainUI.Slots:GetChildren()

			local zIndex
			if slotIndex <= 3 then
				zIndex = -3 + slotIndex
			else
				zIndex = 0 - (slotIndex - 3)
			end

			local newSlot = script.Slot:Clone()
			newSlot.Parent = MainUI.Slots
			newSlot.Name = slot:GetAttribute("unitid") -- numeric string
			newSlot.HealthBar.TotalHealth.Text = slot.Values.HP.Value
			newSlot.CohesionBar.TotalCohesion.Text = slot.Values.Cohesion.Value

			newSlot.Position = UDim2.new(cardCenterX + (cardSpacing * #MainUI.Slots:GetChildren()), 0, cardCenterY, 0)
			newSlot.Rotation = -90 + (22.5 * #MainUI.Slots:GetChildren())
			newSlot.ZIndex = zIndex

			newSlot.MouseButton1Down:Connect(function()
				local children = MainUI.Slots:GetChildren()
				table.sort(children, function(a, b)
					return tonumber(a.Name) < tonumber(b.Name)
				end)

				for i, child in ipairs(children) do
					if child == newSlot then
						lastHoveredIndex = i

						-- Add this card to selectedCards to keep it up
						selectedCards[newSlot.Name] = true

						updateCardWheel(lastHoveredIndex)
						break
					end
				end

				selectUnit(findUnit(slot:GetAttribute("unitid")))
			end)
		end

		-- Detect mouse over the whole Slots frame
		UserInputService.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseMovement then
				local mPos = UserInputService:GetMouseLocation()
				local frame = MainUI.Slots
				local fPos, fSize = frame.AbsolutePosition, frame.AbsoluteSize

				mouseOverUI = (mPos.X >= fPos.X and mPos.X <= fPos.X + fSize.X)
					and (mPos.Y >= fPos.Y and mPos.Y <= fPos.Y + fSize.Y)
			end
		end)

		-- Mouse wheel scroll logic
		UserInputService.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseWheel then
				if not mouseOverUI then
					return
				end

				local delta = input.Position.Z
				local children = MainUI.Slots:GetChildren()
				if #children == 0 then return end
				table.sort(children, function(a, b)
					return tonumber(a.Name) < tonumber(b.Name)
				end)

				if tick() - lastScrollTime < scrollCooldown then
					return
				end

				if delta > 0 and lastHoveredIndex < #children then
					lastHoveredIndex += 1
				elseif delta < 0 and lastHoveredIndex > 1 then
					lastHoveredIndex -= 1
				else
					return
				end

				cardDebounce   = true
				lastScrollTime = tick()
				updateCardWheel(lastHoveredIndex)

				task.delay(scrollCooldown, function()
					cardDebounce = false
				end)
			end
		end)

		-- Initialize wheel
		local function initializeWheel()
			local children = MainUI.Slots:GetChildren()
			table.sort(children, function(a, b)
				return tonumber(a.Name) < tonumber(b.Name)
			end)

			lastHoveredIndex = math.clamp(math.ceil(#children / 2), 1, #children)
			updateCardWheel(lastHoveredIndex)
		end

		initializeWheel()
 
	end
	
	slot.Values.HP:GetPropertyChangedSignal("Value"):Connect(function()
		local HealthGUI = slot:WaitForChild("Highlight").HealthGui
		local healthRatio = slot.Values.HP.Value / slot.Values.MaxHP.Value 
		local cohesionRatio = slot.Values.Cohesion.Value / slot.Values.MaxCohesion.Value

		resizeCustomLoadingBar(healthRatio, HealthGUI.Frame.HealthBar.Clipping, HealthGUI.Frame.HealthBar.Clipping.Top)
		resizeCustomLoadingBar(cohesionRatio, HealthGUI.Frame.CohesionBar.Clipping, HealthGUI.Frame.CohesionBar.Clipping.Top) 

		HealthGUI.Frame:FindFirstChild("Health").Text = slot.Values.HP.Value.."/"..slot.Values.MaxHP.Value

		pcall(function()
			for i, soldier in pairs(slot:GetChildren()) do
				if soldier:IsA("Model") then 
					soldier.Head.HealthUI.HealthBar:TweenSize(UDim2.new((1 / soldier.MaxHP.Value) * soldier.HP.Value, 0, 1, 0), Enum.EasingDirection.InOut, Enum.EasingStyle.Quad, 0.5, false, nil)
				end
			end
		end)
	end)
end)

MainUI.TextButton2.MouseButton1Down:Connect(function()
	game:GetService("TeleportService"):Teleport(100594493497400, player)
end)

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local camera = workspace.CurrentCamera

local lastYaw = 0
local lastPitch = 0
local lastMousePos = UserInputService:GetMouseLocation()
local lastDirection = nil

RunService.RenderStepped:Connect(function()
	local mouseLocked = UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter

	local mouseX, mouseY = UserInputService:GetMouseLocation().X, UserInputService:GetMouseLocation().Y
	mouseY = mouseY - 36 -- Top bar offset

	local direction = nil

	if mouseLocked then
		local pitch, yaw, _ = camera.CFrame:ToOrientation()
		pitch = math.deg(pitch)
		yaw = math.deg(yaw)

		local deltaYaw = yaw - lastYaw
		local deltaPitch = pitch - lastPitch

		lastYaw = yaw
		lastPitch = pitch

		if math.abs(deltaYaw) > math.abs(deltaPitch) and math.abs(deltaYaw) > 0.2 then
			direction = deltaYaw < 0 and "Right" or "Left"
		elseif math.abs(deltaPitch) > 0.2 then
			direction = deltaPitch < 0 and "Up" or "Down"
		end
	else
		local deltaX = mouseX - lastMousePos.X
		local deltaY = mouseY - lastMousePos.Y

		if math.abs(deltaX) > math.abs(deltaY) then
			if math.abs(deltaX) > 1 then
				direction = deltaX > 0 and "Right" or "Left"
			end
		else
			if math.abs(deltaY) > 1 then
				direction = deltaY > 0 and "Down" or "Up"
			end
		end

		lastMousePos = Vector2.new(mouseX, mouseY)
	end

	-- If not moving, preserve last shown direction
	if direction then
		lastDirection = direction
	else
		direction = lastDirection
	end
	
	local Location = UserInputService:GetMouseLocation()
	MainUI.Center.Position = UDim2.new(0, Location.X, 0, Location.Y)
	MainUI.Up.Visible = false
	MainUI.Down.Visible = false
	MainUI.Left.Visible = false
	MainUI.Right.Visible = false

	if direction == "Right" then
		MainUI.Right.Visible = true
		MainUI.Right.Position = UDim2.new(0, Location.X + 26, 0, Location.Y)
	elseif direction == "Left" then
		MainUI.Left.Visible = true
		MainUI.Left.Position = UDim2.new(0, Location.X - 26, 0, Location.Y)
	elseif direction == "Up" then
		MainUI.Up.Visible = true
		MainUI.Up.Position = UDim2.new(0,Location.X, 0, Location.Y - 26)
	elseif direction == "Down" then
		MainUI.Down.Visible = true
		MainUI.Down.Position = UDim2.new(0, Location.X, 0, Location.Y + 26)
	end
end)

UserInputService.MouseIconEnabled = true
SmartBone.Start()
game.StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
game.StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
repeat task.wait() until player:FindFirstChild("Slots") and character

character.Humanoid:GetPropertyChangedSignal("Health"):Connect(function()
	local healthRatio = character.Humanoid.Health / character.Humanoid.MaxHealth
	resizeYCustomLoadingBar(healthRatio, MainUI.UserHealth.Clipping, MainUI.UserHealth.Clipping.Top)
end)

local newChar  = game.StarterPlayer.StarterCharacter:Clone()
local humanoidRootPart = newChar:WaitForChild("HumanoidRootPart")
local newCamera = Instance.new("Camera")

newCamera.Parent = MainUI.BackgroundCircle.ViewportFrame
MainUI.BackgroundCircle.ViewportFrame.CurrentCamera = newCamera
newCamera.CFrame = CFrame.new(humanoidRootPart.Position + (humanoidRootPart.CFrame.LookVector * 4.5) + Vector3.new(0, 1.5, 0) + (humanoidRootPart.CFrame.RightVector * 3.5), humanoidRootPart.Position)
newChar.Parent = MainUI.BackgroundCircle.ViewportFrame.WorldModel

local newIdle = newChar.Humanoid.Animator:LoadAnimation(newChar.PlayerAnimations.NormalAnimations.PlayerIdle) 
newIdle:Play() 

RunService.RenderStepped:Connect(function(dt)
	totalTime += dt

	if totalTime >= 1 then
		task.defer(UnitRender.checkInBoundsofPlayer)
		totalTime = 0
	end 
end)