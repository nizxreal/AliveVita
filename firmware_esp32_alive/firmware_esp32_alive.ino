/*
  ALIVE ESP1 — Sensor Node
  Reads sensors only; no actuator or relay control is present.
  Sends one PATCH to /sips/sensors.json every 5 seconds.
*/

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <DHT.h>
#include <ModbusMaster.h>
#include "secrets.h"

#define DHT_PIN 4
#define DHT_TYPE DHT22
#define RS485_DE_RE 5
#define RS485_RX 16
#define RS485_TX 17
#define WATER_PH_PIN 34
#define LDR_PIN 32
#define SOIL_SLAVE_ID 1
#define SOIL_BAUDRATE 4800

const char* SENSORS_PATH = "/sips/sensors.json";
const unsigned long WIFI_RETRY_INTERVAL_MS = 15000;
const unsigned long DHT_INTERVAL_MS = 2500;
const unsigned long SOIL_INTERVAL_MS = 5000;
const unsigned long ANALOG_INTERVAL_MS = 1000;
const unsigned long PATCH_INTERVAL_MS = 5000;
const uint8_t FAIL_RESET_LIMIT = 5;
const float WATER_PH_OFFSET = 0.0f;  // Calibrate with pH 4.0 and 7.0 buffer solutions.

DHT dht(DHT_PIN, DHT_TYPE);
ModbusMaster soilNode;
WiFiClientSecure secureClient;
HTTPClient http;
String databaseBaseUrl;

bool wifiStarted = false;
bool wifiConnectedNotified = false;
unsigned long lastWifiAttempt = 0;
uint8_t consecutiveFails = 0;
unsigned long lastDhtRead = 0;
unsigned long lastSoilRead = 0;
unsigned long lastAnalogRead = 0;
unsigned long lastPatch = 0;
bool cycleAirAttempted = false;
bool cycleSoilAttempted = false;
bool cycleAnalogAttempted = false;

float airTemperature = 0.0f;
float airHumidity = 0.0f;
bool airValid = false;

float soilMoisture = 0.0f;
float soilTemperature = 0.0f;
float soilEc = 0.0f;
float soilPh = 0.0f;
float soilNitrogen = 0.0f;
float soilPhosphorus = 0.0f;
float soilPotassium = 0.0f;
bool soilValid = false;

float waterPh = 7.0f;
int lightIntensity = 0;
bool waterPhValid = false;
bool lightValid = false;

void preTransmission() {
  digitalWrite(RS485_DE_RE, HIGH);
  delayMicroseconds(100);
}

void postTransmission() {
  delayMicroseconds(100);
  digitalWrite(RS485_DE_RE, LOW);
}

void beginWiFi() {
  WiFi.mode(WIFI_STA);
  WiFi.setSleep(false);
  WiFi.setAutoReconnect(true);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  wifiStarted = true;
  lastWifiAttempt = millis();
  Serial.println("ESP1: Wi-Fi connection started (non-blocking)");
}

void maintainWiFi(unsigned long now) {
  if (WiFi.status() == WL_CONNECTED) {
    if (!wifiConnectedNotified) {
      wifiConnectedNotified = true;
      Serial.print("ESP1: Wi-Fi connected, IP: ");
      Serial.println(WiFi.localIP());
    }
    return;
  }
  wifiConnectedNotified = false;
  if (!wifiStarted || now - lastWifiAttempt >= WIFI_RETRY_INTERVAL_MS) {
    WiFi.reconnect();
    lastWifiAttempt = now;
  }
}

void readAirSensor() {
  const float humidity = dht.readHumidity();
  const float temperature = dht.readTemperature();
  cycleAirAttempted = true;
  if (isnan(humidity) || isnan(temperature)) {
    Serial.println("ESP1: DHT22 read failed; retaining last valid sample");
    return;
  }
  airHumidity = humidity;
  airTemperature = temperature;
  airValid = true;
  Serial.printf("ESP1: DHT22 -> Temp: %.2f C, Hum: %.2f %%\n", airTemperature, airHumidity);
}

void readSoilSensor() {
  const uint8_t result = soilNode.readHoldingRegisters(0x0000, 7);
  cycleSoilAttempted = true;
  if (result != soilNode.ku8MBSuccess) {
    Serial.printf("ESP1: soil Modbus error %u\n", result);
    return;
  }

  soilMoisture = soilNode.getResponseBuffer(0) / 10.0f;
  soilTemperature = static_cast<int16_t>(soilNode.getResponseBuffer(1)) / 10.0f;
  soilEc = soilNode.getResponseBuffer(2);
  soilPh = soilNode.getResponseBuffer(3) / 10.0f;
  soilNitrogen = soilNode.getResponseBuffer(4);
  soilPhosphorus = soilNode.getResponseBuffer(5);
  soilPotassium = soilNode.getResponseBuffer(6);
  soilValid = true;
  Serial.printf("ESP1: Soil -> Moist: %.1f%%, Temp: %.1f C, EC: %.0f, pH: %.1f, NPK: %.0f/%.0f/%.0f\n",
                soilMoisture, soilTemperature, soilEc, soilPh,
                soilNitrogen, soilPhosphorus, soilPotassium);
}

int readAveragedAnalog(int pin) {
  uint32_t sum = 0;
  const uint8_t sampleCount = 8;
  for (uint8_t i = 0; i < sampleCount; ++i) {
    sum += analogRead(pin);
  }
  return static_cast<int>(sum / sampleCount);
}

void readAnalogSensors() {
  const int rawPh = readAveragedAnalog(WATER_PH_PIN);
  const float voltage = rawPh * (3.3f / 4095.0f);
  waterPh = constrain(3.5f * voltage + WATER_PH_OFFSET, 0.0f, 14.0f);
  waterPhValid = true;

  lightIntensity = readAveragedAnalog(LDR_PIN);
  lightValid = true;

  if (!cycleAnalogAttempted) {
    cycleAnalogAttempted = true;
    Serial.printf("ESP1: Analog -> Water pH: %.2f (raw %d), LDR: %d\n",
                  waterPh, rawPh, lightIntensity);
  }
}

void appendSensorJson(String& json, bool& hasPrevious, const char* key, const String& value) {
  if (hasPrevious) json += ',';
  json += '"';
  json += key;
  json += "\":";
  json += value;
  hasPrevious = true;
}

String makeSensorPatch() {
  String json = "{";
  bool hasTopLevelKey = false;

  if (airValid) {
    String air = "{";
    bool hasAirKey = false;
    appendSensorJson(air, hasAirKey, "temperature", String(airTemperature, 2));
    appendSensorJson(air, hasAirKey, "humidity", String(airHumidity, 2));
    air += '}';
    appendSensorJson(json, hasTopLevelKey, "air", air);
  }

  if (soilValid) {
    String soil = "{";
    bool hasSoilKey = false;
    appendSensorJson(soil, hasSoilKey, "moisture", String(soilMoisture, 1));
    appendSensorJson(soil, hasSoilKey, "temperature", String(soilTemperature, 1));
    appendSensorJson(soil, hasSoilKey, "ec", String(soilEc, 0));
    appendSensorJson(soil, hasSoilKey, "ph", String(soilPh, 1));
    appendSensorJson(soil, hasSoilKey, "nitrogen", String(soilNitrogen, 0));
    appendSensorJson(soil, hasSoilKey, "phosphorus", String(soilPhosphorus, 0));
    appendSensorJson(soil, hasSoilKey, "potassium", String(soilPotassium, 0));
    soil += '}';
    appendSensorJson(json, hasTopLevelKey, "soil", soil);
  }

  if (waterPhValid) {
    String water = "{";
    bool hasWaterKey = false;
    appendSensorJson(water, hasWaterKey, "ph", String(waterPh, 2));
    water += '}';
    appendSensorJson(json, hasTopLevelKey, "water", water);
  }

  if (lightValid) {
    String light = "{";
    bool hasLightKey = false;
    appendSensorJson(light, hasLightKey, "intensity", String(lightIntensity));
    light += '}';
    appendSensorJson(json, hasTopLevelKey, "light", light);
  }

  json += '}';
  return json;
}

void resetZombieConnectionIfNeeded() {
  if (consecutiveFails < FAIL_RESET_LIMIT) return;
  Serial.println("ESP1: Resetting Wi-Fi & TLS (zombie connection recovery)...");
  secureClient.stop();
  WiFi.disconnect(false);
  lastWifiAttempt = 0;
  consecutiveFails = 0;
}

bool patchSensorData(const String& payload) {
  if (WiFi.status() != WL_CONNECTED) return false;
  if (payload.length() <= 2) return false;

  http.setReuse(true);
  http.setConnectTimeout(3000);
  http.setTimeout(3500);
  const String url = databaseBaseUrl + SENSORS_PATH;
  if (!http.begin(secureClient, url)) {
    secureClient.stop();
    ++consecutiveFails;
    resetZombieConnectionIfNeeded();
    return false;
  }

  http.addHeader("Content-Type", "application/json");
  const int status = http.PATCH(payload);
  const bool ok = status == HTTP_CODE_OK;
  if (ok) {
    consecutiveFails = 0;
    Serial.println("ESP1: sensor PATCH OK");
  } else {
    ++consecutiveFails;
    Serial.printf("ESP1: sensor PATCH failed, HTTP %d\n", status);
    if (status < 0) secureClient.stop();
    resetZombieConnectionIfNeeded();
  }
  http.end();
  return ok;
}

void setup() {
  Serial.begin(115200);
  Serial.println("\n=== ALIVE ESP1 SENSOR NODE ===");

  pinMode(RS485_DE_RE, OUTPUT);
  digitalWrite(RS485_DE_RE, LOW);
  Serial2.begin(SOIL_BAUDRATE, SERIAL_8N1, RS485_RX, RS485_TX);
  soilNode.begin(SOIL_SLAVE_ID, Serial2);
  soilNode.preTransmission(preTransmission);
  soilNode.postTransmission(postTransmission);

  dht.begin();
  analogReadResolution(12);
  analogSetPinAttenuation(WATER_PH_PIN, ADC_11db);
  analogSetPinAttenuation(LDR_PIN, ADC_11db);

  databaseBaseUrl = String(DATABASE_URL);
  if (databaseBaseUrl.endsWith("/")) databaseBaseUrl.remove(databaseBaseUrl.length() - 1);
  secureClient.setInsecure();
  beginWiFi();

  const unsigned long now = millis();
  lastDhtRead = now;
  lastSoilRead = now;
  lastAnalogRead = now;
  lastPatch = now;
}

void printSensorSummary(bool patchOk) {
  Serial.println("---------- ALIVE ESP1 SENSOR MONITOR ----------");
  if (airValid) {
    Serial.printf("  Air   : Temp = %.2f C | Humidity = %.2f %%\n", airTemperature, airHumidity);
  } else {
    Serial.println("  Air   : (belum ada data valid)");
  }
  if (soilValid) {
    Serial.printf("  Soil  : Moist = %.1f %% | Temp = %.1f C | pH = %.1f | EC = %.0f | NPK = %.0f/%.0f/%.0f\n",
                  soilMoisture, soilTemperature, soilPh, soilEc, soilNitrogen, soilPhosphorus, soilPotassium);
  } else {
    Serial.println("  Soil  : (belum ada data valid)");
  }
  if (waterPhValid) {
    Serial.printf("  Water : pH = %.2f\n", waterPh);
  } else {
    Serial.println("  Water : (belum ada data valid)");
  }
  if (lightValid) {
    Serial.printf("  Light : Intensity = %d\n", lightIntensity);
  } else {
    Serial.println("  Light : (belum ada data valid)");
  }
  Serial.printf("  RTDB  : PATCH /sips/sensors.json -> %s\n", patchOk ? "OK (200)" : "SKIP/FAIL");
  Serial.println("-----------------------------------------------");
}

void loop() {
  const unsigned long now = millis();
  maintainWiFi(now);

  if (now - lastDhtRead >= DHT_INTERVAL_MS) {
    lastDhtRead = now;
    readAirSensor();
  }
  if (now - lastSoilRead >= SOIL_INTERVAL_MS) {
    lastSoilRead = now;
    readSoilSensor();
  }
  if (now - lastAnalogRead >= ANALOG_INTERVAL_MS) {
    lastAnalogRead = now;
    readAnalogSensors();
  }
  if (cycleAirAttempted && cycleSoilAttempted && cycleAnalogAttempted) {
    cycleAirAttempted = false;
    cycleSoilAttempted = false;
    cycleAnalogAttempted = false;
  }
  if (now - lastPatch >= PATCH_INTERVAL_MS) {
    lastPatch = now;
    const String payload = makeSensorPatch();
    const bool ok = patchSensorData(payload);  // Exactly one PATCH attempt per five-second interval.
    printSensorSummary(ok);
  }
}
