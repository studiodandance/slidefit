-- SlideFit — https://github.com/studiodandance/slidefit
-- Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
-- License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
-- sf_proc.lua — 변환기를 OBS 밖 프로세스로 띄우고(낮은 우선순위·창 없음) 끝났는지 본다. OBS UI·렌더 스레드를 막지 않는다.
-- (ReadyToCue rtc_upd_net.lua 의 백그라운드 실행 부분을 일반 명령용으로 옮김, 2026-12-08)
--   윈도우: FFI CreateProcessW(CREATE_NO_WINDOW | BELOW_NORMAL_PRIORITY_CLASS). 표준 입출력 없음(결과는 변환기가 파일에 적음)
--   맥: sh 스크립트(<tag>.sh·.pid·.exit)로 `nice -n 10 <명령> &` 를 띄우고, 끝나면 종료 코드를 .exit 에 적는다. os.execute 는 run_sh 한 곳뿐.
-- start({ argv = {실행 파일, 인자...}, tag = 맥 보조 파일 경로 앞부분 }) -> 프로세스 | nil, 사유
-- poll(프로세스) -> nil(아직 도는 중) | 종료 코드 · kill(프로세스) · close(프로세스)(여러 번 안전). 오류는 던지지 않는다.
local ffi = require("ffi")
local fs = require("sf_fs")

local M = {}

local OS_WINDOWS = "Windows"
local CREATE_NO_WINDOW, BELOW_NORMAL_PRIORITY_CLASS = 0x08000000, 0x00004000
local WAIT_OBJECT_0, KILL_EXIT_CODE, KILL_WAIT_MS = 0, 1, 500
local CP_UTF8 = 65001
local MAC_NICE = "10"

-- CreateProcessW 는 업데이터(sf_upd_net)가 다른 구조체로도 선언한다. LuaJIT 은 같은 이름의 첫 선언만 쓰므로 여기서는 별명으로 선언한다
local CDEF_WIN = [[
typedef struct { uint32_t cb; uint16_t *lpReserved, *lpDesktop, *lpTitle;
  uint32_t dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
  uint16_t wShowWindow, cbReserved2; uint8_t* lpReserved2; void *hStdInput, *hStdOutput, *hStdError; } SfStartupInfo;
typedef struct { void *hProcess, *hThread; uint32_t dwProcessId, dwThreadId; } SfProcInfo;
int MultiByteToWideChar(uint32_t cp, uint32_t flags, const char* s, int n, uint16_t* out, int outn);
int CloseHandle(void* h);
int SfCreateProcess(const uint16_t* app, uint16_t* cmd, void* pa, void* ta, int inherit, uint32_t flags, void* env,
                    const uint16_t* cwd, SfStartupInfo* si, SfProcInfo* pi) __asm__("CreateProcessW");
uint32_t WaitForSingleObject(void* h, uint32_t ms);
int GetExitCodeProcess(void* h, uint32_t* code);
int TerminateProcess(void* h, uint32_t code);
]]

local active_backend = nil

-- ---------- 윈도우 ----------
local function utf16(k32, s)
  local n = k32.MultiByteToWideChar(CP_UTF8, 0, s, -1, nil, 0)
  local buf = ffi.new("uint16_t[?]", n)
  k32.MultiByteToWideChar(CP_UTF8, 0, s, -1, buf, n)
  return buf
end

-- 인자마다 큰따옴표로 감싼다(윈도우 경로에는 큰따옴표가 들어갈 수 없다). 끝의 \ 는 따옴표를 깨므로 / 로
function M.win_command_line(argv)
  local parts = {}
  for i, a in ipairs(argv) do parts[i] = '"' .. (a:gsub("\\+$", "")) .. '"' end
  return table.concat(parts, " ")
end

function M.make_win_backend(k32)
  pcall(ffi.cdef, CDEF_WIN)   -- 이미 선언돼 있으면 무시
  if not pcall(ffi.typeof, "SfStartupInfo") then return nil end
  local b = {}
  function b.spawn(spec)
    if not fs.exists(spec.argv[1]) then return nil, "program not found: " .. spec.argv[1] end
    local si = ffi.new("SfStartupInfo")
    si.cb = ffi.sizeof(si)
    local pi = ffi.new("SfProcInfo")
    local ok = k32.SfCreateProcess(nil, utf16(k32, M.win_command_line(spec.argv)), nil, nil, 0,
      CREATE_NO_WINDOW + BELOW_NORMAL_PRIORITY_CLASS, nil, nil, si, pi)
    if ok == 0 then return nil, "could not start the converter" end
    return { process = pi.hProcess, thread = pi.hThread, closed = false }
  end
  function b.exit_code(proc)
    if k32.WaitForSingleObject(proc.process, 0) ~= WAIT_OBJECT_0 then return nil end
    local code = ffi.new("uint32_t[1]")
    return k32.GetExitCodeProcess(proc.process, code) ~= 0 and tonumber(code[0]) or nil
  end
  function b.kill(proc)
    k32.TerminateProcess(proc.process, KILL_EXIT_CODE)
    k32.WaitForSingleObject(proc.process, KILL_WAIT_MS)
  end
  function b.close(proc)
    if proc.closed then return end
    proc.closed = true
    k32.CloseHandle(proc.thread)
    k32.CloseHandle(proc.process)
  end
  return b
end

-- ---------- 맥 ----------
local function shell_quote(s) return "'" .. s:gsub("'", "'\\''") .. "'" end
local function run_sh(command) return os.execute(command) end   -- os.execute 는 이 한 곳뿐

function M.mac_script(argv, pid_path, exit_path)
  local parts = { "nice", "-n", MAC_NICE }
  for _, a in ipairs(argv) do parts[#parts + 1] = shell_quote(a) end
  return table.concat({ table.concat(parts, " ") .. " </dev/null >/dev/null 2>&1 &", "echo $$ $! > " .. shell_quote(pid_path),
    "wait $!", "echo $? > " .. shell_quote(exit_path), "" }, "\n")
end

local function read_numbers(path, pattern)   -- 줄바꿈까지 적힌 것만 인정(쓰는 중인 파일을 반쯤 읽지 않음)
  local a, b = (fs.read(path) or ""):match(pattern)
  return tonumber(a), tonumber(b)
end

function M.make_mac_backend()
  local b = {}
  function b.spawn(spec)
    if not fs.exists(spec.argv[1]) then return nil, "program not found: " .. spec.argv[1] end
    local proc = { sh = spec.tag .. ".sh", pid = spec.tag .. ".pid", exit = spec.tag .. ".exit" }
    b.close(proc)   -- 앞선 찌꺼기 지우기
    if not fs.write(proc.sh, M.mac_script(spec.argv, proc.pid, proc.exit)) then return nil, "could not write the start script" end
    if run_sh("/bin/sh " .. shell_quote(proc.sh) .. " </dev/null >/dev/null 2>&1 &") ~= 0 then
      b.close(proc)
      return nil, "could not start the converter"
    end
    return proc
  end
  function b.exit_code(proc) return (read_numbers(proc.exit, "^(%d+)\n")) end
  function b.kill(proc)
    -- sh 를 먼저 끝내야 변환기가 죽은 뒤 .exit 를 다시 쓰지 않는다. 아직 pid 가 안 적혔으면 다음 poll 에서 다시 시도
    local sh_pid, child_pid = read_numbers(proc.pid, "^(%d+) (%d+)\n")
    if sh_pid then run_sh(string.format("kill %d %d >/dev/null 2>&1", sh_pid, child_pid)) end
    return sh_pid ~= nil
  end
  function b.close(proc)
    for _, path in ipairs({ proc.sh, proc.pid, proc.exit }) do fs.remove(path) end
  end
  return b
end

-- ---------- 공용 ----------
function M.set_backend(b) active_backend = b end   -- 시험 주입

local function backend()
  if active_backend then return active_backend end
  if jit.os == OS_WINDOWS then
    local ok, k32 = pcall(ffi.load, "kernel32")
    active_backend = ok and M.make_win_backend(k32) or nil
  else
    active_backend = M.make_mac_backend()
  end
  return active_backend
end

function M.is_windows() return jit.os == OS_WINDOWS end

function M.start(spec)
  local b = backend()
  if not b then return nil, "background processes are not available on this system" end
  local proc, why = b.spawn(spec)
  if not proc then return nil, why end
  return { proc = proc, backend = b, code = nil }
end

function M.poll(p)
  if p.code ~= nil then return p.code end
  local code = p.backend.exit_code(p.proc)
  if code ~= nil then
    p.code = code
    p.backend.close(p.proc)
  end
  return code
end

function M.kill(p)
  if p.code ~= nil then return end
  p.backend.kill(p.proc)
  p.code = KILL_EXIT_CODE
  p.backend.close(p.proc)
end

return M
