-- SlideFit — https://github.com/studiodandance/slidefit
-- Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
-- License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
-- test_win_ffi.lua — 변환기(sf_proc)와 업데이터(sf_upd_net)가 한 Lua 안에서 어느 순서로 프로세스를 띄워도 되는지
-- (v1.1.0 까지: CreateProcessW 를 다른 구조체로 두 번 선언해, 업데이트 확인이 먼저 돌면 변환이 오류로 멈춤)
-- 사용: luajit test_win_ffi.lua <obs 폴더(끝 /)> <가짜 kernel32> <임시 폴더> <proc|net(먼저 띄울 쪽)>
package.path = arg[1] .. "?.lua;" .. package.path
local ffi = require("ffi")
local k32 = ffi.load(arg[2])
local EXE = "/bin/sh"   -- 있는 파일이면 된다(실제로 띄우지 않음)
local run = {}
function run.proc()
  local b = assert(require("sf_proc").make_win_backend(k32))
  local p = assert(b.spawn({ argv = { EXE, "x" } }))
  assert(b.exit_code(p) == 0)
  b.kill(p); b.close(p)
end
function run.net()
  local b = assert(require("sf_upd_net").make_win_backend(k32, { curl = EXE }))
  local p = assert(b.spawn({ argv = { "-s" }, url = "https://github.com/x", out = arg[3] .. "/o" }))
  assert(b.exit_code(p) == 0)
  b.kill(p); b.close(p)
end
local first = arg[4]
run[first]()
run[first == "proc" and "net" or "proc"]()
print("PASS")
