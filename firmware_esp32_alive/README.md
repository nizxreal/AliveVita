# ESP32 firmware targets

The two boards use separate sketches and must be flashed independently:

- ESP1 sensor-only: `firmware_esp32_alive/firmware_esp32_alive.ino`
- ESP2 actuator-only: `esp_linoplantsystem/firmware_esp32_sips/firmware_esp32_sips.ino`

Both sketches reuse one `WiFiClientSecure` and one `HTTPClient` instance and start/retry Wi-Fi asynchronously. Copy the local `secrets.h.example` to `secrets.h` in each sketch directory (or run `python3 setup.py --role esp32`). Never commit `secrets.h`.

ESP1 requires the Arduino libraries `DHT sensor library` (and its Adafruit Unified Sensor dependency) and `ModbusMaster`. ESP2 uses only the ESP32 core networking libraries.

Example compile commands with Arduino CLI and the classic ESP32 Dev Module FQBN:

```sh
arduino-cli compile --fqbn esp32:esp32:esp32 firmware_esp32_alive
arduino-cli compile --fqbn esp32:esp32:esp32 esp_linoplantsystem/firmware_esp32_sips
```

ESP1 sends one PATCH per 5-second interval to `/sips/sensors.json`. GPIO 34 PO was confirmed as water pH, so it publishes `/sips/sensors/water/ph`; LDR GPIO 32 publishes `/sips/sensors/light/intensity`.
