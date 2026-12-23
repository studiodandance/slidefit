# SlideFit — https://github.com/studiodandance/slidefit
# Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
# License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
"""코드를 실행하지 않고 보는 규칙 검사.
- 모든 코드 파일 머리에 저작권 3줄
- 파일 읽기·쓰기는 sf_fs 만(윈도우 한글 경로: io.open 은 ANSI). 변환기는 OBS 밖 프로그램이라 예외
- 화면 문구 키(T.t("…"))가 sf_i18n 에 있음
- 변환기 PowerShell 파일은 UTF-8 BOM + CRLF(윈도우 PowerShell 5.1 이 한글을 바르게 읽는 조건)
- ReadyToCue 에서 옮기다 남은 이름(rtc_·RTC_) 없음
- 배포 묶음(core)에 변환기 두 개가 들어감
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OBS_DIR = ROOT / "obs"
HEADER_FIRST = "SlideFit — https://github.com/studiodandance/slidefit"
HEADER_LINES = 3
FS_OWNER = "sf_fs.lua"
FS_CALLS = re.compile(r"\b(io\.open|os\.rename|os\.remove|io\.lines)\b")
T_KEY = re.compile(r"""\bT\.t\(\s*["']([a-z0-9_]+)["']""")
LEFTOVER = re.compile(r"\brtc_\w+|\bRTC_\w+")
LEFTOVER_ALLOWED = ("ReadyToCue rtc_", "ReadyToCue rtc-boot")   # 출처를 밝히는 주석
CONVERTERS = ("sf_convert_mac.js", "sf_convert_win.ps1")


def code_files() -> list[Path]:
    obs = [p for p in OBS_DIR.rglob("*") if p.suffix in (".lua", ".js", ".ps1") and "work" not in p.parts]
    rest = [p for p in (ROOT / "tests").rglob("*") if p.suffix in (".py", ".lua") and "__pycache__" not in p.parts]
    return sorted(obs + rest + sorted((ROOT / "tools").glob("*.py")))


def test_header_on_every_code_file() -> None:
    missing = []
    for path in code_files():
        head = path.read_text(encoding="utf-8-sig").splitlines()[:HEADER_LINES]
        if not head or HEADER_FIRST not in head[0] or "All rights reserved" not in head[1] or "SlideFit License" not in head[2]:
            missing.append(path.relative_to(ROOT).as_posix())
    assert not missing, missing


def test_file_io_only_in_sf_fs() -> None:
    bad = []
    for path in OBS_DIR.glob("*.lua"):
        if path.name == FS_OWNER:
            continue
        for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            code = line.split("--", 1)[0]
            if FS_CALLS.search(code):
                bad.append(f"{path.name}:{n}")
    assert not bad, bad


def test_ui_keys_exist() -> None:
    sys.path.insert(0, str(ROOT / "tests"))
    i18n = (OBS_DIR / "sf_i18n.lua").read_text(encoding="utf-8")
    known = set(re.findall(r"^\s+([a-z0-9_]+) = ", i18n, re.M))
    used = {k for p in OBS_DIR.glob("*.lua") for line in p.read_text(encoding="utf-8").splitlines()
            for k in T_KEY.findall(line.split("--", 1)[0])}   # 주석 속 사용 예시는 빼고
    # sf_ui 의 상태 키는 변수로 넘어온다(UI.options 의 두 번째 반환값)
    used |= set(re.findall(r'return nil, "(status_\w+)"', (OBS_DIR / "sf_ui.lua").read_text(encoding="utf-8")))
    assert used - known == set(), sorted(used - known)


def test_powershell_bom_crlf() -> None:
    data = (OBS_DIR / "sf_convert_win.ps1").read_bytes()
    assert data.startswith(b"\xef\xbb\xbf"), "UTF-8 BOM 없음"
    assert b"\n" not in data.replace(b"\r\n", b""), "LF 만 있는 줄이 있음"


def test_no_leftover_names() -> None:
    bad = []
    for path in code_files():
        for n, line in enumerate(path.read_text(encoding="utf-8-sig").splitlines(), 1):
            if LEFTOVER.search(line) and not any(a in line for a in LEFTOVER_ALLOWED):
                bad.append(f"{path.relative_to(ROOT).as_posix()}:{n}")
    bad = [b for b in bad if not b.startswith("tests/test_static.py")]
    assert not bad, bad


def test_release_core_has_converters() -> None:
    sys.path.insert(0, str(ROOT / "tools"))
    import release  # noqa: E402

    names = set(release.core_files())
    for conv in CONVERTERS:
        assert f"core/{conv}" in names, conv
    assert "core/slidefit.lua" in names and "core/sf_version.lua" in names
