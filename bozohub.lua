-- Universal Visuals + Silent Aim (ESP, NPCs, Bots, FOV, Hitchance)
-- Roblox Lua (executor) — Drawing API + RenderStepped

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Camera = Workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer
local Mouse = LocalPlayer:GetMouse()

-- ============ CONFIG ============
local Visuals = {
    Enabled = true,
    Boxes = true,
    Names = true,
    HealthBar = true,
    Tracers = false,
    TeamCheck = false,
    MaxDistance = 1200,
    Color = Color3.fromRGB(255, 255, 255),
    NPCs = true,        -- incluir NPCs / bots sin Player
    NPCPrefix = "[NPC]",
}

local SilentAim = {
    Enabled = true,
    FOV = 120,                          -- radio en px desde el centro
    FOVColor = Color3.fromRGB(0, 255, 180),
    FOVFilled = false,
    FOVThickness = 1.5,
    Hitchance = 75,                     -- 0-100, % de tiros que se redirigen
    VisibleOnly = false,                -- solo objetivos con línea de vista
    MaxDistance = 1200,
    TeamCheck = false,
    TargetPart = "Head",                -- "Head" | "HumanoidRootPart" | "Torso"
    Smoothness = 1,                     -- 1 = snap; >1 interpola
    Keybind = nil,                      -- Enum.KeyCode o nil (siempre activo)
    Trigger = "MouseButton1",           -- "MouseButton1" | "Always"
    Color = Color3.fromRGB(255, 80, 80),
}

-- ============ CACHE ============
local cache = {}          -- [Instance] -> drawings
local npcCache = {}       -- [Model] -> {drawings, part, humanoid}

local function makeDrawings()
    local box = Drawing.new("Square")
    box.Thickness = 1.5
    box.Filled = false
    local tracer = Drawing.new("Line")
    tracer.Thickness = 1
    local nameTag = Drawing.new("Text")
    nameTag.Size = 13
    nameTag.Center = true
    nameTag.Outline = true
    local hpBar = Drawing.new("Line")
    hpBar.Thickness = 2
    return {box = box, tracer = tracer, name = nameTag, hp = hpBar}
end

local function hideAll(d)
    d.box.Visible = false
    d.tracer.Visible = false
    d.name.Visible = false
    d.hp.Visible = false
end

local function destroyDrawings(d)
    for _, o in pairs(d) do
        if o and o.Remove then o:Remove() end
    end
end

-- ============ HELPERS ============
local function isAlive(model)
    local hum = model:FindFirstChildOfClass("Humanoid")
    return hum and hum.Health > 0, hum
end

local function getTargetPart(model)
    local hum = model:FindFirstChildOfClass("Humanoid")
    if not hum then return nil end
    local part = model:FindFirstChild(SilentAim.TargetPart)
    if part and part:IsA("BasePart") then return part end
    return model:FindFirstChild("HumanoidRootPart")
end

local function isNPC(model)
    return Players:GetPlayerFromCharacter(model) == nil
end

local function hasLineOfSight(fromPos, toPart)
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.FilterDescendantsInstances = {LocalPlayer.Character, toPart.Parent}
    local dir = (toPart.Position - fromPos)
    local result = Workspace:Raycast(fromPos, dir, rayParams)
    return result == nil or result.Instance == toPart
end

-- ============ TARGETS ============
local function getTargets()
    local list = {}
    -- Players
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then
            if not (Visuals.TeamCheck and plr.Team == LocalPlayer.Team) then
                local ok, hum = isAlive(plr.Character)
                if ok then
                    list[#list + 1] = {model = plr.Character, name = plr.Name, humanoid = hum, isPlayer = true}
                end
            end
        end
    end
    -- NPCs / bots
    if Visuals.NPCs then
        for _, model in ipairs(Workspace:GetChildren()) do
            if model:IsA("Model") and isNPC(model) then
                local ok, hum = isAlive(model)
                if ok then
                    list[#list + 1] = {model = model, name = Visuals.NPCPrefix .. " " .. model.Name, humanoid = hum, isPlayer = false}
                end
            end
        end
    end
    return list
end

-- ============ SILENT AIM ============
local aimFOV = Drawing.new("Circle")
aimFOV.Visible = false
aimFOV.Filled = SilentAim.FOVFilled
aimFOV.Color = SilentAim.FOVColor
aimFOV.Thickness = SilentAim.FOVThickness
aimFOV.NumSides = 64

local aimLine = Drawing.new("Line")
aimLine.Visible = false
aimLine.Color = SilentAim.Color
aimLine.Thickness = 1

local currentTarget = nil
local targetLockUntil = 0

local function getBestTarget()
    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    local camPos = Camera.CFrame.Position
    local best, bestDist = nil, math.huge

    for _, t in ipairs(getTargets()) do
        local part = getTargetPart(t.model)
        if part then
            local pos, onScreen = Camera:WorldToViewportPoint(part.Position)
            if onScreen and pos.Z > 0 then
                local screenPos = Vector2.new(pos.X, pos.Y)
                local dist = (screenPos - center).Magnitude
                if dist <= SilentAim.FOV then
                    local worldDist = (part.Position - camPos).Magnitude
                    if worldDist <= SilentAim.MaxDistance then
                        if not SilentAim.VisibleOnly or hasLineOfSight(camPos, part) then
                            if dist < bestDist then
                                best = {part = part, screen = screenPos, dist = dist, worldDist = worldDist}
                                bestDist = dist
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end

local function shouldFire()
    if SilentAim.Trigger == "Always" then return true end
    return game:GetService("UserInputService"):IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
end

local function passHitchance()
    return math.random(1, 100) <= SilentAim.Hitchance
end

-- Hook mouse aim: si hay objetivo y pasa hitchance, redirige el mousedelta
local originalMousePos = nil
RunService.RenderStepped:Connect(function()
    -- FOV circle
    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    aimFOV.Visible = SilentAim.Enabled
    if aimFOV.Visible then
        aimFOV.Position = center
        aimFOV.Radius = SilentAim.FOV
        aimFOV.Color = SilentAim.FOVColor
        aimFOV.Thickness = SilentAim.FOVThickness
        aimFOV.Filled = SilentAim.FOVFilled
    end

    if SilentAim.Enabled and (not SilentAim.Keybind or game:GetService("UserInputService"):IsKeyDown(SilentAim.Keybind)) then
        local target = getBestTarget()
        currentTarget = target
        if target then
            local part = target.part
            -- Silent aim: cuando se dispara, mueve el Mouse al punto en pantalla del target
            if shouldFire() and passHitchance() then
                -- Ajuste de mouse (silent: solo durante el disparo)
                local screenTarget = target.screen
                local delta = screenTarget - center
                mousemoverel(delta.X / SilentAim.Smoothness, delta.Y / SilentAim.Smoothness)
                aimLine.Visible = true
                aimLine.From = center
                aimLine.To = screenTarget
                aimLine.Color = SilentAim.Color
            else
                aimLine.Visible = false
            end
        else
            aimLine.Visible = false
        end
    else
        aimLine.Visible = false
    end
end)

-- ============ ESP LOOP ============
RunService.RenderStepped:Connect(function()
    local vp = Camera.ViewportSize
    local seen = {}

    local function drawTarget(model, displayName, humanoid)
        local key = model
        seen[key] = true
        local d = cache[key]
        if not d then
            d = makeDrawings()
            cache[key] = d
        end

        local root = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Head")
        if not (Visuals.Enabled and root and humanoid and humanoid.Health > 0) then
            hideAll(d)
            return
        end

        local dist = (root.Position - Camera.CFrame.Position).Magnitude
        if dist > Visuals.MaxDistance then
            hideAll(d)
            return
        end

        local pos, onScreen = Camera:WorldToViewportPoint(root.Position)
        if not onScreen or pos.Z <= 0 then
            hideAll(d)
            return
        end

        local scale = 1 / (pos.Z * math.tan(math.rad(Camera.FieldOfView * 0.5)) * 2) * vp.Y
        local w = math.clamp(scale * 3.5, 14, 300)
        local h = math.clamp(scale * 5.5, 22, 450)
        local x, y = pos.X - w * 0.5, pos.Y - h * 0.5

        d.box.Visible = Visuals.Boxes
        d.box.Color = Visuals.Color
        d.box.Position = Vector2.new(x, y)
        d.box.Size = Vector2.new(w, h)

        d.name.Visible = Visuals.Names
        d.name.Color = Visuals.Color
        d.name.Text = string.format("%s [%.0fm]", displayName, dist)
        d.name.Position = Vector2.new(pos.X, y - 16)

        local pct = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
        d.hp.Visible = Visuals.HealthBar
        d.hp.Color = Color3.fromRGB(255 * (1 - pct), 255 * pct, 0)
        d.hp.From = Vector2.new(x - 5, y + h)
        d.hp.To = Vector2.new(x - 5, y + h - h * pct)

        d.tracer.Visible = Visuals.Tracers
        d.tracer.Color = Visuals.Color
        d.tracer.From = Vector2.new(vp.X * 0.5, vp.Y)
        d.tracer.To = Vector2.new(pos.X, y + h)
    end

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then
            if not (Visuals.TeamCheck and plr.Team == LocalPlayer.Team) then
                local hum = plr.Character:FindFirstChildOfClass("Humanoid")
                if hum then drawTarget(plr.Character, plr.Name, hum) end
            end
        end
    end

    if Visuals.NPCs then
        for _, model in ipairs(Workspace:GetChildren()) do
            if model:IsA("Model") and isNPC(model) then
                local hum = model:FindFirstChildOfClass("Humanoid")
                if hum then drawTarget(model, Visuals.NPCPrefix .. " " .. model.Name, hum) end
            end
        end
    end

    -- limpiar los que desaparecieron
    for key, d in pairs(cache) do
        if not seen[key] then
            hideAll(d)
            -- opcional: destroyDrawings(d); cache[key] = nil
        end
    end
end)

-- limpieza al salir
Players.PlayerRemoving:Connect(function(plr)
    if cache[plr] then
        destroyDrawings(cache[plr])
        cache[plr] = nil
    end
end)

-- ============ API ============
getgenv().UniversalVisuals = Visuals
getgenv().SilentAim = SilentAim
getgenv().RecreateFOV = function(fov, color)
    SilentAim.FOV = fov or SilentAim.FOV
    SilentAim.FOVColor = color or SilentAim.FOVColor
end