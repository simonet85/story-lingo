"""Vérifie le parcours MoneyFusion contre le vrai service.

À lancer contre une API locale configurée avec les identifiants MoneyFusion :

    STORYLINGO_DEV_AUTH=1 \\
    STORYLINGO_MONEYFUSION_API_URL=https://www.pay.moneyfusion.net/<boutique>/<id>/pay/ \\
    STORYLINGO_PUBLIC_BASE_URL=http://localhost:8000 \\
    .venv-server/Scripts/python.exe -m uvicorn server.app.main:create_app --factory

Puis :

    .venv-server/Scripts/python.exe server/scripts/check_moneyfusion.py \\
        --phone 0767647896 --name "Test Storylingo"

Le script crée un vrai paiement (aucun débit tant que le payeur ne confirme
pas), affiche l'URL de paiement, interroge le statut distant et rejoue le
webhook local. Après paiement, relancer avec --token pour revérifier.

Aucun secret n'est lu ni affiché : le script ne connaît que l'URL de l'API.
"""

from __future__ import annotations

import argparse
import sys
import time
from typing import Any

import httpx

MONTHLY = "storylingo_pro_monthly_xof"
YEARLY = "storylingo_pro_yearly_xof"


def _client(base_url: str, timeout: float) -> httpx.Client:
    return httpx.Client(base_url=base_url.rstrip("/"), timeout=timeout)


def _step(label: str, detail: str) -> None:
    print(f"  {label:<22} {detail}")


def _dev_token(client: httpx.Client, email: str) -> str:
    response = client.post("/v1/auth/dev/login", json={"email": email})
    response.raise_for_status()
    return response.json()["accessToken"]


def _status(status_base_url: str, token: str, timeout: float) -> dict[str, Any]:
    """Lit `paiementNotif/{token}`, la même source que le webhook serveur."""
    url = f"{status_base_url.rstrip('/')}/paiementNotif/{token}"
    response = httpx.get(url, timeout=timeout)
    response.raise_for_status()
    body = response.json()
    if not isinstance(body, dict):
        raise ValueError("réponse de statut illisible")
    data = body.get("data")
    return data if isinstance(data, dict) else {}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base-url", default="http://127.0.0.1:8000")
    parser.add_argument("--status-base", default="https://pay.moneyfusion.net")
    parser.add_argument("--product", default=MONTHLY, choices=[MONTHLY, YEARLY])
    parser.add_argument("--phone", default="0767647896")
    parser.add_argument("--name", default="Test Storylingo")
    parser.add_argument("--email", default="paiement@storylingo.local")
    parser.add_argument("--token", help="revérifier un paiement existant")
    parser.add_argument("--wait", type=float, default=0.0,
                        help="secondes d'attente entre deux relevés de statut")
    parser.add_argument("--timeout", type=float, default=30.0)
    args = parser.parse_args()

    token = args.token
    with _client(args.base_url, args.timeout) as client:
        if token is None:
            try:
                products = client.get("/v1/payments/moneyfusion/products")
                products.raise_for_status()
            except httpx.HTTPStatusError as error:
                _step("produits", f"ÉCHEC HTTP {error.response.status_code}")
                print(f"\n  {error.response.text}")
                return 1
            entries = products.json().get("products", [])
            _step("produits", f"OK ({len(entries)} produits)")

            access = _dev_token(client, args.email)
            created = client.post(
                "/v1/payments/moneyfusion",
                headers={"Authorization": f"Bearer {access}"},
                json={
                    "productId": args.product,
                    "numeroSend": args.phone,
                    "nomclient": args.name,
                },
            )
            if created.status_code != 200:
                _step("création", f"ÉCHEC HTTP {created.status_code}")
                print(f"\n  {created.text}")
                return 1
            body = created.json()
            token = body["token"]
            _step("création", f"OK {token} — {body['amount']} XOF")
            print(f"\n  Paiement à ouvrir : {body['url']}\n")

        if args.wait:
            time.sleep(args.wait)

        try:
            remote = _status(args.status_base, token, args.timeout)
        except (httpx.HTTPError, ValueError) as error:
            _step("statut distant", f"ÉCHEC {error}")
            return 1
        amount = remote.get("Montant")
        fee = remote.get("frais")
        _step(
            "statut distant",
            f"{remote.get('statut', '?')} (montant={amount}, frais={fee})",
        )

        hook = client.post("/v1/webhooks/moneyfusion", json={"token": token})
        if hook.status_code != 200:
            _step("webhook local", f"ÉCHEC HTTP {hook.status_code} {hook.text}")
            return 1
        _step("webhook local", str(hook.json()))

        print(f"\n  Token à conserver : {token}")
        print(f"  Revérifier : --token {token}")
        return 0


if __name__ == "__main__":
    sys.exit(main())
