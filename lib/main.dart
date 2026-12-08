import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'loginscreen.dart';
import 'loadingscreen.dart';
import 'firebase_service.dart';
import 'gemini_service.dart';
import 'ai_chat_page.dart';
import 'schedule_page.dart';
import 'notes_page.dart';
import 'profile_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ALIVE Plant System',
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: mq.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.1),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF7B1030), // Maroon
          primary: const Color(0xFF7B1030),
        ),
        useMaterial3: true,
      ),
      home: const LoginScreen(),
    );
  }
}

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  late final FirebaseService _firebaseService;
  late final GeminiService _geminiService;

  int _currentIndex = 0;

  // Sensor data from Firebase (live stream)
  double soilMoisture = 0.0;   // % from soil sensor
  double temperature = 0.0;    // °C from DHT22
  double airHumidity = 0.0;    // % from DHT22
  double soilPh = 7.0;         // pH from soil sensor
  double waterPh = 7.0;        // pH from water sensor (PO GPIO 34 -> /sips/sensors/water/ph)
  // TODO(firebase-path): Nilai random sementara sampai ESP1 mengirim /sips/sensors/light/intensity
  double lightIntensity = (1200 + Random().nextInt(1800)).toDouble();
  bool isLightSimulated = true;

  // Actuator states from Firebase
  bool waterPumpReady = false;
  bool mistPumpReady = false;
  bool fillValveReady = false;
  String drainCmd = 'stop';
  String drainState = 'unknown';

  // Connection status
  bool _isConnected = false;
  bool _initialWaitDone = false;
  bool _streamConnected = false;
  Timer? _restFallbackTimer;

  @override
  void initState() {
    super.initState();
    _firebaseService = FirebaseService();
    _geminiService = GeminiService();
    _geminiService.init();

    _fetchRestSnapshot();
    _restFallbackTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_streamConnected) {
        _restFallbackTimer?.cancel();
        return;
      }
      _fetchRestSnapshot();
    });

    Future.delayed(const Duration(seconds: 4), () {
      if (!mounted || _isConnected) return;
      setState(() => _initialWaitDone = true);
    });

    // Listen to sensor data stream from Firebase
    _firebaseService.sensorStream.listen((data) {
      if (!mounted) return;
      _streamConnected = true;
      _restFallbackTimer?.cancel();
      setState(() {
        temperature = data.temperature;
        airHumidity = data.humidity;
        soilMoisture = data.soilMoisture;
        soilPh = data.soilPh;
        waterPh = data.waterPh;
        lightIntensity = data.lightIntensity;
        isLightSimulated = data.isLightSimulated;
        _isConnected = true;
      });
    }, onError: (e) {
      debugPrint('Sensor stream error: $e');
    });

    // Listen to actuator data stream from Firebase
    _firebaseService.actuatorStream.listen((data) {
      if (!mounted) return;
      setState(() {
        waterPumpReady = data.waterPump;
        mistPumpReady = data.mistPump;
        fillValveReady = data.fillValve;
        drainCmd = data.drainCmd;
        drainState = data.drainState;
      });
    }, onError: (e) {
      debugPrint('Actuator stream error: $e');
    });
  }

  Future<void> _fetchRestSnapshot() async {
    final snap = await _firebaseService.fetchSnapshotRest();
    if (!mounted || snap == null) return;
    setState(() {
      temperature = snap.sensors.temperature;
      airHumidity = snap.sensors.humidity;
      soilMoisture = snap.sensors.soilMoisture;
      soilPh = snap.sensors.soilPh;
      waterPh = snap.sensors.waterPh;
      lightIntensity = snap.sensors.lightIntensity;
      isLightSimulated = snap.sensors.isLightSimulated;
      waterPumpReady = snap.actuators.waterPump;
      mistPumpReady = snap.actuators.mistPump;
      fillValveReady = snap.actuators.fillValve;
      drainCmd = snap.actuators.drainCmd;
      drainState = snap.actuators.drainState;
      _isConnected = true;
    });
  }

  @override
  void dispose() {
    _restFallbackTimer?.cancel();
    super.dispose();
  }

  Map<String, dynamic> _getSensorContext() {
    return {
      'soilMoisture': soilMoisture.toStringAsFixed(1),
      'temperature': temperature.toStringAsFixed(1),
      'humidity': airHumidity.toStringAsFixed(1),
      'soilPh': soilPh.toStringAsFixed(1),
      'waterPh': waterPh.toStringAsFixed(1),
      'lightIntensity': lightIntensity.toStringAsFixed(0),
    };
  }

  // Helper method to evaluate expression mood state based on plantValue percentage
  PlantMood _getPlantMood(double val) {
    if (val > 70.0) {
      return PlantMood.happy;
    } else if (val >= 30.0) {
      return PlantMood.crying;
    } else {
      return PlantMood.angry;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isConnected && !_initialWaitDone) {
      return const LoadingScreen();
    }

    final mood = _getPlantMood(soilMoisture);

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          _buildDashboardScaffold(mood),
          AIChatPage(
            geminiService: _geminiService,
            getSensorContext: _getSensorContext,
          ),
          SchedulePage(
            firebaseService: _firebaseService,
            waterPumpActive: waterPumpReady,
            mistPumpActive: mistPumpReady,
            fillValveActive: fillValveReady,
            drainCmd: drainCmd,
            drainState: drainState,
          ),
          const NotesPage(),
          ProfilePage(
            firebaseService: _firebaseService,
            onApiKeyUpdated: () {
              _geminiService.init();
            },
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFF7B1030).withValues(alpha: 0.2),
        onDestinationSelected: (idx) {
          setState(() => _currentIndex = idx);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard, color: Color(0xFF7B1030)),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.smart_toy_outlined),
            selectedIcon: Icon(Icons.smart_toy, color: Color(0xFF7B1030)),
            label: 'AI Chat',
          ),
          NavigationDestination(
            icon: Icon(Icons.alarm_outlined),
            selectedIcon: Icon(Icons.alarm, color: Color(0xFF7B1030)),
            label: 'Schedule',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_note_outlined),
            selectedIcon: Icon(Icons.event_note, color: Color(0xFF7B1030)),
            label: 'Notes',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: Color(0xFF7B1030)),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardScaffold(PlantMood mood) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDF7F5),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF7B1030),
        foregroundColor: Colors.white,
        centerTitle: true,
        title: const Column(
          children: [
            Text(
              'ALIVE',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
                letterSpacing: 2,
              ),
            ),
            Text(
              'Aquaponics Life Intelligence & Vegetation Expression',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w300),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: 'Simulate Sensor Value',
            onPressed: () {
              _showSimulationBottomSheet(context);
            },
          ),

        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. TOP INTERACTIVE PLANT EXPRESSION
            _buildExpressionCard(mood),

            const SizedBox(height: 16),

            // 2. QUICK AI CHAT BANNER
            _buildAIChatQuickCard(),

            const SizedBox(height: 16),

            // 3. MAIN SENSOR METER / GAUGE
            _buildMainMeterCard(mood),

            const SizedBox(height: 24),

            // SECTION TITLE FOR PARAMETERS
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Sensor Parameters',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF7B1030),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _isConnected
                        ? const Color(0xFF7B1030).withValues(alpha: 0.12)
                        : Colors.red.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 4,
                        backgroundColor: _isConnected
                            ? const Color(0xFF7B1030)
                            : Colors.red,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _isConnected ? 'Firebase Live' : 'Connecting...',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _isConnected
                              ? const Color(0xFF2E6B12)
                              : Colors.red,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // 4. SENSOR PARAMETERS GRID (4 SENSORS)
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.35,
              children: [
                _buildSensorCard(
                  title: 'Soil Moisture',
                  value: '${soilMoisture.toStringAsFixed(0)}%',
                  icon: Icons.water_drop,
                  color: const Color(0xFF2196F3),
                  status: soilMoisture > 70
                      ? 'Optimal'
                      : (soilMoisture >= 30 ? 'Low' : 'Critical'),
                ),
                _buildSensorCard(
                  title: 'Temperature',
                  value: '${temperature.toStringAsFixed(1)} °C',
                  icon: Icons.thermostat,
                  color: const Color(0xFFFF5722),
                  status: temperature > 35
                      ? 'Hot'
                      : (temperature < 15 ? 'Cold' : 'Normal'),
                ),
                _buildSensorCard(
                  title: 'Air Humidity',
                  value: '${airHumidity.toStringAsFixed(0)}%',
                  icon: Icons.cloud_queue,
                  color: const Color(0xFF00BCD4),
                  status: airHumidity > 70
                      ? 'High'
                      : (airHumidity < 30 ? 'Low' : 'Good'),
                ),
                _buildSensorCard(
                  title: 'Soil pH',
                  value: soilPh.toStringAsFixed(1),
                  icon: Icons.science,
                  color: const Color(0xFF9C27B0),
                  status: soilPh >= 6.0 && soilPh <= 7.5
                      ? 'Balanced'
                      : (soilPh < 6.0 ? 'Acidic' : 'Alkaline'),
                ),
                _buildSensorCard(
                  title: 'Water pH',
                  value: waterPh.toStringAsFixed(1),
                  icon: Icons.water_damage_outlined,
                  color: const Color(0xFF009688),
                  status: waterPh >= 6.0 && waterPh <= 7.5
                      ? 'Balanced'
                      : (waterPh < 6.0 ? 'Acidic' : 'Alkaline'),
                ),
                // TODO(firebase-path): ESP1 LDR GPIO 32 -> /sips/sensors/light/intensity
                _buildSensorCard(
                  title: isLightSimulated ? 'Cahaya LDR (Sim)' : 'Cahaya (LDR)',
                  value: '${lightIntensity.toStringAsFixed(0)} lx',
                  icon: Icons.wb_sunny_outlined,
                  color: const Color(0xFFFFB300),
                  status: lightIntensity >= 2000
                      ? 'Terang'
                      : (lightIntensity >= 800 ? 'Cukup' : 'Redup'),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // PUMP & SCHEDULE QUICK BANNER (PUMPS MOVED TO SCHEDULE MENU)
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              color: Colors.white,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  setState(() => _currentIndex = 2);
                },
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF7B1030).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.alarm, color: Color(0xFF7B1030), size: 26),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Kontrol Pompa & Jadwal',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF7B1030),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Water: ${waterPumpReady ? "ON" : "OFF"} • Mist: ${mistPumpReady ? "ON" : "OFF"} • Isi: ${fillValveReady ? "ON" : "OFF"} • Drain: ${drainState.toUpperCase()}',
                              style: TextStyle(
                                fontSize: 12,
                                color: (waterPumpReady || mistPumpReady || fillValveReady)
                                    ? const Color(0xFF7B1030)
                                    : Colors.grey.shade600,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildAIChatQuickCard() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: const Color(0xFFE8F5E9),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          setState(() => _currentIndex = 1);
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF7B1030),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.smart_toy, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'AI Plant Assistant',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E3A10),
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(Icons.mic, size: 16, color: Color(0xFF7B1030)),
                      ],
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Tanya cuaca, vitamin & bicara ke tanaman',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF7B1030),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios, size: 16, color: Color(0xFF7B1030)),
            ],
          ),
        ),
      ),
    );
  }

  // Widget to display top interactive plant mood expression
  Widget _buildExpressionCard(PlantMood mood) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            mood.backgroundColor.withValues(alpha: 0.9),
            mood.backgroundColor,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: mood.backgroundColor.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Expression Face Avatar
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 400),
            transitionBuilder: (child, animation) =>
                ScaleTransition(scale: animation, child: child),
            child: Container(
              key: ValueKey<PlantMood>(mood),
              width: 100,
              height: 100,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  mood.emoji,
                  style: const TextStyle(fontSize: 54),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            mood.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            mood.subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }

  // Widget for central Sensor Percentage Meter / Gauge
  Widget _buildMainMeterCard(PlantMood mood) {
    return Card(
      elevation: 3,
      shadowColor: Colors.black12,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            const Text(
              'Primary Sensor Meter',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF2C3E50),
              ),
            ),
            const SizedBox(height: 16),
            Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 160,
                  height: 160,
                  child: CircularProgressIndicator(
                    value: soilMoisture / 100.0,
                    strokeWidth: 16,
                    backgroundColor: Colors.grey.shade200,
                    valueColor: AlwaysStoppedAnimation<Color>(mood.accentColor),
                    strokeCap: StrokeCap.round,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${soilMoisture.toStringAsFixed(0)}%',
                      style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w900,
                        color: mood.accentColor,
                      ),
                    ),
                    const Text(
                      'Moisture Level',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildMeterLegend('< 30% Angry', const Color(0xFFE53935)),
                _buildMeterLegend('30-70% Crying', const Color(0xFFFF9800)),
                _buildMeterLegend('> 70% Happy', const Color(0xFF4CAF50)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMeterLegend(String label, Color color) {
    return Row(
      children: [
        CircleAvatar(radius: 5, backgroundColor: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Colors.grey),
        ),
      ],
    );
  }

  // Individual Sensor Parameter Card
  Widget _buildSensorCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required String status,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2C3E50),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }


  // Interactive Bottom Sheet to simulate changing values in template mode
  void _showSimulationBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Simulate Firebase Sensor Value',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Adjust the slider to test plant mood (>70% Happy, 30%-70% Crying, <30% Angry)',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text(
                        '${soilMoisture.toStringAsFixed(0)}%',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: soilMoisture.clamp(0, 100),
                          min: 0,
                          max: 100,
                          divisions: 100,
                          activeColor: const Color(0xFF4FA524),
                          label: '${soilMoisture.toStringAsFixed(0)}%',
                          onChanged: (val) {
                            setModalState(() {
                              soilMoisture = val;
                            });
                            setState(() {
                              soilMoisture = val;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF7B1030),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 45),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Apply Sensor Value'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

// Plant Mood Model Class
enum PlantMood {
  happy(
    emoji: '😁',
    title: 'Plant is Happy!',
    subtitle: 'Optimal moisture & conditions (> 70%)',
    backgroundColor: Color(0xFF4CAF50),
    accentColor: Color(0xFF2E7D32),
  ),
  crying(
    emoji: '😢',
    title: 'Plant is Crying...',
    subtitle: 'Needs water soon (30% - 70%)',
    backgroundColor: Color(0xFFFF9800),
    accentColor: Color(0xFFE65100),
  ),
  angry(
    emoji: '😡',
    title: 'Plant is Angry!',
    subtitle: 'Critical! Soil is too dry (< 30%)',
    backgroundColor: Color(0xFFE53935),
    accentColor: Color(0xFFC62828),
  );

  final String emoji;
  final String title;
  final String subtitle;
  final Color backgroundColor;
  final Color accentColor;

  const PlantMood({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.backgroundColor,
    required this.accentColor,
  });
}
