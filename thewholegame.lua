-- settings for the grappling hook cuz why not, just thought it makes it look cooler lol (and it means i can config it easily when i want to make something faster paced !!)
local settings = {
	MAX_DIST = 200, -- how far you can grapple in studs
	ALLOWED_MATERIALS = {Enum.Material.WoodPlanks}, -- what surfaces
	RETRACT_SPEED = 30, -- how fast the rope retracts, studs
	EXTEND_SPEED = 20, -- how fast the rope extends studs
	MIN_ROPE_LENGTH = 5, -- shortest the rope can get
}

--// Services
local UIS = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

--// Variables
local player = Players.LocalPlayer
local character = player.Character
local rootPart = character:WaitForChild("HumanoidRootPart")

local currentRope = nil
local anchorPos = nil -- where the rope is attached to in the world
local ropeUpdateConnection = nil
local ropeLength = nil -- current length of the rope
local targetIndicator = nil

local isExtending = false
local isRetracting = false

-- just a quick little attachment for forces and stuff :)
local attachment = Instance.new("Attachment")
attachment.Parent = rootPart
local vectorForce = Instance.new("VectorForce") -- (and a vector force, shhhh)
vectorForce.Attachment0 = attachment
vectorForce.Parent = rootPart
vectorForce.Force = Vector3.new(0,100,0)

--// create the targeting reticle thingy majingy maboble
local function createTargetIndicator()
	local indicator = Instance.new("Part")
	indicator.Name = "TargetIndicator"
	indicator.Shape = Enum.PartType.Ball
	indicator.Size = Vector3.new(2, 2, 2)
	indicator.Material = Enum.Material.Neon
	indicator.Color = Color3.fromRGB(0, 255, 0)
	indicator.Transparency = 0.3
	indicator.Anchored = true
	indicator.CanCollide = false
	indicator.Parent = workspace

	return indicator
end

--// update target ind position
local function updateTargetIndicator()
	if not targetIndicator then
		targetIndicator = createTargetIndicator()
	end

	-- raycast from the camera to where the mouse is pointing (because mouse.Hit is for losers)
	local camera = workspace.CurrentCamera
	local mousePos = UIS:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mousePos.X, mousePos.Y)

	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = {character, targetIndicator} -- ignore the player and the indicator because then u can never grapple lol

	local raycastResult = workspace:Raycast(ray.Origin, ray.Direction * 1000, raycastParams)

	if raycastResult then
		local targetPart = raycastResult.Instance
		local hitPos = raycastResult.Position
		local playerPos = rootPart.Position
		local distanceToTarget = (playerPos - hitPos).Magnitude

		-- if is valid then yippers
		if table.find(settings.ALLOWED_MATERIALS, targetPart.Material) and distanceToTarget <= settings.MAX_DIST then
			-- green means good
			targetIndicator.Position = hitPos
			targetIndicator.Color = Color3.fromRGB(0, 255, 0)
			targetIndicator.Transparency = 0.3
		else
			-- red means code goes boom
			targetIndicator.Position = hitPos
			targetIndicator.Color = Color3.fromRGB(255, 0, 0)
			targetIndicator.Transparency = 0.5
		end
	else
		-- indicator is shy, hides away when it doesnt HAVE to be there
		if targetIndicator then
			targetIndicator.Transparency = 1
		end
	end
end

--// physics :pensive: (updates physics for everything basically)
local function updateRope()
	if not ropeUpdateConnection then
		ropeUpdateConnection = RunService.Heartbeat:Connect(function(dt)
			local playerPos = rootPart.Position

			-- handle extending and retracting the rope
			if isRetracting and ropeLength > settings.MIN_ROPE_LENGTH then
				ropeLength = ropeLength - (settings.RETRACT_SPEED * dt)
				ropeLength = math.max(ropeLength, settings.MIN_ROPE_LENGTH) -- make sure it stays at least the minimum length
			elseif isExtending then
				local maxPossibleLength = (playerPos - anchorPos).Magnitude
				ropeLength = ropeLength + (settings.EXTEND_SPEED * dt)
				ropeLength = math.min(ropeLength, maxPossibleLength + 50) -- give it some slack
			end

			local currentDistance = (playerPos - anchorPos).Magnitude

			-- update the visual rope part
			local midpoint = (playerPos + anchorPos) / 2
			local lookAtAnchor = CFrame.new(midpoint, anchorPos)
			currentRope.CFrame = lookAtAnchor
			currentRope.Size = Vector3.new(0.5, 0.5, currentDistance)

			-- only apply rope physics if the player is trying to go past the rope length (swinging!!)
			if currentDistance > ropeLength then
				local directionToAnchor = (playerPos - anchorPos).Unit

				-- snap the player back to the rope length
				local constrainedPos = anchorPos + (directionToAnchor * ropeLength)
				rootPart.CFrame = CFrame.new(constrainedPos)

				-- get how fast the player is moving
				local velocity = rootPart.AssemblyLinearVelocity

				-- figure out how much velocity is going away from the anchor
				local radialVelocity = velocity:Dot(directionToAnchor)

				-- only mess with velocity if theyre moving away from the anchor
				if radialVelocity > 0 then
					-- keep the swinging motion, remove the outward motion
					local tangentialVelocity = velocity - (directionToAnchor * radialVelocity)
					rootPart.AssemblyLinearVelocity = tangentialVelocity
				end
			end

			-- when retracting, player gets yanked towards ancor
			if isRetracting and currentDistance > ropeLength then
				local directionToAnchor = (anchorPos - playerPos).Unit
				-- gradually increase pull based on how much slack there is
				local pullStrength = math.min((currentDistance - ropeLength) / 10, 1)
				local pullForce = directionToAnchor * (settings.RETRACT_SPEED * pullStrength * 0.5)
				rootPart.AssemblyLinearVelocity = rootPart.AssemblyLinearVelocity + pullForce * dt * 60
			end
		end)
	else
		-- disconnect the update loop, making it a toggle function
		ropeUpdateConnection:Disconnect()
		ropeUpdateConnection = nil
	end
end

-- executed when u click to do all the setup and make u start swinging
local function beginSwing()
	if currentRope then
		error("something went wrong, rope already exists somehow")
		return
	end

	-- hide the target indicator while swinging :)
	if targetIndicator then
		targetIndicator.Transparency = 1
	end

	-- make the player ragdoll-ish for better swinging physics (grrr air resistance)
	local humanoid = character:FindFirstChild("Humanoid")
	if humanoid then
		humanoid.PlatformStand = true
	end

	-- create the visual rope part
	currentRope = Instance.new("Part")
	currentRope.Name = "Ropedy Ropey Ropenson (john)" -- best name ever
	currentRope.Transparency = 0
	currentRope.Material = Enum.Material.Carpet
	currentRope.Color = Color3.fromRGB(106,57,9)
	currentRope.Anchored = true
	currentRope.Parent = workspace
	currentRope.CanCollide = false

	ropeLength = (rootPart.Position - anchorPos).Magnitude

	-- animate the rope shooting out like a real grappling hook
	local shootSpeed = 1200 -- studs per second, left it like this so you can change it up and see for yourself if :D (hello hiddendevs peopl!)
	local currentLength = 0
	local shootConnection

	shootConnection = RunService.Heartbeat:Connect(function(dt)
		currentLength = currentLength + (shootSpeed * dt)

		if currentLength >= ropeLength then
			-- rope has reached the anchor point, initiate operation become wish spiderman!
			currentLength = ropeLength
			shootConnection:Disconnect()
			updateRope() -- start the rope physics
		end

		-- update rope visual while its shooting out
		local playerPos = rootPart.Position
		local direction = (anchorPos - playerPos).Unit
		local currentEndPos = playerPos + (direction * currentLength)

		local midpoint = (playerPos + currentEndPos) / 2
		local lookAtEnd = CFrame.new(midpoint, currentEndPos)

		currentRope.CFrame = lookAtEnd
		currentRope.Size = Vector3.new(0.5, 0.5, currentLength)
	end)
end

-- clean up, clean up, everybody clean up! (cleans up everything when u stop swinging)
local function endSwing()
	if not currentRope then return end -- nothing to clean up, just a contingency mainly

	-- stop the rope update loop
	updateRope()

	-- delete the rope and reset vars
	currentRope:Destroy()
	currentRope = nil
	anchorPos = nil
	isExtending = false
	isRetracting = false

	-- let the player walk normally again
	local humanoid = character:FindFirstChild("Humanoid")
	if humanoid then
		humanoid.PlatformStand = false
	end
end

--// keep the target indicator updated every frame
RunService.RenderStepped:Connect(function()
	if not currentRope then -- only show when not swinging
		updateTargetIndicator()
	end
end)

--// handle all the input stuff
UIS.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end -- ignore if typing in chat or something, i always get the gameprocessed stuff mixed up lol

	-- left click to start grappling
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		-- raycast from camera to see what we are looking at (mouse.hit is for losers!)
		local camera = workspace.CurrentCamera
		local mousePos = UIS:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mousePos.X, mousePos.Y)

		local raycastParams = RaycastParams.new()
		raycastParams.FilterType = Enum.RaycastFilterType.Exclude
		raycastParams.FilterDescendantsInstances = {character, targetIndicator} -- ignore player and indicator

		local raycastResult = workspace:Raycast(ray.Origin, ray.Direction * 1000, raycastParams)

		if not raycastResult then return end -- didnt hit anything

		local targetPart = raycastResult.Instance
		local hitPos = raycastResult.Position

		-- make sure we can actually grapple here
		if not table.find(settings.ALLOWED_MATERIALS, targetPart.Material) then
			return
		end

		local playerPos = rootPart.Position
		local distanceToTarget = (playerPos - hitPos).Magnitude

		-- too far away, cant grapple
		if distanceToTarget > settings.MAX_DIST then
			return
		end

		-- all good, spiderman time!
		anchorPos = hitPos
		beginSwing()
	end

	-- q to retract, e to extend
	if input.KeyCode == Enum.KeyCode.Q then
		isRetracting = true
	elseif input.KeyCode == Enum.KeyCode.E then
		isExtending = true
	end
end)

UIS.InputEnded:Connect(function(input, gameProcessed)
	if gameProcessed then return end

	-- let go of left click to release the grapple
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		endSwing()
	end

	-- stop extending/retracting when you let go of the keys
	if input.KeyCode == Enum.KeyCode.Q then
		isRetracting = false
	elseif input.KeyCode == Enum.KeyCode.E then
		isExtending = false
	end
end)
