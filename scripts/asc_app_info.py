#!/usr/bin/env python3
"""Look up the app registered in App Store Connect and print its bundle ID and
name as KEY=value lines (for $GITHUB_ENV).

Reads ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH from the environment. If the
account has more than one app, set BUNDLE_ID_OVERRIDE (a repository variable
named BUNDLE_ID in CI) to choose one. Never prints the key or the token.
"""
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

import jwt  # PyJWT

API_URL = "https://api.appstoreconnect.apple.com/v1/apps?fields[apps]=name,bundleId&limit=200"
BUNDLE_ID_RE = re.compile(r"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$")


def fail(message: str) -> None:
    print(f"::error::{message}", file=sys.stderr)
    sys.exit(1)


def safe_display_name(name: str) -> str:
    # Keep the name usable as an xcodebuild setting and in Info.plist: letters
    # (any script), digits and a few punctuation marks only.
    cleaned = "".join(ch for ch in name if ch.isalnum() or ch in " -&'.!:")
    return " ".join(cleaned.split())[:30] or "Training"


def main() -> None:
    key_id = os.environ.get("ASC_KEY_ID", "")
    issuer_id = os.environ.get("ASC_ISSUER_ID", "")
    key_path = os.environ.get("ASC_KEY_PATH", "")
    wanted = os.environ.get("BUNDLE_ID_OVERRIDE", "").strip()
    if not (key_id and issuer_id and key_path):
        fail("App Store Connect key settings are missing.")

    with open(key_path, encoding="utf-8") as fh:
        private_key = fh.read()

    now = int(time.time())
    try:
        token = jwt.encode(
            {"iss": issuer_id, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
            private_key,
            algorithm="ES256",
            headers={"kid": key_id, "typ": "JWT"},
        )
    except Exception:
        fail("Could not sign the App Store Connect token. Check that ASC_PRIVATE_KEY holds the full .p8 file.")

    request = urllib.request.Request(API_URL, headers={"Authorization": f"Bearer {token}"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            apps = json.load(response).get("data", [])
    except urllib.error.HTTPError as err:
        fail(f"App Store Connect rejected the request (HTTP {err.code}). Check ASC_KEY_ID, ASC_ISSUER_ID and ASC_PRIVATE_KEY.")
    except urllib.error.URLError:
        fail("Could not reach App Store Connect.")

    found = [(a["attributes"].get("bundleId", ""), a["attributes"].get("name", "")) for a in apps]
    if wanted:
        matches = [app for app in found if app[0] == wanted]
    else:
        matches = found
    if len(matches) != 1:
        listed = ", ".join(bundle for bundle, _ in found) or "none"
        fail(
            f"Expected exactly one app, found {len(matches)}. Apps in this account: {listed}. "
            "Set the repository variable BUNDLE_ID to pick one."
        )

    bundle_id, name = matches[0]
    if not BUNDLE_ID_RE.match(bundle_id):
        fail("The bundle ID returned by App Store Connect has an unexpected format.")
    display_name = safe_display_name(name)

    print(f"Using app '{display_name}' ({bundle_id})", file=sys.stderr)
    print(f"BUNDLE_ID={bundle_id}")
    print(f"APP_NAME={display_name}")


if __name__ == "__main__":
    main()
