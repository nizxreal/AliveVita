import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_service.dart';
import 'loginscreen.dart';

class ProfilePage extends StatefulWidget {
  final FirebaseService? firebaseService;
  final VoidCallback? onApiKeyUpdated;

  const ProfilePage({
    super.key,
    this.firebaseService,
    this.onApiKeyUpdated,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  static const String _prefApiKey = 'gemini_api_key';
  static const String _prefModel = 'gemini_model';
  static const String _prefPlantName = 'plant_name';
  static const String _prefPlantSpecies = 'plant_species';

  final _apiKeyController = TextEditingController();
  final _plantNameController = TextEditingController(text: 'Lino Plant');
  final _plantSpeciesController = TextEditingController(text: 'Monstera Deliciosa');

  String _selectedModel = 'gemini-2.5-flash';
  final List<String> _models = [
    'gemini-2.5-flash',
    'gemini-2.5-flash-lite',
    'gemini-2.0-flash',
  ];

  bool _obscureApiKey = true;
  bool _isSaving = false;
  bool _masterAutoMode = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _initMasterListener();
  }

  void _initMasterListener() {
    widget.firebaseService?.masterStream.listen((isAuto) {
      if (mounted) {
        setState(() {
          _masterAutoMode = isAuto;
        });
      }
    });
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _apiKeyController.text = prefs.getString(_prefApiKey) ?? '';
      _selectedModel = prefs.getString(_prefModel) ?? 'gemini-2.5-flash';
      if (!_models.contains(_selectedModel)) {
        _selectedModel = 'gemini-2.5-flash';
      }
      _plantNameController.text = prefs.getString(_prefPlantName) ?? 'Lino Plant';
      _plantSpeciesController.text = prefs.getString(_prefPlantSpecies) ?? 'Monstera Deliciosa';
    });
  }

  Future<void> _savePreferences() async {
    setState(() => _isSaving = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefApiKey, _apiKeyController.text.trim());
    await prefs.setString(_prefModel, _selectedModel);
    await prefs.setString(_prefPlantName, _plantNameController.text.trim());
    await prefs.setString(_prefPlantSpecies, _plantSpeciesController.text.trim());

    widget.onApiKeyUpdated?.call();

    if (!mounted) return;
    setState(() => _isSaving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Pengaturan berhasil disimpan!'),
        backgroundColor: Color(0xFF7B1030),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDF7F5),
      appBar: AppBar(
        title: const Text('Profile & Settings'),
        backgroundColor: const Color(0xFF7B1030),
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // USER CARD
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 2,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: Color(0xFF7B1030),
                      child: Icon(Icons.person, color: Colors.white, size: 36),
                    ),
                    SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ALIVE Plant Owner',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Administrator • Connected',
                          style: TextStyle(fontSize: 13, color: Colors.grey),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // MASTER CONTROL (AUTO / MANUAL)
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.tune, color: Color(0xFF7B1030)),
                        SizedBox(width: 8),
                        Text(
                          'Master Control (/master)',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _masterAutoMode
                          ? 'Mode: AUTO (ESP32 menyiram otomatis berdasarkan batas normal sensor).'
                          : 'Mode: MANUAL (Kontrol aktuator melalui jadwal atau tombol manual).',
                      style: TextStyle(
                        fontSize: 13,
                        color: _masterAutoMode ? const Color(0xFF7B1030) : Colors.orange.shade800,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        _masterAutoMode ? 'Mode Otomatis Aktif' : 'Mode Manual Aktif',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: const Text('Sinkron dengan tampilan RPi & ESP32'),
                      value: _masterAutoMode,
                      activeThumbColor: const Color(0xFF7B1030),
                      onChanged: (val) async {
                        setState(() => _masterAutoMode = val);
                        if (widget.firebaseService != null) {
                          await widget.firebaseService!.setMaster(val);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // PLANT PROFILE
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.eco, color: Color(0xFF7B1030)),
                        SizedBox(width: 8),
                        Text(
                          'Plant Profile',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _plantNameController,
                      decoration: const InputDecoration(
                        labelText: 'Nama Tanaman',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.label_outline),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _plantSpeciesController,
                      decoration: const InputDecoration(
                        labelText: 'Jenis Tanaman',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.grass),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // GEMINI API KEY SETTINGS
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.smart_toy, color: Color(0xFF7B1030)),
                        SizedBox(width: 8),
                        Text(
                          'AI Chat Config (Gemini API)',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Masukkan Google Gemini API Key agar fitur AI Chat dan Voice Assistant aktif.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedModel,
                      decoration: const InputDecoration(
                        labelText: 'Model Gemini AI',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.psychology),
                      ),
                      items: _models.map((m) {
                        return DropdownMenuItem(
                          value: m,
                          child: Text(m, style: const TextStyle(fontSize: 14)),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedModel = val);
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _apiKeyController,
                      obscureText: _obscureApiKey,
                      decoration: InputDecoration(
                        labelText: 'Gemini API Key',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.key),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureApiKey ? Icons.visibility_off : Icons.visibility,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscureApiKey = !_obscureApiKey;
                            });
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // SAVE BUTTON
            ElevatedButton.icon(
              onPressed: _isSaving ? null : _savePreferences,
              icon: const Icon(Icons.save),
              label: Text(_isSaving ? 'Menyimpan...' : 'Simpan Pengaturan'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7B1030),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // LOGOUT BUTTON
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              },
              icon: const Icon(Icons.logout, color: Colors.red),
              label: const Text('Logout', style: TextStyle(color: Colors.red)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.red),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
