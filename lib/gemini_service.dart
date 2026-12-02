import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';

class GeminiService {
  static const String _defaultApiKey = ''; // User can set in Profile / Settings
  static const String _prefApiKey = 'gemini_api_key';
  static const String _prefModel = 'gemini_model';
  static const String defaultModel = 'gemini-2.5-flash';

  static const List<String> availableModels = [
    'gemini-2.5-flash',
    'gemini-2.5-flash-lite',
    'gemini-2.0-flash',
  ];

  static const String _systemPrompt = '''
You are "ALIVE Plant AI", a smart and friendly plant companion speaking on behalf of a monitored plant.
RULES:
1. ONLY discuss plants, botany, soil health, watering, plant vitamins, fertilizers, pests, and weather/climate impacts on plants.
2. If the user asks about ANYTHING ELSE (such as coding, math, general trivia, politics, sports, finance), politely refuse in one brief sentence and steer them back to plant care.
3. Keep answers concise, natural, and friendly (around 2 to 4 sentences) so that text-to-speech can speak smoothly and quickly without lag.
4. You may reference current sensor conditions if provided in context.
5. Respond in the same language the user uses (Indonesian or English).
6. AUTOMATIC ACTIONS:
- If the user asks to save a note, record care info, log an observation, or remember plant fertilizer/vitamin usage, provide a short friendly conversational answer and append this exact tag at the very end of your response:
  [ACTION_ADD_NOTE:{"title":"...","content":"...","category":"Watering"|"Fertilizer/Vitamin"|"Observation"|"General"}]
- If the user asks to schedule watering or misting (e.g. "siram 2x sehari", "jadwalkan siram jam 7 pagi dan 5 sore", "atur jadwal kabut siang"), provide a short friendly conversational answer and append this exact tag at the very end of your response:
  [ACTION_ADD_SCHEDULE:{"name":"...","time":"07:00","target":"Water Pump"|"Mist Pump","durationSeconds":15,"frequency":"Setiap Hari"|"2x Sehari"|"3x Sehari"|"2 Hari Sekali"|"Mingguan"}]
- You can append multiple action tags if multiple notes or schedules are requested.
''';

  GenerativeModel? _model;
  ChatSession? _chatSession;
  String? _currentKey;
  String _currentModel = defaultModel;

  String get currentModel => _currentModel;

  Future<void> init([String? customKey, String? customModel]) async {
    final prefs = await SharedPreferences.getInstance();
    final key = customKey ?? prefs.getString(_prefApiKey) ?? _defaultApiKey;
    final modelName = customModel ?? prefs.getString(_prefModel) ?? defaultModel;

    if (key.trim().isEmpty) {
      _model = null;
      _chatSession = null;
      _currentKey = null;
      return;
    }

    if (_currentKey == key && _currentModel == modelName && _chatSession != null) {
      return;
    }

    _currentKey = key.trim();
    _currentModel = modelName.trim();
    _model = GenerativeModel(
      model: _currentModel,
      apiKey: _currentKey!,
      systemInstruction: Content.system(_systemPrompt),
    );
    _chatSession = _model!.startChat();
  }

  bool get isConfigured => _model != null;

  Future<String> sendMessage({
    required String prompt,
    Map<String, dynamic>? sensorContext,
  }) async {
    if (_chatSession == null) {
      await init();
    }

    if (_chatSession == null) {
      return 'Gemini API key belum diatur. Silakan atur API key di tab Profile/Settings.';
    }

    String fullPrompt = prompt;
    if (sensorContext != null && sensorContext.isNotEmpty) {
      fullPrompt = '''
[Current Plant Sensor Telemetry:
- Soil Moisture: ${sensorContext['soilMoisture']}%
- Temperature: ${sensorContext['temperature']} °C
- Air Humidity: ${sensorContext['humidity']}%
- Soil pH: ${sensorContext['soilPh']}
- Water pH: ${sensorContext['waterPh'] ?? '7.0'}]

User question: $prompt
''';
    }

    try {
      final response = await _chatSession!.sendMessage(Content.text(fullPrompt));
      return response.text ?? 'Maaf, saya tidak dapat menjawab saat ini.';
    } catch (e) {
      // Auto fallback to gemini-2.5-flash if specified experimental model fails
      if (_currentModel != 'gemini-2.5-flash') {
        try {
          final fallbackModel = GenerativeModel(
            model: 'gemini-2.5-flash',
            apiKey: _currentKey!,
            systemInstruction: Content.system(_systemPrompt),
          );
          final fallbackChat = fallbackModel.startChat();
          final fallbackResp = await fallbackChat.sendMessage(Content.text(fullPrompt));
          return fallbackResp.text ?? 'Maaf, saya tidak dapat menjawab saat ini.';
        } catch (_) {}
      }
      return 'Error menghubungi AI ($e). Pastikan API key dan kuota Gemini aktif.';
    }
  }

  void resetChat() {
    if (_model != null) {
      _chatSession = _model!.startChat();
    }
  }
}
