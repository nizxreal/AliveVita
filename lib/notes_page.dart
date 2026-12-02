import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PlantNote {
  final String id;
  final String title;
  final String content;
  final String category; // 'Watering', 'Fertilizer/Vitamin', 'Observation', 'General'
  final DateTime date;

  PlantNote({
    required this.id,
    required this.title,
    required this.content,
    required this.category,
    required this.date,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'category': category,
      'date': date.toIso8601String(),
    };
  }

  factory PlantNote.fromMap(Map<String, dynamic> map) {
    return PlantNote(
      id: map['id'] ?? '',
      title: map['title'] ?? '',
      content: map['content'] ?? '',
      category: map['category'] ?? 'General',
      date: DateTime.tryParse(map['date'] ?? '') ?? DateTime.now(),
    );
  }
  static const String prefNotesKey = 'alive_plant_notes';

  static Future<void> addNoteDirect(PlantNote note) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(prefNotesKey) ?? [];
    raw.insert(0, jsonEncode(note.toMap()));
    await prefs.setStringList(prefNotesKey, raw);
  }
}

class NotesPage extends StatefulWidget {
  const NotesPage({super.key});

  static Future<void> addNoteDirect(PlantNote note) => PlantNote.addNoteDirect(note);

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  static const String prefNotesKey = PlantNote.prefNotesKey;

  final List<PlantNote> _notes = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadNotes();
  }

  Future<void> _loadNotes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(prefNotesKey);
    if (raw != null) {
      _notes.clear();
      for (final item in raw) {
        try {
          final map = jsonDecode(item) as Map<String, dynamic>;
          _notes.add(PlantNote.fromMap(map));
        } catch (_) {}
      }
    } else {
      // Default initial note
      _notes.add(
        PlantNote(
          id: '1',
          title: 'Catatan Pertama ALIVE',
          content: 'Pantau kelembapan tanah rutin di atas 50%. Beri vitamin B1 tanaman setiap 2 minggu.',
          category: 'Fertilizer/Vitamin',
          date: DateTime.now(),
        ),
      );
      _saveNotes();
    }
    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _saveNotes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = _notes.map((n) => jsonEncode(n.toMap())).toList();
    await prefs.setStringList(prefNotesKey, raw);
  }

  void _addOrEditNote([PlantNote? existing]) {
    final titleController = TextEditingController(text: existing?.title ?? '');
    final contentController = TextEditingController(text: existing?.content ?? '');
    String selectedCategory = existing?.category ?? 'General';
    final categories = ['Watering', 'Fertilizer/Vitamin', 'Observation', 'General'];

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Text(existing == null ? 'Tambah Catatan Baru' : 'Edit Catatan'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(
                        labelText: 'Judul',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: const InputDecoration(
                        labelText: 'Kategori',
                        border: OutlineInputBorder(),
                      ),
                      items: categories.map((cat) {
                        return DropdownMenuItem(value: cat, child: Text(cat));
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => selectedCategory = val);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: contentController,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Isi Catatan',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7B1030),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    if (titleController.text.trim().isEmpty) return;
                    setState(() {
                      if (existing != null) {
                        final idx = _notes.indexWhere((n) => n.id == existing.id);
                        if (idx != -1) {
                          _notes[idx] = PlantNote(
                            id: existing.id,
                            title: titleController.text.trim(),
                            content: contentController.text.trim(),
                            category: selectedCategory,
                            date: DateTime.now(),
                          );
                        }
                      } else {
                        _notes.insert(
                          0,
                          PlantNote(
                            id: DateTime.now().millisecondsSinceEpoch.toString(),
                            title: titleController.text.trim(),
                            content: contentController.text.trim(),
                            category: selectedCategory,
                            date: DateTime.now(),
                          ),
                        );
                      }
                    });
                    _saveNotes();
                    Navigator.pop(context);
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

  void _deleteNote(String id) {
    setState(() {
      _notes.removeWhere((n) => n.id == id);
    });
    _saveNotes();
  }

  IconData _getCategoryIcon(String cat) {
    switch (cat) {
      case 'Watering':
        return Icons.water_drop;
      case 'Fertilizer/Vitamin':
        return Icons.medication;
      case 'Observation':
        return Icons.remove_red_eye;
      default:
        return Icons.notes;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDF7F5),
      appBar: AppBar(
        title: const Text('Plant Care Notes'),
        backgroundColor: const Color(0xFF7B1030),
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF7B1030),
        foregroundColor: Colors.white,
        onPressed: () => _addOrEditNote(),
        child: const Icon(Icons.add),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _notes.isEmpty
              ? const Center(
                  child: Text(
                    'Belum ada catatan tanaman.\nTekan + untuk menambah.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _notes.length,
                  itemBuilder: (context, index) {
                    final note = _notes[index];
                    return Card(
                      elevation: 2,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: const Color(0xFF7B1030).withValues(alpha: 0.15),
                                  child: Icon(
                                    _getCategoryIcon(note.category),
                                    color: const Color(0xFF7B1030),
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        note.title,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      Text(
                                        '${note.category} • ${note.date.day}/${note.date.month}/${note.date.year}',
                                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit, size: 20, color: Colors.blueGrey),
                                  onPressed: () => _addOrEditNote(note),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
                                  onPressed: () => _deleteNote(note.id),
                                ),
                              ],
                            ),
                            if (note.content.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                note.content,
                                style: const TextStyle(fontSize: 14, color: Color(0xFF2B3A26)),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
