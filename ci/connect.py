"""App Store Connect, through its API. Safe to run again.

    connect.py register   the two bundle ids, each with App Groups
    connect.py testers    the internal TestFlight group: every build, for the account's owner
    connect.py rename     the app's name in App Store Connect and TestFlight, from project.yml
    connect.py look       after a failed signing: what this key may do, and the app groups a profile made now would carry

The app group itself (group.com.pbordjadze.copingcards) has no API: Xcode's signing makes it, or a person does once
at developer.apple.com › Identifiers › App Groups.
"""
import base64, json, os, re, sys, time, urllib.error, urllib.parse, urllib.request
import jwt

API = "https://api.appstoreconnect.apple.com/v1"
IDS = {"com.pbordjadze.copingcards": "Coping Cards", "com.pbordjadze.copingcards.widgets": "Coping Cards Widgets"}

# Rebuilt from its base64 alone: a pasted key can lose its line breaks.
body = re.sub(r"-----[A-Z ]*-----|\s", "", os.environ["ASC_KEY_P8"])
key = "-----BEGIN PRIVATE KEY-----\n" + "\n".join(re.findall(".{1,64}", body)) + "\n-----END PRIVATE KEY-----\n"
now = int(time.time())
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
                   key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]})


def call(method, path, data=None):
    request = urllib.request.Request(API + path, method=method, data=data and json.dumps({"data": data}).encode(),
                                     headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=60) as reply:
            return json.loads(reply.read() or b"{}").get("data")
    except urllib.error.HTTPError as error:
        raise SystemExit(f"{method} {path}: {error.code} {error.read().decode()}")


def register():
    for identifier, name in IDS.items():
        found = call("GET", "/bundleIds?limit=200&filter[identifier]=" + urllib.parse.quote(identifier))
        bundle = next((b for b in found if b["attributes"]["identifier"] == identifier), None) or call(
            "POST", "/bundleIds", {"type": "bundleIds", "attributes": {"identifier": identifier, "name": name, "platform": "IOS"}})
        have = {c["attributes"]["capabilityType"] for c in call("GET", f"/bundleIds/{bundle['id']}/bundleIdCapabilities")}
        if "APP_GROUPS" not in have:
            call("POST", "/bundleIdCapabilities", {
                "type": "bundleIdCapabilities", "attributes": {"capabilityType": "APP_GROUPS"},
                "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bundle["id"]}}}})
        print(identifier, "ready, with App Groups")


def the_app():
    app = next((a for a in call("GET", "/apps?limit=200") if a["attributes"]["bundleId"] == "com.pbordjadze.copingcards"), None)
    if not app:
        raise SystemExit("App Store Connect has no app for com.pbordjadze.copingcards yet")
    return app


def rename():
    name = re.search(r"CFBundleDisplayName: (.+)", open("project.yml").read())[1].strip()
    for info in call("GET", f"/apps/{the_app()['id']}/appInfos"):
        if (info["attributes"].get("state") or info["attributes"].get("appStoreState")) in ("READY_FOR_DISTRIBUTION", "READY_FOR_SALE", "REPLACED_WITH_NEW_INFO"):
            continue  # what is on sale can't be changed
        for place in call("GET", f"/appInfos/{info['id']}/appInfoLocalizations"):
            if place["attributes"]["name"] != name:
                call("PATCH", f"/appInfoLocalizations/{place['id']}", {"type": "appInfoLocalizations", "id": place["id"], "attributes": {"name": name}})
            print(place["attributes"]["locale"], "is called", name)


def testers():
    app = the_app()
    groups = call("GET", f"/apps/{app['id']}/betaGroups?limit=200")
    group = next((g for g in groups if g["attributes"]["isInternalGroup"]), None) or call("POST", "/betaGroups", {
        "type": "betaGroups", "attributes": {"name": "Team", "isInternalGroup": True, "hasAccessToAllBuilds": True},
        "relationships": {"app": {"data": {"type": "apps", "id": app["id"]}}}})
    present = {(t["attributes"].get("email") or "").lower() for t in call("GET", f"/betaGroups/{group['id']}/betaTesters?limit=200")}
    for user in call("GET", "/users?limit=200"):
        person = user["attributes"]
        # adding someone emails them, so only Paul for now; others when he says
        if "ACCOUNT_HOLDER" in (person.get("roles") or []) and person["username"].lower() not in present:
            call("POST", "/betaTesters", {
                "type": "betaTesters", "attributes": {"email": person["username"], "firstName": person.get("firstName") or "",
                                                      "lastName": person.get("lastName") or ""},
                "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": group["id"]}]}}})
    print("The internal group has the account holder")  # never their addresses: these logs can be public


def look():
    def attempt(what, *request):
        try:
            return call(*request)
        except SystemExit as error:
            print(what, "refused:", str(error)[:600])
    certificates = attempt("Certificates", "GET", "/certificates?limit=200") or []
    print("Certificates:", sorted(c["attributes"]["certificateType"] for c in certificates))
    attempt("Users (only an Admin key may)", "GET", "/users?limit=1")
    signer = next((c["id"] for c in certificates if c["attributes"]["certificateType"].startswith(("DISTRIBUTION", "IOS_DISTRIBUTION"))), None)
    if not signer:
        return print("No distribution certificate to try a profile with")
    for identifier in IDS:
        bundle = next(b for b in call("GET", "/bundleIds?limit=200&filter[identifier]=" + identifier) if b["attributes"]["identifier"] == identifier)
        profile = attempt("A profile for " + identifier, "POST", "/profiles", {
            "type": "profiles", "attributes": {"name": f"Coping Cards check {now}", "profileType": "IOS_APP_STORE"},
            "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bundle["id"]}},
                              "certificates": {"data": [{"type": "certificates", "id": signer}]}}})
        if profile:
            text = base64.b64decode(profile["attributes"]["profileContent"]).decode("utf-8", "replace")
            print(identifier, "app groups in its profile:", re.findall(r"<string>(group\.[^<]+)</string>", text) or "none")
            attempt("Clearing up", "DELETE", f"/profiles/{profile['id']}")


{"register": register, "look": look, "testers": testers, "rename": rename}[sys.argv[1]]()
