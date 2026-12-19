-- BozoHub v9 — ESP + Silent + Aimlock (Camera hook / Mouse) · FOV limpio · todo OFF
local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace  = game:GetService("Workspace")
local UIS        = game:GetService("UserInputService")
local CoreGui    = game:GetService("CoreGui")
local RS         = game:GetService("ReplicatedStorage")
local Tween      = game:GetService("TweenService")
local Camera     = Workspace.CurrentCamera
local LP         = Players.LocalPlayer
local Mouse      = LP:GetMouse()

local State = {
    MenuKey = Enum.KeyCode.RightShift,
    ESP = { Enabled=false, Boxes=false, Names=false, HealthBar=false, Tracers=false,
            TeamCheck=false, NPCs=false, MaxDistance=1200, Color=Color3.fromRGB(255,255,255) },
    Aim = { Enabled=false, Mode="Silent",
            AimlockMethod="Camera",
            TeamCheck=true, WallCheck=true, HeadOnly=true,
            IncludeNPCs=false, FOV=80, FOVColor=Color3.fromRGB(0,255,180),
            FOVMode="Center", ShowFOV=true, Hitchance=75, Smoothness=6, MaxDistance=1200,
            Keybind=Enum.KeyCode.E, HoldToAim=true, TriggerButton="MouseButton1" },
}

local Silent = { _enabled=false, _mode="silent", _teamCheck=true, _visibleCheck=true,
    _targetMode="head_only", _fovRadius=80, _fovRadiusSq=6400,
    _hitchance=75, _smoothness=6, _hookInstalled=false, _hookStrategy=nil,
    _originalCFrameNew=nil, _originalCFrameAngles=nil,
    _gunModule=nil, _originalSendShootUtil=nil }

local function isAlive(m) local h=m:FindFirstChildOfClass("Humanoid"); return h and h.Health>0 end
local function getAimPart(m)
    if Silent._targetMode=="head_only" then
        local h=m:FindFirstChild("Head"); if h and h:IsA("BasePart") then return h end
    end
    return m:FindFirstChild("Head") or m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Torso")
end
local function hasLOS(fromPos, tp)
    if not Silent._visibleCheck then return true end
    local p=RaycastParams.new(); p.FilterType=Enum.RaycastFilterType.Exclude
    p.FilterDescendantsInstances={Camera,LP.Character,tp.Parent}
    if tp.Parent and tp.Parent.Parent==Workspace then table.insert(p.FilterDescendantsInstances,tp.Parent) end
    local hit=Workspace:Raycast(fromPos,tp.Position-fromPos,p)
    return hit==nil or hit.Instance==tp or (hit.Instance and hit.Instance:IsDescendantOf(tp.Parent))
end
local function getTargets()
    local list={}
    for _,plr in ipairs(Players:GetPlayers()) do
        if plr~=LP and plr.Character and isAlive(plr.Character) then
            if not (Silent._teamCheck and plr.Team and LP.Team and plr.Team==LP.Team) then
                list[#list+1]=plr.Character end
        end
    end
    if State.Aim.IncludeNPCs then
        for _,m in ipairs(Workspace:GetChildren()) do
            if m:IsA("Model") and Players:GetPlayerFromCharacter(m)==nil and isAlive(m) then
                list[#list+1]=m end
        end
    end
    return list
end

local function getCursorPos()
    if State.Aim.FOVMode=="Cursor" then
        return Vector2.new(Mouse.X, Mouse.Y)
    end
    local vp=Camera.ViewportSize
    return Vector2.new(vp.X*0.5, vp.Y*0.5)
end

local function getClosestTarget()
    local origin=getCursorPos()
    local camPos=Camera.CFrame.Position
    local best,bestD=nil,math.huge
    for _,m in ipairs(getTargets()) do
        local part=getAimPart(m)
        if part then
            local sp,onS=Camera:WorldToViewportPoint(part.Position)
            if onS and sp.Z>0 then
                local s=Vector2.new(sp.X,sp.Y)
                local d=(s-origin).Magnitude
                if d<=Silent._fovRadius and d<bestD then
                    local wd=(part.Position-camPos).Magnitude
                    if wd<=State.Aim.MaxDistance and (not Silent._visibleCheck or hasLOS(camPos,part)) then
                        best={part=part,screen=s,dist=d,model=m,worldPos=part.Position}; bestD=d
                    end
                end
            end
        end
    end
    return best
end

local function isTriggerActive()
    if State.Aim.TriggerButton=="Always" then return true end
    return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
end
local function shouldAimNow()
    if not Silent._enabled then return false end
    if State.Aim.HoldToAim and State.Aim.Keybind and not UIS:IsKeyDown(State.Aim.Keybind) then return false end
    if State.Aim.TriggerButton~="Always" and not isTriggerActive() then return false end
    return true
end
local function passHitchance() return math.random(1,100)<=Silent._hitchance end
local function getDebugApi()
    if type(dbg)=="table" then return dbg end
    if type(debug)=="table" then return debug end
    return nil
end
local function getStackFns()
    local dbgApi=getDebugApi()
    local getS=(dbgApi and dbgApi.getstack) or (getgenv and getgenv().getstack) or getstack
    local setS=(dbgApi and dbgApi.setstack) or (getgenv and getgenv().setstack) or setstack
    local info=(dbgApi and dbgApi.info) or (getgenv and getgenv().debug and getgenv().debug.info)
    return getS,setS,info,dbgApi
end

-- ============================================================
-- SILENT HOOKS
-- ============================================================
local function stratGunModule()
    local ok,err=pcall(function()
        local Gun=require(RS.Modules.Items.Item.Gun); Silent._gunModule=Gun
        local d=getDebugApi()
        if not d or type(d.getupvalue)~="function" or type(d.setupvalue)~="function" then error("dbg") end
        if type(Gun.send_shoot)~="function" then error("no send_shoot") end
        local util=d.getupvalue(Gun.send_shoot,1)
        if type(util)~="table" or type(util.validate_position)~="function" then error("no validate_position") end
        local gs,ss=d.getstack,d.setstack
        if type(gs)~="function" or type(ss)~="function" then error("no stack") end
        Silent._originalSendShootUtil=util
        local hooked=function(origin,target,rp)
            if Silent._enabled and Silent._mode=="silent" and shouldAimNow() and passHitchance() then
                local best=getClosestTarget()
                if best then
                    local shotCF=gs(2,3)
                    if typeof(shotCF)=="CFrame" then ss(2,5,CFrame.lookAt(shotCF.Position,best.worldPos)) end
                end
            end
            return util.validate_position(origin,target,rp)
        end
        local fake=setmetatable({},{__index=function(t,k) if k=="validate_position" then return hooked end return util[k] end})
        d.setupvalue(Gun.send_shoot,1,fake)
    end)
    if not ok then Silent._gunModule=nil; Silent._originalSendShootUtil=nil; return false,tostring(err) end
    return true,"gun_module"
end

local function stratStackCFrame()
    local hookfn=getgenv().hookfunction or hookfunction
    local clonefn=getgenv().clonefunction or clonefunction or function(f) return f end
    local closure=getgenv().newcclosure or newcclosure or function(f) return f end
    if type(hookfn)~="function" then return false,"no hookfunction" end
    local old=clonefn(CFrame.new); Silent._originalCFrameNew=old
    local ok,err=pcall(function()
        hookfn(CFrame.new,closure(function(...)
            if not Silent._enabled or Silent._mode~="silent" or not shouldAimNow() or not passHitchance() then return old(...) end
            local gs,ss,info=getStackFns()
            if type(gs)~="function" or type(ss)~="function" then return old(...) end
            local lvl
            for i=2,8 do
                local n=info and info(i,"n")
                if n then
                    local s=tostring(n):lower()
                    if s:find("shoot",1,true) or s:find("fire",1,true) or s:find("attack",1,true)
                        or s:find("bullet",1,true) or s:find("gun",1,true) or s:find("weapon",1,true)
                        or s:find("cast",1,true) or s:find("ray",1,true) then lvl=i; break end
                end
            end
            if lvl then
                local t=getClosestTarget()
                if t then
                    for ai=1,6 do
                        local ok2,v=pcall(gs,lvl,ai)
                        if ok2 and typeof(v)=="CFrame" then pcall(ss,lvl,ai,CFrame.lookAt(v.Position,t.worldPos)); break end
                    end
                end
            end
            return old(...)
        end))
    end)
    if not ok then Silent._originalCFrameNew=nil; return false,tostring(err) end
    return true,"stack_cframe"
end

local function stratStackAngles()
    local hookfn=getgenv().hookfunction or hookfunction
    local clonefn=getgenv().clonefunction or clonefunction or function(f) return f end
    local closure=getgenv().newcclosure or newcclosure or function(f) return f end
    if type(hookfn)~="function" then return false,"no hookfunction" end
    local old=clonefn(CFrame.Angles); Silent._originalCFrameAngles=old
    local ok,err=pcall(function()
        hookfn(CFrame.Angles,closure(function(rx,ry,rz)
            if Silent._enabled and Silent._mode=="silent" and shouldAimNow() and passHitchance() then
                local t=getClosestTarget()
                if t then
                    local look=CFrame.lookAt(Camera.CFrame.Position,t.worldPos)
                    local x,y,z=look:ToOrientation()
                    return old(x,y,z)
                end
            end
            return old(rx,ry,rz)
        end))
    end)
    if not ok then Silent._originalCFrameAngles=nil; return false,tostring(err) end
    return true,"stack_angles"
end

local function stratRaycast()
    local hookfn=getgenv().hookfunction or hookfunction
    local closure=getgenv().newcclosure or newcclosure or function(f) return f end
    if type(hookfn)~="function" then return false,"no hookfunction" end
    local old=Workspace.Raycast
    if type(old)~="function" then return false,"no Raycast" end
    local wrapped=closure(function(self,origin,direction,params)
        if Silent._enabled and Silent._mode=="silent" and shouldAimNow() and passHitchance() then
            local t=getClosestTarget()
            if t and origin and origin.Position then
                return old(self,origin,t.worldPos-origin.Position,params)
            end
        end
        return old(self,origin,direction,params)
    end)
    local ok,err=pcall(function() hookfn(Workspace.Raycast,wrapped) end)
    if not ok then return false,tostring(err) end
    return true,"raycast"
end

local StrategyLog={}
local function installAllStrategies()
    for _,fn in ipairs({stratGunModule,stratStackCFrame,stratStackAngles,stratRaycast}) do
        local ok,info=fn()
        StrategyLog[#StrategyLog+1]={ok=ok,info=info}
        if ok then Silent._hookInstalled=true; if not Silent._hookStrategy then Silent._hookStrategy=info end end
    end
    if Silent._hookInstalled then return true,Silent._hookStrategy end
    local parts={}
    for _,t in ipairs(StrategyLog) do parts[#parts+1]=tostring(t.ok)..":"..tostring(t.info) end
    return false,table.concat(parts," | ")
end

-- ============================================================
-- AIMLOCK: Camera con BindToRenderStep + hook Camera.CFrame
-- ============================================================
local camLockActive = false
local camLockTarget = nil
local camLockAlpha = 0

-- hook a la propiedad Camera.CFrame via metatable para que el juego no nos pise el CFrame
local camCFrameOverride = nil
local camCFrameHookInstalled = false
local function installCameraCFrameHook()
    if camCFrameHookInstalled then return true end
    local hookfn = getgenv().hookfunction or hookfunction
    local closure = getgenv().newcclosure or newcclosure or function(f) return f end
    if type(hookfn) ~= "function" then return false end
    local ok = pcall(function()
        local camMT = getrawmetatable and getrawmetatable(Camera)
        if camMT and camMT.__index then
            local oldIdx = camMT.__index
            camMT.__index = function(t, k)
                if k == "CFrame" and camCFrameOverride then
                    return camCFrameOverride
                end
                return oldIdx(t, k)
            end
        end
    end)
    if ok then camCFrameHookInstalled = true end
    return ok
end

local function applyAimlockCamera(target, dt)
    if not target then return end
    local camCF = Camera.CFrame
    local desired = CFrame.lookAt(camCF.Position, target.worldPos)
    local alpha = Silent._smoothness <= 1 and 1 or math.clamp(dt * (Silent._smoothness * 10), 0, 1)
    local newCF = camCF:Lerp(desired, alpha)
    camCFrameOverride = newCF
    Camera.CFrame = newCF
end

local function applyAimlockMouse(target, dt)
    if not target then return end
    local cursorPos = Vector2.new(Mouse.X, Mouse.Y)
    local delta = target.screen - cursorPos
    local alpha = Silent._smoothness <= 1 and 1 or math.clamp(dt * (Silent._smoothness * 10), 0, 1)
    if type(mousemoverel) == "function" then
        pcall(mousemoverel, delta.X * alpha, delta.Y * alpha)
    end
end

local function applyAimlock(target, dt)
    if not target then return end
    if State.Aim.AimlockMethod == "Mouse" then
        applyAimlockMouse(target, dt)
    else
        applyAimlockCamera(target, dt)
    end
end

-- ============================================================
-- FOV DRAWING
-- ============================================================
local fovCircle = Drawing.new("Circle")
fovCircle.Visible=false; fovCircle.Filled=false; fovCircle.NumSides=64
fovCircle.Thickness=1.5; fovCircle.Color=State.Aim.FOVColor

local fovDot = Drawing.new("Circle")
fovDot.Visible=false; fovDot.Filled=true; fovDot.NumSides=12; fovDot.Thickness=0
fovDot.Radius=2; fovDot.Color=Color3.fromRGB(255,255,255)

local aimCursorDot = Drawing.new("Circle")
aimCursorDot.Visible=false; aimCursorDot.Filled=true; aimCursorDot.NumSides=16
aimCursorDot.Thickness=0; aimCursorDot.Radius=3; aimCursorDot.Color=Color3.fromRGB(255,255,255)
aimCursorDot.Transparency=0.5

-- ============================================================
-- ESP
-- ============================================================
local espCache={}
local function makeEspDrawings()
    local box=Drawing.new("Square"); box.Thickness=1.5; box.Filled=false
    local tracer=Drawing.new("Line"); tracer.Thickness=1
    local nameTag=Drawing.new("Text"); nameTag.Size=13; nameTag.Center=true; nameTag.Outline=true
    local hpBar=Drawing.new("Line"); hpBar.Thickness=2
    local hpBack=Drawing.new("Line"); hpBack.Thickness=2; hpBack.Color=Color3.fromRGB(20,20,20)
    return {box=box,tracer=tracer,name=nameTag,hp=hpBar,hpBack=hpBack}
end
local function hideEsp(d)
    d.box.Visible=false; d.tracer.Visible=false; d.name.Visible=false; d.hp.Visible=false; d.hpBack.Visible=false
end
local function drawOne(model,displayName)
    local d=espCache[model]; if not d then d=makeEspDrawings(); espCache[model]=d end
    local hum=model:FindFirstChildOfClass("Humanoid")
    local root=model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Head")
    if not (State.ESP.Enabled and root and hum and hum.Health>0) then hideEsp(d); return end
    local dist=(root.Position-Camera.CFrame.Position).Magnitude
    if dist>State.ESP.MaxDistance then hideEsp(d); return end
    local pos,onS=Camera:WorldToViewportPoint(root.Position)
    if not onS or pos.Z<=0 then hideEsp(d); return end
    local vp=Camera.ViewportSize
    local scale=1/(pos.Z*math.tan(math.rad(Camera.FieldOfView*0.5))*2)*vp.Y
    local w=math.clamp(scale*3.5,14,300); local h=math.clamp(scale*5.5,22,450)
    local x,y=pos.X-w*0.5,pos.Y-h*0.5
    d.box.Visible=State.ESP.Boxes; d.box.Color=State.ESP.Color
    d.box.Position=Vector2.new(x,y); d.box.Size=Vector2.new(w,h)
    d.name.Visible=State.ESP.Names; d.name.Color=State.ESP.Color
    d.name.Text=string.format("%s  [%.0fm]",displayName,dist)
    d.name.Position=Vector2.new(pos.X,y-16)
    local pct=math.clamp(hum.Health/math.max(hum.MaxHealth,1),0,1)
    d.hpBack.Visible=State.ESP.HealthBar
    d.hpBack.From=Vector2.new(x-6,y); d.hpBack.To=Vector2.new(x-6,y+h)
    d.hp.Visible=State.ESP.HealthBar
    d.hp.Color=Color3.fromRGB(255*(1-pct),255*pct,0)
    d.hp.From=Vector2.new(x-6,y+h); d.hp.To=Vector2.new(x-6,y+h-h*pct)
    d.tracer.Visible=State.ESP.Tracers; d.tracer.Color=State.ESP.Color
    d.tracer.From=Vector2.new(vp.X*0.5,vp.Y); d.tracer.To=Vector2.new(pos.X,y+h)
end

-- ============================================================
-- LOOP — solo dibuja FOV si Aim está encendido; aimlock solo si hay target
-- ============================================================
RunService.RenderStepped:Connect(function(dt)
    local seen={}
    for _,plr in ipairs(Players:GetPlayers()) do
        if plr~=LP and plr.Character and isAlive(plr.Character) then
            if not (State.ESP.TeamCheck and plr.Team and LP.Team and plr.Team==LP.Team) then
                seen[plr.Character]=true; drawOne(plr.Character,plr.Name)
            end
        end
    end
    if State.ESP.NPCs then
        for _,m in ipairs(Workspace:GetChildren()) do
            if m:IsA("Model") and Players:GetPlayerFromCharacter(m)==nil and isAlive(m) then
                seen[m]=true; drawOne(m,"[NPC] "..m.Name)
            end
        end
    end
    for m,d in pairs(espCache) do if not seen[m] then hideEsp(d) end end

    -- FOV: solo cuando Aim está ON
    local aimOn = State.Aim.Enabled
    if aimOn and State.Aim.ShowFOV then
        local origin = getCursorPos()
        fovCircle.Visible = true
        fovCircle.Position = origin
        fovCircle.Radius = State.Aim.FOV
        fovCircle.Color = State.Aim.FOVColor
        fovDot.Visible = State.Aim.FOVMode == "Center"
        fovDot.Position = origin
        aimCursorDot.Visible = State.Aim.FOVMode == "Cursor"
        aimCursorDot.Position = origin
    else
        fovCircle.Visible = false
        fovDot.Visible = false
        aimCursorDot.Visible = false
    end

    -- Aimlock: solo si hay target enganchado, no dibuja nada en medio si no hay target
    if State.Aim.Enabled and Silent._mode == "aimlock" and shouldAimNow() and passHitchance() then
        local t = getClosestTarget()
        if t then
            applyAimlock(t, dt)
        else
            camCFrameOverride = nil
        end
    else
        camCFrameOverride = nil
    end
end)

-- ============================================================
-- UI
-- ============================================================
local ACCENT=Color3.fromRGB(255,140,0)
local BG=Color3.fromRGB(16,16,20)
local PANEL=Color3.fromRGB(24,24,30)
local ROW=Color3.fromRGB(32,32,40)
local TXT=Color3.fromRGB(215,215,220)
local SUBTXT=Color3.fromRGB(140,140,150)

local function corner(inst,r)
    local c=Instance.new("UICorner"); c.CornerRadius=UDim.new(0,r or 6); c.Parent=inst; return c
end

if getgenv().BozoHubGui then pcall(function() getgenv().BozoHubGui:Destroy() end) end
local gui=Instance.new("ScreenGui")
gui.Name="BozoHubUI"; gui.ResetOnSpawn=false; gui.IgnoreGuiInset=true
gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
gui.Parent=(gethui and gethui()) or CoreGui
getgenv().BozoHubGui=gui

local win=Instance.new("Frame")
win.Size=UDim2.new(0,560,0,640); win.Position=UDim2.new(0.5,-280,0.5,-320)
win.BackgroundColor3=BG; win.BorderSizePixel=0; win.Active=true; win.Draggable=true
win.Parent=gui; corner(win,12)
local ws=Instance.new("UIStroke"); ws.Color=Color3.fromRGB(45,45,55); ws.Thickness=1; ws.Parent=win

local header=Instance.new("Frame")
header.Size=UDim2.new(1,0,0,48); header.BackgroundColor3=PANEL; header.BorderSizePixel=0
header.Parent=win; corner(header,12)
local hm=Instance.new("Frame"); hm.Size=UDim2.new(1,0,0,14); hm.Position=UDim2.new(0,0,1,-14)
hm.BackgroundColor3=PANEL; hm.BorderSizePixel=0; hm.Parent=header

local dot=Instance.new("Frame"); dot.Size=UDim2.new(0,10,0,10); dot.Position=UDim2.new(0,18,0.5,-5)
dot.BackgroundColor3=ACCENT; dot.BorderSizePixel=0; dot.Parent=header; corner(dot,5)

local titleLbl=Instance.new("TextLabel")
titleLbl.Size=UDim2.new(0,220,1,0); titleLbl.Position=UDim2.new(0,38,0,0)
titleLbl.BackgroundTransparency=1; titleLbl.Text="BozoHub"; titleLbl.TextColor3=TXT
titleLbl.Font=Enum.Font.GothamBold; titleLbl.TextSize=18
titleLbl.TextXAlignment=Enum.TextXAlignment.Left; titleLbl.Parent=header

local keyLbl=Instance.new("TextLabel")
keyLbl.Size=UDim2.new(0,220,1,0); keyLbl.Position=UDim2.new(1,-260,0,0)
keyLbl.BackgroundTransparency=1; keyLbl.Text="toggle: "..State.MenuKey.Name
keyLbl.TextColor3=SUBTXT; keyLbl.Font=Enum.Font.Gotham; keyLbl.TextSize=11
keyLbl.TextXAlignment=Enum.TextXAlignment.Right; keyLbl.Parent=header

local closeBtn=Instance.new("TextButton")
closeBtn.Size=UDim2.new(0,30,0,30); closeBtn.Position=UDim2.new(1,-40,0.5,-15)
closeBtn.BackgroundColor3=ROW; closeBtn.BorderSizePixel=0; closeBtn.Text="×"
closeBtn.TextColor3=TXT; closeBtn.Font=Enum.Font.GothamBold; closeBtn.TextSize=18
closeBtn.Parent=header; corner(closeBtn,8)
closeBtn.Activated:Connect(function() gui.Enabled=false end)

local tabBar=Instance.new("Frame")
tabBar.Size=UDim2.new(1,-28,0,38); tabBar.Position=UDim2.new(0,14,0,60)
tabBar.BackgroundColor3=PANEL; tabBar.BorderSizePixel=0; tabBar.Parent=win; corner(tabBar,8)
local tabLayout=Instance.new("UIListLayout")
tabLayout.FillDirection=Enum.FillDirection.Horizontal
tabLayout.HorizontalFlex=Enum.UIFlexAlignment.Fill
tabLayout.Padding=UDim.new(0,4); tabLayout.SortOrder=Enum.SortOrder.LayoutOrder
tabLayout.Parent=tabBar
local tabPad=Instance.new("UIPadding")
tabPad.PaddingLeft=UDim.new(0,4); tabPad.PaddingRight=UDim.new(0,4)
tabPad.PaddingTop=UDim.new(0,4); tabPad.PaddingBottom=UDim.new(0,4); tabPad.Parent=tabBar

local content=Instance.new("Frame")
content.Size=UDim2.new(1,-28,1,-118); content.Position=UDim2.new(0,14,0,108)
content.BackgroundColor3=PANEL; content.BorderSizePixel=0; content.ClipsDescendants=true
content.Parent=win; corner(content,8)

local tabButtons,pages={},{}
local function makeTab(name,idx)
    local btn=Instance.new("TextButton")
    btn.Size=UDim2.new(0,0,1,0); btn.BackgroundColor3=ROW; btn.BorderSizePixel=0
    btn.Text=name; btn.TextColor3=SUBTXT; btn.Font=Enum.Font.GothamMedium
    btn.TextSize=12; btn.LayoutOrder=idx; btn.Parent=tabBar; corner(btn,6)
    local page=Instance.new("ScrollingFrame")
    page.Size=UDim2.new(1,0,1,0); page.BackgroundTransparency=1; page.BorderSizePixel=0
    page.ScrollBarThickness=3; page.ScrollBarImageColor3=ACCENT
    page.AutomaticCanvasSize=Enum.AutomaticSize.Y
    page.CanvasSize=UDim2.new(0,0,0,0); page.Visible=false; page.Parent=content
    local pad=Instance.new("UIPadding")
    pad.PaddingLeft=UDim.new(0,10); pad.PaddingRight=UDim.new(0,10)
    pad.PaddingTop=UDim.new(0,10); pad.PaddingBottom=UDim.new(0,10); pad.Parent=page
    local list=Instance.new("UIListLayout")
    list.SortOrder=Enum.SortOrder.LayoutOrder; list.Padding=UDim.new(0,6); list.Parent=page
    pages[idx]=page; tabButtons[idx]={btn=btn,page=page}
    return btn,page
end

local function selectTab(idx)
    for i,t in pairs(tabButtons) do
        local a=(i==idx)
        Tween:Create(t.btn,TweenInfo.new(0.18),{
            BackgroundColor3=a and ACCENT or ROW,
            TextColor3=a and Color3.fromRGB(20,20,20) or SUBTXT,
        }):Play()
        t.page.Visible=a
    end
end

local tVis,visPage=makeTab("Visuals",1)
local tSil,silPage=makeTab("Silent",2)
local tAim,aimPage=makeTab("Aimlock",3)
local tSet,setPage=makeTab("Settings",4)

tVis.Activated:Connect(function() selectTab(1) end)
tSil.Activated:Connect(function() selectTab(2) end)
tAim.Activated:Connect(function() selectTab(3) end)
tSet.Activated:Connect(function() selectTab(4) end)

local function makeSection(page,text)
    local lbl=Instance.new("TextLabel")
    lbl.Size=UDim2.new(1,0,0,22); lbl.BackgroundTransparency=1
    lbl.Text=text; lbl.TextColor3=ACCENT; lbl.Font=Enum.Font.GothamBold
    lbl.TextSize=12; lbl.TextXAlignment=Enum.TextXAlignment.Left; lbl.Parent=page
    return lbl
end

local function makeToggle(page,text,default,cb)
    local row=Instance.new("TextButton")
    row.Size=UDim2.new(1,0,0,34); row.BackgroundColor3=ROW; row.BorderSizePixel=0
    row.Text=""; row.AutoButtonColor=false; row.Parent=page; corner(row,6)
    local lbl=Instance.new("TextLabel")
    lbl.Size=UDim2.new(1,-64,1,0); lbl.Position=UDim2.new(0,12,0,0)
    lbl.BackgroundTransparency=1; lbl.Text=text; lbl.TextColor3=TXT
    lbl.Font=Enum.Font.Gotham; lbl.TextSize=13
    lbl.TextXAlignment=Enum.TextXAlignment.Left; lbl.Parent=row
    local sw=Instance.new("Frame")
    sw.Size=UDim2.new(0,38,0,20); sw.Position=UDim2.new(1,-50,0.5,-10)
    sw.BackgroundColor3=Color3.fromRGB(50,50,60); sw.BorderSizePixel=0; sw.Parent=row; corner(sw,10)
    local knob=Instance.new("Frame")
    knob.Size=UDim2.new(0,16,0,16); knob.Position=UDim2.new(0,2,0.5,-8)
    knob.BackgroundColor3=Color3.fromRGB(200,200,205); knob.BorderSizePixel=0; knob.Parent=sw; corner(knob,8)
    local state=default
    local function apply(anim)
        local info=TweenInfo.new(anim and 0.16 or 0,Enum.EasingStyle.Quad,Enum.EasingDirection.Out)
        Tween:Create(sw,info,{BackgroundColor3=state and ACCENT or Color3.fromRGB(50,50,60)}):Play()
        Tween:Create(knob,info,{
            Position=state and UDim2.new(1,-18,0.5,-8) or UDim2.new(0,2,0.5,-8),
            BackgroundColor3=state and Color3.fromRGB(20,20,20) or Color3.fromRGB(200,200,205),
        }):Play()
    end
    apply(false)
    row.Activated:Connect(function() state=not state; apply(true); cb(state) end)
    return row
end

local function makeSlider(page,text,minV,maxV,default,cb)
    local row=Instance.new("Frame")
    row.Size=UDim2.new(1,0,0,48); row.BackgroundColor3=ROW; row.BorderSizePixel=0
    row.Parent=page; corner(row,6)
    local lbl=Instance.new("TextLabel")
    lbl.Size=UDim2.new(1,-80,0,16); lbl.Position=UDim2.new(0,12,0,6)
    lbl.BackgroundTransparency=1; lbl.Text=text; lbl.TextColor3=TXT
    lbl.Font=Enum.Font.Gotham; lbl.TextSize=13
    lbl.TextXAlignment=Enum.TextXAlignment.Left; lbl.Parent=row
    local valLbl=Instance.new("TextLabel")
    valLbl.Size=UDim2.new(0,60,0,16); valLbl.Position=UDim2.new(1,-72,0,6)
    valLbl.BackgroundTransparency=1; valLbl.Text=tostring(default); valLbl.TextColor3=ACCENT
    valLbl.Font=Enum.Font.GothamMedium; valLbl.TextSize=12
    valLbl.TextXAlignment=Enum.TextXAlignment.Right; valLbl.Parent=row
    local track=Instance.new("Frame")
    track.Size=UDim2.new(1,-24,0,6); track.Position=UDim2.new(0,12,0,32)
    track.BackgroundColor3=Color3.fromRGB(45,45,55); track.BorderSizePixel=0; track.Parent=row; corner(track,3)
    local fill=Instance.new("Frame")
    fill.Size=UDim2.new((default-minV)/(maxV-minV),0,1,0)
    fill.BackgroundColor3=ACCENT; fill.BorderSizePixel=0; fill.Parent=track; corner(fill,3)
    local knob=Instance.new("Frame")
    knob.Size=UDim2.new(0,12,0,12); knob.AnchorPoint=Vector2.new(0.5,0.5)
    knob.Position=UDim2.new((default-minV)/(maxV-minV),0,0.5,0)
    knob.BackgroundColor3=Color3.fromRGB(240,240,245); knob.BorderSizePixel=0; knob.Parent=track; corner(knob,6)
    local hit=Instance.new("TextButton")
    hit.Size=UDim2.new(1,0,0,20); hit.Position=UDim2.new(0,0,0,24)
    hit.BackgroundTransparency=1; hit.Text=""; hit.AutoButtonColor=false; hit.Parent=row
    local dragging=false
    local function setVal(v,fire)
        v=math.clamp(v,minV,maxV)
        local pct=(v-minV)/(maxV-minV)
        fill.Size=UDim2.new(pct,0,1,0); knob.Position=UDim2.new(pct,0,0.5,0)
        local r=math.floor(v*10+0.5)/10
        valLbl.Text=tostring(r)
        if fire then cb(r) end
    end
    local function upd(px)
        local pct=math.clamp((px-hit.AbsolutePosition.X)/hit.AbsoluteSize.X,0,1)
        setVal(minV+pct*(maxV-minV),true)
    end
    hit.InputBegan:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
            dragging=true; upd(i.Position.X)
        end
    end)
    hit.InputEnded:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
            dragging=false
        end
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType==Enum.UserInputType.MouseMovement or i.UserInputType==Enum.UserInputType.Touch) then
            upd(i.Position.X)
        end
    end)
    setVal(default,false)
    return row
end

local function makeColor(page,text,default,cb)
    local row=Instance.new("Frame")
    row.Size=UDim2.new(1,0,0,92); row.BackgroundColor3=ROW; row.BorderSizePixel=0
    row.Parent=page; corner(row,6)
    local lbl=Instance.new("TextLabel")
    lbl.Size=UDim2.new(1,-80,0,16); lbl.Position=UDim2.new(0,12,0,6)
    lbl.BackgroundTransparency=1; lbl.Text=text; lbl.TextColor3=TXT
    lbl.Font=Enum.Font.Gotham; lbl.TextSize=13
    lbl.TextXAlignment=Enum.TextXAlignment.Left; lbl.Parent=row
    local preview=Instance.new("Frame")
    preview.Size=UDim2.new(0,40,0,16); preview.Position=UDim2.new(1,-52,0,6)
    preview.BackgroundColor3=default; preview.BorderSizePixel=0; preview.Parent=row; corner(preview,4)
    local c={R=default.R*255,G=default.G*255,B=default.B*255}
    local function apply()
        local col=Color3.fromRGB(c.R,c.G,c.B)
        preview.BackgroundColor3=col; cb(col)
    end
    local function sub(yy,key,color3)
        local tr=Instance.new("Frame")
        tr.Size=UDim2.new(1,-24,0,6); tr.Position=UDim2.new(0,12,0,yy)
        tr.BackgroundColor3=Color3.fromRGB(45,45,55); tr.BorderSizePixel=0; tr.Parent=row; corner(tr,3)
        local fl=Instance.new("Frame")
        fl.Size=UDim2.new(c[key]/255,0,1,0); fl.BackgroundColor3=color3; fl.BorderSizePixel=0
        fl.Parent=tr; corner(fl,3)
        local bt=Instance.new("TextButton")
        bt.Size=UDim2.new(1,0,0,16); bt.Position=UDim2.new(0,0,0,-5)
        bt.BackgroundTransparency=1; bt.Text=""; bt.AutoButtonColor=false; bt.Parent=tr
        local dr=false
        local function upd(px)
            local pct=math.clamp((px-bt.AbsolutePosition.X)/bt.AbsoluteSize.X,0,1)
            c[key]=pct*255; fl.Size=UDim2.new(pct,0,1,0); apply()
        end
        bt.InputBegan:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
                dr=true; upd(i.Position.X)
            end
        end)
        bt.InputEnded:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
                dr=false
            end
        end)
        UIS.InputChanged:Connect(function(i)
            if dr and (i.UserInputType==Enum.UserInputType.MouseMovement or i.UserInputType==Enum.UserInputType.Touch) then
                upd(i.Position.X)
            end
        end)
    end
    sub(30,"R",Color3.fromRGB(230,60,60))
    sub(48,"G",Color3.fromRGB(60,220,90))
    sub(66,"B",Color3.fromRGB(70,130,255))
    return row
end

-- ============ Visuals ============
makeSection(visPage,"ESP")
makeToggle(visPage,"ESP Enabled",false,function(v) State.ESP.Enabled=v end)
makeToggle(visPage,"Boxes",false,function(v) State.ESP.Boxes=v end)
makeToggle(visPage,"Names",false,function(v) State.ESP.Names=v end)
makeToggle(visPage,"Health Bar",false,function(v) State.ESP.HealthBar=v end)
makeToggle(visPage,"Tracers",false,function(v) State.ESP.Tracers=v end)
makeToggle(visPage,"Team Check",false,function(v) State.ESP.TeamCheck=v end)
makeSection(visPage,"NPC / BOTS")
makeToggle(visPage,"Show NPCs in ESP",false,function(v) State.ESP.NPCs=v end)
makeSection(visPage,"AJUSTES")
makeSlider(visPage,"Max Distance",100,3000,1200,function(v) State.ESP.MaxDistance=v end)
makeColor(visPage,"ESP Color",Color3.fromRGB(255,255,255),function(c) State.ESP.Color=c end)

-- ============ Silent ============
makeSection(silPage,"SILENT AIM")
makeToggle(silPage,"Silent Aim Enabled",false,function(v)
    State.Aim.Enabled=v; Silent._enabled=v; Silent._mode="silent"; State.Aim.Mode="Silent"
end)
makeToggle(silPage,"Wall Check",true,function(v) Silent._visibleCheck=v end)
makeToggle(silPage,"Team Check",true,function(v) Silent._teamCheck=v end)
makeToggle(silPage,"Head Only",true,function(v) Silent._targetMode=v and "head_only" or "custom_parts" end)
makeToggle(silPage,"Include NPCs in Aim",false,function(v) State.Aim.IncludeNPCs=v end)
makeToggle(silPage,"Hold To Aim",true,function(v) State.Aim.HoldToAim=v end)
makeSection(silPage,"FOV / HITCHANCE")
makeSlider(silPage,"FOV Radius",10,500,80,function(v)
    State.Aim.FOV=v; Silent._fovRadius=v; Silent._fovRadiusSq=v*v
end)
makeSlider(silPage,"Hitchance %",0,100,75,function(v)
    State.Aim.Hitchance=v; Silent._hitchance=v
end)
makeSlider(silPage,"Aim Max Distance",100,3000,1200,function(v) State.Aim.MaxDistance=v end)
makeToggle(silPage,"Show FOV Circle",true,function(v) State.Aim.ShowFOV=v end)
makeColor(silPage,"FOV Color",Color3.fromRGB(0,255,180),function(c)
    State.Aim.FOVColor=c; fovCircle.Color=c
end)

-- ============ Aimlock ============
makeSection(aimPage,"AIMLOCK")
makeToggle(aimPage,"Aimlock Enabled",false,function(v)
    State.Aim.Enabled=v; Silent._enabled=v; Silent._mode="aimlock"; State.Aim.Mode="Aimlock"
end)

local methodRow=Instance.new("Frame")
methodRow.Size=UDim2.new(1,0,0,36); methodRow.BackgroundColor3=ROW; methodRow.BorderSizePixel=0
methodRow.Parent=aimPage; corner(methodRow,6)
local methodLbl=Instance.new("TextLabel")
methodLbl.Size=UDim2.new(0,130,1,0); methodLbl.Position=UDim2.new(0,12,0,0)
methodLbl.BackgroundTransparency=1; methodLbl.Text="Method:"; methodLbl.TextColor3=TXT
methodLbl.Font=Enum.Font.Gotham; methodLbl.TextSize=13
methodLbl.TextXAlignment=Enum.TextXAlignment.Left; methodLbl.Parent=methodRow
local methodBtn=Instance.new("TextButton")
methodBtn.Size=UDim2.new(1,-150,0,24); methodBtn.Position=UDim2.new(0,140,0.5,-12)
methodBtn.BackgroundColor3=Color3.fromRGB(45,45,55); methodBtn.BorderSizePixel=0
methodBtn.Text=State.Aim.AimlockMethod; methodBtn.TextColor3=ACCENT
methodBtn.Font=Enum.Font.GothamMedium; methodBtn.TextSize=13
methodBtn.AutoButtonColor=false; methodBtn.Parent=methodRow; corner(methodBtn,5)
local methods={"Camera","Mouse"}; local methodIdx=1
methodBtn.Activated:Connect(function()
    methodIdx=methodIdx%#methods+1
    State.Aim.AimlockMethod=methods[methodIdx]
    methodBtn.Text=State.Aim.AimlockMethod
end)

makeToggle(aimPage,"Wall Check",true,function(v) Silent._visibleCheck=v end)
makeToggle(aimPage,"Team Check",true,function(v) Silent._teamCheck=v end)
makeToggle(aimPage,"Head Only",true,function(v) Silent._targetMode=v and "head_only" or "custom_parts" end)
makeToggle(aimPage,"Include NPCs in Aim",false,function(v) State.Aim.IncludeNPCs=v end)
makeToggle(aimPage,"Hold To Aim",true,function(v) State.Aim.HoldToAim=v end)
makeSection(aimPage,"FOV / SMOOTHNESS")
makeSlider(aimPage,"FOV Radius",10,500,80,function(v)
    State.Aim.FOV=v; Silent._fovRadius=v; Silent._fovRadiusSq=v*v
end)
makeSlider(aimPage,"Smoothness",1,20,6,function(v)
    State.Aim.Smoothness=v; Silent._smoothness=v
end)
makeSlider(aimPage,"Aim Max Distance",100,3000,1200,function(v) State.Aim.MaxDistance=v end)
makeToggle(aimPage,"Show FOV Circle",true,function(v) State.Aim.ShowFOV=v end)
makeColor(aimPage,"FOV Color",Color3.fromRGB(0,255,180),function(c)
    State.Aim.FOVColor=c; fovCircle.Color=c
end)

-- ============ Settings ============
makeSection(setPage,"FOV MODE")
local fovModeRow=Instance.new("Frame")
fovModeRow.Size=UDim2.new(1,0,0,36); fovModeRow.BackgroundColor3=ROW; fovModeRow.BorderSizePixel=0
fovModeRow.Parent=setPage; corner(fovModeRow,6)
local fovModeLbl=Instance.new("TextLabel")
fovModeLbl.Size=UDim2.new(0,130,1,0); fovModeLbl.Position=UDim2.new(0,12,0,0)
fovModeLbl.BackgroundTransparency=1; fovModeLbl.Text="FOV reference:"; fovModeLbl.TextColor3=TXT
fovModeLbl.Font=Enum.Font.Gotham; fovModeLbl.TextSize=13
fovModeLbl.TextXAlignment=Enum.TextXAlignment.Left; fovModeLbl.Parent=fovModeRow
local fovModeBtn=Instance.new("TextButton")
fovModeBtn.Size=UDim2.new(1,-150,0,24); fovModeBtn.Position=UDim2.new(0,140,0.5,-12)
fovModeBtn.BackgroundColor3=Color3.fromRGB(45,45,55); fovModeBtn.BorderSizePixel=0
fovModeBtn.Text=State.Aim.FOVMode; fovModeBtn.TextColor3=ACCENT
fovModeBtn.Font=Enum.Font.GothamMedium; fovModeBtn.TextSize=13
fovModeBtn.AutoButtonColor=false; fovModeBtn.Parent=fovModeRow; corner(fovModeBtn,5)
local fovModes={"Center","Cursor"}; local fovModeIdx=1
fovModeBtn.Activated:Connect(function()
    fovModeIdx=fovModeIdx%#fovModes+1
    State.Aim.FOVMode=fovModes[fovModeIdx]
    fovModeBtn.Text=State.Aim.FOVMode
end)

makeSection(setPage,"MENU KEYBIND")
local keyRow=Instance.new("Frame")
keyRow.Size=UDim2.new(1,0,0,46); keyRow.BackgroundColor3=ROW; keyRow.BorderSizePixel=0
keyRow.Parent=setPage; corner(keyRow,6)
local keyNameLbl=Instance.new("TextLabel")
keyNameLbl.Size=UDim2.new(1,-140,1,0); keyNameLbl.Position=UDim2.new(0,12,0,0)
keyNameLbl.BackgroundTransparency=1; keyNameLbl.Text="Menu toggle key: "..State.MenuKey.Name
keyNameLbl.TextColor3=TXT; keyNameLbl.Font=Enum.Font.Gotham; keyNameLbl.TextSize=13
keyNameLbl.TextXAlignment=Enum.TextXAlignment.Left; keyNameLbl.Parent=keyRow
local keyBtn=Instance.new("TextButton")
keyBtn.Size=UDim2.new(0,100,0,28); keyBtn.Position=UDim2.new(1,-112,0.5,-14)
keyBtn.BackgroundColor3=Color3.fromRGB(45,45,55); keyBtn.BorderSizePixel=0
keyBtn.Text="Change"; keyBtn.TextColor3=ACCENT; keyBtn.Font=Enum.Font.GothamMedium
keyBtn.TextSize=13; keyBtn.AutoButtonColor=false; keyBtn.Parent=keyRow; corner(keyBtn,5)

makeSection(setPage,"AIM KEYBIND")
local aimKeyRow=Instance.new("Frame")
aimKeyRow.Size=UDim2.new(1,0,0,46); aimKeyRow.BackgroundColor3=ROW; aimKeyRow.BorderSizePixel=0
aimKeyRow.Parent=setPage; corner(aimKeyRow,6)
local aimKeyLbl=Instance.new("TextLabel")
aimKeyLbl.Size=UDim2.new(1,-140,1,0); aimKeyLbl.Position=UDim2.new(0,12,0,0)
aimKeyLbl.BackgroundTransparency=1; aimKeyLbl.Text="Aim hold key: "..State.Aim.Keybind.Name
aimKeyLbl.TextColor3=TXT; aimKeyLbl.Font=Enum.Font.Gotham; aimKeyLbl.TextSize=13
aimKeyLbl.TextXAlignment=Enum.TextXAlignment.Left; aimKeyLbl.Parent=aimKeyRow
local aimKeyBtn=Instance.new("TextButton")
aimKeyBtn.Size=UDim2.new(0,100,0,28); aimKeyBtn.Position=UDim2.new(1,-112,0.5,-14)
aimKeyBtn.BackgroundColor3=Color3.fromRGB(45,45,55); aimKeyBtn.BorderSizePixel=0
aimKeyBtn.Text="Change"; aimKeyBtn.TextColor3=ACCENT; aimKeyBtn.Font=Enum.Font.GothamMedium
aimKeyBtn.TextSize=13; aimKeyBtn.AutoButtonColor=false; aimKeyBtn.Parent=aimKeyRow; corner(aimKeyBtn,5)

makeSection(setPage,"TRIGGER")
local trigRow=Instance.new("Frame")
trigRow.Size=UDim2.new(1,0,0,36); trigRow.BackgroundColor3=ROW; trigRow.BorderSizePixel=0
trigRow.Parent=setPage; corner(trigRow,6)
local trigLbl=Instance.new("TextLabel")
trigLbl.Size=UDim2.new(0,110,1,0); trigLbl.Position=UDim2.new(0,12,0,0)
trigLbl.BackgroundTransparency=1; trigLbl.Text="Trigger:"; trigLbl.TextColor3=TXT
trigLbl.Font=Enum.Font.Gotham; trigLbl.TextSize=13
trigLbl.TextXAlignment=Enum.TextXAlignment.Left; trigLbl.Parent=trigRow
local trigBtn=Instance.new("TextButton")
trigBtn.Size=UDim2.new(1,-140,0,24); trigBtn.Position=UDim2.new(0,120,0.5,-12)
trigBtn.BackgroundColor3=Color3.fromRGB(45,45,55); trigBtn.BorderSizePixel=0
trigBtn.Text=State.Aim.TriggerButton; trigBtn.TextColor3=ACCENT
trigBtn.Font=Enum.Font.GothamMedium; trigBtn.TextSize=13
trigBtn.AutoButtonColor=false; trigBtn.Parent=trigRow; corner(trigBtn,5)
local triggers={"MouseButton1","Always"}; local trigIdx=1
trigBtn.Activated:Connect(function()
    trigIdx=trigIdx%#triggers+1
    State.Aim.TriggerButton=triggers[trigIdx]
    trigBtn.Text=State.Aim.TriggerButton
end)

makeSection(setPage,"HOOK")
local statusLbl=Instance.new("TextLabel")
statusLbl.Size=UDim2.new(1,0,0,50); statusLbl.BackgroundColor3=ROW; statusLbl.BorderSizePixel=0
statusLbl.Text="Hook: cargando..."; statusLbl.TextColor3=SUBTXT
statusLbl.Font=Enum.Font.Gotham; statusLbl.TextSize=11; statusLbl.TextWrapped=true
statusLbl.Parent=setPage; corner(statusLbl,6)

local infoLbl=Instance.new("TextLabel")
infoLbl.Size=UDim2.new(1,0,0,80); infoLbl.BackgroundColor3=ROW; infoLbl.BorderSizePixel=0
infoLbl.Text="Todo arranca apagado. Silent usa hooks. Aimlock: Camera (CFrame hook) o Mouse (mousemoverel). FOV Cursor sigue al mouse."
infoLbl.TextColor3=TXT; infoLbl.Font=Enum.Font.Gotham; infoLbl.TextSize=12
infoLbl.TextWrapped=true; infoLbl.TextXAlignment=Enum.TextXAlignment.Left
infoLbl.Parent=setPage; corner(infoLbl,6)

selectTab(1)

Silent._enabled=false; State.Aim.Enabled=false
Silent._teamCheck=State.Aim.TeamCheck
Silent._visibleCheck=State.Aim.WallCheck
Silent._targetMode=State.Aim.HeadOnly and "head_only" or "custom_parts"
Silent._fovRadius=State.Aim.FOV; Silent._fovRadiusSq=State.Aim.FOV^2
Silent._hitchance=State.Aim.Hitchance; Silent._smoothness=State.Aim.Smoothness

local hookOk,hookErr=installAllStrategies()
local camHookOk = installCameraCFrameHook()
if hookOk then
    statusLbl.Text="Hook: OK ("..tostring(Silent._hookStrategy)..")"
    statusLbl.TextColor3=Color3.fromRGB(80,220,120)
else
    statusLbl.Text="Hook: sin stack — Aimlock sigue funcionando.\n"..tostring(hookErr)
    statusLbl.TextColor3=Color3.fromRGB(230,180,80)
end

local capturing=false; local capturingAim=false
keyBtn.Activated:Connect(function() capturing=true; keyBtn.Text="Press..." end)
aimKeyBtn.Activated:Connect(function() capturingAim=true; aimKeyBtn.Text="Press..." end)

UIS.InputBegan:Connect(function(input,gp)
    if input.UserInputType~=Enum.UserInputType.Keyboard then return end
    if capturing then
        capturing=false; State.MenuKey=input.KeyCode; keyBtn.Text="Change"
        keyNameLbl.Text="Menu toggle key: "..input.KeyCode.Name
        keyLbl.Text="toggle: "..input.KeyCode.Name
        return
    end
    if capturingAim then
        capturingAim=false; State.Aim.Keybind=input.KeyCode; aimKeyBtn.Text="Change"
        aimKeyLbl.Text="Aim hold key: "..input.KeyCode.Name
        return
    end
    if gp then return end
    if input.KeyCode==State.MenuKey then
        getgenv().BozoHubGui.Enabled=not getgenv().BozoHubGui.Enabled
    end
end)

getgenv().BozoHub={State=State,Silent=Silent,Gui=gui}
