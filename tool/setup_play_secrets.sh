#!/bin/bash
# Sets the secrets that .github/workflows/android.yml needs, in a 'google'
# environment that only the repository owner can approve. Nothing is printed.
#
#   tool/setup_play_secrets.sh ~/Downloads/play-upload-key.json
set -euo pipefail
cd "$(dirname "$0")/.."

JSON="${1:?Give the path of the service account JSON key}"
PROPS=android/keystore.properties
REPO=$(gh repo view --json nameWithOwner --jq .nameWithOwner)

prop() { sed -n "s/^$1=//p" "$PROPS" | tr -d '\r'; }
KEYSTORE=$(prop storeFile)
case "$KEYSTORE" in /*) ;; *) KEYSTORE="android/app/$KEYSTORE" ;; esac

# Check everything before changing anything on GitHub.
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["type"]=="service_account"; print("Service account:", d["client_email"])' "$JSON"
test -s "$KEYSTORE"
for name in storePassword keyAlias keyPassword; do
  test -n "$(prop $name)" || { echo "$name is missing in $PROPS"; exit 1; }
done

echo "Setting up $REPO"
OWNER_ID=$(gh api user --jq .id)
printf '{"reviewers":[{"type":"User","id":%s}]}' "$OWNER_ID" |
  gh api -X PUT "repos/$REPO/environments/google" --input - > /dev/null

put() { gh secret set "$1" --env google --repo "$REPO"; }
base64 < "$KEYSTORE" | tr -d '\n' | put ANDROID_KEYSTORE
printf '%s' "$(prop storePassword)" | put ANDROID_KEYSTORE_PASSWORD
printf '%s' "$(prop keyAlias)" | put ANDROID_KEY_ALIAS
printf '%s' "$(prop keyPassword)" | put ANDROID_KEY_PASSWORD
put PLAY_SERVICE_ACCOUNT_JSON < "$JSON"

gh secret list --env google --repo "$REPO"
echo "Done. You can now delete $JSON"
