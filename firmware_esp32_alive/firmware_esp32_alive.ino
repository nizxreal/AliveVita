/*
  ALIVE - Aquaponics Life Intelligence & Vegetation Expression
  ESP32 Firmware (Optimized from SMILE_SYSTEM_CONTROL_MODE)

  Perbaikan utama dibanding versi lomba:
  1. Reuse WiFiClientSecure + HTTPClient (mengurangi TLS handshake & heap fragmentation).
  2. Gabung upload sensor air + soil jadi 1x PATCH /sips/sensors.json (hemat koneksi).
  3. Upload status pompa hanya saat berubah (tidak spam tiap 5 detik).
  4. connectWiFi() non-blocking dengan timeout 10 detik agar auto-watering tetap jalan saat Wi-Fi putus.
  5. Baca /sips/actuators.json dalam 1 request saat mode MANUAL.
*/

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <DHT.h>
#include <ModbusMaster.h>
#include "secrets.h"

// =============================================
// KONFIGURASI SENSOR & AKTUATOR (HARDWARE LOMBA)
// =============================================
#define DHT_PIN 4
#define DHT_TYPE DHT22
DHT dht(DHT_PIN, DHT_TYPE);

// Relay Active LOW
#define MIST_PUMP_PIN 18
#define WATER_PUMP_PIN 19
#define RELAY_ON LOW
#define RELAY_OFF HIGH

const float HUMIDITY_ON = 70.0;
const float HUMIDITY_OFF = 80.0;
const float SOIL_MOISTURE_ON = 60.0;
const float SOIL_MOISTURE_OFF = 80.0;

// RS485 Soil Sensor 7-in-1
#define RS485_RX 16
#define RS485_TX 17
#define RS485_DE_RE 5
#define SOIL_SLAVE_ID 1
#define SOIL_BAUDRATE 4800
ModbusMaster soilNode;

// Analog Water pH Sensor (ADC1 — aman saat Wi-Fi aktif)
#define WATER_PH_PIN 35
const float WATER_PH_OFFSET = 0.00; // Kalibrasi dengan larutan buffer pH 4.0 & 7.0

// =============================================
// FIREBASE PATHS
// =============================================
const char* masterPath     = "/master.json";
const char* sensorsPath    = "/sips/sensors.json";
const char* actuatorsPath  = "/sips/actuators.json";
const char* mistPumpPath   = "/sips/actuators/mist_pump.json";
const char* waterPumpPath  = "/sips/actuators/water_pump.json";

// =============================================
// STATE & TIMERS
// =============================================
bool masterAutoMode = true;
bool mistPumpState = false;
bool waterPumpState = false;
bool lastUploadedMist = false;
bool lastUploadedWater = false;
bool actuatorSyncedOnce = false;

const unsigned long DHT_INTERVAL      = 2500;
const unsigned long SOIL_INTERVAL     = 10000;
const unsigned long WATER_PH_INTERVAL = 5000;
const unsigned long SEND_INTERVAL     = 5000;
const unsigned long MASTER_INTERVAL   = 3000;

unsigned long lastDHTRead = 0;
unsigned long lastSoilRead = 0;
unsigned long lastWaterPhRead = 0;
unsigned long lastSend = 0;
unsigned long lastMasterRead = 0;

// Sensor data
float airTemperature = 0, airHumidity = 0;
bool airValid = false;

float soilMoisture = 0, soilTemperature = 0, soilEC = 0, soilPH = 0;
float nitrogen = 0, phosphorus = 0, potassium = 0;
bool soilValid = false;

float waterPH = 7.0;
bool waterValid = false;

// Reusable TLS/HTTP client (hindari alokasi TLS baru berulang-ulang)
WiFiClientSecure secureClient;
HTTPClient http;
String baseUrlClean;
uint8_t consecutiveFails = 0;
const uint8_t FAIL_RESET_LIMIT = 5;

void preTransmission() {
  digitalWrite(RS485_DE_RE, HIGH);
  delayMicroseconds(100);
}

void postTransmission() {
  delayMicroseconds(100);
  digitalWrite(RS485_DE_RE, LOW);
}

unsigned long lastWifiRetry = 0;
const unsigned long WIFI_RETRY_INTERVAL = 15000;

bool ensureWiFi(unsigned long timeoutMs = 8000) {
  if (WiFi.status() == WL_CONNECTED) return true;

  unsigned long now = millis();
  if (lastWifiRetry != 0 && (now - lastWifiRetry) < WIFI_RETRY_INTERVAL) {
    return false; // Biarkan autoReconnect bekerja tanpa memblokir loop
  }
  lastWifiRetry = now;

  Serial.print("Connecting WiFi...");
  WiFi.disconnect(false);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);

  unsigned long start = millis();
  while (WiFi.status() != WL_CONNECTED && (millis() - start) < timeoutMs) {
    delay(250);
    Serial.print(".");
  }
  Serial.println();

  if (WiFi.status() == WL_CONNECTED) {
    Serial.print("WiFi Connected: ");
    Serial.println(WiFi.localIP());
    return true;
  }
  Serial.println("WiFi timeout, lanjut mode lokal.");
  return false;
}

bool firebaseRequest(const char* method, const char* path, const String& payload, String* outBody = nullptr) {
  if (!ensureWiFi(5000)) return false;

  String url = baseUrlClean + path;
  http.setReuse(true);
  http.setConnectTimeout(3000);
  http.setTimeout(3500);

  if (!http.begin(secureClient, url)) {
    Serial.println("Firebase begin() failed");
    secureClient.stop();
    consecutiveFails++;
    return false;
  }

  int httpCode = -1;
  if (strcmp(method, "GET") == 0) {
    httpCode = http.GET();
  } else {
    http.addHeader("Content-Type", "application/json");
    httpCode = (strcmp(method, "PATCH") == 0) ? http.PATCH(payload) : http.PUT(payload);
  }

  bool ok = (httpCode == HTTP_CODE_OK);
  if (ok) {
    consecutiveFails = 0;
    if (outBody) {
      *outBody = http.getString();
      outBody->trim();
    }
  } else {
    consecutiveFails++;
    Serial.printf("Firebase %s %s -> HTTP %d (%s)\n", method, path, httpCode, http.errorToString(httpCode).c_str());
    if (httpCode < 0) {
      secureClient.stop(); // Reset socket TLS yang stale jika koneksi putus
    }
    if (consecutiveFails >= FAIL_RESET_LIMIT) {
      Serial.println("Reset WiFi & TLS (zombie connection recovery)...");
      secureClient.stop();
      WiFi.disconnect(false);
      lastWifiRetry = 0;
      consecutiveFails = 0;
    }
  }

  http.end();
  return ok;
}

bool parseBool(const String& s, bool fallback) {
  if (s == "true") return true;
  if (s == "false") return false;
  return fallback;
}

// Ekstrak boolean dari JSON sederhana {"mist_pump":true,"water_pump":false}
bool extractJsonBool(const String& json, const char* key, bool fallback) {
  String pattern = String("\"") + key + "\":";
  int idx = json.indexOf(pattern);
  if (idx < 0) return fallback;
  int valStart = idx + pattern.length();
  while (valStart < (int)json.length() && json[valStart] == ' ') valStart++;
  if (json.startsWith("true", valStart)) return true;
  if (json.startsWith("false", valStart)) return false;
  return fallback;
}

void applyRelays() {
  digitalWrite(MIST_PUMP_PIN, mistPumpState ? RELAY_ON : RELAY_OFF);
  digitalWrite(WATER_PUMP_PIN, waterPumpState ? RELAY_ON : RELAY_OFF);
}

void initFirebase() {
  String resp;
  if (firebaseRequest("GET", masterPath, "", &resp) && resp == "null") {
    firebaseRequest("PUT", masterPath, "true");
  }
  if (firebaseRequest("GET", actuatorsPath, "", &resp) && resp == "null") {
    firebaseRequest("PUT", actuatorsPath, "{\"mist_pump\":false,\"water_pump\":false}");
  }
}

void readMasterAndControls() {
  String resp;
  if (!firebaseRequest("GET", masterPath, "", &resp)) return;
  bool wasAuto = masterAutoMode;
  masterAutoMode = parseBool(resp, masterAutoMode);
  if (!wasAuto && masterAutoMode) {
    actuatorSyncedOnce = false; // Sinkronkan ulang state pompa saat balik ke AUTO
  }

  if (!masterAutoMode) {
    String actResp;
    if (firebaseRequest("GET", actuatorsPath, "", &actResp) && actResp != "null") {
      mistPumpState = extractJsonBool(actResp, "mist_pump", mistPumpState);
      waterPumpState = extractJsonBool(actResp, "water_pump", waterPumpState);
      applyRelays();
    }
  }
}

void readDHT22() {
  float h = dht.readHumidity();
  float t = dht.readTemperature();
  if (isnan(h) || isnan(t)) {
    airValid = false;
    Serial.println("DHT22 Reading Failed!");
    return;
  }
  airHumidity = h;
  airTemperature = t;
  airValid = true;

  if (masterAutoMode) {
    if (airHumidity < HUMIDITY_ON) mistPumpState = true;
    else if (airHumidity >= HUMIDITY_OFF) mistPumpState = false;
    applyRelays();
  }
}

void readSoilSensor() {
  uint8_t result = soilNode.readHoldingRegisters(0x0000, 7);
  if (result == soilNode.ku8MBSuccess) {
    soilMoisture    = soilNode.getResponseBuffer(0) / 10.0;
    soilTemperature = (int16_t)soilNode.getResponseBuffer(1) / 10.0;
    soilEC          = soilNode.getResponseBuffer(2);
    soilPH          = soilNode.getResponseBuffer(3) / 10.0;
    nitrogen        = soilNode.getResponseBuffer(4);
    phosphorus      = soilNode.getResponseBuffer(5);
    potassium       = soilNode.getResponseBuffer(6);
    soilValid = true;

    if (masterAutoMode) {
      if (soilMoisture < SOIL_MOISTURE_ON) waterPumpState = true;
      else if (soilMoisture >= SOIL_MOISTURE_OFF) waterPumpState = false;
      applyRelays();
    }
  } else {
    soilValid = false;
    Serial.printf("Modbus Error: %d\n", result);
  }
}

void readWaterPhSensor() {
  long sum = 0;
  for (int i = 0; i < 10; i++) {
    sum += analogRead(WATER_PH_PIN);
    delay(5);
  }
  float avgRaw = sum / 10.0;
  float voltage = avgRaw * (3.3 / 4095.0);
  waterPH = constrain(3.5 * voltage + WATER_PH_OFFSET, 0.0, 14.0);
  waterValid = true;
}

void sendTelemetryAndActuators() {
  // 1. Gabung air + soil + water dalam 1x PATCH ke /sips/sensors.json
  //    Path di Firebase tetap terpisah: /sips/sensors/air, /sips/sensors/soil, /sips/sensors/water
  if (airValid || soilValid || waterValid) {
    String json = "{";
    bool needComma = false;

    if (airValid) {
      json += "\"air\":{\"temperature\":" + String(airTemperature, 2) +
              ",\"humidity\":" + String(airHumidity, 2) + "}";
      needComma = true;
    }
    if (soilValid) {
      if (needComma) json += ",";
      json += "\"soil\":{\"moisture\":" + String(soilMoisture, 1) +
              ",\"temperature\":" + String(soilTemperature, 1) +
              ",\"ec\":" + String(soilEC, 0) +
              ",\"ph\":" + String(soilPH, 1) +
              ",\"nitrogen\":" + String(nitrogen, 0) +
              ",\"phosphorus\":" + String(phosphorus, 0) +
              ",\"potassium\":" + String(potassium, 0) + "}";
      needComma = true;
    }
    if (waterValid) {
      if (needComma) json += ",";
      json += "\"water\":{\"ph\":" + String(waterPH, 2) + "}";
    }
    json += "}";

    firebaseRequest("PATCH", sensorsPath, json);
  }

  // 2. Upload status aktuator hanya saat mode AUTO dan nilainya berubah
  if (masterAutoMode && (!actuatorSyncedOnce || mistPumpState != lastUploadedMist || waterPumpState != lastUploadedWater)) {
    String actJson = "{\"mist_pump\":";
    actJson += (mistPumpState ? "true" : "false");
    actJson += ",\"water_pump\":";
    actJson += (waterPumpState ? "true" : "false");
    actJson += "}";

    if (firebaseRequest("PATCH", actuatorsPath, actJson)) {
      lastUploadedMist = mistPumpState;
      lastUploadedWater = waterPumpState;
      actuatorSyncedOnce = true;
    }
  }
}

void setup() {
  Serial.begin(115200);
  Serial.println("\n=== ALIVE SYSTEM (ESP32) ===");

  pinMode(MIST_PUMP_PIN, OUTPUT);
  pinMode(WATER_PUMP_PIN, OUTPUT);
  applyRelays();

  dht.begin();

  pinMode(RS485_DE_RE, OUTPUT);
  digitalWrite(RS485_DE_RE, LOW);
  Serial2.begin(SOIL_BAUDRATE, SERIAL_8N1, RS485_RX, RS485_TX);
  soilNode.begin(SOIL_SLAVE_ID, Serial2);
  soilNode.preTransmission(preTransmission);
  soilNode.postTransmission(postTransmission);

  baseUrlClean = String(DATABASE_URL);
  if (baseUrlClean.endsWith("/")) baseUrlClean.remove(baseUrlClean.length() - 1);
  secureClient.setInsecure();

  WiFi.mode(WIFI_STA);
  WiFi.setSleep(false);
  WiFi.setAutoReconnect(true);
  ensureWiFi(8000);

  initFirebase();
  readMasterAndControls();
  readDHT22();
  readSoilSensor();
  readWaterPhSensor();
  sendTelemetryAndActuators();

  unsigned long now = millis();
  lastDHTRead = lastSoilRead = lastWaterPhRead = lastSend = lastMasterRead = now;
  Serial.println("ALIVE SYSTEM READY!");
}

void loop() {
  unsigned long now = millis();

  if (now - lastMasterRead >= MASTER_INTERVAL) {
    lastMasterRead = now;
    readMasterAndControls();
  }

  if (now - lastDHTRead >= DHT_INTERVAL) {
    lastDHTRead = now;
    readDHT22();
  }

  if (now - lastSoilRead >= SOIL_INTERVAL) {
    lastSoilRead = now;
    readSoilSensor();
  }

  if (now - lastWaterPhRead >= WATER_PH_INTERVAL) {
    lastWaterPhRead = now;
    readWaterPhSensor();
  }

  if (now - lastSend >= SEND_INTERVAL) {
    lastSend = now;
    sendTelemetryAndActuators();
  }
}
