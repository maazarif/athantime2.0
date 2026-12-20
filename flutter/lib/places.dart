import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geocoding/geocoding.dart' as geo;
import 'package:http/http.dart' as http;

import 'prefs.dart';

/// City names and city search. Phones use their own map lookup;
/// the web build (which has no native geocoder) uses OpenStreetMap.
class Places {
  static const _ua = {'User-Agent': 'AthanTime/2.0 (github.com/maazarif/athantime2.0)'};

  static String _join(String? city, String? region) =>
      [city, region].where((s) => s != null && s.isNotEmpty).join(', ');

  static String _fromOsm(Map<String, dynamic> a, [String? fallback]) => _join(
      (a['city'] ?? a['town'] ?? a['village'] ?? a['hamlet'] ?? a['county'] ?? fallback) as String?,
      (a['state'] ?? a['country']) as String?);

  static Future<String> name(double lat, double lng) async {
    try {
      if (kIsWeb) {
        final r = await http.get(
            Uri.parse('https://nominatim.openstreetmap.org/reverse?format=json&zoom=10&lat=$lat&lon=$lng'),
            headers: _ua);
        final j = jsonDecode(r.body) as Map<String, dynamic>;
        return _fromOsm((j['address'] as Map<String, dynamic>?) ?? {});
      }
      final pm = (await geo.placemarkFromCoordinates(lat, lng)).first;
      final city = (pm.locality?.isNotEmpty ?? false) ? pm.locality : pm.subAdministrativeArea;
      return _join(city, pm.administrativeArea ?? pm.country);
    } catch (_) {
      return '';
    }
  }

  static double _r4(double v) => double.parse(v.toStringAsFixed(4));

  static Future<List<Place>> search(String q) async {
    q = q.trim();
    if (q.length < 2) return [];
    try {
      if (kIsWeb) {
        final r = await http.get(
            Uri.parse('https://nominatim.openstreetmap.org/search?format=json&limit=6&addressdetails=1&q=${Uri.encodeQueryComponent(q)}'),
            headers: _ua);
        final list = jsonDecode(r.body) as List<dynamic>;
        return [
          for (final x in list.cast<Map<String, dynamic>>())
            Place(_r4(double.parse(x['lat'] as String)), _r4(double.parse(x['lon'] as String)),
                _fromOsm((x['address'] as Map<String, dynamic>?) ?? {}, x['name'] as String?)),
        ];
      }
      final locs = await geo.locationFromAddress(q);
      return [
        for (final l in locs.take(5))
          Place(_r4(l.latitude), _r4(l.longitude), (await name(l.latitude, l.longitude)).ifEmpty(q)),
      ];
    } catch (_) {
      return [];
    }
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
