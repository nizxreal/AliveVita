import 'dart:convert';
import 'package:flutter/material.dart';
import 'gemini_service.dart';
import 'voice_service.dart';
import 'notes_page.dart';
import 'schedule_page.dart';

class ChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;

  ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
  });
}

class AIChatPage extends StatefulWidget {
  final GeminiService geminiService;
  final Map<String, dynamic> Function() getSensorContext;

  const AIChatPage({
    super.key,
    required this.geminiService,
    required this.getSensorContext,
  });

  @override
  State<AIChatPage> createState() => _AIChatPageState();
}

class _AIChatPageState extends State<AIChatPage> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final VoiceService _voiceService = VoiceService();

  final List<ChatMessage> _messages = [];
  bool _isAILoading = false;
  bool _autoSpeak = true;

  @override
  void initState() {
    super.initState();
    _voiceService.init(
      onSpeakingStart: () {
        if (mounted) setState(() {});
      },
      onSpeakingComplete: () {
        if (mounted) setState(() {});
      },
    );

    // Initial greeting
    _messages.add(
      ChatMessage(
        text: 'Halo! Saya tanaman pintarmu di ALIVE. Tanya saya seputar kelembapan, cuaca, pupuk, atau vitamin!',
        isUser: false,
        timestamp: DateTime.now(),
      ),
    );
  }

  @override
  void dispose() {
    _voiceService.dispose();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage([String? textToSend]) async {
    final text = textToSend ?? _inputController.text.trim();
    if (text.isEmpty) return;

    _inputController.clear();
    setState(() {
      _messages.add(ChatMessage(text: text, isUser: true, timestamp: DateTime.now()));
      _isAILoading = true;
    });
    _scrollToBottom();

    // Call Gemini with current sensor context
    final telemetry = widget.getSensorContext();
    final reply = await widget.geminiService.sendMessage(
      prompt: text,
      sensorContext: telemetry,
    );

    // Parse and execute automatic actions emitted by AI
    String cleanReply = reply;
    final List<String> actionConfirmations = [];

    // 1. Automatic Note Action
    final noteRegex = RegExp(r'\[ACTION_ADD_NOTE:\s*(\{.*?\})\s*\]', dotAll: true);
    for (final match in noteRegex.allMatches(reply)) {
      final jsonStr = match.group(1);
      if (jsonStr != null) {
        try {
          final data = jsonDecode(jsonStr) as Map<String, dynamic>;
          final note = PlantNote(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            title: data['title'] ?? 'Catatan Otomatis',
            content: data['content'] ?? '',
            category: data['category'] ?? 'General',
            date: DateTime.now(),
          );
          await NotesPage.addNoteDirect(note);
          actionConfirmations.add('Catatan "${note.title}" otomatis dicatat.');
        } catch (e) {
          debugPrint('Error parsing note action: $e');
        }
      }
    }
    cleanReply = cleanReply.replaceAll(noteRegex, '').trim();

    // 2. Automatic Schedule Action
    final scheduleRegex = RegExp(r'\[ACTION_ADD_SCHEDULE:\s*(\{.*?\})\s*\]', dotAll: true);
    for (final match in scheduleRegex.allMatches(reply)) {
      final jsonStr = match.group(1);
      if (jsonStr != null) {
        try {
          final data = jsonDecode(jsonStr) as Map<String, dynamic>;
          final schedule = ScheduleItem(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            name: data['name'] ?? 'Penyiraman Otomatis',
            time: data['time'] ?? '07:00',
            target: data['target'] ?? 'Water Pump',
            durationSeconds: data['durationSeconds'] ?? 15,
            frequency: data['frequency'] ?? 'Setiap Hari',
            isEnabled: true,
          );
          await ScheduleItem.addScheduleDirect(schedule);
          actionConfirmations.add('Jadwal "${schedule.name}" (${schedule.time}) otomatis ditambahkan.');
        } catch (e) {
          debugPrint('Error parsing schedule action: $e');
        }
      }
    }
    cleanReply = cleanReply.replaceAll(scheduleRegex, '').trim();

    if (!mounted) return;
    setState(() {
      _isAILoading = false;
      _messages.add(ChatMessage(text: cleanReply, isUser: false, timestamp: DateTime.now()));
    });
    _scrollToBottom();

    if (actionConfirmations.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(actionConfirmations.join('\n')),
          backgroundColor: const Color(0xFF7B1030),
          duration: const Duration(seconds: 4),
        ),
      );
    }

    // Read aloud clean text if autoSpeak enabled
    if (_autoSpeak) {
      _voiceService.speak(cleanReply);
    }
  }

  void _toggleListening() async {
    if (_voiceService.isListening) {
      await _voiceService.stopListening();
      setState(() {});
    } else {
      await _voiceService.startListening(
        onResult: (words) {
          setState(() {
            _inputController.text = words;
          });
        },
        onDone: () {
          setState(() {});
          if (_inputController.text.trim().isNotEmpty) {
            _sendMessage(_inputController.text.trim());
          }
        },
      );
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final isListening = _voiceService.isListening;
    final isSpeaking = _voiceService.isSpeaking;

    return Scaffold(
      backgroundColor: const Color(0xFFFDF7F5),
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.smart_toy, size: 22),
            SizedBox(width: 8),
            Text('ALIVE Plant AI Chat'),
          ],
        ),
        backgroundColor: const Color(0xFF7B1030),
        foregroundColor: Colors.white,
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(
              _autoSpeak ? Icons.volume_up : Icons.volume_off,
              color: _autoSpeak ? Colors.white : Colors.white60,
            ),
            tooltip: _autoSpeak ? 'Suara AI: Nyala' : 'Suara AI: Mati',
            onPressed: () {
              setState(() {
                _autoSpeak = !_autoSpeak;
                if (!_autoSpeak && isSpeaking) {
                  _voiceService.stopSpeaking();
                }
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reset Obrolan',
            onPressed: () {
              widget.geminiService.resetChat();
              setState(() {
                _messages.clear();
                _messages.add(
                  ChatMessage(
                    text: 'Obrolan telah direset. Mau tanya apa tentang kondisi tanaman dan cuaca hari ini?',
                    isUser: false,
                    timestamp: DateTime.now(),
                  ),
                );
              });
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // STATUS BANNER (if listening or speaking)
          if (isListening || isSpeaking)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: isListening
                  ? Colors.amber.shade100
                  : const Color(0xFF7B1030).withValues(alpha: 0.15),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isListening ? Icons.mic : Icons.volume_up,
                    color: isListening ? Colors.orange.shade800 : const Color(0xFF7B1030),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isListening
                        ? 'Mendengarkan suara Anda...'
                        : 'Tanaman sedang berbicara...',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: isListening ? Colors.orange.shade900 : const Color(0xFF7B1030),
                    ),
                  ),
                ],
              ),
            ),

          // CHAT LIST
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                return _buildMessageBubble(msg);
              },
            ),
          ),

          if (_isAILoading)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 14,
                    backgroundColor: Color(0xFF7B1030),
                    child: Icon(Icons.eco, size: 16, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Tanaman sedang berpikir...',
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),

          // INPUT BAR
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  offset: const Offset(0, -2),
                  blurRadius: 6,
                ),
              ],
            ),
            child: SafeArea(
              child: Row(
                children: [
                  // MIC BUTTON (STT)
                  CircleAvatar(
                    backgroundColor: isListening ? Colors.red : const Color(0xFFFDF7F5),
                    child: IconButton(
                      icon: Icon(
                        isListening ? Icons.mic : Icons.mic_none,
                        color: isListening ? Colors.white : const Color(0xFF7B1030),
                      ),
                      tooltip: 'Bicara dengan Tanaman',
                      onPressed: _toggleListening,
                    ),
                  ),
                  const SizedBox(width: 8),

                  // TEXT FIELD
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: isListening ? 'Mendengarkan...' : 'Tanya seputar tanaman & cuaca...',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        filled: true,
                        fillColor: const Color(0xFFFDF7F5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // SEND BUTTON
                  CircleAvatar(
                    backgroundColor: const Color(0xFF7B1030),
                    child: IconButton(
                      icon: const Icon(Icons.send, color: Colors.white, size: 18),
                      onPressed: () => _sendMessage(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessage msg) {
    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        decoration: BoxDecoration(
          color: msg.isUser ? const Color(0xFF7B1030) : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(msg.isUser ? 16 : 4),
            bottomRight: Radius.circular(msg.isUser ? 4 : 16),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  msg.isUser ? Icons.person : Icons.eco,
                  size: 14,
                  color: msg.isUser ? Colors.white70 : const Color(0xFF7B1030),
                ),
                const SizedBox(width: 6),
                Text(
                  msg.isUser ? 'Anda' : 'Tanaman ALIVE',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: msg.isUser ? Colors.white70 : const Color(0xFF7B1030),
                  ),
                ),
                const Spacer(),
                if (!msg.isUser)
                  GestureDetector(
                    onTap: () => _voiceService.speak(msg.text),
                    child: const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Icon(Icons.volume_up, size: 16, color: Color(0xFF7B1030)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              msg.text,
              style: TextStyle(
                fontSize: 14,
                color: msg.isUser ? Colors.white : const Color(0xFF7B1030),
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
