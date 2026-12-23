-- SlideFit — https://github.com/studiodandance/slidefit
-- Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
-- License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
-- sf_ui.lua — 스크립트 창 칸 만들기·기본값·칸 보이기/숨기기, 설정 → 변환 옵션 읽기.
-- 주의(ReadyToCue 에서 확인한 OBS 동작): 콜백이 true 를 돌려주면 OBS 는 '같은' props 를 다시 그린다(script_properties 를
-- 다시 부르지 않음). 그래서 칸 보이기·슬라이드 쇼 목록은 콜백이 받은 props 에서 직접 고친다(sync).
-- 의존: sf_const · sf_i18n · sf_slides (단방향)
local obs = obslua
local C = require("sf_const")
local T = require("sf_i18n")
local slides = require("sf_slides")

local M = {}

local BAD_NAME_CHARS = '[%c\\/:%*%?"<>|]'   -- 파일·폴더 이름에 못 쓰는 글자

function M.defaults(s)
  obs.obs_data_set_default_string(s, C.K_SOURCE, C.SOURCE_SLIDES)
  obs.obs_data_set_default_string(s, C.K_SRC, "")
  obs.obs_data_set_default_bool(s, C.K_RECURSIVE, false)
  obs.obs_data_set_default_string(s, C.K_SIZE, C.SIZE_DEFAULT)
  obs.obs_data_set_default_int(s, C.K_WIDTH, 1920)
  obs.obs_data_set_default_int(s, C.K_HEIGHT, 1080)
  obs.obs_data_set_default_string(s, C.K_MODE, C.MODE_CROP)
  obs.obs_data_set_default_string(s, C.K_BACKGROUND, C.BG_BLACK)
  obs.obs_data_set_default_bool(s, C.K_UPSCALE, true)
  obs.obs_data_set_default_string(s, C.K_FORMAT, C.FORMAT_PNG)
  obs.obs_data_set_default_int(s, C.K_QUALITY, C.QUALITY_DEFAULT)
  obs.obs_data_set_default_string(s, C.K_DEST, C.DEST_SUBFOLDER)
  obs.obs_data_set_default_string(s, C.K_FOLDER_PREFIX, T.t("folder_prefix_default"))
  obs.obs_data_set_default_string(s, C.K_OTHER_DIR, "")
  obs.obs_data_set_default_string(s, C.K_NAME_PREFIX, "")
  obs.obs_data_set_default_string(s, C.K_TARGET, C.TARGET_NONE)
  obs.obs_data_set_default_string(s, C.K_INSERT, C.INSERT_REPLACE)
  obs.obs_data_set_default_string(s, C.K_STATUS, T.t("status_idle"))
end

local function canvas_size()
  local ovi = obs.obs_video_info()
  if obs.obs_get_video_info(ovi) then return ovi.base_width, ovi.base_height end
  return 1920, 1080
end

local function parse_size(value) local w, h = tostring(value):match("^(%d+)x(%d+)$"); return tonumber(w), tonumber(h) end

local function clamp(v) return math.max(C.SIZE_MIN, math.min(C.SIZE_MAX, math.floor(v))) end

-- 설정의 크기 → 너비, 높이
function M.size(s)
  local value = obs.obs_data_get_string(s, C.K_SIZE)
  if value == C.SIZE_CANVAS then return canvas_size() end
  if value == C.SIZE_CUSTOM then return clamp(obs.obs_data_get_int(s, C.K_WIDTH)), clamp(obs.obs_data_get_int(s, C.K_HEIGHT)) end
  local w, h = parse_size(value)
  if w then return w, h end
  return parse_size(C.SIZE_DEFAULT)
end

function M.clean_name(text) return (tostring(text or ""):gsub(BAD_NAME_CHARS, "")) end

local function from_slides(s) return obs.obs_data_get_string(s, C.K_SOURCE) ~= C.SOURCE_FOLDER end

-- 고른 슬라이드 쇼 id 목록('모든 슬라이드 쇼'면 전부)
local function target_ids(target)
  if target ~= C.TARGET_ALL then return { target } end
  local ids = {}
  for _, it in ipairs(slides.list()) do ids[#ids + 1] = it.id end
  return ids
end

-- 설정 → { job = 변환 옵션, target, insert, swap = nil | { ids, folder, out } } | nil, 상태 키
-- swap = 슬라이드 쇼에 든 사진 바꾸기(폴더 대신 목록에서 사진을 읽음). out 이 nil 이면 원본 옆 folder 에 저장
function M.options(s)
  local swapping = from_slides(s)
  local target = obs.obs_data_get_string(s, C.K_TARGET)
  local src = obs.obs_data_get_string(s, C.K_SRC):gsub("[/\\]+$", "")
  if swapping and target == C.TARGET_NONE then return nil, "status_no_target" end
  if not swapping and src == "" then return nil, "status_no_src" end
  local w, h = M.size(s)
  local mode = obs.obs_data_get_string(s, C.K_MODE)
  local folder = M.clean_name(obs.obs_data_get_string(s, C.K_FOLDER_PREFIX)) .. w .. "x" .. h
    .. (mode == C.MODE_FIT and C.FIT_FOLDER_SUFFIX or "")
  local out
  if obs.obs_data_get_string(s, C.K_DEST) == C.DEST_OTHER then
    out = obs.obs_data_get_string(s, C.K_OTHER_DIR):gsub("[/\\]+$", "")
    if out == "" then return nil, "status_no_other" end
  elseif not swapping then
    out = src .. "/" .. folder
  end
  local format = obs.obs_data_get_string(s, C.K_FORMAT) == C.FORMAT_JPG and C.FORMAT_JPG or C.FORMAT_PNG
  return {
    swap = swapping and { ids = target_ids(target), folder = folder, out = out } or nil,
    job = { src = not swapping and src or nil, out = not swapping and out or nil, recursive = obs.obs_data_get_bool(s, C.K_RECURSIVE),
      prefix = M.clean_name(obs.obs_data_get_string(s, C.K_NAME_PREFIX)), width = w, height = h,
      mode = mode == C.MODE_FIT and C.MODE_FIT or C.MODE_CROP, upscale = obs.obs_data_get_bool(s, C.K_UPSCALE),
      format = format, quality = math.max(C.QUALITY_MIN, math.min(C.QUALITY_MAX, obs.obs_data_get_int(s, C.K_QUALITY))),
      background = obs.obs_data_get_string(s, C.K_BACKGROUND) == C.BG_TRANSPARENT and C.BG_TRANSPARENT or C.BG_BLACK },
    target = target,
    insert = obs.obs_data_get_string(s, C.K_INSERT) == C.INSERT_APPEND and C.INSERT_APPEND or C.INSERT_REPLACE,
  }
end

-- 슬라이드 쇼 소스 목록 다시 채우기(지운 소스를 골라 둔 채면 그 이름도 남겨 둔다)
local function fill_targets(p, swapping)
  obs.obs_property_list_clear(p)
  obs.obs_property_list_add_string(p, T.t(swapping and "target_pick" or "target_none"), C.TARGET_NONE)
  if swapping then obs.obs_property_list_add_string(p, T.t("target_all"), C.TARGET_ALL) end
  for _, it in ipairs(slides.list()) do obs.obs_property_list_add_string(p, it.name, it.id) end
end

local function show(props, key, on)
  local p = obs.obs_properties_get(props, key)
  if p ~= nil then obs.obs_property_set_visible(p, on) end
end

-- 묶음 안 칸의 변경 콜백은 그 묶음의 props 를 받는다 → 맨 위 props 로 올라간다
local function top(props)
  local parent = obs.obs_properties_get_parent and obs.obs_properties_get_parent(props)
  while parent ~= nil do
    props = parent
    parent = obs.obs_properties_get_parent(props)
  end
  return props
end

-- 설정에 맞춰 칸 보이기·숨기기 + 슬라이드 쇼 목록 새로. 콜백에서 부르고 true 를 돌려주면 화면에 반영된다
function M.sync(props, s)
  if props == nil or s == nil then return true end
  props = top(props)
  local swapping = from_slides(s)
  if not swapping and obs.obs_data_get_string(s, C.K_TARGET) == C.TARGET_ALL then
    obs.obs_data_set_string(s, C.K_TARGET, C.TARGET_NONE)   -- '모든 슬라이드 쇼'는 바꾸기에만 있다
  end
  show(props, C.K_SRC, not swapping)
  show(props, C.K_RECURSIVE, not swapping)
  show(props, C.K_WIDTH, obs.obs_data_get_string(s, C.K_SIZE) == C.SIZE_CUSTOM)
  show(props, C.K_HEIGHT, obs.obs_data_get_string(s, C.K_SIZE) == C.SIZE_CUSTOM)
  show(props, C.K_BACKGROUND, obs.obs_data_get_string(s, C.K_MODE) == C.MODE_FIT)
  show(props, C.K_QUALITY, obs.obs_data_get_string(s, C.K_FORMAT) == C.FORMAT_JPG)
  local other = obs.obs_data_get_string(s, C.K_DEST) == C.DEST_OTHER
  show(props, C.K_FOLDER_PREFIX, not other)
  show(props, C.K_OTHER_DIR, other)
  local target = obs.obs_properties_get(props, C.K_TARGET)
  if target ~= nil then fill_targets(target, swapping) end
  show(props, C.K_INSERT, not swapping and obs.obs_data_get_string(s, C.K_TARGET) ~= C.TARGET_NONE)
  return true
end

local function add_list(group, key, label, items)
  local p = obs.obs_properties_add_list(group, key, label, obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
  for _, it in ipairs(items) do obs.obs_property_list_add_string(p, it[1], it[2]) end
  return p
end

local function size_items()
  local items = {}
  for _, v in ipairs(C.SIZE_PRESETS) do
    local w, h = parse_size(v)
    items[#items + 1] = { T.t(h > w and "size_vertical" or "size_plain", w, h), v }
  end
  local cw, ch = canvas_size()
  items[#items + 1] = { T.t("size_canvas", cw, ch), C.SIZE_CANVAS }
  items[#items + 1] = { T.t("size_custom"), C.SIZE_CUSTOM }
  return items
end

-- handlers = { run, cancel, refresh, changed } — 모두 function(props) → true
function M.build(props, s, handlers)
  local g = obs.obs_properties_create()
  obs.obs_property_set_modified_callback(add_list(g, C.K_SOURCE, T.t("source"),
    { { T.t("source_slides"), C.SOURCE_SLIDES }, { T.t("source_folder"), C.SOURCE_FOLDER } }), handlers.changed)
  obs.obs_property_set_modified_callback(add_list(g, C.K_TARGET, T.t("target"), {}), handlers.changed)
  obs.obs_properties_add_path(g, C.K_SRC, T.t("src_dir"), obs.OBS_PATH_DIRECTORY, "", nil)
  obs.obs_properties_add_bool(g, C.K_RECURSIVE, T.t("recursive"))
  add_list(g, C.K_INSERT, T.t("insert"), { { T.t("insert_replace"), C.INSERT_REPLACE }, { T.t("insert_append"), C.INSERT_APPEND } })
  obs.obs_properties_add_group(props, "grp_photos", T.t("grp_photos"), obs.OBS_GROUP_NORMAL, g)

  g = obs.obs_properties_create()
  obs.obs_property_set_modified_callback(add_list(g, C.K_SIZE, T.t("size"), size_items()), handlers.changed)
  obs.obs_properties_add_int(g, C.K_WIDTH, T.t("width"), C.SIZE_MIN, C.SIZE_MAX, 1)
  obs.obs_properties_add_int(g, C.K_HEIGHT, T.t("height"), C.SIZE_MIN, C.SIZE_MAX, 1)
  obs.obs_property_set_modified_callback(add_list(g, C.K_MODE, T.t("mode"),
    { { T.t("mode_crop"), C.MODE_CROP }, { T.t("mode_fit"), C.MODE_FIT } }), handlers.changed)
  add_list(g, C.K_BACKGROUND, T.t("background"), { { T.t("bg_black"), C.BG_BLACK }, { T.t("bg_transparent"), C.BG_TRANSPARENT } })
  obs.obs_properties_add_bool(g, C.K_UPSCALE, T.t("upscale"))
  obs.obs_properties_add_group(props, "grp_size", T.t("grp_size"), obs.OBS_GROUP_NORMAL, g)

  g = obs.obs_properties_create()
  obs.obs_property_set_modified_callback(add_list(g, C.K_FORMAT, T.t("format"), { { "PNG", C.FORMAT_PNG }, { "JPG", C.FORMAT_JPG } }),
    handlers.changed)
  obs.obs_properties_add_int_slider(g, C.K_QUALITY, T.t("quality"), C.QUALITY_MIN, C.QUALITY_MAX, 1)
  obs.obs_property_set_modified_callback(add_list(g, C.K_DEST, T.t("dest"),
    { { T.t("dest_subfolder"), C.DEST_SUBFOLDER }, { T.t("dest_other"), C.DEST_OTHER } }), handlers.changed)
  obs.obs_properties_add_text(g, C.K_FOLDER_PREFIX, T.t("folder_prefix"), obs.OBS_TEXT_DEFAULT)
  obs.obs_properties_add_path(g, C.K_OTHER_DIR, T.t("other_dir"), obs.OBS_PATH_DIRECTORY, "", nil)
  obs.obs_properties_add_text(g, C.K_NAME_PREFIX, T.t("name_prefix"), obs.OBS_TEXT_DEFAULT)
  obs.obs_properties_add_group(props, "grp_save", T.t("grp_save"), obs.OBS_GROUP_NORMAL, g)

  obs.obs_properties_add_button(props, C.K_RUN, T.t("run"), handlers.run)
  obs.obs_properties_add_button(props, C.K_CANCEL, T.t("cancel"), handlers.cancel)
  obs.obs_properties_add_button(props, C.K_REFRESH, T.t("refresh"), handlers.refresh)
  obs.obs_properties_add_text(props, C.K_STATUS, T.t("status_label"), obs.OBS_TEXT_INFO)
  M.sync(props, s)
end

return M
