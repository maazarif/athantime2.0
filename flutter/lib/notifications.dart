import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'astro.dart';
import 'prefs.dart';

/// Schedules real system notifications days ahead, so alerts arrive even
/// when the app is closed (the main limit of the web version).
class Notifier {
  Notifier._();
  static final instance = Notifier._();
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  // iOS keeps at most 64 pending notifications, so stay under that.
  static const _maxPending = 60;

  /// The web preview has no system notifications.
  static bool get supported => !kIsWeb;

  Future<void> init() async {
    if (_ready || !supported) return;
    tzdata.initializeTimeZones();
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _plugin.initialize(settings);
    _ready = true;
  }

  /// Asks for permission. Returns true if alerts are allowed.
  Future<bool> requestPermission() async {
    if (!supported) return false;
    await init();
    if (Platform.isIOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      return await ios?.requestPermissions(alert: true, badge: false, sound: true) ?? false;
    }
    if (Platform.isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final ok = await android?.requestNotificationsPermission() ?? false;
      // Exact timing needs the "Alarms & reminders" permission on Android 12+.
      await android?.requestExactAlarmsPermission();
      return ok;
    }
    return false;
  }

  NotificationDetails _details(AlertMode mode) {
    final sound = mode == AlertMode.sound;
    return NotificationDetails(
      android: sound
          ? const AndroidNotificationDetails('prayer', 'Prayer alerts',
              channelDescription: 'An alert at each prayer time',
              importance: Importance.high, priority: Priority.high, category: AndroidNotificationCategory.reminder)
          : const AndroidNotificationDetails('prayer_silent', 'Silent prayer alerts',
              channelDescription: 'A banner with no sound',
              importance: Importance.defaultImportance, playSound: false, enableVibration: false),
      iOS: DarwinNotificationDetails(presentAlert: true, presentBanner: true, presentSound: sound),
    );
  }

  Future<void> test() async {
    if (!supported) return;
    await init();
    await _plugin.show(9999, 'AthanTime', "Alerts are working. You'll get one at each prayer you've turned on.",
        _details(AlertMode.sound));
  }

  /// Replaces every pending alert with ones for the next few days.
  Future<void> reschedule(Prefs p) async {
    if (!supported) return;
    await init();
    await _plugin.cancelAll();
    if (!p.notify || p.place == null) return;
    final now = DateTime.now();
    var id = 0;
    String hm(DateTime t) {
      final h = p.use24h ? t.hour : (t.hour % 12 == 0 ? 12 : t.hour % 12);
      final m = t.minute.toString().padLeft(2, '0');
      return p.use24h ? '${h.toString().padLeft(2, '0')}:$m' : '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
    }

    for (var day = 0; day < 7 && id < _maxPending; day++) {
      final date = DateTime(now.year, now.month, now.day + day);
      final times = computeTimes(date, p.place!.lat, p.place!.lng,
          method: p.method, asrFactor: p.asr, highLat: p.highLat);
      for (final pr in times) {
        final a = p.alerts[pr.key]!;
        if (pr.time == null || a.mode == AlertMode.off) continue;
        final at = pr.time!;
        final entries = <(DateTime, String, String)>[
          if (a.lead > 0)
            (at.subtract(Duration(minutes: a.lead)), '${pr.name} in ${a.lead} min', '${pr.name} begins at ${hm(at)}.'),
          (
            at,
            pr.name,
            pr.key == 'sunrise' ? 'Sunrise at ${hm(at)}. Fajr time has ended.' : "It's time for ${pr.name} · ${hm(at)}"
          ),
        ];
        for (final (at2, title, body) in entries) {
          if (!at2.isAfter(now) || id >= _maxPending) continue;
          await _schedule(id++, title, body, at2, a.mode);
        }
      }
    }
  }

  Future<void> _schedule(int id, String title, String body, DateTime when, AlertMode mode) async {
    final at = tz.TZDateTime.from(when, tz.UTC); // an absolute instant; shown in local time by the OS
    try {
      await _plugin.zonedSchedule(id, title, body, at, _details(mode),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle);
    } catch (_) {
      // Exact alarms not allowed: fall back to inexact (may be a few minutes late).
      await _plugin.zonedSchedule(id, title, body, at, _details(mode),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }
}
