-- 카페 알바 자동 · 컴퓨터 버전
-- 본체(cafe_auto.lua)를 마우스 입력 모드로 실행합니다. 기능은 패드 버전과 같아요.
local env = (getgenv and getgenv()) or {}
env.MC_CafePC = true
loadstring(game:HttpGet("https://raw.githubusercontent.com/rkddpfls0921-bot/cafe/main/cafe_auto.lua"))()
