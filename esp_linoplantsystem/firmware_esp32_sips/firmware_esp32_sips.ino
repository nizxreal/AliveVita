/*
  ALIVE - Aquaponics Life Intelligence & Vegetation Expression
  ESP32 Firmware for Firebase Realtime Database

  Sensors connected:
  - DHT22: Temperature & Humidity
  - Capacitive Soil Moisture Sensor v1.2: Analog soil moisture
  - Analog pH Sensor (e.g. Gravity pH / SEN0161)

  Actuators:
  - Relay 1: Water Pump
  - Relay 2: Mist Pump / Humidifier
*/

#include <WiFi.h>
#include <Firebase_ESP_Client.h>
#include <DHT.h>

// ─── PIN DEFINITIONS ──────────────────────────────────────────
#define DHTPIN        4       // DHT22 Data pin
#define DHTTYPE       DHT22
#define SOIL_PIN      34      // Capacitive Soil Moisture (ADC1)
#define PH_PIN        35      // Analog pH Sensor (ADC1)
#define WATER_PUMP    18      // Relay pin for Water Pump
#define MIST_PUMP     19      // Relay pin for Mist Pump

// ─── FIREBASE PATHS ───────────────────────────────────────────
#define SENSORS_PATH    "/sips/sensors"
#define ACTUATORS_PATH  "/sips/actuators"
#define MASTER_PATH     "/master"
#define WIFI_SSID       "YOUR_WIFI_NAME"
#define WIFI_PASSWORD   "YOUR_WIFI_PASSWORD"

#define API_KEY         "YOUR_FIREBASE_API_KEY"
#define DATABASE_URL    "https://linoplantsys-default-rtdb.asia-southeast1.firebasedatabase.app"

// ─── CALIBRATION & AUTO THRESHOLDS ────────────────────────────
const int AirValue   = 3200;  // Value in completely dry air (0% moisture)
const int WaterValue = 1500;  // Value in water (100% moisture)
const float PH_OFFSET = 0.00; // Calibrate with pH 4.0 & 7.0 buffer solutions

const float SOIL_DRY_ON   = 30.0; // Auto water ON below 30%
const float SOIL_WET_OFF  = 60.0; // Auto water OFF above 60%
const float TEMP_HOT_ON   = 33.0; // Auto mist ON above 33°C
const float TEMP_COOL_OFF = 30.0; // Auto mist OFF below 30°C

// ─── OBJECTS ──────────────────────────────────────────────────
DHT dht(DHTPIN, DHTTYPE);
FirebaseData fbdo;
FirebaseAuth auth;
FirebaseConfig config;

unsigned long sendDataPrevMillis = 0;
unsigned long pollActuatorPrevMillis = 0;
const long sensorInterval = 5000;   // Upload sensor data every 5 seconds
const long actuatorInterval = 1000; // Poll master & actuators every 1 second

bool isAutoMode = true;
bool lastWaterState = false;
bool lastMistState = false;

void setup() {
  Serial.begin(115200);

  pinMode(WATER_PUMP, OUTPUT);
  pinMode(MIST_PUMP, OUTPUT);
  digitalWrite(WATER_PUMP, LOW);
  digitalWrite(MIST_PUMP, LOW);

  dht.begin();

  // Connect to Wi-Fi
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  Serial.print("Connecting to Wi-Fi");
  while (WiFi.status() != WL_CONNECTED) {
    delay(500);
    Serial.print(".");
  }
  Serial.println("\nConnected to Wi-Fi!");

  // Configure Firebase
  config.api_key = API_KEY;
  config.database_url = DATABASE_URL;
  config.signer.test_mode = true; // Use test mode without authentication

  Firebase.begin(&config, &auth);
  Firebase.reconnectWiFi(true);
}

void applyPumpState(bool waterOn, bool mistOn) {
  if (waterOn != lastWaterState) {
    lastWaterState = waterOn;
    digitalWrite(WATER_PUMP, waterOn ? HIGH : LOW);
    if (isAutoMode && Firebase.ready()) {
      Firebase.RTDB.setBool(&fbdo, ACTUATORS_PATH "/water_pump", waterOn);
    }
  }
  if (mistOn != lastMistState) {
    lastMistState = mistOn;
    digitalWrite(MIST_PUMP, mistOn ? HIGH : LOW);
    if (isAutoMode && Firebase.ready()) {
      Firebase.RTDB.setBool(&fbdo, ACTUATORS_PATH "/mist_pump", mistOn);
    }
  }
}

void loop() {
  unsigned long now = millis();

  // 1. Poll master mode & actuator states every 1 second (throttled)
  if (Firebase.ready() && (now - pollActuatorPrevMillis >= actuatorInterval || pollActuatorPrevMillis == 0)) {
    pollActuatorPrevMillis = now;

    if (Firebase.RTDB.getBool(&fbdo, MASTER_PATH)) {
      isAutoMode = fbdo.boolData();
    }

    if (!isAutoMode) {
      // MANUAL mode: follow Firebase actuator switches
      bool pumpState = lastWaterState;
      bool mistState = lastMistState;
      if (Firebase.RTDB.getBool(&fbdo, ACTUATORS_PATH "/water_pump")) {
        pumpState = fbdo.boolData();
      }
      if (Firebase.RTDB.getBool(&fbdo, ACTUATORS_PATH "/mist_pump")) {
        mistState = fbdo.boolData();
      }
      applyPumpState(pumpState, mistState);
    }
  }

  // 2. Read and send sensor values every 5 seconds
  if (now - sendDataPrevMillis >= sensorInterval || sendDataPrevMillis == 0) {
    sendDataPrevMillis = now;

    // A. Read DHT22
    float temperature = dht.readTemperature();
    float humidity = dht.readHumidity();

    // B. Read Capacitive Soil Moisture
    int rawSoil = analogRead(SOIL_PIN);
    float soilMoisture = map(rawSoil, AirValue, WaterValue, 0, 100);
    soilMoisture = constrain(soilMoisture, 0, 100);

    // C. Read Soil pH Sensor
    int rawPH = analogRead(PH_PIN);
    float voltage = rawPH * (3.3 / 4095.0);
    float soilPh = 3.5 * voltage + PH_OFFSET;
    soilPh = constrain(soilPh, 0.0, 14.0);

    if (isnan(temperature) || isnan(humidity)) {
      Serial.println("Failed to read from DHT sensor!");
      return;
    }

    // D. Auto-watering hysteresis logic (runs even if Wi-Fi/Firebase drops)
    if (isAutoMode) {
      bool nextWater = lastWaterState;
      if (soilMoisture < SOIL_DRY_ON) nextWater = true;
      else if (soilMoisture >= SOIL_WET_OFF) nextWater = false;

      bool nextMist = lastMistState;
      if (temperature > TEMP_HOT_ON || humidity < 40.0) nextMist = true;
      else if (temperature <= TEMP_COOL_OFF && humidity >= 50.0) nextMist = false;

      applyPumpState(nextWater, nextMist);
    }

    Serial.printf("ALIVE Sensor Data -> Temp: %.1f °C, Hum: %.1f %%, Soil: %.0f %%, pH: %.2f | Mode: %s\n",
                  temperature, humidity, soilMoisture, soilPh, isAutoMode ? "AUTO" : "MANUAL");

    // E. Upload data to Firebase Realtime Database
    if (Firebase.ready()) {
      FirebaseJson json;
      json.set("temperature", String(temperature, 1));
      json.set("humidity", String(humidity, 1));
      json.set("soil_moisture", String(soilMoisture, 0));
      json.set("soil_ph", String(soilPh, 2));

      if (Firebase.RTDB.setJSON(&fbdo, SENSORS_PATH, &json)) {
        Serial.println("Data successfully updated in Firebase (ALIVE project)!");
      } else {
        Serial.println("Failed to update Firebase: " + fbdo.errorReason());
      }
    }
  }
}
