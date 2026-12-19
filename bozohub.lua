-- BozoHub: sp4m UI library + Universal ESP (Players/NPCs) + Universal Silent Aim
-- Roblox Lua (executor) — Drawing, hookfunction, getgenv, debug/dbg

-- ============================================================
-- PART 1: sp4m UI library (tu sampleui_1.txt, sin cambios de API)
-- ============================================================
local uis = game:GetService("UserInputService")
local players = game:GetService("Players")
local ws = game:GetService("Workspace")
local http_service = game:GetService("HttpService")
local gui_service = game:GetService("GuiService")
local lighting = game:GetService("Lighting")
local run = game:GetService("RunService")
local stats = game:GetService("Stats")
local coregui = game:GetService("CoreGui")
local debris = game:GetService("Debris")
local tween_service = game:GetService("TweenService")
local rs = game:GetService("ReplicatedStorage")
local vec2 = Vector2.new
local vec3 = Vector3.new
local dim2 = UDim2.new
local dim = UDim.new
local rect = Rect.new
local cfr = CFrame.new
local color = Color3.new
local rgb = Color3.fromRGB
local hex = Color3.fromHex
local hsv = Color3.fromHSV
local rgbseq = ColorSequence.new
local rgbkey = ColorSequenceKeypoint.new
local camera = ws.CurrentCamera
local lp = players.LocalPlayer
local mouse = lp:GetMouse()
local gui_offset = gui_service:GetGuiInset().Y
local max = math.max
local floor = math.floor
local min = math.min
local abs = math.abs
if getgenv().library then
	getgenv().library:unload()
end
getgenv().library = {
	flags = {},
	config_flags = {},
	connections = {},
	notifications = {},
	instances = {},
	main_frame = {},
	config_holder,
	current_tab,
	current_element_open,
	dock_button_holder,
	gui,
	sin = 0,
	keybind_path,
	panel_open = false,
	directory = "sample_new",
	folders = {
		"/fonts",
		"/configs",
	},
	font,
}
local flags = library.flags
local config_flags = library.config_flags
local themes = {
	preset = {
		["outline"] = rgb(32, 32, 38),
		["inline"] = rgb(60, 55, 75),
		["accent"] = rgb(255, 128, 0),
		["contrast"] = rgb(35, 35, 47),
		["text"] = rgb(170, 170, 170),
		["unselected_text"] = rgb(90, 90, 90),
		["text_outline"] = rgb(0, 0, 0),
		["glow"] = rgb(255, 128, 0),
	},
	utility = {
		["outline"] = { ["BackgroundColor3"] = {}, ["Color"] = {} },
		["inline"] = { ["BackgroundColor3"] = {} },
		["accent"] = {
			["BackgroundColor3"] = {}, ["TextColor3"] = {}, ["ImageColor3"] = {},
			["BorderColor3"] = {}, ["ScrollBarImageColor3"] = {},
		},
		["contrast"] = { ["Color"] = {} },
		["text"] = { ["TextColor3"] = {} },
		["text_outline"] = { ["Color"] = {} },
		["glow"] = { ["ImageColor3"] = {} },
	},
}
local keys = {
	[Enum.KeyCode.LeftShift] = "LS", [Enum.KeyCode.RightShift] = "RS",
	[Enum.KeyCode.LeftControl] = "LC", [Enum.KeyCode.RightControl] = "RC",
	[Enum.KeyCode.Insert] = "INS", [Enum.KeyCode.Backspace] = "BS",
	[Enum.KeyCode.Return] = "Ent", [Enum.KeyCode.LeftAlt] = "LA",
	[Enum.KeyCode.RightAlt] = "RA", [Enum.KeyCode.CapsLock] = "CAPS",
	[Enum.KeyCode.One] = "1", [Enum.KeyCode.Two] = "2", [Enum.KeyCode.Three] = "3",
	[Enum.KeyCode.Four] = "4", [Enum.KeyCode.Five] = "5", [Enum.KeyCode.Six] = "6",
	[Enum.KeyCode.Seven] = "7", [Enum.KeyCode.Eight] = "8", [Enum.KeyCode.Nine] = "9",
	[Enum.KeyCode.Zero] = "0", [Enum.KeyCode.KeypadOne] = "Num1",
	[Enum.KeyCode.KeypadTwo] = "Num2", [Enum.KeyCode.KeypadThree] = "Num3",
	[Enum.KeyCode.KeypadFour] = "Num4", [Enum.KeyCode.KeypadFive] = "Num5",
	[Enum.KeyCode.KeypadSix] = "Num6", [Enum.KeyCode.KeypadSeven] = "Num7",
	[Enum.KeyCode.KeypadEight] = "Num8", [Enum.KeyCode.KeypadNine] = "Num9",
	[Enum.KeyCode.KeypadZero] = "Num0", [Enum.KeyCode.Minus] = "-",
	[Enum.KeyCode.Equals] = "=", [Enum.KeyCode.Tilde] = "~",
	[Enum.KeyCode.LeftBracket] = "[", [Enum.KeyCode.RightBracket] = "]",
	[Enum.KeyCode.RightParenthesis] = ")", [Enum.KeyCode.LeftParenthesis] = "(",
	[Enum.KeyCode.Semicolon] = ",", [Enum.KeyCode.Quote] = "'",
	[Enum.KeyCode.BackSlash] = "\\", [Enum.KeyCode.Comma] = ",",
	[Enum.KeyCode.Period] = ".", [Enum.KeyCode.Slash] = "/",
	[Enum.KeyCode.Asterisk] = "*", [Enum.KeyCode.Plus] = "+",
	[Enum.KeyCode.Backquote] = "`", [Enum.UserInputType.MouseButton1] = "MB1",
	[Enum.UserInputType.MouseButton2] = "MB2", [Enum.UserInputType.MouseButton3] = "MB3",
	[Enum.KeyCode.Escape] = "ESC", [Enum.KeyCode.Space] = "SPC",
}
library.__index = library
for _, path in next, library.folders do
	makefolder(library.directory .. path)
end
if not isfile(library.directory .. "/fonts/main.ttf") then
	writefile(library.directory .. "/fonts/main.ttf",
		game:HttpGet("https://github.com/i77lhm/storage/raw/refs/heads/main/fonts/fs-tahoma-8px.ttf"))
end
local tahoma = {
	name = "SmallestPixel7",
	faces = { { name = "Regular", weight = 400, style = "normal",
		assetId = getcustomasset(library.directory .. "/fonts/main.ttf") } },
}
if not isfile(library.directory .. "/fonts/main_encoded.ttf") then
	writefile(library.directory .. "/fonts/main_encoded.ttf", http_service:JSONEncode(tahoma))
end
library.font = Font.new(getcustomasset(library.directory .. "/fonts/main_encoded.ttf"), Enum.FontWeight.Regular)

function library.to_screen_point(position)
	return camera:WorldToViewportPoint(position)
end
function library:unload()
	library.gui:Destroy()
	for _, connection in library.connections do connection:Disconnect() end
	for _, item in library.instances do item:Destroy() end
	getgenv().library = nil
end
function library:connection(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(library.connections, connection)
	return connection
end
function library:make_resizable(frame)
	local Frame = Instance.new("TextButton")
	Frame.Position = dim2(1, -10, 1, -10)
	Frame.BorderColor3 = rgb(0, 0, 0)
	Frame.Size = dim2(0, 10, 0, 10)
	Frame.BorderSizePixel = 0
	Frame.BackgroundColor3 = rgb(255, 255, 255)
	Frame.Parent = frame
	Frame.BackgroundTransparency = 1
	Frame.Text = ""
	local resizing = false
	local start_size
	local start
	local og_size = frame.Size
	Frame.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			resizing = true
			start = input.Position
			start_size = frame.Size
		end
	end)
	Frame.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then resizing = false end
	end)
	library:connection(uis.InputChanged, function(input, game_event)
		if resizing and input.UserInputType == Enum.UserInputType.MouseMovement then
			local viewport_x = camera.ViewportSize.X
			local viewport_y = camera.ViewportSize.Y
			local current_size = dim2(
				start_size.X.Scale,
				math.clamp(start_size.X.Offset + (input.Position.X - start.X), og_size.X.Offset, viewport_x),
				start_size.Y.Scale,
				math.clamp(start_size.Y.Offset + (input.Position.Y - start.Y), og_size.Y.Offset, viewport_y)
			)
			frame.Size = current_size
		end
	end)
end
function library:create(instance, options)
	local ins = Instance.new(instance)
	for prop, value in next, options do ins[prop] = value end
	return ins
end
function library:apply_theme(instance, theme, property)
	table.insert(themes.utility[theme][property], instance)
end

library.gui = library:create("ScreenGui", {
	Enabled = true, Parent = coregui, Name = "BozoHub", DisplayOrder = 2, ZIndexBehavior = 1,
})

-- ==== window ====
local Window = library:window({ Name = "BozoHub", Size = dim2(0, 520, 0, 650) })
local MainTab = Window:tab({ name = "Main" })
local VisualsTab = Window:tab({ name = "Visuals" })
local AimTab = Window:tab({ name = "Silent Aim" })

local VisualsSec = VisualsTab:section({ name = "ESP", side = "left" })
local NPCSec = VisualsTab:section({ name = "NPC / Bots", side = "right" })
local AimSec = AimTab:section({ name = "Aim", side = "left" })
local FOXSec = AimTab:section({ name = "FOV / Hitchance", side = "right" })

-- ============================================================
-- PART 2: Estado compartido
-- ============================================================
local State = {
	ESP = {
		Enabled = true, Boxes = true, Names = true, HealthBar = true, Tracers = false,
		TeamCheck = false, NPCs = true, MaxDistance = 1200,
		Color = Color3.fromRGB(255, 255, 255),
	},
	Aim = {
		Enabled = true,
		SilentMode = true,       -- true = silent (stack/mousemoverel), false = aim assist
		TeamCheck = true,
		WallCheck = true,
		AimPart = "Closest",
		TargetPart = "Head",
		FOV = 60,
		FOVColor = Color3.fromRGB(0, 255, 180),
		ShowFOV = true,
		Hitchance = 75,
		MaxDistance = 1200,
		Keybind = Enum.KeyCode.E,
		HoldToAim = true,
	}
}

-- ============================================================
-- PART 3: Silent Aim universal (stack hook + mousemoverel fallback)
-- ============================================================
local Silent = {
	_enabled = false, _mode = "silent", _teamCheck = true, _visibleCheck = true,
	_targetMode = "head_only", _fovRadius = 60, _fovRadiusSq = 3600,
	_showFovCircle = true, _hitchance = 75, _hookInstalled = false,
	_fovColor = Color3.fromRGB(0, 255, 180),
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
	local part = model:FindFirstChild(State.Aim.TargetPart)
	if part and part:IsA("BasePart") then return part end
	return model:FindFirstChild("Head")
		or model:FindFirstChild("HumanoidRootPart")
		or model:FindFirstChild("Torso")
end

local function hasLOS(fromPos, targetPart)
	if not State.Aim.WallCheck then return true end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {
		camera, lp.Character, targetPart.Parent,
	}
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
	if State.Aim.HoldToAim then
		local key = State.Aim.Keybind
		if key and not uis:IsKeyDown(key) then return false end
	end
	return true
end

local function passHitchance()
	return math.random(1, 100) <= Silent._hitchance
end

-- FOV circle (Drawing)
local fovCircle = Drawing.new("Circle")
fovCircle.Visible = false
fovCircle.Filled = false
fovCircle.NumSides = 64
fovCircle.Thickness = 1.5
fovCircle.Color = Silent._fovColor

local fovLine = Drawing.new("Line")
fovLine.Visible = false
fovLine.Color = Color3.fromRGB(255, 80, 80)
fovLine.Thickness = 1

-- Hook universal: stack hook en CFrame.new + fallback mousemoverel en RenderStepped
local originalCFrameNew = nil
local hookInstalled = false
local function installUniversalHook()
	if hookInstalled then return true, "already" end
	local hookfn = getgenv().hookfunction or hookfunction
	local clonefn = getgenv().clonefunction or clonefunction or function(f) return f end
	local closure = getgenv().newcclosure or newcclosure or function(f) return f end
	if type(hookfn) ~= "function" then
		return false, "hookfunction no disponible"
	end
	originalCFrameNew = clonefn(CFrame.new)
	local ok, err = pcall(function()
		hookfn(CFrame.new, closure(function(...)
			if not Silent._enabled or Silent._mode ~= "silent" or not shouldAimNow() then
				return originalCFrameNew(...)
			end
			local dbgApi = (type(dbg) == "table" and dbg) or (type(debug) == "table" and debug) or nil
			local getStackFn = (dbgApi and dbgApi.getstack) or getstack
			local setStackFn = (dbgApi and dbgApi.setstack) or setstack
			local infoFn = dbgApi and dbgApi.info
			if type(getStackFn) ~= "function" or type(setStackFn) ~= "function" then
				return originalCFrameNew(...)
			end
			-- Buscar un frame de la pila cuyo nombre parezca de disparo
			local shotLevel = nil
			for lvl = 2, 4 do
				local name = infoFn and infoFn(lvl, "n")
				if name and (tostring(name):lower():find("shoot", 1, true)
					or tostring(name):lower():find("fire", 1, true)
					or tostring(name):lower():find("attack", 1, true)) then
					shotLevel = lvl
					break
				end
			end
			if shotLevel and passHitchance() then
				local target = getClosestTargetToCenter()
				if target then
					local origin = getStackFn(shotLevel, 3)
					if origin and origin.Position then
						pcall(setStackFn, shotLevel, 5, CFrame.lookAt(origin.Position, target.part.Position))
					end
				end
			end
			return originalCFrameNew(...)
		end))
	end)
	if not ok then
		originalCFrameNew = nil
		return false, tostring(err)
	end
	hookInstalled = true
	return true, "ok"
end

-- Fallback mousemoverel: funciona en juegos que apuntan con el mouse
local function applyMouseAim()
	if not (Silent._enabled and Silent._mode == "silent" and shouldAimNow()) then
		fovLine.Visible = false
		return
	end
	local target = getClosestTargetToCenter()
	if target and passHitchance() then
		local vp = camera.ViewportSize
		local center = vec2(vp.X * 0.5, vp.Y * 0.5)
		local delta = target.screen - center
		if type(mousemoverel) == "function" then
			pcall(mousemoverel, delta.X, delta.Y)
		end
		fovLine.Visible = true
		fovLine.From = center
		fovLine.To = target.screen
		fovLine.Color = State.Aim.FOVColor
	else
		fovLine.Visible = false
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
	if not (State.ESP.Enabled and root and hum and hum.Health > 0) then
		hideEsp(d); return
	end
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
	d.hp.Color = Color3.fromRGB(255 * (1 - pct), 255 * pct, 0)
	d.hp.From = vec2(x - 5, y + h)
	d.hp.To = vec2(x - 5, y + h - h * pct)
	d.tracer.Visible = State.ESP.Tracers
	d.tracer.Color = State.ESP.Color
	d.tracer.From = vec2(vp.X * 0.5, vp.Y)
	d.tracer.To = vec2(pos.X, y + h)
end

run.RenderStepped:Connect(function()
	-- ESP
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

	-- FOV circle
	local vp = camera.ViewportSize
	local center = vec2(vp.X * 0.5, vp.Y * 0.5)
	fovCircle.Visible = State.Aim.Enabled and State.Aim.ShowFOV
	if fovCircle.Visible then
		fovCircle.Position = center
		fovCircle.Radius = State.Aim.FOV
		fovCircle.Color = State.Aim.FOVColor
	end

	-- Aim
	applyMouseAim()
end)

-- ============================================================
-- PART 5: Controles de la UI
-- ============================================================
-- Main
MainTab:section({ name = "Master", side = "left" })
local MasterSec = MainTab:section({ name = "Master", side = "left" })
MasterSec:toggle({
	name = "ESP Enabled", flag = "esp_enabled", default = true,
	callback = function(v) State.ESP.Enabled = v end,
})
MasterSec:toggle({
	name = "Silent Aim Enabled", flag = "aim_enabled", default = true,
	callback = function(v) State.Aim.Enabled = v; Silent._enabled = v end,
})
MasterSec:toggle({
	name = "NPC / Bots en ESP", flag = "esp_npcs", default = true,
	callback = function(v) State.ESP.NPCs = v end,
})
MasterSec:toggle({
	name = "Team Check", flag = "team_check", default = true,
	callback = function(v) State.ESP.TeamCheck = v; Silent._teamCheck = v end,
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
VisualsSec:slider({ name = "Max Distance", flag = "esp_dist", min = 100, max = 3000,
	default = 1200, callback = function(v) State.ESP.MaxDistance = v end })
VisualsSec:color_picker({ name = "ESP Color", flag = "esp_color", default = Color3.fromRGB(255, 255, 255),
	callback = function(c) State.ESP.Color = c end })

NPCSec:toggle({ name = "Show NPCs", flag = "npc_show", default = true,
	callback = function(v) State.ESP.NPCs = v end })
NPCSec:toggle({ name = "NPCs en Aim", flag = "npc_aim", default = true,
	callback = function(v) end })

-- Silent Aim
AimSec:toggle({ name = "Silent Aim", flag = "aim_mode_silent", default = true,
	callback = function(v)
		Silent._mode = v and "silent" or "aim_assist"
	end })
AimSec:toggle({ name = "Wall Check", flag = "aim_wall", default = true,
	callback = function(v) Silent._visibleCheck = v; State.Aim.WallCheck = v end })
AimSec:toggle({ name = "Head Only", flag = "aim_head", default = true,
	callback = function(v)
		Silent._targetMode = v and "head_only" or "custom_parts"
		State.Aim.TargetPart = v and "Head" or "Closest"
	end })
AimSec:toggle({ name = "Hold To Aim (tecla E)", flag = "aim_hold", default = true,
	callback = function(v) State.Aim.HoldToAim = v end })
AimSec:keybind({ name = "Aim Key", flag = "aim_key", key = Enum.KeyCode.E, mode = "hold",
	callback = function(v)
		if v and v.key then State.Aim.Keybind = v.key end
	end })

-- FOV / Hitchance
FOXSec:slider({ name = "FOV Radius", flag = "aim_fov", min = 10, max = 400,
	default = 60, callback = function(v) State.Aim.FOV = v; Silent._fovRadius = v; Silent._fovRadiusSq = v * v end })
FOXSec:slider({ name = "Hitchance %", flag = "aim_hitchance", min = 0, max = 100,
	default = 75, callback = function(v) Silent._hitchance = v end })
FOXSec:toggle({ name = "Show FOV Circle", flag = "aim_show_fov", default = true,
	callback = function(v) State.Aim.ShowFOV = v end })
FOXSec:color_picker({ name = "FOV Color", flag = "aim_fov_color", default = Color3.fromRGB(0, 255, 180),
	callback = function(c) State.Aim.FOVColor = c; Silent._fovColor = c; fovCircle.Color = c end })
FOXSec:slider({ name = "Max Aim Distance", flag = "aim_dist", min = 100, max = 3000,
	default = 1200, callback = function(v) State.Aim.MaxDistance = v end })

-- ============================================================
-- PART 6: Init hooks
-- ============================================================
Silent._enabled = State.Aim.Enabled
Silent._teamCheck = State.Aim.TeamCheck
Silent._visibleCheck = State.Aim.WallCheck
Silent._fovRadius = State.Aim.FOV
Silent._fovRadiusSq = State.Aim.FOV ^ 2
Silent._hitchance = State.Aim.Hitchance

local hookOk, hookErr = installUniversalHook()
if not hookOk then
	library:notification({ text = "Hook stack no disponible, usando mousemoverel", time = 5 })
end

-- Toggle UI con Insert (o RightShift)
uis.InputBegan:Connect(function(input, gp)
	if gp then return end
	if input.KeyCode == Enum.KeyCode.Insert or input.KeyCode == Enum.KeyCode.RightShift then
		library.gui.Enabled = not library.gui.Enabled
	end
end)

getgenv().BozoHub = { State = State, Silent = Silent, library = library }
