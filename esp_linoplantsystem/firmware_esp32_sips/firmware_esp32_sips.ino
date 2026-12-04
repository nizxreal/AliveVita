/*
  ALIVE ESP2 — Actuator Node
  Reads /master, /sips/sensors and /sips/actuators; it has no sensor inputs.
  All relays (Pump, Solenoid Fill Valve, & Drain) are Active LOW.
  Wi-Fi connection is asynchronous.
*/

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include "secrets.h"

#define WATER_PUMP_PIN 18
#define MIST_PUMP_PIN 19
#define FILL_VALVE_PIN 17
#define DRAIN_OPEN_PIN 5
#define DRAIN_CLOSE_PIN 21
#define LIMIT_CLOSED_PIN 13
#define LIMIT_OPEN_PIN 12

// Semua relay (Pompa, Solenoid Isi, & Drainase): Active LOW
#define RELAY_ON LOW
#define RELAY_OFF HIGH

#define FILL_RELAY_ON LOW
#define FILL_RELAY_OFF HIGH

const char* MASTER_PATH = "/master.json";
const char* SENSORS_PATH = "/sips/sensors.json";
const char* ACTUATORS_PATH = "/sips/actuators.json";
const unsigned long WIFI_RETRY_INTERVAL_MS = 15000;
const unsigned long WIFI_FAILSAFE_MS = 30000;
const unsigned long FIREBASE_POLL_INTERVAL_MS = 3000;
const unsigned long PUBLISH_RETRY_INTERVAL_MS = 3000;
const unsigned long DEAD_TIME_MS = 150;
const unsigned long DRAIN_TIMEOUT_MS = 10000;
const uint8_t FAIL_RESET_LIMIT = 5;
const float SOIL_MOISTURE_ON = 60.0f;
const float SOIL_MOISTURE_OFF = 80.0f;
const float AIR_HUMIDITY_ON = 70.0f;
const float AIR_HUMIDITY_OFF = 80.0f;

enum DrainState : uint8_t {
  DRAIN_UNKNOWN,
  DRAIN_CLOSED,
  DRAIN_OPENING,
  DRAIN_OPEN,
  DRAIN_CLOSING,
  DRAIN_ERROR
};

enum DrainDirection : uint8_t {
  DIRECTION_NONE,
  DIRECTION_OPEN,
  DIRECTION_CLOSE
};

WiFiClientSecure secureClient;
HTTPClient http;
String databaseBaseUrl;

bool wifiStarted = false;
bool wifiWasConnected = false;
bool failsafeTriggered = false;
unsigned long lastWifiAttempt = 0;
unsigned long wifiDisconnectedSince = 0;
unsigned long lastFirebasePoll = 0;
unsigned long lastPublishAttempt = 0;
uint8_t consecutiveFails = 0;

bool masterAutoMode = true;
bool waterPumpState = false;
bool mistPumpState = false;
bool fillValveState = false;
bool actuatorStatusDirty = true;
bool sensorValuesValid = false;
bool soilMoistureValid = false;
bool airHumidityValid = false;
float soilMoisture = 0.0f;
float airHumidity = 0.0f;
unsigned long lastSoilReadAt = 0;
unsigned long lastAirReadAt = 0;

DrainState drainState = DRAIN_UNKNOWN;
DrainDirection activeDirection = DIRECTION_NONE;
DrainDirection pendingDirection = DIRECTION_NONE;
bool waitingForDeadTime = false;
unsigned long deadTimeStartedAt = 0;
unsigned long motorStartedAt = 0;
String lastSeenDrainCommand = "";
String lastPublishedDrainState = "";
String lastRawActuatorJson = "";

String quoteKey(const char* key) {
  return String("\"") + key + "\":";
}

int valueStartForKey(const String& json, const char* key) {
  const String pattern = quoteKey(key);
  const int keyIndex = json.indexOf(pattern);
  if (keyIndex < 0) return -1;
  int valueIndex = keyIndex + pattern.length();
  while (valueIndex < static_cast<int>(json.length()) &&
         (json[valueIndex] == ' ' || json[valueIndex] == '\n' || json[valueIndex] == '\r' || json[valueIndex] == '\t')) {
    ++valueIndex;
  }
  return valueIndex;
}

bool extractBool(const String& json, const char* key, bool& value) {
  const int index = valueStartForKey(json, key);
  if (index < 0) return false;
  if (json.startsWith("true", index)) {
    value = true;
    return true;
  }
  if (json.startsWith("false", index)) {
    value = false;
    return true;
  }
  return false;
}

bool extractString(const String& json, const char* key, String& value) {
  int index = valueStartForKey(json, key);
  if (index < 0 || json[index] != '"') return false;
  const int end = json.indexOf('"', index + 1);
  if (end < 0) return false;
  value = json.substring(index + 1, end);
  return true;
}

bool extractNumber(const String& objectJson, const char* key, float& value) {
  const int index = valueStartForKey(objectJson, key);
  if (index < 0) return false;
  int end = index;
  while (end < static_cast<int>(objectJson.length())) {
    const char c = objectJson[end];
    if ((c < '0' || c > '9') && c != '-' && c != '+' && c != '.') break;
    ++end;
  }
  if (end == index) return false;
  value = objectJson.substring(index, end).toFloat();
  return true;
}

bool extractObject(const String& json, const char* key, String& objectJson) {
  const int index = valueStartForKey(json, key);
  if (index < 0 || json[index] != '{') return false;
  const int end = json.indexOf('}', index + 1);
  if (end < 0) return false;
  objectJson = json.substring(index, end + 1);
  return true;
}

void resetZombieConnectionIfNeeded() {
  if (consecutiveFails < FAIL_RESET_LIMIT) return;
  Serial.println("ESP2: Resetting Wi-Fi & TLS (zombie connection recovery)...");
  secureClient.stop();
  WiFi.disconnect(false);
  lastWifiAttempt = 0;
  consecutiveFails = 0;
}

bool firebaseRequest(const char* method, const char* path, const String& payload, String* response = nullptr) {
  if (WiFi.status() != WL_CONNECTED) return false;

  http.setReuse(true);
  http.setConnectTimeout(2000);
  http.setTimeout(2000);
  const String url = databaseBaseUrl + path;
  if (!http.begin(secureClient, url)) {
    secureClient.stop();
    ++consecutiveFails;
    resetZombieConnectionIfNeeded();
    return false;
  }

  int status = -1;
  if (strcmp(method, "GET") == 0) {
    status = http.GET();
  } else {
    http.addHeader("Content-Type", "application/json");
    status = http.PATCH(payload);
  }

  const bool ok = status == HTTP_CODE_OK || status == HTTP_CODE_NO_CONTENT;
  if (ok) {
    consecutiveFails = 0;
    if (response != nullptr) {
      *response = http.getString();
      response->trim();
    }
  } else {
    ++consecutiveFails;
    Serial.printf("ESP2: Firebase %s %s failed, HTTP %d\n", method, path, status);
    if (status < 0) secureClient.stop();
    resetZombieConnectionIfNeeded();
  }
  http.end();
  return ok;
}

void setPumpOutputs(bool waterOn, bool mistOn) {
  if (waterPumpState != waterOn || mistPumpState != mistOn) actuatorStatusDirty = true;
  waterPumpState = waterOn;
  mistPumpState = mistOn;
  digitalWrite(WATER_PUMP_PIN, waterPumpState ? RELAY_ON : RELAY_OFF);
  digitalWrite(MIST_PUMP_PIN, mistPumpState ? RELAY_ON : RELAY_OFF);
}

void setFillValve(bool on) {
  fillValveState = on;
  digitalWrite(FILL_VALVE_PIN, fillValveState ? FILL_RELAY_ON : FILL_RELAY_OFF);
}

// Pembacaan limit switch dengan filter anti-noise (5x sampel)
bool isLimitActive(uint8_t pin) {
  uint8_t lowCount = 0;
  for (uint8_t i = 0; i < 5; ++i) {
    if (digitalRead(pin) == LOW) ++lowCount;
    delayMicroseconds(200);
  }
  return lowCount >= 4;
}

String drainStateName(DrainState state) {
  switch (state) {
    case DRAIN_CLOSED: return "closed";
    case DRAIN_OPENING: return "opening";
    case DRAIN_OPEN: return "open";
    case DRAIN_CLOSING: return "closing";
    case DRAIN_ERROR: return "error";
    default: return "unknown";
  }
}

void setDrainState(DrainState nextState) {
  if (drainState != nextState) {
    drainState = nextState;
    Serial.printf("ESP2: drain state -> %s\n", drainStateName(drainState).c_str());
  }
}

void allDrainRelaysOff() {
  digitalWrite(DRAIN_OPEN_PIN, RELAY_OFF);
  digitalWrite(DRAIN_CLOSE_PIN, RELAY_OFF);
}

void stopDrainAtCurrentPosition() {
  allDrainRelaysOff();
  activeDirection = DIRECTION_NONE;
  pendingDirection = DIRECTION_NONE;
  waitingForDeadTime = false;
  const bool closed = isLimitActive(LIMIT_CLOSED_PIN);
  const bool open = isLimitActive(LIMIT_OPEN_PIN);
  if (closed && open) {
    setDrainState(DRAIN_ERROR);
  } else if (closed) {
    setDrainState(DRAIN_CLOSED);
  } else if (open) {
    setDrainState(DRAIN_OPEN);
  } else {
    setDrainState(DRAIN_UNKNOWN);
  }
}

void requestDrainDirection(DrainDirection direction) {
  const bool closedLimit = isLimitActive(LIMIT_CLOSED_PIN);
  const bool openLimit = isLimitActive(LIMIT_OPEN_PIN);
  if (closedLimit && openLimit) {
    allDrainRelaysOff();
    setDrainState(DRAIN_ERROR);
    Serial.println("ESP2: Gagal gerak drain - kedua limit switch aktif bersamaan!");
    return;
  }

  const bool targetLimitActive = direction == DIRECTION_OPEN ? openLimit : closedLimit;
  if (targetLimitActive) {
    stopDrainAtCurrentPosition();
    return;
  }

  if (drainState != DRAIN_ERROR) {
    if (activeDirection == direction && !waitingForDeadTime) return;
    if (pendingDirection == direction && waitingForDeadTime) return;
  }

  // Break-before-make: matikan kedua relay selama 150 ms sebelum memulai / membalik arah
  allDrainRelaysOff();
  activeDirection = DIRECTION_NONE;
  pendingDirection = direction;
  waitingForDeadTime = true;
  deadTimeStartedAt = millis();
  setDrainState(direction == DIRECTION_OPEN ? DRAIN_OPENING : DRAIN_CLOSING);
}

void executeDrainCommand(const String& command) {
  if (command == "open") {
    requestDrainDirection(DIRECTION_OPEN);
  } else if (command == "close") {
    requestDrainDirection(DIRECTION_CLOSE);
  } else if (command == "stop") {
    stopDrainAtCurrentPosition();
  }
}

void serviceDrainStateMachine(unsigned long now) {
  const bool closedLimit = isLimitActive(LIMIT_CLOSED_PIN);
  const bool openLimit = isLimitActive(LIMIT_OPEN_PIN);

  if (closedLimit && openLimit) {
    if (drainState != DRAIN_ERROR) {
      allDrainRelaysOff();
      activeDirection = DIRECTION_NONE;
      pendingDirection = DIRECTION_NONE;
      waitingForDeadTime = false;
      setDrainState(DRAIN_ERROR);
      Serial.println("ESP2: ERROR - Limit CLOSED dan OPEN aktif bersamaan!");
    }
    return;
  }

  if (activeDirection == DIRECTION_OPEN && openLimit) {
    stopDrainAtCurrentPosition();
    return;
  }
  if (activeDirection == DIRECTION_CLOSE && closedLimit) {
    stopDrainAtCurrentPosition();
    return;
  }

  if (activeDirection != DIRECTION_NONE && now - motorStartedAt >= DRAIN_TIMEOUT_MS) {
    allDrainRelaysOff();
    activeDirection = DIRECTION_NONE;
    pendingDirection = DIRECTION_NONE;
    waitingForDeadTime = false;
    setDrainState(DRAIN_ERROR);
    Serial.println("ESP2: drain travel timed out (>10s); relays disabled");
    return;
  }

  if (!waitingForDeadTime || now - deadTimeStartedAt < DEAD_TIME_MS) return;

  const bool targetLimitActive = pendingDirection == DIRECTION_OPEN ? openLimit : closedLimit;
  if (targetLimitActive) {
    stopDrainAtCurrentPosition();
    return;
  }

  if (pendingDirection == DIRECTION_OPEN) {
    digitalWrite(DRAIN_CLOSE_PIN, RELAY_OFF);
    digitalWrite(DRAIN_OPEN_PIN, RELAY_ON);
    activeDirection = DIRECTION_OPEN;
    setDrainState(DRAIN_OPENING);
  } else if (pendingDirection == DIRECTION_CLOSE) {
    digitalWrite(DRAIN_OPEN_PIN, RELAY_OFF);
    digitalWrite(DRAIN_CLOSE_PIN, RELAY_ON);
    activeDirection = DIRECTION_CLOSE;
    setDrainState(DRAIN_CLOSING);
  }
  pendingDirection = DIRECTION_NONE;
  waitingForDeadTime = false;
  motorStartedAt = now;
}

void updateSensorSnapshot(const String& sensorJson, unsigned long now) {
  String soilObject;
  String airObject;
  float soilValue = soilMoisture;
  float humidityValue = airHumidity;
  const bool hasSoil = extractObject(sensorJson, "soil", soilObject) &&
                       extractNumber(soilObject, "moisture", soilValue);
  const bool hasAir = extractObject(sensorJson, "air", airObject) &&
                      extractNumber(airObject, "humidity", humidityValue);
  if (hasSoil) {
    soilMoisture = soilValue;
    soilMoistureValid = true;
    lastSoilReadAt = now;
  }
  if (hasAir) {
    airHumidity = humidityValue;
    airHumidityValid = true;
    lastAirReadAt = now;
  }
  sensorValuesValid = soilMoistureValid || airHumidityValid;
}

void applyAutomaticPumpControl(unsigned long now) {
  bool nextWater = waterPumpState;
  bool nextMist = mistPumpState;
  const bool soilFresh = soilMoistureValid && now - lastSoilReadAt <= FIREBASE_POLL_INTERVAL_MS * 3;
  const bool airFresh = airHumidityValid && now - lastAirReadAt <= FIREBASE_POLL_INTERVAL_MS * 3;

  if (soilFresh) {
    if (soilMoisture < SOIL_MOISTURE_ON) nextWater = true;
    else if (soilMoisture >= SOIL_MOISTURE_OFF) nextWater = false;
  }
  if (airFresh) {
    if (airHumidity < AIR_HUMIDITY_ON) nextMist = true;
    else if (airHumidity >= AIR_HUMIDITY_OFF) nextMist = false;
  }
  setPumpOutputs(nextWater, nextMist);
}

void applyManualControls(const String& actuatorJson) {
  bool nextWater = waterPumpState;
  bool nextMist = mistPumpState;
  bool pumpChanged = false;

  bool value = false;
  if (extractBool(actuatorJson, "water_pump", value)) {
    nextWater = value;
    pumpChanged = true;
  }
  if (extractBool(actuatorJson, "mist_pump", value)) {
    nextMist = value;
    pumpChanged = true;
  }
  if (pumpChanged) {
    setPumpOutputs(nextWater, nextMist);
  }

  if (extractBool(actuatorJson, "fill_valve", value)) {
    setFillValve(value);
  }

  String command;
  if (extractString(actuatorJson, "drain_cmd", command)) {
    if (command != lastSeenDrainCommand) {
      lastSeenDrainCommand = command;
      executeDrainCommand(command);
    }
  }
}

void publishActuatorStates(unsigned long now) {
  const String stateName = drainStateName(drainState);
  const bool publishPumps = masterAutoMode && actuatorStatusDirty;
  const bool publishDrain = stateName != lastPublishedDrainState;
  if ((!publishPumps && !publishDrain) || now - lastPublishAttempt < PUBLISH_RETRY_INTERVAL_MS) return;

  String payload = "{";
  bool hasPrevious = false;
  if (publishPumps) {
    payload += String("\"water_pump\":") + (waterPumpState ? "true" : "false") +
               ",\"mist_pump\":" + (mistPumpState ? "true" : "false");
    hasPrevious = true;
  }
  if (publishDrain) {
    if (hasPrevious) payload += ',';
    payload += String("\"drain_state\":\"") + stateName + "\"";
  }
  payload += '}';

  lastPublishAttempt = now;
  if (firebaseRequest("PATCH", ACTUATORS_PATH, payload)) {
    if (publishPumps) actuatorStatusDirty = false;
    if (publishDrain) lastPublishedDrainState = stateName;
  }
}

void printActuatorMonitor() {
  const bool limitClosed = isLimitActive(LIMIT_CLOSED_PIN);
  const bool limitOpen = isLimitActive(LIMIT_OPEN_PIN);
  const char* drainRelayStr = "IDLE (OFF)";
  if (activeDirection == DIRECTION_OPEN) drainRelayStr = "OPENING (PIN 5 LOW)";
  else if (activeDirection == DIRECTION_CLOSE) drainRelayStr = "CLOSING (PIN 21 LOW)";
  else if (waitingForDeadTime) drainRelayStr = "DEAD-TIME (150ms)";

  Serial.println("---------- ALIVE ESP2 ACTUATOR MONITOR ----------");
  Serial.printf("  Mode         : %s | Wi-Fi: %s\n",
                masterAutoMode ? "AUTO" : "MANUAL",
                WiFi.status() == WL_CONNECTED ? "CONNECTED" : "OFFLINE");
  Serial.printf("  Firebase Raw : %s\n", lastRawActuatorJson.c_str());
  Serial.printf("  Water Pump   : %s (Pin %d = %s)\n",
                waterPumpState ? "ON" : "OFF",
                WATER_PUMP_PIN,
                waterPumpState ? "LOW" : "HIGH");
  Serial.printf("  Mist Pump    : %s (Pin %d = %s)\n",
                mistPumpState ? "ON" : "OFF",
                MIST_PUMP_PIN,
                mistPumpState ? "LOW" : "HIGH");
  Serial.printf("  Fill Valve   : %s (Pin %d = %s) [Active LOW]\n",
                fillValveState ? "ON" : "OFF",
                FILL_VALVE_PIN,
                fillValveState ? "LOW" : "HIGH");
  Serial.printf("  Drain Status : %s | Relay: %s | Cmd: '%s'\n",
                drainStateName(drainState).c_str(),
                drainRelayStr,
                lastSeenDrainCommand.c_str());
  Serial.printf("  Limit Switch : CLOSED (Pin %d) = %s | OPEN (Pin %d) = %s\n",
                LIMIT_CLOSED_PIN, limitClosed ? "ACTIVE (LOW)" : "INACTIVE (HIGH)",
                LIMIT_OPEN_PIN, limitOpen ? "ACTIVE (LOW)" : "INACTIVE (HIGH)");
  Serial.println("-------------------------------------------------");
}

void pollFirebase(unsigned long now) {
  if (WiFi.status() != WL_CONNECTED) return;

  String masterJson;
  const bool gotMaster = firebaseRequest("GET", MASTER_PATH, "", &masterJson);
  serviceDrainStateMachine(millis());
  if (!gotMaster) return;
  const bool previousMode = masterAutoMode;
  bool fetchedMode = masterAutoMode;
  if (masterJson == "true") fetchedMode = true;
  else if (masterJson == "false") fetchedMode = false;
  masterAutoMode = fetchedMode;

  String sensorJson;
  const bool gotSensors = firebaseRequest("GET", SENSORS_PATH, "", &sensorJson);
  serviceDrainStateMachine(millis());
  if (gotSensors && sensorJson != "null") updateSensorSnapshot(sensorJson, now);

  if (masterAutoMode) {
    if (!previousMode) {
      setFillValve(false);
      stopDrainAtCurrentPosition();
    }
    String actuatorJson;
    const bool gotActuators = firebaseRequest("GET", ACTUATORS_PATH, "", &actuatorJson);
    serviceDrainStateMachine(millis());
    if (gotActuators) {
      lastRawActuatorJson = actuatorJson;
      String command;
      if (extractString(actuatorJson, "drain_cmd", command)) {
        lastSeenDrainCommand = command;
      }
    }
    applyAutomaticPumpControl(now);
    setFillValve(false);
  } else {
    String actuatorJson;
    const bool gotActuators = firebaseRequest("GET", ACTUATORS_PATH, "", &actuatorJson);
    serviceDrainStateMachine(millis());
    if (gotActuators && actuatorJson != "null") {
      lastRawActuatorJson = actuatorJson;
      applyManualControls(actuatorJson);
    }
  }

  printActuatorMonitor();
}

void beginWiFi() {
  WiFi.mode(WIFI_STA);
  WiFi.setSleep(false);
  WiFi.setAutoReconnect(true);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  wifiStarted = true;
  lastWifiAttempt = millis();
  wifiDisconnectedSince = lastWifiAttempt;
  Serial.println("ESP2: Wi-Fi connection started (non-blocking)");
}

void maintainWiFi(unsigned long now) {
  const bool connected = WiFi.status() == WL_CONNECTED;
  if (connected) {
    if (!wifiWasConnected) Serial.println("ESP2: Wi-Fi connected");
    wifiWasConnected = true;
    wifiDisconnectedSince = 0;
    return;
  }

  wifiWasConnected = false;
  if (wifiDisconnectedSince == 0) wifiDisconnectedSince = now;
  if (!wifiStarted || now - lastWifiAttempt >= WIFI_RETRY_INTERVAL_MS) {
    WiFi.reconnect();
    lastWifiAttempt = now;
  }

  if (masterAutoMode && !failsafeTriggered && now - wifiDisconnectedSince >= WIFI_FAILSAFE_MS) {
    setPumpOutputs(false, false);
    failsafeTriggered = true;
    Serial.println("ESP2: Wi-Fi offline >30s; AUTO pumps switched off");
  }
}

void initializeRelaysAndLimits() {
  digitalWrite(WATER_PUMP_PIN, RELAY_OFF);
  digitalWrite(MIST_PUMP_PIN, RELAY_OFF);
  digitalWrite(FILL_VALVE_PIN, FILL_RELAY_OFF);
  digitalWrite(DRAIN_OPEN_PIN, RELAY_OFF);
  digitalWrite(DRAIN_CLOSE_PIN, RELAY_OFF);
  pinMode(WATER_PUMP_PIN, OUTPUT);
  pinMode(MIST_PUMP_PIN, OUTPUT);
  pinMode(FILL_VALVE_PIN, OUTPUT);
  pinMode(DRAIN_OPEN_PIN, OUTPUT);
  pinMode(DRAIN_CLOSE_PIN, OUTPUT);
  pinMode(LIMIT_CLOSED_PIN, INPUT_PULLUP);
  pinMode(LIMIT_OPEN_PIN, INPUT_PULLUP);

  const bool closed = isLimitActive(LIMIT_CLOSED_PIN);
  const bool open = isLimitActive(LIMIT_OPEN_PIN);
  if (closed && open) setDrainState(DRAIN_ERROR);
  else if (closed) setDrainState(DRAIN_CLOSED);
  else if (open) setDrainState(DRAIN_OPEN);
  else setDrainState(DRAIN_UNKNOWN);
}

void setup() {
  Serial.begin(115200);
  Serial.println("\n=== ALIVE ESP2 ACTUATOR NODE ===");
  initializeRelaysAndLimits();

  databaseBaseUrl = String(DATABASE_URL);
  if (databaseBaseUrl.endsWith("/")) databaseBaseUrl.remove(databaseBaseUrl.length() - 1);
  secureClient.setInsecure();
  beginWiFi();
}

void loop() {
  const unsigned long now = millis();
  maintainWiFi(now);
  serviceDrainStateMachine(now);

  if (WiFi.status() == WL_CONNECTED && now - lastFirebasePoll >= FIREBASE_POLL_INTERVAL_MS) {
    lastFirebasePoll = now;
    pollFirebase(now);
    if (failsafeTriggered && sensorValuesValid && masterAutoMode) {
      failsafeTriggered = false;
      applyAutomaticPumpControl(millis());
    }
  }

  serviceDrainStateMachine(millis());
  publishActuatorStates(millis());
}