# SlideFit — OBS 안에서 사진 크기를 맞추고 이미지 슬라이드 쇼 채우기

© 2026 studio dandance · All rights reserved · 무료 사용, 수정·재배포·판매 금지 ([SlideFit 라이선스](LICENSE.ko.md)) · 오픈소스가 아닙니다.

[English](README.md)

OBS **이미지 슬라이드 쇼**에 사진을 넣으려면 보통 다른 프로그램에서 크기를 먼저 맞춰야 합니다. 폰 사진, 제품 사진, 카메라 사진의 크기가 제각각이기 때문입니다. SlideFit 은 그 일을 OBS 안에서 합니다.

1. 사진을 넣어 둔 슬라이드 쇼(또는 사진 폴더)와 크기(1920 × 1080, 세로 1080 × 1920, 캔버스 크기, 직접 입력)를 고릅니다.
2. **꽉 채우기**(넘치는 곳 자르기)나 **사진 전체 보이기**(여백 넣기)를 고릅니다.
3. **변환하고 슬라이드 쇼에 넣기**를 누르면 뒤에서 변환하고, 끝나면 슬라이드 쇼의 사진을 변환본으로 바꿉니다. 순서는 그대로입니다.

- OBS 밖에서 낮은 우선순위로 돌아가므로 방송·녹화는 그대로 이어집니다. 시험에서 사진 36장(6000 × 4000 21장 포함)을 변환하는 동안 끊긴 프레임은 0이었습니다.
- 원본 사진은 바꾸지 않습니다. 결과는 새 폴더에 저장하고, 같은 설정으로 이미 변환한 사진은 건너뜁니다.
- 폰 사진의 회전을 바로잡고, 색은 sRGB 로 맞춥니다.
- 맥·윈도우, OBS 30 이상. 따로 설치할 프로그램이 없습니다.
- 영어·한국어, 단축키, 자동 업데이트(OBS 를 다시 켤 때만 바뀌고, 방송·녹화 중에는 받지 않음).

## 받기

[Releases](https://github.com/studiodandance/slidefit/releases/latest)에서 `slidefit-v<판>.zip`을 받아 [설치 안내](docs/install.ko.md)를 따라 하세요.

## 라이선스

개인·상업 작업(상업 방송 포함)에 무료로 쓸 수 있습니다. SlideFit 을 고치거나, 다시 배포하거나, 파는 것은 허락하지 않습니다. 자세한 내용은 [LICENSE.ko.md](LICENSE.ko.md)를 보세요. SlideFit 으로 만든 사진은 사용자의 것입니다.

버그 제보와 제안: [이슈](https://github.com/studiodandance/slidefit/issues)

---

SlideFit © 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
