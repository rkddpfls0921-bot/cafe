-- 카페 알바 다시 지원하기 흐름 기록 (진단용)
-- 사용법: 알바가 끝나기 직전(또는 끝난 직후)에 ▶ 기록 시작
--        → 직접: 휴대폰 → 알바 → 스크롤 → 카페 5분 지원 → 화살표 따라 이동 → 첫 주문 뜰 때까지
--        → ■ 정지 → 📋 복사
local Players = game:GetService("Players")
local PPS = game:GetService("ProximityPromptService")
local p = Players.LocalPlayer
while not p do task.wait() p = Players.LocalPlayer end

local env = (getgenv and getgenv()) or {}
if env.MC_FlowCheck_Cleanup then pcall(env.MC_FlowCheck_Cleanup) end

local pg = p:WaitForChild("PlayerGui")
local parent = (gethui and gethui()) or pg
local conns = {}

local MAX_LINES = 220
local BIG = 120 -- 이보다 큰 창이 나타날 때만 기록 (픽셀)

---------------------------------------------------------------
-- 화면
---------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MultiControl_FlowCheck"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.Parent = parent

local frame = Instance.new("Frame", gui)
frame.Size = UDim2.new(0, 300, 0, 260)
frame.Position = UDim2.new(1, -310, 0, 60)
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

local startBtn = makeBtn("▶ 기록 시작", 5, 125, GREEN)
local copyBtn = makeBtn("📋 복사", 135, 80, Color3.fromRGB(50, 50, 90))
local closeBtn = makeBtn("✖ 닫기", 220, 75, Color3.fromRGB(90, 40, 40))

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
out.Text = "알바가 끝나기 직전에 ▶ 기록 시작을 누르고,\n다시 지원해서 첫 주문이 뜰 때까지 직접 해 주세요."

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

local function myPos()
    local c = p.Character
    local r = c and c:FindFirstChild("HumanoidRootPart")
    if not r then return "?" end
    local v = r.Position
    return string.format("(%.0f, %.0f, %.0f)", v.X, v.Y, v.Z)
end

local function rec(text)
    if not recording then return end
    if text == lastText and lines[lastIdx] then
        lines[lastIdx].n += 1
        return
    end
    if #lines >= MAX_LINES then return end
    table.insert(lines, { t = os.clock() - t0, text = text, n = 1 })
    lastText, lastIdx = text, #lines
end

-- 버튼에 보이는 글자 (자기 글자 또는 안의 TextLabel)
local function btnText(b)
    local t = {}
    if (b:IsA("TextButton")) and b.Text ~= "" then table.insert(t, b.Text) end
    for _, d in ipairs(b:GetDescendants()) do
        if d:IsA("TextLabel") and d.Visible and d.Text ~= "" then
            table.insert(t, d.Text)
            if #t >= 3 then break end
        end
    end
    local s = table.concat(t, " / "):gsub("<[^>]+>", ""):gsub("\n", " ")
    return s:sub(1, 60)
end

---------------------------------------------------------------
-- 1) 버튼 누름 (PlayerGui 전체)
---------------------------------------------------------------
local hooked = {}
local function hookBtn(b)
    if hooked[b] or not b:IsA("GuiButton") or b:IsDescendantOf(gui) then return end
    hooked[b] = true
    table.insert(conns, b.Activated:Connect(function()
        rec(string.format("[버튼] %s \"%s\" 내 위치 %s", short(b), btnText(b), myPos()))
    end))
end

---------------------------------------------------------------
-- 2) 큰 창이 나타남 / 3) 스크롤
---------------------------------------------------------------
local scrollTimers = {}
local function hookGui(d)
    if d:IsDescendantOf(gui) then return end
    if d:IsA("GuiButton") then hookBtn(d) end
    if d:IsA("Frame") or d:IsA("ScrollingFrame") or d:IsA("ImageLabel") then
        table.insert(conns, d:GetPropertyChangedSignal("Visible"):Connect(function()
            if d.Visible and d.AbsoluteSize.X >= BIG and d.AbsoluteSize.Y >= BIG then
                rec("[창 열림] " .. short(d))
            end
        end))
    end
    if d:IsA("ScrollingFrame") then
        table.insert(conns, d:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
            if not recording then return end
            local id = (scrollTimers[d] or 0) + 1
            scrollTimers[d] = id
            task.delay(0.5, function()
                if scrollTimers[d] == id then
                    local cp = d.CanvasPosition
                    rec(string.format("[스크롤] %s → (%d, %d) / 전체 높이 %d",
                        short(d), cp.X, cp.Y, d.AbsoluteCanvasSize.Y))
                end
            end)
        end))
    end
end

local function hookScreenGui(g)
    if g == gui then return end
    if g:IsA("ScreenGui") then
        table.insert(conns, g:GetPropertyChangedSignal("Enabled"):Connect(function()
            if g.Enabled then rec("[GUI 켜짐] " .. g.Name) end
        end))
    end
end

task.spawn(function()
    for i, d in ipairs(pg:GetDescendants()) do
        hookGui(d)
        if i % 2000 == 0 then task.wait() end
    end
end)
for _, g in ipairs(pg:GetChildren()) do hookScreenGui(g) end
table.insert(conns, pg.DescendantAdded:Connect(hookGui))
table.insert(conns, pg.ChildAdded:Connect(function(g)
    rec("[새 GUI] " .. g.Name)
    hookScreenGui(g)
end))

---------------------------------------------------------------
-- 4) 화살표/길 안내로 보이는 월드 오브젝트
---------------------------------------------------------------
local GUIDE_WORDS = { "arrow", "guide", "waypoint", "marker", "target", "nav", "path", "pointer", "beam", "goal", "dest" }
local function looksGuide(d)
    if d:IsA("Beam") or d:IsA("Highlight") or d:IsA("SelectionBox") then return true end
    local n = d.Name:lower()
    for _, w in ipairs(GUIDE_WORDS) do
        if n:find(w, 1, true) then return true end
    end
    return false
end

local function worldPos(d)
    local ok, v = pcall(function()
        if d:IsA("BasePart") then return d.Position end
        if d:IsA("Model") then return d:GetPivot().Position end
        if d:IsA("Beam") then
            local a = d.Attachment1 or d.Attachment0
            return a and a.WorldPosition
        end
        if d:IsA("Attachment") then return d.WorldPosition end
        local part = d.Parent
        if part and part:IsA("BasePart") then return part.Position end
        if d:IsA("BillboardGui") and d.Adornee then return d.Adornee.Position end
        return nil
    end)
    if ok and v then return string.format("(%.0f, %.0f, %.0f)", v.X, v.Y, v.Z) end
    return "?"
end

table.insert(conns, workspace.DescendantAdded:Connect(function(d)
    if not recording then return end
    if looksGuide(d) or d:IsA("BillboardGui") then
        rec(string.format("[월드 생김] %s (%s) 위치 %s", short(d), d.ClassName, worldPos(d)))
    end
end))

---------------------------------------------------------------
-- 5) ProximityPrompt / 6) 이동 경로
---------------------------------------------------------------
table.insert(conns, PPS.PromptShown:Connect(function(pr)
    rec(string.format("[Prompt 보임] %s \"%s\" 내 위치 %s", short(pr), pr.ActionText, myPos()))
end))
table.insert(conns, PPS.PromptTriggered:Connect(function(pr)
    rec(string.format("[Prompt 실행] %s \"%s\" 내 위치 %s", short(pr), pr.ActionText, myPos()))
end))

local lastPos
task.spawn(function()
    while gui.Parent do
        if recording then
            local c = p.Character
            local r = c and c:FindFirstChild("HumanoidRootPart")
            if r and (not lastPos or (r.Position - lastPos).Magnitude > 8) then
                lastPos = r.Position
                rec("[이동] " .. myPos())
            end
        end
        task.wait(1)
    end
end)

-- 카페 화면이 다시 뜨는 순간 (도착 확인)
local function watchCafe(g)
    local root = g:FindFirstChild("OrderRoot")
    if root then
        table.insert(conns, root:GetPropertyChangedSignal("Visible"):Connect(function()
            rec("[카페 주문창] " .. tostring(root.Visible) .. " 내 위치 " .. myPos())
        end))
    end
end
local cg = pg:FindFirstChild("PartTimeCafeGui")
if cg then watchCafe(cg) end
table.insert(conns, pg.ChildAdded:Connect(function(g)
    if g.Name == "PartTimeCafeGui" then
        rec("[카페 GUI 생김] 내 위치 " .. myPos())
        watchCafe(g)
    end
end))
table.insert(conns, pg.ChildRemoved:Connect(function(g)
    if g.Name == "PartTimeCafeGui" or g.Name == "PartTimeGui" then
        rec("[GUI 사라짐] " .. g.Name .. " 내 위치 " .. myPos())
    end
end))

---------------------------------------------------------------
-- 결과 정리
---------------------------------------------------------------
local function buildReport()
    local L = {}
    table.insert(L, string.format("=== 알바 다시 지원 흐름 (%.1f초, %d줄) ===", os.clock() - t0, #lines))
    for _, l in ipairs(lines) do
        table.insert(L, string.format("%5.1fs %s%s", l.t, l.text, l.n > 1 and (" ×" .. l.n) or ""))
    end
    if #lines >= MAX_LINES then table.insert(L, "... (줄 수 제한)") end
    if #lines == 0 then table.insert(L, "기록 없음") end
    return table.concat(L, "\n")
end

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
    if recording then stopRecording() return end
    table.clear(lines)
    lastText, lastIdx, lastPos = nil, 0, nil
    t0 = os.clock()
    session += 1
    local my = session
    startBtn.Text = "■ 정지"
    startBtn.BackgroundColor3 = RED
    task.defer(function() recording = true rec("[시작] 내 위치 " .. myPos()) end)
    task.spawn(function()
        while session == my do
            if recording then
                out.Text = string.format("기록 중... %.0f초 / %d줄\n첫 주문이 뜨면 ■ 정지", os.clock() - t0, #lines)
            end
            task.wait(0.5)
        end
    end)
end))

table.insert(conns, copyBtn.Activated:Connect(function()
    if report == "" then return end
    local clip = setclipboard or toclipboard or (syn and syn.write_clipboard) or (Clipboard and Clipboard.set)
    local ok = false
    if clip then ok = pcall(clip, report) end
    if ok then
        copyBtn.Text = "✔ 복사됨"
    else
        local saved = false
        if writefile then saved = pcall(writefile, "cafe_flow.txt", report) end
        copyBtn.Text = saved and "파일 저장됨" or "직접 복사"
        out.Text = report
        pcall(function() out:CaptureFocus() end)
    end
    task.delay(2, function() if copyBtn.Parent then copyBtn.Text = "📋 복사" end end)
end))

env.MC_FlowCheck_Cleanup = function()
    recording = false
    session += 1
    for _, cn in ipairs(conns) do cn:Disconnect() end
    gui:Destroy()
end
table.insert(conns, closeBtn.Activated:Connect(function() env.MC_FlowCheck_Cleanup() end))

print("[알바 흐름 진단] 창 열림")
