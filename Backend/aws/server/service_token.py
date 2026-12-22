"""The catalog jobs' token for the API.

service_token.py key            a new signing key (a JWK) on stdout
service_token.py token <file>   a token for role service_role signed with it
"""
import base64, hashlib, hmac, json, secrets, sys


def b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def new_key() -> dict:
    return {"kty": "oct", "alg": "HS256", "kid": "service", "k": b64(secrets.token_bytes(32))}


def token(key: dict) -> str:
    secret = base64.urlsafe_b64decode(key["k"] + "=" * (-len(key["k"]) % 4))
    head = b64(json.dumps({"alg": "HS256", "typ": "JWT", "kid": key["kid"]}).encode())
    body = b64(json.dumps({"role": "service_role", "iss": "mybinder"}).encode())
    return f"{head}.{body}." + b64(hmac.new(secret, f"{head}.{body}".encode(), hashlib.sha256).digest())


if __name__ == "__main__":
    if sys.argv[1] == "key":
        print(json.dumps(new_key()))
    else:
        with open(sys.argv[2]) as file:
            print(token(json.load(file)), end="")
