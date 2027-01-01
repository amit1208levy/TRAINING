#!/bin/bash
# Pulls the latest main and uploads it to TestFlight from this Mac, the same way
# .github/workflows/testflight.yml does, without waiting for a Mac on GitHub.
# Signs with the Apple account signed in to Xcode (Settings > Apple Accounts),
# so no key is needed here. Run it from the project: ./scripts/upload_from_mac.sh
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE_ID="com.amitlevy.training"
APP_NAME="Rep&Save"
REPO="amit1208levy/TRAINING"

say() { printf '\n==> %s\n' "$1"; }
stop() { printf '\n%s\n' "$1" >&2; exit 1; }

# Only what is in main goes to TestFlight.
if [ -n "$(git status --porcelain)" ]; then
  stop "יש בתיקייה שינויים שלא נשמרו ב-git. אפשר לראות אותם עם git status."
fi
say "מושך את main העדכני"
git checkout -q main
git pull -q --ff-only origin main

command -v xcodebuild >/dev/null || stop "Xcode לא מותקן."
if ! command -v xcodegen >/dev/null; then
  command -v brew >/dev/null || stop "צריך את Homebrew כדי להתקין את XcodeGen: https://brew.sh"
  say "מתקין את XcodeGen"
  brew install xcodegen
fi

# The paid team signed in to Xcode. Set TEAM_ID to choose one if there are several.
TEAM_ID="${TEAM_ID:-$(defaults export com.apple.dt.Xcode - 2>/dev/null | python3 -c '
import plistlib, sys
try:
    prefs = plistlib.loads(sys.stdin.buffer.read())
except Exception:
    sys.exit()
teams = {t.get("teamID") for ts in prefs.get("IDEProvisioningTeamByIdentifier", {}).values()
         for t in ts if not t.get("isFreeProvisioningTeam")}
teams.discard(None)
print(teams.pop() if len(teams) == 1 else "")
' || true)}"
[ -n "$TEAM_ID" ] || stop "לא מצאתי צוות מפתחים ב-Xcode. מתחברים ב-Xcode > Settings > Apple Accounts, או מריצים עם TEAM_ID=<מזהה הצוות> לפני הפקודה."

# GitHub numbers its builds by run, so a build from here gets the last run's
# number and a second part: GitHub's next build is still higher.
RUN=$(curl -fsS "https://api.github.com/repos/$REPO/actions/workflows/testflight.yml/runs?per_page=1" \
  | python3 -c 'import json, sys; r = json.load(sys.stdin)["workflow_runs"][0]; print(r["run_number"], r["status"])') \
  || stop "לא הצלחתי לבדוק ב-GitHub מה מספר הבילד האחרון."
read -r LAST STATUS <<< "$RUN"
if [ "$STATUS" != "completed" ]; then
  stop "ב-GitHub רצה עכשיו בנייה (מספר $LAST). מחכים שתסתיים ומריצים שוב, כדי ששתי ההעלאות לא יתנגשו."
fi
BUILD="$LAST.$(( $(date +%s) / 60 ))"

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

say "בונה את בילד $BUILD"
xcodegen generate --quiet
xcodebuild archive -quiet \
  -project TrainingApp.xcodeproj \
  -scheme TrainingApp \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$WORK/TrainingApp.xcarchive" \
  PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
  APP_DISPLAY_NAME="$APP_NAME" \
  CURRENT_PROJECT_VERSION="$BUILD" \
  CODE_SIGNING_ALLOWED=NO
# Keeps the iCloud entitlements for the export (as in testflight.yml).
codesign --force --sign - --timestamp=none \
  --entitlements Config/TrainingApp.entitlements \
  "$WORK/TrainingApp.xcarchive/Products/Applications/TrainingApp.app"

say "חותם ומעלה ל-TestFlight"
plist="$WORK/ExportOptions.plist"
/usr/libexec/PlistBuddy -c "Add :method string app-store-connect" "$plist" >/dev/null
/usr/libexec/PlistBuddy -c "Add :destination string upload" "$plist"
/usr/libexec/PlistBuddy -c "Add :signingStyle string automatic" "$plist"
/usr/libexec/PlistBuddy -c "Add :teamID string $TEAM_ID" "$plist"
/usr/libexec/PlistBuddy -c "Add :uploadSymbols bool true" "$plist"
/usr/libexec/PlistBuddy -c "Add :manageAppVersionAndBuildNumber bool false" "$plist"
/usr/libexec/PlistBuddy -c "Add :iCloudContainerEnvironment string Production" "$plist"
xcodebuild -exportArchive -quiet \
  -archivePath "$WORK/TrainingApp.xcarchive" \
  -exportOptionsPlist "$plist" \
  -exportPath "$WORK/export" \
  -allowProvisioningUpdates

say "בילד $BUILD הועלה. Apple מעבדת אותו כמה דקות, ואז הוא יופיע ב-TestFlight."
