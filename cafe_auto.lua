-- 카페 알바 자동 (CafeAuto) v2
-- 사용법: 카페 기계 근처에 서서 ▶ 자동 켜기
-- 주문 카드의 다음 단계를 읽어 기계를 누르고(미니게임 시작), 미니게임을 대신 합니다.
-- 입력 방식(신호/터치/마우스/fireclickdetector)을 차례로 시도해서
-- 실제로 반응한 방식을 기억해 씁니다.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local VIM = game:GetService("VirtualInputManager")
local GuiService = game:GetService("GuiService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_CafeAuto_Cleanup then pcall(env.MC_CafeAuto_Cleanup) end

local pg = p:WaitForChild("PlayerGui")
local parent = (gethui and gethui()) or pg
local conns = {}

local CAFE_GUI = "PartTimeCafeGui"
local TARGET = 0.05     -- 초록 구간 안 목표 지점 (0 = 아래 줄, 1 = 위 줄). 낮을수록 빨리 끝남. 모자라서 실패하면 높이기
local TAP_GAP = 0.02    -- 우유 스팀 연타 사이 쉬는 시간 (초). 누락되면 조금 늘리기
-- 컴퓨터/패드 구분. 컴퓨터 버전(cafe_auto_pc.lua)은 MC_CafePC = true로 실행함
-- 컴퓨터: 마우스로 누름 / 패드: 터치로 누름 (패드에서 마우스 입력은 캐릭터 조작을 막음)
local UIS = game:GetService("UserInputService")
local PC = env.MC_CafePC
if PC == nil then PC = UIS.KeyboardEnabled and not UIS.TouchEnabled end
env.MC_CafePC = nil -- 한 번만 적용 (다음에 패드 버전으로 실행해도 섞이지 않게)
local ALLOW_MOUSE = PC
local TAP = PC and 3 or 2 -- 기본 누르기 방식: 2 터치, 3 마우스
local STEAM_METHODS = { TAP } -- 스팀 연타 방식
local SYRUP_GAP = 0.1   -- 시럽 펌핑 간격 (초). 펌핑이 빠지면 늘리기
local SYRUP_TAP_GAP = 0.02 -- 시럽 연타 사이 쉬는 시간 (초). 펌핑이 빠지거나 넘치면 늘리기
local TOUCH_ID = 7      -- 가짜 터치 번호
local REAPPLY = true    -- 알바가 끝나면 휴대폰으로 카페 5분 알바에 다시 지원
local JOB_DURATION = "S5" -- 지원할 시간 버튼 (S1 = 1분, S3 = 3분, S5 = 5분)

---------------------------------------------------------------
-- 화면
---------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_CafeAuto"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.Parent = parent

local frame = Instance.new("Frame", gui)
frame.Size = UDim2.new(0, 250, 0, 175)
frame.Position = UDim2.new(0.5, -125, 0, 5) -- 화면 위쪽 가운데
frame.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
frame.BackgroundTransparency = 0.1
frame.BorderSizePixel = 0
frame.Active = true

local GREEN = Color3.fromRGB(30, 100, 30)
local RED = Color3.fromRGB(120, 40, 40)

local function makeBtn(text, x, w, color)
    local b = Instance.new("TextButton", frame)
    b.Size = UDim2.new(0, w, 0, 30)
    b.Position = UDim2.new(0, x, 0, 5)
    b.BackgroundColor3 = color
    b.BorderSizePixel = 0
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.Font = Enum.Font.SourceSansBold
    b.TextSize = 14
    b.Text = text
    return b
end

local toggleBtn = makeBtn("▶ 자동 켜기", 5, 160, GREEN)
local closeBtn = makeBtn("✖ 닫기", 170, 75, Color3.fromRGB(90, 40, 40))
local reapplyBtn = makeBtn("", 5, 240, Color3.fromRGB(50, 50, 90))
reapplyBtn.Position = UDim2.new(0, 5, 0, 40)
reapplyBtn.Size = UDim2.new(0, 240, 0, 26)
local function updateReapplyBtn()
    reapplyBtn.Text = REAPPLY and "🔁 알바 끝나면 다시 지원: 켬" or "🔁 알바 끝나면 다시 지원: 끔"
end
updateReapplyBtn()

local status = Instance.new("TextLabel", frame)
status.Size = UDim2.new(1, -10, 1, -75)
status.Position = UDim2.new(0, 5, 0, 70)
status.BackgroundTransparency = 1
status.TextColor3 = Color3.fromRGB(230, 230, 230)
status.Font = Enum.Font.Code
status.TextSize = 12
status.TextWrapped = true
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextYAlignment = Enum.TextYAlignment.Top
status.Text = "꺼짐"

local METHODS = { "신호", "터치", "마우스", "fireclickdetector" }
-- [동작 종류] = 반응한 입력 방식 번호 (1 신호, 2 터치, 3 마우스, 4 fireclickdetector)
-- 확인된 값으로 미리 채워 둠. 안 먹히면 자동으로 다른 방식을 찾음
local good = { start = 1, espresso = TAP, grinder = TAP }
local failCount = {}
local lastInfo = ""

local lastSummary = ""
local drink -- 지금 만드는 잔 시간 기록

local function setStatus(s)
    local m = {}
    for k, v in pairs(good) do table.insert(m, k .. "=" .. METHODS[v]) end
    status.Text = s .. (lastInfo ~= "" and ("\n" .. lastInfo) or "")
        .. (#m > 0 and ("\n입력: " .. table.concat(m, ", ")) or "")
        .. (lastSummary ~= "" and ("\n" .. lastSummary) or "")
end

---------------------------------------------------------------
-- 읽기: 단계, 주문 카드, 기계, 액체 높이
---------------------------------------------------------------
local function cafeGui() return pg:FindFirstChild(CAFE_GUI) end
local function clean(s) return (s:gsub("<[^>]+>", "")) end

local function stageTitle()
    local g = cafeGui()
    local bar = g and g:FindFirstChild("GameBar")
    if not (bar and bar.Visible) then return nil end
    for _, d in ipairs(bar:GetDescendants()) do
        if d:IsA("TextLabel") and d.Visible and d.Text:find("·") then return clean(d.Text) end
    end
    return ""
end

local KEYWORDS = { "원두", "그라인더", "샷", "에스프레소", "우유", "스팀", "시럽" }
local function hasKeyword(s)
    for _, k in ipairs(KEYWORDS) do if s:find(k) then return true end end
    return false
end

-- 주문 카드에서 아직 안 끝난 첫 단계 (+ 읽은 줄 수, 디버그용)
local function pendingStep()
    local g = cafeGui()
    local root = g and g:FindFirstChild("OrderRoot")
    if not root then return nil, 0 end
    local steps, raw = {}, 0
    for _, d in ipairs(root:GetDescendants()) do
        if d:IsA("TextLabel") and d.Text ~= "" then
            for line in clean(d.Text):gmatch("[^\n]+") do
                raw += 1
                local n, rest = line:match("^%s*(%d+)%s*[%.%)]%s*(.+)$")
                if n and rest and hasKeyword(rest) or (n and rest and rest:find("완료")) then
                    table.insert(steps, { n = tonumber(n), text = rest, done = rest:find("완료") ~= nil })
                end
            end
        end
    end
    table.sort(steps, function(a, b) return a.n < b.n end)
    for _, s in ipairs(steps) do
        if not s.done then return s.text, raw, #steps, s.n end
    end
    return nil, raw, #steps
end

local function stations()
    local pt = workspace:FindFirstChild("PartTime")
    local cafe = pt and pt:FindFirstChild("Cafe")
    return cafe and cafe:FindFirstChild("Stations")
end

local function stationFor(text)
    local st = stations()
    if not st then return nil, "Stations를 못 찾음" end
    if text:find("원두") or text:find("그라인더") then return st:FindFirstChild("Grinder") end
    if text:find("샷") or text:find("에스프레소") then return st:FindFirstChild("Espresso") end
    if text:find("우유") or text:find("스팀") then return st:FindFirstChild("Steam") end
    if text:find("바닐라") then return st:FindFirstChild("SyrupA") end
    if text:find("카라멜") or text:find("캬라멜") then return st:FindFirstChild("SyrupB") end
    return nil, "모르는 단계: " .. text
end

local function posOf(obj)
    if not obj then return nil end
    if obj:IsA("BasePart") then return obj.Position end
    if obj:IsA("PVInstance") then return obj:GetPivot().Position end
    local part = obj:FindFirstChildWhichIsA("BasePart", true)
    return part and part.Position
end

local function screenPos(obj)
    local cam = workspace.CurrentCamera
    local pos = posOf(obj)
    if not (cam and pos) then return nil end
    local v, on = cam:WorldToViewportPoint(pos)
    if not on then return nil end
    return v.X, v.Y
end

local function measure()
    local play = workspace:FindFirstChild("PartTimeCafePlay")
    local fill = play and play:FindFirstChild("Fill")
    if not fill then return nil end
    local axis = fill.CFrame.RightVector
    local level = fill.Size.X
    local bottom = fill.Position - axis * (level / 2)
    local lo, hi
    for _, z in ipairs(play:GetChildren()) do
        if z.Name == "ZoneLine" and z:IsA("BasePart") then
            local h = (z.Position - bottom):Dot(axis)
            lo = lo and math.min(lo, h) or h
            hi = hi and math.max(hi, h) or h
        end
    end
    return level, lo, hi
end

local function level() return (measure()) or 0 end

local function cupObj()
    local play = workspace:FindFirstChild("PartTimeCafePlay")
    return play and (play:FindFirstChild("Body", true) or play:FindFirstChildWhichIsA("BasePart", true))
end

---------------------------------------------------------------
-- 입력
---------------------------------------------------------------
local enabled, running = false, true
local held -- {방식, x, y}

local function pressAt(m, x, y)
    if m == 2 then
        pcall(function() VIM:SendTouchEvent(TOUCH_ID, 0, x, y) end)
    else
        pcall(function()
            VIM:SendMouseMoveEvent(x, y, game) -- 커서를 먼저 옮겨야 클릭 감지가 됨
            VIM:SendMouseButtonEvent(x, y, 0, true, game, 0)
        end)
    end
    held = { m, x, y }
end

local function releaseAt(m, x, y)
    if m == 2 then
        pcall(function() VIM:SendTouchEvent(TOUCH_ID, 2, x, y) end)
    else
        pcall(function() VIM:SendMouseButtonEvent(x, y, 0, false, game, 0) end)
    end
    held = nil
end

local function releaseHeld()
    if held then releaseAt(held[1], held[2], held[3]) end
end

local function tapAt(m, x, y)
    pressAt(m, x, y)
    task.wait(0.04)
    releaseAt(m, x, y)
end

-- 클라이언트 쪽 MouseClick 연결을 직접 실행
local function fireClientClick(cd)
    if firesignal and pcall(firesignal, cd.MouseClick, p) then return true end
    if not getconnections then return false end
    local ok, list = pcall(getconnections, cd.MouseClick)
    if not ok or type(list) ~= "table" or #list == 0 then return false end
    for _, c in ipairs(list) do
        local okf, f = pcall(function() return c.Function end)
        if okf and type(f) == "function" then
            task.spawn(f, p)
        else
            pcall(function() c:Fire(p) end)
        end
    end
    return true
end

-- 방식 m으로 대상 한 번 누르기
local function clickWith(m, obj)
    if m == 1 or m == 4 then
        local cd = obj and obj:FindFirstChildWhichIsA("ClickDetector", true)
        if not cd then return false end
        if m == 1 then return fireClientClick(cd) end
        if not fireclickdetector then return false end
        return (pcall(fireclickdetector, cd))
    end
    local x, y = screenPos(obj)
    if not x then return false end
    tapAt(m, x, y)
    return true
end

local function waitFor(cond, timeout)
    local t = os.clock()
    while os.clock() - t < timeout do
        if not (enabled and running) then return false end
        if cond() then return true end
        task.wait(0.03)
    end
    return false
end

-- 반응한 방식을 기억해 두고 먼저 쓰기. verify가 true를 돌려주면 성공
local function smartClick(kind, obj, verify, methods)
    methods = methods or (PC and { 1, 3, 2, 4 } or { 1, 2, 4 })
    local order = {}
    if good[kind] then table.insert(order, good[kind]) end
    for _, m in ipairs(methods) do
        if m ~= good[kind] then table.insert(order, m) end
    end
    for _, m in ipairs(order) do
        if not (enabled and running) then return false end
        if clickWith(m, obj) then
            lastInfo = kind .. ": " .. METHODS[m] .. " 시도"
            if verify() then
                good[kind] = m
                failCount[kind] = 0
                lastInfo = kind .. ": " .. METHODS[m] .. " 성공"
                return true
            end
        end
    end
    -- 기억한 방식은 두 번 연속 다 실패할 때만 잊기 (카드 갱신이 늦어서 한 번 헛누른 경우 대비)
    failCount[kind] = (failCount[kind] or 0) + 1
    if failCount[kind] >= 2 then
        good[kind] = nil
        failCount[kind] = 0
    end
    return false
end

local function growing(timeout)
    local a = level()
    return waitFor(function() return level() > a + 0.004 end, timeout)
end

local function reached()
    local lv, lo, hi = measure()
    return lv and lo and hi and lv >= lo + (hi - lo) * TARGET
end

---------------------------------------------------------------
-- 미니게임
---------------------------------------------------------------
local function sameStage(title) return enabled and running and stageTitle() == title end

-- 미니게임 제목이 뜬 뒤 컵(Fill)과 초록 줄이 실제로 나타날 때까지 기다림
local function playReady(needZone)
    return waitFor(function()
        local play = workspace:FindFirstChild("PartTimeCafePlay")
        local fill = play and play:FindFirstChild("Fill")
        if not fill then return false end
        if needZone then return play:FindFirstChild("ZoneLine") ~= nil end
        return true
    end, 3)
end

local function doGrinder(title, station)
    if not playReady(true) then lastInfo = "그라인더: 컵이 안 나타남" return false end
    local order = PC and { 3, 2 } or { 2 }
    local t0 = os.clock()
    while sameStage(title) and os.clock() - t0 < 4 do
        for _, m in ipairs(order) do
            local x, y = screenPos(station)
            if not x then lastInfo = "그라인더가 화면에 안 보임" task.wait(0.2) break end
            pressAt(m, x, y)
            lastInfo = "그라인더: " .. METHODS[m] .. " 누르는 중"
            if growing(0.35) then
                good.grinder = m
                local t = os.clock()
                while sameStage(title) and os.clock() - t < 8 do
                    if reached() then break end
                    RunService.RenderStepped:Wait()
                end
                releaseAt(m, x, y)
                lastInfo = "그라인더: 성공"
                return true
            end
            releaseAt(m, x, y) -- 아직 준비 전이면 떼고 바로 다시
            task.wait(0.1)
        end
    end
    lastInfo = "그라인더: 누르기가 안 먹힘"
    return false
end

local function doEspresso(title, station)
    if not playReady(true) then lastInfo = "에스프레소: 컵이 안 나타남" return false end
    local started = growing(0.15)
    local t0, tries = os.clock(), 0
    while not started and sameStage(title) and os.clock() - t0 < 4 do
        tries += 1
        if tries <= 2 then
            clickWith(good.espresso or TAP, station)
            started = growing(0.35)
        else
            started = smartClick("espresso", station, function() return growing(0.35) end)
        end
    end
    if not started then lastInfo = "에스프레소: 시작이 안 먹힘" return false end
    local t = os.clock()
    while sameStage(title) and os.clock() - t < 10 do
        if reached() then
            clickWith(good.espresso or TAP, station) -- 멈추기
            if sameStage(title) and growing(0.25) then
                smartClick("espresso", station, function()
                    return not sameStage(title) or not growing(0.25)
                end)
            end
            return true
        end
        RunService.RenderStepped:Wait()
    end
    return true
end

-- 우유 스팀: 확인 없이 바로 연타. 터치와 마우스를 번갈아 넣어서 횟수를 늘림
local function doSteam(title, station)
    if not playReady(false) then lastInfo = "스팀: 컵이 안 나타남" return false end
    local t, n = os.clock(), 0
    lastInfo = "스팀: 연타 중"
    while sameStage(title) and os.clock() - t < 15 do
        local x, y = screenPos(station)
        if not x then
            lastInfo = "스팀 노즐이 화면에 안 보임"
            task.wait(0.2)
        else
            for _, m in ipairs(STEAM_METHODS) do
                pressAt(m, x, y)
                task.wait()
                releaseAt(m, x, y)
                n += 1
            end
            task.wait(TAP_GAP)
        end
    end
    lastInfo = "스팀: " .. n .. "번 누름"
    return true
end

local function syrupCount(title)
    if title:find("바닐라") then return 2 end
    if title:find("카라멜") or title:find("캬라멜") then return 3 end
    return 12
end

local function pumpVerified(station)
    local ok = smartClick("syrup", cupObj(), function() return growing(0.6) end, PC and { 3, 2 } or { 2 })
    if not ok and station then
        ok = smartClick("syrupStation", station, function() return growing(0.6) end)
    end
    return ok
end

local function pumpFast(station)
    if good.syrupStation then return clickWith(good.syrupStation, station) end
    return clickWith(good.syrup or TAP, cupObj())
end

-- 시럽: 우유 스팀처럼 단계가 끝날 때까지 컵을 빠르게 연타
local function doSyrup(title, station)
    if not playReady(false) then lastInfo = "시럽: 컵이 안 나타남" return false end
    local t, n = os.clock(), 0
    local lastGrow, lastLv = os.clock(), level()
    lastInfo = "시럽: 연타 중"
    while sameStage(title) and os.clock() - t < 10 do
        local x, y = screenPos(cupObj())
        if not x then
            lastInfo = "시럽: 컵이 화면에 안 보임"
            task.wait(0.2)
        else
            pressAt(good.syrup or TAP, x, y)
            task.wait()
            releaseAt(good.syrup or TAP, x, y)
            n += 1
            task.wait(SYRUP_TAP_GAP)
            local lv = level()
            if lv > lastLv + 0.001 then lastGrow, lastLv = os.clock(), lv end
            -- 1.5초 동안 안 차오르면 시럽 기계 쪽을 눌러 보기
            if os.clock() - lastGrow > 1.5 and station then
                lastGrow = os.clock()
                smartClick("syrupStation", station, function() return growing(0.5) end)
            end
        end
    end
    lastInfo = "시럽: " .. n .. "번 누름"
    return true
end

local function playStage(title)
    local station = stationFor(title)
    if title:find("시럽") then return doSyrup(title, station) end
    if not station then lastInfo = "모르는 단계: " .. title task.wait(0.5) return false end
    if title:find("그라인더") or title:find("원두") then return doGrinder(title, station) end
    if title:find("에스프레소") or title:find("샷") then return doEspresso(title, station) end
    if title:find("스팀") or title:find("우유") then return doSteam(title, station) end
    lastInfo = "모르는 단계: " .. title
    task.wait(0.5)
    return false
end

---------------------------------------------------------------
-- 알바 다시 지원 (휴대폰 → 알바 → 카페 5분 → 지원하기 → 화살표 위치로 이동)
---------------------------------------------------------------
local homePos  -- 자동을 켠 자리 (알바 다시 시작 뒤 돌아올 곳)
local homeLook -- 그때 보던 방향

local function jobActive()
    local g = cafeGui()
    return g ~= nil and g.Enabled
end

local function isShown(o)
    local cur = o
    while cur and cur ~= pg do
        if cur:IsA("GuiObject") and not cur.Visible then return false end
        if cur:IsA("ScreenGui") and not cur.Enabled then return false end
        cur = cur.Parent
    end
    return cur == pg
end

local function guiCenter(b)
    local sg = b:FindFirstAncestorWhichIsA("ScreenGui")
    local inset = (sg and sg.IgnoreGuiInset) and Vector2.zero or GuiService:GetGuiInset()
    local c = b.AbsolutePosition + b.AbsoluteSize / 2 + inset
    return c.X, c.Y
end

-- 버튼의 겉모습 (눌러서 선택됐는지 비교용)
local function look(b)
    local t = {}
    local function add(o)
        pcall(function()
            if o:IsA("GuiObject") then table.insert(t, tostring(o.BackgroundColor3) .. o.BackgroundTransparency) end
            if o:IsA("TextLabel") or o:IsA("TextButton") then table.insert(t, tostring(o.TextColor3) .. o.Text) end
            if o:IsA("ImageLabel") or o:IsA("ImageButton") then table.insert(t, tostring(o.ImageColor3) .. o.Image) end
            if o:IsA("UIStroke") then table.insert(t, tostring(o.Color) .. o.Transparency .. tostring(o.Enabled)) end
            if o:IsA("GuiObject") then table.insert(t, tostring(o.Visible)) end
        end)
    end
    add(b)
    for _, d in ipairs(b:GetDescendants()) do add(d) end
    return table.concat(t, "|")
end

-- 화면 버튼 누르기: 신호 → 터치 순서로 시도하고 verify로 확인
local function pressGui(b, verify)
    local tries = {
        function() return firesignal and pcall(firesignal, b.MouseButton1Click) end,
        function() return firesignal and pcall(firesignal, b.Activated) end,
        function()
            if not isShown(b) then return false end
            local x, y = guiCenter(b)
            tapAt(TAP, x, y)
            return true
        end,
        function() return firesignal and pcall(firesignal, b.MouseButton1Down) end,
    }
    for _, try in ipairs(tries) do
        if not (enabled and running) then return false end
        local ok, did = pcall(try)
        if ok and did and verify() then return true end
    end
    return false
end

local function phoneParts()
    local hud = pg:FindFirstChild("MainHudGui")
    local side = hud and hud:FindFirstChild("SideBar")
    local btn = side and side:FindFirstChild("PhoneButton")
    local root = hud and hud:FindFirstChild("PhoneRoot")
    local win = root and root:FindFirstChild("PhoneWindow")
    local screen = win and win:FindFirstChild("Screen")
    local pages = screen and screen:FindFirstChild("Pages")
    return btn, root, pages
end

-- 휴대폰이 실제로 화면에 떠 있는지 (꺼지거나 화면 밖으로 내려가면 false)
local function phoneOpen()
    local _, root = phoneParts()
    if not (root and isShown(root)) then return false end
    local win = root:FindFirstChild("PhoneWindow") or root
    local cam = workspace.CurrentCamera
    local vh = cam and cam.ViewportSize.Y or 9999
    local top, bottom = win.AbsolutePosition.Y, win.AbsolutePosition.Y + win.AbsoluteSize.Y
    return bottom > 0 and top < vh
end

local function closePhone()
    -- 지원하기를 누르면 저절로 닫힐 수 있으니 먼저 잠깐 기다려 봄
    if not phoneOpen() or waitFor(function() return not phoneOpen() end, 0.8) then return end
    local btn = phoneParts()
    if btn then
        pressGui(btn, function() return waitFor(function() return not phoneOpen() end, 0.8) end)
    end
end

-- 알바 목록에서 카페 알바 칸 찾기
local function findCafeCard(page)
    for _, d in ipairs(page:GetDescendants()) do
        if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text:find("카페") then
            local cur = d.Parent
            while cur and cur ~= page do
                if cur:FindFirstChild("ApplyButton", true) then return cur end
                cur = cur.Parent
            end
        end
    end
    -- 지원하기 버튼이 하나뿐이면 그 칸
    local applies = {}
    for _, d in ipairs(page:GetDescendants()) do
        if d.Name == "ApplyButton" then table.insert(applies, d) end
    end
    if #applies == 1 then return applies[1].Parent end
    return nil
end

local function scrollTo(o)
    local sf = o:FindFirstAncestorWhichIsA("ScrollingFrame")
    if not sf then return end
    local y = o.AbsolutePosition.Y - sf.AbsolutePosition.Y + sf.CanvasPosition.Y
    sf.CanvasPosition = Vector2.new(sf.CanvasPosition.X, math.max(0, y - 10))
    task.wait(0.15)
end

local function walkTo(pos, done, timeout)
    local c = p.Character
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    local root = c and c:FindFirstChild("HumanoidRootPart")
    if not (hum and root) then return false end
    local t, issued = os.clock(), 0
    while running and enabled and os.clock() - t < timeout do
        if done and done() then return true end
        local flat = Vector3.new(pos.X, root.Position.Y, pos.Z)
        if (flat - root.Position).Magnitude < 1.5 then return true end
        if os.clock() - issued > 2 then
            hum:MoveTo(pos)
            issued = os.clock()
        end
        task.wait(0.1)
    end
    return done and done() or false
end

-- 알바가 끝나면 뜨는 결과 창의 "확인" 버튼 찾기
local function buttonText(b)
    local t = {}
    if b:IsA("TextButton") then table.insert(t, b.Text) end
    for _, d in ipairs(b:GetDescendants()) do
        if d:IsA("TextLabel") and d.Visible then table.insert(t, d.Text) end
    end
    return (table.concat(t, " "):gsub("<[^>]+>", ""))
end

local function findConfirm()
    local best, bestScore
    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("GuiButton") and not d:IsDescendantOf(gui) and buttonText(d):find("확인") and isShown(d) then
            local path = d:GetFullName():lower()
            local score = 1
            for _, w in ipairs({ "parttime", "result", "reward", "summary", "complete", "finish", "end" }) do
                if path:find(w, 1, true) then score = 2 break end
            end
            if not best or score > bestScore then best, bestScore = d, score end
        end
    end
    return best
end

local function pressConfirm()
    -- 결과 창이 뜰 때까지 최대 3초 기다리고, 여러 개 뜨면 차례로 닫기
    for i = 1, 3 do
        local cb
        local t = os.clock()
        local limit = (i == 1) and 3 or 0.6 -- 두 번째부터는 잠깐만 확인
        while running and enabled and os.clock() - t < limit do
            cb = findConfirm()
            if cb then break end
            task.wait(0.2)
        end
        if not cb then return end
        setStatus("다시 지원: 확인 버튼 누르는 중")
        pressGui(cb, function() return waitFor(function() return not isShown(cb) end, 1) end)
        task.wait(0.3)
    end
end

local function reapply()
    -- 0. 알바 결과 창의 확인 버튼
    pressConfirm()

    local phoneBtn, phoneRoot, pages = phoneParts()
    if not (phoneBtn and phoneRoot and pages) then return false, "휴대폰을 못 찾음" end

    -- 1. 휴대폰 열기
    setStatus("다시 지원: 휴대폰 여는 중")
    if not phoneRoot.Visible then
        if not pressGui(phoneBtn, function() return waitFor(function() return phoneRoot.Visible end, 1) end) then
            return false, "휴대폰이 안 열림"
        end
    end

    -- 2. 알바 앱
    setStatus("다시 지원: 알바 앱 여는 중")
    local function ptPage()
        local pp = pages:FindFirstChild("PartTime")
        return pp and pp.Visible and pp
    end
    -- 휴대폰은 켜면 홈 화면부터 나옴. 알바 페이지가 '보임'으로 남아 있을 수 있어서
    -- 홈 화면이 떠 있으면 항상 알바 앱을 누름
    local home = pages:FindFirstChild("Home")
    local app = home and home:FindFirstChild("PartTimeApp", true)
    waitFor(function() return home and isShown(home) end, 0.5) -- 홈 화면이 뜰 때까지 잠깐
    if home and isShown(home) then
        if not app then return false, "알바 앱을 못 찾음" end
        if not pressGui(app, function()
            return waitFor(function() return not isShown(home) and ptPage() ~= nil end, 1.5)
        end) then
            return false, "알바 앱이 안 열림"
        end
    elseif not ptPage() then
        return false, "휴대폰 화면을 못 읽음"
    end
    task.wait(0.2) -- 목록이 채워질 시간

    -- 3. 카페 알바 칸 → 5분 → 지원하기
    setStatus("다시 지원: 카페 알바 찾는 중")
    local page = ptPage()
    local card = page and findCafeCard(page)
    if not card then return false, "목록에서 카페 알바를 못 찾음" end
    scrollTo(card)
    local dur = card:FindFirstChild(JOB_DURATION, true)
    if dur then
        local before = look(dur)
        pressGui(dur, function() return waitFor(function() return look(dur) ~= before end, 0.4) end)
        task.wait(0.1)
    end
    local apply = card:FindFirstChild("ApplyButton", true)
    if not apply then return false, "지원하기 버튼을 못 찾음" end
    scrollTo(apply)
    setStatus("다시 지원: 지원하기 누르는 중")
    if not pressGui(apply, function()
        return waitFor(function() return workspace:FindFirstChild("PartTimeStartTarget") ~= nil or jobActive() end, 2)
    end) then
        return false, "지원하기가 안 먹힘"
    end

    -- 4. 화살표 위치로 이동 (지원하면 휴대폰은 저절로 닫힘)
    local target = workspace:FindFirstChild("PartTimeStartTarget")
    if target and not jobActive() then
        setStatus("다시 지원: 화살표 위치로 이동 중")
        walkTo(target.Position, jobActive, 15)
    end
    if not waitFor(jobActive, 3) then return false, "도착했는데 알바가 시작 안 됨" end

    -- 5. 일하던 자리로 돌아가기
    if homePos then
        setStatus("다시 지원: 자동 켠 자리로 돌아가는 중")
        task.wait(0.3) -- 알바 시작 연출 동안 잠깐
        if not walkTo(homePos, nil, 10) then
            return false, "자동 켠 자리로 못 돌아감"
        end
        -- 원래 보던 방향으로 몸 돌리기
        local c = p.Character
        local r = c and c:FindFirstChild("HumanoidRootPart")
        if r and homeLook and homeLook.Magnitude > 0.01 then
            r.CFrame = CFrame.lookAt(r.Position, r.Position + homeLook)
        end
    end
    return true
end

---------------------------------------------------------------
-- 메인 반복
---------------------------------------------------------------
task.spawn(function()
    local lastStation, lastEnd = nil, 0
    local offSince
    while running do
        if not enabled then
            task.wait(0.3)
            continue
        end
        -- 알바가 끝났으면 다시 지원
        if not jobActive() then
            offSince = offSince or os.clock()
            if not REAPPLY then
                setStatus("알바 중이 아님 (다시 지원 꺼짐)")
            elseif os.clock() - offSince > 1.5 then
                local ok, res, why = pcall(reapply)
                if not ok then
                    setStatus("다시 지원 오류: " .. tostring(res))
                    task.wait(3)
                elseif not res then
                    setStatus("다시 지원 실패: " .. tostring(why) .. "\n3초 뒤 다시 시도")
                    task.wait(3)
                else
                    lastSummary = "알바 다시 시작함"
                end
                offSince = nil
            else
                setStatus("알바 끝난 것 같음 · 확인 중")
            end
            task.wait(0.2)
            continue
        end
        offSince = nil
        local title = stageTitle()
        if title == "" then
            task.wait(0.03) -- 미니게임 창은 떴는데 제목이 아직
        elseif title then
            setStatus("미니게임: " .. title)
            local ps = os.clock()
            local ok, res = pcall(playStage, title)
            if not ok then lastInfo = "오류: " .. tostring(res) end
            releaseHeld()
            if ok and res then
                setStatus("미니게임 끝: " .. title)
                local t = os.clock()
                while running and enabled and stageTitle() == title and os.clock() - t < 5 do task.wait(0.03) end
                lastStation, lastEnd = stationFor(title), os.clock()
            else
                setStatus("다시 시도: " .. title)
                task.wait(0.1) -- 실패하면 기다리지 않고 바로 다시
            end
            if drink then drink.play += os.clock() - ps end
        else
            local step, raw, count, stepN = pendingStep()
            local station, why
            if step then station, why = stationFor(step) end
            if not step then
                setStatus(string.format("켜짐 · 주문 기다리는 중\n(카드 글자 %d줄, 단계 %d개)", raw or 0, count or 0))
                task.wait(0.1)
            elseif not station then
                setStatus(why)
                task.wait(0.5)
            elseif station == lastStation and os.clock() - lastEnd < 1.5 then
                -- 방금 끝낸 기계: 주문 카드에 (완료)가 아직 안 붙은 것. 잠깐 기다림
                task.wait(0.05)
            else
                setStatus("미니게임 시작: " .. step)
                if stepN == 1 or not drink then
                    if drink then
                        lastSummary = string.format("지난 잔 %.1f초 (미니게임 %.1f / 그 외 %.1f)",
                            os.clock() - drink.t0, drink.play, os.clock() - drink.t0 - drink.play)
                    end
                    drink = { t0 = os.clock(), play = 0 }
                end
                local wait = good.start and 0.8 or 1.2
                local ok = smartClick("start", station, function()
                    return waitFor(function() return stageTitle() ~= nil end, wait)
                end)
                if not ok then
                    setStatus("기계가 반응 안 함: " .. step .. "\n기계 가까이 가 주세요")
                    task.wait(1)
                end
            end
        end
    end
end)

---------------------------------------------------------------
-- 버튼
---------------------------------------------------------------
table.insert(conns, reapplyBtn.Activated:Connect(function()
    REAPPLY = not REAPPLY
    updateReapplyBtn()
end))

table.insert(conns, toggleBtn.Activated:Connect(function()
    enabled = not enabled
    if enabled then
        local c = p.Character
        local r = c and c:FindFirstChild("HumanoidRootPart")
        if r then
            homePos = r.Position -- 자동을 켠 자리를 일하는 자리로 기억
            homeLook = Vector3.new(r.CFrame.LookVector.X, 0, r.CFrame.LookVector.Z)
        end
        toggleBtn.Text = "■ 자동 끄기"
        toggleBtn.BackgroundColor3 = RED
        setStatus("켜짐")
    else
        toggleBtn.Text = "▶ 자동 켜기"
        toggleBtn.BackgroundColor3 = GREEN
        releaseHeld()
        setStatus("꺼짐")
    end
end))

env.MC_CafeAuto_Cleanup = function()
    enabled, running = false, false
    pcall(releaseHeld)
    for _, cn in ipairs(conns) do cn:Disconnect() end
    gui:Destroy()
end

table.insert(conns, closeBtn.Activated:Connect(function() env.MC_CafeAuto_Cleanup() end))

print("[카페 자동 v2] 창 열림 · " .. (PC and "컴퓨터" or "패드/모바일") .. " 모드")
