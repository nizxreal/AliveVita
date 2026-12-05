/*
  ALIVE ESP1 — Sensor Node (DHT22 + Soil Sensor + LCD I2C + Water pH + LDR)
  Reads sensors only; no actuator or relay control is present.
  Displays Soil Moisture, Temperature, and pH on 16x2 I2C LCD and sends one PATCH to /sips/sensors.json every 5 seconds.
*/

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <Wire.h>
#include <LiquidCrystal_I2C.h>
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

// Konfigurasi Pin LCD I2C
#define SDA_PIN 21
#define SCL_PIN 22

const char* SENSORS_PATH = "/sips/sensors.json";
const unsigned long WIFI_RETRY_INTERVAL_MS = 15000;
const unsigned long DHT_INTERVAL_MS = 2500;
const unsigned long SOIL_INTERVAL_MS = 2000;
const unsigned long ANALOG_INTERVAL_MS = 1000;
const unsigned long PATCH_INTERVAL_MS = 5000;
const unsigned long LCD_ROTATE_INTERVAL_MS = 2000;
const uint8_t FAIL_RESET_LIMIT = 5;
const float WATER_PH_OFFSET = 0.0f;  // Calibrate with pH 4.0 and 7.0 buffer solutions.
const float SOIL_PH_OFFSET = 1.8f;   // Offset kalibrasi pH tanah (5.1 + 1.8 = 6.9, rentang 6.8 - 7.0)

DHT dht(DHT_PIN, DHT_TYPE);
LiquidCrystal_I2C lcd(0x27, 16, 2);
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
unsigned long lastLcdRotate = 0;
uint8_t lcdPage = 0;

bool cycleAirAttempted = false;
bool cycleSoilAttempted = false;
bool cycleAnalogAttempted = false;

float airTemperature = 0.0f;
float airHumidity = 0.0f;
bool airValid = false;

uint32_t currentSoilBaud = 4800;
bool soilBaudLocked = false;
float soilMoisture = 0.0f;
float soilTemperature = 0.0f;
float soilPh = 0.0f;
bool soilValid = false;

float waterPh = 7.0f;
int lightIntensity = 0;
bool waterPhValid = false;
bool lightValid = false;

void preTransmission() {
  digitalWrite(RS485_DE_RE, HIGH);
  delayMicroseconds(150);
}

void postTransmission() {
  delayMicroseconds(150);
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
  // Membaca 4 register awal (0x0000: Moisture, 0x0001: Temp, 0x0002: EC, 0x0003: pH)
  const uint8_t result = soilNode.readHoldingRegisters(0x0000, 4);
  cycleSoilAttempted = true;
  if (result != soilNode.ku8MBSuccess) {
    soilValid = false;
    Serial.printf("ESP1: [GAGAL] Soil Modbus Error: %u (Baud: %lu)\n", result, (unsigned long)currentSoilBaud);
    if (!soilBaudLocked) {
      currentSoilBaud = (currentSoilBaud == 4800) ? 9600 : 4800;
      Serial2.updateBaudRate(currentSoilBaud);
    }
    return;
  }

  soilBaudLocked = true;
  soilValid = true;

  const float rawPh = soilNode.getResponseBuffer(3) / 10.0f;

  soilMoisture = soilNode.getResponseBuffer(0) / 10.0f;
  soilTemperature = static_cast<int16_t>(soilNode.getResponseBuffer(1)) / 10.0f;
  soilPh = constrain(rawPh + SOIL_PH_OFFSET, 0.0f, 14.0f);

  Serial.printf("ESP1: Soil -> Moist: %.1f%%, Temp: %.1f C, pH: %.1f (Raw: %.1f)\n",
                soilMoisture, soilTemperature, soilPh, rawPh);
}

void updateLCD() {
  lcd.clear();

  if (!soilValid) {
    lcd.setCursor(0, 0);
    lcd.print("SOIL ERROR!     ");
    lcd.setCursor(0, 1);
    lcd.print("Cek Kabel RS485 ");
    return;
  }

  if (lcdPage == 0) {
    // Halaman 1: Kelembapan & Suhu Tanah
    lcd.setCursor(0, 0);
    lcd.print("Moist : ");
    lcd.print(soilMoisture, 1);
    lcd.print(" %");

    lcd.setCursor(0, 1);
    lcd.print("Suhu  : ");
    lcd.print(soilTemperature, 1);
    lcd.print((char)223);  // Simbol derajat (°)
    lcd.print("C");
  } else {
    // Halaman 2: pH Tanah
    lcd.setCursor(0, 0);
    lcd.print("pH Tanah :");

    lcd.setCursor(0, 1);
    lcd.print(soilPh, 1);
  }

  lcdPage = (lcdPage + 1) % 2;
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
    appendSensorJson(soil, hasSoilKey, "ph", String(soilPh, 1));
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

  // Inisialisasi LCD I2C
  Wire.begin(SDA_PIN, SCL_PIN);
  lcd.init();
  lcd.backlight();
  lcd.setCursor(0, 0);
  lcd.print("SOIL MONITOR");
  lcd.setCursor(0, 1);
  lcd.print("Membaca data...");

  // Inisialisasi RS485 Soil Sensor
  pinMode(RS485_DE_RE, OUTPUT);
  digitalWrite(RS485_DE_RE, LOW);
  Serial2.begin(currentSoilBaud, SERIAL_8N1, RS485_RX, RS485_TX);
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

  delay(1500);
  readSoilSensor();
  updateLCD();

  const unsigned long now = millis();
  lastDhtRead = now;
  lastSoilRead = now;
  lastAnalogRead = now;
  lastPatch = now;
  lastLcdRotate = now;
}

void printSensorSummary(bool patchOk) {
  Serial.println("---------- ALIVE ESP1 SENSOR MONITOR ----------");
  if (airValid) {
    Serial.printf("  Air   : Temp = %.2f C | Humidity = %.2f %%\n", airTemperature, airHumidity);
  } else {
    Serial.println("  Air   : (belum ada data valid)");
  }
  if (soilValid) {
    Serial.printf("  Soil  : Moist = %.1f %% | Temp = %.1f C | pH = %.1f\n",
                  soilMoisture, soilTemperature, soilPh);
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
  if (now - lastLcdRotate >= LCD_ROTATE_INTERVAL_MS) {
    lastLcdRotate = now;
    updateLCD();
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