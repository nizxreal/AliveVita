from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
SENSOR_FILE = ROOT / "firmware_esp32_alive" / "firmware_esp32_alive.ino"
ACTUATOR_FILE = ROOT / "esp_linoplantsystem" / "firmware_esp32_sips" / "firmware_esp32_sips.ino"


class TwoNodeFirmwareContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.sensor = SENSOR_FILE.read_text(encoding="utf-8") if SENSOR_FILE.exists() else ""
        cls.actuator = ACTUATOR_FILE.read_text(encoding="utf-8") if ACTUATOR_FILE.exists() else ""

    def test_sensor_node_uses_final_sensor_pinout_and_paths(self):
        for token in (
            "DHT_PIN 4",
            "RS485_DE_RE 5",
            "RS485_RX 16",
            "RS485_TX 17",
            "WATER_PH_PIN 34",
            "LDR_PIN 32",
            "/sips/sensors.json",
            "light",
            "intensity",
            "water",
            "ph",
        ):
            with self.subTest(token=token):
                self.assertTrue(token in self.sensor, f"Missing sensor contract token: {token!r}")

    def test_sensor_node_only_patches_sensors_and_has_no_actuator_code(self):
        self.assertIn("http.PATCH(", self.sensor)
        self.assertNotIn("/sips/actuators", self.sensor)
        self.assertNotIn("WATER_PUMP_PIN", self.sensor)
        self.assertNotIn("MIST_PUMP_PIN", self.sensor)
        self.assertNotIn("FILL_VALVE_PIN", self.sensor)
        self.assertNotIn("DRAIN_OPEN_PIN", self.sensor)

    def test_both_nodes_reuse_secure_http_clients_and_do_not_block_on_wifi(self):
        for name, source in (("ESP1", self.sensor), ("ESP2", self.actuator)):
            with self.subTest(node=name):
                self.assertIn("WiFiClientSecure", source)
                self.assertIn("HTTPClient", source)
                self.assertIn("http.setReuse(true)", source)
                self.assertIn("FAIL_RESET_LIMIT", source)
                self.assertNotIn("while (WiFi.status() != WL_CONNECTED)", source)

    def test_actuator_node_uses_final_pins_and_active_low_relays(self):
        for token in (
            "WATER_PUMP_PIN 18",
            "MIST_PUMP_PIN 19",
            "FILL_VALVE_PIN 17",
            "DRAIN_OPEN_PIN 5",
            "DRAIN_CLOSE_PIN 21",
            "LIMIT_CLOSED_PIN 13",
            "LIMIT_OPEN_PIN 12",
            "RELAY_ON LOW",
            "RELAY_OFF HIGH",
        ):
            with self.subTest(token=token):
                self.assertTrue(token in self.actuator, f"Missing actuator contract token: {token!r}")

    def test_actuator_node_uses_shared_rtdb_contract_and_safety_limits(self):
        for token in (
            "/master.json",
            "/sips/sensors.json",
            "/sips/actuators.json",
            "fill_valve",
            "drain_cmd",
            "drain_state",
            "DEAD_TIME_MS = 150",
            "DRAIN_TIMEOUT_MS = 10000",
            "WIFI_FAILSAFE_MS = 30000",
        ):
            with self.subTest(token=token):
                self.assertTrue(token in self.actuator, f"Missing actuator contract token: {token!r}")
        self.assertNotIn("DHT.h", self.actuator)
        self.assertNotIn("ModbusMaster.h", self.actuator)
        self.assertNotIn("analogRead(", self.actuator)


if __name__ == "__main__":
    unittest.main()
