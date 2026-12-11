#!/bin/bash
# 새 버전을 GitHub Release 로 배포한다. 설치된 앱은 하루 안에 메뉴에 업데이트를 표시한다.
# 사용: scripts/release.sh 1.2
set -euo pipefail
cd "$(dirname "$0")/.."

V="${1:?버전을 지정하세요 (예: scripts/release.sh 1.2)}"
if [[ -n "$(git status --porcelain)" ]]; then
  echo "커밋되지 않은 변경이 있습니다. 먼저 커밋하세요." >&2
  exit 1
fi

echo "$V" > VERSION
sed -i '' "s/MARKETING_VERSION = [0-9.]*;/MARKETING_VERSION = $V;/" MacIme.xcodeproj/project.pbxproj
scripts/make-dmg.sh

git commit -q -am "Release v$V"
git tag "v$V"
git push -q origin HEAD "v$V"
gh release create "v$V" build/MacIme.dmg --title "MacIme $V" --generate-notes
