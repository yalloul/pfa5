"""Prépare une invitation Carrefour sans confirmer de panier à la place des clients."""
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo
from recette import login, request, wait_for, expect, BASE

def main():
    names = ("epicier","marketsale","livreur","sara","nadia","youssef","salma","admin")
    tokens = {name: wait_for(lambda: login(name), timeout=95) for name in names}
    def api(name, path, **kwargs):
        return request("/api/"+path, token=tokens[name], **kwargs)
    def notice(name):
        return next((n for n in api(name,"notifications/inbox") if n["slot_id"] == sid), None)
    clients=names[4:7]
    for merchant in names[:2]:
        products=wait_for(lambda: api(merchant,"catalog/manage"))
        print(products[0]["merchant_name"], len(products), "produits")
    upcoming=wait_for(lambda: {"rows":api("epicier","orders/manage/slots")})["rows"]
    point="Maison de démonstration · près de la gare de Salé-Tabriquet"
    slot=next((s for s in upcoming if s["point"]==point and s["status"] in ("OFFERED","OPEN")), None)
    if slot is None:
        date=(datetime.now(ZoneInfo("Africa/Casablanca"))+timedelta(days=7)).replace(hour=18, minute=0,second=0,microsecond=0)
        slot=api("epicier","orders/manage/slots",data={"handoffAt":date.astimezone(timezone.utc).isoformat(),
            "point":point,"dropLat":34.052339,"dropLon":-6.803708, "minimum":3,"capacity":3,"tripFee":1500})
    sid=slot["id"]
    if slot["status"]=="OFFERED":
        for rider in ("livreur","sara"):
            wait_for(lambda:notice(rider))
            assert any(s["id"]==sid for s in api(rider,"orders/offers"))
        for customer in clients:
            assert not notice(customer)
            expect(404,lambda:api(customer,"orders/slots/"+sid))
        slot=api("livreur",f"orders/offers/{sid}/accept",post=True)
        expect(409,lambda:api("sara",f"orders/offers/{sid}/accept",post=True))
    assert slot["max_fee"]==500 and slot["trip_fee"]==1500
    for customer in clients:
        print(customer,wait_for(lambda:notice(customer))["title"])
        assert api(customer,"orders/slots/"+sid)["status"]=="OPEN"
    assert any(row["id"]==sid for row in api("admin","orders/manage/slots"))
    print("Livreur",slot["courier_name"],"·",slot["joined"],"/ 3 ·",BASE+"/?slot="+sid)
    print("Market Salé",len(api("marketsale","orders/manage/slots")),"créneau(x)")
if __name__=="__main__":
    main()
