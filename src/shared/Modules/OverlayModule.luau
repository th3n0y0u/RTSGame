local module = {}
module.__index = module
local RayParams = RaycastParams.new()
RayParams.FilterType = Enum.RaycastFilterType.Blacklist

if not game:GetService('RunService'):IsClient() then warn('It is suggested to run OverlayModule on the client for performance!') end

local function UpdatePlane(Plane)
	local Success = {}
	local Failure = {}

	for _,Point in pairs(Plane:GetChildren()) do
		if Point:IsA("Bone") then

			if Point:GetAttribute("OriginalPosition") == nil then
				Point:SetAttribute("OriginalPosition",Point.Position/Plane.Size)
			end

			Point.Position = Point:GetAttribute("OriginalPosition")*Plane.Size

			local RayResults = workspace:Raycast(Point.WorldPosition,Plane.CFrame.UpVector*-Plane:GetAttribute("RayRange"),RayParams)
			if RayResults then
				table.insert(Success,Point)
				Point.WorldPosition = RayResults.Position+RayResults.Normal*Plane:GetAttribute("Offset")
			else
				table.insert(Failure,Point)
			end
		end
	end

	if #Success > 0 then
		for _,Point in pairs(Failure) do

			local Nearest = nil
			local NearestDist = math.huge
			for _,Point2 in pairs(Success) do
				local Dist = (Point:GetAttribute("OriginalPosition")*Plane.Size-Point2:GetAttribute("OriginalPosition")*Plane.Size).Magnitude
				if Dist < NearestDist then
					NearestDist = Dist
					Nearest = Point2
				end
			end

			Point.WorldPosition = Nearest.WorldPosition
		end
	end
end

function module.new(quality)
	local self = setmetatable({}, module)
	
	self.overlay = script['Overlay_'..quality]:Clone()
	
	return self, self.overlay
end

function module:Update()
	UpdatePlane(self.overlay)
	if self.overlay.Parent == workspace then
		warn('Warning! '..self.overlay.Name..' is parented to workspace! This will be deprecated soon!')
	end
end

return module