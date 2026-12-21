-- 카페 미니게임 입력 방식 찾기 (진단용, 원격 후킹 없음)
-- 사용법: ▶ 기록 시작 → 주문 하나를 끝까지 진행 → ■ 정지 → 📋 복사
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local PPS = game:GetService("ProximityPromptService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_InputCheck_Cleanup then pcall(env.MC_InputCheck_Cleanup) end

local pg = p:WaitForChild("PlayerGui")
local parent = (gethui and gethui()) or pg
local conns = {}

local CAFE_GUI = "PartTimeCafeGui"
local MAX_LINES = 150

---------------------------------------------------------------
-- 화면
---------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_InputCheck"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.Parent = parent

local frame = Instance.new("Frame", gui)
frame.Size = UDim2.new(0, 360, 0, 320)
frame.Position = UDim2.new(1, -370, 0.5, -160)
frame.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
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
    b.TextSize = 13
    b.Text = text
    return b
end

local startBtn = makeBtn("▶ 기록 시작", 5, 150, GREEN)
local copyBtn = makeBtn("📋 복사", 160, 95, Color3.fromRGB(50, 50, 90))
local closeBtn = makeBtn("✖ 닫기", 260, 95, Color3.fromRGB(90, 40, 40))

local scroll = Instance.new("ScrollingFrame", frame)
scroll.Size = UDim2.new(1, -10, 1, -45)
scroll.Position = UDim2.new(0, 5, 0, 40)
scroll.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 5
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y

local out = Instance.new("TextBox", scroll)
out.Size = UDim2.new(1, -8, 0, 0)
out.AutomaticSize = Enum.AutomaticSize.Y
out.BackgroundTransparency = 1
out.TextColor3 = Color3.fromRGB(230, 230, 230)
out.Font = Enum.Font.Code
out.TextSize = 12
out.TextWrapped = true
out.MultiLine = true
out.ClearTextOnFocus = false
out.TextEditable = true
out.TextXAlignment = Enum.TextXAlignment.Left
out.TextYAlignment = Enum.TextYAlignment.Top
out.Text = "주문 받기 직전에 ▶ 기록 시작을 누르세요."

local report = ""

---------------------------------------------------------------
-- 기록 도우미
---------------------------------------------------------------
local recording, session, t0 = false, 0, 0
local lines = {}
local lastText, lastIdx = nil, 0

local function short(obj)
    local ok, name = pcall(function() return obj:GetFullName() end)
    name = ok and name or tostring(obj)
    name = name:gsub("^.-PlayerGui%.", "")
    name = name:gsub("^Workspace%.", "W.")
    return name
end

local function stageText()
    local cafe = pg:FindFirstChild(CAFE_GUI)
    local bar = cafe and cafe:FindFirstChild("GameBar")
    if not (bar and bar.Visible) then return "-" end
    for _, d in ipairs(bar:GetDescendants()) do
        if d:IsA("TextLabel") and d.Visible and d.Text:find("·") then return d.Text end
    end
    return "?"
end

local function rec(text)
    if not recording then return end
    if text == lastText and lines[lastIdx] then
        lines[lastIdx].n += 1
        return
    end
    if #lines >= MAX_LINES then return end
    table.insert(lines, { t = os.clock() - t0, text = text, stage = stageText(), n = 1 })
    lastText, lastIdx = text, #lines
end

---------------------------------------------------------------
-- 1) 터치 입력: 위치, 그 위치의 UI, 그 방향 3D 파트
---------------------------------------------------------------
local function guiAt(x, y)
    local names = {}
    local inset = GuiService:GetGuiInset()
    local ok, list = pcall(function() return pg:GetGuiObjectsAtPosition(x, y + inset.Y) end)
    if ok then
        for _, o in ipairs(list) do
            if not o:IsDescendantOf(gui) then
                table.insert(names, short(o) .. "(" .. o.ClassName .. ")")
                if #names >= 3 then break end
            end
        end
    end
    return #names > 0 and table.concat(names, ", ") or "없음"
end

local function partAt(x, y)
    local cam = workspace.CurrentCamera
    if not cam then return "?" end
    local ray = cam:ScreenPointToRay(x, y)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { p.Character }
    local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
    if not hit then return "없음" end
    local part = hit.Instance
    local cd, node = nil, part
    for _ = 1, 3 do
        if not node then break end
        cd = node:FindFirstChildWhichIsA("ClickDetector")
        if cd then break end
        node = node.Parent
    end
    return short(part) .. (cd and (" [ClickDetector: " .. short(cd) .. "]") or "")
end

local function onInput(kind, input, gp)
    local t = input.UserInputType
    if t ~= Enum.UserInputType.Touch and t ~= Enum.UserInputType.MouseButton1 then return end
    local x, y = input.Position.X, input.Position.Y
    rec(string.format("[%s] (%.0f,%.0f) 게임처리=%s\n         UI: %s\n         3D: %s",
        kind, x, y, tostring(gp), guiAt(x, y), partAt(x, y)))
end

table.insert(conns, UIS.InputBegan:Connect(function(i, gp)
    if recording then pcall(onInput, "터치 시작", i, gp) end
end))
table.insert(conns, UIS.InputEnded:Connect(function(i, gp)
    if recording then pcall(onInput, "터치 끝", i, gp) end
end))

---------------------------------------------------------------
-- 2) 카페 GUI 버튼
---------------------------------------------------------------
local hookedBtns = {}
local function hookBtn(b)
    if hookedBtns[b] or not b:IsA("GuiButton") then return end
    hookedBtns[b] = true
    table.insert(conns, b.MouseButton1Down:Connect(function() rec("[버튼 눌림] " .. short(b)) end))
    table.insert(conns, b.MouseButton1Up:Connect(function() rec("[버튼 뗌] " .. short(b)) end))
    table.insert(conns, b.Activated:Connect(function() rec("[버튼 클릭] " .. short(b)) end))
end

local function hookCafeGui(g)
    for _, d in ipairs(g:GetDescendants()) do hookBtn(d) end
    table.insert(conns, g.DescendantAdded:Connect(hookBtn))
end
local cafe = pg:FindFirstChild(CAFE_GUI)
if cafe then hookCafeGui(cafe) end
table.insert(conns, pg.ChildAdded:Connect(function(g)
    if g.Name == CAFE_GUI then hookCafeGui(g) end
end))

---------------------------------------------------------------
-- 3) ClickDetector (경로에 cafe가 들어간 것, 나눠서 훑기)
---------------------------------------------------------------
local hookedCD = {}
local alive = true
local function hookCD(cd)
    if hookedCD[cd] or not cd:IsA("ClickDetector") then return end
    if not cd:GetFullName():lower():find("cafe", 1, true) then return end
    hookedCD[cd] = true
    table.insert(conns, cd.MouseClick:Connect(function() rec("[ClickDetector] " .. short(cd)) end))
end
task.spawn(function()
    local all = workspace:GetDescendants()
    for i, d in ipairs(all) do
        if not alive then return end
        if d:IsA("ClickDetector") then hookCD(d) end
        if i % 3000 == 0 then task.wait() end
    end
end)
table.insert(conns, workspace.DescendantAdded:Connect(function(d)
    if d:IsA("ClickDetector") then hookCD(d) end
end))

---------------------------------------------------------------
-- 4) ProximityPrompt
---------------------------------------------------------------
table.insert(conns, PPS.PromptTriggered:Connect(function(pr)
    rec("[Prompt 실행] " .. short(pr) .. " \"" .. pr.ActionText .. "\"")
end))
table.insert(conns, PPS.PromptButtonHoldBegan:Connect(function(pr) rec("[Prompt 누름] " .. short(pr)) end))
table.insert(conns, PPS.PromptButtonHoldEnded:Connect(function(pr) rec("[Prompt 뗌] " .. short(pr)) end))

---------------------------------------------------------------
-- 결과 정리
---------------------------------------------------------------
local function buildReport()
    local L = {}
    table.insert(L, string.format("=== 카페 입력 기록 (%.1f초, %d줄) ===", os.clock() - t0, #lines))
    table.insert(L, "형식: 시각 [종류] 내용 ×반복 / 단계별로 묶음")
    local lastStage
    for _, l in ipairs(lines) do
        if l.stage ~= lastStage then
            table.insert(L, "")
            table.insert(L, "── 단계: " .. l.stage)
            lastStage = l.stage
        end
        table.insert(L, string.format("%5.1fs %s%s", l.t, l.text, l.n > 1 and (" ×" .. l.n) or ""))
    end
    if #lines >= MAX_LINES then table.insert(L, "... (줄 수 제한)") end
    if #lines == 0 then table.insert(L, "기록된 입력 없음") end
    return table.concat(L, "\n")
end

---------------------------------------------------------------
-- 버튼
---------------------------------------------------------------
local function stopRecording()
    recording = false
    session += 1
    local ok, res = pcall(buildReport)
    report = ok and res or ("결과 만들기 실패: " .. tostring(res))
    out.Text = report
    print(report)
    startBtn.Text = "▶ 다시 기록"
    startBtn.BackgroundColor3 = GREEN
end

table.insert(conns, startBtn.Activated:Connect(function()
    if recording then
        stopRecording()
        return
    end
    table.clear(lines)
    lastText, lastIdx = nil, 0
    t0 = os.clock()
    session += 1
    local my = session
    startBtn.Text = "■ 정지"
    startBtn.BackgroundColor3 = RED
    task.defer(function() recording = true end) -- 시작 버튼 터치는 기록 안 함
    task.spawn(function()
        while session == my do
            if recording then
                out.Text = string.format("기록 중... %.0f초 / %d줄\n단계: %s\n주문이 끝나면 ■ 정지를 누르세요.",
                    os.clock() - t0, #lines, stageText())
            end
            task.wait(0.5)
        end
    end)
end))

table.insert(conns, copyBtn.Activated:Connect(function()
    if report == "" then return end
    local clip = setclipboard or toclipboard
        or (syn and syn.write_clipboard)
        or (Clipboard and Clipboard.set)
    local ok = false
    if clip then ok = pcall(clip, report) end
    if ok then
        copyBtn.Text = "✔ 복사됨"
    else
        local saved = false
        if writefile then saved = pcall(writefile, "cafe_input.txt", report) end
        copyBtn.Text = saved and "파일 저장됨" or "직접 복사"
        out.Text = report
        pcall(function() out:CaptureFocus() end)
        print(report)
    end
    task.delay(2, function() if copyBtn.Parent then copyBtn.Text = "📋 복사" end end)
end))

env.MC_InputCheck_Cleanup = function()
    recording = false
    alive = false
    session += 1
    for _, cn in ipairs(conns) do cn:Disconnect() end
    gui:Destroy()
end

table.insert(conns, closeBtn.Activated:Connect(function() env.MC_InputCheck_Cleanup() end))

print("[카페 입력 진단] 창 열림")
