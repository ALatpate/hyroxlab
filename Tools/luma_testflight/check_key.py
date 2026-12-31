#!/usr/bin/env python3
"""Asks Apple whether the four signing details work, before a Mac is asked for.

Reads KEY_ID, ISSUER_ID, PRIVATE_KEY and TEAM_ID from the environment. Says which one is wrong and in
what way, and never what any of them is. Needs PyJWT and cryptography.
"""
import base64
import json
import os
import plistlib
import re
import sys
import time
import urllib.error
import urllib.request

BUNDLE = "ie.hyroxlab.noop"
GROUP = "group.ie.hyroxlab.noop.staging"
API = "https://api.appstoreconnect.apple.com/v1/"
UUID = r"[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}"


def looks(value):
    """What a value looks like, without repeating any of it."""
    if not value:
        return "empty"
    if "PRIVATE KEY" in value:
        return "the private key"
    if re.fullmatch(UUID, value):
        return "an Issuer ID"
    if re.fullmatch(r"[A-Z0-9]{10}", value):
        return "ten capital letters and digits, as a Key ID or Team ID is"
    return f"{len(value)} characters of another kind"


def shapes(key_id, issuer, team, pem):
    wrong = []
    if not re.fullmatch(r"[A-Z0-9]{10}", key_id):
        wrong.append(f"ASC_KEY_ID should be ten capital letters and digits; it is {looks(key_id)}")
    if not re.fullmatch(UUID, issuer):
        wrong.append(f"ASC_ISSUER_ID should be a long code with four dashes; it is {looks(issuer)}")
    if not re.fullmatch(r"[A-Z0-9]{10}", team):
        wrong.append(f"APPLE_TEAM_ID should be ten capital letters and digits; it is {looks(team)}")
    if key_id and key_id == team:
        wrong.append("ASC_KEY_ID and APPLE_TEAM_ID are the same value; they are two different codes")
    if not (pem.startswith("-----BEGIN PRIVATE KEY-----") and pem.endswith("-----END PRIVATE KEY-----")):
        wrong.append("ASC_PRIVATE_KEY should start with the BEGIN line and end with the END line")
    return wrong


def ask(path, token, method="GET", send=None):
    request = urllib.request.Request(API + path, method=method, data=json.dumps(send).encode() if send else None,
                                     headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=30) as answer:
            text = answer.read()
            return answer.status, json.loads(text) if text else {}
    except urllib.error.HTTPError as error:
        try:
            return error.code, json.load(error)
        except ValueError:
            return error.code, {}


def reason(body):
    return "; ".join(f"{e.get('code')}: {e.get('title')}" for e in body.get("errors", []))


def groups_of(bundle_ref, token):
    """The App Groups an App ID is linked to, read out of a profile made for the purpose and removed again.

    The API says whether App Groups is ticked, and not which groups are. None when it cannot be told.
    """
    status, body = ask("certificates?limit=50", token)
    certs = [c for c in body.get("data", []) if "DISTRIBUTION" in str(c["attributes"].get("certificateType"))]
    print(f"distribution certificates: {len(certs)}")
    for cert in certs:
        status, body = ask("profiles", token, "POST", {"data": {
            "type": "profiles", "attributes": {"name": f"Luma check {int(time.time() * 1000)}", "profileType": "IOS_APP_STORE"},
            "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bundle_ref}},
                              "certificates": {"data": [{"type": "certificates", "id": cert["id"]}]}}}})
        if status != 201:
            print(f"a profile to look into could not be made: {status} ({reason(body)})")
            continue
        made = body["data"]
        ask("profiles/" + made["id"], token, "DELETE")
        raw = base64.b64decode(made["attributes"]["profileContent"])
        inside = plistlib.loads(raw[raw.index(b"<?xml"):raw.index(b"</plist>") + 8])
        return inside.get("Entitlements", {}).get("com.apple.security.application-groups", [])
    return None


def main():
    key_id, issuer, team, pem = (os.environ.get(n, "").strip() for n in ("KEY_ID", "ISSUER_ID", "TEAM_ID", "PRIVATE_KEY"))
    wrong = shapes(key_id, issuer, team, pem)
    if wrong:
        return wrong
    import jwt
    now = int(time.time())
    try:
        token = jwt.encode({"iss": issuer, "iat": now - 30, "exp": now + 600, "aud": "appstoreconnect-v1"},
                           pem, algorithm="ES256", headers={"kid": key_id, "typ": "JWT"})
    except Exception as error:  # the message could quote the key
        return [f"ASC_PRIVATE_KEY cannot be read as a key ({type(error).__name__}); part of it may be missing"]
    status, body = ask(f"bundleIds?filter[identifier]={BUNDLE}&limit=20", token)
    if status == 401:
        return [f"Apple does not know this key ({reason(body)}): the Key ID, the Issuer ID and the .p8 file do not belong together"]
    if status != 200:
        return [f"Apple answered {status} ({reason(body)})"]
    print("Apple accepts the key")
    found = [b["attributes"] for b in body.get("data", []) if b["attributes"].get("identifier") == BUNDLE]
    if not found:
        wrong.append(f"the App ID {BUNDLE} is not registered in this account")
    elif found[0].get("seedId") != team:
        wrong.append("APPLE_TEAM_ID is not the team this key belongs to")
    for bundle in (BUNDLE, BUNDLE + ".widgets"):
        status, body = ask(f"bundleIds?filter[identifier]={bundle}&include=bundleIdCapabilities&limit=20", token)
        if not any(b["attributes"].get("identifier") == bundle for b in body.get("data", [])):
            if bundle != BUNDLE:
                wrong.append(f"the App ID {bundle} is not registered in this account")
            continue
        has = {c["attributes"].get("capabilityType") for c in body.get("included", []) if c.get("type") == "bundleIdCapabilities"}
        print(f"{bundle}: " + ", ".join(sorted(str(h) for h in has)))
        for need in ["APP_GROUPS"] + (["HEALTHKIT"] if bundle == BUNDLE else []):
            if need not in has:
                wrong.append(f"{bundle} does not have {need} ticked")
        ref = next(b["id"] for b in body["data"] if b["attributes"].get("identifier") == bundle)
        groups = groups_of(ref, token)
        if groups is not None:
            print(f"{bundle} is linked to: {', '.join(groups) or 'no group'}")
            if GROUP not in groups:
                wrong.append(f"{bundle} is not linked to {GROUP}")
    status, body = ask("users?limit=1", token)
    print(f"reading the team's users, which takes the Admin role: {status}")
    if status == 403:
        wrong.append("the key does not have the Admin role")
    status, body = ask(f"apps?filter[bundleId]={BUNDLE}", token)
    if status == 200 and not body.get("data"):
        wrong.append("there is no app with this Bundle ID in App Store Connect")
    return wrong


if __name__ == "__main__":
    problems = main()
    for p in problems:
        print("::error::" + p)
    sys.exit(1 if problems else 0)
