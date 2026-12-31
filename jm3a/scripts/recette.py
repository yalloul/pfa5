#!/usr/bin/env python3
"""Recette multi-utilisateur sur un environnement Docker de démonstration."""
import concurrent.futures
import json
import os
import subprocess
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path


BASE = os.environ.get("JM3A_TEST_ORIGIN", "http://localhost:8092").rstrip("/")


def demo_password():
    if os.environ.get("JM3A_TEST_PASSWORD"):
        return os.environ["JM3A_TEST_PASSWORD"]
    env = Path(__file__).resolve().parents[1] / ".env"
    if env.is_file():
        for line in env.read_text().splitlines():
            if line.startswith("JM3A_TEST_PASSWORD="):
                return line.split("=", 1)[1]
    raise RuntimeError("Définissez JM3A_TEST_PASSWORD dans .env ou dans votre terminal.")


PASSWORD = demo_password()


class Failure(Exception):
    def __init__(self, status, message):
        super().__init__(f"HTTP {status}: {message}")
        self.status = status


def request(path, *, token=None, data=None, form=None, post=False):
    headers = {"Accept": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    body = None
    if form is not None:
        body = urllib.parse.urlencode(form).encode()
        headers["Content-Type"] = "application/x-www-form-urlencoded"
    if data is not None:
        body = json.dumps(data).encode()
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(BASE + path, body, headers, method="POST" if post or body is not None else "GET")
    try:
        with urllib.request.urlopen(req, timeout=12) as response:
            payload = response.read()
            return json.loads(payload) if payload else None
    except urllib.error.HTTPError as error:
        raise Failure(error.code, error.read().decode(errors="replace")) from None


def login(user):
    return request("/auth/realms/jm3a/protocol/openid-connect/token", form={
        "client_id": "jm3a-app", "grant_type": "password", "username": user, "password": PASSWORD,
    })["access_token"]


def wait_for(action, timeout=25):
    end = time.monotonic() + timeout
    last = None
    while time.monotonic() < end:
        try:
            last = action()
            if last:
                return last
        except (Failure, urllib.error.URLError) as error:
            last = error
        time.sleep(0.5)
    raise AssertionError(f"État attendu jamais atteint : {last}")


def expect(status, action):
    try:
        action()
    except Failure as error:
        assert error.status == status, error
        return
    raise AssertionError(f"Statut HTTP {status} attendu")


def main():
    wait_for(lambda: request("/api/catalog/products"), timeout=100)
    wait_for(lambda: request("/auth/realms/jm3a/.well-known/openid-configuration").get("issuer"), timeout=110)
    users = {user: wait_for(lambda: login(user), timeout=45)
             for user in ("epicier", "nadia", "youssef", "salma", "livreur", "admin", "sara", "marketsale")}

    def as_user(user, path, data=None, post=False):
        return request(path, token=users[user], data=data, post=post)

    def publish(label, minimum=3, capacity=3, cutoff=30):
        offer=as_user("epicier", "/api/orders/manage/slots", {
            "point": label, "dropLat":34.055,"dropLon":-6.789, "closeInMinutes": cutoff, "handoffInMinutes": cutoff+30,
            "minimum": minimum, "capacity": capacity, "tripFee": 1500,
        })
        sid=offer["id"]
        assert offer["status"]=="OFFERED"
        assert not any(r["id"]==sid for r in as_user("nadia","/api/orders/slots/list"))
        expect(404,lambda:as_user("nadia",f"/api/orders/slots/{sid}"))
        expect(409,lambda:as_user("nadia",f"/api/orders/checkout/{sid}",checkout_data()))
        expect(403,lambda:as_user("nadia",f"/api/orders/offers/{sid}/accept",post=True))
        for rider in ("livreur","sara"):
            wait_for(lambda: any(n.get("slot_id")==sid for n in as_user(rider,"/api/notifications/inbox")))
        result=as_user("livreur",f"/api/orders/offers/{sid}/accept",post=True)
        expect(409,lambda:as_user("sara",f"/api/orders/offers/{sid}/accept",post=True))
        assert result["trip_fee"]==1500
        for customer in ("nadia","salma","youssef"):
            wait_for(lambda: any(n.get("slot_id")==sid for n in as_user(customer,"/api/notifications/inbox")))
        return result

    def close(id):
        return as_user("epicier", f"/api/orders/manage/slots/{id}/close?simulation=true", post=True)

    def checkout_data():
        bread = next(x for x in request("/api/catalog/products") if x["id"] == "pain")
        return {"requestKey": uuid.uuid4().hex, "items": [{"productId": "pain", "quantity": 1, "price": bread["price"]}]}

    slot = publish("Recette · Résidence Amal")
    sid = slot["id"]
    assert as_user("nadia",f"/api/orders/slots/{sid}")["max_fee"] == 500
    assert any(row["id"] == sid for row in as_user("nadia","/api/orders/slots/list"))
    expect(403, lambda: as_user("nadia", "/api/orders/manage/slots"))
    expect(404, lambda: request("/internal/catalog/merchant?owner=demo"))
    request_data = {customer: checkout_data() for customer in ("nadia", "youssef", "salma")}
    resilience = os.environ.get("JM3A_TEST_RESILIENCE") == "1"
    if resilience:
        subprocess.run(["docker","compose","stop","delivery"],check=True,capture_output=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        orders = dict(zip(request_data, pool.map(
            lambda user: as_user(user, f"/api/orders/checkout/{sid}", request_data[user]), request_data)))
    duplicate = as_user("nadia", f"/api/orders/checkout/{sid}", request_data["nadia"])
    assert duplicate["id"] == orders["nadia"]["id"]
    expect(409, lambda: as_user("nadia", f"/api/orders/checkout/{sid}", checkout_data()))
    assert close(sid)["status"] == "VALIDATED"
    assert close(sid)["status"] == "VALIDATED"
    if resilience:
        subprocess.run(["docker","compose","start","delivery"],check=True,capture_output=True)
    batch = wait_for(lambda: next((b for b in as_user("admin", "/api/delivery/batches") if b["slot_id"] == sid), None), timeout=50)
    if resilience:
        print("OK · redémarrage de Livraison, lot repris depuis RabbitMQ sans doublon")
    bid = batch["id"]
    assert len([b for b in as_user("admin", "/api/delivery/batches") if b["slot_id"] == sid]) == 1
    assert sum(next(o["final_fee"] for o in as_user(u, "/api/orders/mine") if o["id"] == h["id"]) for u,h in orders.items()) == 1500
    assert batch["drop_lat"]==34.055 and batch["drop_lon"]==-6.789
    assert batch["courier_name"]=="Ilyas" and batch["state"]=="ASSIGNED" and batch["trip_fee"]==1500
    courier_id=batch["courier_id"]
    assert all(b["id"]!=bid for b in as_user("sara","/api/delivery/batches"))
    expect(409, lambda: as_user("livreur", f"/api/delivery/batches/{bid}/collect", {"simulation": True}))
    as_user("epicier", f"/api/delivery/batches/{bid}/ready", post=True)
    as_user("livreur", f"/api/delivery/batches/{bid}/collect", {"simulation": True})
    oid = orders["nadia"]["id"]
    expect(404, lambda: as_user("youssef", f"/api/delivery/track/{oid}"))
    as_user("admin", f"/api/delivery/batches/{bid}/incident", {"reason": "Arrêt de recette"})
    assert as_user("nadia", f"/api/delivery/track/{oid}")["state"] == "INCIDENT"
    expect(409, lambda: as_user("livreur", f"/api/delivery/batches/{bid}/simulate", {"percent": 40}))
    as_user("admin", f"/api/delivery/batches/{bid}/resume", {"reason": "Reprise de recette"})
    wait_for(lambda: as_user("nadia", f"/api/delivery/track/{oid}")["route_progress"] > 0)
    as_user("livreur", f"/api/delivery/batches/{bid}/simulate", {"percent": 100})
    track = as_user("nadia", f"/api/delivery/track/{oid}")
    assert track["simulated"] and track["state"] == "ARRIVED" and len(track["code"]) == 6
    wrong = "000000" if track["code"] != "000000" else "000001"
    expect(400, lambda: as_user("livreur", f"/api/delivery/batches/{bid}/handoffs/{oid}/deliver",
                               {"code": wrong, "received": track["due"]}))
    as_user("livreur", f"/api/delivery/batches/{bid}/handoffs/{oid}/deliver",
            {"code": track["code"], "received": track["due"]})
    expect(409, lambda: as_user("livreur", f"/api/delivery/batches/{bid}/handoffs/{oid}/deliver",
                               {"code": track["code"], "received": track["due"]}))
    for user in ("youssef", "salma"):
        o = orders[user]["id"]
        as_user("livreur", f"/api/delivery/batches/{bid}/handoffs/{o}/absent", {"reason": "Absent pendant la recette"})
    assert as_user("admin", f"/api/delivery/batches/{bid}")["state"] == "FINISHED"
    wait_for(lambda: any(o["id"] == oid and o["status"] == "DELIVERED" for o in as_user("nadia", "/api/orders/mine")))
    feedback = f"/api/orders/mine/{oid}/feedback"
    impact = "/api/orders/manage/impact"
    expect(403, lambda: as_user("nadia", impact))
    expect(409, lambda: as_user("nadia", f"/api/orders/mine/{oid}/withdraw", post=True))
    expect(400, lambda: as_user("nadia", feedback, {"stars": 6}))
    response = {"stars": 5, "spontaneous": True}
    expect(409, lambda: as_user("salma", feedback, response))
    before_review = as_user("epicier", impact)
    other = as_user("marketsale", impact)
    as_user("nadia", feedback, response)
    expect(409, lambda: as_user("nadia", feedback, response))
    after = as_user("epicier", impact)
    assert after["spontaneous"] == before_review["spontaneous"] + 1
    assert after["spontaneous_sales"] == before_review["spontaneous_sales"] + orders["nadia"]["subtotal"]
    assert as_user("marketsale", impact) == other
    finished = next(b for b in as_user("livreur", "/api/delivery/batches") if b["id"] == bid)
    assert finished["elapsed_seconds"] >= 0 and finished["collected_cash"] == track["due"]
    print("OK · avis unique, bilan par commerce, durée et espèces")
    notice = wait_for(lambda: next((n for n in as_user("nadia", "/api/notifications/inbox") if n["order_id"] == oid and n["title"] == "Panier remis"), None))
    as_user("nadia", f"/api/notifications/inbox/{notice['id']}/read", post=True)
    assert next(n for n in as_user("nadia", "/api/notifications/inbox") if n["id"] == notice["id"])["read_at"]
    assert any(a["target"] == bid and a["action"] == "ASSIGN" for a in as_user("admin", "/api/delivery/audit"))
    print("OK · 3 paniers concurrents, seuil, répartition exacte, affectation, GPS simulé, code, absences, audit, alertes")

    sid = publish("Recette · Seuil non atteint")["id"]
    before = next(p["remaining"] for p in request("/api/catalog/products") if p["id"] == "pain")
    o = as_user("nadia", f"/api/orders/checkout/{sid}", checkout_data())
    withdraw = f"/api/orders/mine/{o['id']}/withdraw"
    expect(404, lambda: as_user("salma", withdraw, post=True))
    as_user("nadia", withdraw, post=True)
    expect(409, lambda: as_user("nadia", withdraw, post=True))
    wait_for(lambda: next(p["remaining"] for p in request("/api/catalog/products") if p["id"] == "pain") == before)
    o = as_user("nadia", f"/api/orders/checkout/{sid}", checkout_data())
    assert close(sid)["status"] == "CANCELLED"
    assert any(x["id"] == o["id"] and x["status"] == "CANCELLED" for x in as_user("nadia", "/api/orders/mine"))
    wait_for(lambda: next(p["remaining"] for p in request("/api/catalog/products") if p["id"] == "pain") == before)
    expect(409, lambda: as_user("youssef", f"/api/orders/checkout/{sid}", checkout_data()))
    print("OK · annulation, restitution du stock, refus après clôture")

    sid = publish("Recette · Capacité concurrente", minimum=2, capacity=2)["id"]
    def place(u):
        try:
            as_user(u, f"/api/orders/checkout/{sid}", checkout_data())
            return 200
        except Failure as error:
            return error.status
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        statuses = list(pool.map(place, ("nadia","youssef","salma")))
    assert sorted(statuses) == [200,200,409], statuses
    print("OK · capacité non dépassée malgré trois confirmations simultanées")
    assert close(sid)["status"] == "VALIDATED"
    gps_batch = wait_for(lambda: next((b for b in as_user("admin", "/api/delivery/batches") if b["slot_id"] == sid), None))
    bid = gps_batch["id"]
    as_user("admin", f"/api/delivery/batches/{bid}/assign", {"courier": courier_id, "reason": "Recette GPS"})
    as_user("epicier", f"/api/delivery/batches/{bid}/ready", post=True)
    as_user("livreur", f"/api/delivery/batches/{bid}/collect", {"simulation": False})
    position_path = f"/api/delivery/batches/{bid}/position"
    for invalid in ({"longitude": 0}, {"latitude": 91, "longitude": 1}, {"latitude": 1,"longitude":-181}):
        expect(400, lambda: as_user("livreur", position_path, invalid))
    expect(403,lambda:as_user("nadia",position_path,{"latitude":34,"longitude":-6}))
    as_user("livreur", f"/api/delivery/batches/{bid}/position", {"latitude": 33.5907, "longitude": -7.6332})
    as_user("livreur", f"/api/delivery/batches/{bid}/position", {"latitude": 33.5888, "longitude": -7.6293})
    winners = [u for u, status in zip(("nadia", "youssef", "salma"), statuses) if status == 200]
    gps_orders = []
    for user in winners:
        order = next(o for o in as_user(user, "/api/orders/mine") if o["slot_id"] == sid)
        gps_orders.append(order["id"])
        snapshot = as_user(user, f"/api/delivery/track/{order['id']}")
        assert snapshot["position_at"] and snapshot["drop_lat"] == 34.055
        assert not snapshot["simulated"] and snapshot["latitude"] == 33.5888 and len(snapshot["trace"]) == 2
    as_user("livreur", f"/api/delivery/batches/{bid}/arrive", post=True)
    for order in gps_orders:
        as_user("livreur", f"/api/delivery/batches/{bid}/handoffs/{order}/absent", {"reason": "Fin de recette GPS"})
    assert as_user("admin", f"/api/delivery/batches/{bid}")["state"] == "FINISHED"
    for user, order_id in zip(winners, gps_orders):
        closed = as_user(user, f"/api/delivery/track/{order_id}")
        assert closed["latitude"] is None and closed["longitude"] is None and "trace" not in closed
    print("OK · positions GPS via API, historique des points et état de fin")



if __name__ == "__main__":
    main()
