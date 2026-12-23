# SlideFit — https://github.com/studiodandance/slidefit
# Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
# License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
"""OBS 실측 시험: 시험용 장면 모음(SF_test)으로 OBS 를 켜고 websocket 으로 확인한다(맥·윈도우).

시나리오(OBS 를 세 번 켬):
  A. 꽉 채우기 1680×1050 PNG, 하위 폴더 포함, 목록 바꾸기 — 단축키로 변환 → 슬라이드 쇼가 결과로 채워짐·크기·OBS 렌더 안 밀림
     → 한 번 더 누르면 이미 변환된 사진은 건너뛰고 금방 끝남
  B. 여백 넣기 1080×1920 JPG, 목록 뒤에 추가 — 원래 있던 사진 1장 + 결과가 뒤에 붙음
  C. 슬라이드 쇼에 든 사진 바꾸기(슬라이드 쇼 2개·폴더 항목 포함) — 순서 그대로 바뀜·실패는 원본 유지·원본 파일 그대로
     → 크기를 바꿔 다시 누르면 변환본이 아니라 원본에서 만듦
사용: python3 tests/e2e_obs.py   (윈도우: SF_OBS_PORTABLE=<포터블 OBS 폴더>, tests/obs_host.py)
전제: OBS 꺼져 있음, obs-websocket 포트 4455 인증 없음. user.ini 는 백업했다가 끝나면 되돌린다(시험 장면 모음 파일도 지운다).
"""
import asyncio
import json
import shutil
import sys
import time
import uuid
from pathlib import Path

import websockets

sys.path.insert(0, str(Path(__file__).resolve().parent))
import fixtures  # noqa: E402
from obs_host import HOST, WS_PORT  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
OBS_DIR = HOST.obs_dir
SCENES_DIR = OBS_DIR / "basic/scenes"
USER_INI = OBS_DIR / "user.ini"
COLLECTION = "SF_test"
COLLECTION_FILE = SCENES_DIR / f"{COLLECTION}.json"
SCRIPT = ROOT / "obs/slidefit.lua"
WORK = ROOT / "out/e2e"
PHOTOS = WORK / "사진 폴더"          # 한글·공백 경로
LOAD_COPIES = 20                      # 부하용 큰 사진(6000×4000) 수
URL = f"ws://127.0.0.1:{WS_PORT}"
HOTKEY = "slidefit.run"
WAIT_S = 120
SKIPPED_FRAMES_MAX = 3                # 변환 중 렌더 건너뜀 허용(30fps 기준 0.1초)

results = []


def check(name, ok, detail=""):
    results.append(ok)
    print(f"{'PASS' if ok else 'FAIL'}  {name}  {detail}", flush=True)


def make_photos():
    if (PHOTOS / "land_o1.jpg").exists():
        return
    fixtures.make(PHOTOS)
    (PHOTOS / "load").mkdir(exist_ok=True)
    for i in range(LOAD_COPIES):
        shutil.copy2(PHOTOS / "camera_big.jpg", PHOTOS / "load" / f"big{i:02d}.jpg")


def photo_count():
    exts = {".jpg", ".jpeg", ".png"}
    return sum(1 for p in PHOTOS.rglob("*") if p.suffix.lower() in exts and p.name != "broken.jpg"
               and not any(part.startswith("SF_") for part in p.relative_to(PHOTOS).parts))


def build_collection(script_settings, existing_files, extra_files=None):
    slideshow = {"name": "SF_slides", "uuid": str(uuid.uuid4()), "id": "slideshow", "versioned_id": "slideshow",
                 "settings": {"files": [{"value": f, "hidden": False, "selected": False} for f in existing_files]}}
    item = {"name": "SF_slides", "source_uuid": slideshow["uuid"], "visible": True, "id": 1, "pos": {"x": 0.0, "y": 0.0},
            "scale": {"x": 1.0, "y": 1.0}, "align": 5}
    sc = {"name": "SF_A", "uuid": str(uuid.uuid4()), "id": "scene", "versioned_id": "scene",
          "settings": {"id_counter": 1, "custom_size": False, "items": [item]}}
    settings = dict(script_settings, src_dir=PHOTOS.as_posix(), target=slideshow["uuid"])
    if extra_files is not None:   # 두 번째 슬라이드 쇼(C)
        sources = [slideshow, dict(slideshow, name="SF_slides2", uuid=str(uuid.uuid4()), settings={"files": [
            {"value": f, "hidden": False, "selected": False} for f in extra_files]}), sc]
        sc["settings"]["items"].append(dict(item, name="SF_slides2", source_uuid=sources[1]["uuid"], id=2))
        sc["settings"]["id_counter"] = 2
        settings["target"] = "*"
    else:
        sources = [slideshow, sc]
    data = {"name": COLLECTION, "sources": sources, "groups": [], "scene_order": [{"name": "SF_A"}],
            "current_scene": "SF_A", "current_program_scene": "SF_A", "transitions": [], "transition_duration": 300,
            "modules": {"scripts-tool": [{"path": SCRIPT.as_posix(), "settings": settings}]},
            "resolution": {"x": 1920, "y": 1080}, "version": 2}
    SCENES_DIR.mkdir(parents=True, exist_ok=True)
    COLLECTION_FILE.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")


class Obs:
    async def connect(self):
        for _ in range(40):
            try:
                self.ws = await websockets.connect(URL, max_size=None)
                break
            except OSError:
                await asyncio.sleep(1)
        hello = json.loads(await self.ws.recv())
        await self.ws.send(json.dumps({"op": 1, "d": {"rpcVersion": hello["d"]["rpcVersion"], "eventSubscriptions": 0}}))
        await self.ws.recv()

    async def call(self, rtype, data=None):
        rid = uuid.uuid4().hex
        await self.ws.send(json.dumps({"op": 6, "d": {"requestType": rtype, "requestId": rid, "requestData": data or {}}}))
        while True:
            msg = json.loads(await self.ws.recv())
            if msg["op"] == 7 and msg["d"]["requestId"] == rid:
                if not msg["d"]["requestStatus"]["result"]:
                    raise RuntimeError(f"{rtype} 실패: {msg['d']['requestStatus']}")
                return msg["d"].get("responseData", {})

    async def files(self, name="SF_slides"):
        s = (await self.call("GetInputSettings", {"inputName": name}))["inputSettings"]
        return [f["value"] for f in s.get("files", [])]

    async def size(self):
        sid = (await self.call("GetSceneItemId", {"sceneName": "SF_A", "sourceName": "SF_slides"}))["sceneItemId"]
        t = (await self.call("GetSceneItemTransform", {"sceneName": "SF_A", "sceneItemId": sid}))["sceneItemTransform"]
        return int(t["sourceWidth"]), int(t["sourceHeight"])


async def run_and_wait(o, before):
    """단축키로 변환을 시작하고 슬라이드 쇼 목록이 바뀔 때까지 기다린다. 반환 = (목록, 걸린 초, 렌더 건너뜀 수)"""
    stats0 = await o.call("GetStats")
    t0 = time.time()
    await o.call("TriggerHotkeyByName", {"hotkeyName": HOTKEY})
    files = before
    while time.time() - t0 < WAIT_S:
        await asyncio.sleep(0.5)
        files = await o.files()
        if files != before:
            break
    stats1 = await o.call("GetStats")
    return files, time.time() - t0, stats1["renderSkippedFrames"] - stats0["renderSkippedFrames"]


async def scenario_a(o):
    await asyncio.sleep(3)
    files, secs, skipped = await run_and_wait(o, [])
    out_dir = PHOTOS / "SF_1680x1050"
    want = photo_count()
    check("A 단축키 → 슬라이드 쇼가 변환 결과로 채워짐", len(files) == want, f"{len(files)}/{want}장 {secs:.1f}초")
    check("A 모두 결과 폴더의 PNG", files and all(Path(f).parent.resolve().is_relative_to(out_dir.resolve()) and f.endswith(".png")
                                            and Path(f).exists() for f in files), f"{files[:2]}")
    srcs = [p.relative_to(PHOTOS).as_posix() for p in PHOTOS.rglob("*") if p.suffix.lower() in (".jpg", ".png")
            and p.name != "broken.jpg" and not p.relative_to(PHOTOS).parts[0].startswith("SF_")]
    want_order = [Path(r).stem for r in sorted(srcs, key=fixtures.natural_key)]
    check("A 순서 = 파일 이름순(숫자는 크기순)", [Path(f).stem for f in files] == want_order, f"{[Path(f).stem for f in files[:4]]}")
    await asyncio.sleep(1)
    check("A 슬라이드 쇼 크기 1680×1050", await o.size() == (1680, 1050), f"{await o.size()}")
    check(f"A 변환 중 OBS 렌더 건너뜀 {SKIPPED_FRAMES_MAX}프레임 이하", skipped <= SKIPPED_FRAMES_MAX, f"skipped={skipped}")
    probs = [p for f in files for p in fixtures.check_one(Path(f), 1680, 1050, "crop")]
    check("A 결과 사진 픽셀 검사(방향·자른 곳)", not probs, "; ".join(probs[:3]))
    # 한 번 더: 같은 설정이면 다 건너뛰고 금방 끝남(목록은 같으니 결과 파일로 확인)
    mtimes = {f: Path(f).stat().st_mtime for f in files}
    await o.call("TriggerHotkeyByName", {"hotkeyName": HOTKEY})
    await asyncio.sleep(6)
    same = all(Path(f).stat().st_mtime == m for f, m in mtimes.items())
    check("A 다시 누르면 이미 변환된 사진은 다시 만들지 않음", same)


async def scenario_b(o, existing):
    await asyncio.sleep(3)
    files, secs, _ = await run_and_wait(o, [existing])
    want = photo_count() + 1
    check("B 목록 뒤에 추가(원래 1장 + 결과)", len(files) == want and files[0] == existing, f"{len(files)}/{want}장 {secs:.1f}초")
    added = [Path(f) for f in files[1:]]
    check("B 결과는 SF_1080x1920_fit 폴더의 JPG", all(p.parent.parent.name == "SF_1080x1920_fit" or p.parent.name == "SF_1080x1920_fit"
                                                     for p in added) and all(p.suffix == ".jpg" for p in added), f"{added[:1]}")
    probs = [p for f in added for p in fixtures.check_one(f, 1080, 1920, "fit")]
    check("B 결과 사진 픽셀 검사(여백)", not probs, "; ".join(probs[:3]))


async def scenario_c(o, first, second):
    await asyncio.sleep(3)
    before = {p: (p.stat().st_mtime_ns, p.stat().st_size) for p in PHOTOS.glob("*.*") if p.is_file()}
    files, secs, _ = await run_and_wait(o, first)
    await asyncio.sleep(1)
    want = [Path(f).stem for f in first]
    ok = len(files) == len(first) and files[1] == first[1] and all(
        "SF_1920x1080" in f and Path(f).stem.rsplit("_", 1)[0] == w for i, (f, w) in enumerate(zip(files, want)) if i != 1)
    check("C 같은 순서로 바뀌고, 못 읽는 사진은 그대로", ok, f"{secs:.1f}초 {[Path(f).name for f in files]}")
    files2 = await o.files("SF_slides2")
    names = sorted((p.name for p in (PHOTOS / "sub").glob("*.jpg")), key=fixtures.natural_key)
    check("C 두 번째 슬라이드 쇼: 폴더 항목이 그 안 사진 변환본으로 펼쳐짐", len(files2) == len(names) + 1
          and all("SF_1920x1080" in f and Path(f).exists() for f in files2), f"{[Path(f).name for f in files2]}")
    probs = [p for f in files + files2 if f != first[1] for p in fixtures.check_one(Path(f), 1920, 1080, "crop")]
    check("C 결과 사진 픽셀 검사", not probs, "; ".join(probs[:3]))
    check("C 원본 파일은 그대로", before == {p: (p.stat().st_mtime_ns, p.stat().st_size) for p in before})
    await asyncio.sleep(1)
    check("C 크기 1920×1080", await o.size() == (1920, 1080), f"{await o.size()}")


async def scenario_c2(o):
    """C 가 저장한 목록(변환본 + 원본 기록)으로 OBS 를 다시 켜고, 다른 크기로 다시 변환"""
    await asyncio.sleep(3)
    before = await o.files()
    files, _, _ = await run_and_wait(o, before)
    ok = len(files) == len(before) and all(Path(f).parent == PHOTOS / "SF_1080x1920" for i, f in enumerate(files) if i != 1)
    check("C OBS 를 다시 켜고 크기를 바꿔도 원본에서 만듦(변환 폴더 안에 또 만들지 않음)", ok, f"{files[:1]}")
    probs = [p for i, f in enumerate(files) if i != 1 for p in fixtures.check_one(Path(f), 1080, 1920, "crop")]
    check("C 다시 만든 사진 픽셀 검사", not probs, "; ".join(probs[:3]))


def reuse_saved_collection(size):
    """OBS 가 저장한 장면 모음을 그대로 쓰고 스크립트의 크기 설정만 바꾼다"""
    data = json.loads(COLLECTION_FILE.read_text(encoding="utf-8"))
    for script in data["modules"]["scripts-tool"]:
        script["settings"]["size"] = size
    COLLECTION_FILE.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")


def script_log_errors(since):
    logs = sorted((OBS_DIR / "logs").glob("*.txt"), key=lambda p: p.stat().st_mtime)
    if not logs or logs[-1].stat().st_mtime < since:
        return None, []
    text = logs[-1].read_text(encoding="utf-8", errors="replace")
    errors = [line for line in text.splitlines() if "slidefit" in line.lower() and ("error" in line.lower() or "warning" in line.lower())
              and "could not convert" not in line]
    return "[SlideFit] loaded v" in text, errors


async def run_once(script_settings, existing, scenario, extra=None, saved_size=None):
    if saved_size:
        reuse_saved_collection(saved_size)
    else:
        build_collection(script_settings, existing, extra)
    started = time.time()
    HOST.start(["--collection", COLLECTION, "--scene", "SF_A", "--disable-shutdown-check"])
    try:
        o = Obs()
        await o.connect()
        await scenario(o)
        await o.ws.close()
    finally:
        quit_ok = HOST.quit()
        print(f"OBS 종료 {'됨' if quit_ok else '실패'}")
    loaded, errors = script_log_errors(started)
    check("OBS 로그: 스크립트 불러옴·오류 없음", loaded and not errors, f"{loaded} {errors[:3]}")


async def main():
    if HOST.is_running():
        sys.exit("OBS 켜져 있음 — 중단(사용 중일 수 있음)")
    HOST.prepare()
    make_photos()
    for d in list(PHOTOS.rglob("SF_*")):   # C 는 하위 폴더 안에도 결과 폴더를 만든다
        shutil.rmtree(d, ignore_errors=True)   # 시험이 만든 결과 폴더만(이름이 SF_ 로 시작)
    backup = USER_INI.with_name("user.ini.sf-e2e.bak")
    shutil.copy2(USER_INI, backup)
    try:
        text = USER_INI.read_text(encoding="utf-8").replace("ConfirmOnExit=true", "ConfirmOnExit=false")
        USER_INI.write_text(text, encoding="utf-8")
        base = {"source": "folder", "folder_prefix": "SF_", "recursive": True}
        await run_once(dict(base, size="1680x1050", mode="crop", format="png", insert="replace"), [], scenario_a)
        existing = (PHOTOS / "plain.png").as_posix()
        await run_once(dict(base, size="1080x1920", mode="fit", format="jpg", insert="append"), [existing],
                       lambda o: scenario_b(o, existing))
        for d in PHOTOS.rglob("SF_*"):
            shutil.rmtree(d, ignore_errors=True)
        first = [(PHOTOS / n).as_posix() for n in ("portrait_o6.jpg", "broken.jpg", "land_o3.jpg", "한글 이름 사진.jpg", "plain.png")]
        second = [(PHOTOS / "sub").as_posix(), first[0]]
        await run_once(dict(base, source="slides", size="1920x1080", mode="crop", format="png"), first,
                       lambda o: scenario_c(o, first, second), extra=second)
        await run_once(None, None, scenario_c2, saved_size="1080x1920")
    finally:
        shutil.copy2(backup, USER_INI)
        backup.unlink()
        COLLECTION_FILE.unlink(missing_ok=True)
        COLLECTION_FILE.with_suffix(".json.bak").unlink(missing_ok=True)
        HOST.cleanup()
        print("user.ini 원복, 시험 장면 모음 삭제")
    print(f"== {sum(results)}/{len(results)} 통과")
    return all(results)


if __name__ == "__main__":
    sys.exit(0 if asyncio.run(main()) else 1)
