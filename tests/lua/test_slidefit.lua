-- SlideFit — https://github.com/studiodandance/slidefit
-- Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
-- License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
-- test_slidefit.lua — OBS 없이 luajit 으로: 문구 짝·작업 파일·옵션·칸 보이기·버튼 흐름(시작·진행·끝·취소·실패·사진 없음·바쁨)
-- 사용: luajit tests/lua/test_slidefit.lua <obs 폴더(끝 /)> <tests/lua 폴더(끝 /)> <임시 폴더>
-- 변환기는 가짜 프로세스(sf_proc.set_backend)로 바꾸고, 결과 파일은 시험이 직접 적는다.
local OBS_DIR, LUA_DIR, TMP = arg[1], arg[2], arg[3]
package.path = OBS_DIR .. "?.lua;" .. LUA_DIR .. "?.lua;" .. package.path
local obs = require("fake_obs")
_G.obslua = obs
_G.script_path = function() return TMP .. "/" end

local pass, fail = 0, 0
local function check(name, ok, detail)
  if ok then pass = pass + 1 else fail = fail + 1 end
  print((ok and "PASS " or "FAIL ") .. name .. (detail and ("  " .. tostring(detail)) or ""))
end

-- ---------- 1. 문구 짝 ----------
local T = require("sf_i18n")
local function specs(s) local out = {}; for sp in s:gmatch("%%[%d%.]*[dsf]") do out[#out + 1] = sp end; return table.concat(out, ",") end
local missing = {}
for k, v in pairs(T.STRINGS.en) do
  local ko = T.STRINGS.ko[k]
  if ko == nil or specs(ko) ~= specs(v) then missing[#missing + 1] = k end
end
for k in pairs(T.STRINGS.ko) do if T.STRINGS.en[k] == nil then missing[#missing + 1] = k end end
check("1 영어·한국어 문구 키와 %자리가 같음", #missing == 0, table.concat(missing, ","))

-- ---------- 2. 작업 파일 ----------
local C = require("sf_const")
local J = require("sf_job")
local json = J.to_json({ src = 'C:/사진 "a"\\b', width = 1680, upscale = true, format = "png" })
check("2-1 JSON 이스케이프·키 순서", json == '{"src":"C:/사진 \\"a\\"\\\\b","upscale":true,"width":1680,"format":"png"}'
  or json == '{"src":"C:/사진 \\"a\\"\\\\b","width":1680,"upscale":true,"format":"png"}', json)
local st1 = J.stamp({ width = 1680, height = 1050, mode = "crop", upscale = true, format = "png", quality = 92, background = "black", prefix = "" })
local st2 = J.stamp({ width = 1680, height = 1050, mode = "crop", upscale = true, format = "png", quality = 50, background = "black", prefix = "" })
local st3 = J.stamp({ width = 1680, height = 1050, mode = "crop", upscale = true, format = "jpg", quality = 50, background = "black", prefix = "" })
check("2-2 PNG 는 JPG 품질이 달라도 같은 설정, JPG 는 다름", st1 == st2 and st3 ~= st1, st1 .. " | " .. st3)
local r = J.parse("TOTAL\t3\nOK\t/a/1.jpg\t/o/1.png\nFAIL\t/a/2.jpg\tcannot read image\nSKIP\t/a/3.jpg\t/o/3.png\nEN")
check("2-3 결과 읽기(쓰는 중인 마지막 줄은 아직 안 셈)", r.total == 3 and r.ok == 1 and r.skip == 1 and r.fail == 1 and not r.ended
  and r.files[1] == "/o/1.png" and r.files[2] == "/o/3.png" and r.fails[1].why == "cannot read image")
check("2-4 END·ERROR 줄", J.parse("ERROR\tsource folder not found\nEND\n").error == "source folder not found"
  and J.parse("TOTAL\t0\nEND\n").ended)

-- ---------- 3. 프로세스 명령 ----------
local proc = require("sf_proc")
check("3-1 윈도우 명령 줄: 인자마다 따옴표, 끝 \\ 제거",
  proc.win_command_line({ "C:\\W\\ps.exe", "-File", "C:/a b/x.ps1", "C:\\dir\\" }) == '"C:\\W\\ps.exe" "-File" "C:/a b/x.ps1" "C:\\dir"')
local sh = proc.mac_script({ "/usr/bin/osascript", "/a/it's.js" }, "/t/p", "/t/e")
check("3-2 맥 시작 스크립트: nice·작은따옴표 이스케이프·종료 코드", sh:find("nice %-n 10 '/usr/bin/osascript' '/a/it'\\''s.js'") ~= nil
  and sh:find("echo %$%? > '/t/e'") ~= nil, sh)

-- ---------- 가짜 프로세스 ----------
local fake = { spawned = {}, killed = 0, code = nil }
proc.set_backend({
  spawn = function(spec) table.insert(fake.spawned, spec); return { id = #fake.spawned } end,
  exit_code = function() return fake.code end,
  kill = function() fake.killed = fake.killed + 1 end,
  close = function() end,
})
local fs = require("sf_fs")
local RESULT = TMP .. "/work/" .. C.RESULT_FILE
local function result(text) fs.write(RESULT, text) end

-- ---------- 4. 스크립트 불러오기 ----------
local slides_uuid = "uuid-slides"
obs.add_source("무대 슬라이드", slides_uuid, C.SLIDESHOW_ID, { "/old/keep.png" })
obs.add_source("영상", "uuid-media", "ffmpeg_source")
dofile(OBS_DIR .. "slidefit.lua")
local cfg = obs.obs_data_create()
script_defaults(cfg)
script_load(cfg)
local tick = obs.timers[1].fn
check("4-1 불러오기: 로그·타이머·단축키", obs.logs[#obs.logs].text:find("loaded v") ~= nil and obs.timers[1].ms == C.POLL_MS
  and obs.hotkeys[C.HOTKEY_RUN] ~= nil)
check("4-2 기본값: 1920×1080 · 자르기 · PNG · 작은 사진 키우기 · 새 폴더 '변환_'",
  obs.obs_data_get_string(cfg, C.K_SIZE) == "1920x1080" and obs.obs_data_get_string(cfg, C.K_MODE) == "crop"
  and obs.obs_data_get_bool(cfg, C.K_UPSCALE) and obs.obs_data_get_string(cfg, C.K_FOLDER_PREFIX) == "변환_")

local props = script_properties()
local function prop(key) return obs.obs_properties_get(props, key) end
local function press(key) return prop(key).cb(props) end
local function change(key, value)
  obs.obs_data_set_string(cfg, key, value)
  local p = prop(key)
  if p.modified == nil then return true end   -- 변경 콜백이 없는 칸(넣는 방식 등)은 값만 바뀐다
  return p.modified(p.props)   -- 묶음 안 칸은 묶음 props 를 받는다
end
local status = function() return obs.obs_data_get_string(cfg, C.K_STATUS) end

-- ---------- 5. 칸 보이기·숨기기 ----------
check("5-0 기본 = 슬라이드 쇼에 든 사진 바꾸기: 폴더 칸 숨김, 목록에 '모든 슬라이드 쇼'", not prop(C.K_SRC).visible
  and not prop(C.K_RECURSIVE).visible and prop(C.K_TARGET).items[2].value == C.TARGET_ALL)
press(C.K_RUN)
check("5-0b 슬라이드 쇼를 안 고르면 막고 안내", status() == T.t("status_no_target") and #fake.spawned == 0)
change(C.K_TARGET, C.TARGET_ALL)
change(C.K_SOURCE, C.SOURCE_FOLDER)
check("5-0c 폴더로 바꾸면 폴더 칸이 보이고 '모든 슬라이드 쇼'는 풀림", prop(C.K_SRC).visible
  and obs.obs_data_get_string(cfg, C.K_TARGET) == C.TARGET_NONE)
check("5-1 처음: 너비·높이·여백 색·JPG 품질·다른 폴더·넣는 방식 숨김", not prop(C.K_WIDTH).visible and not prop(C.K_BACKGROUND).visible
  and not prop(C.K_QUALITY).visible and not prop(C.K_OTHER_DIR).visible and prop(C.K_FOLDER_PREFIX).visible and not prop(C.K_INSERT).visible)
local targets = prop(C.K_TARGET).items
check("5-2 슬라이드 쇼 목록 = (넣지 않음) + 슬라이드 쇼 소스만", #targets == 2 and targets[2].label == "무대 슬라이드"
  and targets[2].value == slides_uuid)
change(C.K_SIZE, C.SIZE_CUSTOM); change(C.K_MODE, C.MODE_FIT); change(C.K_FORMAT, C.FORMAT_JPG); change(C.K_DEST, C.DEST_OTHER)
change(C.K_TARGET, slides_uuid)
check("5-3 직접 입력·여백·JPG·다른 폴더·슬라이드 쇼 고르면 해당 칸이 보임", prop(C.K_WIDTH).visible and prop(C.K_BACKGROUND).visible
  and prop(C.K_QUALITY).visible and prop(C.K_OTHER_DIR).visible and not prop(C.K_FOLDER_PREFIX).visible and prop(C.K_INSERT).visible)
obs.add_source("새 슬라이드", "uuid-new", C.SLIDESHOW_ID)
change(C.K_MODE, C.MODE_CROP)
check("5-4 칸을 건드리면 새로 만든 슬라이드 쇼도 목록에 들어옴", #prop(C.K_TARGET).items == 3)
local labels = {}
for _, it in ipairs(prop(C.K_SIZE).items) do labels[#labels + 1] = it.label end
check("5-5 크기 목록: 세로 표시·캔버스 크기", table.concat(labels, "|"):find("1080 × 1920 %(세로%)") ~= nil
  and table.concat(labels, "|"):find("OBS 캔버스 %(2560 × 1440%)") ~= nil, table.concat(labels, "|"))

-- ---------- 6. 옵션 읽기 ----------
local UI = require("sf_ui")
change(C.K_DEST, C.DEST_SUBFOLDER)
obs.obs_data_set_string(cfg, C.K_SRC, "")
local _, why = UI.options(cfg)
check("6-1 사진 폴더 없으면 막음", why == "status_no_src")
press(C.K_RUN)
check("6-2 버튼도 막고 안내", status() == T.t("status_no_src") and #fake.spawned == 0)
obs.obs_data_set_string(cfg, C.K_SRC, "C:/사진/")
obs.obs_data_set_int(cfg, C.K_WIDTH, 5); obs.obs_data_set_int(cfg, C.K_HEIGHT, 99999)
local o = UI.options(cfg)
check("6-3 직접 입력 크기는 16~8192 로 자름, 끝 / 정리", o.job.width == 16 and o.job.height == 8192 and o.job.src == "C:/사진")
change(C.K_SIZE, C.SIZE_CANVAS); change(C.K_MODE, C.MODE_FIT)
obs.obs_data_set_string(cfg, C.K_FOLDER_PREFIX, 'a/b:c*"')
obs.obs_data_set_string(cfg, C.K_NAME_PREFIX, "<x>")
o = UI.options(cfg)
check("6-4 캔버스 크기·여백 폴더 이름(_fit)·못 쓰는 글자 지움", o.job.width == 2560 and o.job.height == 1440
  and o.job.out == "C:/사진/abc2560x1440_fit" and o.job.prefix == "x", o.job.out)
change(C.K_DEST, C.DEST_OTHER)
local _, why2 = UI.options(cfg)
check("6-5 다른 폴더를 안 고르면 막음", why2 == "status_no_other")
obs.obs_data_set_string(cfg, C.K_OTHER_DIR, "D:/out")
check("6-6 다른 폴더면 그 폴더에 바로", UI.options(cfg).job.out == "D:/out")
change(C.K_DEST, C.DEST_SUBFOLDER); change(C.K_SIZE, "1680x1050"); change(C.K_MODE, C.MODE_CROP); change(C.K_FORMAT, C.FORMAT_PNG)
obs.obs_data_set_string(cfg, C.K_FOLDER_PREFIX, "변환_"); obs.obs_data_set_string(cfg, C.K_NAME_PREFIX, "")

-- ---------- 7. 변환 → 진행 → 끝(슬라이드 쇼 바꾸기) ----------
press(C.K_RUN)
local spec = fake.spawned[1]
local job_text = fs.read(TMP .. "/work/" .. C.JOB_FILE) or ""
check("7-1 변환기를 띄움(작업 파일 경로·설정)", spec ~= nil and spec.argv[#spec.argv] == TMP .. "/work/" .. C.JOB_FILE
  and job_text:find('"out":"C:/사진/변환_1680x1050"') ~= nil and job_text:find('"mode":"crop"') ~= nil, job_text)
check("7-2 시작 안내", status() == T.t("status_started"))
press(C.K_RUN)
check("7-3 도는 중에 또 누르면 바쁨 안내·새로 안 띄움", status() == T.t("status_busy") and #fake.spawned == 1)
result("TOTAL\t3\nOK\tC:/사진/b2.jpg\tC:/사진/변환_1680x1050/b2.png\n")
tick()
press(C.K_REFRESH)
check("7-4 진행 상황 보기 = 1 / 3", status() == T.t("status_progress", 1, 3), status())
result("TOTAL\t3\nOK\tC:/사진/b2.jpg\tC:/사진/변환_1680x1050/b2.png\nFAIL\tC:/사진/bad.jpg\tcannot read image\n"
  .. "SKIP\tC:/사진/b10.jpg\tC:/사진/변환_1680x1050/b10.png\nEND\n")
fake.code = 0
tick()
local s = obs.sources[slides_uuid]
local files = obs.files_of(s)
check("7-5 끝나면 슬라이드 쇼 목록을 결과로 바꿈(순서 그대로)", #files == 2 and files[1]:find("b2.png$") and files[2]:find("b10.png$"),
  table.concat(files, ","))
check("7-6 결과 안내: 변환·건너뜀·실패 수 + 넣은 수 + 실패 파일", status():find(T.t("status_done", 1, 1, 1), 1, true) == 1
  and status():find("무대 슬라이드", 1, true) ~= nil and status():find("bad.jpg — cannot read image", 1, true) ~= nil, status())
local warned = false
for _, l in ipairs(obs.logs) do if l.text:find("could not convert C:/사진/bad.jpg") then warned = true end end
check("7-7 실패는 스크립트 로그에도", warned)

-- ---------- 8. 뒤에 추가(이미 있는 경로는 다시 안 넣음) ----------
change(C.K_INSERT, C.INSERT_APPEND)
fake.code = nil
press(C.K_RUN)
result("TOTAL\t2\nSKIP\tC:/사진/b2.jpg\tC:/사진/변환_1680x1050/b2.png\nOK\tC:/사진/c.jpg\tC:/사진/변환_1680x1050/c.png\nEND\n")
fake.code = 0
tick()
files = obs.files_of(s)
check("8-1 뒤에 추가: 겹치는 b2 는 그대로, c 만 붙음", #files == 3 and files[3]:find("c.png$") ~= nil, table.concat(files, ","))

-- ---------- 9. 취소 ----------
fake.code = nil
local updates = s.updates
press(C.K_RUN)
result("TOTAL\t5\nOK\tC:/사진/x.jpg\tC:/사진/변환_1680x1050/x.png\n")
press(C.K_CANCEL)
check("9-1 취소: 변환기를 끝내고 안내, 슬라이드 쇼는 그대로", fake.killed == 1 and status() == T.t("status_cancelled") and s.updates == updates)
press(C.K_RUN)
check("9-2 취소 뒤 다시 시작할 수 있음", status() == T.t("status_started"))

-- ---------- 10. 실패·사진 없음 ----------
result("TOTAL\t4\n")
fake.code = 1
tick()
check("10-1 끝 표시 없이 꺼지면 '변환기가 멈췄습니다'", status():find(T.t("status_failed", "exit before the end"), 1, true) == 1, status())
fake.code = nil
press(C.K_RUN)
result("TOTAL\t0\nEND\n")
fake.code = 0
tick()
check("10-2 사진이 없으면 안내·슬라이드 쇼 그대로", status() == T.t("status_no_photos") and s.updates == updates)
fake.code = nil
press(C.K_RUN)
result("ERROR\tsource folder not found\nEND\n")
fake.code = 0
tick()
check("10-3 사진 폴더가 없으면 사유 안내", status():find("source folder not found", 1, true) ~= nil, status())

-- ---------- 12. 슬라이드 쇼에 든 사진 바꾸기 ----------
local swap = require("sf_swap")
local place = { folder = "변환_1x1", prefix = "", format = "png", stamp = "s1" }
local function rp(path, over) return swap.result_path(path, setmetatable(over or {}, { __index = place })) end
check("12-1 결과 이름: 원본 옆 새 폴더, 확장자·설정·폴더가 다르면 이름도 다름", rp("C:/a/x.jpg"):find("^C:/a/변환_1x1/x_%x+%.png$") ~= nil
  and rp("C:/a/x.jpg") ~= rp("C:/a/x.png") and rp("C:/a/x.jpg") ~= rp("C:/a/x.jpg", { stamp = "s2" })
  and rp("C:/a/x.jpg", { out = "D:/o" }) ~= rp("C:/b/x.jpg", { out = "D:/o" }) and rp("C:\\a\\x.jpg") == rp("C:/a/x.jpg"), rp("C:/a/x.jpg"))
local A = obs.add_source("쇼A", "uuid-a", C.SLIDESHOW_ID, { "/p/z.jpg", "/p/bad.jpg", "/p/a.jpg", "/p/z.jpg" })
local B = obs.add_source("쇼B", "uuid-b", C.SLIDESHOW_ID, { "/q/dir", "/p/a.jpg" })
A.settings.values.files.items[3].values.hidden = true
obs.dirs["/q/dir"] = { "10.png", "2.jpg", "sub/", ".hide.png", "memo.txt" }
s.settings.values.files = nil   -- 앞 시험의 슬라이드 쇼는 비운다
change(C.K_SOURCE, C.SOURCE_SLIDES)
-- 돌리기: 작업 파일의 사진을 모두 만들었다고 적는다(이름에 bad 가 들면 실패)
local function run_all(before_end)
  fake.code = nil
  press(C.K_RUN)
  local text = fs.read(TMP .. "/work/" .. C.JOB_FILE)
  local lines, n = {}, 0
  for src, dst in text:gmatch('{"src":"([^"]*)","dst":"([^"]*)"}') do
    n = n + 1
    lines[#lines + 1] = src:find("bad") and ("FAIL\t" .. src .. "\tcannot read image") or ("OK\t" .. src .. "\t" .. dst)
  end
  if before_end then before_end() end
  result("TOTAL\t" .. n .. "\n" .. table.concat(lines, "\n") .. "\nEND\n")
  fake.code = 0
  tick()
  return n, text
end
change(C.K_TARGET, "uuid-a")
local n, text = run_all()
local fa = obs.files_of(A)
check("12-2 고른 슬라이드 쇼만: 겹친 사진은 한 번 변환, 순서·개수 그대로, 실패한 사진은 원본 유지", n == 3 and #fa == 4
  and fa[1]:find("/p/변환_1680x1050/z_", 1, true) == 1 and fa[2] == "/p/bad.jpg" and fa[3]:find("/a_", 1, true) and fa[4] == fa[1]
  and obs.files_of(B)[1] == "/q/dir", table.concat(fa, ","))
check("12-3 숨김 표시 유지", A.settings.values.files.items[3].values.hidden == true and not A.settings.values.files.items[1].values.hidden)
check("12-4 안내: 슬라이드 쇼 1개·3장", status():find(T.t("status_swapped", 1, 3), 1, true) ~= nil, status())
local ua = A.updates
run_all()
check("12-5 같은 설정으로 다시: 결과가 같으면 소스를 안 건드림", A.updates == ua and obs.files_of(A)[1] == fa[1])
change(C.K_SIZE, "1080x1920")
n, text = run_all()
check("12-6 크기를 바꿔 다시: 변환본이 아니라 원본에서 만듦", text:find('"src":"/p/z.jpg"', 1, true) ~= nil and not text:find('"src":"/p/변환', 1, true)
  and obs.files_of(A)[1]:find("/p/변환_1080x1920/z_", 1, true) == 1, obs.files_of(A)[1])
change(C.K_TARGET, C.TARGET_ALL)
run_all(function()   -- 변환하는 동안 사용자가 사진을 더 넣음
  local item = obs.new_data(); item.values.value = "/p/late.jpg"
  table.insert(B.settings.values.files.items, item)
end)
local fb = obs.files_of(B)
check("12-7 모든 슬라이드 쇼: 폴더 항목은 사진으로 펼침(2 다음 10), 도중에 넣은 사진도 남음", #fb == 4 and fb[1]:find("/q/dir/변환_1080x1920/2_", 1, true)
  and fb[2]:find("/10_", 1, true) and fb[3]:find("/a_", 1, true) and fb[4] == "/p/late.jpg", table.concat(fb, ","))
local ub = B.updates
fake.code = nil
press(C.K_RUN)
press(C.K_CANCEL)
check("12-8 취소하면 슬라이드 쇼는 그대로", B.updates == ub and status() == T.t("status_cancelled"))
change(C.K_TARGET, slides_uuid)
local spawned = #fake.spawned
press(C.K_RUN)
check("12-9 빈 슬라이드 쇼면 안내만", status() == T.t("status_no_slides") and #fake.spawned == spawned)
change(C.K_SOURCE, C.SOURCE_FOLDER); change(C.K_SIZE, "1680x1050")
updates = s.updates

-- ---------- 11. 넣지 않고 변환만 · 단축키 · 끄기 ----------
change(C.K_TARGET, C.TARGET_NONE)
fake.code = nil
obs.hotkeys[C.HOTKEY_RUN].fn(true)
result("TOTAL\t1\nOK\tC:/사진/y.jpg\tC:/사진/변환_1680x1050/y.png\nEND\n")
fake.code = 0
tick()
check("11-1 단축키로도 변환, '넣지 않음'이면 저장한 곳만 안내", status():find(T.t("status_saved_in", "C:/사진/변환_1680x1050"), 1, true) ~= nil
  and s.updates == updates, status())
fake.code = nil
local killed = fake.killed
press(C.K_RUN)
script_unload()
check("11-2 스크립트를 내리면(OBS 끄기) 돌던 변환도 멈춤", fake.killed == killed + 1)

print(string.format("== %d/%d 통과", pass, pass + fail))
os.exit(fail == 0 and 0 or 1)
