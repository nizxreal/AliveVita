import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

class VoiceService {
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _speechAvailable = false;
  bool _isListening = false;
  bool _isSpeaking = false;

  bool get isListening => _isListening;
  bool get isSpeaking => _isSpeaking;
  bool get speechAvailable => _speechAvailable;

  Future<void> init({
    VoidCallback? onSpeakingStart,
    VoidCallback? onSpeakingComplete,
  }) async {
    // Init STT
    try {
      _speechAvailable = await _speech.initialize(
        onError: (val) {
          debugPrint('STT Error: $val');
          _isListening = false;
        },
        onStatus: (val) {
          debugPrint('STT Status: $val');
          if (val == 'done' || val == 'notListening') {
            _isListening = false;
          }
        },
      );
    } catch (e) {
      debugPrint('Failed to initialize STT: $e');
      _speechAvailable = false;
    }

    // Init TTS
    try {
      await _tts.setLanguage('id-ID'); // Support Indonesian or fallback to en-US
      await _tts.setPitch(1.1); // Slightly higher friendly plant voice
      await _tts.setSpeechRate(0.5);

      _tts.setStartHandler(() {
        _isSpeaking = true;
        onSpeakingStart?.call();
      });

      _tts.setCompletionHandler(() {
        _isSpeaking = false;
        onSpeakingComplete?.call();
      });

      _tts.setErrorHandler((msg) {
        _isSpeaking = false;
        onSpeakingComplete?.call();
      });
    } catch (e) {
      debugPrint('Failed to initialize TTS: $e');
    }
  }

  Future<void> startListening({
    required Function(String recognizedWords) onResult,
    required VoidCallback onDone,
  }) async {
    if (!_speechAvailable) {
      _speechAvailable = await _speech.initialize();
    }

    if (!_speechAvailable) {
      debugPrint('Speech recognition not available');
      return;
    }

    // Stop speaking before listening
    if (_isSpeaking) {
      await stopSpeaking();
    }

    _isListening = true;
    try {
      await _speech.listen(
        onResult: (result) {
          onResult(result.recognizedWords);
          if (result.finalResult) {
            _isListening = false;
            onDone();
          }
        },
        listenOptions: stt.SpeechListenOptions(
          listenMode: stt.ListenMode.confirmation,
          cancelOnError: true,
          partialResults: true,
        ),
      );
    } catch (e) {
      debugPrint('Start listening error: $e');
      _isListening = false;
    }
  }

  Future<void> stopListening() async {
    if (_isListening) {
      await _speech.stop();
      _isListening = false;
    }
  }

  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    if (_isSpeaking) {
      await _tts.stop();
    }
    _isSpeaking = true;
    await _tts.speak(text);
  }

  Future<void> stopSpeaking() async {
    if (_isSpeaking) {
      await _tts.stop();
      _isSpeaking = false;
    }
  }

  void dispose() {
    _speech.stop();
    _tts.stop();
  }
}
