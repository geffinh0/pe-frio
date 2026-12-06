import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'dart:io' show Platform;
import 'api.dart';

/// Push (FCM). Se o Firebase não estiver configurado no app (google-services.json / GoogleService-Info.plist),
/// o app continua funcionando normalmente, só sem notificações push.
class Push {
  static bool _ready = false;

  static Future<void> init() async {
    if (kIsWeb) return; // push só em Android/iOS
    try {
      await Firebase.initializeApp();
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  static Future<void> registerDevice(ApiClient api) async {
    if (!_ready) return;
    try {
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission();
      final token = await fm.getToken();
      if (token != null) await api.post('/me/device-token', {'token': token, 'platform': Platform.isIOS ? 'ios' : 'android'});
      fm.onTokenRefresh.listen((t) => api.post('/me/device-token', {'token': t, 'platform': Platform.isIOS ? 'ios' : 'android'}));
    } catch (_) {/* push é opcional */}
  }
}
