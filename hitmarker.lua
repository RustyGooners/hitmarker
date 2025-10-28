-- Full ready-to-paste LocalScript
-- Fixes: hitmarker image bugs (tween stacking, rotation/transparency state, preview conflicts)

-- SERVICES
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- SETTINGS
local settings = {
	FOVRadius = 120,
	ShowFOV = true,
	RainbowInner = true,
	SwirlSpeed = 60,
	HitmarkerEnabled = true,
	DebugBind = Enum.KeyCode.B,
	SpinOnHit = true
}

-- DEFAULT HITMARKER / SOUND
local hitmarkerID = "11915618891"    -- classic hitmarker default
local hitSoundID   = "5043539486"    -- default sound

-- VARIABLES
local outerCircle, innerFrame, innerGradient, targetLabel, hpLabel, hitmarker, hitSound
local hueOffset = 0
local lastHP = {}
local menuOpen = true
local menu

-- keep track of current tween so we can cancel it safely
local currentHitTween = nil

-- SCREEN GUI
local screenGui = Instance.new("ScreenGui")
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false
screenGui.Parent = player:WaitForChild("PlayerGui")

-- Get raw mouse position (screen coords)
local function getMousePos()
	local loc = UserInputService:GetMouseLocation()
	return Vector2.new(loc.X, loc.Y)
end

-- Setup/create GUI + menu + boxes + previews (hpLabel added)
local function setupGUI()
	if menu then menu:Destroy() end

	-- Outer Draw Circle (kept as Drawing)
	if not outerCircle then
		outerCircle = Drawing.new("Circle")
		outerCircle.Radius = settings.FOVRadius
		outerCircle.Thickness = 2
		outerCircle.Filled = false
		outerCircle.Color = Color3.fromRGB(255,255,255)
		outerCircle.Visible = settings.ShowFOV
	end

	-- Inner frame + gradient
	if not innerFrame then
		innerFrame = Instance.new("Frame")
		innerFrame.AnchorPoint = Vector2.new(0.5,0.5)
		innerFrame.Size = UDim2.new(0, settings.FOVRadius * 2, 0, settings.FOVRadius * 2)
		innerFrame.BackgroundColor3 = Color3.fromRGB(255,255,255)
		innerFrame.BackgroundTransparency = 0.5
		innerFrame.Parent = screenGui

		local innerCorner = Instance.new("UICorner", innerFrame)
		innerCorner.CornerRadius = UDim.new(1,0)

		innerGradient = Instance.new("UIGradient")
		innerGradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0,0.2),
			NumberSequenceKeypoint.new(0.5,0),
			NumberSequenceKeypoint.new(1,0.5)
		})
		innerGradient.Rotation = 0
		innerGradient.Parent = innerFrame
	end

	-- target label (name) — stays as before
	if not targetLabel then
		targetLabel = Instance.new("TextLabel")
		targetLabel.Size = UDim2.new(0,200,0,20)
		targetLabel.AnchorPoint = Vector2.new(0.5,0)
		targetLabel.Position = UDim2.new(0.5,0,0.5, settings.FOVRadius + 6)
		targetLabel.BackgroundTransparency = 1
		targetLabel.TextColor3 = Color3.fromRGB(255,255,255)
		targetLabel.TextStrokeTransparency = 0.5
		targetLabel.Font = Enum.Font.GothamBold
		targetLabel.TextSize = 14
		targetLabel.Text = ""
		targetLabel.Parent = screenGui
	end

	-- hp label (new) — shows numeric HP under name
	if not hpLabel then
		hpLabel = Instance.new("TextLabel")
		hpLabel.Size = UDim2.new(0,120,0,18)
		hpLabel.AnchorPoint = Vector2.new(0.5,0)
		hpLabel.Position = UDim2.new(0.5,0,0.5, settings.FOVRadius + 28) -- just under name
		hpLabel.BackgroundTransparency = 1
		hpLabel.TextColor3 = Color3.fromRGB(200,200,255)
		hpLabel.TextStrokeTransparency = 0.6
		hpLabel.Font = Enum.Font.Gotham
		hpLabel.TextSize = 13
		hpLabel.Text = ""
		hpLabel.Parent = screenGui
	end

	-- hitmarker image + sound (create once, reuse)
	if not hitmarker then
		hitmarker = Instance.new("ImageLabel")
		hitmarker.Name = "HitmarkerImage"
		hitmarker.Size = UDim2.new(0,50,0,50)
		hitmarker.AnchorPoint = Vector2.new(0.5,0.5)
		hitmarker.Position = UDim2.new(0.5,0,0.5,0)
		hitmarker.BackgroundTransparency = 1
		hitmarker.ScaleType = Enum.ScaleType.Fit
		hitmarker.ZIndex = 200
		hitmarker.Image = "rbxassetid://" .. tostring(hitmarkerID)
		hitmarker.ImageTransparency = 1
		hitmarker.Visible = false
		hitmarker.Rotation = 0
		hitmarker.Parent = screenGui

		hitSound = Instance.new("Sound")
		hitSound.Name = "HitmarkerSound"
		hitSound.SoundId = "rbxassetid://" .. tostring(hitSoundID)
		hitSound.Volume = 1
		hitSound.Parent = hitmarker
	end

	-- menu container
	menu = Instance.new("Frame")
	menu.Size = UDim2.new(0,340,0,420)
	menu.Position = UDim2.new(0.5,-170,0.5,-210)
	menu.BackgroundColor3 = Color3.fromRGB(40,40,40)
	menu.BorderSizePixel = 0
	menu.Visible = menuOpen
	menu.Parent = screenGui

	local menuCorner = Instance.new("UICorner", menu)
	menuCorner.CornerRadius = UDim.new(0,12)

	local menuTitle = Instance.new("TextLabel", menu)
	menuTitle.Size = UDim2.new(1,0,0,30)
	menuTitle.BackgroundTransparency = 1
	menuTitle.Text = "Hitmarker & FOV Menu"
	menuTitle.Font = Enum.Font.GothamBold
	menuTitle.TextSize = 18
	menuTitle.TextColor3 = Color3.fromRGB(255,255,255)

	-- dragging
	local dragging, dragInput, dragStart, startPos = false, nil, nil, nil
	menuTitle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			dragStart = input.Position
			startPos = menu.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)
	menuTitle.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			dragInput = input
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and input == dragInput then
			local delta = input.Position - dragStart
			menu.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)

	-- button helper
	local function createButton(text, posY)
		local btn = Instance.new("TextButton", menu)
		btn.Size = UDim2.new(0,160,0,30)
		btn.Position = UDim2.new(0,12,0,posY)
		btn.Text = text
		btn.Font = Enum.Font.Gotham
		btn.TextSize = 14
		btn.BackgroundColor3 = Color3.fromRGB(60,60,60)
		btn.TextColor3 = Color3.fromRGB(255,255,255)
		local corner = Instance.new("UICorner", btn)
		corner.CornerRadius = UDim.new(0,6)
		btn.MouseEnter:Connect(function() btn.BackgroundColor3 = Color3.fromRGB(80,80,80) end)
		btn.MouseLeave:Connect(function() btn.BackgroundColor3 = Color3.fromRGB(60,60,60) end)
		return btn
	end

	-- old menu buttons (kept)
	local btnToggleHit = createButton("Toggle Hitmarker", 40)
	btnToggleHit.MouseButton1Click:Connect(function()
		settings.HitmarkerEnabled = not settings.HitmarkerEnabled
		btnToggleHit.Text = "Toggle Hitmarker: " .. (settings.HitmarkerEnabled and "ON" or "OFF")
	end)

	local btnToggleFOV = createButton("Toggle FOV", 82)
	btnToggleFOV.MouseButton1Click:Connect(function()
		settings.ShowFOV = not settings.ShowFOV
		btnToggleFOV.Text = "Draw FOV: " .. (settings.ShowFOV and "ON" or "OFF")
	end)

	local btnToggleRainbow = createButton("Toggle Rainbow Inner", 124)
	btnToggleRainbow.MouseButton1Click:Connect(function()
		settings.RainbowInner = not settings.RainbowInner
		btnToggleRainbow.Text = "Rainbow Inner: " .. (settings.RainbowInner and "ON" or "OFF")
	end)

	-- spin toggle
	local btnSpinOnHit = createButton("Spin On Hit: " .. (settings.SpinOnHit and "ON" or "OFF"), 166)
	btnSpinOnHit.MouseButton1Click:Connect(function()
		settings.SpinOnHit = not settings.SpinOnHit
		btnSpinOnHit.Text = "Spin On Hit: " .. (settings.SpinOnHit and "ON" or "OFF")
	end)

	-- TextBoxes: Hit Image ID + Preview
	local imgLabel = Instance.new("TextLabel", menu)
	imgLabel.Size = UDim2.new(0,150,0,20)
	imgLabel.Position = UDim2.new(0,180,0,40)
	imgLabel.BackgroundTransparency = 1
	imgLabel.Text = "Hitmarker Image ID"
	imgLabel.Font = Enum.Font.Gotham
	imgLabel.TextSize = 12
	imgLabel.TextColor3 = Color3.fromRGB(255,255,255)

	local hitImageBox = Instance.new("TextBox", menu)
	hitImageBox.Size = UDim2.new(0,110,0,30)
	hitImageBox.Position = UDim2.new(0,180,0,60)
	hitImageBox.PlaceholderText = "Enter numeric ID"
	hitImageBox.Text = tostring(hitmarkerID)
	hitImageBox.ClearTextOnFocus = false
	hitImageBox.Font = Enum.Font.Gotham
	hitImageBox.TextSize = 14
	hitImageBox.BackgroundColor3 = Color3.fromRGB(60,60,60)
	hitImageBox.TextColor3 = Color3.fromRGB(255,255,255)
	Instance.new("UICorner", hitImageBox).CornerRadius = UDim.new(0,6)

	local imgPreview = Instance.new("TextButton", menu)
	imgPreview.Size = UDim2.new(0,60,0,30)
	imgPreview.Position = UDim2.new(0,295,0,60)
	imgPreview.Text = "Preview"
	imgPreview.Font = Enum.Font.Gotham
	imgPreview.TextSize = 14
	imgPreview.BackgroundColor3 = Color3.fromRGB(80,80,80)
	imgPreview.TextColor3 = Color3.fromRGB(255,255,255)
	Instance.new("UICorner", imgPreview).CornerRadius = UDim.new(0,6)

	hitImageBox.FocusLost:Connect(function(enterPressed)
		if enterPressed and hitImageBox.Text ~= "" then
			hitmarkerID = tostring(hitImageBox.Text)
			if hitmarker then hitmarker.Image = "rbxassetid://" .. hitmarkerID end
		end
	end)

	-- Preview: uses the same safe spawn function but only visual (no sound) and short
	imgPreview.MouseButton1Click:Connect(function()
		local id = (hitImageBox.Text ~= "" and hitImageBox.Text) and hitImageBox.Text or hitmarkerID
		if hitmarker then
			-- temporary change ID for preview
			local prevID = hitmarkerID
			hitmarkerID = tostring(id)
			-- spawn visual but do not play sound (to keep preview non-destructive)
			-- call spawnHitmarkerVisual with a flag to suppress sound
			-- we'll implement a small preview wrapper below (spawnPreviewVisual)
			-- ensure spawnPreviewVisual exists (declared later); call via task.defer to avoid nil ordering
			task.defer(function()
				if spawnPreviewVisual then
					spawnPreviewVisual()
				else
					-- fallback safe short preview if spawnPreviewVisual not yet defined
					hitmarker.Image = "rbxassetid://" .. tostring(hitmarkerID)
					hitmarker.Rotation = 0
					hitmarker.Visible = true
					hitmarker.ImageTransparency = 0
					if settings.SpinOnHit then
						local tw = TweenService:Create(hitmarker, TweenInfo.new(0.6, Enum.EasingStyle.Quad), {Rotation = 360, ImageTransparency = 1})
						-- cancel previous
						if currentHitTween and typeof(currentHitTween) == "Tween" then
							pcall(function() currentHitTween:Cancel() end)
						end
						currentHitTween = tw
						tw:Play()
						tw.Completed:Wait()
						if hitmarker then hitmarker.Visible = false; hitmarker.ImageTransparency = 1; hitmarker.Rotation = 0 end
						currentHitTween = nil
					else
						task.delay(0.9, function()
							if hitmarker then hitmarker.Visible = false; hitmarker.ImageTransparency = 1; hitmarker.Rotation = 0 end
						end)
					end
					-- restore previous ID
					hitmarkerID = prevID
					if hitmarker then hitmarker.Image = "rbxassetid://" .. tostring(hitmarkerID) end
				end
			end)
		end
	end)

	-- TextBoxes: Hit Sound ID + Preview
	local sndLabel = Instance.new("TextLabel", menu)
	sndLabel.Size = UDim2.new(0,150,0,20)
	sndLabel.Position = UDim2.new(0,180,0,100)
	sndLabel.BackgroundTransparency = 1
	sndLabel.Text = "Hit Sound ID"
	sndLabel.Font = Enum.Font.Gotham
	sndLabel.TextSize = 12
	sndLabel.TextColor3 = Color3.fromRGB(255,255,255)

	local hitSoundBox = Instance.new("TextBox", menu)
	hitSoundBox.Size = UDim2.new(0,110,0,30)
	hitSoundBox.Position = UDim2.new(0,180,0,120)
	hitSoundBox.PlaceholderText = "Enter numeric ID"
	hitSoundBox.Text = tostring(hitSoundID)
	hitSoundBox.ClearTextOnFocus = false
	hitSoundBox.Font = Enum.Font.Gotham
	hitSoundBox.TextSize = 14
	hitSoundBox.BackgroundColor3 = Color3.fromRGB(60,60,60)
	hitSoundBox.TextColor3 = Color3.fromRGB(255,255,255)
	Instance.new("UICorner", hitSoundBox).CornerRadius = UDim.new(0,6)

	local sndPreview = Instance.new("TextButton", menu)
	sndPreview.Size = UDim2.new(0,60,0,30)
	sndPreview.Position = UDim2.new(0,295,0,120)
	sndPreview.Text = "Preview"
	sndPreview.Font = Enum.Font.Gotham
	sndPreview.TextSize = 14
	sndPreview.BackgroundColor3 = Color3.fromRGB(80,80,80)
	sndPreview.TextColor3 = Color3.fromRGB(255,255,255)
	Instance.new("UICorner", sndPreview).CornerRadius = UDim.new(0,6)

	hitSoundBox.FocusLost:Connect(function(enterPressed)
		if enterPressed and hitSoundBox.Text ~= "" then
			hitSoundID = tostring(hitSoundBox.Text)
			if hitSound then hitSound.SoundId = "rbxassetid://" .. hitSoundID end
		end
	end)

	sndPreview.MouseButton1Click:Connect(function()
		local id = (hitSoundBox.Text ~= "" and hitSoundBox.Text) and hitSoundBox.Text or hitSoundID
		if hitSound then
			local ok, err = pcall(function()
				hitSound.SoundId = "rbxassetid://" .. tostring(id)
				hitSound:Play()
			end)
			if not ok then warn("Failed to play preview sound:", err) end
		end
	end)

	-- hint
	local hint = Instance.new("TextLabel", menu)
	hint.Size = UDim2.new(1,-20,0,30)
	hint.Position = UDim2.new(0,10,0,170 + 140)
	hint.BackgroundTransparency = 1
	hint.Text = "Type ID and press Enter to save. Use Preview to test quickly."
	hint.Font = Enum.Font.Gotham
	hint.TextSize = 12
	hint.TextColor3 = Color3.fromRGB(200,200,200)
end

-- initial setup + respawn handling
setupGUI()
player.CharacterAdded:Connect(function()
	task.wait(0.45)
	setupGUI()
end)

-- gradient animation (shiny near-white rainbow)
local function updateInnerGradient(dt)
	hueOffset = (hueOffset + dt * 0.18) % 1
	local positions = {0,0.17,0.33,0.5,0.67,0.83,1}
	local keypoints = {}
	for i,pos in ipairs(positions) do
		local h = (pos + hueOffset) % 1
		keypoints[i] = ColorSequenceKeypoint.new((i-1)/(#positions-1), Color3.fromHSV(h, 0.28, 1))
	end
	if innerGradient then
		innerGradient.Color = ColorSequence.new(keypoints)
		innerGradient.Rotation = (innerGradient.Rotation + 40 * dt) % 360
	end
end

-- get closest player to cursor within FOV and within 750m
local function getClosestPlayerToCursor()
	local closestPlayer = nil
	local shortestDist = math.huge
	local mousePos = getMousePos()
	for _, plr in pairs(Players:GetPlayers()) do
		if plr ~= player and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") and plr.Character:FindFirstChild("Humanoid") then
			local root = plr.Character.HumanoidRootPart
			local distance3D = (player.Character and player.Character:FindFirstChild("HumanoidRootPart") and (player.Character.HumanoidRootPart.Position - root.Position).Magnitude) or 0
			if distance3D > 750 then continue end
			local screenPos, onScreen = camera:WorldToViewportPoint(root.Position)
			if not onScreen then continue end
			local dist = (Vector2.new(screenPos.X, screenPos.Y) - mousePos).Magnitude
			if dist <= settings.FOVRadius and dist < shortestDist then
				closestPlayer = plr
				shortestDist = dist
			end
		end
	end
	return closestPlayer
end

-- safe spawn preview visual (no sound) - used by Preview button
function spawnPreviewVisual()
	if not hitmarker then return end
	-- temporarily set image to box value if present
	local prevID = hitmarkerID
	-- don't change global unless user pressed Enter; preview should be non-destructive
	local imageToShow = prevID
	-- try to read text box (safe attempt)
	local ok, boxVal = pcall(function()
		-- attempt to find the hitImageBox in the menu (if menu exists)
		for _,c in pairs(menu:GetChildren()) do
			if c:IsA("TextBox") and c.PlaceholderText == "Enter numeric ID" and tostring(c.Text) ~= "" then
				-- heuristically pick the one that currently contains our hitmarkerID or the first textbox
				return c.Text
			end
		end
		return prevID
	end)
	if ok and boxVal and boxVal ~= "" then imageToShow = tostring(boxVal) end

	-- cancel previous tween safely
	if currentHitTween and typeof(currentHitTween) == "Tween" then
		pcall(function() currentHitTween:Cancel() end)
		currentHitTween = nil
	end

	hitmarker.Image = "rbxassetid://" .. tostring(imageToShow)
	hitmarker.Rotation = 0
	hitmarker.Visible = true
	hitmarker.ImageTransparency = 0
	hitmarker.ZIndex = 200

	if settings.SpinOnHit then
		local tw = TweenService:Create(hitmarker, TweenInfo.new(0.65, Enum.EasingStyle.Quad), {Rotation = 360, ImageTransparency = 1})
		currentHitTween = tw
		pcall(function() tw:Play() end)
		-- safe completion handler
		spawn(function()
			tw.Completed:Wait()
			if hitmarker then hitmarker.Visible = false; hitmarker.ImageTransparency = 1; hitmarker.Rotation = 0 end
			currentHitTween = nil
		end)
	else
		-- simple fade
		local tw = TweenService:Create(hitmarker, TweenInfo.new(0.65, Enum.EasingStyle.Quad), {ImageTransparency = 1})
		currentHitTween = tw
		pcall(function() tw:Play() end)
		spawn(function()
			tw.Completed:Wait()
			if hitmarker then hitmarker.Visible = false; hitmarker.ImageTransparency = 1; hitmarker.Rotation = 0 end
			currentHitTween = nil
		end)
	end
end

-- spawn hitmarker visual + sound (respects SpinOnHit) - used by real triggers
local function spawnHitmarkerVisual()
	if not hitmarker then return end

	-- cancel previous tween if any
	if currentHitTween and typeof(currentHitTween) == "Tween" then
		pcall(function() currentHitTween:Cancel() end)
		currentHitTween = nil
	end

	-- apply current image and sound (in case they changed via textbox Enter)
	hitmarker.Image = "rbxassetid://" .. tostring(hitmarkerID)
	if hitSound then hitSound.SoundId = "rbxassetid://" .. tostring(hitSoundID) end

	-- reset state
	hitmarker.Rotation = 0
	hitmarker.Visible = true
	hitmarker.ImageTransparency = 0
	hitmarker.ZIndex = 200

	-- safe play sound
	if hitSound and hitSound.SoundId ~= "" then
		pcall(function() hitSound:Play() end)
	end

	-- spin or fade
	if settings.SpinOnHit then
		local tw = TweenService:Create(hitmarker, TweenInfo.new(0.7, Enum.EasingStyle.Quad), {Rotation = 360, ImageTransparency = 1})
		currentHitTween = tw
		pcall(function() tw:Play() end)
		spawn(function()
			tw.Completed:Wait()
			if hitmarker then hitmarker.Visible = false; hitmarker.ImageTransparency = 1; hitmarker.Rotation = 0 end
			currentHitTween = nil
		end)
	else
		local tw = TweenService:Create(hitmarker, TweenInfo.new(0.7, Enum.EasingStyle.Quad), {ImageTransparency = 1})
		currentHitTween = tw
		pcall(function() tw:Play() end)
		spawn(function()
			tw.Completed:Wait()
			if hitmarker then hitmarker.Visible = false; hitmarker.ImageTransparency = 1; hitmarker.Rotation = 0 end
			currentHitTween = nil
		end)
	end
end

-- CLASSIC: MouseButton1 -> check HP change for up to 2s; ONLY spawn when HP actually dropped
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		local target = getClosestPlayerToCursor()
		if target and target.Character and target.Character:FindFirstChild("Humanoid") then
			local humanoid = target.Character.Humanoid
			local initialHP = humanoid.Health
			-- watch up to 2 seconds for HP drop
			task.spawn(function()
				local start = tick()
				local changed = false
				while tick() - start <= 2 do
					if not humanoid.Parent then break end -- target died/despawned
					if humanoid.Health < initialHP then
						changed = true
						break
					end
					task.wait(0.05)
				end
				if changed then
					spawnHitmarkerVisual()
				else
					print("HP didn't change")
				end
			end)
		end
	end
end)

-- DEBUG: B key -> always show hitmarker image + play sound
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == settings.DebugBind then
		local target = getClosestPlayerToCursor()
		if target and target.Character and target.Character:FindFirstChild("Humanoid") then
			spawnHitmarkerVisual()
		end
	end
end)

-- MAIN UPDATE LOOP (NO automatic spawn on passive HP drop)
RunService.RenderStepped:Connect(function(dt)
	local mousePos = getMousePos()

	-- outer circle follows mouse
	if outerCircle then
		outerCircle.Position = mousePos
		outerCircle.Visible = settings.ShowFOV
		outerCircle.Radius = settings.FOVRadius
	end

	-- inner frame center
	if innerFrame then
		innerFrame.Position = UDim2.new(0, mousePos.X, 0, mousePos.Y)
		innerFrame.Visible = settings.ShowFOV
	end

	-- animate inner gradient
	if settings.RainbowInner and innerGradient then
		updateInnerGradient(dt)
	end

	-- update target name + HP viewer
	local closest = getClosestPlayerToCursor()
	if targetLabel and hpLabel then
		if closest and closest.Character and closest.Character:FindFirstChild("Humanoid") then
			local hum = closest.Character.Humanoid
			targetLabel.Text = closest.Name
			-- position relative to mouse every frame so it follows circle
			targetLabel.Position = UDim2.new(0, mousePos.X, 0, mousePos.Y + settings.FOVRadius + 6)
			hpLabel.Text = "HP: " .. tostring(math.floor(hum.Health))
			hpLabel.Position = UDim2.new(0, mousePos.X, 0, mousePos.Y + settings.FOVRadius + 28)
		else
			targetLabel.Text = ""
			hpLabel.Text = ""
		end
	end

	-- update lastHP bookkeeping but DO NOT auto-spawn hitmarker
	for _, plr in pairs(Players:GetPlayers()) do
		if plr ~= player and plr.Character and plr.Character:FindFirstChild("Humanoid") then
			local humanoid = plr.Character.Humanoid
			if not lastHP[plr] then lastHP[plr] = humanoid.Health end
			lastHP[plr] = humanoid.Health
		end
	end
end)

-- MENU TOGGLE (RightControl)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Enum.KeyCode.RightControl then
		menuOpen = not menuOpen
		if menu then menu.Visible = menuOpen end
	end
end)
