-- BozoHub: sp4m UI (tu librería intacta) + Silent Aim universal + FOV/Hitchance
-- Roblox Lua (executor). Requiere: Drawing, hookfunction, getgenv, debug/dbg, getcustomasset

-- ============================================================
-- PART 1: TU LIBRERÍA sp4m (sampleui_1.txt) — pegala acá completa
-- ============================================================
--[[ PEGAR ACÁ EL CONTENIDO COMPLETO DE sampleui_1.txt SIN MODIFICAR ]]

-- ============================================================
-- PART 2: Controles extra propios (slider + color picker) porque
-- la librería sp4m no los trae con esa firma.
-- ============================================================
local uis = game:GetService("UserInputService")
local players = game:GetService("Players")
local ws = game:GetService("Workspace")
local run = game:GetService("RunService")
local rs = game:GetService("ReplicatedStorage")
local coregui = game:GetService("CoreGui")
local camera = ws.CurrentCamera
local lp = players.LocalPlayer
local vec2 = Vector2.new
local dim2 = UDim2.new
local dim = UDim.new
local rgb = Color3.fromRGB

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
		AimPart = "Closest",
		FOV = 60,
		FOVColor = Color3.fromRGB(0, 255, 180),
		ShowFOV = true,
		Hitchance = 75,
		MaxDistance = 1200,
		Keybind = Enum.KeyCode.E,
		HoldToAim = true,
		SilentMode = "silent",
	},
}

-- Helper: slider propio con arrastre
local function makeSlider(parent, name, minV, maxV, default, callback)
	local holder = Instance.new("Frame")
	holder.Parent = parent
	holder.Size = dim2(1, 0, 0, 28)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0

	local label = Instance.new("TextLabel")
	label.Parent = holder
	label.Size = dim2(1, 0, 0, 12)
	label.BackgroundTransparency = 1
	label.FontFace = library.font
	label.TextSize = 12
	label.TextColor3 = rgb(170, 170, 170)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = name .. ": " .. tostring(default)

	local track = Instance.new("Frame")
	track.Parent = holder
	track.Position = dim2(0, 0, 0, 15)
	track.Size = dim2(1, 0, 0, 10)
	track.BackgroundColor3 = rgb(38, 38, 38)
	track.BorderSizePixel = 0

	local fill = Instance.new("Frame")
	fill.Parent = track
	fill.Size = dim2((default - minV) / (maxV - minV), 0, 1, 0)
	fill.BackgroundColor3 = rgb(255, 128, 0)
	fill.BorderSizePixel = 0

	local btn = Instance.new("TextButton")
	btn.Parent = track
	btn.Size = dim2(1, 0, 1, 0)
	btn.BackgroundTransparency = 1
	btn.Text = ""

	local dragging = false
	local function setValue(v)
		v = math.clamp(v, minV, maxV)
		fill.Size = dim2((v - minV) / (maxV - minV), 0, 1, 0)
		label.Text = name .. ": " .. tostring(math.floor(v * 10 + 0.5) / 10)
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
	uis.InputChanged:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local absX = btn.AbsolutePosition.X
			local absW = btn.AbsoluteSize.X
			local pct = math.clamp((i.Position.X - absX) / absW, 0, 1)
			setValue(minV + pct * (maxV - minV))
		end
	end)
	setValue(default)
	return holder
end

-- Helper: color picker propio con 3 sliders RGB
local function makeColorPicker(parent, name, default, callback)
	local holder = Instance.new("Frame")
	holder.Parent = parent
	holder.Size = dim2(1, 0, 0, 88)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0

	local preview = Instance.new("Frame")
	preview.Parent = holder
	preview.Size = dim2(1, 0, 0, 14)
	preview.BackgroundColor3 = default
	preview.BorderSizePixel = 0

	local c = { R = default.R * 255, G = default.G * 255, B = default.B * 255 }
	local function apply()
		local col = Color3.fromRGB(c.R, c.G, c.B)
		preview.BackgroundColor3 = col
		callback(col)
	end
	makeSlider(holder, name .. " R", 0, 255, c.R, function(v) c.R = v; apply() end)
	makeSlider(holder, name .. " G", 0, 255, c.G, function(v) c.G = v; apply() end)
	makeSlider(holder, name .. " B", 0, 255, c.B, function(v) c.B = v; apply() end)
	return holder
end

-- ============================================================
-- PART 3: Silent Aim (base: Operation_One + universal fallback)
-- ============================================================
local Silent = {
	_enabled = false,
	_mode = "silent",
	_teamCheck = true,
	_visibleCheck = true,
	_targetMode = "head_only",
	_fovRadius = 60,
	_fovRadiusSq = 3600,
	_showFovCircle = true,
	_hitchance = 75,
	_hookInstalled = false,
	_fovCircle = nil,
	_fovStroke = nil,
	_fovGui = nil,
	_hookStrategy = nil,
	_originalCFrameNew = nil,
	_gunModule = nil,
	_originalSendShootUtil = nil,
}

local TARGET_PARTS = {
	"Head", "HumanoidRootPart", "Torso", "UpperTorso", "LowerTorso",
	"LeftArm", "RightArm", "LeftLeg", "RightLeg",
	"LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm",
	"LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg",
	"LeftHand", "RightHand", "LeftFoot", "RightFoot",
	"head", "torso", "shoulder1", "shoulder2",
	"arm1", "arm2", "hip1", "hip2", "leg1", "leg2",
}

local function isAlive(model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

local function getAimPart(model)
	local part = model:FindFirstChild(State.Aim.AimPart ~= "Closest" and State.Aim.AimPart or "Head")
	if part and part:IsA("BasePart") then return part end
	return model:FindFirstChild("Head")
		or model:FindFirstChild("HumanoidRootPart")
		or model:FindFirstChild("Torso")
end

local function hasLOS(fromPos, targetPart)
	if not Silent._visibleCheck then return true end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { camera, lp.Character, targetPart.Parent }
	if targetPart.Parent and targetPart.Parent.Parent == ws then
		table.insert(params.FilterDescendantsInstances, targetPart.Parent)
	end
	local dir = targetPart.Position - fromPos
	local hit = ws:Raycast(fromPos, dir, params)
	return hit == nil or hit.Instance == targetPart
		or (hit.Instance and hit.Instance:IsDescendantOf(targetPart.Parent))
end

local function getTargets()
	local list = {}
	for _, plr in ipairs(players:GetPlayers()) do
		if plr ~= lp and plr.Character and isAlive(plr.Character) then
			if not (Silent._teamCheck and plr.Team and lp.Team and plr.Team == lp.Team) then
				list[#list + 1] = plr.Character
			end
		end
	end
	if State.ESP.NPCs then
		for _, model in ipairs(ws:GetChildren()) do
			if model:IsA("Model") and players:GetPlayerFromCharacter(model) == nil and isAlive(model) then
				list[#list + 1] = model
			end
		end
	end
	return list
end

local function getClosestTargetToCenter()
	local vp = camera.ViewportSize
	local center = vec2(vp.X * 0.5, vp.Y * 0.5)
	local camPos = camera.CFrame.Position
	local best, bestDist = nil, math.huge
	for _, model in ipairs(getTargets()) do
		local part = getAimPart(model)
		if part then
			local screen, onScreen = camera:WorldToViewportPoint(part.Position)
			if onScreen and screen.Z > 0 then
				local sp = vec2(screen.X, screen.Y)
				local d = (sp - center).Magnitude
				if d <= Silent._fovRadius and d < bestDist then
					local worldDist = (part.Position - camPos).Magnitude
					if worldDist <= State.Aim.MaxDistance then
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
		if not uis:IsKeyDown(State.Aim.Keybind) then return false end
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

	-- Intento 1: hook específico de Operation_One (juegos con ReplicatedStorage.Modules.Items.Item.Gun)
	local okDelta, errDelta = pcall(function()
		local GunModule = require(rs.Modules.Items.Item.Gun)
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
		local hooked_validate_position = function(origin, target, rayParams)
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
				if k == "validate_position" then return hooked_validate_position end
				return RealUtil[k]
			end,
		})
		dbgApi.setupvalue(GunModule.send_shoot, 1, fakeUtil)
	end)
	if okDelta then
		Silent._hookInstalled = true
		return true
	end

	-- Intento 2: hook universal a CFrame.new con stack inspection
	local hookfn = getgenv().hookfunction or hookfunction
	local clonefn = getgenv().clonefunction or clonefunction or function(f) return f end
	local closure = getgenv().newcclosure or newcclosure or function(f) return f end
	if type(hookfn) ~= "function" then
		return false, "hookfunction no disponible"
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
			local shotLevel = nil
			for lvl = 2, 5 do
				local name = infoFn and infoFn(lvl, "n")
				if name then
					local n = tostring(name):lower()
					if n:find("shoot", 1, true) or n:find("fire", 1, true)
						or n:find("attack", 1, true) or n:find("bullet", 1, true) then
						shotLevel = lvl
						break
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
		return false, "stack hook falló: " .. tostring(errStack) .. " | delta hook falló: " .. tostring(errDelta)
	end
	Silent._hookInstalled = true
	return true
end

-- FOV circle (UICircle igual que Operation_One)
local function createUICircle(radius, parent)
	local circle = Instance.new("Frame")
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.Size = UDim2.fromOffset(radius * 2, radius * 2)
	circle.BackgroundTransparency = 1
	circle.BorderSizePixel = 0
	circle.Visible = false
	circle.Parent = parent
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Color = State.Aim.FOVColor
	stroke.Transparency = 0
	stroke.Parent = circle
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = circle
	return circle, stroke
end

local function createFovCircle()
	if Silent._fovCircle then return end
	local sg = Instance.new("ScreenGui")
	sg.Name = "BozoHub_FovGui"
	sg.IgnoreGuiInset = true
	sg.ResetOnSpawn = false
	sg.Parent = (gethui and gethui()) or cloneref(coregui)
	local c, s = createUICircle(Silent._fovRadius, sg)
	Silent._fovGui = sg
	Silent._fovCircle = c
	Silent._fovStroke = s
end

local function updateFovCircle()
	if not Silent._fovCircle then return end
	local vp = camera.ViewportSize
	local center = vec2(vp.X * 0.5, vp.Y * 0.5)
	Silent._fovCircle.Visible = State.Aim.Enabled and State.Aim.ShowFOV
	Silent._fovCircle.Position = UDim2.fromOffset(center.X, center.Y)
	Silent._fovCircle.Size = UDim2.fromOffset(Silent._fovRadius * 2, Silent._fovRadius * 2)
	if Silent._fovStroke then
		Silent._fovStroke.Color = State.Aim.FOVColor
	end
end

-- ============================================================
-- PART 4: ESP loop (Players + NPCs)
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
	local dist = (root.Position - camera.CFrame.Position).Magnitude
	if dist > State.ESP.MaxDistance then hideEsp(d); return end
	local pos, onScreen = camera:WorldToViewportPoint(root.Position)
	if not onScreen or pos.Z <= 0 then hideEsp(d); return end
	local vp = camera.ViewportSize
	local scale = 1 / (pos.Z * math.tan(math.rad(camera.FieldOfView * 0.5)) * 2) * vp.Y
	local w = math.clamp(scale * 3.5, 14, 300)
	local h = math.clamp(scale * 5.5, 22, 450)
	local x, y = pos.X - w * 0.5, pos.Y - h * 0.5
	d.box.Visible = State.ESP.Boxes
	d.box.Color = State.ESP.Color
	d.box.Position = vec2(x, y)
	d.box.Size = vec2(w, h)
	d.name.Visible = State.ESP.Names
	d.name.Color = State.ESP.Color
	d.name.Text = string.format("%s [%.0fm]", displayName, dist)
	d.name.Position = vec2(pos.X, y - 16)
	local pct = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
	d.hp.Visible = State.ESP.HealthBar
	d.hp.Color = rgb(255 * (1 - pct), 255 * pct, 0)
	d.hp.From = vec2(x - 5, y + h)
	d.hp.To = vec2(x - 5, y + h - h * pct)
	d.tracer.Visible = State.ESP.Tracers
	d.tracer.Color = State.ESP.Color
	d.tracer.From = vec2(vp.X * 0.5, vp.Y)
	d.tracer.To = vec2(pos.X, y + h)
end

run.RenderStepped:Connect(function()
	local seen = {}
	for _, plr in ipairs(players:GetPlayers()) do
		if plr ~= lp and plr.Character and isAlive(plr.Character) then
			if not (State.ESP.TeamCheck and plr.Team and lp.Team and plr.Team == lp.Team) then
				seen[plr.Character] = true
				drawOne(plr.Character, plr.Name)
			end
		end
	end
	if State.ESP.NPCs then
		for _, model in ipairs(ws:GetChildren()) do
			if model:IsA("Model") and players:GetPlayerFromCharacter(model) == nil and isAlive(model) then
				seen[model] = true
				drawOne(model, "[NPC] " .. model.Name)
			end
		end
	end
	for m, d in pairs(espCache) do
		if not seen[m] then hideEsp(d) end
	end
	updateFovCircle()
end)

-- ============================================================
-- PART 5: Menú en la librería sp4m
-- ============================================================
if getgenv().BozoHubMenu then
	pcall(function() getgenv().BozoHubMenu:Destroy() end)
	getgenv().BozoHubMenu = nil
end

local Window = library:window({ Name = "BozoHub", Size = dim2(0, 520, 0, 650) })
getgenv().BozoHubMenu = Window

local MainTab = Window:tab({ name = "Main" })
local VisualsTab = Window:tab({ name = "Visuals" })
local AimTab = Window:tab({ name = "Silent Aim" })

local MainSec = MainTab:section({ name = "Master", side = "left" })
local MainSecR = MainTab:section({ name = "NPC / Team", side = "right" })
local VisualsSec = VisualsTab:section({ name = "ESP", side = "left" })
local VisualsSecR = VisualsTab:section({ name = "Distancia", side = "right" })
local AimSec = AimTab:section({ name = "Aim", side = "left" })
local FovSec = AimTab:section({ name = "FOV / Hitchance", side = "right" })

-- Main
MainSec:toggle({
	name = "ESP Enabled", flag = "esp_enabled", default = true,
	callback = function(v) State.ESP.Enabled = v end,
})
MainSec:toggle({
	name = "Silent Aim Enabled", flag = "aim_enabled", default = true,
	callback = function(v)
		State.Aim.Enabled = v
		Silent._enabled = v
	end,
})
MainSecR:toggle({
	name = "ESP NPCs", flag = "esp_npcs", default = true,
	callback = function(v) State.ESP.NPCs = v end,
})
MainSecR:toggle({
	name = "ESP Team Check", flag = "esp_team", default = false,
	callback = function(v) State.ESP.TeamCheck = v end,
})

-- Visuals
VisualsSec:toggle({ name = "Boxes", flag = "esp_boxes", default = true,
	callback = function(v) State.ESP.Boxes = v end })
VisualsSec:toggle({ name = "Names", flag = "esp_names", default = true,
	callback = function(v) State.ESP.Names = v end })
VisualsSec:toggle({ name = "Health Bar", flag = "esp_hp", default = true,
	callback = function(v) State.ESP.HealthBar = v end })
VisualsSec:toggle({ name = "Tracers", flag = "esp_tracers", default = false,
	callback = function(v) State.ESP.Tracers = v end })
VisualsSecR:section({ name = "Distancia ESP", side = "right" })
makeSlider(VisualsSecR.holder, "ESP Max Distance", 100, 3000, 1200, function(v)
	State.ESP.MaxDistance = v
end)
makeColorPicker(VisualsSecR.holder, "ESP Color", Color3.fromRGB(255, 255, 255), function(c)
	State.ESP.Color = c
end)

-- Silent Aim
AimSec:toggle({ name = "Silent Aim (on/off)", flag = "aim_silent", default = true,
	callback = function(v)
		Silent._mode = v and "silent" or "aim_assist"
	end })
AimSec:toggle({ name = "Wall Check", flag = "aim_wall", default = true,
	callback = function(v)
		Silent._visibleCheck = v
		State.Aim.WallCheck = v
	end })
AimSec:toggle({ name = "Team Check", flag = "aim_team", default = true,
	callback = function(v)
		Silent._teamCheck = v
		State.Aim.TeamCheck = v
	end })
AimSec:toggle({ name = "Hold To Aim (E)", flag = "aim_hold", default = true,
	callback = function(v) State.Aim.HoldToAim = v end })
AimSec:toggle({ name = "Head Only", flag = "aim_head", default = true,
	callback = function(v)
		Silent._targetMode = v and "head_only" or "custom_parts"
		State.Aim.AimPart = v and "Head" or "Closest"
	end })

-- FOV / Hitchance
makeSlider(FovSec.holder, "FOV Radius", 10, 400, 60, function(v)
	State.Aim.FOV = v
	Silent._fovRadius = v
	Silent._fovRadiusSq = v * v
end)
makeSlider(FovSec.holder, "Hitchance %", 0, 100, 75, function(v)
	State.Aim.Hitchance = v
	Silent._hitchance = v
end)
FovSec:toggle({ name = "Show FOV Circle", flag = "aim_fov_show", default = true,
	callback = function(v) State.Aim.ShowFOV = v end })
makeColorPicker(FovSec.holder, "FOV Color", Color3.fromRGB(0, 255, 180), function(c)
	State.Aim.FOVColor = c
end)
makeSlider(FovSec.holder, "Aim Max Distance", 100, 3000, 1200, function(v)
	State.Aim.MaxDistance = v
end)

-- ============================================================
-- PART 6: Init
-- ============================================================
Silent._enabled = State.Aim.Enabled
Silent._teamCheck = State.Aim.TeamCheck
Silent._visibleCheck = State.Aim.WallCheck
Silent._fovRadius = State.Aim.FOV
Silent._fovRadiusSq = State.Aim.FOV ^ 2
Silent._hitchance = State.Aim.Hitchance

createFovCircle()
updateFovCircle()

local hookOk, hookErr = installSilentHook()
if not hookOk then
	warn("[BozoHub] Silent hook falló: " .. tostring(hookErr))
	pcall(function()
		library:notification({ text = "Silent hook falló: " .. tostring(hookErr), time = 6 })
	end)
end

uis.InputBegan:Connect(function(input, gp)
	if gp then return end
	if input.KeyCode == Enum.KeyCode.Insert or input.KeyCode == Enum.KeyCode.RightShift then
		library.gui.Enabled = not library.gui.Enabled
	end
end)

getgenv().BozoHub = { State = State, Silent = Silent, library = library }
