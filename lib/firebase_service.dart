import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:firebase_database/firebase_database.dart';
import 'firebase_config.dart';

/// Service class to interact with Firebase Realtime Database.
///
/// Provides streams for real-time sensor data and methods to control actuators.
class FirebaseService {
  late final DatabaseReference _db;

  FirebaseService() {
    _db = FirebaseDatabase.instanceFor(
      app: FirebaseDatabase.instance.app,
      databaseURL: FirebaseConfig.databaseURL,
    ).ref();
    try {
      _db.child(FirebaseConfig.sensorsPath).keepSynced(true);
      _db.child(FirebaseConfig.actuatorsPath).keepSynced(true);
    } catch (_) {}
  }

  // ─── Sensor Data Streams ──────────────────────────────────────────

  /// Stream of ALL sensor data as a Map.
  /// Returns: { temperature, humidity, soil_moisture, soil_ph }
  Stream<SensorData> get sensorStream {
    return _db.child(FirebaseConfig.sensorsPath).onValue.map((event) {
      final value = event.snapshot.value;
      if (value is Map) {
        return SensorData.fromMap(value);
      }
      return const SensorData();
    });
  }

  // ─── Actuator Data Streams ────────────────────────────────────────
  
  /// Stream of Master mode (true = AUTO, false = MANUAL).
  Stream<bool> get masterStream {
    return _db.child(FirebaseConfig.masterPath).onValue.map((event) {
      final value = event.snapshot.value;
      if (value is bool) return value;
      if (value is String) return value.toLowerCase() == 'true';
      return true; // default AUTO
    });
  }

  /// Set master mode (true = AUTO, false = MANUAL).
  Future<void> setMaster(bool value) async {
    await _db.child(FirebaseConfig.masterPath).set(value);
  }

  /// Stream of ALL actuator states as a Map.
  /// Returns: { water_pump, mist_pump }
  Stream<ActuatorData> get actuatorStream {
    return _db.child(FirebaseConfig.actuatorsPath).onValue.map((event) {
      final value = event.snapshot.value;
      if (value is Map) {
        return ActuatorData.fromMap(value);
      }
      return const ActuatorData();
    });
  }

  // ─── Actuator Control Methods ─────────────────────────────────────

  /// Toggle water pump on/off from the app.
  Future<void> setWaterPump(bool value) async {
    await _db.child('${FirebaseConfig.actuatorsPath}/water_pump').set(value);
  }

  /// Toggle mist pump on/off from the app.
  Future<void> setMistPump(bool value) async {
    await _db.child('${FirebaseConfig.actuatorsPath}/mist_pump').set(value);
  }

  /// Toggle solenoid pengisian air on/off (MANUAL ONLY - GPIO 17 ESP2).
  // TODO(firebase-path): Sinkronkan dengan ESP2 saat upgrade -> /sips/actuators/fill_valve
  Future<void> setFillValve(bool value) async {
    await _db.child('${FirebaseConfig.actuatorsPath}/fill_valve').set(value);
  }

  /// Send drainase command: 'open' | 'close' | 'stop' (MANUAL ONLY - GPIO 5/21 ESP2).
  // TODO(firebase-path): Sinkronkan dengan ESP2 saat upgrade -> /sips/actuators/drain_cmd
  Future<void> setDrainCmd(String cmd) async {
    await _db.child('${FirebaseConfig.actuatorsPath}/drain_cmd').set(cmd);
  }

  // ─── Schedule Sync Methods ────────────────────────────────────────

  /// Stream of automated schedules from Firebase (`sips/schedules`).
  Stream<List<Map<String, dynamic>>> get schedulesStream {
    return _db.child(FirebaseConfig.schedulesPath).onValue.map((event) {
      final value = event.snapshot.value;
      if (value is Map) {
        return value.values
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      return <Map<String, dynamic>>[];
    });
  }

  /// Create or update a schedule in Firebase RTDB.
  Future<void> saveSchedule(Map<String, dynamic> schedule) async {
    final id = schedule['id']?.toString();
    if (id == null || id.isEmpty) return;
    await _db.child('${FirebaseConfig.schedulesPath}/$id').set(schedule);
  }

  /// Delete a schedule from Firebase RTDB.
  Future<void> deleteSchedule(String id) async {
    if (id.isEmpty) return;
    await _db.child('${FirebaseConfig.schedulesPath}/$id').remove();
  }

  // ─── One-time Read ────────────────────────────────────────────────

  /// Fetch master mode once.
  Future<bool> getMasterOnce() async {
    final snapshot = await _db.child(FirebaseConfig.masterPath).get();
    final value = snapshot.value;
    if (value is bool) return value;
    if (value is String) return value.toLowerCase() == 'true';
    return true;
  }

  /// Fetch sensor data once (not a stream).
  Future<SensorData> getSensorDataOnce() async {
    final snapshot = await _db.child(FirebaseConfig.sensorsPath).get();
    final value = snapshot.value;
    if (value is Map) {
      return SensorData.fromMap(value);
    }
    return const SensorData();
  }

  /// Fetch actuator states once.
  Future<ActuatorData> getActuatorDataOnce() async {
    final snapshot = await _db.child(FirebaseConfig.actuatorsPath).get();
    final value = snapshot.value;
    if (value is Map) {
      return ActuatorData.fromMap(value);
    }
    return const ActuatorData();
  }

  /// Fast HTTPS REST snapshot while RTDB WebSocket handshake is still connecting.
  // ponytail: single-shot REST fast-path while WebSocket connects; switch to SSE if WebSocket stays blocked.
  Future<({SensorData sensors, ActuatorData actuators})?> fetchSnapshotRest() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final uri = Uri.parse(
        '${FirebaseConfig.databaseURL}/${FirebaseConfig.rootPath}.json',
      );
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 4));
      final res = await req.close().timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return null;
      final body = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      final sensorsMap = decoded['sensors'];
      final actuatorsMap = decoded['actuators'];
      return (
        sensors: sensorsMap is Map
            ? SensorData.fromMap(sensorsMap)
            : const SensorData(),
        actuators: actuatorsMap is Map
            ? ActuatorData.fromMap(actuatorsMap)
            : const ActuatorData(),
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

// ─── Data Models ──────────────────────────────────────────────────────

/// Sensor data model matching the Firebase RTDB structure.
///
/// Firebase path: alive/sensors/
/// DHT22 → temperature + humidity
/// Capacitive Soil Moisture Sensor → soil_moisture (0-100%)
/// pH Sensor → soil_ph (0-14)
class SensorData {
  static final Random _rng = Random();

  final double temperature;   // °C from DHT22
  final double humidity;      // % from DHT22
  final double soilMoisture;  // % from RS485 / capacitive sensor
  final double soilPh;        // pH value from soil sensor
  final double waterPh;       // pH value from water pH sensor (/sips/sensors/water/ph)
  final double lightIntensity; // LDR (0-4095) from ESP1 GPIO 32
  final bool isLightSimulated;

  const SensorData({
    this.temperature = 0.0,
    this.humidity = 0.0,
    this.soilMoisture = 0.0,
    this.soilPh = 7.0,
    this.waterPh = 7.0,
    this.lightIntensity = 0.0,
    this.isLightSimulated = true,
  });

  factory SensorData.fromMap(Map<dynamic, dynamic> map) {
    // Dukung struktur nested ESP32 (/sensors/air, /sensors/soil, /sensors/water, /sensors/light) atau flat
    final air = map['air'] is Map ? map['air'] as Map : null;
    final soil = map['soil'] is Map ? map['soil'] as Map : null;
    final water = map['water'] is Map ? map['water'] as Map : null;
    final light = map['light'] is Map ? map['light'] as Map : null;

    final tempVal = air != null ? air['temperature'] : map['temperature'];
    final humVal = air != null ? air['humidity'] : map['humidity'];
    final moistVal = soil != null ? (soil['moisture'] ?? soil['soil_moisture']) : map['soil_moisture'];
    final phVal = soil != null ? (soil['ph'] ?? soil['soil_ph']) : map['soil_ph'];
    final waterPhVal = water != null ? water['ph'] : map['water_ph'];

    // TODO(firebase-path): Path final ESP1 LDR (GPIO 32) -> /sips/sensors/light/intensity
    final rawLight = light != null ? light['intensity'] : map['light_intensity'];
    final hasLight = rawLight != null;
    final lightVal = hasLight
        ? _toDouble(rawLight)
        : (1200 + _rng.nextInt(1800)).toDouble(); // Random simulasi sebelum ESP1 upgrade

    return SensorData(
      temperature: _toDouble(tempVal),
      humidity: _toDouble(humVal),
      soilMoisture: _toDouble(moistVal),
      soilPh: _toDouble(phVal, fallback: 7.0),
      waterPh: _toDouble(waterPhVal, fallback: 7.0),
      lightIntensity: lightVal,
      isLightSimulated: !hasLight,
    );
  }

  static double _toDouble(dynamic value, {double fallback = 0.0}) {
    if (value == null) return fallback;
    if (value is num) return value.toDouble();
    if (value is String) {
      // Strip common units or spaces (e.g. "27.5 °C" -> "27.5", "75%" -> "75")
      final cleaned = value.replaceAll(RegExp(r'[^0-9.-]'), '');
      return double.tryParse(cleaned) ?? fallback;
    }
    return fallback;
  }
}

/// Actuator state model matching the Firebase RTDB structure.
///
/// Firebase path: sips/actuators/
/// water_pump  → bool (true = ON, false = OFF)
/// mist_pump   → bool (true = ON, false = OFF)
/// fill_valve  → bool (true = ON, false = OFF) [ESP2 GPIO 17]
/// drain_cmd   → String ("open" / "close" / "stop") [ESP2 GPIO 5/21]
/// drain_state → String ("unknown" / "closed" / "opening" / "open" / "closing" / "error")
class ActuatorData {
  final bool waterPump;
  final bool mistPump;
  final bool fillValve;
  final String drainCmd;
  final String drainState;

  const ActuatorData({
    this.waterPump = false,
    this.mistPump = false,
    this.fillValve = false,
    this.drainCmd = 'stop',
    this.drainState = 'unknown',
  });

  factory ActuatorData.fromMap(Map<dynamic, dynamic> map) {
    return ActuatorData(
      waterPump: map['water_pump'] == true,
      mistPump: map['mist_pump'] == true,
      // TODO(firebase-path): Path final ESP2 -> /sips/actuators/fill_valve
      fillValve: map['fill_valve'] == true,
      // TODO(firebase-path): Path final ESP2 -> /sips/actuators/drain_cmd
      drainCmd: (map['drain_cmd'] ?? 'stop').toString(),
      // TODO(firebase-path): Path final ESP2 -> /sips/actuators/drain_state
      drainState: (map['drain_state'] ?? 'unknown').toString(),
    );
  }
}
