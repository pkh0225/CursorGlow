# CursorGlow

macOS 포인터 주위에 빛이 번지는 효과를 표시하는 메뉴 막대 앱입니다.

Windows용은 [CursorGlow-Windows](https://github.com/pkh0225/CursorGlow-Windows)에 있습니다. ([내려받기](https://github.com/pkh0225/CursorGlow-Windows/releases/latest))

| 포인터를 따라다니는 빛 | 클릭할 때 퍼지는 원 |
|:---:|:---:|
| <img src="docs/images/glow.png" width="320" alt="포인터 주위에 붉은 빛이 번지는 모습"> | <img src="docs/images/click.png" width="320" alt="클릭한 위치에서 붉은 원이 퍼지는 모습"> |

- 포인터를 따라다니며 은은하게 커졌다 작아지는 빛
- 클릭할 때 퍼지는 원
- 다섯 가지 추천 조합과 색, 크기, 세기 설정
- 텍스트 입력 중처럼 포인터가 숨겨지면 빛도 함께 숨김
- 손쉬운 사용의 '동작 줄이기'를 켜면 커졌다 작아지는 효과를 멈춤

## 설치

macOS 13 이상의 Apple Silicon 맥에서 동작합니다.

1. [최신 릴리스](https://github.com/pkh0225/CursorGlow/releases/latest)에서 `CursorGlow.zip`을 내려받아 압축을 풉니다.
2. `CursorGlow.app`을 응용 프로그램 폴더로 옮기고 엽니다.

Apple 공증을 받지 않은 앱이라 처음 열 때 macOS가 막습니다. 다음과 같이 한 번만 허용하면 됩니다.

1. 앱을 한 번 열어 본 뒤 안내 창을 닫습니다.
2. **시스템 설정 → 개인정보 보호 및 보안**을 엽니다.
3. 아래로 내려 CursorGlow 안내 옆의 **그래도 열기**를 누르고, 확인 창에서 다시 허용합니다.

실행하면 바로 포인터 주위에 빛이 나타납니다. Dock에는 표시되지 않습니다.

### 직접 빌드하기

Swift 6.2 이상(Xcode 26 이상)이 필요합니다.

```bash
git clone https://github.com/pkh0225/CursorGlow.git
cd CursorGlow
./build.sh
ditto build/CursorGlow.app /Applications/CursorGlow.app
open /Applications/CursorGlow.app
```

Xcode에서는 `CursorGlow.xcodeproj`를 열고 실행(⌘R)하면 됩니다. 설치한 앱이 켜져 있으면 빛이 겹쳐 보이므로 먼저 종료하세요.

## 사용법

### 메뉴 막대

화면 위쪽 메뉴 막대에서 <img src="docs/images/menubar-icon.png" width="24" alt="CursorGlow 메뉴 막대 아이콘"> 아이콘을 누르면 메뉴가 열립니다.

<img src="docs/images/menu.png" width="233" alt="정보, 업데이트 확인, 빛 효과 켜기, 로그인할 때 자동 실행, 설정, 종료가 있는 메뉴">

- **CursorGlow 정보**: 버전과 라이선스를 보여 줍니다.
- **업데이트 확인…**: GitHub에 새 버전이 있는지 확인합니다.
- **빛 효과 켜기**: 빛을 켜거나 끕니다. 켜져 있으면 체크가 표시됩니다.
- **로그인할 때 자동 실행**: 맥에 로그인할 때 앱을 자동으로 엽니다. 켜져 있으면 체크가 표시됩니다.
- **설정…**: 설정창을 엽니다.
- **종료**: 앱을 끝내고 포인터 크기를 원래대로 되돌립니다.

### 설정창

<img src="docs/images/settings.png" width="580" alt="추천 조합, 포인터, 빛, 일반 항목이 있는 설정창">

#### 추천 조합

원하는 조합을 누르면 바뀌는 내용을 보여 주고 적용할지 물어봅니다. **적용**을 누르면 빛 색, 빛 크기, 포인터 크기가 바로 바뀝니다.

<img src="docs/images/confirm.png" width="460" alt="오션 블루 조합을 적용할지 묻는 확인 창">

#### 포인터

- **크기**: 1~4배로 조절합니다. **원래 크기**를 누르면 시스템 설정의 크기로 돌아갑니다.
- **색**: macOS가 다른 앱의 변경을 막아 앱에서 직접 바꿀 수 없습니다.
  1. **시스템 설정에서 색 바꾸기…** 를 누릅니다.
  2. **포인터 외곽 색상**과 **포인터 채우기 색상**을 고릅니다. 조합을 적용했다면 설정창의 **추천 색**을 참고하세요.

#### 빛

- **색, 크기, 세기**: 바꾸는 즉시 반영됩니다.
- **커졌다 작아지는 효과**: 빛이 은은하게 움직이는 효과입니다.
- **포인터가 멈추면 이 효과도 멈추기**: 3초 동안 움직이지 않으면 반복 효과를 멈춰 CPU 사용을 줄입니다. 기본으로 꺼져 있습니다.
- **클릭할 때 퍼지는 효과**: 클릭한 위치에서 원이 퍼집니다.

#### 일반

- **로그인할 때 자동으로 실행**: 앱을 응용 프로그램 폴더에 둔 뒤 켜는 것이 좋습니다.
- **새 버전 자동으로 확인**: 실행할 때와 하루에 한 번 확인하고, 새 버전이 있을 때만 알려 줍니다.
- **모두 처음으로 되돌리기…**: 빛 설정과 포인터 크기를 처음 상태로 되돌립니다.

### 업데이트

새 버전 안내에서 **GitHub에서 받기**를 누르면 릴리스 페이지가 열립니다. 새 `CursorGlow.zip`을 받아 메뉴에서 앱을 종료한 뒤 응용 프로그램 폴더의 앱을 교체하세요. 설정은 그대로 유지됩니다.

버전을 확인할 때는 GitHub의 릴리스 페이지에만 접속하며, 설정이나 사용 기록은 보내지 않습니다.

<img src="docs/images/about.png" width="360" alt="버전과 라이선스를 보여 주는 정보 창">

## 알아둘 점

포인터 숨김 감지와 크기 변경에는 Apple이 공개적으로 지원하지 않는 함수를 사용하므로, macOS 업데이트 후 동작하지 않을 수 있습니다.

## 개발

앱 아이콘은 `Icon/make_icon.swift`에서 그립니다. 고친 뒤 `swift Icon/make_icon.swift`를 실행하고 다시 빌드하면 바뀝니다.

## 라이선스

[MIT](LICENSE)
