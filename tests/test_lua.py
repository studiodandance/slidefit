# SlideFit — https://github.com/studiodandance/slidefit
# Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
# License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
"""OBS 없이 luajit 으로 도는 Lua 단위 시험 묶음(가짜 obslua = tests/lua/fake_obs.lua).
- test_slidefit.lua: 문구 짝·작업 파일·옵션·칸 보이기·버튼 흐름(시작·진행·끝·취소·실패·사진 없음·바쁨·단축키·끄기)
- test_upd_buttons.lua: 업데이트 묶음 '버전 확인'·'업데이트' 버튼(ReadyToCue 에서 옮김)
- test_utf8.lua: 깨진 UTF-8 거르기(스텁·sf_upd_store)

실행: pytest tests/test_lua.py   (luajit 필요: brew install luajit)
"""
import shutil
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
OBS_DIR = ROOT / "obs"
LUA_DIR = ROOT / "tests" / "lua"
LUAJIT = shutil.which("luajit")
TIMEOUT_S = 30


def run_lua(script: str, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run([LUAJIT, str(LUA_DIR / script), *args], capture_output=True, text=True, timeout=TIMEOUT_S)


@pytest.mark.skipif(LUAJIT is None, reason="luajit 없음")
def test_slidefit_flow(tmp_path: Path) -> None:
    result = run_lua("test_slidefit.lua", f"{OBS_DIR}/", f"{LUA_DIR}/", str(tmp_path))
    assert result.returncode == 0, result.stdout + result.stderr
    assert "FAIL" not in result.stdout


@pytest.mark.skipif(LUAJIT is None, reason="luajit 없음")
def test_upd_buttons() -> None:
    result = run_lua("test_upd_buttons.lua", str(OBS_DIR), str(LUA_DIR))
    assert result.returncode == 0, result.stdout + result.stderr
    assert "FAIL" not in result.stdout


@pytest.mark.skipif(LUAJIT is None, reason="luajit 없음")
def test_utf8_trim() -> None:
    result = run_lua("test_utf8.lua", str(OBS_DIR))
    assert result.returncode == 0, result.stdout + result.stderr


CC = shutil.which("cc")


@pytest.mark.skipif(LUAJIT is None or CC is None, reason="luajit 또는 cc 없음")
@pytest.mark.parametrize("first", ["proc", "net"])
def test_win_process_declarations(tmp_path: Path, first: str) -> None:
    """윈도우: 업데이트 확인과 변환이 어느 순서로 돌아도 프로세스를 띄울 수 있다."""
    lib = tmp_path / "libfake_kernel32.dylib"
    subprocess.run([CC, "-shared", "-fPIC", "-w", "-o", str(lib), str(LUA_DIR / "fake_kernel32.c")], check=True)
    result = run_lua("test_win_ffi.lua", f"{OBS_DIR}/", str(lib), str(tmp_path), first)
    assert result.returncode == 0, result.stdout + result.stderr
