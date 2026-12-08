import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_service.dart';

class ScheduleItem {
  final String id;
  final String name;
  final String time; // e.g. '07:00'
  final String target; // 'Water Pump' or 'Mist Pump'
  final int durationSeconds;
  final String frequency; // 'Setiap Hari', '2x Sehari', '3x Sehari', '2 Hari Sekali'
  bool isEnabled;

  ScheduleItem({
    required this.id,
    required this.name,
    required this.time,
    required this.target,
    this.durationSeconds = 10,
    this.frequency = 'Setiap Hari',
    this.isEnabled = true,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'time': time,
      'target': target,
      'durationSeconds': durationSeconds,
      'frequency': frequency,
      'isEnabled': isEnabled,
    };
  }

  factory ScheduleItem.fromMap(Map<String, dynamic> map) {
    return ScheduleItem(
      id: map['id'] ?? '',
      name: map['name'] ?? 'Jadwal Siram',
      time: map['time'] ?? '07:00',
      target: map['target'] ?? 'Water Pump',
      durationSeconds: map['durationSeconds'] ?? 10,
      frequency: map['frequency'] ?? 'Setiap Hari',
      isEnabled: map['isEnabled'] ?? true,
    );
  }

  static const String prefScheduleKey = 'alive_plant_schedules';

  static Future<void> addScheduleDirect(ScheduleItem item) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(prefScheduleKey) ?? [];
    raw.insert(0, jsonEncode(item.toMap()));
    await prefs.setStringList(prefScheduleKey, raw);
    try {
      await FirebaseService().saveSchedule(item.toMap());
    } catch (_) {}
  }
}

class SchedulePage extends StatefulWidget {
  final FirebaseService firebaseService;
  final bool waterPumpActive;
  final bool mistPumpActive;
  final bool fillValveActive;
  final String drainCmd;
  final String drainState;

  const SchedulePage({
    super.key,
    required this.firebaseService,
    required this.waterPumpActive,
    required this.mistPumpActive,
    this.fillValveActive = false,
    this.drainCmd = 'stop',
    this.drainState = 'unknown',
  });

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  final List<ScheduleItem> _schedules = [];
  bool _isLoading = true;
  StreamSubscription<List<Map<String, dynamic>>>? _scheduleSub;

  @override
  void initState() {
    super.initState();
    _loadSchedules();
    _scheduleSub = widget.firebaseService.schedulesStream.listen((items) {
      if (!mounted || items.isEmpty) return;
      final loaded = items.map(ScheduleItem.fromMap).toList()
        ..sort((a, b) => a.time.compareTo(b.time));
      setState(() {
        _schedules
          ..clear()
          ..addAll(loaded);
        _isLoading = false;
      });
      _saveSchedulesLocal();
    });
  }

  @override
  void dispose() {
    _scheduleSub?.cancel();
    super.dispose();
  }

  Future<void> _loadSchedules() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(ScheduleItem.prefScheduleKey);
    if (raw != null) {
      _schedules.clear();
      for (final item in raw) {
        try {
          final map = jsonDecode(item) as Map<String, dynamic>;
          _schedules.add(ScheduleItem.fromMap(map));
        } catch (_) {}
      }
    } else {
      // Default sample schedules
      _schedules.addAll([
        ScheduleItem(
          id: '1',
          name: 'Penyiraman Rutin Pagi',
          time: '07:00',
          target: 'Water Pump',
          durationSeconds: 15,
          frequency: 'Setiap Hari',
          isEnabled: true,
        ),
        ScheduleItem(
          id: '2',
          name: 'Kabut Sejuk Siang',
          time: '12:30',
          target: 'Mist Pump',
          durationSeconds: 10,
          frequency: 'Setiap Hari',
          isEnabled: true,
        ),
        ScheduleItem(
          id: '3',
          name: 'Penyiraman Sore',
          time: '17:00',
          target: 'Water Pump',
          durationSeconds: 15,
          frequency: 'Setiap Hari',
          isEnabled: true,
        ),
      ]);
      await _saveSchedulesLocal();
      for (final s in _schedules) {
        widget.firebaseService.saveSchedule(s.toMap()).catchError((_) {});
      }
    }
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _saveSchedulesLocal() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = _schedules.map((s) => jsonEncode(s.toMap())).toList();
    await prefs.setStringList(ScheduleItem.prefScheduleKey, raw);
  }

  void _showAddScheduleDialog() {
    final nameController = TextEditingController(text: 'Penyiraman Otomatis');
    String selectedTime = '08:00';
    String selectedTarget = 'Water Pump';
    int duration = 10;
    String selectedFreq = 'Setiap Hari';

    final freqList = ['Setiap Hari', '2x Sehari', '3x Sehari', '2 Hari Sekali', 'Mingguan'];

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.alarm_add, color: Color(0xFF7B1030)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tambah Jadwal Pompa',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Nama Jadwal',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(color: Colors.grey.shade400),
                      ),
                      leading: const Icon(Icons.access_time, color: Color(0xFF7B1030)),
                      title: const Text('Waktu Aktif'),
                      trailing: Text(
                        selectedTime,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      onTap: () async {
                        final now = TimeOfDay.now();
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: now,
                        );
                        if (picked != null) {
                          final hour = picked.hour.toString().padLeft(2, '0');
                          final minute = picked.minute.toString().padLeft(2, '0');
                          setModalState(() {
                            selectedTime = '$hour:$minute';
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedTarget,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Target Pompa',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Water Pump', child: Text('Water Pump (Air)', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Mist Pump', child: Text('Mist Pump (Kabut)', overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => selectedTarget = val);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedFreq,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Frekuensi Penyiraman',
                        border: OutlineInputBorder(),
                      ),
                      items: freqList.map((f) {
                        return DropdownMenuItem(value: f, child: Text(f, overflow: TextOverflow.ellipsis));
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => selectedFreq = val);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Text('Durasi Pompa:'),
                        const Spacer(),
                        Text(
                          '$duration detik',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF7B1030)),
                        ),
                      ],
                    ),
                    Slider(
                      value: duration.toDouble(),
                      min: 5,
                      max: 60,
                      divisions: 11,
                      activeColor: const Color(0xFF7B1030),
                      label: '$duration s',
                      onChanged: (val) {
                        setModalState(() => duration = val.round());
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7B1030),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    final item = ScheduleItem(
                      id: DateTime.now().millisecondsSinceEpoch.toString(),
                      name: nameController.text.trim().isEmpty
                          ? 'Penyiraman Otomatis'
                          : nameController.text.trim(),
                      time: selectedTime,
                      target: selectedTarget,
                      durationSeconds: duration,
                      frequency: selectedFreq,
                      isEnabled: true,
                    );
                    setState(() {
                      _schedules.insert(0, item);
                    });
                    _saveSchedulesLocal();
                    widget.firebaseService.saveSchedule(item.toMap()).catchError((_) {});
                    Navigator.pop(ctx);
                  },
                  child: const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _deleteSchedule(int index) {
    final removed = _schedules[index];
    setState(() {
      _schedules.removeAt(index);
    });
    _saveSchedulesLocal();
    widget.firebaseService.deleteSchedule(removed.id).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDF7F5),
      appBar: AppBar(
        title: const Text('Pump Control & Schedule'),
        backgroundColor: const Color(0xFF7B1030),
        foregroundColor: Colors.white,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Tambah Jadwal',
            onPressed: _showAddScheduleDialog,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // MANUAL PUMP CONTROLS
                  const Text(
                    'Manual Pump Controls',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF7B1030),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Aktifkan pompa secara instan atau pantau status real-time.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildPumpControlCard(
                          title: 'Water Pump',
                          subtitle: 'GPIO 18',
                          isActive: widget.waterPumpActive,
                          icon: Icons.water,
                          color: Color(0xFF7B1030),
                          onToggle: (val) {
                            widget.firebaseService.setWaterPump(val);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildPumpControlCard(
                          title: 'Mist Pump',
                          subtitle: 'GPIO 19',
                          isActive: widget.mistPumpActive,
                          icon: Icons.air,
                          color: const Color(0xFFD4A855),
                          onToggle: (val) {
                            widget.firebaseService.setMistPump(val);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // TODO(firebase-path): Aktuator baru ESP2 (Solenoid Isi Air & Drainase)
                  _buildPumpControlCard(
                    title: 'Solenoid Isi Air',
                    subtitle: 'GPIO 17 • Manual Only (Path: /sips/actuators/fill_valve)',
                    isActive: widget.fillValveActive,
                    icon: Icons.water_drop_outlined,
                    color: const Color(0xFF1E88E5),
                    onToggle: (val) {
                      widget.firebaseService.setFillValve(val);
                    },
                  ),
                  const SizedBox(height: 12),
                  _buildDrainControlCard(),

                  const SizedBox(height: 28),

                  // AUTOMATED SCHEDULE SECTION
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Jadwal Penyiraman Otomatis',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF7B1030),
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Otomatisasi via ESP32 / Timer',
                              style: TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Tambah'),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF7B1030),
                        ),
                        onPressed: _showAddScheduleDialog,
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  if (_schedules.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.alarm_off, size: 48, color: Colors.grey),
                          SizedBox(height: 8),
                          Text(
                            'Belum ada jadwal penyiraman.',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Tekan tombol + Tambah atau minta AI Chatbot untuk menjadwalkan!',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _schedules.length,
                      itemBuilder: (context, index) {
                        final item = _schedules[index];
                        final isWater = item.target == 'Water Pump';
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: item.isEnabled
                                  ? const Color(0xFFD4A855).withValues(alpha: 0.3)
                                  : Colors.grey.shade300,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: item.isEnabled
                                      ? const Color(0xFF7B1030)
                                      : Colors.grey.shade400,
                                  radius: 22,
                                  child: Icon(
                                    isWater ? Icons.water : Icons.air,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: item.isEnabled
                                              ? const Color(0xFF7B1030)
                                              : Colors.grey.shade600,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.access_time,
                                                size: 14,
                                                color: Colors.grey.shade600,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                '${item.time} WIB',
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF7B1030).withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '${item.durationSeconds}s • ${item.frequency}',
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF7B1030),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: item.isEnabled,
                                  activeThumbColor: const Color(0xFF7B1030),
                                  onChanged: (val) {
                                    setState(() {
                                      item.isEnabled = val;
                                    });
                                    _saveSchedulesLocal();
                                    widget.firebaseService.saveSchedule(item.toMap()).catchError((_) {});
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.grey, size: 20),
                                  onPressed: () => _deleteSchedule(index),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
    );
  }

  Widget _buildPumpControlCard({
    required String title,
    required String subtitle,
    required bool isActive,
    required IconData icon,
    required Color color,
    required ValueChanged<bool> onToggle,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isActive ? color : Colors.grey.shade300,
          width: isActive ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isActive ? color.withValues(alpha: 0.18) : Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              CircleAvatar(
                backgroundColor: isActive ? color : Colors.grey.shade200,
                child: Icon(icon, color: isActive ? Colors.white : Colors.grey),
              ),
              Switch(
                value: isActive,
                activeThumbColor: color,
                onChanged: onToggle,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Color(0xFF7B1030),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            isActive ? 'AKTIF (ON)' : 'MATI (OFF)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: isActive ? color : Colors.grey,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  // TODO(firebase-path): Kontrol manual Drainase ESP2 (/sips/actuators/drain_cmd & drain_state)
  Widget _buildDrainControlCard() {
    final cmdLower = widget.drainCmd.toLowerCase();
    final stateLower = widget.drainState.toLowerCase();
    final state = widget.drainState.toUpperCase();
    final bool isActive = cmdLower == 'open'
        ? true
        : cmdLower == 'close'
            ? false
            : (stateLower == 'open' || stateLower == 'opening');
    const activeColor = Color(0xFF2E7D32);
    final Color stateColor;
    switch (stateLower) {
      case 'open':
        stateColor = activeColor;
        break;
      case 'closed':
        stateColor = const Color(0xFF1E88E5);
        break;
      case 'opening':
      case 'closing':
        stateColor = const Color(0xFFFF9800);
        break;
      case 'error':
        stateColor = const Color(0xFFE53935);
        break;
      default:
        stateColor = Colors.grey;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isActive ? activeColor : Colors.grey.shade300,
          width: isActive ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isActive
                ? activeColor.withValues(alpha: 0.18)
                : Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor:
                          isActive ? activeColor : Colors.grey.shade200,
                      child: Icon(
                        Icons.sync_alt,
                        color: isActive ? Colors.white : Colors.grey,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Drainase Motor DC',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF7B1030),
                            ),
                          ),
                          Text(
                            'GPIO 5/21 • LS A:13 LS B:12',
                            style: TextStyle(fontSize: 10, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: stateColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      state,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: stateColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Switch(
                    value: isActive,
                    activeThumbColor: activeColor,
                    onChanged: (val) => widget.firebaseService
                        .setDrainCmd(val ? 'open' : 'close'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isActive ? 'AKTIF (BUKA / ON)' : 'MATI (TUTUP / OFF)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: isActive ? activeColor : Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}
