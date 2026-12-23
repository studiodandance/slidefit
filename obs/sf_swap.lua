-- SlideFit — https://github.com/studiodandance/slidefit
-- Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
-- License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
-- sf_swap.lua — '슬라이드 쇼에 든 사진 바꾸기': 목록을 읽어 변환할 사진·결과 경로를 정하고(plan), 끝나면 그 자리에 바꿔 넣는다(apply).
-- 결과 이름 = <앞 글자><이름>_<원본 경로+설정 요약의 해시>.<형식>. 설정이나 원본이 다르면 이름도 달라
--   같은 이름 사진(a.jpg·a.png, 다른 폴더의 1.jpg)이나 다른 슬라이드 쇼가 쓰는 결과를 덮어쓰지 않는다.
-- 이미 바꾼 사진은 슬라이드 쇼에 적어 둔 원본에서 다시 만든다(변환본을 또 변환하지 않음).
-- 의존: sf_slides (단방향)
local bit = require("bit")
local slides = require("sf_slides")

local M = {}

local HASH_SEED, HASH_MULT = 5381, 33   -- djb2(xor)

local function hash(text)
  local h = HASH_SEED
  for i = 1, #text do h = bit.bxor(bit.tobit(h * HASH_MULT), text:byte(i)) end
  return bit.tohex(h)
end

-- place = { out = 저장 폴더 | nil(사진 옆), folder = 사진 옆에 만들 폴더 이름, prefix, format, stamp }
function M.result_path(src, place)
  local path = src:gsub("\\", "/")
  local dir, base = path:match("^(.*)/([^/]+)$")
  if dir == nil then dir, base = ".", path end
  local stem = base:match("^(.+)%.[^.]*$") or base
  return (place.out or (dir .. "/" .. place.folder)) .. "/" .. place.prefix .. stem .. "_" .. hash(path .. "\n" .. place.stamp)
    .. "." .. place.format
end

-- ids = 슬라이드 쇼 id 목록 → { ids, tasks = {{src, dst}...}(겹치는 사진은 한 번만), by_value = 목록의 값 → {{src, dst}...} }
function M.plan(ids, place)
  local plan = { ids = ids, tasks = {}, by_value = {} }
  local seen = {}
  for _, id in ipairs(ids) do
    for _, entry in ipairs(slides.entries(id)) do
      local pairs_of = {}
      for _, src in ipairs(entry.sources) do
        local task = { src = src, dst = M.result_path(src, place) }
        pairs_of[#pairs_of + 1] = task
        if not seen[task.dst] then
          seen[task.dst] = true
          plan.tasks[#plan.tasks + 1] = task
        end
      end
      plan.by_value[entry.value] = pairs_of
    end
  end
  return plan
end

-- files = 만들어진 결과 경로 목록. 반환 = { shows = 바꾼 슬라이드 쇼 수, photos = 변환본으로 들어 있는 사진 수, missing = 사라진 슬라이드 쇼 수 }
function M.apply(plan, files)
  local done = {}
  for _, f in ipairs(files) do done[f] = true end
  local sum = { shows = 0, photos = 0, missing = 0 }
  for _, id in ipairs(plan.ids) do
    local count = slides.swap(id, plan.by_value, done)
    if count == nil then sum.missing = sum.missing + 1
    elseif count > 0 then
      sum.shows = sum.shows + 1
      sum.photos = sum.photos + count
    end
  end
  return sum
end

return M
