-- SlideFit — https://github.com/studiodandance/slidefit
-- Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
-- License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
-- sf_const.lua — 설정 키·기본값·크기 목록·변환기 파일 이름 (SSOT). 의존 없음
local M = {}

M.LOG_PREFIX = "[SlideFit] "
M.POLL_MS = 250                 -- 변환 진행 확인 간격

-- 설정 키(스크립트 설정 obs_data)
M.K_SOURCE = "source"
M.K_SRC = "src_dir"
M.K_RECURSIVE = "recursive"
M.K_SIZE = "size"
M.K_WIDTH = "width"
M.K_HEIGHT = "height"
M.K_MODE = "mode"
M.K_BACKGROUND = "background"
M.K_UPSCALE = "upscale"
M.K_FORMAT = "format"
M.K_QUALITY = "quality"
M.K_DEST = "dest"
M.K_FOLDER_PREFIX = "folder_prefix"
M.K_OTHER_DIR = "other_dir"
M.K_NAME_PREFIX = "name_prefix"
M.K_TARGET = "target"
M.K_INSERT = "insert"
M.K_STATUS = "status"
M.K_RUN = "run"
M.K_CANCEL = "cancel"
M.K_REFRESH = "refresh"
M.HOTKEY_RUN = "slidefit.run"     -- 단축키 이름(설정 > 단축키)

-- 크기 목록: 값 = "<너비>x<높이>" | 캔버스 | 직접 입력
M.SIZE_CANVAS = "canvas"
M.SIZE_CUSTOM = "custom"
M.SIZE_PRESETS = { "1920x1080", "1680x1050", "1280x720", "1080x1920", "3840x2160" }
M.SIZE_DEFAULT = "1920x1080"
M.SIZE_MIN, M.SIZE_MAX = 16, 8192

M.MODE_CROP, M.MODE_FIT = "crop", "fit"
M.BG_BLACK, M.BG_TRANSPARENT = "black", "transparent"
M.FORMAT_PNG, M.FORMAT_JPG = "png", "jpg"
M.QUALITY_DEFAULT, M.QUALITY_MIN, M.QUALITY_MAX = 92, 50, 100
M.DEST_SUBFOLDER, M.DEST_OTHER = "subfolder", "other"
M.INSERT_REPLACE, M.INSERT_APPEND = "replace", "append"
M.TARGET_NONE = ""
M.TARGET_ALL = "*"               -- 모든 이미지 슬라이드 쇼(슬라이드 쇼에 든 사진 바꾸기만)
M.SOURCE_SLIDES, M.SOURCE_FOLDER = "slides", "folder"   -- 어떤 사진을: 슬라이드 쇼에 든 사진 | 폴더의 사진
M.FIT_FOLDER_SUFFIX = "_fit"     -- 여백 넣기 결과 폴더 이름 끝(자르기와 섞이지 않게)

-- 이미지 슬라이드 쇼 소스(OBS image-source 플러그인)
M.SLIDESHOW_ID = "slideshow"
M.SLIDESHOW_FILES = "files"
M.SLIDESHOW_ORIGINS = "slidefit_originals"   -- 우리가 소스 설정에 덧붙이는 칸: [{ value = 변환본, original = 원본 }]
M.IMAGE_EXTS = { jpg = true, jpeg = true, png = true, bmp = true, gif = true, webp = true, tga = true }   -- 폴더째 넣은 항목에서 고를 사진

-- 변환기(코드 폴더 안)·작업 파일(설치 폴더 work/ 안)
M.CONVERTER_WIN = "sf_convert_win.ps1"
M.CONVERTER_MAC = "sf_convert_mac.js"
M.WORK_DIR = "work"
M.JOB_FILE = "job.json"
M.RESULT_FILE = "result.txt"
M.PROC_TAG = "convert"
M.OSASCRIPT = "/usr/bin/osascript"
M.POWERSHELL_REL = "\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"
M.SYSTEM_ROOT_DEFAULT = "C:\\Windows"
M.FAIL_SHOW_MAX = 5              -- 상태 칸에 보여 줄 실패 파일 수

return M
