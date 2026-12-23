-- SlideFit — https://github.com/studiodandance/slidefit
-- Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
-- License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
-- slidefit.lua — 사진을 한 크기로 맞춰(자르기·여백) 이미지 슬라이드 쇼에 넣는 OBS 스크립트 (진입점: 도구 > 스크립트에 이 파일만 추가)
--
-- 흐름: '변환하고 넣기' → sf_job 이 작업 파일을 쓰고 OS 변환기(윈도우 PowerShell·맥 osascript)를 OBS 밖에서 띄움
--   → 타이머(POLL_MS)가 결과 파일을 읽다가 끝나면 sf_slides 가 슬라이드 쇼 목록을 채운다. OBS 는 기다리지 않는다.
-- 스크립트 창은 콜백(버튼·칸 변경)이 true 를 돌려줄 때만 다시 그려진다 → 진행은 '진행 상황 보기'로, 끝나면 슬라이드 쇼가 바로 바뀜.
-- 모듈: sf_const(상수) · sf_i18n(문구) · sf_util(로그) · sf_ui(칸·옵션) · sf_slides(슬라이드 쇼) · sf_swap(든 사진 바꾸기) · sf_job(작업)
--   · sf_proc(프로세스) · sf_fs·sf_libobs(UTF-8 파일) · sf_version(판). 변환기 = sf_convert_win.ps1 · sf_convert_mac.js
--   · sf_upd_ui 와 그 아래 sf_upd*(자동 업데이트, ReadyToCue 에서 이식 — 스텁 stub/slidefit.lua 로 설치했을 때만)
local obs = obslua

-- [sf-boot] begin
-- 한글 폴더 require 로더(ReadyToCue rtc-boot 와 같은 방식). LuaJIT 표준 검색기는 ANSI fopen 이라 윈도우 한글 경로에서 실패한다
-- → 'sf_' 모듈만 libobs 의 UTF-8 읽기(FFI)로 읽는 검색기를 2번 자리에 둔다. 읽기 수단이 없으면 표준 검색기(영문 폴더만 됨)로.
do
  local ffi = require("ffi")
  local dir = SF_CODE_DIR or script_path()   -- 스텁이 고른 판 폴더(끝 /), 없으면 이 파일 폴더
  pcall(ffi.cdef, "char *os_quick_read_utf8_file(const char *path); void bfree(void *ptr);")
  local function usable(lib) return (pcall(function() return lib.os_quick_read_utf8_file, lib.bfree end)) end
  local function pick_lib()
    if usable(ffi.C) then return ffi.C end
    local ok, lib = pcall(ffi.load, "obs")
    if ok and usable(lib) then return lib end
    ok, lib = pcall(ffi.load, "/Applications/OBS.app/Contents/Frameworks/libobs.framework/libobs")
    if ok and usable(lib) then return lib end
    return nil
  end
  local lib = pick_lib()
  local function read(path)
    if lib == nil then return nil end
    local p = lib.os_quick_read_utf8_file(path)
    if p == nil then return nil end
    local s = ffi.string(p)
    lib.bfree(p)
    return s
  end
  table.insert(package.loaders, 2, function(name)
    if name:sub(1, 3) ~= "sf_" then return "\n\tnot an sf_ module: " .. name end
    local path = dir .. name .. ".lua"
    local src = read(path)
    if src == nil then return "\n\tUTF-8 reader failed: " .. path end
    local fn, err = loadstring(src, "@" .. path)
    if fn == nil then return assert(false, err) end   -- error() 는 OBS 가 무력화하므로 assert
    return fn
  end)
  package.path = dir .. "?.lua;" .. package.path
end
-- [sf-boot] end

local C = require("sf_const")
local T = require("sf_i18n")
local U = require("sf_util")
local UI = require("sf_ui")
local J = require("sf_job")
local slides = require("sf_slides")
local swap = require("sf_swap")
local V = require("sf_version")

local CODE_DIR = SF_CODE_DIR or script_path()                         -- 변환기가 있는 폴더(끝 /)
local WORK_DIR = script_path():gsub("[/\\]$", "") .. "/" .. C.WORK_DIR   -- 작업 파일 폴더(설치 폴더 안)

local cfg = nil       -- 스크립트 설정(obs_data)
local job = nil       -- 돌고 있는 변환 { run = sf_job 작업, opts = UI.options 결과 }
local hotkey_id = nil

-- 자동 업데이트 묶음(스텁으로 설치했을 때만). 오류가 나도 본 기능을 막지 않게 모두 pcall
local upd_ui = nil
if SF_STUB_VERSION ~= nil then
  local install_dir = script_path():gsub("[/\\]$", "")
  local ok, mod = pcall(require, "sf_upd_ui")
  if ok then ok, mod = pcall(mod.new, { obs = obs, dir = install_dir .. "/update", code_dir = SF_CODE_DIR,
    core_version = V.VERSION, stub_version = SF_STUB_VERSION, now = os.time,
    on_touch = function(props) UI.sync(props, cfg) end }) end   -- 업데이트 묶음을 건드려도 슬라이드 쇼 목록이 최신으로
  if ok then upd_ui = mod else U.warn("could not load the updater: %s", tostring(mod)) end
end
local function with_updater(method, ...)
  if upd_ui == nil then return end
  local ok, err = pcall(upd_ui[method], ...)
  if not ok then U.warn("updater error (%s): %s", method, tostring(err)) end
end

local function set_status(text)
  if cfg ~= nil then obs.obs_data_set_string(cfg, C.K_STATUS, text) end
end

local function fails_text(progress)
  local parts = {}
  for i, f in ipairs(progress.fails) do
    U.warn("could not convert %s: %s", f.src, f.why)
    if i <= C.FAIL_SHOW_MAX then parts[#parts + 1] = T.t("status_fail_item", f.src:match("[^/\\]+$") or f.src, f.why) end
  end
  if #progress.fails > C.FAIL_SHOW_MAX then parts[#parts + 1] = T.t("status_fail_more", #progress.fails - C.FAIL_SHOW_MAX) end
  return table.concat(parts)
end

-- 끝난 변환 정리: 상태 글 + (다 됐으면) 슬라이드 쇼 채우기
local function finish(state, progress)
  local opts = job.opts
  job = nil
  if state == "cancelled" then
    set_status(T.t("status_cancelled"))
    U.log("cancelled")
    return
  end
  if state == "failed" then
    set_status(T.t("status_failed", progress.error or "exit before the end") .. fails_text(progress))
    U.warn("converter stopped: %s", progress.error or "exit before the end")
    return
  end
  if (progress.total or 0) == 0 then
    set_status(T.t("status_no_photos"))
    return
  end
  local text = T.t("status_done", progress.ok, progress.skip, progress.fail)
  if opts.plan ~= nil then
    local sum = swap.apply(opts.plan, progress.files)
    text = text .. T.t("status_swapped", sum.shows, sum.photos)
    if sum.missing > 0 then text = text .. T.t("status_fill_failed", "slideshow source not found") end
  elseif opts.target ~= C.TARGET_NONE and #progress.files > 0 then
    local count, name = slides.fill(opts.target, progress.files, opts.insert)
    text = text .. (count and T.t("status_filled", name, count) or T.t("status_fill_failed", name))
  else
    text = text .. T.t("status_saved_in", opts.job.out)
  end
  set_status(text .. fails_text(progress))
  U.log("done: %d converted, %d up to date, %d failed → %s", progress.ok, progress.skip, progress.fail, opts.job.out or "slideshow photos")
end

local function tick()
  if job == nil then return end
  local state, progress = J.poll(job.run)
  if state ~= "running" then finish(state, progress) end
end

local function on_run(props)
  if job ~= nil then
    set_status(T.t("status_busy"))
    return UI.sync(props, cfg)
  end
  local opts, why = UI.options(cfg)
  if not opts then
    set_status(T.t(why))
    return UI.sync(props, cfg)
  end
  if opts.swap ~= nil then
    opts.plan = swap.plan(opts.swap.ids, { out = opts.swap.out, folder = opts.swap.folder, prefix = opts.job.prefix,
      format = opts.job.format, stamp = J.stamp(opts.job) })
    if #opts.plan.tasks == 0 then
      set_status(T.t("status_no_slides"))
      return UI.sync(props, cfg)
    end
    opts.job.tasks = opts.plan.tasks
  end
  local run, err = J.start(opts.job, { code_dir = CODE_DIR, work_dir = WORK_DIR })
  if not run then
    set_status(T.t("status_start_failed", err))
    U.warn("could not start the converter: %s", err)
    return UI.sync(props, cfg)
  end
  job = { run = run, opts = opts }
  set_status(T.t("status_started"))
  U.log("converting %s → %s (%dx%d %s %s)", opts.job.src or (#opts.job.tasks .. " slideshow photo(s)"),
    opts.job.out or opts.swap.out or opts.swap.folder, opts.job.width, opts.job.height, opts.job.mode, opts.job.format)
  return UI.sync(props, cfg)
end

local function on_cancel(props)
  if job ~= nil then
    J.cancel(job.run)
    tick()
  end
  return UI.sync(props, cfg)
end

local function on_refresh(props)
  tick()
  if job ~= nil then
    local _, progress = J.poll(job.run)
    local done = progress.ok + progress.skip + progress.fail
    set_status(progress.total and T.t("status_progress", done, progress.total) or T.t("status_starting"))
  end
  return UI.sync(props, cfg)
end

local function on_changed(props) return UI.sync(props, cfg) end

local function guarded(fn)
  return function(props)
    local ok, res = pcall(fn, props)
    if not ok then U.warn("error: %s", tostring(res)); return true end
    return res
  end
end

-- ================= OBS 스크립트 진입점 =================
function script_description()
  return T.t("description") .. "<br><small>v" .. V.VERSION .. "</small>"
end

function script_defaults(settings)
  UI.defaults(settings)
  with_updater("defaults", settings)
end

function script_properties()
  local props = obs.obs_properties_create()
  U.safe(UI.build, props, cfg, { run = guarded(on_run), cancel = guarded(on_cancel), refresh = guarded(on_refresh),
    changed = guarded(on_changed) })
  with_updater("build", props, cfg)
  return props
end

function script_update(settings)
  cfg = settings
  with_updater("update", settings)
end

function script_load(settings)
  cfg = settings
  if job == nil then set_status(T.t("status_idle")) end
  obs.timer_add(function() U.safe(tick) end, C.POLL_MS)
  -- 단축키(설정 > 단축키 'SlideFit: …'): 스크립트 창을 열지 않고 지금 설정대로 변환하고 넣기
  hotkey_id = obs.obs_hotkey_register_frontend(C.HOTKEY_RUN, T.t("hotkey_run"), function(pressed)
    if pressed then U.safe(on_run, nil) end
  end)
  local arr = obs.obs_data_get_array(settings, C.HOTKEY_RUN)
  obs.obs_hotkey_load(hotkey_id, arr)
  obs.obs_data_array_release(arr)
  with_updater("load", settings)
  U.log("loaded v%s (OBS %s) — © 2026 studio dandance, all rights reserved", V.VERSION, obs.obs_get_version_string())
end

function script_save(settings)
  if hotkey_id == nil then return end
  local arr = obs.obs_hotkey_save(hotkey_id)
  obs.obs_data_set_array(settings, C.HOTKEY_RUN, arr)
  obs.obs_data_array_release(arr)
end

function script_unload()
  if job ~= nil then J.cancel(job.run) end   -- OBS 를 끄거나 스크립트를 빼면 변환도 멈춘다
  job = nil
  with_updater("unload")
  cfg = nil
end
