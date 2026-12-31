# MacIme

오른쪽 Command 키로 한/영을 전환하는 macOS 메뉴막대 앱.

- 오른쪽 Command를 **단독으로 눌렀다 떼면** 한국어 ↔ 영어(ABC) 전환
- 오른쪽 Cmd+C 같은 조합은 원래대로 Command로 동작
- 메뉴막대 아이콘이 현재 입력 상태(`KO` / `EN`)를 표시
- FC660MBT 키보드에서만 오른쪽 Option을 오른쪽 Command로 사용 (메뉴에서 끌 수 있음). 앱이 실행 중이면 키보드가 연결될 때마다 다시 적용하며, 앱을 종료해도 이미 적용된 키 변경은 키보드 연결이 끊기거나 재부팅할 때까지 남습니다
- 메뉴: 한영 전환 / FC660MBT 키 변경 / 로그인 시 자동 실행 / 업데이트 확인 / 종료
- 자동 업데이트: 실행 시와 하루 한 번 GitHub Releases를 확인해, 새 버전이 있으면 메뉴 맨 위에 `업데이트 설치` 표시

macOS 13 이상, Apple Silicon · Intel 지원.

## 설치

1. [Releases](../../releases)에서 `MacIme.dmg`를 받아 `MacIme.app`을 `응용 프로그램`으로 옮깁니다.
2. 서명·공증되지 않은 앱이라 처음 실행 시 차단되면 **시스템 설정 → 개인정보 보호 및 보안 → 그래도 열기**를 누르거나 아래 명령을 실행합니다.
   ```bash
   xattr -dr com.apple.quarantine /Applications/MacIme.app
   ```
3. **시스템 설정 → 개인정보 보호 및 보안 → 입력 모니터링**에서 MacIme을 켭니다.
4. 같은 화면의 **손쉬운 사용**에서도 MacIme을 켭니다. 시스템 한영 단축키(Ctrl+Space)를 대신 눌러 전환하는 데 쓰며, 끄면 일부 앱에서 전환이 바로 반영되지 않을 수 있습니다.
   권한을 켠 뒤 MacIme을 종료하고 다시 실행해야 적용됩니다. 시스템 설정의 키보드 단축키에서 `이전 입력 소스 선택`도 켜져 있어야 합니다.

## 빌드

Xcode 없이 Command Line Tools만으로 빌드할 수 있습니다.

```bash
scripts/create-signing-cert.sh   # 최초 1회: 키체인에 자체 서명 인증서 생성
scripts/build.sh --install       # build/MacIme.app 생성 후 /Applications 에 설치
scripts/make-dmg.sh              # build/MacIme.dmg 생성
```

Xcode가 있다면 `MacIme.xcodeproj`를 열어 실행해도 됩니다.

### 서명과 권한

항상 같은 자체 서명 인증서(`MacIme Self-Signed`)로 서명해야 합니다.
macOS는 이 인증서로 앱을 식별하므로, 업데이트해도 입력 모니터링 권한이 유지됩니다.
자동 업데이트도 새 앱이 같은 인증서로 서명된 경우에만 설치합니다.
인증서는 키체인에서 내보내(.p12) 백업해 두세요. 잃어버리면 새 인증서로 서명한 버전은 자동 업데이트가 거부됩니다.

### 배포

```bash
scripts/release.sh 1.2   # VERSION 갱신 → DMG 빌드 → 커밋·태그·푸시 → GitHub Release 생성
```
