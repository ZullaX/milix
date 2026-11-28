<div align="center">
  <img src="../../Resources/AppIcon.png" alt="Milix 앱 아이콘" width="104" height="104">
  <h1>Milix</h1>
  <p><strong>macOS용 타일형 터미널</strong></p>
  <p>창을 여러 패널로 나누고 세션을 정리하며 여러 터미널에 동시에 입력할 수 있습니다.</p>
  <p><a href="https://github.com/ZullaX/milix/releases/latest/download/Milix-arm64.dmg">Apple Silicon용 다운로드</a> · <a href="https://github.com/ZullaX/milix/releases/latest/download/Milix-x86_64.dmg">Intel용 다운로드</a> · <a href="https://github.com/ZullaX/milix/releases">릴리스</a></p>
  <p><a href="../../README.md">English</a></p>
</div>

Milix는 Swift, AppKit, [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)으로 [Linux용 Tilix](https://github.com/gnunn1/tilix)를 macOS에 독립적으로 재구현한 앱입니다.

## 설치

Milix를 사용하려면 **macOS 13 이상**이 필요합니다. Mac에 맞는 DMG를 내려받아 열고 Milix를 **응용 프로그램** 폴더로 드래그하십시오. 설치한 앱을 처음 실행할 때 디스크 이미지가 마운트되어 있으면 Milix에서 이미지를 추출하고 설치 파일을 휴지통으로 옮길 수 있습니다.

Sparkle을 사용하려면 **v0.2.2 이상**을 DMG에서 한 번 설치하십시오. 이후 **Milix → 업데이트 확인…**을 선택하거나 앱 종료 시 자동 설치를 켤 수 있습니다. 공개 빌드에는 ad hoc 서명이 적용됩니다. Gatekeeper의 동작은 Mac의 보안 설정에 따라 달라집니다. [Apple의 안전한 앱 열기 안내](https://support.apple.com/ko-kr/102445)

인터페이스의 기본 언어는 영어입니다. **Milix → 설정 → 모양 → 언어**에서 언어를 변경한 후 Milix를 다시 실행하십시오.

## 기능

- 터미널을 가로 또는 세로로 나누고, 패널과 탭을 윈도우 간에 이동하며, 탭이나 사이드바의 축소판으로 세션을 전환합니다.
- 한 세션의 여러 패널에 입력을 동시에 전송합니다. 각 패널의 참여 여부를 개별적으로 설정할 수 있습니다.
- 패널마다 셸, 서체, 팔레트, 투명도, 그리드 고정을 설정합니다. Tilix 색상 구성표를 JSON으로 가져오거나 내보낼 수 있습니다.
- 레이아웃을 `.tilix` 문서로 저장하고 Finder나 파일 메뉴에서 다시 엽니다.
- 전역 단축키로 드롭다운 터미널을 열거나 Finder의 **Open in Milix** 서비스로 해당 폴더에서 Milix를 실행합니다.
- 스크롤백을 검색하고, 책갈피와 고급 붙여넣기를 사용하며, 키체인에서 암호를 삽입합니다.

## 빌드 및 기여

Xcode와 Swift 6을 사용합니다.

```bash
git clone https://github.com/ZullaX/milix.git
cd milix
swift run Milix
swift test
./scripts/build_dmg.sh
```

DMG는 `dist/`에 생성됩니다. 앱만 빌드하려면 `./scripts/build_app.sh`를 사용하십시오. 개발 정보는 [문서 색인](../README.md), 번역 기여 방법은 [현지화 안내](../localization.md)를 참조하십시오.

## 라이선스 및 제작진

[ZullaX](https://github.com/ZullaX)가 macOS용 Milix를 유지보수합니다. 원래의 Linux용 Tilix는 Gerald Nunn과 기여자들이 만들었습니다. Milix는 [MPL‑2.0](../../LICENSE)에 따라 배포됩니다. [제작진](../../CREDITS.md)과 [아이콘 고지](../../Resources/AppIcon.LICENSE)도 확인하십시오.
