-- BozoHub FINAL — UI propia, sin sp4m, ESP+NPCs, Silent Aim, FOV, Hitchance
-- Pegar en archivo vacío. NO mezclar con sampleui_1.txt.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local RS = game:GetService("ReplicatedStorage")
local Camera = Workspace.CurrentCamera
local LP = Players.LocalPlayer

local State = {
    ESP = { Enabled=true, Boxes=true, Names=true, HealthBar=true, Tracers=false,
            TeamCheck=false, NPCs=true, MaxDistance=1200, Color=Color3.fromRGB(255,255,255) },
    Aim = { Enabled=true, TeamCheck=true, WallCheck=true, HeadOnly=true,
            FOV=60, FOVColor=Color3.fromRGB(0,255,180), ShowFOV=true,
            Hitchance=75, MaxDistance=1200, Keybind=Enum.KeyCode.E, HoldToAim=true },
}

local Silent = { _enabled=false, _mode="silent", _teamCheck=true, _visibleCheck=true,
    _targetMode="head_only", _fovRadius=60, _fovRadiusSq=3600,
    _showFovCircle=true, _hitchance=75, _hookInstalled=false,
    _hookStrategy=nil, _originalCFrameNew=nil, _gunModule=nil, _originalSendShootUtil=nil }

local function isAlive(m)
    local h = m:FindFirstChildOfClass("Humanoid")
    return h ~= nil and h.Health > 0
end
local function getAimPart(m)
    local p = m:FindFirstChild("Head")
    if p and p:IsA("BasePart") then return p end
    return m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Torso")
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
local function getClosestTarget()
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
        local getStackFn, setStackFn = dbgApi.getstack, dbgApi.setstack
        if type(getStackFn) ~= "function" or type(setStackFn) ~= "function" then
            error("getstack/setstack no disponible")
        end
        selfRef._hookStrategy = "delta"
        selfRef._originalSendShootUtil = RealUtil
        local hooked = function(origin, target, rayParams)
            if selfRef._enabled and shouldAimNow() and passHitchance() then
                local best = getClosestTarget()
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
                    if n:find("shoot",1,true) or n:find("fire",1,true)
                        or n:find("attack",1,true) or n:find("bullet",1,true) then
                        shotLevel = lvl; break
                    end
                end
            end
            if shotLevel then
                local target = getClosestTarget()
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

local fovDrawing = Drawing.new("Circle")
fovDrawing.Visible = false
fovDrawing.Filled = false
fovDrawing.NumSides = 64
fovDrawing.Thickness = 1.5
fovDrawing.Color = State.Aim.FOVColor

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

-- ============ UI ============
if getgenv().BozoHubGui then pcall(function() getgenv().BozoHubGui:Destroy() end) end
local gui = Instance.new("ScreenGui")
gui.Name = "BozoHubUI"
gui.ResetOnSpawn = false
gui.Parent = (gethui and gethui()) or CoreGui
getgenv().BozoHubGui = gui

local main = Instance.new("Frame")
main.Size = UDim2.new(0, 360, 0, 520)
main.Position = UDim2.new(0.5, -180, 0.5, -260)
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

local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, -8, 1, -40)
scroll.Position = UDim2.new(0, 4, 0, 36)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 3
scroll.CanvasSize = UDim2.new(0, 0, 0, 900)
scroll.Parent = main

local yPos = 0
local function addToggle(text, default, cb)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -8, 0, 24)
    b.Position = UDim2.new(0, 4, 0, yPos)
    b.BackgroundColor3 = default and Color3.fromRGB(90,50,10) or Color3.fromRGB(40,40,48)
    b.BorderSizePixel = 0
    b.Text = text .. ": " .. (default and "ON" or "OFF")
    b.TextColor3 = Color3.fromRGB(210,210,210)
    b.Font = Enum.Font.Gotham
    b.TextSize = 13
    b.TextXAlignment = Enum.TextXAlignment.Left
    b.Parent = scroll
    local s = default
    b.MouseButton1Click:Connect(function()
        s = not s
        b.Text = text .. ": " .. (s and "ON" or "OFF")
        b.BackgroundColor3 = s and Color3.fromRGB(90,50,10) or Color3.fromRGB(40,40,48)
        cb(s)
    end)
    yPos = yPos + 28
end
local function addSlider(text, minV, maxV, default, cb)
    local h = Instance.new("Frame")
    h.Size = UDim2.new(1, -8, 0, 34)
    h.Position = UDim2.new(0, 4, 0, yPos)
    h.BackgroundTransparency = 1
    h.Parent = scroll
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, 14)
    lbl.BackgroundTransparency = 1
    lbl.Text = text .. ": " .. tostring(default)
    lbl.TextColor3 = Color3.fromRGB(210,210,210)
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = h
    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, 0, 0, 10)
    track.Position = UDim2.new(0, 0, 0, 18)
    track.BackgroundColor3 = Color3.fromRGB(45,45,52)
    track.BorderSizePixel = 0
    track.Parent = h
    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((default-minV)/(maxV-minV), 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(255,128,0)
    fill.BorderSizePixel = 0
    fill.Parent = track
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1,0,1,0)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.Parent = track
    local dragging = false
    local function setVal(v)
        v = math.clamp(v, minV, maxV)
        fill.Size = UDim2.new((v-minV)/(maxV-minV), 0, 1, 0)
        lbl.Text = text .. ": " .. tostring(math.floor(v*10+0.5)/10)
        cb(v)
    end
    btn.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = true end
    end)
    btn.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local pct = math.clamp((i.Position.X - btn.AbsolutePosition.X) / btn.AbsoluteSize.X, 0, 1)
            setVal(minV + pct*(maxV-minV))
        end
    end)
    setVal(default)
    yPos = yPos + 38
end
local function addColor(text, default, cb)
    local h = Instance.new("Frame")
    h.Size = UDim2.new(1, -8, 0, 70)
    h.Position = UDim2.new(0, 4, 0, yPos)
    h.BackgroundTransparency = 1
    h.Parent = scroll
    local prev = Instance.new("Frame")
    prev.Size = UDim2.new(1, 0, 0, 12)
    prev.BackgroundColor3 = default
    prev.BorderSizePixel = 0
    prev.Parent = h
    local c = { R = default.R*255, G = default.G*255, B = default.B*255 }
    local function apply()
        local col = Color3.fromRGB(c.R, c.G, c.B)
        prev.BackgroundColor3 = col
        cb(col)
    end
    local function subSlider(nm, key, yy)
        local sh = Instance.new("Frame")
        sh.Size = UDim2.new(1, 0, 0, 16)
        sh.Position = UDim2.new(0, 0, 0, yy)
        sh.BackgroundTransparency = 1
        sh.Parent = h
        local tr = Instance.new("Frame")
        tr.Size = UDim2.new(1, 0, 0, 8)
        tr.Position = UDim2.new(0, 0, 0, 6)
        tr.BackgroundColor3 = Color3.fromRGB(45,45,52)
        tr.BorderSizePixel = 0
        tr.Parent = sh
        local fl = Instance.new("Frame")
        fl.Size = UDim2.new(c[key]/255, 0, 1, 0)
        fl.BackgroundColor3 = Color3.fromRGB(255,128,0)
        fl.BorderSizePixel = 0
        fl.Parent = tr
        local bt = Instance.new("TextButton")
        bt.Size = UDim2.new(1,0,1,0)
        bt.BackgroundTransparency = 1
        bt.Text = ""
        bt.Parent = tr
        local dr = false
        bt.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dr = true end
        end)
        bt.InputEnded:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dr = false end
        end)
        UIS.InputChanged:Connect(function(i)
            if dr and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
                local pct = math.clamp((i.Position.X - bt.AbsolutePosition.X) / bt.AbsoluteSize.X, 0, 1)
                c[key] = pct * 255
                fl.Size = UDim2.new(pct, 0, 1, 0)
                apply()
            end
        end)
    end
    subSlider("R", "R", 14)
    subSlider("G", "G", 30)
    subSlider("B", "B", 46)
    yPos = yPos + 74
end

addToggle("ESP Enabled", true, function(v) State.ESP.Enabled = v end)
addToggle("ESP Boxes", true, function(v) State.ESP.Boxes = v end)
addToggle("ESP Names", true, function(v) State.ESP.Names = v end)
addToggle("ESP HealthBar", true, function(v) State.ESP.HealthBar = v end)
addToggle("ESP Tracers", false, function(v) State.ESP.Tracers = v end)
addToggle("ESP NPCs", true, function(v) State.ESP.NPCs = v end)
addToggle("ESP TeamCheck", false, function(v) State.ESP.TeamCheck = v end)
addSlider("ESP Max Distance", 100, 3000, 1200, function(v) State.ESP.MaxDistance = v end)
addColor("ESP Color", Color3.fromRGB(255,255,255), function(c) State.ESP.Color = c end)
addToggle("Silent Aim", true, function(v) State.Aim.Enabled = v; Silent._enabled = v end)
addToggle("Wall Check", true, function(v) Silent._visibleCheck = v end)
addToggle("Team Check", true, function(v) Silent._teamCheck = v end)
addToggle("Hold To Aim (E)", true, function(v) State.Aim.HoldToAim = v end)
addToggle("Show FOV", true, function(v) State.Aim.ShowFOV = v end)
addSlider("FOV Radius", 10, 400, 60, function(v)
    State.Aim.FOV = v; Silent._fovRadius = v; Silent._fovRadiusSq = v*v
end)
addSlider("Hitchance %", 0, 100, 75, function(v)
    State.Aim.Hitchance = v; Silent._hitchance = v
end)
addSlider("Aim Max Distance", 100, 3000, 1200, function(v) State.Aim.MaxDistance = v end)
addColor("FOV Color", Color3.fromRGB(0,255,180), function(c)
    State.Aim.FOVColor = c; fovDrawing.Color = c
end)

scroll.CanvasSize = UDim2.new(0, 0, 0, yPos + 10)

Silent._enabled = State.Aim.Enabled
Silent._teamCheck = State.Aim.TeamCheck
Silent._visibleCheck = State.Aim.WallCheck
Silent._fovRadius = State.Aim.FOV
Silent._fovRadiusSq = State.Aim.FOV ^ 2
Silent._hitchance = State.Aim.Hitchance

local hookOk, hookErr = installSilentHook()
if not hookOk then warn("[BozoHub] Silent hook falló: " .. tostring(hookErr)) end

UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.Insert or input.KeyCode == Enum.KeyCode.RightShift then
        getgenv().BozoHubGui.Enabled = not getgenv().BozoHubGui.Enabled
    end
end)

getgenv().BozoHub = { State = State, Silent = Silent }
