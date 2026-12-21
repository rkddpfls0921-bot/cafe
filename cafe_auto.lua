-- 카페 알바 자동 (CafeAuto)
-- 사용법: 카페 기계 근처에 서서 ▶ 자동 켜기
-- 주문 카드의 다음 단계를 보고 기계를 누르고, 미니게임을 대신 합니다.
-- 그라인더/에스프레소: 액체 높이가 초록 구간 안에 들어오면 떼기/누르기
-- 우유 스팀: 끝날 때까지 연타 / 시럽: 컵을 끝날 때까지 탭
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local VIM = game:GetService("VirtualInputManager")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_CafeAuto_Cleanup then pcall(env.MC_CafeAuto_Cleanup) end
env.MC_CafeSyrupMap = env.MC_CafeSyrupMap or {}
local syrupMap = env.MC_CafeSyrupMap -- [맛 이름] = 시럽 기계 (한 번 배우면 기억)

local pg = p:WaitForChild("PlayerGui")
local parent = (gethui and gethui()) or pg
local conns = {}

local CAFE_GUI = "PartTimeCafeGui"
local TARGET = 0.45     -- 초록 구간 안 목표 지점 (0 = 아래 줄, 1 = 위 줄). 늦으면 낮추고, 이르면 높이기
local TAP_GAP = 0.15    -- 우유 스팀 연타 간격 (초)
local SYRUP_GAP = 0.3   -- 시럽 탭 간격 (초)

local FLAVOR_EN = {
    ["카라멜"] = "caramel", ["바닐라"] = "vanilla", ["헤이즐넛"] = "hazelnut",
    ["초코"] = "choco", ["초콜릿"] = "choco", ["모카"] = "mocha", ["딸기"] = "straw",
}

---------------------------------------------------------------
-- 화면
---------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_CafeAuto"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.Parent = parent

local frame = Instance.new("Frame", gui)
frame.Size = UDim2.new(0, 240, 0, 120)
frame.Position = UDim2.new(0, 10, 0, 120)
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

local toggleBtn = makeBtn("▶ 자동 켜기", 5, 150, GREEN)
local closeBtn = makeBtn("✖ 닫기", 160, 75, Color3.fromRGB(90, 40, 40))

local status = Instance.new("TextLabel", frame)
status.Size = UDim2.new(1, -10, 1, -45)
status.Position = UDim2.new(0, 5, 0, 40)
status.BackgroundTransparency = 1
status.TextColor3 = Color3.fromRGB(230, 230, 230)
status.Font = Enum.Font.Code
status.TextSize = 12
status.TextWrapped = true
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextYAlignment = Enum.TextYAlignment.Top
status.Text = "꺼짐"

local function setStatus(s) status.Text = s end

---------------------------------------------------------------
-- 읽기: 단계, 주문 카드, 기계, 액체 높이
---------------------------------------------------------------
local function cafeGui() return pg:FindFirstChild(CAFE_GUI) end

local function clean(s) return (s:gsub("<[^>]+>", "")) end

-- 미니게임 단계 제목 ("원두 갈기 · 그라인더"). GameBar가 꺼져 있으면 nil
local function stageTitle()
    local g = cafeGui()
    local bar = g and g:FindFirstChild("GameBar")
    if not (bar and bar.Visible) then return nil end
    for _, d in ipairs(bar:GetDescendants()) do
        if d:IsA("TextLabel") and d.Visible and d.Text:find("·") then return clean(d.Text) end
    end
    return ""
end

-- 주문 카드에서 아직 안 끝난 첫 단계
local function pendingStep()
    local g = cafeGui()
    local root = g and g:FindFirstChild("OrderRoot")
    local card = root and root:FindFirstChild("OrderCard")
    if not (card and card.Visible and root.Visible) then return nil end
    local f = card:FindFirstChild("Frame")
    if not f then return nil end
    local steps = {}
    for _, d in ipairs(f:GetDescendants()) do
        if d:IsA("TextLabel") and d.Visible then
            for line in clean(d.Text):gmatch("[^\n]+") do
                local n, rest = line:match("^%s*(%d+)%.%s*(.+)$")
                if n then
                    table.insert(steps, { n = tonumber(n), text = rest, done = rest:find("완료") ~= nil })
                end
            end
        end
    end
    table.sort(steps, function(a, b) return a.n < b.n end)
    for _, s in ipairs(steps) do
        if not s.done then return s.text end
    end
    return nil
end

local function stations()
    local pt = workspace:FindFirstChild("PartTime")
    local cafe = pt and pt:FindFirstChild("Cafe")
    return cafe and cafe:FindFirstChild("Stations")
end

local function hasText(inst, word)
    if not word then return false end
    local en = FLAVOR_EN[word]
    local function match(s)
        s = tostring(s)
        return s:find(word, 1, true) or (en and s:lower():find(en, 1, true))
    end
    if match(inst.Name) then return true end
    for _, v in pairs(inst:GetAttributes()) do if match(v) then return true end end
    for _, d in ipairs(inst:GetDescendants()) do
        if (d:IsA("TextLabel") or d:IsA("TextButton")) and match(d.Text) then return true end
        if d:IsA("StringValue") and match(d.Value) then return true end
        for _, v in pairs(d:GetAttributes()) do if match(v) then return true end end
    end
    return false
end

local function flavorOf(text)
    return text:match("·%s*(%S+)%s*시럽") or text:match("(%S+)%s*시럽")
end

-- 단계 글자 → 기계
local function stationFor(text)
    local st = stations()
    if not st then return nil, "Stations를 못 찾음" end
    if text:find("원두") or text:find("그라인더") then return st:FindFirstChild("Grinder") end
    if text:find("샷") or text:find("에스프레소") then return st:FindFirstChild("Espresso") end
    if text:find("우유") or text:find("스팀") then return st:FindFirstChild("Steam") end
    if text:find("시럽") then
        if text:find("바닐라") then return st:FindFirstChild("SyrupA") end
        if text:find("카라멜") or text:find("캬라멜") then return st:FindFirstChild("SyrupB") end
        local flavor = flavorOf(text)
        local known = flavor and syrupMap[flavor]
        if known and known.Parent then return known end
        for _, s in ipairs(st:GetChildren()) do
            if s.Name:lower():find("syrup") and hasText(s, flavor) then return s end
        end
        return nil, (flavor or "?") .. " 시럽 위치 모름\n직접 한 번 눌러 주면 기억해요"
    end
    return nil, "모르는 단계: " .. text
end

local function posOf(obj)
    if obj:IsA("BasePart") then return obj.Position end
    if obj:IsA("PVInstance") then return obj:GetPivot().Position end
    local part = obj:FindFirstChildWhichIsA("BasePart", true)
    return part and part.Position
end

local function screenPos(obj)
    local cam = workspace.CurrentCamera
    local pos = obj and posOf(obj)
    if not (cam and pos) then return nil end
    local v, on = cam:WorldToViewportPoint(pos)
    if not on then return nil end
    return v.X, v.Y
end

-- 컵 속 액체 높이와 초록 구간 (구간이 없으면 lo, hi = nil)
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

---------------------------------------------------------------
-- 입력
---------------------------------------------------------------
local held -- 누르고 있는 위치 (정리할 때 떼기)

local function press(x, y)
    VIM:SendMouseButtonEvent(x, y, 0, true, game, 0)
    held = { x, y }
end
local function release(x, y)
    VIM:SendMouseButtonEvent(x, y, 0, false, game, 0)
    held = nil
end
local function tap(x, y)
    press(x, y)
    task.wait(0.03)
    release(x, y)
end

local lastSyrup -- 마지막으로 누른 시럽 기계 (맛 배우기용)

local function clickStation(station)
    if station.Name:lower():find("syrup") then lastSyrup = station end
    local cd = station:FindFirstChildWhichIsA("ClickDetector", true)
    if cd and fireclickdetector and pcall(fireclickdetector, cd) then return true end
    local x, y = screenPos(station)
    if x then tap(x, y) return true end
    return false
end

-- 사용자가 시럽을 직접 눌렀을 때도 기억
local function watchSyrups()
    local st = stations()
    if not st then return end
    for _, s in ipairs(st:GetChildren()) do
        if s.Name:lower():find("syrup") then
            local cd = s:FindFirstChildWhichIsA("ClickDetector", true)
            if cd then
                table.insert(conns, cd.MouseClick:Connect(function() lastSyrup = s end))
            end
        end
    end
end
watchSyrups()

local function learnSyrup(title)
    local flavor = title:find("시럽") and flavorOf(title)
    if flavor and lastSyrup and not syrupMap[flavor] then
        syrupMap[flavor] = lastSyrup
    end
end

---------------------------------------------------------------
-- 미니게임
---------------------------------------------------------------
local enabled, running = false, true

local function sameStage(title) return enabled and running and stageTitle() == title end

local function reached(level, lo, hi)
    return level and lo and hi and level >= lo + (hi - lo) * TARGET
end

local function doGrinder(title, station)
    local x, y = screenPos(station)
    if not x then setStatus("그라인더가 화면에 안 보여요") task.wait(0.5) return end
    press(x, y)
    local t = os.clock()
    while sameStage(title) and os.clock() - t < 8 do
        if reached(measure()) then break end
        RunService.RenderStepped:Wait()
    end
    release(x, y)
end

local function doEspresso(title, station)
    local before = measure() or 0
    task.wait(0.3)
    local now = measure() or 0
    if now <= before + 0.001 then clickStation(station) end -- 아직 추출 전이면 시작
    local t = os.clock()
    while sameStage(title) and os.clock() - t < 10 do
        if reached(measure()) then
            clickStation(station) -- 멈추기
            return
        end
        RunService.RenderStepped:Wait()
    end
end

local function doSteam(title, station)
    local t = os.clock()
    while sameStage(title) and os.clock() - t < 15 do
        clickStation(station)
        task.wait(TAP_GAP)
    end
end

local function syrupCount(title)
    if title:find("바닐라") then return 2 end
    if title:find("카라멜") or title:find("캬라멜") then return 3 end
    return 12 -- 모르는 시럽: 단계가 끝날 때까지
end

local function doSyrup(title)
    local t, n, need = os.clock(), 0, syrupCount(title)
    while sameStage(title) and os.clock() - t < 8 and n < need do
        local play = workspace:FindFirstChild("PartTimeCafePlay")
        local target = play and (play:FindFirstChild("Body", true) or play:FindFirstChildWhichIsA("BasePart", true))
        local x, y = screenPos(target)
        if x then
            tap(x, y)
            n += 1
        end
        task.wait(SYRUP_GAP)
    end
end

local function playStage(title)
    if title:find("시럽") then return doSyrup(title) end
    local station, why = stationFor(title)
    if not station then setStatus(why) task.wait(0.5) return end
    if title:find("그라인더") or title:find("원두") then return doGrinder(title, station) end
    if title:find("에스프레소") or title:find("샷") then return doEspresso(title, station) end
    if title:find("스팀") or title:find("우유") then return doSteam(title, station) end
    setStatus("모르는 단계: " .. title)
    task.wait(0.5)
end

---------------------------------------------------------------
-- 메인 반복
---------------------------------------------------------------
task.spawn(function()
    local lastClickAt, lastStep, tries = 0, nil, 0
    while running do
        if not enabled then
            task.wait(0.3)
            continue
        end
        local title = stageTitle()
        if title and title ~= "" then
            learnSyrup(title)
            setStatus("미니게임: " .. title)
            local ok, err = pcall(playStage, title)
            if not ok then setStatus("오류: " .. tostring(err)) task.wait(1) end
            if held then release(held[1], held[2]) end
            local t = os.clock()
            while running and stageTitle() == title and os.clock() - t < 5 do task.wait(0.1) end
            tries = 0
        else
            local step = pendingStep()
            if not step then
                setStatus("켜짐 · 주문 기다리는 중")
            else
                local station, why = stationFor(step)
                if not station then
                    setStatus(why)
                elseif os.clock() - lastClickAt > 2 then
                    tries = (lastStep == step) and (tries + 1) or 0
                    lastStep = step
                    if tries >= 3 then
                        setStatus("기계가 반응 안 함: " .. step .. "\n기계 가까이 가 주세요")
                        tries = 0
                        lastClickAt = os.clock() + 2
                    else
                        clickStation(station)
                        lastClickAt = os.clock()
                        setStatus("기계 누름: " .. step)
                    end
                end
            end
            task.wait(0.15)
        end
    end
end)

---------------------------------------------------------------
-- 버튼
---------------------------------------------------------------
table.insert(conns, toggleBtn.Activated:Connect(function()
    enabled = not enabled
    if enabled then
        toggleBtn.Text = "■ 자동 끄기"
        toggleBtn.BackgroundColor3 = RED
        setStatus("켜짐")
    else
        toggleBtn.Text = "▶ 자동 켜기"
        toggleBtn.BackgroundColor3 = GREEN
        if held then release(held[1], held[2]) end
        setStatus("꺼짐")
    end
end))

env.MC_CafeAuto_Cleanup = function()
    enabled, running = false, false
    if held then pcall(release, held[1], held[2]) end
    for _, cn in ipairs(conns) do cn:Disconnect() end
    gui:Destroy()
end

table.insert(conns, closeBtn.Activated:Connect(function() env.MC_CafeAuto_Cleanup() end))

print("[카페 자동] 창 열림")
