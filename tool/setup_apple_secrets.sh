#!/bin/bash
# Sets the secrets that .github/workflows/apple.yml needs, in an 'apple'
# environment that only the repository owner can approve. The files are
# checked against each other first. No secret is printed.
#
#   tool/setup_apple_secrets.sh [--check] dist.p12 app.mobileprovision ApiKey_XXXX.p8
#
# --check only checks the files and changes nothing on GitHub.
set -euo pipefail
cd_root() { cd "$(dirname "$0")/.."; }
abs() { case "$1" in /*) echo "$1" ;; *) echo "$PWD/$1" ;; esac; }

CHECK=no
if [ "${1:-}" = --check ]; then CHECK=yes; shift; fi
[ $# = 3 ] || { sed -n '2,9p' "$0"; exit 1; }
P12=$(abs "$1"); PROFILE=$(abs "$2"); P8=$(abs "$3")
for f in "$P12" "$PROFILE" "$P8"; do
  [ -s "$f" ] || { echo "Not found: $f"; exit 1; }
done
cd_root
BUNDLE_ID=org.americanmonk.kindteleprompter
OPENSSL=/usr/bin/openssl
fail() { echo "STOP: $1"; exit 1; }

read -rsp "Password of $(basename "$P12"): " P12_PW; echo
[ -n "$P12_PW" ] || fail "the .p12 needs a password"
export P12_PW
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

# The key inside the .p12 is never written to disk.
$OPENSSL pkcs12 -in "$P12" -nokeys -passin env:P12_PW > "$TMP/certs.pem" 2>/dev/null ||
  fail "the .p12 does not open; wrong password?"
$OPENSSL pkcs12 -in "$P12" -nocerts -nodes -passin env:P12_PW 2>/dev/null |
  grep "PRIVATE KEY" > /dev/null || fail "the .p12 has no private key in it"

security cms -D -i "$PROFILE" > "$TMP/p.plist" 2>/dev/null || fail "cannot read the profile"
get() { plutil -extract "$1" raw "$TMP/p.plist" 2>/dev/null || true; }
echo "Profile: $(get Name), until $(get ExpirationDate)"
case "$(get Entitlements.application-identifier)" in
  *."$BUNDLE_ID") ;; *) fail "the profile is not for $BUNDLE_ID" ;;
esac
[ "$(get IsXcodeManaged)" != true ] || fail "this profile is managed by Xcode; make one on developer.apple.com"
[ -z "$(get ProvisionedDevices)" ] || fail "this is not an App Store profile"

# The certificate in the .p12 must be one that the profile lists.
sha() { $OPENSSL x509 "$@" -noout -fingerprint -sha1; }
N=$(get DeveloperCertificates); i=0; : > "$TMP/allowed"
while [ "$i" -lt "${N:-0}" ]; do
  get "DeveloperCertificates.$i" | base64 -d > "$TMP/c.der"
  sha -inform der -in "$TMP/c.der" >> "$TMP/allowed"
  i=$((i + 1))
done
awk -v d="$TMP" '/BEGIN CERT/{n++; on=1} on{print > (d "/c" n ".pem")} /END CERT/{on=0}' "$TMP/certs.pem"
MATCH=
for c in "$TMP"/c[0-9]*.pem; do
  [ -f "$c" ] || continue
  if grep -qxF "$(sha -in "$c")" "$TMP/allowed"; then MATCH=$c; fi
done
[ -n "$MATCH" ] || fail "the profile was made for another certificate than the one in the .p12"
$OPENSSL x509 -in "$MATCH" -noout -checkend 0 > /dev/null || fail "the certificate has run out"
echo "Certificate: matches, $($OPENSSL x509 -in "$MATCH" -noout -enddate)"

grep "BEGIN PRIVATE KEY" "$P8" > /dev/null || fail "$(basename "$P8") is not an API key"
KEY_ID=$(basename "$P8" .p8); KEY_ID=${KEY_ID##*_}
echo "API key: $KEY_ID"

if [ "$CHECK" = yes ]; then echo "All files fit. Nothing was changed."; exit 0; fi

REPO=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
echo "Setting up $REPO"
OWNER_ID=$(gh api user --jq .id)
printf '{"reviewers":[{"type":"User","id":%s}]}' "$OWNER_ID" |
  gh api -X PUT "repos/$REPO/environments/apple" --input - > /dev/null

put() { gh secret set "$1" --env apple --repo "$REPO"; }
base64 < "$P12" | tr -d '\n' | put APPLE_DIST_P12
printf '%s' "$P12_PW" | put APPLE_P12_PASSWORD
base64 < "$PROFILE" | tr -d '\n' | put IOS_PROFILE
printf '%s' "$KEY_ID" | put ASC_KEY_ID
put ASC_KEY_P8 < "$P8"

gh secret list --env apple --repo "$REPO"
echo "Done. Keep the .p12 and .p8 somewhere private, or delete the .p12."
