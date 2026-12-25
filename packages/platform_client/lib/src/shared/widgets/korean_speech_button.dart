import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

class KoreanSpeechButton extends StatefulWidget {
  const KoreanSpeechButton({super.key, required this.text});
  final String text;

  @override
  State<KoreanSpeechButton> createState() => _KoreanSpeechButtonState();
}

class _KoreanSpeechButtonState extends State<KoreanSpeechButton> {
  static const _unavailable =
      'Thiết bị hoặc trình duyệt chưa có giọng tiếng Hàn.';
  static const _speechError = 'Chưa phát được tiếng Hàn. Bạn thử lại nhé.';

  late final _speech = FlutterTts()
    ..setStartHandler(() => _startTimeout?.cancel())
    ..setCompletionHandler(_finish)
    ..setCancelHandler(_finish)
    ..setErrorHandler((_) => _finish(_speechError));

  Timer? _startTimeout;
  bool _busy = false;
  bool _requested = false;

  Future<void> _speak() async {
    if (_busy || widget.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      var language = 'ko-KR';
      if (await _speech.isLanguageAvailable(language) != true) {
        if (!mounted) return;
        if (!kIsWeb || await _speech.isLanguageAvailable('ko') != true) {
          _finish(_unavailable);
          return;
        }
        language = 'ko';
      }
      if (!mounted) return;
      final configured = await _speech.setLanguage(language);
      if (!mounted) return;
      if (configured == 0 || configured == false) {
        _finish(_unavailable);
        return;
      }
      _requested = true;
      _startTimeout = Timer(const Duration(seconds: 8), () {
        unawaited(_stop());
        _finish(_speechError);
      });
      final started = await _speech.speak(widget.text.trim());
      if (started == 0 || started == false) _finish(_speechError);
    } on PlatformException {
      _finish(_speechError);
    } on MissingPluginException {
      _finish(_unavailable);
    }
  }

  void _finish([String? message]) {
    _startTimeout?.cancel();
    _requested = false;
    if (!mounted || !_busy) return;
    setState(() => _busy = false);
    if (message != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _stop() async {
    try {
      await _speech.stop();
    } on PlatformException {
      // Disposing the card should not interrupt the review flow.
    } on MissingPluginException {
      // There is no speech engine to stop on this platform.
    }
  }

  @override
  void dispose() {
    _startTimeout?.cancel();
    if (_requested) unawaited(_stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    tooltip: 'Phát âm tiếng Hàn',
    onPressed: _busy || widget.text.trim().isEmpty ? null : _speak,
    icon: Icon(_busy ? Icons.volume_up : Icons.volume_up_outlined),
  );
}
