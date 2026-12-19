-- BozoHub standalone: UI propia (sin sp4m), ESP (Players+NPCs), Silent Aim universal, FOV/Hitchance
-- Roblox Lua (executor) — Drawing, hookfunction, getgenv, debug/dbg

local Players   = game:GetService("Players")
local RunService= game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local UIS       = game:GetService("UserInputService")
local CoreGui   = game:GetService("CoreGui")
local RS        = game:GetService("ReplicatedStorage")
local Camera    = Workspace.CurrentCamera
local LP        = Players.LocalPlayer

-- ============================================================
-- STATE
-- ============================================================
local State = {
    ESP = {
        Enabled = true, Boxes = true, Names = true, HealthBar = true, Tracers = false,
        TeamCheck = false, NPCs = true, MaxDistance = 1200,
        Color = Color3.fromRGB(255, 255, 255),
    },
    Aim = {
        Enabled = true,
        TeamCheck = true,
        WallCheck = true,
        HeadOnly = true,
        FOV = 60,
        FOVColor = Color3.fromRGB(0, 255, 180),
        ShowFOV = true,
        Hitchance = 75,
        MaxDistance = 1200,
        Keybind = Enum.KeyCode.E,
        HoldToAim = true,
    },
}

-- ============================================================
-- SILENT AIM (Operation_One + universal)
-- ============================================================
local Silent = {
    _enabled = false, _mode = "silent", _teamCheck = true, _visibleCheck = true,
    _targetMode = "head_only", _fovRadius = 60, _fovRadiusSq = 3600,
    _showFovCircle = true, _hitchance = 75, _hookInstalled = false,
    _fovCircle = nil, _fovStroke = nil, _fovGui = nil,
    _hookStrategy = nil, _originalCFrameNew = nil,
    _gunModule = nil, _originalSendShootUtil = nil,
}

local function isAlive(model)
    local hum = model:FindFirstChildOfClass("Humanoid")
    return hum ~= nil and hum.Health > 0
end

local function getAimPart(model)
    local part = model:FindFirstChild("Head")
    if part and part:IsA("BasePart") then return part end
    return model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Torso")
end

local function hasLOS(fromPos, targetPart)
    if not Silent._visibleCheck then return true end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { Camera, LP.Character, targetPart.Parent }
    if targetPart.Parent and targetPart.Parent.Parent == Workspace then
        table.insert(params.FilterDescendantsInstances, targetPart.Parent)
    end
    local hit = Workspace:Raycast(fromPos, targetPart.Position - fromPos, params)
    return hit == nil or hit.Instance == targetPart
        or (hit.Instance and hit.Instance:IsDescendantOf(targetPart.Parent))
end

local function getTargets()
    local list = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP and plr.Character and isAlive(plr.Character) then
            if not (Silent._teamCheck and plr.Team and LP.Team and plr.Team == LP.Team) then
                list[#list + 1] = plr.Character
            end
        end
    end
    if State.ESP.NPCs then
        for _, model in ipairs(Workspace:GetChildren()) do
            if model:IsA("Model") and Players:GetPlayerFromCharacter(model) == nil and isAlive(model) then
                list[#list + 1] = model
            end
        end
    end
    return list
end

local function getClosestTargetToCenter()
    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    local camPos = Camera.CFrame.Position
    local best, bestDist = nil, math.huge
    for _, model in ipairs(getTargets()) do
        local part = getAimPart(model)
        if part then
            local screen, onScreen = Camera:WorldToViewportPoint(part.Position)
            if onScreen and screen.Z > 0 then
                local sp = Vector2.new(screen.X, screen.Y)
                local d = (sp - center).Magnitude
                if d <= Silent._fovRadius and d < bestDist then
                    local wd = (part.Position - camPos).Magnitude
                    if wd <= State.Aim.MaxDistance then
                        if not Silent._visibleCheck or hasLOS(camPos, part) then
                            best = { part = part, screen = sp, dist = d, model = model }
                            bestDist = d
                        end
                    end
                end
            end
        end
    end
    return best
end

local function shouldAimNow()
    if not Silent._enabled then return false end
    if State.Aim.HoldToAim and State.Aim.Keybind then
        if not UIS:IsKeyDown(State.Aim.Keybind) then return false end
    end
    return true
end

local function passHitchance()
    return math.random(1, 100) <= Silent._hitchance
end

local function getDebugApi()
    if type(dbg) == "table" then return dbg end
    if type(debug) == "table" then return debug end
    return nil
end

local function installSilentHook()
    if Silent._hookInstalled then return true end
    local selfRef = Silent

    -- Hook específico Operation_One
    local okDelta, errDelta = pcall(function()
        local GunModule = require(RS.Modules.Items.Item.Gun)
        selfRef._gunModule = GunModule
        local dbgApi = getDebugApi()
        if not dbgApi or type(dbgApi.getupvalue) ~= "function" or type(dbgApi.setupvalue) ~= "function" then
            error("dbg no disponible")
        end
        if type(GunModule.send_shoot) ~= "function" then error("send_shoot no disponible") end
        local RealUtil = dbgApi.getupvalue(GunModule.send_shoot, 1)
        if type(RealUtil) ~= "table" or type(RealUtil.validate_position) ~= "function" then
            error("validate_position no disponible")
        end
        local getStackFn = dbgApi.getstack
        local setStackFn = dbgApi.setstack
        if type(getStackFn) ~= "function" or type(setStackFn) ~= "function" then
            error("getstack/setstack no disponible")
        end
        selfRef._hookStrategy = "delta"
        selfRef._originalSendShootUtil = RealUtil
        local hooked = function(origin, target, rayParams)
            if selfRef._enabled and shouldAimNow() and passHitchance() then
                local best = getClosestTargetToCenter()
                if best then
                    local shotCF = getStackFn(2, 3)
                    if typeof(shotCF) == "CFrame" then
                        setStackFn(2, 5, CFrame.lookAt(shotCF.Position, best.part.Position))
                    end
                end
            end
            return RealUtil.validate_position(origin, target, rayParams)
        end
        local fakeUtil = setmetatable({}, {
            __index = function(t, k)
                if k == "validate_position" then return hooked end
                return RealUtil[k]
            end,
        })
        dbgApi.setupvalue(GunModule.send_shoot, 1, fakeUtil)
    end)
    if okDelta then Silent._hookInstalled = true; return true end

    -- Hook universal CFrame.new con stack inspection
    local hookfn = getgenv().hookfunction or hookfunction
    local clonefn = getgenv().clonefunction or clonefunction or function(f) return f end
    local closure = getgenv().newcclosure or newcclosure or function(f) return f end
    if type(hookfn) ~= "function" then
        return false, "hookfunction no disponible: " .. tostring(errDelta)
    end
    local oldCF = clonefn(CFrame.new)
    selfRef._hookStrategy = "stack"
    selfRef._originalCFrameNew = oldCF
    local okStack, errStack = pcall(function()
        hookfn(CFrame.new, closure(function(...)
            if not selfRef._enabled or selfRef._mode ~= "silent" or not shouldAimNow() or not passHitchance() then
                return oldCF(...)
            end
            local dbgApi = getDebugApi()
            local getStackFn = (dbgApi and dbgApi.getstack) or getstack
            local setStackFn = (dbgApi and dbgApi.setstack) or setstack
            local infoFn = dbgApi and dbgApi.info
            if type(getStackFn) ~= "function" or type(setStackFn) ~= "function" then
                return oldCF(...)
            end
            local shotLevel
            for lvl = 2, 5 do
                local name = infoFn and infoFn(lvl, "n")
                if name then
                    local n = tostring(name):lower()
                    if n:find("shoot", 1, true) or n:find("fire", 1, true)
                        or n:find("attack", 1, true) or n:find("bullet", 1, true) then
                        shotLevel = lvl; break
                    end
                end
            end
            if shotLevel then
                local target = getClosestTargetToCenter()
                if target then
                    local origin = getStackFn(shotLevel, 3)
                    if origin and origin.Position then
                        pcall(setStackFn, shotLevel, 5, CFrame.lookAt(origin.Position, target.part.Position))
                    end
                end
            end
            return oldCF(...)
        end))
    end)
    if not okStack then
        selfRef._originalCFrameNew = nil
        return false, "stack: " .. tostring(errStack) .. " | delta: " .. tostring(errDelta)
    end
    Silent._hookInstalled = true
    return true
end

-- FOV circle con Drawing (más simple que UICircle)
local fovDrawing = Drawing.new("Circle")
fovDrawing.Visible = false
fovDrawing.Filled = false
fovDrawing.NumSides = 64
fovDrawing.Thickness = 1.5
fovDrawing.Color = State.Aim.FOVColor

-- ============================================================
-- ESP
-- ============================================================
local espCache = {}
local function makeEspDrawings()
    local box = Drawing.new("Square"); box.Thickness = 1.5; box.Filled = false
    local tracer = Drawing.new("Line"); tracer.Thickness = 1
    local nameTag = Drawing.new("Text"); nameTag.Size = 13; nameTag.Center = true; nameTag.Outline = true
    local hpBar = Drawing.new("Line"); hpBar.Thickness = 2
    return { box = box, tracer = tracer, name = nameTag, hp = hpBar }
end
local function hideEsp(d)
    d.box.Visible = false; d.tracer.Visible = false
    d.name.Visible = false; d.hp.Visible = false
end
local function drawOne(model, displayName)
    local d = espCache[model]
    if not d then d = makeEspDrawings(); espCache[model] = d end
    local hum = model:FindFirstChildOfClass("Humanoid")
    local root = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Head")
    if not (State.ESP.Enabled and root and hum and hum.Health > 0) then hideEsp(d); return end
    local dist = (root.Position - Camera.CFrame.Position).Magnitude
    if dist > State.ESP.MaxDistance then hideEsp(d); return end
    local pos, onScreen = Camera:WorldToViewportPoint(root.Position)
    if not onScreen or pos.Z <= 0 then hideEsp(d); return end
    local vp = Camera.ViewportSize
    local scale = 1 / (pos.Z * math.tan(math.rad(Camera.FieldOfView * 0.5)) * 2) * vp.Y
    local w = math.clamp(scale * 3.5, 14, 300)
    local h = math.clamp(scale * 5.5, 22, 450)
    local x, y = pos.X - w * 0.5, pos.Y - h * 0.5
    d.box.Visible = State.ESP.Boxes
    d.box.Color = State.ESP.Color
    d.box.Position = Vector2.new(x, y)
    d.box.Size = Vector2.new(w, h)
    d.name.Visible = State.ESP.Names
    d.name.Color = State.ESP.Color
    d.name.Text = string.format("%s [%.0fm]", displayName, dist)
    d.name.Position = Vector2.new(pos.X, y - 16)
    local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
    d.hp.Visible = State.ESP.HealthBar
    d.hp.Color = Color3.fromRGB(255 * (1 - pct), 255 * pct, 0)
    d.hp.From = Vector2.new(x - 5, y + h)
    d.hp.To = Vector2.new(x - 5, y + h - h * pct)
    d.tracer.Visible = State.ESP.Tracers
    d.tracer.Color = State.ESP.Color
    d.tracer.From = Vector2.new(vp.X * 0.5, vp.Y)
    d.tracer.To = Vector2.new(pos.X, y + h)
end

RunService.RenderStepped:Connect(function()
    local seen = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP and plr.Character and isAlive(plr.Character) then
            if not (State.ESP.TeamCheck and plr.Team and LP.Team and plr.Team == LP.Team) then
                seen[plr.Character] = true
                drawOne(plr.Character, plr.Name)
            end
        end
    end
    if State.ESP.NPCs then
        for _, model in ipairs(Workspace:GetChildren()) do
            if model:IsA("Model") and Players:GetPlayerFromCharacter(model) == nil and isAlive(model) then
                seen[model] = true
                drawOne(model, "[NPC] " .. model.Name)
            end
        end
    end
    for m, d in pairs(espCache) do
        if not seen[m] then hideEsp(d) end
    end
    local vp = Camera.ViewportSize
    fovDrawing.Visible = State.Aim.Enabled and State.Aim.ShowFOV
    fovDrawing.Position = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    fovDrawing.Radius = State.Aim.FOV
    fovDrawing.Color = State.Aim.FOVColor
end)

-- ============================================================
-- UI PROPIA (sin sp4m)
-- ============================================================
local function buildUI()
    if getgenv().BozoHubGui then
        pcall(function() getgenv().BozoHubGui:Destroy() end)
    end
    local gui = Instance.new("ScreenGui")
    gui.Name = "BozoHubUI"
    gui.ResetOnSpawn = false
    gui.Parent = (gethui and gethui()) or CoreGui
    getgenv().BozoHubGui = gui

    local main = Instance.new("Frame")
    main.Size = UDim2.new(0, 360, 0, 460)
    main.Position = UDim2.new(0.5, -180, 0.5, -230)
    main.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
    main.BorderSizePixel = 0
    main.Active = true
    main.Draggable = true
    main.Parent = gui
    Instance.new("UICorner", main).CornerRadius = UDim.new(0, 8)

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 0, 32)
    title.BackgroundTransparency = 1
    title.Text = "BozoHub"
    title.TextColor3 = Color3.fromRGB(255, 140, 0)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 16
    title.Parent = main

    local function makeToggle(parent, text, default, callback, y)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, -24, 0, 26)
        btn.Position = UDim2.new(0, 12, 0, y)
        btn.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
        btn.BorderSizePixel = 0
        btn.Text = text .. ": " .. (default and "ON" or "OFF")
        btn.TextColor3 = Color3.fromRGB(200, 200, 200)
        btn.Font = Enum.Font.Gotham
        btn.TextSize = 13
        btn.TextXAlignment = Enum.TextXAlignment.Left
        btn.Parent = parent
        local state = default
        btn.MouseButton1Click:Connect(function()
            state = not state
            btn.Text = text .. ": " .. (state and "ON" or "OFF")
            btn.BackgroundColor3 = state and Color3.fromRGB(90, 50, 10) or Color3.fromRGB(40, 40, 48)
            callback(state)
        end)
        if default then btn.BackgroundColor3 = Color3.fromRGB(90, 50, 10) end
        return btn
    end

    local function makeSlider(parent, text, minV, maxV, default, callback, y)
        local holder = Instance.new("Frame")
        holder.Size = UDim2.new(1, -24, 0, 34)
        holder.Position = UDim2.new(0, 12, 0, y)
        holder.BackgroundTransparency = 1
        holder.Parent = parent

        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, 0, 0, 14)
        label.BackgroundTransparency = 1
        label.Text = text .. ": " .. tostring(default)
        label.TextColor3 = Color3.fromRGB(200, 200, 200)
        label.Font = Enum.Font.Gotham
        label.TextSize = 12
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.Parent = holder

        local track = Instance.new("Frame")
        track.Size = UDim2.new(1, 0, 0, 10)
        track.Position = UDim2.new(0, 0, 0, 18)
        track.BackgroundColor3 = Color3.fromRGB(45, 45, 52)
        track.BorderSizePixel = 0
        track.Parent = holder

        local fill = Instance.new("Frame")
        fill.Size = UDim2.new((default - minV) / (maxV - minV), 0, 1, 0)
        fill.BackgroundColor3 = Color3.fromRGB(255, 128, 0)
        fill.BorderSizePixel = 0
        fill.Parent = track

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, 0, 1, 0)
        btn.BackgroundTransparency = 1
        btn.Text = ""
        btn.Parent = track

        local dragging = false
        local function setVal(v)
            v = math.clamp(v, minV, maxV)
            fill.Size = UDim2.new((v - minV) / (maxV - minV), 0, 1, 0)
            label.Text = text .. ": " .. tostring(math.floor(v * 10 + 0.5) / 10)
            callback(v)
        end
        btn.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                dragging = true
            end
        end)
        btn.InputEnded:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
        UIS.InputChanged:Connect(function(i)
            if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
                local pct = math.clamp((i.Position.X - btn.AbsolutePosition.X) / btn.AbsoluteSize.X, 0, 1)
                setVal(minV + pct * (maxV - minV))
            end
        end)
        setVal(default)
        return holder
    end

    local function makeColor(parent, text, default, callback, y)
        local holder = Instance.new("Frame")
        holder.Size = UDim2.new(1, -24, 0, 64)
        holder.Position = UDim2.new(0, 12, 0, y)
        holder.BackgroundTransparency = 1
        holder.Parent = parent

        local preview = Instance.new("Frame")
        preview.Size = UDim2.new(1, 0, 0, 12)
        preview.BackgroundColor3 = default
        preview.BorderSizePixel = 0
        preview.Parent = holder

        local c = { R = default.R * 255, G = default.G * 255, B = default.B * 255 }
        local function apply()
            local col = Color3.fromRGB(c.R, c.G, c.B)
            preview.BackgroundColor3 = col
            callback(col)
        end
        makeSlider(holder, text .. " R", 0, 255, c.R, function(v) c.R = v; apply() end, 14)
        makeSlider(holder, text .. " G", 0, 255, c.G, function(v) c.G = v; apply() end, 34)
        makeSlider(holder, text .. " B", 0, 255, c.B, function(v) c.B = v; apply() end, 54)
        return holder
    end

    local y = 40
    makeToggle(main, "ESP Enabled", true, function(v) State.ESP.Enabled = v end, y); y = y + 30
    makeToggle(main, "ESP Boxes", true, function(v) State.ESP.Boxes = v end, y); y = y + 30
    makeToggle(main, "ESP Names", true, function(v) State.ESP.Names = v end, y); y = y + 30
    makeToggle(main, "ESP HealthBar", true, function(v) State.ESP.HealthBar = v end, y); y = y + 30
    makeToggle(main, "ESP Tracers", false, function(v) State.ESP.Tracers = v end, y); y = y + 30
    makeToggle(main, "ESP NPCs", true, function(v) State.ESP.NPCs = v end, y); y = y + 30
    makeSlider(main, "ESP Max Distance", 100, 3000, 1200, function(v) State.ESP.MaxDistance = v end, y); y = y + 36
    makeColor(main, "ESP Color", Color3.fromRGB(255, 255, 255), function(c) State.ESP.Color = c end, y); y = y + 70
    makeToggle(main, "Silent Aim", true, function(v)
        State.Aim.Enabled = v
        Silent._enabled = v
    end, y); y = y + 30
    makeToggle(main, "Wall Check", true, function(v) Silent._visibleCheck = v end, y); y = y + 30
    makeToggle(main, "Team Check", true, function(v) Silent._teamCheck = v end, y); y = y + 30
    makeToggle(main, "Hold To Aim (E)", true, function(v) State.Aim.HoldToAim = v end, y); y = y + 30
    makeSlider(main, "FOV Radius", 10, 400, 60, function(v)
        State.Aim.FOV = v; Silent._fovRadius = v; Silent._fovRadiusSq = v * v
    end, y); y = y + 36
    makeSlider(main, "Hitchance %", 0, 100, 75, function(v)
        State.Aim.Hitchance = v; Silent._hitchance = v
    end, y); y = y + 36
    makeSlider(main, "Aim Max Distance", 100, 3000, 1200, function(v) State.Aim.MaxDistance = v end, y); y = y + 36
    makeColor(main, "FOV Color", Color3.fromRGB(0, 255, 180), function(c)
        State.Aim.FOVColor = c; fovDrawing.Color = c
    end, y)

    return gui
end

buildUI()

-- ============================================================
-- INIT
-- ============================================================
Silent._enabled = State.Aim.Enabled
Silent._teamCheck = State.Aim.TeamCheck
Silent._visibleCheck = State.Aim.WallCheck
Silent._fovRadius = State.Aim.FOV
Silent._fovRadiusSq = State.Aim.FOV ^ 2
Silent._hitchance = State.Aim.Hitchance

local hookOk, hookErr = installSilentHook()
if not hookOk then
    warn("[BozoHub] Silent hook falló: " .. tostring(hookErr))
end

UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.Insert or input.KeyCode == Enum.KeyCode.RightShift then
        getgenv().BozoHubGui.Enabled = not getgenv().BozoHubGui.Enabled
    end
end)

getgenv().BozoHub = { State = State, Silent = Silent }
