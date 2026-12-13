import 'package:flutter/services.dart';

class SmsBridge {
  static const MethodChannel _channel = MethodChannel('com.moneytracker.app/sms');
  static const EventChannel _events = EventChannel('com.moneytracker.app/sms_events');
  static Stream<List<Map<String, Object?>>> get messages => _events.receiveBroadcastStream().map((event) {
    final list = (event as List).cast<Map>();
    return list.map((m) => m.map((k, v) => MapEntry('$k', v))).toList();
  }).handleError((_) {});

  static Future<List<Map<String, Object?>>> importLastThreeMonths() async {
    final raw = await _channel.invokeMethod<List<dynamic>>('readLastThreeMonths');
    return (raw ?? []).map((m) => (m as Map).map((k, v) => MapEntry('$k', v))).toList();
  }
  static Future<List<Map<String, Object?>>> takePending() async {
    final raw = await _channel.invokeMethod<List<dynamic>>('takePendingSms');
    return (raw ?? []).map((m) => (m as Map).map((k, v) => MapEntry('$k', v))).toList();
  }
}
