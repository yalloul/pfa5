#!/usr/bin/env python3
"""Publie un départ démo si aucun départ n’est actuellement ouvert."""
from recette import login, request, wait_for


def main():
    offers = wait_for(lambda: {"offers": request("/api/orders/slots/list")}, timeout=90)["offers"]
    if offers:
        print(f"{len(offers)} départ(s) déjà ouvert(s).")
        return
    token = wait_for(lambda: login("epicier"), timeout=80)
    slot = request("/api/orders/manage/slots", token=token, data={
        "point": "Entrée de la résidence Amal",
        "closeInMinutes": 90, "handoffInMinutes": 120,
        "minimum": 3, "capacity": 12, "tripFee": 1500,
    })
    print(f"Créneau de démonstration publié : {slot['point']} ({slot['id']})")


if __name__ == "__main__":
    main()
