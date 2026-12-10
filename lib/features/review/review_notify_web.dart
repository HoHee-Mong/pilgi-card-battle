import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'review_notify.dart';

bool get _supported => globalContext.has('Notification');

NotifyPermission permission() {
  if (!_supported) return NotifyPermission.unsupported;
  return switch (web.Notification.permission) {
    'granted' => NotifyPermission.granted,
    'denied' => NotifyPermission.denied,
    _ => NotifyPermission.notAsked,
  };
}

Future<NotifyPermission> request() async {
  if (!_supported) return NotifyPermission.unsupported;
  try {
    await web.Notification.requestPermission().toDart;
  } catch (_) {}
  return permission();
}

void show(String title, String body) {
  if (!_supported) return;
  web.Notification(title, web.NotificationOptions(body: body, tag: 'review'));
}
