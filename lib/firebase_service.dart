import 'dart:async';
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
}

// ─── Data Models ──────────────────────────────────────────────────────

/// Sensor data model matching the Firebase RTDB structure.
///
/// Firebase path: alive/sensors/
/// DHT22 → temperature + humidity
/// Capacitive Soil Moisture Sensor → soil_moisture (0-100%)
/// pH Sensor → soil_ph (0-14)
class SensorData {
  final double temperature;   // °C from DHT22
  final double humidity;      // % from DHT22
  final double soilMoisture;  // % from RS485 / capacitive sensor
  final double soilPh;        // pH value from soil sensor
  final double waterPh;       // pH value from water pH sensor (/sips/sensors/water/ph)

  const SensorData({
    this.temperature = 0.0,
    this.humidity = 0.0,
    this.soilMoisture = 0.0,
    this.soilPh = 7.0,
    this.waterPh = 7.0,
  });

  factory SensorData.fromMap(Map<dynamic, dynamic> map) {
    // Dukung struktur nested ESP32 (/sensors/air, /sensors/soil, /sensors/water) atau flat
    final air = map['air'] is Map ? map['air'] as Map : null;
    final soil = map['soil'] is Map ? map['soil'] as Map : null;
    final water = map['water'] is Map ? map['water'] as Map : null;

    final tempVal = air != null ? air['temperature'] : map['temperature'];
    final humVal = air != null ? air['humidity'] : map['humidity'];
    final moistVal = soil != null ? (soil['moisture'] ?? soil['soil_moisture']) : map['soil_moisture'];
    final phVal = soil != null ? (soil['ph'] ?? soil['soil_ph']) : map['soil_ph'];
    final waterPhVal = water != null ? water['ph'] : map['water_ph'];

    return SensorData(
      temperature: _toDouble(tempVal),
      humidity: _toDouble(humVal),
      soilMoisture: _toDouble(moistVal),
      soilPh: _toDouble(phVal, fallback: 7.0),
      waterPh: _toDouble(waterPhVal, fallback: 7.0),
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
/// Firebase path: alive/actuators/
/// water_pump → bool (true = ON, false = OFF)
/// mist_pump  → bool (true = ON, false = OFF)
class ActuatorData {
  final bool waterPump;
  final bool mistPump;

  const ActuatorData({
    this.waterPump = false,
    this.mistPump = false,
  });

  factory ActuatorData.fromMap(Map<dynamic, dynamic> map) {
    return ActuatorData(
      waterPump: map['water_pump'] == true,
      mistPump: map['mist_pump'] == true,
    );
  }
}
