local dim_offset = UDim2.fromOffset 
local dim2 = UDim2.new 
local Camera = workspace.CurrentCamera
local rgb = Color3.fromRGB 
local Players = cloneref(game:GetService("Players"))
local LocalPlayer = Players.LocalPlayer

local Library, Esp, MiscOptions, Options = loadstring(game:HttpGet("https://raw.githubusercontent.com/i77lhm/Libraries/refs/heads/main/Octohook/Library.lua"))()
local Holder = Library:Window({Name = "Michaels Zombies Menu"})

local Window = Holder:Panel({
    Name = "Michaels Zombies Menu", 
    ButtonName = "Michaels Zombies Menu", 
    Size = dim_offset(700, 550), 
    Position = dim2(0, (Camera.ViewportSize.X / 2) - 550/2, 0, (Camera.ViewportSize.Y / 2) - 709/2), -- offset based on sizing 
})

local Tabs = {
    Combat = Window:Tab({Name = "Combat"}),
}

local tab = Tabs.Combat
local col1 = tab:Column({})
local Aiming = col1:Section({Name = "Aiming Utility"})

-- // Aimbot Configuration
local AimingSettings = {
    Enabled = true,
    FOV = 90,
    Sensitivity = 1,
    Highlight = false,
    LockPart = "HumanoidRootPart",
    VisibleCheck = true,
    ToggleMode = false,
    ToggleKey = Enum.KeyCode.E,
    FOVColor = Color3.fromRGB(255, 128, 128),
    ClosestPriority = false,        -- false = closest to crosshair, true = closest to player
    AutoShoot = true,
    AutoShootMode = "Click",        -- "Click" or "Hold"
    ClickInterval = 0.08,
    MaxClickBurst = nil
}

-- // Services
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer
local ZombiesFolder = workspace:WaitForChild("Ignore"):WaitForChild("Zombies")

-- // Drawing FOV Circle
local FOVring = Drawing.new("Circle")
FOVring.Visible = true
FOVring.Thickness = 1
FOVring.Transparency = 0.8
FOVring.Color = AimingSettings.FOVColor
FOVring.Position = Camera.ViewportSize / 2
FOVring.Radius = AimingSettings.FOV

-- // Variables
local currentTarget = nil
local toggleState = false
local debounce = false
local autoShooting = false
local clickTask = nil

-- // Safe mouse press/release wrappers
local function safeMousePress()
	pcall(function()
		if typeof(mouse1press) == "function" then
			mouse1press()
		elseif typeof(mouse1_down) == "function" then
			mouse1_down()
		end
	end)
end

local function safeMouseRelease()
	pcall(function()
		if typeof(mouse1release) == "function" then
			mouse1release()
		elseif typeof(mouse1_up) == "function" then
			mouse1_up()
		end
	end)
end

-- // Visibility check
local function isVisible(targetPart)
	if not AimingSettings.VisibleCheck then return true end
	if not targetPart or not targetPart.Parent then return false end
	local origin = Camera.CFrame.Position
	local direction = targetPart.Position - origin
	local distance = direction.Magnitude
	if distance <= 0 then return true end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Blacklist
	params.FilterDescendantsInstances = { LocalPlayer.Character, Camera }

	local result = workspace:Raycast(origin, direction.Unit * distance, params)
	if not result then return true end
	local hitInst = result.Instance
	return hitInst and hitInst:IsDescendantOf(targetPart.Parent)
end

-- // Highlight helpers
local function highlightTarget(model)
	if not AimingSettings.Highlight or not model then return end
	if not model:FindFirstChildOfClass("Highlight") then
		local hl = Instance.new("Highlight")
		hl.Adornee = model
		hl.FillColor = Color3.fromRGB(255, 128, 128)
		hl.OutlineColor = Color3.fromRGB(255, 0, 0)
		hl.Parent = model
	end
end

local function removeHighlight(model)
	if AimingSettings.Highlight and model then
		local hl = model:FindFirstChildOfClass("Highlight")
		if hl then hl:Destroy() end
	end
end

-- // Target finding functions
local function getClosestZombie(cframe)
	local screenCenter = Camera.ViewportSize / 2
	local closest, closestMag = nil, math.huge
	for _, zombie in ipairs(ZombiesFolder:GetChildren()) do
		local targetPart = zombie:FindFirstChild(AimingSettings.LockPart)
		if targetPart then
			local screenPoint, onScreen = Camera:WorldToViewportPoint(targetPart.Position)
			if onScreen and isVisible(targetPart) then
				local dist = (Vector2.new(screenPoint.X, screenPoint.Y) - screenCenter).Magnitude
				if dist < AimingSettings.FOV and dist < closestMag then
					closest = zombie
					closestMag = dist
				end
			end
		end
	end
	return closest
end

local function getClosestZombieToPlayer()
	local playerChar = LocalPlayer.Character
	if not playerChar or not playerChar:FindFirstChild("HumanoidRootPart") then return nil end
	local playerPos = playerChar.HumanoidRootPart.Position
	local closest, closestDist = nil, math.huge
	for _, zombie in ipairs(ZombiesFolder:GetChildren()) do
		local targetPart = zombie:FindFirstChild(AimingSettings.LockPart)
		if targetPart then
			local distance = (targetPart.Position - playerPos).Magnitude
			if distance < closestDist and isVisible(targetPart) then
				closest = zombie
				closestDist = distance
			end
		end
	end
	return closest
end

-- // Toggle logic
local function handleToggle()
	if debounce then return end
	debounce = true
	toggleState = not toggleState
	task.wait(0.3)
	debounce = false
end

-- // AutoShoot management
local function stopAutoShooting()
	if clickTask and type(clickTask) == "thread" then
		autoShooting = false
		clickTask = nil
	end
	if autoShooting then
		safeMouseRelease()
		autoShooting = false
	end
end

local function getHumanoidFromModel(model)
	if not model then return nil end
	return model:FindFirstChildOfClass("Humanoid")
end

local function startAutoShootLoop(targetModel)
	if clickTask or not targetModel then return end

	local humanoid = getHumanoidFromModel(targetModel)
	local function isTargetAliveAndValid()
		if not targetModel or not targetModel.Parent then return false end
		local lockPart = targetModel:FindFirstChild(AimingSettings.LockPart)
		if not lockPart then return false end
		if not isVisible(lockPart) then return false end
		if humanoid and humanoid.Health and humanoid.Health <= 0 then return false end
		if not AimingSettings.AutoShoot then return false end
		if AimingSettings.ToggleMode then
			if not toggleState then return false end
		else
			if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then return false end
		end
		return true
	end

	if AimingSettings.AutoShootMode == "Hold" then
		autoShooting = true
		safeMousePress()
		clickTask = coroutine.create(function()
			while isTargetAliveAndValid() do task.wait(0.05) end
			safeMouseRelease()
			autoShooting = false
			clickTask = nil
		end)
		coroutine.resume(clickTask)
	else
		autoShooting = true
		clickTask = coroutine.create(function()
			while isTargetAliveAndValid() do
				local burst = AimingSettings.MaxClickBurst or math.huge
				local count = 0
				while count < burst and isTargetAliveAndValid() do
					safeMousePress()
					task.wait(math.clamp(AimingSettings.ClickInterval * 0.25, 0.01, 0.05))
					safeMouseRelease()
					count += 1
					task.wait(AimingSettings.ClickInterval)
				end
				task.wait(0)
			end
			autoShooting = false
			clickTask = nil
		end)
		coroutine.resume(clickTask)
	end
end

-- // Update FOV ring
local function updateFOVRing()
	FOVring.Radius = AimingSettings.FOV
	FOVring.Color = AimingSettings.FOVColor
	FOVring.Position = Camera.ViewportSize / 2
end

-- // Main loop
RunService.RenderStepped:Connect(function()
	if not AimingSettings.Enabled then
		stopAutoShooting()
		return
	end

	updateFOVRing()

	if AimingSettings.ToggleMode then
		if UserInputService:IsKeyDown(AimingSettings.ToggleKey) then
			handleToggle()
		end
	else
		toggleState = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	end

	if toggleState then
		if not currentTarget or not currentTarget:FindFirstChild(AimingSettings.LockPart) then
			if currentTarget then removeHighlight(currentTarget) end
			if AimingSettings.ClosestPriority then
				currentTarget = getClosestZombieToPlayer()
			else
				currentTarget = getClosestZombie(Camera.CFrame)
			end
			highlightTarget(currentTarget)
		end

		if currentTarget and currentTarget:FindFirstChild(AimingSettings.LockPart) then
			local targetPart = currentTarget[AimingSettings.LockPart]
			if isVisible(targetPart) then
				Camera.CFrame = Camera.CFrame:Lerp(
					CFrame.new(Camera.CFrame.Position, targetPart.Position),
					AimingSettings.Sensitivity
				)
				FOVring.Color = Color3.fromRGB(0, 255, 0)
			else
				FOVring.Color = AimingSettings.FOVColor
			end
		else
			FOVring.Color = AimingSettings.FOVColor
		end

		if AimingSettings.AutoShoot and AimingSettings.VisibleCheck then
			if currentTarget and currentTarget:FindFirstChild(AimingSettings.LockPart)
				and isVisible(currentTarget[AimingSettings.LockPart]) then
				if not clickTask then
					startAutoShootLoop(currentTarget)
				end
			else
				stopAutoShooting()
			end
		else
			stopAutoShooting()
		end
	else
		if currentTarget then removeHighlight(currentTarget) end
		currentTarget = nil
		FOVring.Color = AimingSettings.FOVColor
		stopAutoShooting()
	end
end)

-- // UI Integration
Aiming:Toggle({
	Name = "Enabled",
	Flag = "aim_enabled",
	Default = true,
	Callback = function(val)
		AimingSettings.Enabled = val
		if not val then
			disableAutoShoot()
		end
	end
})

Aiming:Toggle({
	Name = "Highlight Target",
	Flag = "aim_highlight",
	Default = false,
	Callback = function(val)
		AimingSettings.Highlight = val
	end
})

Aiming:Dropdown({
	Name = "Lock Part",
	Options = {"Head", "HumanoidRootPart"},
	Default = "HumanoidRootPart",
	Callback = function(val)
		AimingSettings.LockPart = val
	end
})

Aiming:Toggle({
	Name = "Visible Check",
	Flag = "aim_visible",
	Default = true,
	Callback = function(val)
		AimingSettings.VisibleCheck = val
		-- If VisibleCheck turned off while AutoShoot is on -> disable AutoShoot and notify
		if not val and AimingSettings.AutoShoot then
			if typeof(Library) == "table" and typeof(Library.Notification) == "function" then
				pcall(function() Library:Notification({Name = "Please turn Visible Check on.", Lifetime = 5}) end)
			end
			disableAutoShoot()
		end
	end
})

Aiming:Toggle({
	Name = "Toggle Mode",
	Flag = "aim_toggle",
	Default = false,
	Callback = function(val)
		AimingSettings.ToggleMode = val
	end
})
:Keybind({
	Name = "Aim Key",
	Mode = "Toggle",
	Key = Enum.KeyCode.E,
	Active = true,
	Callback = function(val)
		AimingSettings.ToggleKey = val
	end
})

Aiming:Slider({
	Name = "FOV Size",
	Suffix = "px",
	Flag = "aim_fov",
	Min = 0,
	Max = 1000,
	Default = AimingSettings.FOV,
	Callback = function(val)
		AimingSettings.FOV = val
		updateFOVRing()
	end
})

Aiming:Slider({
	Name = "Sensitivity",
	Suffix = "",
	Flag = "aim_sensitivity",
	Min = 0.001,
	Max = 1,
	Increment = 1,
	Default = AimingSettings.Sensitivity,
	Callback = function(val)
		AimingSettings.Sensitivity = val
	end
})

Aiming:Toggle({
	Name = "Show FOV Circle",
	Flag = "aim_showfov",
	Default = true,
	Callback = function(val)
		FOVring.Visible = val
	end
})
:Colorpicker({
	Color = AimingSettings.FOVColor,
	Alpha = 1,
	Callback = function(col)
		AimingSettings.FOVColor = col
		FOVring.Color = col
	end
})

Aiming:Toggle({
    Name = "Closest to LocalPlayer [PRIORITY]",
    Flag = "aim_closestpriority",
    Default = false,
    Callback = function(val)
        AimingSettings.ClosestPriority = val
    end
})

-- // Auto Shoot UI toggle
Aiming:Toggle({
	Name = "Auto Shoot",
	Flag = "aim_autoshoot",
	Default = false,
	Callback = function(val)
		-- require VisibleCheck to be ON
		if val and not AimingSettings.VisibleCheck then
			-- show notification and do not enable
			if typeof(Library) == "table" and typeof(Library.Notification) == "function" then
				pcall(function() Library:Notification({Name = "Please turn Visible Check on.", Lifetime = 5}) end)
			end
			AimingSettings.AutoShoot = false
			return
		end

		AimingSettings.AutoShoot = val
		-- if disabling, make sure we release mouse
		if not val then
			if autoShooting then
				safeMouseRelease()
				autoShooting = false
			end
		end
	end
})


local col3 = tab:Column({})
local Visuals = col3:Section({Name = "Visualization"})

local visualizeEnabled = false
local visualizeMode = "default"
local refreshInterval = 2
local displayNames = false
local displayDistance = 100
_G.color_chams = _G.color_chams or Color3.fromRGB(0, 255, 120)
_G.cham_priority = _G.cham_priority or {"zombies"}

Visuals:Toggle({
    Name = "Enable Cham Visualization",
    Flag = "enablechams",
    Default = false,
    Callback = function(on) visualizeEnabled = on end
})
:Colorpicker({
    Color = _G.color_chams,
    Alpha = 1,
    Callback = function(col) _G.color_chams = col end
})

Visuals:Dropdown({
    Name = "Cham Priority",
    Options = {"zombies"},
    Default = "zombies",
    Multi = true,
    Callback = function(mode) _G.cham_priority = mode end
})

Visuals:Dropdown({
    Name = "Cham Style",
    Options = {"default", "cheat"},
    Default = "default",
    Callback = function(mode) visualizeMode = mode end
})

Visuals:Slider({
    Name = "Refresh Interval",
    Min = 0.1,
    Max = 10,
    Decimal = 1,
    Default = 2,
    Callback = function(value) refreshInterval = value end
})

Visuals:Toggle({
    Name = "Display Names",
    Default = false,
    Callback = function(on) displayNames = on end
})

Visuals:Slider({
    Name = "Display Distance (studs)",
    Min = 10,
    Max = 1000,
    Default = 100,
    Callback = function(val) displayDistance = val end
})

local folders = {
    zombies = workspace.Ignore:WaitForChild("Zombies", 5)
}

local ChamFolder = Instance.new("Folder")
ChamFolder.Name = "ChamVisuals"
ChamFolder.Parent = game.CoreGui

local Highlights, Labels = {}, {}

local function applyCham(obj)
    if Highlights[obj] then return end
    local h = Instance.new("Highlight")
    h.Adornee = obj
    h.Parent = ChamFolder
    Highlights[obj] = h
    if displayNames and obj:IsA("Model") then
        local head = obj:FindFirstChildWhichIsA("BasePart") or obj:FindFirstChild("HumanoidRootPart")
        if head then
            local gui = Instance.new("BillboardGui")
            gui.Size = UDim2.new(0, 200, 0, 50)
            gui.AlwaysOnTop = true
            gui.Name = "ChamLabel"
            gui.MaxDistance = displayDistance
            gui.Adornee = head
            local txt = Instance.new("TextLabel", gui)
            txt.Size = UDim2.new(1, 0, 1, 0)
            txt.BackgroundTransparency = 1
            txt.TextScaled = true
            txt.TextColor3 = _G.color_chams
            txt.Text = obj.Name
            gui.Parent = ChamFolder
            Labels[obj] = gui
        end
    end
end

local function removeCham(obj)
    if Highlights[obj] then Highlights[obj]:Destroy() Highlights[obj] = nil end
    if Labels[obj] then Labels[obj]:Destroy() Labels[obj] = nil end
end

local function refreshChams()
    if not visualizeEnabled then
        for m in pairs(Highlights) do removeCham(m) end
        return
    end
    for m in pairs(Highlights) do
        if not m.Parent then removeCham(m) end
    end
    local chamList = {}
    if type(_G.cham_priority) == "table" then
        for k, v in pairs(_G.cham_priority) do
            if type(k) == "string" and v then
                table.insert(chamList, k)
            elseif type(v) == "string" then
                table.insert(chamList, v)
            end
        end
    else
        chamList = {"zombies"}
    end
    for _, cat in ipairs(chamList) do
        local folder = folders[cat]
        if folder then
            for _, obj in ipairs(folder:GetChildren()) do
                if obj:IsA("Model") or obj:IsA("BasePart") then
                    applyCham(obj)
                end
            end
        end
    end
    for obj, h in pairs(Highlights) do
        if h and h.Parent then
            h.FillColor = _G.color_chams
            if visualizeMode == "cheat" then
                h.FillTransparency = 0.3
                h.OutlineTransparency = 0
                h.OutlineColor = Color3.fromRGB(255,255,255)
            else
                h.FillTransparency = 0.7
                h.OutlineTransparency = 0.3
                h.OutlineColor = Color3.fromRGB(0,0,0)
            end
        end
    end
end

task.spawn(function()
    while task.wait(refreshInterval) do refreshChams() end
end)

Visuals:Toggle({
    Name = "Day Time",
    Default = false,
    Callback = function(on)
        if on then
            game.Lighting.ClockTime = 14
            game.Lighting.Brightness = 2
            game.Lighting.OutdoorAmbient = Color3.fromRGB(255, 255, 255)
            game.Lighting.Ambient = Color3.fromRGB(200, 200, 200)
        end
    end
})

Visuals:Toggle({
    Name = "Night Time",
    Default = false,
    Callback = function(on)
        if on then
            game.Lighting.ClockTime = 0
            game.Lighting.Brightness = 1
            game.Lighting.OutdoorAmbient = Color3.fromRGB(60, 60, 80)
            game.Lighting.Ambient = Color3.fromRGB(40, 40, 60)
        end
    end
})

local ambientEnabled = false

Visuals:Toggle({
    Name = "Enable Ambient Modification",
    Flag = "enableambient",
    Default = false,
    Callback = function(on)
        ambientEnabled = on
        if not on then
        end
    end
})
:Colorpicker({
    Color = _G.color_chams,
    Alpha = 1,
    Callback = function(col)
        if ambientEnabled then
            game.Lighting.Ambient = col
        end
    end
})


--// === CONFIG ===
local Camera = workspace.CurrentCamera
local RunService = game:GetService("RunService")
local Zombies = workspace.Ignore:WaitForChild("Zombies", 5)

_G.color_bounding_box = _G.color_bounding_box or Color3.fromRGB(255, 255, 255)
_G.color_skeleton = _G.color_skeleton or Color3.fromRGB(0, 255, 0)

local renderBoundingBox = false
local renderHealthBar = false
local renderSkeleton = false
local enableOutlines = false

--// === VISUAL TOGGLES ===
Visuals:Toggle({
    Name = "Render Bounding Box [Zombie]",
    Default = false,
    Callback = function(on) renderBoundingBox = on end
})
:Colorpicker({
    Color = _G.color_bounding_box,
    Alpha = 1,
    Callback = function(col) _G.color_bounding_box = col end
})

Visuals:Toggle({
    Name = "Render Health Bar [Zombie]",
    Default = false,
    Callback = function(on) renderHealthBar = on end
})

Visuals:Toggle({
    Name = "Render Skeleton [Zombie]",
    Default = false,
    Callback = function(on) renderSkeleton = on end
})
:Colorpicker({
    Color = _G.color_skeleton,
    Alpha = 1,
    Callback = function(col) _G.color_skeleton = col end
})

Visuals:Toggle({
    Name = "Enable Outlines",
    Default = false,
    Callback = function(on) enableOutlines = on end
})

--// === CACHES ===
local DrawCache = {}
local function newDrawing(type, props)
    local d = Drawing.new(type)
    for k, v in pairs(props) do d[k] = v end
    return d
end

local function clearCacheFor(model)
    local cache = DrawCache[model]
    if not cache then return end
    for _, obj in pairs(cache) do
        if typeof(obj) == "table" then
            for _, l in pairs(obj) do if l.Remove then l:Remove() end end
        elseif obj.Remove then
            obj:Remove()
        end
    end
    DrawCache[model] = nil
end

local function ensureCache(model)
    if DrawCache[model] then return DrawCache[model] end
    local cache = {
        box = newDrawing("Square", {Filled = false, Thickness = 1, Visible = false}),
        boxOutline = newDrawing("Square", {Filled = false, Thickness = 3, Visible = false, Color = Color3.new(0,0,0)}),
        barOutline = newDrawing("Square", {Filled = true, Visible = false}),
        barFill = newDrawing("Square", {Filled = true, Visible = false}),
        skeleton = {},
        skeletonOutline = {}
    }
    DrawCache[model] = cache
    return cache
end

--// === FAST BOX CORNER CALC ===
local function getCorners(model)
    local min, max = Vector3.new(9e9,9e9,9e9), Vector3.new(-9e9,-9e9,-9e9)
    for _, part in ipairs(model:GetChildren()) do
        if part:IsA("BasePart") then
            local cf, sz = part.CFrame, part.Size
            for x = -1,1,2 do
                for y = -1,1,2 do
                    for z = -1,1,2 do
                        local world = cf:PointToWorldSpace(Vector3.new(sz.X*x/2, sz.Y*y/2, sz.Z*z/2))
                        min = Vector3.new(math.min(min.X,world.X), math.min(min.Y,world.Y), math.min(min.Z,world.Z))
                        max = Vector3.new(math.max(max.X,world.X), math.max(max.Y,world.Y), math.max(max.Z,world.Z))
                    end
                end
            end
        end
    end
    local points, visible = {}, 0
    for _, pos in ipairs({
        Vector3.new(min.X,min.Y,min.Z), Vector3.new(max.X,max.Y,max.Z),
        Vector3.new(min.X,max.Y,max.Z), Vector3.new(max.X,min.Y,min.Z)
    }) do
        local v, on = Camera:WorldToViewportPoint(pos)
        if on and v.Z > 0 then visible += 1 end
        points[#points+1] = {vec=v, on=on}
    end
    return points, visible
end

--// === MAIN LOOP ===
RunService.RenderStepped:Connect(function()
    if not (renderBoundingBox or renderHealthBar or renderSkeleton) then
        for _, cache in pairs(DrawCache) do
            for _, obj in pairs(cache) do
                if typeof(obj) == "table" then for _, l in pairs(obj) do l.Visible = false end
                elseif obj.Visible ~= nil then obj.Visible = false end
            end
        end
        return
    end

    for _, z in ipairs(Zombies:GetChildren()) do
        if not z:IsA("Model") then continue end
        local hum = z:FindFirstChildOfClass("Humanoid")
        local hrp = z:FindFirstChild("HumanoidRootPart")
        if not (hum and hrp) or hum.Health <= 0 then clearCacheFor(z) continue end

        local screenPos, onScreen = Camera:WorldToViewportPoint(hrp.Position)
        if not (onScreen and screenPos.Z > 0) then clearCacheFor(z) continue end

        local cache = ensureCache(z)
        local pts, vis = getCorners(z)
        if vis == 0 then clearCacheFor(z) continue end

        local minX, minY, maxX, maxY = 9e9,9e9,-9e9,-9e9
        for _, p in ipairs(pts) do
            if p.on then
                minX, minY = math.min(minX,p.vec.X), math.min(minY,p.vec.Y)
                maxX, maxY = math.max(maxX,p.vec.X), math.max(maxY,p.vec.Y)
            end
        end
        local x, y, w, h = minX, minY, maxX-minX, maxY-minY

        -- Box
        if renderBoundingBox then
            if enableOutlines then
                cache.boxOutline.Position = Vector2.new(x, y)
                cache.boxOutline.Size = Vector2.new(w, h)
                cache.boxOutline.Visible = true
            else
                cache.boxOutline.Visible = false
            end
            cache.box.Position = Vector2.new(x, y)
            cache.box.Size = Vector2.new(w, h)
            cache.box.Color = _G.color_bounding_box
            cache.box.Visible = true
        else
            cache.box.Visible = false
            cache.boxOutline.Visible = false
        end

        -- HP bar
        if renderHealthBar then
            local hp = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
            cache.barOutline.Color = Color3.new(0,0,0)
            cache.barOutline.Size = Vector2.new(4, h)
            cache.barOutline.Position = Vector2.new(x - 6, y)
            cache.barOutline.Visible = enableOutlines
            cache.barFill.Color = Color3.fromRGB(255*(1-hp), 255*hp, 0)
            cache.barFill.Size = Vector2.new(2, h * hp)
            cache.barFill.Position = Vector2.new(x - 5, y + (h - h * hp))
            cache.barFill.Visible = true
        else
            cache.barOutline.Visible = false
            cache.barFill.Visible = false
        end

        -- Skeleton
        if renderSkeleton then
            local bones = {
                {z:FindFirstChild("Head"), z:FindFirstChild("UpperTorso") or z:FindFirstChild("Torso")},
                {z:FindFirstChild("UpperTorso") or z:FindFirstChild("Torso"), z:FindFirstChild("LowerTorso")},
                {z:FindFirstChild("UpperTorso") or z:FindFirstChild("Torso"), z:FindFirstChild("LeftUpperArm")},
                {z:FindFirstChild("UpperTorso") or z:FindFirstChild("Torso"), z:FindFirstChild("RightUpperArm")},
                {z:FindFirstChild("LowerTorso"), z:FindFirstChild("LeftUpperLeg")},
                {z:FindFirstChild("LowerTorso"), z:FindFirstChild("RightUpperLeg")}
            }
            for i, pair in ipairs(bones) do
                local p1, p2 = pair[1], pair[2]
                if p1 and p2 then
                    local a, aOn = Camera:WorldToViewportPoint(p1.Position)
                    local b, bOn = Camera:WorldToViewportPoint(p2.Position)
                    if aOn and bOn and a.Z > 0 and b.Z > 0 then
                        if enableOutlines then
                            cache.skeletonOutline[i] = cache.skeletonOutline[i] or newDrawing("Line", {Thickness = 3, Color = Color3.new(0,0,0)})
                            local ol = cache.skeletonOutline[i]
                            ol.From, ol.To, ol.Visible = Vector2.new(a.X,a.Y), Vector2.new(b.X,b.Y), true
                        elseif cache.skeletonOutline[i] then
                            cache.skeletonOutline[i].Visible = false
                        end
                        cache.skeleton[i] = cache.skeleton[i] or newDrawing("Line", {Thickness = 1})
                        local l = cache.skeleton[i]
                        l.From, l.To, l.Color, l.Visible = Vector2.new(a.X,a.Y), Vector2.new(b.X,b.Y), _G.color_skeleton, true
                    else
                        if cache.skeleton[i] then cache.skeleton[i].Visible = false end
                        if cache.skeletonOutline[i] then cache.skeletonOutline[i].Visible = false end
                    end
                end
            end
        else
            for _, l in pairs(cache.skeleton) do l.Visible = false end
            for _, l in pairs(cache.skeletonOutline) do l.Visible = false end
        end
    end

    for m in pairs(DrawCache) do
        if not m.Parent then clearCacheFor(m) end
    end
end)

 local col2 = tab:Column({})

    local misc = col2:Section({Name = "Misc"})

local platform

misc:Button({
    Name = "Platform ⚠️",
    Tooltip = {
        Title = "<font color = '#FFFF00'>WARNING!!</font>",
        Text = "[DETECTED] This creates a transparent platform 10 studs above you. Press again to remove it.",
        Width = 220,
    },
    Callback = function()
        local player = game.Players.LocalPlayer
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")

        if not root then
            warn("HumanoidRootPart not found.")
            return
        end

        if platform and platform.Parent then
            platform:Destroy()
            platform = nil
            return
        end

        platform = Instance.new("Part")
        platform.Name = "ShootThroughPlatform"
        platform.Size = Vector3.new(20, 1, 20)
        platform.Anchored = true
        platform.CanCollide = true
        platform.CanQuery = true
        platform.CanTouch = true
        platform.Transparency = 0.8 
        platform.Material = Enum.Material.ForceField
        platform.Position = root.Position + Vector3.new(0, 10, 0)
        platform.Parent = workspace
    end
})

local player = game.Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local humanoid = character:WaitForChild("Humanoid")

local defHip = humanoid.HipHeight

misc:Slider({
    Name = "HipHeight",
    Suffix = "",
    Flag = "hipheight",
    Min = 0,
    Max = 50,
    Default = defHip,
    Callback = function(val)
        humanoid.HipHeight = val
    end
})

misc:Button({
    Name = "Reset HipHeight",
    Callback = function()
        humanoid.HipHeight = defHip
    end
})

local player = game.Players.LocalPlayer
local userInputService = game:GetService("UserInputService")
local zombiesFolder = workspace:WaitForChild("Ignore"):WaitForChild("Zombies")

local teleportEnabled = false
local teleportPosition = nil

task.spawn(function()
	while true do
		if teleportEnabled and teleportPosition then
			for _, zombie in pairs(zombiesFolder:GetChildren()) do
				if zombie:IsA("Model") and zombie:FindFirstChild("HumanoidRootPart") then
					zombie:MoveTo(teleportPosition)
				end
			end
		end
		task.wait(0.02)
	end
end)

misc:Toggle({Name = "Zombie TP"})
	:Keybind({
		Name = "",
		Mode = "Toggle",
		Key = Enum.KeyCode.F,
		Active = true,
		Callback = function(active)
			local mouse = player:GetMouse()
			if active then
				local hit = mouse.Hit
				if hit then
					teleportPosition = hit.Position
					teleportEnabled = true
				end
			else
				teleportEnabled = false
			end
		end
	})


Floating = false
local function randomString()
    local str = ""
    for i = 1, 10 do
        str = str .. string.char(math.random(97, 122))
    end
    return str
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local IYMouse = Players.LocalPlayer:GetMouse()
local speaker = Players.LocalPlayer
local Floating = false

local function randomString()
    local str = ""
    for i = 1, 10 do
        str = str .. string.char(math.random(97, 122))
    end
    return str
end

local function getRoot(char)
    return char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso")
end

local floatName = randomString()

misc:Toggle({
    Name = "Float",
    Flag = "float_enabled",
    Default = false,
    Callback = function(on)
        local pchar = speaker.Character
        if on then
            if Floating then return end
            Floating = true
            if not pchar or pchar:FindFirstChild(floatName) then return end
            task.spawn(function()
                local Float = Instance.new("Part")
                Float.Name = floatName
                Float.Parent = pchar
                Float.Transparency = 1
                Float.Size = Vector3.new(2, 0.2, 1.5)
                Float.Anchored = true
                local FloatValue = -3.1
                Float.CFrame = getRoot(pchar).CFrame * CFrame.new(0, FloatValue, 0)
                Library:Notification({Name = "Float Enabled (Q = down & E = up)", Lifetime = 5})
                qUp = IYMouse.KeyUp:Connect(function(KEY)
                    if KEY == "q" then
                        FloatValue = FloatValue + 0.5
                    end
                end)
                eUp = IYMouse.KeyUp:Connect(function(KEY)
                    if KEY == "e" then
                        FloatValue = FloatValue - 1.5
                    end
                end)
                qDown = IYMouse.KeyDown:Connect(function(KEY)
                    if KEY == "q" then
                        FloatValue = FloatValue - 0.5
                    end
                end)
                eDown = IYMouse.KeyDown:Connect(function(KEY)
                    if KEY == "e" then
                        FloatValue = FloatValue + 1.5
                    end
                end)
                local function Cleanup()
                    Floating = false
                    if Float then Float:Destroy() end
                    if qUp then qUp:Disconnect() end
                    if eUp then eUp:Disconnect() end
                    if qDown then qDown:Disconnect() end
                    if eDown then eDown:Disconnect() end
                    if floatDied then floatDied:Disconnect() end
                    if FloatingFunc then FloatingFunc:Disconnect() end
                end
                floatDied = pchar:FindFirstChildOfClass("Humanoid").Died:Connect(Cleanup)
                local function FloatPadLoop()
                    if pchar and pchar:FindFirstChild(floatName) and getRoot(pchar) then
                        Float.CFrame = getRoot(pchar).CFrame * CFrame.new(0, FloatValue, 0)
                    else
                        Cleanup()
                    end
                end
                FloatingFunc = RunService.Heartbeat:Connect(FloatPadLoop)
            end)
        else
            if not Floating then return end
            Floating = false
            local pchar = speaker.Character
            Library:Notification({Name = "Float Disabled", Lifetime = 5})
            if pchar and pchar:FindFirstChild(floatName) then
                pchar:FindFirstChild(floatName):Destroy()
            end
            if FloatingFunc then FloatingFunc:Disconnect() end
            if qUp then qUp:Disconnect() end
            if eUp then eUp:Disconnect() end
            if qDown then qDown:Disconnect() end
            if eDown then eDown:Disconnect() end
            if floatDied then floatDied:Disconnect() end
        end
    end
})

Tabs.Settings = Window:Tab({Name = "Settings"})
Library:Configs(Holder, Tabs.Settings)

    task.spawn(function()
        while task.wait(1) do
            if not Holder.Items.Holder.Visible then 
                continue
            end 

            Holder.ChangeMenuTitle(string.format("%s - universal vers. - %s", Holder.Name, os.date("%b. %d %Y, %X")))
        end 
    end)

    Holder.ChangeMenuTitle(string.format("%s - universal vers. - %s", Holder.Name, os.date("%b. %d %Y, %X")))
-- 
