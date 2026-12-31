# MacIme 앱 모듈

- 역할: 오른쪽 Command 단독 입력으로 한/영을 전환하는 메뉴막대 앱. FC660MBT 키보드에서만 오른쪽 Option을 오른쪽 Command로 바꾼다.
- 진입점: `MacImeApp.swift` → `AppDelegate.swift` (메뉴 구성과 기능 연결)
- 의존: macOS 기본 프레임워크만 (AppKit, Carbon, IOKit, ServiceManagement). 외부 패키지 없음. macOS 13 이상.
- 확인: `scripts/build.sh` (자동 테스트 없음, 실제 키보드로 확인)

## 파일

- `RightCommandMonitor.swift`: 오른쪽 Command 단독 입력 감지
- `InputSourceManager.swift`, `SystemShortcut.swift`: 입력 소스 전환
- `KeyRemapper.swift`: FC660MBT 전용 키 변경
- `StatusIcon.swift`, `LoginItem.swift`, `Updater.swift`: 아이콘, 자동 실행, 업데이트
