#!/bin/bash
# One-time setup, run by the owner of the Apple Developer account: a Developer ID certificate and a notary key, stored as
# GitHub secrets, so that every release opens without a warning.
#
#   scripts/setup-notarization.sh request
#       makes the private key and the request to upload to Apple
#   scripts/setup-notarization.sh install <developerID_application.cer> <AuthKey_XXXXXXXXXX.p8> <issuer id>
#       checks what Apple gave you and saves the secrets
#
# In between, a release that knows the Team ID (developerTeam in Notcholino/AppUpdater.swift) must be out: without it the
# apps already installed refuse the first update signed by Apple. `install` stops if it isn't.
# DRY_RUN=1 checks everything and saves nothing.
# Keep ~/.notcholino/developer-id safe: whoever has the key can sign apps in your name.
set -euo pipefail

REPO="${REPO:-Peppe37/Notcholino}"
DIR="${DIR:-$HOME/.notcholino/developer-id}"
fail() { echo "$1" >&2; exit 1; }
umask 077

case "${1:-}" in
  request)
    mkdir -p "$DIR"
    [ ! -f "$DIR/key.pem" ] || fail "There is already a key in $DIR. Upload $DIR/request.csr, or move that folder away to start again."
    openssl req -new -newkey rsa:2048 -nodes -keyout "$DIR/key.pem" -out "$DIR/request.csr" -subj "/CN=Notcholino Developer ID" 2>/dev/null
    echo "1. Open https://developer.apple.com/account/resources/certificates/add"
    echo "2. Choose Developer ID Application, then G2 Sub-CA, and upload $DIR/request.csr"
    echo "3. Download the certificate (.cer)"
    echo "4. In https://appstoreconnect.apple.com/access/integrations/api make a team key with the Developer role."
    echo "   Download the .p8 file (Apple lets you do it once) and copy the Issuer ID."
    echo "5. Run: scripts/setup-notarization.sh install <the .cer> <the .p8> <issuer id>"
    ;;

  install)
    [ $# -eq 4 ] || fail "Usage: scripts/setup-notarization.sh install <certificate.cer> <AuthKey_XXXXXXXXXX.p8> <issuer id>"
    cer="$2"; p8="$3"; issuer="$4"
    [ -f "$DIR/key.pem" ] || fail "No key in $DIR: run 'scripts/setup-notarization.sh request' first."
    [ -f "$cer" ] || fail "No certificate at $cer"
    grep -q "BEGIN PRIVATE KEY" "$p8" 2>/dev/null || fail "$p8 is not the .p8 key from App Store Connect"
    key_id="$(basename "$p8" .p8)"; key_id="${key_id#AuthKey_}"
    [[ "$key_id" =~ ^[A-Z0-9]{10}$ ]] || fail "Keep the name Apple gave the key: AuthKey_XXXXXXXXXX.p8"
    [[ "$issuer" =~ ^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$ ]] || fail "The issuer id looks like 12345678-90ab-cdef-1234-567890abcdef"

    work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
    openssl x509 -inform der -in "$cer" -out "$work/cert.pem"
    subject="$(openssl x509 -in "$work/cert.pem" -noout -subject -nameopt multiline)"
    grep -q "Developer ID Application" <<< "$subject" || fail "This is not a Developer ID Application certificate."
    [ "$(openssl x509 -in "$work/cert.pem" -noout -pubkey)" = "$(openssl pkey -in "$DIR/key.pem" -pubout)" ] ||
      fail "This certificate was not made from the request in $DIR."
    team="$(sed -n 's/^ *organizationalUnitName *= *//p' <<< "$subject")"
    echo "Certificate ok, Team ID $team"

    tag="$(gh release view --repo "$REPO" --json tagName -q .tagName)"
    gh api -H "Accept: application/vnd.github.raw" "repos/$REPO/contents/Notcholino/AppUpdater.swift?ref=$tag" > "$work/updater.swift"
    grep -q "developerTeam = \"$team\"" "$work/updater.swift" ||
      fail "$tag, the latest release, does not know Team ID $team yet. Put it in developerTeam (Notcholino/AppUpdater.swift), publish that release, then run this again."

    # Apple's intermediate goes in too: the certificate is not valid without it
    curl -fsSL -o "$work/ca.cer" https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer
    openssl x509 -inform der -in "$work/ca.cer" -out "$work/ca.pem"
    openssl rand -hex 16 > "$DIR/password.txt"
    # Legacy algorithms: the macOS `security` tool can't read the OpenSSL 3 defaults
    openssl pkcs12 -export -inkey "$DIR/key.pem" -in "$work/cert.pem" -certfile "$work/ca.pem" -out "$DIR/developer-id.p12" \
      -passout "file:$DIR/password.txt" -name "Developer ID Application" \
      -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1

    if [ -n "${DRY_RUN:-}" ]; then echo "Dry run: everything checks out, nothing saved in $REPO."; exit 0; fi
    # The certificate goes last: it is the one that switches the release over
    gh secret set NOTARY_KEY --repo "$REPO" < "$p8"
    printf '%s' "$key_id" | gh secret set NOTARY_KEY_ID --repo "$REPO"
    printf '%s' "$issuer" | gh secret set NOTARY_ISSUER_ID --repo "$REPO"
    tr -d '\n' < "$DIR/password.txt" | gh secret set DEVELOPER_ID_P12_PASSWORD --repo "$REPO"
    base64 < "$DIR/developer-id.p12" | tr -d '\n' | gh secret set DEVELOPER_ID_P12 --repo "$REPO"
    echo "Done. The next release is signed and notarized. Try it first without publishing: gh workflow run release.yml --repo $REPO"
    echo "Back up $DIR somewhere safe."
    ;;

  *) sed -n '2,14s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
