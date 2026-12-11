#!/bin/bash
# 로그인 키체인에 자체 서명 코드 서명 인증서("MacIme Self-Signed")를 만든다.
# 같은 인증서로 서명하면 빌드가 바뀌어도 macOS가 같은 앱으로 인식해
# 입력 모니터링 권한이 유지된다. Apple 개발자 계정은 필요 없다.
set -euo pipefail

NAME="${MACIME_SIGN_IDENTITY:-MacIme Self-Signed}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "이미 있음: $NAME"
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF

/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.cnf" 2>/dev/null

# p12 로 묶어 키체인에 가져온다 (임시 비밀번호는 가져오기 용도로만 사용)
PASS="macime-import"
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
  -name "$NAME" -out "$TMP/cert.p12" -passout "pass:$PASS"

security import "$TMP/cert.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign
echo "생성 완료: $NAME"
