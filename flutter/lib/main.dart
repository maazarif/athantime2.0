import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hijri/hijri_calendar.dart';

import 'astro.dart';
import 'notifications.dart';
import 'prefs.dart';
import 'sheets.dart';
import 'sky.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final prefs = await Prefs.load();
  runApp(AthanTimeApp(prefs: prefs));
}

class AthanTimeApp extends StatelessWidget {
  final Prefs prefs;
  const AthanTimeApp({super.key, required this.prefs});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'AthanTime',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          textTheme: GoogleFonts.jostTextTheme(ThemeData.dark().textTheme),
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF7C93E8), brightness: Brightness.dark),
        ),
        home: HomePage(prefs: prefs),
      );
}

class HomePage extends StatefulWidget {
  final Prefs prefs;
  const HomePage({super.key, required this.prefs});
  @override
  State<HomePage> createState() => HomePageState();
}

class HomePageState extends State<HomePage> with WidgetsBindingObserver {
  Prefs get p => widget.prefs;
  List<Prayer> today = [], tomorrow = [], yesterday = [];
  DateTime now = DateTime.now();
  String calcDay = '';
  String locStatus = '';
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    recalc();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) => _onTick());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (p.auto) {
        await locate();
      } else if (p.place == null && mounted) {
        openSettings();
      }
      if (p.notify) Notifier.instance.reschedule(p);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      recalc();
      if (p.notify) Notifier.instance.reschedule(p); // keeps a week of alerts queued
    }
  }

  void _onTick() {
    final n = DateTime.now();
    if (_dayKey(n) != calcDay) {
      recalc();
    } else {
      setState(() => now = n);
    }
  }

  String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

  void recalc() {
    final n = DateTime.now();
    final place = p.place;
    setState(() {
      now = n;
      if (place == null) {
        today = [];
        return;
      }
      List<Prayer> on(DateTime d) =>
          computeTimes(d, place.lat, place.lng, method: p.method, asrFactor: p.asr, highLat: p.highLat);
      final d0 = DateTime(n.year, n.month, n.day);
      today = on(d0);
      tomorrow = on(DateTime(n.year, n.month, n.day + 1));
      yesterday = on(DateTime(n.year, n.month, n.day - 1));
      calcDay = _dayKey(n);
    });
  }

  Future<void> changed({bool times = false}) async {
    await p.save();
    if (times) recalc();
    setState(() {});
    if (p.notify) await Notifier.instance.reschedule(p);
  }

  // ------------------------------------------------------------ location
  Future<void> locate() async {
    setState(() => locStatus = 'Finding your location…');
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw 'Location services are off.';
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        throw 'Location access was declined. Search for your city instead.';
      }
      final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)));
      final lat = double.parse(pos.latitude.toStringAsFixed(4)), lng = double.parse(pos.longitude.toStringAsFixed(4));
      final old = p.place;
      final moved = old == null || (old.lat - lat).abs() > .05 || (old.lng - lng).abs() > .05;
      var name = moved ? '' : old.name;
      if (name.isEmpty) name = await placeName(lat, lng);
      p.place = Place(lat, lng, name);
      locStatus = "Using this device's location.";
      await changed(times: true);
    } catch (e) {
      p.auto = false;
      locStatus = e is String ? e : "Couldn't find your location. Search for your city instead.";
      await changed();
      if (p.place == null && mounted) openSettings();
    }
  }

  static Future<String> placeName(double lat, double lng) async {
    try {
      final pm = (await geo.placemarkFromCoordinates(lat, lng)).first;
      final city = [pm.locality, pm.subAdministrativeArea].firstWhere((s) => s != null && s.isNotEmpty, orElse: () => '');
      return [city, pm.administrativeArea ?? pm.country ?? ''].where((s) => s != null && s.isNotEmpty).join(', ');
    } catch (_) {
      return '';
    }
  }

  // ------------------------------------------------------------ helpers
  ({Prayer cur, Prayer next}) curNext() {
    Prayer? cur, next;
    for (final x in today) {
      if (x.time != null && !x.time!.isAfter(now)) cur = x;
    }
    for (final x in today) {
      if (x.time != null && x.time!.isAfter(now)) {
        next = x;
        break;
      }
    }
    return (cur: cur ?? yesterday[5], next: next ?? tomorrow[0]);
  }

  (String, String) timeParts(DateTime? t) {
    if (t == null) return ('—', '');
    if (p.use24h) return ('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}', '');
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return ('$h:${t.minute.toString().padLeft(2, '0')}', t.hour < 12 ? 'AM' : 'PM');
  }

  String plain(DateTime? t) {
    final (a, b) = timeParts(t);
    return b.isEmpty ? a : '$a $b';
  }

  static String dur(Duration d) {
    final m = (d.inSeconds / 60).ceil().clamp(0, 100000), h = m ~/ 60, mm = m % 60;
    return h > 0 ? '${h}h ${mm.toString().padLeft(2, '0')}m' : '$mm min';
  }

  static const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String dateLine() {
    final h = HijriCalendar.fromDate(now);
    return '${_wd[now.weekday - 1]} ${now.day} ${_mo[now.month - 1]} · ${h.longMonthName} ${h.hDay}, ${h.hYear}';
  }

  // ------------------------------------------------------------ sheets
  void openSettings() => showSettingsSheet(context, this);
  void openAlert(String key) => showAlertSheet(context, this, key);

  // ------------------------------------------------------------ build
  @override
  Widget build(BuildContext context) {
    final place = p.place;
    final sunAlt = place == null ? -30.0 : bodyPos(now, place.lat, place.lng, sunCoords).alt;
    final th = place == null ? SkyTheme.night : SkyTheme.forAltitude(sunAlt);
    final ink = th.ink;
    final style = GoogleFonts.jost(color: ink);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (th.light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: th.bot,
        body: Stack(children: [
          Positioned.fill(child: SkyBackground(theme: th)),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: DefaultTextStyle(
                  style: style,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _header(th),
                      Expanded(child: _sky(th)),
                      if (today.isEmpty) _banner(th) else ...[_hero(th), _list(th)],
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _header(SkyTheme th) => Padding(
        padding: const EdgeInsets.only(left: 14, right: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.location_on, size: 15, color: th.ink),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    p.place == null ? 'Set your location' : (p.place!.name.isEmpty ? '${p.place!.lat.toStringAsFixed(2)}, ${p.place!.lng.toStringAsFixed(2)}' : p.place!.name),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: th.ink),
                  ),
                ),
              ]),
              const SizedBox(height: 3),
              Text(dateLine(), style: TextStyle(fontSize: 13, color: th.soft)),
            ]),
          ),
          Semantics(
            button: true,
            label: 'Settings',
            child: Material(
              color: th.glass,
              shape: CircleBorder(side: BorderSide(color: th.line)),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: openSettings,
                child: SizedBox(width: 44, height: 44, child: Icon(Icons.settings_outlined, size: 21, color: th.ink)),
              ),
            ),
          ),
        ]),
      );

  Widget _sky(SkyTheme th) {
    final place = p.place;
    if (place == null || today.isEmpty) return const SizedBox.shrink();
    final label = TextStyle(fontSize: 11, letterSpacing: .9, color: th.soft, fontFeatures: const [FontFeature.tabularFigures()]);
    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(
        left: -10, right: -10,
        child: ExcludeSemantics(
          child: CustomPaint(
            painter: SkyPainter(lat: place.lat, lng: place.lng, now: now, today: today, theme: th),
          ),
        ),
      ),
      Positioned(left: 6, bottom: 2, child: Text('SUNRISE ${plain(today[1].time)}', style: label)),
      Positioned(right: 6, bottom: 2, child: Text('SUNSET ${plain(today[4].time)}', style: label)),
    ]);
  }

  Widget _hero(SkyTheme th) {
    final (:cur, :next) = curNext();
    final left = next.time!.difference(now), span = next.time!.difference(cur.time!);
    final soon = left.inMinutes < 30;
    final eyebrow = soon ? '${next.name} in' : (cur.key == 'sunrise' ? 'Next' : 'Now ${cur.name} · Next');
    final pct = (1 - left.inSeconds / span.inSeconds).clamp(.02, 1.0);
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 18, 14, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(eyebrow.toUpperCase(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, letterSpacing: 2.2, color: th.soft)),
          const SizedBox(height: 4),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(soon ? dur(left) : next.name,
                    style: TextStyle(fontSize: 60, fontWeight: FontWeight.w600, height: 1, letterSpacing: -1.2, color: th.ink)),
              ),
            ),
            Text(plain(next.time), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w300, color: th.ink, fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: Stack(children: [
                  Container(height: 3, color: th.line),
                  FractionallySizedBox(widthFactor: pct, child: Container(height: 3, color: th.accent)),
                ]),
              ),
            ),
            const SizedBox(width: 12),
            Text(soon ? '${cur.name} ending' : dur(left),
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: th.ink, fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        ]),
      ),
    );
  }

  Widget _list(SkyTheme th) {
    final (:cur, next: _) = curNext();
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(children: [
        for (final x in today) _row(th, x, isNow: x.key == cur.key, past: x.key != cur.key && x.time != null && !x.time!.isAfter(now)),
      ]),
    );
  }

  Widget _row(SkyTheme th, Prayer x, {required bool isNow, required bool past}) {
    final a = p.alerts[x.key]!;
    final mode = p.notify ? a.mode : AlertMode.off;
    final icon = switch (mode) {
      AlertMode.sound => Icons.notifications_none_rounded,
      AlertMode.silent => Icons.notifications_paused_outlined,
      AlertMode.off => Icons.notifications_off_outlined,
    };
    final (t, ap) = timeParts(x.time);
    final w = isNow ? FontWeight.w600 : FontWeight.w400;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 400),
      opacity: past ? .5 : 1,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        height: 48,
        margin: const EdgeInsets.only(bottom: 2),
        padding: const EdgeInsets.only(left: 14, right: 2),
        decoration: BoxDecoration(color: isNow ? th.hi : Colors.transparent, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: isNow ? th.accent : Colors.transparent)),
          const SizedBox(width: 10),
          Text(x.name, style: TextStyle(fontSize: 18, fontWeight: w, color: th.ink)),
          const SizedBox(width: 10),
          Text(kArabic[x.key]!, textDirection: TextDirection.rtl, style: GoogleFonts.amiri(fontSize: 15, color: th.soft)),
          const Spacer(),
          Text(t, style: TextStyle(fontSize: 18, fontWeight: w, color: th.ink, fontFeatures: const [FontFeature.tabularFigures()])),
          if (ap.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 3, top: 4), child: Text(ap, style: TextStyle(fontSize: 11, color: th.soft))),
          IconButton(
            tooltip: '${x.name} alert',
            onPressed: () => openAlert(x.key),
            icon: Icon(icon, size: 20, color: th.ink.withValues(alpha: mode == AlertMode.off ? .4 : .9)),
          ),
        ]),
      ),
    );
  }

  Widget _banner(SkyTheme th) => Container(
        margin: const EdgeInsets.fromLTRB(6, 16, 6, 24),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: th.glass, borderRadius: BorderRadius.circular(16), border: Border.all(color: th.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('AthanTime needs your location to work out prayer times.', style: TextStyle(fontSize: 15, color: th.ink)),
          TextButton(onPressed: openSettings, child: const Text('Open Settings')),
        ]),
      );
}
