#!/usr/bin/env python3
"""Dummy Firebase RTDB simulator for ALIVE ESP2 (Actuator Node).

Mirrors firmware_esp32_sips.ino behavior:
- Polls /master.json, /sips/sensors.json, and /sips/actuators.json every 3s
- AUTO mode (master=true):
  * water_pump ON when soil.moisture < 60.0, OFF when >= 80.0
  * mist_pump ON when air.humidity < 70.0, OFF when >= 80.0
  * fill_valve forced false; drain_cmd ignored
- MANUAL mode (master=false):
  * follows water_pump, mist_pump, fill_valve from /sips/actuators.json
  * edge-triggers on drain_cmd ("open" -> opening -> open, "close" -> closing -> closed, "stop" -> unknown)
- PATCHes updated water_pump, mist_pump, and drain_state back to /sips/actuators.json
"""

from __future__ import annotations

import argparse
import json
import time
import urllib.error
import urllib.request

DEFAULT_DB_URL = "https://linoplantsys-default-rtdb.asia-southeast1.firebasedatabase.app"

SOIL_MOISTURE_ON = 60.0
SOIL_MOISTURE_OFF = 80.0
AIR_HUMIDITY_ON = 70.0
AIR_HUMIDITY_OFF = 80.0


def rtdb_request(base_url: str, path: str, method: str = "GET", payload: dict | None = None):
    url = f"{base_url.rstrip('/')}{path}"
    data = None
    headers = {}
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    with urllib.request.urlopen(req, timeout=8) as resp:
        body = resp.read().decode("utf-8").strip()
        return json.loads(body) if body else None


def main() -> int:
    parser = argparse.ArgumentParser(description="ALIVE ESP2 Actuator Node Firebase RTDB dummy simulator")
    parser.add_argument("--db-url", default=DEFAULT_DB_URL, help="Firebase RTDB base URL")
    parser.add_argument("--interval", type=float, default=3.0, help="Polling interval in seconds (default: 3)")
    parser.add_argument("--once", action="store_true", help="Run one poll/update cycle and exit")
    args = parser.parse_args()

    print("=== ALIVE ESP2 ACTUATOR DUMMY MONITOR ===")
    print(f"Target RTDB: {args.db_url}")

    water_pump = False
    mist_pump = False
    fill_valve = False
    drain_state = "closed"
    last_seen_drain_cmd = None
    tick = 0

    while True:
        try:
            master = rtdb_request(args.db_url, "/master.json", "GET")
            sensors = rtdb_request(args.db_url, "/sips/sensors.json", "GET") or {}
            actuators = rtdb_request(args.db_url, "/sips/actuators.json", "GET") or {}

            soil_moisture = sensors.get("soil", {}).get("moisture")
            air_humidity = sensors.get("air", {}).get("humidity")

            if last_seen_drain_cmd is None:
                last_seen_drain_cmd = actuators.get("drain_cmd", "close")
                if "drain_state" in actuators:
                    drain_state = actuators["drain_state"]

            patch_payload = {}

            if master is True:
                prev_water, prev_mist = water_pump, mist_pump
                if isinstance(soil_moisture, (int, float)):
                    if soil_moisture < SOIL_MOISTURE_ON:
                        water_pump = True
                    elif soil_moisture >= SOIL_MOISTURE_OFF:
                        water_pump = False
                if isinstance(air_humidity, (int, float)):
                    if air_humidity < AIR_HUMIDITY_ON:
                        mist_pump = True
                    elif air_humidity >= AIR_HUMIDITY_OFF:
                        mist_pump = False

                fill_valve = False
                if water_pump != prev_water or actuators.get("water_pump") != water_pump:
                    patch_payload["water_pump"] = water_pump
                if mist_pump != prev_mist or actuators.get("mist_pump") != mist_pump:
                    patch_payload["mist_pump"] = mist_pump
                if actuators.get("fill_valve") is True:
                    patch_payload["fill_valve"] = False
                last_seen_drain_cmd = actuators.get("drain_cmd", last_seen_drain_cmd)
            else:
                if "water_pump" in actuators:
                    water_pump = bool(actuators["water_pump"])
                if "mist_pump" in actuators:
                    mist_pump = bool(actuators["mist_pump"])
                if "fill_valve" in actuators:
                    fill_valve = bool(actuators["fill_valve"])

                cmd = actuators.get("drain_cmd")
                if cmd and cmd != last_seen_drain_cmd:
                    last_seen_drain_cmd = cmd
                    if cmd == "open":
                        print("ESP2-DUMMY: drain_cmd=open -> drain_state=opening (relay OPEN ON)")
                        rtdb_request(args.db_url, "/sips/actuators.json", "PATCH", {"drain_state": "opening"})
                        time.sleep(0.8)
                        drain_state = "open"
                        patch_payload["drain_state"] = drain_state
                    elif cmd == "close":
                        print("ESP2-DUMMY: drain_cmd=close -> drain_state=closing (relay CLOSE ON)")
                        rtdb_request(args.db_url, "/sips/actuators.json", "PATCH", {"drain_state": "closing"})
                        time.sleep(0.8)
                        drain_state = "closed"
                        patch_payload["drain_state"] = drain_state
                    elif cmd == "stop":
                        drain_state = "unknown"
                        patch_payload["drain_state"] = drain_state

            if "drain_state" not in actuators and "drain_state" not in patch_payload:
                patch_payload["drain_state"] = drain_state

            if patch_payload:
                rtdb_request(args.db_url, "/sips/actuators.json", "PATCH", patch_payload)

            print(f"\n---------- ALIVE ESP2 ACTUATOR MONITOR [tick={tick}] ----------")
            print(f"  Mode      : {'AUTO (master=true)' if master is True else 'MANUAL (master=false)'}")
            print(f"  Sensors   : soil.moisture={soil_moisture} % | air.humidity={air_humidity} %")
            print(f"  Relays    : water_pump={'ON' if water_pump else 'OFF'} | mist_pump={'ON' if mist_pump else 'OFF'} | fill_valve={'ON' if fill_valve else 'OFF'}")
            print(f"  Drain     : cmd={actuators.get('drain_cmd')} | state={drain_state}")
            print(f"  RTDB Patch: {patch_payload if patch_payload else 'none'}")
            print("----------------------------------------------------------")
        except urllib.error.URLError as exc:
            print(f"ESP2-DUMMY: HTTP/Network error: {exc}")
        except Exception as exc:
            print(f"ESP2-DUMMY: Error: {exc}")

        if args.once:
            break
        tick += 1
        time.sleep(args.interval)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
