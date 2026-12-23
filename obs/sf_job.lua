-- SlideFit — https://github.com/studiodandance/slidefit
-- Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
-- License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
-- sf_job.lua — 변환 작업: 작업 파일(JSON) 쓰기 → 변환기 띄우기(sf_proc) → 결과 파일 읽어 진행·결과 만들기.
--
-- 작업 파일(UTF-8 JSON, 두 변환기 공용):
--   src·out(폴더) · recursive · prefix(파일 이름 앞 글자) · width·height · mode(crop|fit) · upscale · format(png|jpg)
--   · quality(1~100) · background(black|transparent) · result(결과 파일) · stamp(설정 요약 — 같으면 이미 변환한 사진 건너뜀)
--   · tasks([{src, dst}] — 있으면 src·out·recursive·prefix 대신 이 사진들만 변환하고, dst 가 원본보다 새것이면 건너뜀. sf_swap 이 정함)
--   · self(맥 변환기 자기 경로, 사진마다 자식 프로세스를 띄울 때 씀)
-- 결과 파일(UTF-8, 변환기가 한 줄씩 덧붙임, 칸 구분 = 탭):
--   TOTAL <n> / OK <원본> <결과> / SKIP <원본> <결과>(이미 변환됨) / FAIL <원본> <사유> / ERROR <사유> / END
-- 의존: sf_const · sf_fs · sf_proc (단방향)
local C = require("sf_const")
local fs = require("sf_fs")
local proc = require("sf_proc")

local M = {}

local function json_string(s)
  return '"' .. tostring(s):gsub('[%c"\\]', function(ch)
    if ch == '"' then return '\\"' elseif ch == "\\" then return "\\\\" end
    return string.format("\\u%04x", ch:byte())
  end) .. '"'
end

-- 키 순서를 고정해 같은 작업이면 같은 글이 나오게 한다(시험이 비교)
local JOB_KEYS = { "src", "out", "recursive", "prefix", "width", "height", "mode", "upscale", "format", "quality", "background",
  "result", "stamp", "self", "tasks" }
local function json_tasks(tasks)
  local parts = {}
  for _, t in ipairs(tasks) do parts[#parts + 1] = '{"src":' .. json_string(t.src) .. ',"dst":' .. json_string(t.dst) .. "}" end
  return "[" .. table.concat(parts, ",") .. "]"
end
function M.to_json(job)
  local parts = {}
  for _, k in ipairs(JOB_KEYS) do
    local v = job[k]
    if v ~= nil then
      local text = type(v) == "string" and json_string(v) or (type(v) == "boolean" and tostring(v)) or (type(v) == "table" and json_tasks(v)) or string.format("%d", v)
      parts[#parts + 1] = json_string(k) .. ":" .. text
    end
  end
  return "{" .. table.concat(parts, ",") .. "}"
end

-- 결과에 영향을 주는 설정 요약. 바뀌면 변환기가 전부 다시 만든다
function M.stamp(o)
  return table.concat({ o.width .. "x" .. o.height, o.mode, o.upscale and "up" or "noup", o.format,
    o.format == C.FORMAT_JPG and tostring(o.quality) or "-", o.background, o.prefix }, " ")
end

-- 결과 파일 글 → { total, ok, skip, fail, files = {결과 경로...}(OK·SKIP 순서대로), fails = {{src, why}...}, ended, error }
function M.parse(text)
  local r = { total = nil, ok = 0, skip = 0, fail = 0, files = {}, fails = {}, ended = false, error = nil }
  for line in (text or ""):gmatch("([^\n]*)\n") do   -- 줄바꿈까지 적힌 줄만(쓰는 중인 마지막 줄은 다음에)
    local kind, a, b = line:match("^(%u+)\t?([^\t]*)\t?(.*)$")
    if kind == "TOTAL" then r.total = tonumber(a)
    elseif kind == "OK" then r.ok = r.ok + 1; r.files[#r.files + 1] = b
    elseif kind == "SKIP" then r.skip = r.skip + 1; r.files[#r.files + 1] = b
    elseif kind == "FAIL" then r.fail = r.fail + 1; r.fails[#r.fails + 1] = { src = a, why = b }
    elseif kind == "ERROR" then r.error = a
    elseif kind == "END" then r.ended = true end
  end
  return r
end

local function converter_argv(code_dir, job_path)
  if proc.is_windows() then
    local ps = (os.getenv("SystemRoot") or C.SYSTEM_ROOT_DEFAULT) .. C.POWERSHELL_REL
    return { ps, "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", code_dir .. C.CONVERTER_WIN, job_path }
  end
  return { C.OSASCRIPT, "-l", "JavaScript", code_dir .. C.CONVERTER_MAC, job_path }
end

-- opts = 변환 설정(src·out·recursive·prefix·width·height·mode·upscale·format·quality·background)
-- env = { code_dir = 변환기 폴더(끝 /), work_dir = 작업 파일 폴더 }. 반환 = 작업 | nil, 사유
function M.start(opts, env)
  if not fs.mkdirs(env.work_dir) then return nil, "could not create the work folder" end
  local job = {}
  for k, v in pairs(opts) do job[k] = v end
  job.result = env.work_dir .. "/" .. C.RESULT_FILE
  job.stamp = M.stamp(opts)
  job.self = env.code_dir .. C.CONVERTER_MAC
  local job_path = env.work_dir .. "/" .. C.JOB_FILE
  fs.remove(job.result)
  if not fs.write(job_path, M.to_json(job)) then return nil, "could not write the job file" end
  local p, why = proc.start({ argv = converter_argv(env.code_dir, job_path), tag = env.work_dir .. "/" .. C.PROC_TAG })
  if not p then return nil, why end
  return { proc = p, result = job.result, cancelled = false }
end

-- 반환 = 상태("running"|"done"|"failed"|"cancelled"), 진행(parse 결과)
function M.poll(job)
  local progress = M.parse(fs.read(job.result))
  if job.cancelled then return "cancelled", progress end
  local code = proc.poll(job.proc)
  if code == nil then return "running", progress end
  progress = M.parse(fs.read(job.result))   -- 끝난 뒤 마지막 줄까지 다시
  if progress.ended and not progress.error then return "done", progress end
  return "failed", progress
end

function M.cancel(job)
  if job.cancelled then return end
  job.cancelled = true
  proc.kill(job.proc)
end

return M
