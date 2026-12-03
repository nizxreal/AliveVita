import 'package:firebase_core/firebase_core.dart';

/// Firebase configuration for ALIVE Plant System.
///
/// HOW TO SET UP:
/// 1. Go to https://console.firebase.google.com/
/// 2. Create a new project (e.g. "ALIVE-PlantSystem")
/// 3. Add an Android app with package name: com.example.lino_plantsystem
/// 4. Download google-services.json and place it in android/app/
/// 5. In Firebase Console -> Realtime Database -> Create Database
/// 6. Set rules to allow read/write (for development):
///    {
///      "rules": {
///        ".read": true,
///        ".write": true
///      }
///    }
/// 7. Copy your Firebase project values below.
///
/// EXPECTED REALTIME DATABASE STRUCTURE (GLOBAL: Flutter + RPi + 2-ESP32):
/// {
///   "master": true,
///   "sips": {
///     "sensors": {
///       "air": { "temperature": 27.5, "humidity": 62.0 },
///       "soil": {
///         "moisture": 75.0, "temperature": 26.0, "ec": 420,
///         "ph": 6.5, "nitrogen": 30, "phosphorus": 20, "potassium": 25
///       },
///       "water": { "ph": 7.0, "level": 72.0 },
///       "light": { "intensity": 1850 }
///     },
///     "actuators": {
///       "water_pump": false,
///       "mist_pump": false,
///       "fill_valve": false,
///       "drain_cmd": "stop",
///       "drain_state": "unknown"
///     }
///   }
/// }

class FirebaseConfig {
  // =========================================================
  // OPTION A: Using google-services.json (RECOMMENDED)
  // =========================================================
  // Just place google-services.json in android/app/ and call:
  //   await Firebase.initializeApp();
  // The plugin reads config automatically.

  // =========================================================
  // OPTION B: Manual FirebaseOptions (if not using google-services.json)
  // =========================================================
  // Fill these from your Firebase Console -> Project Settings -> General
  static const FirebaseOptions androidOptions = FirebaseOptions(
    apiKey: 'YOUR_FIREBASE_API_KEY',                        // e.g. AIzaSyB...
    appId: '1:1062050108956:android:6e0cfa3beb87951fd971d9',                          // e.g. 1:123456789:android:abc123
    messagingSenderId: '1062050108956', // e.g. 123456789
    projectId: 'linoplantsys',        // e.g. sips-plantsystem
    databaseURL: 'https://linoplantsys-default-rtdb.asia-southeast1.firebasedatabase.app/',              // e.g. https://sips-plantsystem-default-rtdb.firebaseio.com
  );

  static const String databaseURL =
      'https://linoplantsys-default-rtdb.asia-southeast1.firebasedatabase.app/';

  /// Root path in Realtime Database where ALIVE data lives.
  static const String rootPath = 'sips';
  static const String sensorsPath = '$rootPath/sensors';
  static const String actuatorsPath = '$rootPath/actuators';
  static const String schedulesPath = '$rootPath/schedules';

  /// Path for Master control switch (true = Auto, false = Manual).
  /// Note: Root path `/master` is parallel to `/sips`.
  static const String masterPath = 'master';
}
