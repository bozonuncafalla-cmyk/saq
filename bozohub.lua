-- BozoHub v3 — Universal ESP + Silent Aim / Aimlock / MouseMove
-- Keybind de menú configurable · Todo apagado por defecto · NPCs · FOV · Hitchance · Smoothness
-- Requiere: Drawing, hookfunction (opcional), getgenv, debug/dbg, mousemoverel (opcional)

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace  = game:GetService("Workspace")
local UIS        = game:GetService("UserInputService")
local CoreGui    = game:GetService("CoreGui")
local RS         = game:GetService("ReplicatedStorage")
local Tween      = game:GetService("TweenService")
local Camera     = Workspace.CurrentCamera
local LP         = Players.LocalPlayer

-- ============================================================
-- STATE — TODO APAGADO POR DEFECTO
-- ============================================================
local State = {
    MenuKey = Enum.KeyCode.RightShift,
    ESP = {
        Enabled = false, Boxes = false, Names = false, HealthBar = false, Tracers = false,
        TeamCheck = false, NPCs = false, MaxDistance = 1200,
        Color = Color3.fromRGB(255, 255, 255),
    },
    Aim = {
        Enabled = false,
        Mode = "Silent",                 -- "Silent" | "Aimlock" | "MouseMove"
        TeamCheck = true,
        WallCheck = true,
        HeadOnly = true,
        IncludeNPCs = false,
        FOV = 80,
        FOVColor = Color3.fromRGB(0, 255, 180),
        ShowFOV = true,
        Hitchance = 75,
        Smoothness = 6,
        MaxDistance = 1200,
        Keybind = Enum.KeyCode.E,
        HoldToAim = true,
        TriggerButton = "MouseButton1",  -- "MouseButton1" | "Always"
    },
}

local Silent = {
    _enabled = false, _mode = "silent", _teamCheck = true, _visibleCheck = true,
    _targetMode = "head_only", _fovRadius = 80, _fovRadiusSq = 6400,
    _showFovCircle = true, _hitchance = 75, _smoothness = 6,
    _hookInstalled = false, _hookStrategy = nil,
    _originalCFrameNew = nil, _gunModule = nil, _originalSendShootUtil = nil,
}

-- ============================================================
-- HELPERS
-- ============================================================
local function isAlive(m)
    local h = m:FindFirstChildOfClass("Humanoid")
    return h ~= nil and h.Health > 0
end

local function getAimPart(m)
    if Silent._targetMode == "head_only" then
        local h = m:FindFirstChild("Head")
        if h and h:IsA("BasePart") then return h end
    end
    return m:FindFirstChild("Head")
        or m:FindFirstChild("HumanoidRootPart")
        or m:FindFirstChild("Torso")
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
    if State.Aim.IncludeNPCs then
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
                            best = { part = part, screen = sp, dist = d, model = model, worldPos = part.Position }
                            bestDist = d
                        end
                    end
                end
            end
        end
    end
    return best
end

local function isTriggerActive()
    if State.Aim.TriggerButton == "Always" then return true end
    return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
end

local function shouldAimNow()
    if not Silent._enabled then return false end
    if State.Aim.HoldToAim and State.Aim.Keybind then
        if not UIS:IsKeyDown(State.Aim.Keybind) then return false end
    end
    if State.Aim.TriggerButton ~= "Always" and not isTriggerActive() then return false end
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

-- ============================================================
-- HOOKS
-- ============================================================
local function tryOperationOneHook()
    local ok, err = pcall(function()
        local GunModule = require(RS.Modules.Items.Item.Gun)
        Silent._gunModule = GunModule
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
        Silent._hookStrategy = "operation_one"
        Silent._originalSendShootUtil = RealUtil
        local hooked = function(origin, target, rayParams)
            if Silent._enabled and Silent._mode == "silent" and shouldAimNow() and passHitchance() then
                local best = getClosestTarget()
                if best then
                    local shotCF = getStackFn(2, 3)
                    if typeof(shotCF) == "CFrame" then
                        setStackFn(2, 5, CFrame.lookAt(shotCF.Position, best.worldPos))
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
    if not ok then
        Silent._gunModule = nil
        Silent._originalSendShootUtil = nil
        return false, tostring(err)
    end
    return true, "operation_one"
end

local function tryStackHook()
    local hookfn = getgenv().hookfunction or hookfunction
    local clonefn = getgenv().clonefunction or clonefunction or function(f) return f end
    local closure = getgenv().newcclosure or newcclosure or function(f) return f end
    if type(hookfn) ~= "function" then return false, "hookfunction no disponible" end
    local oldCF = clonefn(CFrame.new)
    Silent._originalCFrameNew = oldCF
    local ok, err = pcall(function()
        hookfn(CFrame.new, closure(function(...)
            if not Silent._enabled or Silent._mode ~= "silent" then return oldCF(...) end
            if not shouldAimNow() or not passHitchance() then return oldCF(...) end
            local dbgApi = getDebugApi()
            local getStackFn = (dbgApi and dbgApi.getstack) or getstack
            local setStackFn = (dbgApi and dbgApi.setstack) or setstack
            local infoFn = dbgApi and dbgApi.info
            if type(getStackFn) ~= "function" or type(setStackFn) ~= "function" then return oldCF(...) end
            local shotLevel
            for lvl = 2, 6 do
                local name = infoFn and infoFn(lvl, "n")
                if name then
                    local n = tostring(name):lower()
                    if n:find("shoot", 1, true) or n:find("fire", 1, true)
                        or n:find("attack", 1, true) or n:find("bullet", 1, true)
                        or n:find("gun", 1, true) or n:find("weapon", 1, true) then
                        shotLevel = lvl; break
                    end
                end
            end
            if shotLevel then
                local target = getClosestTarget()
                if target then
                    local origin = getStackFn(shotLevel, 3)
                    if origin and origin.Position then
                        pcall(setStackFn, shotLevel, 5, CFrame.lookAt(origin.Position, target.worldPos))
                    end
                end
            end
            return oldCF(...)
        end))
    end)
    if not ok then
        Silent._originalCFrameNew = nil
        return false, tostring(err)
    end
    return true, "stack"
end

local function installHooks()
    if Silent._hookInstalled then return true end
    local ok1, r1 = tryOperationOneHook()
    if ok1 then
        Silent._hookInstalled = true
        Silent._hookStrategy = "operation_one"
        return true
    end
    local ok2, r2 = tryStackHook()
    if ok2 then
        Silent._hookInstalled = true
        Silent._hookStrategy = "stack"
        return true
    end
    Silent._hookInstalled = false
    return false, "op1: " .. tostring(r1) .. " | stack: " .. tostring(r2)
end

-- ============================================================
-- AIMLOCK / MOUSEMOVE
-- ============================================================
local function applyAimlock(target, dt)
    if not target then return end
    local camCF = Camera.CFrame
    local desired = CFrame.lookAt(camCF.Position, target.worldPos)
    local alpha = Silent._smoothness <= 1 and 1 or math.clamp(dt * (Silent._smoothness * 10), 0, 1)
    Camera.CFrame = camCF:Lerp(desired, alpha)
end

local function applyMouseMove(target, dt)
    if not target then return end
    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    local delta = target.screen - center
    local alpha = Silent._smoothness <= 1 and 1 or math.clamp(dt * (Silent._smoothness * 10), 0, 1)
    if type(mousemoverel) == "function" then
        pcall(mousemoverel, delta.X * alpha, delta.Y * alpha)
    end
end

-- ============================================================
-- FOV DRAWING
-- ============================================================
local fovCircle = Drawing.new("Circle")
fovCircle.Visible = false
fovCircle.Filled = false
fovCircle.NumSides = 64
fovCircle.Thickness = 1.5
fovCircle.Color = State.Aim.FOVColor

local fovDot = Drawing.new("Circle")
fovDot.Visible = false
fovDot.Filled = true
fovDot.NumSides = 12
fovDot.Thickness = 0
fovDot.Radius = 2
fovDot.Color = Color3.fromRGB(255, 255, 255)

-- ============================================================
-- ESP
-- ============================================================
local espCache = {}
local function makeEspDrawings()
    local box = Drawing.new("Square"); box.Thickness = 1.5; box.Filled = false
    local tracer = Drawing.new("Line"); tracer.Thickness = 1
    local nameTag = Drawing.new("Text"); nameTag.Size = 13; nameTag.Center = true; nameTag.Outline = true
    local hpBar = Drawing.new("Line"); hpBar.Thickness = 2
    local hpBack = Drawing.new("Line"); hpBack.Thickness = 2; hpBack.Color = Color3.fromRGB(20, 20, 20)
    return { box = box, tracer = tracer, name = nameTag, hp = hpBar, hpBack = hpBack }
end
local function hideEsp(d)
    d.box.Visible = false; d.tracer.Visible = false
    d.name.Visible = false; d.hp.Visible = false; d.hpBack.Visible = false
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
    d.name.Text = string.format("%s  [%.0fm]", displayName, dist)
    d.name.Position = Vector2.new(pos.X, y - 16)
    local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
    d.hpBack.Visible = State.ESP.HealthBar
    d.hpBack.From = Vector2.new(x - 6, y)
    d.hpBack.To = Vector2.new(x - 6, y + h)
    d.hp.Visible = State.ESP.HealthBar
    d.hp.Color = Color3.fromRGB(255 * (1 - pct), 255 * pct, 0)
    d.hp.From = Vector2.new(x - 6, y + h)
    d.hp.To = Vector2.new(x - 6, y + h - h * pct)
    d.tracer.Visible = State.ESP.Tracers
    d.tracer.Color = State.ESP.Color
    d.tracer.From = Vector2.new(vp.X * 0.5, vp.Y)
    d.tracer.To = Vector2.new(pos.X, y + h)
end

-- ============================================================
-- LOOP PRINCIPAL
-- ============================================================
RunService.RenderStepped:Connect(function(dt)
    -- ESP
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

    -- FOV
    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    fovCircle.Visible = State.Aim.Enabled and State.Aim.ShowFOV
    fovCircle.Position = center
    fovCircle.Radius = State.Aim.FOV
    fovCircle.Color = State.Aim.FOVColor
    fovDot.Visible = fovCircle.Visible
    fovDot.Position = center

    -- Aim (Aimlock / MouseMove corren por frame; Silent es por hook)
    if State.Aim.Enabled and Silent._mode ~= "silent" and shouldAimNow() then
        if passHitchance() then
            local target = getClosestTarget()
            if target then
                if Silent._mode == "aimlock" then
                    applyAimlock(target, dt)
                elseif Silent._mode == "mousemove" then
                    applyMouseMove(target, dt)
                end
            end
        end
    end
end)

-- ============================================================
-- UI
-- ============================================================
local ACCENT = Color3.fromRGB(255, 140, 0)
local BG     = Color3.fromRGB(16, 16, 20)
local PANEL  = Color3.fromRGB(24, 24, 30)
local ROW    = Color3.fromRGB(32, 32, 40)
local TXT    = Color3.fromRGB(215, 215, 220)
local SUBTXT = Color3.fromRGB(140, 140, 150)

local function corner(inst, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 6)
    c.Parent = inst
    return c
end

if getgenv().BozoHubGui then pcall(function() getgenv().BozoHubGui:Destroy() end) end
local gui = Instance.new("ScreenGui")
gui.Name = "BozoHubUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = (gethui and gethui()) or CoreGui
getgenv().BozoHubGui = gui

local win = Instance.new("Frame")
win.Name = "Window"
win.Size = UDim2.new(0, 520, 0, 600)
win.Position = UDim2.new(0.5, -260, 0.5, -300)
win.BackgroundColor3 = BG
win.BorderSizePixel = 0
win.Active = true
win.Draggable = true
win.Parent = gui
corner(win, 12)
local winStroke = Instance.new("UIStroke")
winStroke.Color = Color3.fromRGB(45, 45, 55)
winStroke.Thickness = 1
winStroke.Parent = win

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 48)
header.BackgroundColor3 = PANEL
header.BorderSizePixel = 0
header.Parent = win
corner(header, 12)
local headerMask = Instance.new("Frame")
headerMask.Size = UDim2.new(1, 0, 0, 14)
headerMask.Position = UDim2.new(0, 0, 1, -14)
headerMask.BackgroundColor3 = PANEL
headerMask.BorderSizePixel = 0
headerMask.Parent = header

local dot = Instance.new("Frame")
dot.Size = UDim2.new(0, 10, 0, 10)
dot.Position = UDim2.new(0, 18, 0.5, -5)
dot.BackgroundColor3 = ACCENT
dot.BorderSizePixel = 0
dot.Parent = header
corner(dot, 5)

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(0, 220, 1, 0)
titleLbl.Position = UDim2.new(0, 38, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Text = "BozoHub"
titleLbl.TextColor3 = TXT
titleLbl.Font = Enum.Font.GothamBold
titleLbl.TextSize = 18
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Parent = header

local keyLbl = Instance.new("TextLabel")
keyLbl.Size = UDim2.new(0, 220, 1, 0)
keyLbl.Position = UDim2.new(1, -260, 0, 0)
keyLbl.BackgroundTransparency = 1
keyLbl.Text = "toggle: RightShift"
keyLbl.TextColor3 = SUBTXT
keyLbl.Font = Enum.Font.Gotham
keyLbl.TextSize = 11
keyLbl.TextXAlignment = Enum.TextXAlignment.Right
keyLbl.Parent = header

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 30, 0, 30)
closeBtn.Position = UDim2.new(1, -40, 0.5, -15)
closeBtn.BackgroundColor3 = ROW
closeBtn.BorderSizePixel = 0
closeBtn.Text = "×"
closeBtn.TextColor3 = TXT
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 18
closeBtn.Parent = header
corner(closeBtn, 8)
closeBtn.MouseButton1Click:Connect(function()
    gui.Enabled = false
end)

local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -28, 0, 38)
tabBar.Position = UDim2.new(0, 14, 0, 60)
tabBar.BackgroundColor3 = PANEL
tabBar.BorderSizePixel = 0
tabBar.Parent = win
corner(tabBar, 8)

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
tabLayout.Padding = UDim.new(0, 4)
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Parent = tabBar
local tabPad = Instance.new("UIPadding")
tabPad.PaddingLeft = UDim.new(0, 4)
tabPad.PaddingRight = UDim.new(0, 4)
tabPad.PaddingTop = UDim.new(0, 4)
tabPad.PaddingBottom = UDim.new(0, 4)
tabPad.Parent = tabBar

local content = Instance.new("Frame")
content.Size = UDim2.new(1, -28, 1, -118)
content.Position = UDim2.new(0, 14, 0, 108)
content.BackgroundColor3 = PANEL
content.BorderSizePixel = 0
content.ClipsDescendants = true
content.Parent = win
corner(content, 8)

local tabButtons, pages = {}, {}
local function makeTab(name, idx)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 0, 1, 0)
    btn.BackgroundColor3 = ROW
    btn.BorderSizePixel = 0
    btn.Text = name
    btn.TextColor3 = SUBTXT
    btn.Font = Enum.Font.GothamMedium
    btn.TextSize = 13
    btn.LayoutOrder = idx
    btn.Parent = tabBar
    corner(btn, 6)

    local page = Instance.new("ScrollingFrame")
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 3
    page.ScrollBarImageColor3 = ACCENT
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.Visible = false
    page.Parent = content

    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 10)
    pad.PaddingRight = UDim.new(0, 10)
    pad.PaddingTop = UDim.new(0, 10)
    pad.PaddingBottom = UDim.new(0, 10)
    pad.Parent = page

    local list = Instance.new("UIListLayout")
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Padding = UDim.new(0, 6)
    list.Parent = page

    pages[idx] = page
    tabButtons[idx] = { btn = btn, page = page }
    return btn, page
end

local function selectTab(idx)
    for i, t in pairs(tabButtons) do
        local active = (i == idx)
        Tween:Create(t.btn, TweenInfo.new(0.18), {
            BackgroundColor3 = active and ACCENT or ROW,
            TextColor3 = active and Color3.fromRGB(20, 20, 20) or SUBTXT,
        }):Play()
        t.page.Visible = active
    end
end

local tabVisuals, visualsPage = makeTab("Visuals", 1)
local tabAim, aimPage = makeTab("Aim", 2)
local tabSettings, settingsPage = makeTab("Settings", 3)

tabVisuals.MouseButton1Click:Connect(function() selectTab(1) end)
tabAim.MouseButton1Click:Connect(function() selectTab(2) end)
tabSettings.MouseButton1Click:Connect(function() selectTab(3) end)

local function makeSection(page, text)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, 22)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = ACCENT
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = page
    return lbl
end

local function makeToggle(page, text, default, cb)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 32)
    row.BackgroundColor3 = ROW
    row.BorderSizePixel = 0
    row.Parent = page
    corner(row, 6)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -64, 1, 0)
    lbl.Position = UDim2.new(0, 12, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = TXT
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local sw = Instance.new("Frame")
    sw.Size = UDim2.new(0, 38, 0, 20)
    sw.Position = UDim2.new(1, -50, 0.5, -10)
    sw.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
    sw.BorderSizePixel = 0
    sw.Parent = row
    corner(sw, 10)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 16, 0, 16)
    knob.Position = UDim2.new(0, 2, 0.5, -8)
    knob.BackgroundColor3 = Color3.fromRGB(200, 200, 205)
    knob.BorderSizePixel = 0
    knob.Parent = sw
    corner(knob, 8)

    local state = default
    local function apply(anim)
        local info = TweenInfo.new(anim and 0.16 or 0, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        Tween:Create(sw, info, { BackgroundColor3 = state and ACCENT or Color3.fromRGB(50, 50, 60) }):Play()
        Tween:Create(knob, info, {
            Position = state and UDim2.new(1, -18, 0.5, -8) or UDim2.new(0, 2, 0.5, -8),
            BackgroundColor3 = state and Color3.fromRGB(20, 20, 20) or Color3.fromRGB(200, 200, 205),
        }):Play()
    end
    apply(false)

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 1, 0)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.Parent = row
    btn.MouseButton1Click:Connect(function()
        state = not state
        apply(true)
        cb(state)
    end)
    return row
end

local function makeSlider(page, text, minV, maxV, default, cb)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 46)
    row.BackgroundColor3 = ROW
    row.BorderSizePixel = 0
    row.Parent = page
    corner(row, 6)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -80, 0, 16)
    lbl.Position = UDim2.new(0, 12, 0, 6)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = TXT
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local valLbl = Instance.new("TextLabel")
    valLbl.Size = UDim2.new(0, 60, 0, 16)
    valLbl.Position = UDim2.new(1, -72, 0, 6)
    valLbl.BackgroundTransparency = 1
    valLbl.Text = tostring(default)
    valLbl.TextColor3 = ACCENT
    valLbl.Font = Enum.Font.GothamMedium
    valLbl.TextSize = 12
    valLbl.TextXAlignment = Enum.TextXAlignment.Right
    valLbl.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -24, 0, 6)
    track.Position = UDim2.new(0, 12, 0, 30)
    track.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
    track.BorderSizePixel = 0
    track.Parent = row
    corner(track, 3)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new((default - minV) / (maxV - minV), 0, 1, 0)
    fill.BackgroundColor3 = ACCENT
    fill.BorderSizePixel = 0
    fill.Parent = track
    corner(fill, 3)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 12, 0, 12)
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.new((default - minV) / (maxV - minV), 0, 0.5, 0)
    knob.BackgroundColor3 = Color3.fromRGB(240, 240, 245)
    knob.BorderSizePixel = 0
    knob.Parent = track
    corner(knob, 6)

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 1, 0)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.Parent = track

    local dragging = false
    local function setVal(v, fire)
        v = math.clamp(v, minV, maxV)
        local pct = (v - minV) / (maxV - minV)
        fill.Size = UDim2.new(pct, 0, 1, 0)
        knob.Position = UDim2.new(pct, 0, 0.5, 0)
        local rounded = math.floor(v * 10 + 0.5) / 10
        valLbl.Text = tostring(rounded)
        if fire then cb(rounded) end
    end
    btn.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            local pct = math.clamp((i.Position.X - btn.AbsolutePosition.X) / btn.AbsoluteSize.X, 0, 1)
            setVal(minV + pct * (maxV - minV), true)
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
            setVal(minV + pct * (maxV - minV), true)
        end
    end)
    setVal(default, false)
    return row
end

local function makeColor(page, text, default, cb)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 90)
    row.BackgroundColor3 = ROW
    row.BorderSizePixel = 0
    row.Parent = page
    corner(row, 6)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -80, 0, 16)
    lbl.Position = UDim2.new(0, 12, 0, 6)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = TXT
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local preview = Instance.new("Frame")
    preview.Size = UDim2.new(0, 40, 0, 16)
    preview.Position = UDim2.new(1, -52, 0, 6)
    preview.BackgroundColor3 = default
    preview.BorderSizePixel = 0
    preview.Parent = row
    corner(preview, 4)

    local c = { R = default.R * 255, G = default.G * 255, B = default.B * 255 }
    local function apply()
        local col = Color3.fromRGB(c.R, c.G, c.B)
        preview.BackgroundColor3 = col
        cb(col)
    end
    local function sub(yy, key, col)
        local tr = Instance.new("Frame")
        tr.Size = UDim2.new(1, -24, 0, 6)
        tr.Position = UDim2.new(0, 12, 0, yy)
        tr.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
        tr.BorderSizePixel = 0
        tr.Parent = row
        corner(tr, 3)

        local fl = Instance.new("Frame")
        fl.Size = UDim2.new(c[key] / 255, 0, 1, 0)
        fl.BackgroundColor3 = col
        fl.BorderSizePixel = 0
        fl.Parent = tr
        corner(fl, 3)

        local bt = Instance.new("TextButton")
        bt.Size = UDim2.new(1, 0, 1, 0)
        bt.BackgroundTransparency = 1
        bt.Text = ""
        bt.Parent = tr
        local dr = false
        local function upd(i)
            local pct = math.clamp((i.Position.X - bt.AbsolutePosition.X) / bt.AbsoluteSize.X, 0, 1)
            c[key] = pct * 255
            fl.Size = UDim2.new(pct, 0, 1, 0)
            apply()
        end
        bt.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                dr = true; upd(i)
            end
        end)
        bt.InputEnded:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                dr = false
            end
        end)
        UIS.InputChanged:Connect(function(i)
            if dr and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
                upd(i)
            end
        end)
    end
    sub(28, "R", Color3.fromRGB(230, 60, 60))
    sub(46, "G", Color3.fromRGB(60, 220, 90))
    sub(64, "B", Color3.fromRGB(70, 130, 255))
    return row
end

-- ============ Visuals ============
makeSection(visualsPage, "ESP")
makeToggle(visualsPage, "ESP Enabled", false, function(v) State.ESP.Enabled = v end)
makeToggle(visualsPage, "Boxes", false, function(v) State.ESP.Boxes = v end)
makeToggle(visualsPage, "Names", false, function(v) State.ESP.Names = v end)
makeToggle(visualsPage, "Health Bar", false, function(v) State.ESP.HealthBar = v end)
makeToggle(visualsPage, "Tracers", false, function(v) State.ESP.Tracers = v end)
makeToggle(visualsPage, "Team Check", false, function(v) State.ESP.TeamCheck = v end)
makeSection(visualsPage, "NPC / BOTS")
makeToggle(visualsPage, "Show NPCs in ESP", false, function(v) State.ESP.NPCs = v end)
makeSection(visualsPage, "AJUSTES")
makeSlider(visualsPage, "Max Distance", 100, 3000, 1200, function(v) State.ESP.MaxDistance = v end)
makeColor(visualsPage, "ESP Color", Color3.fromRGB(255, 255, 255), function(c) State.ESP.Color = c end)

-- ============ Aim ============
makeSection(aimPage, "AIM")
makeToggle(aimPage, "Aim Enabled", false, function(v)
    State.Aim.Enabled = v; Silent._enabled = v
end)

-- selector de modo
local modeRow = Instance.new("Frame")
modeRow.Size = UDim2.new(1, 0, 0, 34)
modeRow.BackgroundColor3 = ROW
modeRow.BorderSizePixel = 0
modeRow.Parent = aimPage
corner(modeRow, 6)
local modeLbl = Instance.new("TextLabel")
modeLbl.Size = UDim2.new(0, 80, 1, 0)
modeLbl.Position = UDim2.new(0, 12, 0, 0)
modeLbl.BackgroundTransparency = 1
modeLbl.Text = "Mode:"
modeLbl.TextColor3 = TXT
modeLbl.Font = Enum.Font.Gotham
modeLbl.TextSize = 13
modeLbl.TextXAlignment = Enum.TextXAlignment.Left
modeLbl.Parent = modeRow
local modeBtn = Instance.new("TextButton")
modeBtn.Size = UDim2.new(1, -110, 0, 22)
modeBtn.Position = UDim2.new(0, 90, 0.5, -11)
modeBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
modeBtn.BorderSizePixel = 0
modeBtn.Text = "Silent"
modeBtn.TextColor3 = ACCENT
modeBtn.Font = Enum.Font.GothamMedium
modeBtn.TextSize = 13
modeBtn.Parent = modeRow
corner(modeBtn, 5)
local modes = { "Silent", "Aimlock", "MouseMove" }
local modeIdx = 1
modeBtn.MouseButton1Click:Connect(function()
    modeIdx = modeIdx % #modes + 1
    local m = modes[modeIdx]
    modeBtn.Text = m
    if m == "Silent" then Silent._mode = "silent"
    elseif m == "Aimlock" then Silent._mode = "aimlock"
    else Silent._mode = "mousemove" end
end)

makeToggle(aimPage, "Wall Check", true, function(v) Silent._visibleCheck = v end)
makeToggle(aimPage, "Team Check", true, function(v) Silent._teamCheck = v end)
makeToggle(aimPage, "Head Only", true, function(v) Silent._targetMode = v and "head_only" or "custom_parts" end)
makeToggle(aimPage, "Include NPCs in Aim", false, function(v) State.Aim.IncludeNPCs = v end)
makeToggle(aimPage, "Hold To Aim", true, function(v) State.Aim.HoldToAim = v end)
makeSection(aimPage, "FOV / HITCHANCE")
makeSlider(aimPage, "FOV Radius", 10, 500, 80, function(v)
    State.Aim.FOV = v; Silent._fovRadius = v; Silent._fovRadiusSq = v * v
end)
makeSlider(aimPage, "Hitchance %", 0, 100, 75, function(v)
    State.Aim.Hitchance = v; Silent._hitchance = v
end)
makeSlider(aimPage, "Smoothness", 1, 20, 6, function(v)
    State.Aim.Smoothness = v; Silent._smoothness = v
end)
makeSlider(aimPage, "Aim Max Distance", 100, 3000, 1200, function(v) State.Aim.MaxDistance = v end)
makeToggle(aimPage, "Show FOV Circle", true, function(v) State.Aim.ShowFOV = v end)
makeColor(aimPage, "FOV Color", Color3.fromRGB(0, 255, 180), function(c)
    State.Aim.FOVColor = c; fovCircle.Color = c
end)

-- ============ Settings ============
makeSection(settingsPage, "MENU KEYBIND")
local keyRow = Instance.new("Frame")
keyRow.Size = UDim2.new(1, 0, 0, 44)
keyRow.BackgroundColor3 = ROW
keyRow.BorderSizePixel = 0
keyRow.Parent = settingsPage
corner(keyRow, 6)
local keyNameLbl = Instance.new("TextLabel")
keyNameLbl.Size = UDim2.new(1, -140, 1, 0)
keyNameLbl.Position = UDim2.new(0, 12, 0, 0)
keyNameLbl.BackgroundTransparency = 1
keyNameLbl.Text = "Menu toggle key: " .. State.MenuKey.Name
keyNameLbl.TextColor3 = TXT
keyNameLbl.Font = Enum.Font.Gotham
keyNameLbl.TextSize = 13
keyNameLbl.TextXAlignment = Enum.TextXAlignment.Left
keyNameLbl.Parent = keyRow
local keyBtn = Instance.new("TextButton")
keyBtn.Size = UDim2.new(0, 100, 0, 26)
keyBtn.Position = UDim2.new(1, -112, 0.5, -13)
keyBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
keyBtn.BorderSizePixel = 0
keyBtn.Text = "Change"
keyBtn.TextColor3 = ACCENT
keyBtn.Font = Enum.Font.GothamMedium
keyBtn.TextSize = 13
keyBtn.Parent = keyRow
corner(keyBtn, 5)

local capturing = false
keyBtn.MouseButton1Click:Connect(function()
    capturing = true
    keyBtn.Text = "Press a key..."
end)

local function updateMenuKeyDisplay()
    keyNameLbl.Text = "Menu toggle key: " .. State.MenuKey.Name
    keyLbl.Text = "toggle: " .. State.MenuKey.Name
end

makeSection(settingsPage, "AIM KEYBIND")
local aimKeyRow = Instance.new("Frame")
aimKeyRow.Size = UDim2.new(1, 0, 0, 44)
aimKeyRow.BackgroundColor3 = ROW
aimKeyRow.BorderSizePixel = 0
aimKeyRow.Parent = settingsPage
corner(aimKeyRow, 6)
local aimKeyLbl = Instance.new("TextLabel")
aimKeyLbl.Size = UDim2.new(1, -140, 1, 0)
aimKeyLbl.Position = UDim2.new(0, 12, 0, 0)
aimKeyLbl.BackgroundTransparency = 1
aimKeyLbl.Text = "Aim hold key: " .. State.Aim.Keybind.Name
aimKeyLbl.TextColor3 = TXT
aimKeyLbl.Font = Enum.Font.Gotham
aimKeyLbl.TextSize = 13
aimKeyLbl.TextXAlignment = Enum.TextXAlignment.Left
aimKeyLbl.Parent = aimKeyRow
local aimKeyBtn = Instance.new("TextButton")
aimKeyBtn.Size = UDim2.new(0, 100, 0, 26)
aimKeyBtn.Position = UDim2.new(1, -112, 0.5, -13)
aimKeyBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
aimKeyBtn.BorderSizePixel = 0
aimKeyBtn.Text = "Change"
aimKeyBtn.TextColor3 = ACCENT
aimKeyBtn.Font = Enum.Font.GothamMedium
aimKeyBtn.TextSize = 13
aimKeyBtn.Parent = aimKeyRow
corner(aimKeyBtn, 5)

local capturingAimKey = false
aimKeyBtn.MouseButton1Click:Connect(function()
    capturingAimKey = true
    aimKeyBtn.Text = "Press a key..."
end)

makeSection(settingsPage, "TRIGGER")
local trigRow = Instance.new("Frame")
trigRow.Size = UDim2.new(1, 0, 0, 34)
trigRow.BackgroundColor3 = ROW
trigRow.BorderSizePixel = 0
trigRow.Parent = settingsPage
corner(trigRow, 6)
local trigLbl = Instance.new("TextLabel")
trigLbl.Size = UDim2.new(0, 110, 1, 0)
trigLbl.Position = UDim2.new(0, 12, 0, 0)
trigLbl.BackgroundTransparency = 1
trigLbl.Text = "Trigger button:"
trigLbl.TextColor3 = TXT
trigLbl.Font = Enum.Font.Gotham
trigLbl.TextSize = 13
trigLbl.TextXAlignment = Enum.TextXAlignment.Left
trigLbl.Parent = trigRow
local trigBtn = Instance.new("TextButton")
trigBtn.Size = UDim2.new(1, -140, 0, 22)
trigBtn.Position = UDim2.new(0, 120, 0.5, -11)
trigBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
trigBtn.BorderSizePixel = 0
trigBtn.Text = "MouseButton1"
trigBtn.TextColor3 = ACCENT
trigBtn.Font = Enum.Font.GothamMedium
trigBtn.TextSize = 13
trigBtn.Parent = trigRow
corner(trigBtn, 5)
local triggers = { "MouseButton1", "Always" }
local trigIdx = 1
trigBtn.MouseButton1Click:Connect(function()
    trigIdx = trigIdx % #triggers + 1
    State.Aim.TriggerButton = triggers[trigIdx]
    trigBtn.Text = State.Aim.TriggerButton
end)

makeSection(settingsPage, "HOOK")
local statusLbl = Instance.new("TextLabel")
statusLbl.Size = UDim2.new(1, 0, 0, 34)
statusLbl.BackgroundColor3 = ROW
statusLbl.BorderSizePixel = 0
statusLbl.Text = "Hook: cargando..."
statusLbl.TextColor3 = SUBTXT
statusLbl.Font = Enum.Font.Gotham
statusLbl.TextSize = 12
statusLbl.TextWrapped = true
statusLbl.Parent = settingsPage
corner(statusLbl, 6)

local infoLbl = Instance.new("TextLabel")
infoLbl.Size = UDim2.new(1, 0, 0, 70)
infoLbl.BackgroundColor3 = ROW
infoLbl.BorderSizePixel = 0
infoLbl.Text = "Todo arranca apagado. Encendé lo que quieras desde Visuals / Aim.\nSilent = hook al disparo · Aimlock = fija la cámara · MouseMove = mueve el mouse con suavizado.\nSmoothness: 1 = snap, más alto = más suave."
infoLbl.TextColor3 = TXT
infoLbl.Font = Enum.Font.Gotham
infoLbl.TextSize = 12
infoLbl.TextWrapped = true
infoLbl.TextXAlignment = Enum.TextXAlignment.Left
infoLbl.Parent = settingsPage
corner(infoLbl, 6)

selectTab(1)

-- ============================================================
-- INIT
-- ============================================================
Silent._enabled = State.Aim.Enabled
Silent._teamCheck = State.Aim.TeamCheck
Silent._visibleCheck = State.Aim.WallCheck
Silent._targetMode = State.Aim.HeadOnly and "head_only" or "custom_parts"
Silent._fovRadius = State.Aim.FOV
Silent._fovRadiusSq = State.Aim.FOV ^ 2
Silent._hitchance = State.Aim.Hitchance
Silent._smoothness = State.Aim.Smoothness

local hookOk, hookErr = installHooks()
if hookOk then
    statusLbl.Text = "Hook: OK (" .. tostring(Silent._hookStrategy) .. ")"
    statusLbl.TextColor3 = Color3.fromRGB(80, 220, 120)
else
    statusLbl.Text = "Hook: sin stack — Aimlock y MouseMove siguen funcionando. " .. tostring(hookErr)
    statusLbl.TextColor3 = Color3.fromRGB(230, 180, 80)
    warn("[BozoHub] Hook: " .. tostring(hookErr))
end

-- Captura de teclas
UIS.InputBegan:Connect(function(input, gp)
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    if capturing then
        capturing = false
        State.MenuKey = input.KeyCode
        keyBtn.Text = "Change"
        updateMenuKeyDisplay()
        return
    end
    if capturingAimKey then
        capturingAimKey = false
        State.Aim.Keybind = input.KeyCode
        aimKeyLbl.Text = "Aim hold key: " .. input.KeyCode.Name
        aimKeyBtn.Text = "Change"
        return
    end
    if gp then return end
    if input.KeyCode == State.MenuKey then
        getgenv().BozoHubGui.Enabled = not getgenv().BozoHubGui.Enabled
    end
end)

getgenv().BozoHub = { State = State, Silent = Silent, Gui = gui }
