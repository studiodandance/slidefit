-- SlideFit — https://github.com/studiodandance/slidefit
-- Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
-- License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
-- sf_util.lua — 로그·오류 감싸기 (ReadyToCue rtc_util.lua 에서 필요한 것만)
local obs = obslua
local C = require("sf_const")

local M = {}

function M.log(fmt, ...)
  obs.script_log(obs.LOG_INFO, C.LOG_PREFIX .. string.format(fmt, ...))
end

function M.warn(fmt, ...)
  obs.script_log(obs.LOG_WARNING, C.LOG_PREFIX .. string.format(fmt, ...))
end

-- 콜백 오류가 스크립트를 멈추지 않게 로그만 남긴다
function M.safe(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then M.warn("error: %s", tostring(err)) end
  return ok
end

return M
