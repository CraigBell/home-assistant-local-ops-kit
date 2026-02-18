#!/usr/bin/env python3
"""Small Home Assistant API helper for entity/config discovery."""

from __future__ import annotations

import argparse
import json
import os
import ssl
import sys
import urllib.error
import urllib.parse
import urllib.request
from typing import Any


def _env(name: str, default: str | None = None) -> str | None:
    value = os.getenv(name)
    return value if value not in (None, "") else default


def _base_url() -> str:
    url = _env("HA_URL", "http://homeassistant.local:8123")
    assert url is not None
    return url.rstrip("/")


def _token() -> str:
    token = _env("HA_TOKEN")
    if not token:
        raise SystemExit("HA_TOKEN is required (long-lived access token).")
    return token


def _request(path: str, method: str = "GET", body: dict[str, Any] | None = None) -> Any:
    url = f"{_base_url()}{path}"
    data = None
    if body is not None:
        data = json.dumps(body).encode("utf-8")

    req = urllib.request.Request(
        url,
        data=data,
        method=method,
        headers={
            "Authorization": f"Bearer {_token()}",
            "Content-Type": "application/json",
        },
    )

    verify_ssl = (_env("HA_VERIFY_SSL", "1") or "1").lower() not in {"0", "false", "no"}
    ctx = None
    if not verify_ssl:
        ctx = ssl._create_unverified_context()

    try:
        with urllib.request.urlopen(req, timeout=30, context=ctx) as resp:
            raw = resp.read().decode("utf-8")
            return json.loads(raw) if raw else None
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace")
        raise SystemExit(f"HTTP {exc.code} from {url}: {detail}") from exc
    except urllib.error.URLError as exc:
        raise SystemExit(f"Failed to reach {url}: {exc.reason}") from exc


def cmd_ping(_: argparse.Namespace) -> None:
    data = _request("/api/")
    print(json.dumps(data, indent=2, sort_keys=True))


def cmd_config(_: argparse.Namespace) -> None:
    data = _request("/api/config")
    print(json.dumps(data, indent=2, sort_keys=True))


def cmd_services(_: argparse.Namespace) -> None:
    data = _request("/api/services")
    print(json.dumps(data, indent=2, sort_keys=True))


def cmd_entities(args: argparse.Namespace) -> None:
    states = _request("/api/states")
    if not isinstance(states, list):
        raise SystemExit("Unexpected response from /api/states")

    items: list[dict[str, Any]] = []
    needle = args.filter.lower() if args.filter else None

    for st in states:
        if not isinstance(st, dict):
            continue
        entity_id = str(st.get("entity_id", ""))
        friendly = str(st.get("attributes", {}).get("friendly_name", ""))

        if needle and needle not in entity_id.lower() and needle not in friendly.lower():
            continue

        items.append(
            {
                "entity_id": entity_id,
                "state": st.get("state"),
                "friendly_name": friendly,
            }
        )

    items.sort(key=lambda x: x["entity_id"])

    if args.json:
        print(json.dumps(items, indent=2))
        return

    for item in items:
        print(f"{item['entity_id']:<45} {str(item['state']):<20} {item['friendly_name']}")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Home Assistant API helper")
    sub = parser.add_subparsers(dest="command", required=True)

    ping = sub.add_parser("ping", help="Check API auth and connectivity")
    ping.set_defaults(func=cmd_ping)

    cfg = sub.add_parser("config", help="Show HA runtime config")
    cfg.set_defaults(func=cmd_config)

    svc = sub.add_parser("services", help="Show all service domains/actions")
    svc.set_defaults(func=cmd_services)

    ent = sub.add_parser("entities", help="List entities (optionally filtered)")
    ent.add_argument("filter", nargs="?", help="Substring filter on entity_id/friendly_name")
    ent.add_argument("--json", action="store_true", help="Output JSON")
    ent.set_defaults(func=cmd_entities)

    return parser


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    args.func(args)
    return 0


if __name__ == "__main__":
    sys.exit(main())
