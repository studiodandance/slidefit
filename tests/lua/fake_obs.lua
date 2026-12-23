-- SlideFit — https://github.com/studiodandance/slidefit
-- Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
-- License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
-- fake_obs.lua — 시험용 가짜 obslua. slidefit.lua 와 sf_* 가 쓰는 함수만 흉내 낸다(OBS 없이 luajit 으로)
local obs = {}
obs.LOG_INFO, obs.LOG_WARNING = 300, 200
obs.OBS_GROUP_NORMAL, obs.OBS_TEXT_INFO, obs.OBS_TEXT_DEFAULT = 1, 3, 0
obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING = 2, 3
obs.OBS_PATH_DIRECTORY = 2
obs.logs = {}
obs.locale = "ko-KR"
obs.canvas = { 2560, 1440 }

function obs.script_log(level, text) table.insert(obs.logs, { level = level, text = text }) end
function obs.obs_get_locale() return obs.locale end
function obs.obs_get_version_string() return "32.2.2" end

-- ---------- obs_data(값 + 기본값) · 배열 ----------
local function new_data() return { values = {}, defaults = {} } end
local function get(d, k)
  if d.values[k] ~= nil then return d.values[k] end
  return d.defaults[k]
end
obs.obs_data_create = new_data
obs.obs_data_release = function() end
obs.obs_data_get_bool = function(d, k) return get(d, k) == true end
obs.obs_data_get_int = function(d, k) return get(d, k) or 0 end
obs.obs_data_get_string = function(d, k) return get(d, k) or "" end
obs.obs_data_get_array = function(d, k) return get(d, k) end
obs.obs_data_set_bool = function(d, k, v) d.values[k] = v end
obs.obs_data_set_int = function(d, k, v) d.values[k] = v end
obs.obs_data_set_string = function(d, k, v) d.values[k] = v end
obs.obs_data_set_array = function(d, k, v) d.values[k] = v end
obs.obs_data_set_default_bool = function(d, k, v) d.defaults[k] = v end
obs.obs_data_set_default_int = function(d, k, v) d.defaults[k] = v end
obs.obs_data_set_default_string = function(d, k, v) d.defaults[k] = v end
obs.obs_data_array_create = function() return { items = {} } end
obs.obs_data_array_release = function() end
obs.obs_data_array_count = function(a) return #a.items end
obs.obs_data_array_item = function(a, i) return a.items[i + 1] end
obs.obs_data_array_push_back = function(a, item) table.insert(a.items, item) end
obs.new_data = new_data

-- ---------- 속성(칸) ----------
local function new_props(parent) return { list = {}, parent = parent } end
obs.obs_properties_create = function() return new_props(nil) end
local function add(props, key, kind, label, extra)
  -- name·desc 는 ReadyToCue 에서 옮긴 시험(test_upd_buttons.lua)이 읽는 이름
  local p = { key = key, name = key, kind = kind, label = label, desc = label, visible = true, enabled = true, items = {}, props = props }
  for k, v in pairs(extra or {}) do p[k] = v end
  table.insert(props.list, p)
  return p
end
obs.obs_properties_add_path = function(props, key, label) return add(props, key, "path", label) end
obs.obs_properties_add_bool = function(props, key, label) return add(props, key, "bool", label) end
obs.obs_properties_add_int = function(props, key, label) return add(props, key, "int", label) end
obs.obs_properties_add_int_slider = function(props, key, label) return add(props, key, "int", label) end
obs.obs_properties_add_text = function(props, key, label) return add(props, key, "text", label) end
obs.obs_properties_add_list = function(props, key, label) return add(props, key, "list", label) end
obs.obs_properties_add_button = function(props, key, label, cb) return add(props, key, "button", label, { cb = cb }) end
obs.obs_properties_add_group = function(props, key, label, _, child)
  child.parent = props
  return add(props, key, "group", label, { child = child, content = child })
end
obs.obs_properties_get_parent = function(props) return props.parent end
obs.obs_property_set_modified_callback = function(p, cb) p.modified = cb end
obs.obs_property_set_visible = function(p, on) p.visible = on end
obs.obs_property_set_enabled = function(p, on) p.enabled = on end
obs.obs_property_list_add_string = function(p, label, value) table.insert(p.items, { label = label, value = value }) end
obs.obs_property_list_clear = function(p) p.items = {} end
function obs.obs_properties_get(props, key)   -- 묶음 안까지 찾는다(libobs 와 같음)
  for _, p in ipairs(props.list) do
    if p.key == key then return p end
    if p.child then
      local found = obs.obs_properties_get(p.child, key)
      if found then return found end
    end
  end
  return nil
end

-- 버튼 누르기: OBS 처럼 그 버튼이 든 묶음의 props 를 넘긴다(맨 위가 아닐 수 있음)
function obs.click(props, key)
  local p = obs.obs_properties_get(props, key)
  assert(p, "버튼 없음: " .. key)
  return p.cb(p.props, p)
end

-- ---------- 소스 ----------
local sources = {}
obs.sources = sources
function obs.add_source(name, uuid, id, files)
  local s = { name = name, uuid = uuid, id = id, settings = new_data(), updates = 0 }
  if files then
    local arr = obs.obs_data_array_create()
    for _, f in ipairs(files) do
      local item = new_data()
      item.values.value = f
      table.insert(arr.items, item)
    end
    s.settings.values.files = arr
  end
  sources[uuid] = s
  return s
end
function obs.files_of(s)
  local out = {}
  local arr = s.settings.values.files
  for _, item in ipairs(arr and arr.items or {}) do table.insert(out, item.values.value) end
  return out
end
obs.obs_enum_sources = function()
  local list = {}
  for _, s in pairs(sources) do table.insert(list, s) end
  return list
end
obs.source_list_release = function() end
obs.obs_source_get_unversioned_id = function(s) return s.id end
obs.obs_source_get_name = function(s) return s.name end
obs.obs_source_get_uuid = function(s) return s.uuid end
obs.obs_get_source_by_uuid = function(uuid) return sources[uuid] end
obs.obs_get_source_by_name = function(name)
  for _, s in pairs(sources) do if s.name == name then return s end end
  return nil
end
obs.obs_source_release = function() end
obs.obs_source_get_settings = function(s) return s.settings end
obs.obs_source_update = function(s, d)
  for k, v in pairs(d.values) do s.settings.values[k] = v end
  s.updates = s.updates + 1
end

-- ---------- 비디오·타이머·단축키 ----------
obs.obs_video_info = function() return {} end
obs.obs_get_video_info = function(ovi)
  ovi.base_width, ovi.base_height = obs.canvas[1], obs.canvas[2]
  return true
end
obs.timers = {}
obs.timer_add = function(fn, ms) table.insert(obs.timers, { fn = fn, ms = ms }) end
obs.timer_remove = function() end
obs.obs_frontend_streaming_active = function() return false end
obs.obs_frontend_recording_active = function() return false end
obs.obs_frontend_replay_buffer_active = function() return false end
obs.obs_frontend_virtualcam_active = function() return false end
obs.obs_frontend_add_event_callback = function() end
obs.obs_frontend_remove_event_callback = function() end
obs.hotkeys = {}
obs.obs_hotkey_register_frontend = function(name, label, fn) obs.hotkeys[name] = { label = label, fn = fn }; return name end
obs.obs_hotkey_load = function() end
obs.obs_hotkey_save = function() return obs.obs_data_array_create() end

-- ---------- 폴더 읽기(시험이 obs.dirs[경로] = { 이름... } 으로 넣는다) ----------
obs.dirs = {}
obs.os_opendir = function(path) return obs.dirs[path] and { names = obs.dirs[path], i = 0 } or nil end
obs.os_readdir = function(d)
  d.i = d.i + 1
  local name = d.names[d.i]
  if name == nil then return nil end
  return { d_name = name:gsub("/$", ""), directory = name:sub(-1) == "/" }
end
obs.os_closedir = function() end

return obs
