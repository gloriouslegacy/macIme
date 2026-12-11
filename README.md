# MacIme

오른쪽 Command 키로 한/영을 전환하는 macOS 메뉴막대 앱.

- 오른쪽 Command를 **단독으로 눌렀다 떼면** 한국어 ↔ 영어(ABC) 전환
- 오른쪽 Cmd+C 같은 조합은 원래대로 Command로 동작
- 메뉴막대 아이콘이 현재 입력 상태(`KO` / `EN`)를 표시
- 메뉴: 한영 전환 / 로그인 시 자동 실행 / 종료

macOS 13 이상, Apple Silicon · Intel 지원.

## 설치

1. [Releases](../../releases)에서 `MacIme.dmg`를 받아 `MacIme.app`을 `응용 프로그램`으로 옮깁니다.
2. 서명·공증되지 않은 앱이라 처음 실행 시 차단되면 **시스템 설정 → 개인정보 보호 및 보안 → 그래도 열기**를 누르거나 아래 명령을 실행합니다.
   ```bash
   xattr -dr com.apple.quarantine /Applications/MacIme.app
   ```
3. **시스템 설정 → 개인정보 보호 및 보안 → 입력 모니터링**에서 MacIme을 켭니다.

## 빌드

Xcode 없이 Command Line Tools만으로 빌드할 수 있습니다.

```bash
scripts/build.sh --install   # build/MacIme.app 생성 후 ~/Applications 에 설치
scripts/make-dmg.sh          # build/MacIme.dmg 생성
```

Xcode가 있다면 `MacIme.xcodeproj`를 열어 실행해도 됩니다.
