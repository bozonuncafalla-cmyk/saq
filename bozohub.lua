-- BozoHub Final — UI propia (pestañas, toggles, sliders, color pickers)
-- ESP (Players + NPCs/Bots), Silent Aim (Operation_One hook + universal fallback),
-- FOV configurable con color propio, Hitchance 0-100.
-- Requiere: Drawing, hookfunction, getgenv, debug/dbg, gethui (opcional)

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
-- STATE
-- ============================================================
local State = {
    ESP = {
        Enabled = true, Boxes = true, Names = true, HealthBar = true, Tracers = false,
        TeamCheck = false, NPCs = true, MaxDistance = 1200,
        Color = Color3.fromRGB(255, 255, 255),
    },
    Aim = {
        Enabled = true, TeamCheck = true, WallCheck = true, HeadOnly = true,
        FOV = 60, FOVColor = Color3.fromRGB(0, 255, 180), ShowFOV = true,
        Hitchance = 75, MaxDistance = 1200,
        Keybind = Enum.KeyCode.E, HoldToAim = true,
    },
}

-- ============================================================
-- SILENT AIM (Operation_One + universal)
-- ============================================================
local Silent = {
    _enabled = false, _mode = "silent", _teamCheck = true, _visibleCheck = true,
    _targetMode = "head_only", _fovRadius = 60, _fovRadiusSq = 3600,
    _showFovCircle = true, _hitchance = 75, _hookInstalled = false,
    _hookStrategy = nil, _originalCFrameNew = nil,
    _gunModule = nil, _originalSendShootUtil = nil,
}

local function isAlive(m)
    local h = m:FindFirstChildOfClass("Humanoid")
    return h ~= nil and h.Health > 0
end

local function getAimPart(m)
    if State.Aim.HeadOnly then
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
                    if n:find("shoot", 1, true) or n:find("fire", 1, true)
                        or n:find("attack", 1, true) or n:find("bullet", 1, true) then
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

-- FOV circle (Drawing)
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
fovDot.Transparency = 0.6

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
    local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    fovCircle.Visible = State.Aim.Enabled and State.Aim.ShowFOV
    fovCircle.Position = center
    fovCircle.Radius = State.Aim.FOV
    fovCircle.Color = State.Aim.FOVColor
    fovDot.Visible = State.Aim.Enabled and State.Aim.ShowFOV
    fovDot.Position = center
end)

-- ============================================================
-- UI PROPIA BONITA
-- ============================================================
local ACCENT = Color3.fromRGB(255, 140, 0)
local BG     = Color3.fromRGB(18, 18, 22)
local PANEL  = Color3.fromRGB(26, 26, 32)
local ROW    = Color3.fromRGB(34, 34, 42)
local TXT    = Color3.fromRGB(210, 210, 215)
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

-- ventana principal
local win = Instance.new("Frame")
win.Name = "Window"
win.Size = UDim2.new(0, 420, 0, 520)
win.Position = UDim2.new(0.5, -210, 0.5, -260)
win.BackgroundColor3 = BG
win.BorderSizePixel = 0
win.Active = true
win.Draggable = true
win.Parent = gui
corner(win, 10)
local winStroke = Instance.new("UIStroke")
winStroke.Color = Color3.fromRGB(45, 45, 55)
winStroke.Thickness = 1
winStroke.Parent = win

-- header
local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 44)
header.BackgroundColor3 = PANEL
header.BorderSizePixel = 0
header.Parent = win
corner(header, 10)
-- tapar esquinas inferiores del header
local headerMask = Instance.new("Frame")
headerMask.Size = UDim2.new(1, 0, 0, 12)
headerMask.Position = UDim2.new(0, 0, 1, -12)
headerMask.BackgroundColor3 = PANEL
headerMask.BorderSizePixel = 0
headerMask.Parent = header

local dot = Instance.new("Frame")
dot.Size = UDim2.new(0, 10, 0, 10)
dot.Position = UDim2.new(0, 16, 0.5, -5)
dot.BackgroundColor3 = ACCENT
dot.BorderSizePixel = 0
dot.Parent = header
corner(dot, 5)

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(0, 200, 1, 0)
titleLbl.Position = UDim2.new(0, 34, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Text = "BozoHub"
titleLbl.TextColor3 = TXT
titleLbl.Font = Enum.Font.GothamBold
titleLbl.TextSize = 16
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Parent = header

local subLbl = Instance.new("TextLabel")
subLbl.Size = UDim2.new(0, 200, 1, 0)
subLbl.Position = UDim2.new(1, -210, 0, 0)
subLbl.BackgroundTransparency = 1
subLbl.Text = "universal"
subLbl.TextColor3 = SUBTXT
subLbl.Font = Enum.Font.Gotham
subLbl.TextSize = 11
subLbl.TextXAlignment = Enum.TextXAlignment.Right
subLbl.Parent = header

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 28, 0, 28)
closeBtn.Position = UDim2.new(1, -38, 0.5, -14)
closeBtn.BackgroundColor3 = ROW
closeBtn.BorderSizePixel = 0
closeBtn.Text = "×"
closeBtn.TextColor3 = TXT
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 18
closeBtn.Parent = header
corner(closeBtn, 6)
closeBtn.MouseButton1Click:Connect(function()
    gui.Enabled = false
end)

-- tabs
local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -24, 0, 34)
tabBar.Position = UDim2.new(0, 12, 0, 54)
tabBar.BackgroundColor3 = PANEL
tabBar.BorderSizePixel = 0
tabBar.Parent = win
corner(tabBar, 6)

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
tabLayout.Padding = UDim.new(0, 4)
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Parent = tabBar

local tabPadding = Instance.new("UIPadding")
tabPadding.PaddingLeft = UDim.new(0, 4)
tabPadding.PaddingRight = UDim.new(0, 4)
tabPadding.PaddingTop = UDim.new(0, 4)
tabPadding.PaddingBottom = UDim.new(0, 4)
tabPadding.Parent = tabBar

local content = Instance.new("Frame")
content.Size = UDim2.new(1, -24, 1, -104)
content.Position = UDim2.new(0, 12, 0, 96)
content.BackgroundColor3 = PANEL
content.BorderSizePixel = 0
content.ClipsDescendants = true
content.Parent = win
corner(content, 6)

local pages = {}
local tabButtons = {}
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
    corner(btn, 5)

    local page = Instance.new("ScrollingFrame")
    page.Size = UDim2.new(1, 0, 1, 0)
    page.Position = UDim2.new(0, 0, 0, 0)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 3
    page.ScrollBarImageColor3 = ACCENT
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.Visible = false
    page.Parent = content

    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 8)
    pad.PaddingRight = UDim.new(0, 8)
    pad.PaddingTop = UDim.new(0, 8)
    pad.PaddingBottom = UDim.new(0, 8)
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

local tabVisualsBtn, visualsPage = makeTab("Visuals", 1)
local tabAimBtn, aimPage = makeTab("Silent Aim", 2)
local tabExtrasBtn, extrasPage = makeTab("Extras", 3)

tabVisualsBtn.MouseButton1Click:Connect(function() selectTab(1) end)
tabAimBtn.MouseButton1Click:Connect(function() selectTab(2) end)
tabExtrasBtn.MouseButton1Click:Connect(function() selectTab(3) end)

-- helpers de fila
local function makeSection(page, text)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 0, 20)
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
    row.Size = UDim2.new(1, 0, 0, 30)
    row.BackgroundColor3 = ROW
    row.BorderSizePixel = 0
    row.Parent = page
    corner(row, 6)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -60, 1, 0)
    lbl.Position = UDim2.new(0, 12, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = TXT
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local sw = Instance.new("Frame")
    sw.Size = UDim2.new(0, 36, 0, 18)
    sw.Position = UDim2.new(1, -46, 0.5, -9)
    sw.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
    sw.BorderSizePixel = 0
    sw.Parent = row
    corner(sw, 9)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.Position = UDim2.new(0, 2, 0.5, -7)
    knob.BackgroundColor3 = Color3.fromRGB(200, 200, 205)
    knob.BorderSizePixel = 0
    knob.Parent = sw
    corner(knob, 7)

    local state = default
    local function apply(anim)
        local info = TweenInfo.new(anim and 0.16 or 0, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        Tween:Create(sw, info, { BackgroundColor3 = state and ACCENT or Color3.fromRGB(50, 50, 60) }):Play()
        Tween:Create(knob, info, {
            Position = state and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7),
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
    row.Size = UDim2.new(1, 0, 0, 44)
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
    track.Position = UDim2.new(0, 12, 0, 28)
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
    row.Size = UDim2.new(1, 0, 0, 86)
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
    local function sub(yy, key)
        local tr = Instance.new("Frame")
        tr.Size = UDim2.new(1, -24, 0, 6)
        tr.Position = UDim2.new(0, 12, 0, yy)
        tr.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
        tr.BorderSizePixel = 0
        tr.Parent = row
        corner(tr, 3)

        local fl = Instance.new("Frame")
        fl.Size = UDim2.new(c[key] / 255, 0, 1, 0)
        fl.BackgroundColor3 = key == "R" and Color3.fromRGB(230, 60, 60)
            or key == "G" and Color3.fromRGB(60, 220, 90)
            or Color3.fromRGB(70, 130, 255)
        fl.BorderSizePixel = 0
        fl.Parent = tr
        corner(fl, 3)

        local bt = Instance.new("TextButton")
        bt.Size = UDim2.new(1, 0, 1, 0)
        bt.BackgroundTransparency = 1
        bt.Text = ""
        bt.Parent = tr
        local dr = false
        bt.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                dr = true
                local pct = math.clamp((i.Position.X - bt.AbsolutePosition.X) / bt.AbsoluteSize.X, 0, 1)
                c[key] = pct * 255
                fl.Size = UDim2.new(pct, 0, 1, 0)
                apply()
            end
        end)
        bt.InputEnded:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                dr = false
            end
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
    sub(28, "R")
    sub(46, "G")
    sub(64, "B")
    return row
end

-- ============ Pestaña Visuals ============
makeSection(visualsPage, "ESP GENERAL")
makeToggle(visualsPage, "ESP Enabled", true, function(v) State.ESP.Enabled = v end)
makeToggle(visualsPage, "Boxes", true, function(v) State.ESP.Boxes = v end)
makeToggle(visualsPage, "Names", true, function(v) State.ESP.Names = v end)
makeToggle(visualsPage, "Health Bar", true, function(v) State.ESP.HealthBar = v end)
makeToggle(visualsPage, "Tracers", false, function(v) State.ESP.Tracers = v end)
makeToggle(visualsPage, "Team Check", false, function(v) State.ESP.TeamCheck = v end)
makeSection(visualsPage, "NPC / BOTS")
makeToggle(visualsPage, "Show NPCs", true, function(v) State.ESP.NPCs = v end)
makeSection(visualsPage, "AJUSTES")
makeSlider(visualsPage, "Max Distance", 100, 3000, 1200, function(v) State.ESP.MaxDistance = v end)
makeColor(visualsPage, "ESP Color", Color3.fromRGB(255, 255, 255), function(c) State.ESP.Color = c end)

-- ============ Pestaña Silent Aim ============
makeSection(aimPage, "AIM")
makeToggle(aimPage, "Silent Aim Enabled", true, function(v)
    State.Aim.Enabled = v
    Silent._enabled = v
end)
makeToggle(aimPage, "Wall Check", true, function(v) Silent._visibleCheck = v end)
makeToggle(aimPage, "Team Check", true, function(v) Silent._teamCheck = v end)
makeToggle(aimPage, "Head Only", true, function(v) State.Aim.HeadOnly = v end)
makeToggle(aimPage, "Hold To Aim (E)", true, function(v) State.Aim.HoldToAim = v end)
makeSection(aimPage, "FOV / HITCHANCE")
makeSlider(aimPage, "FOV Radius", 10, 400, 60, function(v)
    State.Aim.FOV = v; Silent._fovRadius = v; Silent._fovRadiusSq = v * v
end)
makeSlider(aimPage, "Hitchance %", 0, 100, 75, function(v)
    State.Aim.Hitchance = v; Silent._hitchance = v
end)
makeSlider(aimPage, "Aim Max Distance", 100, 3000, 1200, function(v)
    State.Aim.MaxDistance = v
end)
makeToggle(aimPage, "Show FOV Circle", true, function(v) State.Aim.ShowFOV = v end)
makeColor(aimPage, "FOV Color", Color3.fromRGB(0, 255, 180), function(c)
    State.Aim.FOVColor = c
    fovCircle.Color = c
end)

-- ============ Pestaña Extras ============
makeSection(extrasPage, "INFO")
local infoLbl = Instance.new("TextLabel")
infoLbl.Size = UDim2.new(1, 0, 0, 60)
infoLbl.BackgroundColor3 = ROW
infoLbl.BorderSizePixel = 0
infoLbl.Text = "Insert / RightShift: mostrar u ocultar la UI\nHold E: activar aim (si Hold To Aim está ON)\nFOV circle color y hitchance ajustables en Silent Aim"
infoLbl.TextColor3 = TXT
infoLbl.Font = Enum.Font.Gotham
infoLbl.TextSize = 12
infoLbl.TextWrapped = true
infoLbl.TextXAlignment = Enum.TextXAlignment.Left
infoLbl.Parent = extrasPage
corner(infoLbl, 6)

local statusLbl = Instance.new("TextLabel")
statusLbl.Size = UDim2.new(1, 0, 0, 30)
statusLbl.BackgroundColor3 = ROW
statusLbl.BorderSizePixel = 0
statusLbl.Text = "Hook: cargando..."
statusLbl.TextColor3 = SUBTXT
statusLbl.Font = Enum.Font.Gotham
statusLbl.TextSize = 12
statusLbl.Parent = extrasPage
corner(statusLbl, 6)

-- seleccionar tab inicial
selectTab(1)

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
if hookOk then
    statusLbl.Text = "Hook: OK (" .. tostring(Silent._hookStrategy) .. ")"
    statusLbl.TextColor3 = Color3.fromRGB(80, 220, 120)
else
    statusLbl.Text = "Hook: FALLÓ — " .. tostring(hookErr)
    statusLbl.TextColor3 = Color3.fromRGB(230, 80, 80)
    warn("[BozoHub] Silent hook falló: " .. tostring(hookErr))
end

UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.Insert or input.KeyCode == Enum.KeyCode.RightShift then
        getgenv().BozoHubGui.Enabled = not getgenv().BozoHubGui.Enabled
    end
end)

getgenv().BozoHub = { State = State, Silent = Silent, Gui = gui }
