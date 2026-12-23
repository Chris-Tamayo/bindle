#!/usr/bin/env python3
"""The API as the app uses it on AWS: PostgREST with Backend/aws/server/postgrest.conf
over a migrated database, with tokens shaped like Cognito's.

Usage: PGRST_DB_URI=postgres://authenticator:...@host/db api_test.py <postgrest binary>
It signs in made-up users and deletes them at the end. Local or CI databases only.
"""
import base64, hashlib, hmac, json, os, secrets, subprocess, sys, tempfile, time, urllib.error, urllib.request, uuid

SERVER = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../aws/server")
CONF = os.path.join(SERVER, "postgrest.conf")
sys.path.insert(0, SERVER)
import service_token  # noqa: E402
PORT = 3999
KEY = secrets.token_bytes(32)
SERVICE_KEY = service_token.new_key()


def b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def token(sub: str, key: bytes = KEY, ttl: int = 3600, **claims) -> str:
    head = b64(json.dumps({"alg": "HS256", "typ": "JWT", "kid": "test"}).encode())
    body = b64(json.dumps({"sub": sub, "token_use": "access", "exp": int(time.time()) + ttl, **claims}).encode())
    return f"{head}.{body}." + b64(hmac.new(key, f"{head}.{body}".encode(), hashlib.sha256).digest())


def rpc(name: str, params: dict | None = None, bearer: str | None = None):
    request = urllib.request.Request(f"http://127.0.0.1:{PORT}/rpc/{name}", json.dumps(params or {}).encode(),
                                     {"content-type": "application/json", "apikey": "mybinder"})
    if bearer:
        request.add_header("authorization", f"Bearer {bearer}")
    try:
        with urllib.request.urlopen(request, timeout=10) as reply:
            return reply.status, json.loads(reply.read() or b"null")
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read() or b"null")


def get(table: str, bearer: str) -> int:
    request = urllib.request.Request(f"http://127.0.0.1:{PORT}/{table}", headers={"authorization": f"Bearer {bearer}"})
    try:
        with urllib.request.urlopen(request, timeout=10) as reply:
            return reply.status
    except urllib.error.HTTPError as error:
        return error.code


def check(what: str, ok: bool, detail=None) -> None:
    print(("ok   " if ok else "FAIL ") + what, "" if ok else detail)
    if not ok:
        sys.exit(1)


def main() -> None:
    with tempfile.NamedTemporaryFile("w", suffix=".json") as jwks:
        json.dump({"keys": [{"kty": "oct", "kid": "test", "alg": "HS256", "k": b64(KEY)}, SERVICE_KEY]}, jwks)
        jwks.flush()
        server = subprocess.Popen([sys.argv[1], CONF], env={**os.environ, "PGRST_JWT_SECRET": f"@{jwks.name}",
                                                            "PGRST_SERVER_PORT": str(PORT)})
        try:
            for _ in range(50):
                try:
                    if rpc("list_card_sets")[0] < 500:
                        break
                except OSError:
                    pass
                time.sleep(0.2)
            else:
                sys.exit("PostgREST didn't come up; its log is above")
            run()
        finally:
            server.terminate()
            server.wait()


def run() -> None:
    name = "test_" + secrets.token_hex(4)
    ash, misty = str(uuid.uuid4()), str(uuid.uuid4())
    a = token(ash, role="authenticated", email="ash@example.com")
    b = token(misty, role="authenticated")

    # The app's order after a first sign-in: load the profile, then claim.
    status, profile = rpc("my_profile", bearer=a)
    check("first my_profile makes the profile", status == 200 and profile["id"] == ash and profile["username"] is None, profile)
    check("claim_username saves", rpc("claim_username", {"desired": name}, a) == (200, name))
    status, profile = rpc("my_profile", bearer=a)
    check("my_profile returns the username", profile["username"] == name, profile)
    status, error = rpc("claim_username", {"desired": name}, b)
    check("a taken username is refused with a message", status == 400 and error["code"] == "P0001" and "taken" in error["message"], error)

    status, _ = rpc("my_profile")
    check("no token can't load a profile", status in (401, 403, 404), status)
    check("a forged token is refused", rpc("my_profile", bearer=token(ash, key=b"x" * 32, role="authenticated"))[0] == 401)
    check("an expired token is refused", rpc("my_profile", bearer=token(ash, ttl=-3600, role="authenticated"))[0] == 401)
    status, sets = rpc("list_card_sets")
    check("anyone can read the catalog", status == 200 and isinstance(sets, list), sets)

    # The catalog jobs write with the server's own token; the app can't.
    run = {"payload": {"source": "test", "language": "en", "set": name, "status": "retried", "error": "test"}}
    status, reply = rpc("record_ingest_run", run, service_token.token(SERVICE_KEY))
    check("the service token can write", status == 200, reply)
    check("a signed-in user can't", rpc("record_ingest_run", run, a)[0] in (401, 403))

    # Granted Pro is set on the server only, and its notes can't be read.
    check("a signed-in user can't grant Pro",
          rpc("grant_pro", {"who": name, "ends_at": None, "note": "me"}, a)[0] in (401, 403, 404))
    for who, bearer in (("a signed-in user", a), ("the service token", service_token.token(SERVICE_KEY))):
        check(f"{who} can't read Pro notes", get("pro_grants", bearer) in (401, 403, 404))

    for user in (a, b):
        check("delete_my_account", rpc("delete_my_account", bearer=user)[0] in (200, 204))


if __name__ == "__main__":
    main()
