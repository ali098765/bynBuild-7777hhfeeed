import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

class NativeBridge {
  static const MethodChannel _method = MethodChannel('com.fayrooz.app/control');
  static const EventChannel _events = EventChannel('com.fayrooz.app/events');

  static Stream<Map<dynamic, dynamic>> get eventStream =>
      _events.receiveBroadcastStream().map((event) => event as Map<dynamic, dynamic>);

  static Future<bool> checkOverlayPermission() async {
    return await _method.invokeMethod<bool>('checkOverlayPermission') ?? false;
  }

  static Future<void> requestOverlayPermission() async {
    await _method.invokeMethod('requestOverlayPermission');
  }

  static Future<bool> startSession(Map<String, dynamic> config) async {
    return await _method.invokeMethod<bool>('startSession', config) ?? false;
  }

  static Future<void> stopSession() async {
    await _method.invokeMethod('stopSession');
  }

  static Future<void> updateSettings(Map<String, dynamic> config) async {
    await _method.invokeMethod('updateSettings', config);
  }

  static Future<String?> testGeminiApiKey(String apiKey) async {
    try {
      final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models?key=$apiKey');
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        return null;
      }
      return 'فشل التحقق (${res.statusCode}): تأكد من صحة المفتاح';
    } catch (e) {
      return 'تعذّر الاتصال بالإنترنت للتحقق من المفتاح';
    }
  }
}
