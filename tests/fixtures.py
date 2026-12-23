# SlideFit — https://github.com/studiodandance/slidefit
# Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
# License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
"""변환기 시험용 사진 만들기 + 결과 픽셀 검사(맥·윈도우 공용, Pillow 필요).

사진은 '보이는 모습'이 늘 같도록 만든다: 네 귀퉁이 색(왼위 빨강·오른위 초록·왼아래 파랑·오른아래 노랑)과
위·아래 끝 흰 띠(높이 5%). EXIF 회전 사진은 원본 픽셀을 거꾸로 돌려 저장해, 회전을 제대로 적용해야 같은 모습이 된다.
사용: python fixtures.py make <폴더>      # 시험 사진 만들기
      python fixtures.py check <결과 폴더> <너비> <높이> <crop|fit> [png|jpg]
"""
import re
import sys
from pathlib import Path

from PIL import Image, ImageOps

RED, GREEN, BLUE, YELLOW, WHITE = (230, 30, 30), (30, 200, 60), (40, 60, 230), (240, 220, 30), (255, 255, 255)
BAND = 0.05            # 위·아래 흰 띠 높이(사진 높이 비율)
ORIENT_TAG = 0x0112
# 보이는 모습 → 저장할 원본 픽셀(EXIF 방향 n 을 적용하면 보이는 모습이 되도록 거꾸로)
TO_RAW = {1: None, 2: Image.Transpose.FLIP_LEFT_RIGHT, 3: Image.Transpose.ROTATE_180, 4: Image.Transpose.FLIP_TOP_BOTTOM,
          5: Image.Transpose.TRANSPOSE, 6: Image.Transpose.ROTATE_90, 7: Image.Transpose.TRANSVERSE, 8: Image.Transpose.ROTATE_270}
COLOR_TOL = 40         # JPG·크기 조절 뒤 색 오차 허용
JPG_QUALITY = 92


def pattern(w, h, mode="RGB"):
    im = Image.new(mode, (w, h))
    hw, hh = w // 2, h // 2
    for box, c in (((0, 0, hw, hh), RED), ((hw, 0, w, hh), GREEN), ((0, hh, hw, h), BLUE), ((hw, hh, w, h), YELLOW)):
        im.paste(c + ((255,) if mode == "RGBA" else ()), box)
    band = max(1, int(h * BAND))
    im.paste(WHITE + ((255,) if mode == "RGBA" else ()), (0, 0, w, band))
    im.paste(WHITE + ((255,) if mode == "RGBA" else ()), (0, h - band, w, h))
    return im


def save_oriented(view, path, orient):
    raw = view if TO_RAW[orient] is None else view.transpose(TO_RAW[orient])
    exif = Image.Exif()
    exif[ORIENT_TAG] = orient
    raw.save(path, quality=JPG_QUALITY, exif=exif)
    back = ImageOps.exif_transpose(Image.open(path))
    assert back.size == view.size, f"{path.name}: 방향 {orient} 되돌리기 크기 다름"


def make(folder):
    d = Path(folder)
    (d / "sub").mkdir(parents=True, exist_ok=True)
    land = pattern(4000, 3000)
    for o in range(1, 9):
        save_oriented(land, d / f"land_o{o}.jpg", o)
    save_oriented(pattern(3000, 4000), d / "portrait.jpg", 1)
    save_oriented(pattern(3000, 4000), d / "portrait_o6.jpg", 6)
    pattern(800, 500).save(d / "small.jpg", quality=JPG_QUALITY)
    pattern(6000, 4000).save(d / "camera_big.jpg", quality=JPG_QUALITY)
    pattern(1600, 1200).save(d / "한글 이름 사진.jpg", quality=JPG_QUALITY)
    rgba = Image.new("RGBA", (1200, 1200), (0, 0, 0, 0))
    rgba.paste(pattern(600, 600, "RGBA"), (300, 300))
    rgba.save(d / "transparent.png")
    pattern(2000, 1500).save(d / "plain.png")
    pattern(2000, 1500).save(d / "sub" / "inner.jpg", quality=JPG_QUALITY)
    (d / "broken.jpg").write_bytes(b"not an image at all")
    (d / "notes.txt").write_text("not an image", encoding="utf-8")
    print(f"시험 사진 {len(list(d.rglob('*')))}개 항목 → {d}")


def natural_key(rel):
    """변환기와 같은 순서: 소문자 + 숫자는 20자리로 채워 글자 순(코드 값) 비교."""
    return re.sub(r"\d+", lambda m: m.group(0).zfill(20), rel.lower())


def near(px, c):
    return all(abs(a - b) <= COLOR_TOL for a, b in zip(px[:3], c))


def check_one(path, w, h, mode):
    """반환 = 문제 목록(빈 목록 = 통과)."""
    im = Image.open(path)
    probs = []
    if im.size != (w, h):
        return [f"크기 {im.size} ≠ {(w, h)}"]
    rgba = im.convert("RGBA")
    name = path.name
    if "transparent" in name:
        return probs   # 투명 사진은 크기만(모양이 달라 귀퉁이 검사 안 함)
    view_w = 3000 if "portrait" in name else 4000
    view_h = 4000 if "portrait" in name else 3000
    if "small" in name:
        view_w, view_h = 800, 500
    if "camera" in name or name.startswith("big"):   # 부하용 복사본(big00…)도 카메라 사진
        view_w, view_h = 6000, 4000
    if mode == "crop":
        s = max(w / view_w, h / view_h)
        ox, oy = (view_w * s - w) / 2, (view_h * s - h) / 2
    else:
        s = min(w / view_w, h / view_h)
        ox, oy = -(w - view_w * s) / 2, -(h - view_h * s) / 2

    def at(vx, vy):   # 보이는 모습의 비율 좌표 → 결과 픽셀
        x, y = int(vx * view_w * s - ox), int(vy * view_h * s - oy)
        return rgba.getpixel((min(max(x, 0), w - 1), min(max(y, 0), h - 1)))
    for (vx, vy), c, label in (((0.25, 0.3), RED, "왼위"), ((0.75, 0.3), GREEN, "오른위"),
                               ((0.25, 0.7), BLUE, "왼아래"), ((0.75, 0.7), YELLOW, "오른아래")):
        px = at(vx, vy)
        if not near(px, c):
            probs.append(f"{label} {px[:3]} ≠ {c}")
    # 위 흰 띠: 결과 맨 윗줄이 띠 안이면 흰색, 잘려 나갔으면 빨강·초록(가운데를 기준으로 잘랐는지)
    band_px = BAND * view_h * s - max(oy, 0)
    top = rgba.getpixel((w // 4, 1))
    if mode == "crop" and band_px > 3 and not near(top, WHITE):
        probs.append(f"위 흰 띠가 있어야 함 {top[:3]}")
    if mode == "crop" and band_px < -3 and near(top, WHITE):
        probs.append("자르기인데 위 흰 띠가 남음(가운데를 안 자름)")
    if mode == "fit" and view_w / view_h < w / h:
        side = rgba.getpixel((1, h // 2))
        if not (side[3] == 0 or near(side, (0, 0, 0))):
            probs.append(f"여백 넣기인데 왼쪽이 여백이 아님 {side}")
    return probs


def check(folder, w, h, mode, fmt="png"):
    files = sorted(p for p in Path(folder).rglob(f"*.{fmt}") if not p.name.startswith("."))
    bad = 0
    for p in files:
        probs = check_one(p, int(w), int(h), mode)
        print(("PASS " if not probs else "FAIL ") + p.name + ("" if not probs else "  " + "; ".join(probs)))
        bad += bool(probs)
    print(f"== {len(files) - bad}/{len(files)} 통과")
    return bad == 0


if __name__ == "__main__":
    if sys.argv[1] == "make":
        make(sys.argv[2])
    else:
        sys.exit(0 if check(*sys.argv[2:]) else 1)
