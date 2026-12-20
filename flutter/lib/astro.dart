// Prayer-time calculation (after the PrayTimes.org algorithm) and sun/moon
// positions (after SunCalc by V. Agafonkin). A direct port of the web app's
// maths, so both apps give the same times.
import 'dart:math' as math;

class Method {
  final String name;
  final double fajr;
  final double? isha; // angle
  final int? ishaMin; // minutes after maghrib
  final double? maghrib; // angle (Shia methods)
  const Method(this.name, this.fajr, {this.isha, this.ishaMin, this.maghrib});
}

const Map<String, Method> kMethods = {
  'ISNA': Method('ISNA — North America', 15, isha: 15),
  'MWL': Method('Muslim World League', 18, isha: 17),
  'Makkah': Method('Umm al-Qura, Makkah', 18.5, ishaMin: 90),
  'Egypt': Method('Egyptian General Authority', 19.5, isha: 17.5),
  'Karachi': Method('University of Islamic Sciences, Karachi', 18, isha: 18),
  'Moonsighting': Method('Moonsighting Committee', 18, isha: 18),
  'Dubai': Method('Dubai', 18.2, isha: 18.2),
  'Qatar': Method('Qatar', 18, ishaMin: 90),
  'Kuwait': Method('Kuwait', 18, isha: 17.5),
  'Singapore': Method('Singapore / MUIS', 20, isha: 18),
  'Turkey': Method('Diyanet, Turkey', 18, isha: 17),
  'Tehran': Method('Institute of Geophysics, Tehran', 17.7, isha: 14, maghrib: 4.5),
  'Jafari': Method('Shia Ithna-Ashari (Jafari)', 16, isha: 14, maghrib: 4),
};

const Map<String, String> kMethodShort = {
  'ISNA': 'ISNA', 'MWL': 'Muslim World League', 'Makkah': 'Umm al-Qura',
  'Egypt': 'Egypt', 'Karachi': 'Karachi', 'Moonsighting': 'Moonsighting',
  'Dubai': 'Dubai', 'Qatar': 'Qatar', 'Kuwait': 'Kuwait', 'Singapore': 'Singapore',
  'Turkey': 'Diyanet', 'Tehran': 'Tehran', 'Jafari': 'Jafari',
};

enum HighLat { angleBased, nightMiddle, oneSeventh, none }

const kHighLatLabels = {
  HighLat.angleBased: 'Angle-based',
  HighLat.nightMiddle: 'Middle of night',
  HighLat.oneSeventh: 'One-seventh',
  HighLat.none: 'None',
};

const kPrayerKeys = ['fajr', 'sunrise', 'dhuhr', 'asr', 'maghrib', 'isha'];
const kNames = {
  'fajr': 'Fajr', 'sunrise': 'Sunrise', 'dhuhr': 'Dhuhr',
  'asr': 'Asr', 'maghrib': 'Maghrib', 'isha': 'Isha',
};
const kArabic = {
  'fajr': 'الفجر', 'sunrise': 'الشروق', 'dhuhr': 'الظهر',
  'asr': 'العصر', 'maghrib': 'المغرب', 'isha': 'العشاء',
};

class Prayer {
  final String key;
  final DateTime? time;
  const Prayer(this.key, this.time);
  String get name => kNames[key]!;
}

const _d2r = math.pi / 180;
double _dsin(double d) => math.sin(d * _d2r);
double _dcos(double d) => math.cos(d * _d2r);
double _dtan(double d) => math.tan(d * _d2r);
double _darcsin(double x) => math.asin(x) / _d2r;
double _darccos(double x) => math.acos(x) / _d2r;
double _darctan2(double y, double x) => math.atan2(y, x) / _d2r;
double _darccot(double x) => math.atan(1 / x) / _d2r;
double _fix(double a, double b) {
  a = a - b * (a / b).floorToDouble();
  return a < 0 ? a + b : a;
}

double _julian(int y, int m, int d) {
  if (m <= 2) {
    y -= 1;
    m += 12;
  }
  final a = (y / 100).floor();
  final b = 2 - a + (a / 4).floor();
  return (365.25 * (y + 4716)).floorToDouble() +
      (30.6001 * (m + 1)).floorToDouble() + d + b - 1524.5;
}

({double decl, double eqt}) _sunPos(double jd) {
  final d = jd - 2451545.0;
  final g = _fix(357.529 + 0.98560028 * d, 360);
  final q = _fix(280.459 + 0.98564736 * d, 360);
  final l = _fix(q + 1.915 * _dsin(g) + 0.020 * _dsin(2 * g), 360);
  final e = 23.439 - 0.00000036 * d;
  final ra = _darctan2(_dcos(e) * _dsin(l), _dcos(l)) / 15;
  final eqt = q / 15 - _fix(ra, 24);
  final decl = _darcsin(_dsin(e) * _dsin(l));
  return (decl: decl, eqt: eqt);
}

/// Prayer times for the local calendar day of [date], at [lat],[lng].
/// [asrFactor] is 1 (standard) or 2 (Hanafi).
List<Prayer> computeTimes(DateTime date, double lat, double lng,
    {String method = 'MWL', int asrFactor = 1, HighLat highLat = HighLat.angleBased}) {
  final m = kMethods[method] ?? kMethods['MWL']!;
  final jDate = _julian(date.year, date.month, date.day) - lng / (15 * 24);
  double midDay(double t) => _fix(12 - _sunPos(jDate + t).eqt, 24);
  double angleTime(double angle, double t, {bool ccw = false}) {
    final decl = _sunPos(jDate + t).decl, noon = midDay(t);
    final v = _darccos((-_dsin(angle) - _dsin(decl) * _dsin(lat)) /
            (_dcos(decl) * _dcos(lat))) / 15;
    return noon + (ccw ? -v : v);
  }

  double asrTime(int factor, double t) {
    final decl = _sunPos(jDate + t).decl;
    return angleTime(-_darccot(factor + _dtan((lat - decl).abs())), t);
  }

  const rise = 0.833;
  var t = <String, double>{
    'fajr': 5, 'sunrise': 6, 'dhuhr': 12, 'asr': 13, 'sunset': 18, 'maghrib': 18, 'isha': 18,
  };
  for (var i = 0; i < 2; i++) {
    final p = t.map((k, v) => MapEntry(k, v / 24));
    t = {
      'fajr': angleTime(m.fajr, p['fajr']!, ccw: true),
      'sunrise': angleTime(rise, p['sunrise']!, ccw: true),
      'dhuhr': midDay(p['dhuhr']!),
      'asr': asrTime(asrFactor, p['asr']!),
      'sunset': angleTime(rise, p['sunset']!),
      'maghrib': m.maghrib != null ? angleTime(m.maghrib!, p['maghrib']!) : angleTime(rise, p['maghrib']!),
      'isha': m.isha != null ? angleTime(m.isha!, p['isha']!) : double.nan,
    };
  }
  if (m.ishaMin != null) t['isha'] = t['maghrib']! + m.ishaMin! / 60;

  final noonLocal = DateTime(date.year, date.month, date.day, 12);
  final tz = noonLocal.timeZoneOffset.inMinutes / 60;
  t = t.map((k, v) => MapEntry(k, v + tz - lng / 15));

  if (highLat != HighLat.none) {
    final night = _fix(t['sunrise']! - t['sunset']!, 24);
    double portion(double a) => night *
        (highLat == HighLat.angleBased ? a / 60 : highLat == HighLat.oneSeventh ? 1 / 7 : 1 / 2);
    final fp = portion(m.fajr);
    if (t['fajr']!.isNaN || _fix(t['sunrise']! - t['fajr']!, 24) > fp) t['fajr'] = t['sunrise']! - fp;
    if (m.ishaMin == null) {
      final ip = portion(m.isha!);
      if (t['isha']!.isNaN || _fix(t['isha']! - t['sunset']!, 24) > ip) t['isha'] = t['sunset']! + ip;
    }
    if (m.maghrib != null) {
      final mp = portion(m.maghrib!);
      if (t['maghrib']!.isNaN || _fix(t['maghrib']! - t['sunset']!, 24) > mp) t['maghrib'] = t['sunset']! + mp;
    }
  }

  final base = DateTime(date.year, date.month, date.day);
  DateTime? toDate(double h) =>
      h.isNaN ? null : base.add(Duration(minutes: (h * 60).round()));
  return [for (final k in kPrayerKeys) Prayer(k, toDate(t[k]!))];
}

// ---------------------------------------------------------------- sky
const _rad = math.pi / 180;
const _dayMs = 86400000.0;
const _j1970 = 2440588.0;
const _j2000 = 2451545.0;
const _obl = _rad * 23.4397;

double _toDays(DateTime d) => d.millisecondsSinceEpoch / _dayMs - 0.5 + _j1970 - _j2000;
double _rightAsc(double l, double b) =>
    math.atan2(math.sin(l) * math.cos(_obl) - math.tan(b) * math.sin(_obl), math.cos(l));
double _declin(double l, double b) =>
    math.asin(math.sin(b) * math.cos(_obl) + math.cos(b) * math.sin(_obl) * math.sin(l));
double _sidereal(double d, double lw) => _rad * (280.16 + 360.9856235 * d) - lw;

typedef Coords = ({double ra, double dec, double dist});

Coords sunCoords(double d) {
  final m = _rad * (357.5291 + 0.98560028 * d);
  final c = _rad * (1.9148 * math.sin(m) + 0.02 * math.sin(2 * m) + 0.0003 * math.sin(3 * m));
  final l = m + c + _rad * 102.9372 + math.pi;
  return (ra: _rightAsc(l, 0), dec: _declin(l, 0), dist: 149598000);
}

Coords moonCoords(double d) {
  final l0 = _rad * (218.316 + 13.176396 * d);
  final m = _rad * (134.963 + 13.064993 * d);
  final f = _rad * (93.272 + 13.229350 * d);
  final l = l0 + _rad * 6.289 * math.sin(m);
  final b = _rad * 5.128 * math.sin(f);
  return (ra: _rightAsc(l, b), dec: _declin(l, b), dist: 385001 - 20905 * math.cos(m));
}

/// Azimuth (radians from south, positive west) and altitude (degrees).
({double az, double alt}) bodyPos(DateTime date, double lat, double lng, Coords Function(double) coords) {
  final lw = _rad * -lng, phi = _rad * lat, d = _toDays(date), c = coords(d);
  final h = _sidereal(d, lw) - c.ra;
  final az = math.atan2(math.sin(h), math.cos(h) * math.sin(phi) - math.tan(c.dec) * math.cos(phi));
  final alt = math.asin(math.sin(phi) * math.sin(c.dec) + math.cos(phi) * math.cos(c.dec) * math.cos(h));
  return (az: az, alt: alt / _rad);
}

/// fraction lit (0–1) and phase (0 new, .25 first quarter, .5 full, .75 last quarter)
({double fraction, double phase}) moonIllumination(DateTime date) {
  final d = _toDays(date), s = sunCoords(d), m = moonCoords(d);
  const sdist = 149598000.0;
  final phi = math.acos(math.sin(s.dec) * math.sin(m.dec) +
      math.cos(s.dec) * math.cos(m.dec) * math.cos(s.ra - m.ra));
  final inc = math.atan2(sdist * math.sin(phi), m.dist - sdist * math.cos(phi));
  final angle = math.atan2(math.cos(s.dec) * math.sin(s.ra - m.ra),
      math.sin(s.dec) * math.cos(m.dec) - math.cos(s.dec) * math.sin(m.dec) * math.cos(s.ra - m.ra));
  return (
    fraction: (1 + math.cos(inc)) / 2,
    phase: 0.5 + 0.5 * inc * (angle < 0 ? -1 : 1) / math.pi,
  );
}
