"""Minimal App Store Connect API client. Credentials come from env vars:
ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH (never committed)."""
import os, time, jwt, requests

BASE = "https://api.appstoreconnect.apple.com/v1"
_tok = {"t": None, "exp": 0}

def token():
    if time.time() < _tok["exp"] - 60:
        return _tok["t"]
    key = open(os.environ["ASC_KEY_PATH"]).read()
    exp = int(time.time()) + 15 * 60
    _tok["t"] = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "exp": exp, "aud": "appstoreconnect-v1"},
                           key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
    _tok["exp"] = exp
    return _tok["t"]

def req(method, path, **kw):
    url = path if path.startswith("http") else BASE + path
    for attempt in range(5):
        r = requests.request(method, url, headers={"Authorization": f"Bearer {token()}"}, timeout=60, **kw)
        if r.status_code == 429 or r.status_code >= 500:
            time.sleep(2 + attempt * 3); continue
        if r.status_code >= 400:
            raise RuntimeError(f"{method} {path} -> {r.status_code}: {r.text[:800]}")
        return r.json() if r.text else {}
    raise RuntimeError(f"{method} {path} failed after retries")

def get_all(path, params=None):
    out, url = [], path
    while url:
        d = req("GET", url, params=params); params = None
        out += d.get("data", []); url = d.get("links", {}).get("next")
    return out
