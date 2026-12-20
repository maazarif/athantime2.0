import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:google_fonts/google_fonts.dart';

import 'astro.dart';
import 'main.dart';
import 'notifications.dart';
import 'prefs.dart';

const _sheetBg = Color(0xF7121A2E);
const _switchOn = Color(0xFF7C93E8);
const _dim = Color(0x8CFFFFFF); // 55% white
const _soft = Color(0xA8FFFFFF); // 66% white

Future<void> _sheet(BuildContext context, Widget Function(BuildContext, StateSetter) builder) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _sheetBg,
    barrierColor: const Color(0x80050814),
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
    builder: (ctx) => DefaultTextStyle(
      style: GoogleFonts.jost(color: Colors.white, fontSize: 16),
      child: StatefulBuilder(builder: builder),
    ),
  );
}

Widget _group(String title, List<Widget> rows, {String? foot}) => Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(left: 16, bottom: 8),
          child: Text(title.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, letterSpacing: 2, color: _dim)),
        ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .06),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: .07)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: Colors.white.withValues(alpha: .08)),
              rows[i],
            ],
          ]),
        ),
        if (foot != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(foot, style: const TextStyle(fontSize: 12.5, height: 1.45, color: _dim)),
          ),
      ]),
    );

Widget _row(String label, Widget trailing) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [Expanded(child: Text(label)), trailing]),
      ),
    );

Widget _switch(bool v, ValueChanged<bool>? onChanged) => Switch.adaptive(
      value: v,
      onChanged: onChanged,
      activeTrackColor: _switchOn,
    );

Widget _seg<T>(List<(T, String)> opts, T value, ValueChanged<T> onPick) => Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .1), borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (v, label) in opts)
          Semantics(
            selected: v == value,
            button: true,
            child: GestureDetector(
              onTap: () => onPick(v),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                constraints: const BoxConstraints(minHeight: 32),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(color: v == value ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(8)),
                child: Text(label,
                    style: TextStyle(fontSize: 14, fontWeight: v == value ? FontWeight.w500 : FontWeight.w400,
                        color: v == value ? const Color(0xFF0C1730) : Colors.white.withValues(alpha: .8))),
              ),
            ),
          ),
      ]),
    );

Widget _picker<T>(BuildContext context, String current, Map<T, String> options, T value, ValueChanged<T> onPick) =>
    PopupMenuButton<T>(
      initialValue: value,
      onSelected: onPick,
      color: const Color(0xFF1C2640),
      itemBuilder: (_) => [
        for (final e in options.entries) PopupMenuItem(value: e.key, child: Text(e.value, style: GoogleFonts.jost(color: Colors.white))),
      ],
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 44, maxWidth: MediaQuery.of(context).size.width * .5),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(current, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, color: _soft))),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right, size: 18, color: _soft),
        ]),
      ),
    );

// ------------------------------------------------------------------ settings
Future<void> showSettingsSheet(BuildContext context, HomePageState home) {
  final p = home.p;
  final search = TextEditingController();
  var results = <Place>[];
  var searching = false;

  return _sheet(context, (ctx, setSheet) {
    Future<void> update(VoidCallback f, {bool times = false}) async {
      f();
      setSheet(() {});
      await home.changed(times: times);
      setSheet(() {});
    }

    Future<void> doSearch(String q) async {
      if (q.trim().length < 2) return;
      setSheet(() => searching = true);
      try {
        final locs = await geo.locationFromAddress(q.trim());
        final found = <Place>[];
        for (final l in locs.take(5)) {
          final name = await HomePageState.placeName(l.latitude, l.longitude);
          found.add(Place(double.parse(l.latitude.toStringAsFixed(4)), double.parse(l.longitude.toStringAsFixed(4)), name.isEmpty ? q.trim() : name));
        }
        results = found;
      } catch (_) {
        results = [];
      }
      setSheet(() => searching = false);
    }

    final lat = p.place?.lat.abs() ?? 0;
    final latFoot = p.place == null
        ? 'Keeps Fajr and Isha sensible where twilight lingers, as in summer above about 45°.'
        : lat >= 45
            ? "You're at ${lat.toStringAsFixed(0)}° latitude, so this rule keeps Fajr and Isha sensible in summer."
            : 'Only matters above about 45° latitude, where twilight can last all night in summer.';

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 20),
            child: Row(children: [
              const Expanded(child: Text('Settings', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600))),
              TextButton(
                style: TextButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: .12), foregroundColor: Colors.white, shape: const StadiumBorder()),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Done'),
              ),
            ]),
          ),
          _group('Calculation', [
            _row('Method', _picker(ctx, kMethodShort[p.method] ?? p.method, {for (final e in kMethods.entries) e.key: e.value.name}, p.method,
                (v) => update(() => p.method = v, times: true))),
            _row('Asr', _seg<int>(const [(1, 'Standard'), (2, 'Hanafi')], p.asr, (v) => update(() => p.asr = v, times: true))),
            _row('High latitude', _picker(ctx, kHighLatLabels[p.highLat]!, kHighLatLabels, p.highLat, (v) => update(() => p.highLat = v, times: true))),
          ], foot: latFoot),
          _group('Location', [
            _row('Use current location', _switch(p.auto, (v) async {
              await update(() => p.auto = v);
              if (v) {
                await home.locate();
                setSheet(() {});
              }
            })),
            if (p.auto)
              _row(p.place?.name.isNotEmpty == true ? p.place!.name : 'Locating…', const SizedBox.shrink())
            else ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: doSearch,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: p.place?.name.isNotEmpty == true ? p.place!.name : 'Search a city…',
                    hintStyle: TextStyle(color: Colors.white.withValues(alpha: .45)),
                    suffixIcon: searching
                        ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                        : IconButton(icon: const Icon(Icons.search, color: _soft), onPressed: () => doSearch(search.text), tooltip: 'Search'),
                  ),
                ),
              ),
              for (final r in results)
                InkWell(
                  onTap: () async {
                    results = [];
                    search.clear();
                    home.locStatus = "Times are shown in this device's time zone.";
                    await update(() => p.place = r, times: true);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                    child: Row(children: [
                      const Icon(Icons.location_on_outlined, size: 18, color: _soft),
                      const SizedBox(width: 10),
                      Expanded(child: Text(r.name, style: const TextStyle(fontSize: 15))),
                    ]),
                  ),
                ),
            ],
          ], foot: home.locStatus.isEmpty ? null : home.locStatus),
          _group('Notifications', [
            _row('Prayer alerts', _switch(p.notify, (v) async {
              if (v && !await Notifier.instance.requestPermission()) {
                setSheet(() {});
                return;
              }
              await update(() => p.notify = v);
            })),
            _row('', TextButton(
              onPressed: () async {
                if (!p.notify) {
                  if (!await Notifier.instance.requestPermission()) return;
                  await update(() => p.notify = true);
                }
                await Notifier.instance.test();
              },
              child: const Text('Send a test alert', style: TextStyle(color: _switchOn, fontSize: 15)),
            )),
          ], foot: 'Tap the bell next to any prayer to choose its sound and reminder. Alerts are scheduled a week ahead, so they arrive even when AthanTime is closed. Open the app now and then to keep them topped up.'),
          _group('Display', [
            _row('Time format', _seg<bool>(const [(false, '12h'), (true, '24h')], p.use24h, (v) => update(() => p.use24h = v))),
          ]),
          const Center(child: Text('AthanTime 2.0 · Times are calculated on this device', style: TextStyle(fontSize: 12, color: Color(0x66FFFFFF)))),
        ]),
      ),
    );
  });
}

// ------------------------------------------------------------------ per-prayer alert
Future<void> showAlertSheet(BuildContext context, HomePageState home, String key) {
  final p = home.p;
  final todayP = home.today.firstWhere((x) => x.key == key);
  final isToday = todayP.time != null && todayP.time!.isAfter(home.now);
  final when = isToday ? todayP.time : home.tomorrow.firstWhere((x) => x.key == key).time;
  final name = kNames[key]!;

  return _sheet(context, (ctx, setSheet) {
    final a = p.alerts[key]!;
    Future<void> set(VoidCallback f) async {
      f();
      setSheet(() {});
      if (a.mode != AlertMode.off && !p.notify) {
        if (await Notifier.instance.requestPermission()) p.notify = true;
      }
      await home.changed();
      setSheet(() {});
    }

    Widget opt(AlertMode m, String title, String sub) {
      final sel = a.mode == m;
      return Semantics(
        selected: sel,
        inMutuallyExclusiveGroup: true,
        child: InkWell(
          onTap: () => set(() => a.mode = m),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(sub, style: const TextStyle(fontSize: 13, color: _dim)),
                  ]),
                ),
                Container(
                  width: 22, height: 22,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 1.5, color: sel ? _switchOn : Colors.white.withValues(alpha: .35))),
                  alignment: Alignment.center,
                  child: sel ? Container(width: 12, height: 12, decoration: const BoxDecoration(shape: BoxShape.circle, color: _switchOn)) : null,
                ),
              ]),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${isToday ? 'TODAY' : 'TOMORROW'} · ${home.plain(when)}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, letterSpacing: 2.2, color: _dim)),
            const SizedBox(height: 2),
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text('$name alert', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w600)),
              const SizedBox(width: 12),
              Text(kArabic[key]!, textDirection: TextDirection.rtl, style: GoogleFonts.amiri(fontSize: 22, color: Colors.white.withValues(alpha: .6))),
            ]),
          ]),
        ),
        const SizedBox(height: 20),
        _group('Sound', [
          opt(AlertMode.sound, 'Sound', 'Your phone’s notification sound'),
          opt(AlertMode.silent, 'Silent', 'Banner only, no sound'),
          opt(AlertMode.off, 'Off', 'No alert for $name'),
        ]),
        AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: a.mode == AlertMode.off ? .45 : 1,
          child: IgnorePointer(
            ignoring: a.mode == AlertMode.off,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Padding(
                padding: EdgeInsets.only(left: 16, bottom: 8),
                child: Text('REMIND ME BEFORE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, letterSpacing: 2, color: _dim)),
              ),
              Row(children: [
                for (final (i, l) in const [0, 5, 15, 30].indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      selected: a.lead == l,
                      button: true,
                      child: GestureDetector(
                        onTap: () => set(() => a.lead = l),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: a.lead == l ? Colors.white : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: a.lead == l ? Colors.white : Colors.white.withValues(alpha: .14)),
                          ),
                          child: Text(l == 0 ? 'None' : '$l min',
                              style: TextStyle(fontSize: 15, fontWeight: a.lead == l ? FontWeight.w600 : FontWeight.w400,
                                  color: a.lead == l ? const Color(0xFF0C1730) : Colors.white)),
                        ),
                      ),
                    ),
                  ),
                ],
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 52,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE6EAF5), foregroundColor: const Color(0xFF0C1730), shape: const StadiumBorder()),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Save', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          ),
        ),
      ]),
    );
  });
}
