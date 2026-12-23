-- SlideFit — https://github.com/studiodandance/slidefit
-- Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
-- License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
-- sf_slides.lua — '이미지 슬라이드 쇼' 소스 찾기·파일 목록 채우기.
-- 슬라이드 쇼 설정 "files" = 배열 [{ value = 경로, hidden = false, selected = false }] (OBS image-source/obs-slideshow.c)
-- 우리가 덧붙이는 칸 "slidefit_originals" = [{ value = 변환본, original = 원본 }] — 장면 모음에 함께 저장돼 다시 변환할 때 원본을 찾는다.
-- 의존: sf_const (단방향). 소스는 uuid 로 찾는다(OBS 30 이상), 없으면 이름으로
local obs = obslua
local C = require("sf_const")

local M = {}

-- 슬라이드 쇼 소스 목록 → { {name, id} } 이름순. id = uuid(OBS 30+) 또는 이름
function M.list()
  local found = {}
  local sources = obs.obs_enum_sources()
  for _, src in ipairs(sources or {}) do
    if obs.obs_source_get_unversioned_id(src) == C.SLIDESHOW_ID then
      local name = obs.obs_source_get_name(src)
      local id = obs.obs_source_get_uuid ~= nil and obs.obs_source_get_uuid(src) or name
      found[#found + 1] = { name = name, id = id }
    end
  end
  obs.source_list_release(sources)
  table.sort(found, function(a, b) return a.name:lower() < b.name:lower() end)
  return found
end

local function find(id)
  if id == nil or id == C.TARGET_NONE then return nil end
  if obs.obs_get_source_by_uuid ~= nil then
    local src = obs.obs_get_source_by_uuid(id)
    if src ~= nil then return src end
  end
  return obs.obs_get_source_by_name(id)
end

local function existing_files(settings)
  local out = {}
  local arr = obs.obs_data_get_array(settings, C.SLIDESHOW_FILES)
  if arr == nil then return out end
  for i = 0, obs.obs_data_array_count(arr) - 1 do
    local item = obs.obs_data_array_item(arr, i)
    out[#out + 1] = obs.obs_data_get_string(item, "value")
    obs.obs_data_release(item)
  end
  obs.obs_data_array_release(arr)
  return out
end

local function same_path(a, b) return a:gsub("\\", "/"):lower() == b:gsub("\\", "/"):lower() end

-- 목록 바꾸기(replace) 또는 뒤에 추가(append, 이미 있는 경로는 다시 넣지 않음). 반환 = 넣은 뒤 전체 수, 이름 | nil, 사유
function M.fill(id, files, mode)
  local src = find(id)
  if src == nil then return nil, "slideshow source not found" end
  local settings = obs.obs_source_get_settings(src)
  local list = {}
  if mode == C.INSERT_APPEND then list = existing_files(settings) end
  for _, f in ipairs(files) do
    local dup = false
    for _, have in ipairs(list) do if same_path(have, f) then dup = true; break end end
    if not dup then list[#list + 1] = f end
  end
  local arr = obs.obs_data_array_create()
  for _, f in ipairs(list) do
    local item = obs.obs_data_create()
    obs.obs_data_set_string(item, "value", f)
    obs.obs_data_set_bool(item, "hidden", false)
    obs.obs_data_set_bool(item, "selected", false)
    obs.obs_data_array_push_back(arr, item)
    obs.obs_data_release(item)
  end
  local update = obs.obs_data_create()
  obs.obs_data_set_array(update, C.SLIDESHOW_FILES, arr)
  obs.obs_source_update(src, update)
  obs.obs_data_release(update)
  obs.obs_data_array_release(arr)
  obs.obs_data_release(settings)
  local name = obs.obs_source_get_name(src)
  obs.obs_source_release(src)
  return #list, name
end

-- 폴더째 넣은 항목(OBS '폴더 추가') → 그 안 사진 경로(이름순, 숫자는 크기순). 폴더가 아니면 nil
local function folder_images(path)
  local dir = obs.os_opendir(path)
  if dir == nil then return nil end
  local found = {}
  local entry = obs.os_readdir(dir)
  while entry ~= nil do
    local name = entry.d_name
    local ext = name:match("%.([^.]+)$")
    if not entry.directory and name:sub(1, 1) ~= "." and ext ~= nil and C.IMAGE_EXTS[ext:lower()] then found[#found + 1] = name end
    entry = obs.os_readdir(dir)
  end
  obs.os_closedir(dir)
  local function key(name) return (name:lower():gsub("%d+", function(d) return ("0"):rep(20 - #d) .. d end)) end
  table.sort(found, function(a, b) return key(a) < key(b) end)
  local base = path:gsub("[/\\]+$", "")
  for i, name in ipairs(found) do found[i] = base .. "/" .. name end
  return found
end

local function origins_of(settings)
  local map = {}
  local arr = obs.obs_data_get_array(settings, C.SLIDESHOW_ORIGINS)
  if arr == nil then return map end
  for i = 0, obs.obs_data_array_count(arr) - 1 do
    local item = obs.obs_data_array_item(arr, i)
    map[obs.obs_data_get_string(item, "value")] = obs.obs_data_get_string(item, "original")
    obs.obs_data_release(item)
  end
  obs.obs_data_array_release(arr)
  return map
end

-- 목록의 항목 → { { value = 목록에 적힌 값, sources = {변환할 원본...} } }. 이미 바꾼 사진은 원본, 폴더는 그 안 사진들
function M.entries(id)
  local src = find(id)
  if src == nil then return {} end
  local settings = obs.obs_source_get_settings(src)
  local origins = origins_of(settings)
  local out = {}
  for _, value in ipairs(existing_files(settings)) do
    if value ~= "" then out[#out + 1] = { value = value, sources = folder_images(value) or { origins[value] or value } } end
  end
  obs.obs_data_release(settings)
  obs.obs_source_release(src)
  return out
end

local function push(arr, value, hidden, original)
  local item = obs.obs_data_create()
  obs.obs_data_set_string(item, "value", value)
  if original ~= nil then obs.obs_data_set_string(item, "original", original)
  else
    obs.obs_data_set_bool(item, "hidden", hidden)
    obs.obs_data_set_bool(item, "selected", false)
  end
  obs.obs_data_array_push_back(arr, item)
  obs.obs_data_release(item)
end

-- 항목 하나가 바뀔 모습 → { {value, original | nil}... }. 못 만든 사진은 있던 그대로 둔다
local function replacement(value, tasks, done, origins)
  local out, made = {}, 0
  for _, t in ipairs(tasks or {}) do
    if done[t.dst] then
      made = made + 1
      out[#out + 1] = { t.dst, t.src }
    else
      out[#out + 1] = { t.src }
    end
  end
  if made == 0 then return { { value, origins[value] } }, 0 end
  return out, made
end

-- 지금 목록을 다시 읽어(변환하는 동안 고친 것도 살림) 만들어진 사진만 같은 자리에 바꿔 넣는다.
-- 반환 = 변환본으로 들어 있는 사진 수 | nil(소스 없음). 바뀐 것이 없으면 소스를 건드리지 않는다
function M.swap(id, by_value, done)
  local src = find(id)
  if src == nil then return nil end
  local settings = obs.obs_source_get_settings(src)
  local origins = origins_of(settings)
  local files, originals = obs.obs_data_array_create(), obs.obs_data_array_create()
  local count, changed = 0, false
  local arr = obs.obs_data_get_array(settings, C.SLIDESHOW_FILES)
  for i = 0, (arr ~= nil and obs.obs_data_array_count(arr) or 0) - 1 do
    local item = obs.obs_data_array_item(arr, i)
    local value, hidden = obs.obs_data_get_string(item, "value"), obs.obs_data_get_bool(item, "hidden")
    obs.obs_data_release(item)
    local list, made = replacement(value, by_value[value], done, origins)
    count = count + made
    if #list ~= 1 or list[1][1] ~= value then changed = true end
    for _, r in ipairs(list) do
      push(files, r[1], hidden)
      if r[2] ~= nil then push(originals, r[1], nil, r[2]) end
    end
  end
  if arr ~= nil then obs.obs_data_array_release(arr) end
  if changed then
    local update = obs.obs_data_create()
    obs.obs_data_set_array(update, C.SLIDESHOW_FILES, files)
    obs.obs_data_set_array(update, C.SLIDESHOW_ORIGINS, originals)
    obs.obs_source_update(src, update)
    obs.obs_data_release(update)
  end
  obs.obs_data_array_release(files)
  obs.obs_data_array_release(originals)
  obs.obs_data_release(settings)
  obs.obs_source_release(src)
  return count
end

return M
