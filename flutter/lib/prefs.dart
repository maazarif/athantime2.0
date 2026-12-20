import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'astro.dart';

enum AlertMode { sound, silent, off }

class Alert {
  AlertMode mode;
  int lead; // minutes before
  Alert(this.mode, this.lead);
  Map<String, dynamic> toJson() => {'mode': mode.name, 'lead': lead};
  static Alert fromJson(Map<String, dynamic> j) => Alert(
      AlertMode.values.firstWhere((m) => m.name == j['mode'], orElse: () => AlertMode.sound),
      (j['lead'] as num?)?.toInt() ?? 0);
}

class Place {
  final double lat, lng;
  final String name;
  const Place(this.lat, this.lng, this.name);
  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng, 'name': name};
  static Place fromJson(Map<String, dynamic> j) =>
      Place((j['lat'] as num).toDouble(), (j['lng'] as num).toDouble(), j['name'] as String? ?? '');
}

/// All user settings, saved on the device.
class Prefs {
  String method;
  int asr; // 1 standard, 2 hanafi
  HighLat highLat;
  bool auto;
  Place? place;
  bool notify;
  Map<String, Alert> alerts;
  bool use24h;

  Prefs({
    required this.method,
    this.asr = 1,
    this.highLat = HighLat.angleBased,
    this.auto = true,
    this.place,
    this.notify = false,
    required this.alerts,
    this.use24h = false,
  });

  static Map<String, Alert> defaultAlerts() => {
        for (final k in kPrayerKeys) k: Alert(k == 'sunrise' ? AlertMode.off : AlertMode.sound, 0),
      };

  static String defaultMethod(String tz) {
    if (tz.startsWith('America/')) return 'ISNA';
    if (RegExp(r'^Asia/(Riyadh|Aden|Bahrain)').hasMatch(tz)) return 'Makkah';
    if (RegExp(r'^Asia/(Karachi|Kolkata|Dhaka|Calcutta)').hasMatch(tz)) return 'Karachi';
    if (tz == 'Africa/Cairo') return 'Egypt';
    if (tz == 'Asia/Dubai') return 'Dubai';
    if (tz == 'Asia/Qatar') return 'Qatar';
    if (tz == 'Asia/Kuwait') return 'Kuwait';
    if (RegExp(r'^Asia/(Singapore|Kuala_Lumpur|Jakarta)').hasMatch(tz)) return 'Singapore';
    if (tz == 'Europe/Istanbul') return 'Turkey';
    if (tz == 'Asia/Tehran') return 'Tehran';
    return 'MWL';
  }

  static const _key = 'athantime.prefs.v1';

  static Future<Prefs> load() async {
    final sp = await SharedPreferences.getInstance();
    // Without a timezone plugin, guess the method from the UTC offset: the Americas are UTC-3 to UTC-10.
    final off = DateTime.now().timeZoneOffset.inHours;
    final guess = (off <= -3 && off >= -10) ? 'ISNA' : 'MWL';
    final p = Prefs(method: guess, alerts: defaultAlerts());
    final raw = sp.getString(_key);
    if (raw == null) return p;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      p.method = kMethods.containsKey(j['method']) ? j['method'] as String : guess;
      p.asr = (j['asr'] as num?)?.toInt() ?? 1;
      p.highLat = HighLat.values.firstWhere((h) => h.name == j['highLat'], orElse: () => HighLat.angleBased);
      p.auto = j['auto'] as bool? ?? true;
      p.place = j['place'] == null ? null : Place.fromJson(j['place'] as Map<String, dynamic>);
      p.notify = j['notify'] as bool? ?? false;
      final a = (j['alerts'] as Map<String, dynamic>?) ?? {};
      for (final k in kPrayerKeys) {
        if (a[k] != null) p.alerts[k] = Alert.fromJson(a[k] as Map<String, dynamic>);
      }
      p.use24h = j['use24h'] as bool? ?? false;
    } catch (_) {}
    return p;
  }

  Future<void> save() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
        _key,
        jsonEncode({
          'method': method,
          'asr': asr,
          'highLat': highLat.name,
          'auto': auto,
          'place': place?.toJson(),
          'notify': notify,
          'alerts': alerts.map((k, v) => MapEntry(k, v.toJson())),
          'use24h': use24h,
        }));
  }
}
