"""Time the live API with a real login. GETs only, apart from the login itself. Stdlib only.

python scripts/time_api.py            restaurant or admin account (email, then hidden password)
python scripts/time_api.py customer   paste a customer access token (hidden)

Nothing you type is saved or printed. About 25 light requests, one at a time.
"""

import getpass
import http.client
import json
import statistics
import sys
import time

HOST = "api.191.215.53.171.sslip.io"
conn = http.client.HTTPSConnection(HOST, timeout=30)


def call(method: str, path: str, token: str | None = None, body: dict | None = None):
    """Returns (ms, status, parsed JSON). The connection is reused, as the apps do."""
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    start = time.perf_counter()
    conn.request(method, "/api/v1" + path, json.dumps(body) if body else None, headers)
    res = conn.getresponse()
    raw = res.read()
    ms = (time.perf_counter() - start) * 1000
    return ms, res.status, json.loads(raw)


def report(path: str, token: str, runs: int = 6) -> None:
    results = [call("GET", path, token) for _ in range(runs)]
    times = [r[0] for r in results]
    codes = sorted({r[1] for r in results})
    print(
        f"{path:<62} {codes}  median {statistics.median(times):5.0f} ms"
        f"  min {min(times):5.0f}  max {max(times):5.0f}"
    )


def main() -> None:
    conn.connect()  # so TLS setup isn't counted in the first request
    if "customer" in sys.argv[1:]:
        token = getpass.getpass("Customer access token (hidden): ").strip()
        _, status, listing = call("GET", "/restaurants/", token)
        if status != 200:
            sys.exit(f"The API answered {status}. The token may have expired (they last 15 minutes).")
        paths = ["/restaurants/"]
        if listing["data"]:
            paths.append(f"/menu/restaurants/{listing['data'][0]['id']}/menu/")
    else:
        email = input("Email: ").strip()
        password = getpass.getpass("Password (hidden): ")
        ms, status, reply = call("POST", "/auth/login/", body={"email": email, "password": password})
        if status != 200:
            sys.exit(f"Login answered {status}: {reply['error']['message']}")
        print(f"POST /auth/login/  {ms:.0f} ms (one run)")
        token, role = reply["data"]["access"], reply["data"]["user"]["role"]
        if role == "admin":
            paths = ["/dashboard/stats/"]
        elif role == "restaurant_owner":
            paths = ["/orders/restaurant-orders/?page_size=100"]
            mine = call("GET", "/restaurants/mine/", token)[2]["data"]
            if mine:
                paths.append(f"/restaurants/{mine[0]['id']}/dashboard/")
        else:
            sys.exit(f"No timings set up for role {role}.")
    for path in paths:
        report(path, token)


if __name__ == "__main__":
    main()
