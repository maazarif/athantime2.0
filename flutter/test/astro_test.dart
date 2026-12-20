import 'package:athantime/astro.dart';
import 'package:athantime/sky.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Seattle, 15 Nov 2026, ISNA. Expected values match the web app (and published
  // sunrise/sunset), as instants in UTC so the test passes in any time zone.
  test('Seattle prayer times match the web app', () {
    final t = computeTimes(DateTime(2026, 11, 15), 47.61, -122.33, method: 'ISNA');
    final expected = {
      'fajr': DateTime.utc(2026, 11, 15, 13, 45),
      'sunrise': DateTime.utc(2026, 11, 15, 15, 15),
      'dhuhr': DateTime.utc(2026, 11, 15, 19, 54),
      'asr': DateTime.utc(2026, 11, 15, 22, 11),
      'maghrib': DateTime.utc(2026, 11, 16, 0, 33),
      'isha': DateTime.utc(2026, 11, 16, 2, 2),
    };
    for (final p in t) {
      final diff = p.time!.toUtc().difference(expected[p.key]!).inMinutes.abs();
      expect(diff, lessThanOrEqualTo(2), reason: '${p.key}: got ${p.time!.toUtc()}');
    }
  });

  test('Hanafi Asr is later than standard', () {
    final std = computeTimes(DateTime(2026, 11, 15), 47.61, -122.33, method: 'ISNA')[3].time!;
    final han = computeTimes(DateTime(2026, 11, 15), 47.61, -122.33, method: 'ISNA', asrFactor: 2)[3].time!;
    expect(han.isAfter(std), isTrue);
  });

  test('High-latitude rule fills in Fajr and Isha in a far-north summer', () {
    final t = computeTimes(DateTime(2026, 6, 21), 60.17, 24.94, method: 'MWL'); // Helsinki
    expect(t.every((p) => p.time != null), isTrue);
  });

  test('Sun is up at noon and down at midnight in Seattle', () {
    expect(bodyPos(DateTime.utc(2026, 11, 15, 20), 47.61, -122.33, sunCoords).alt, greaterThan(15));
    expect(bodyPos(DateTime.utc(2026, 11, 15, 8), 47.61, -122.33, sunCoords).alt, lessThan(-30));
  });

  test('Moon phase and path are sane', () {
    final ill = moonIllumination(DateTime.utc(2026, 11, 15, 12));
    expect(ill.fraction, inInclusiveRange(0, 1));
    expect(ill.phase, inInclusiveRange(0, 1));
    expect(SkyPainter.moonPath(ill.phase, 30, false).getBounds().width, greaterThan(0));
  });

  test('Sky theme is light by day and dark at night', () {
    expect(SkyTheme.forAltitude(30).light, isTrue);
    expect(SkyTheme.forAltitude(-20).light, isFalse);
  });
}
