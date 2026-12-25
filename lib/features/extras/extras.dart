import 'dart:convert';

import 'package:hiddify/features/extras/presets.dart';
import 'package:hiddify/features/profile/data/profile_data_providers.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/features/stats/notifier/stats_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _daysKey = 'extras_traffic_days'; // {"2027-01-01": [up, down]}
const _lastKey = 'extras_traffic_last'; // [upTotal, downTotal]

final trafficRecorderProvider = Provider<void>((ref) {
  SharedPreferences? prefs;
  SharedPreferences.getInstance().then((p) => prefs = p);
  ref.listen(statsNotifierProvider, (_, next) {
    final p = prefs;
    final s = next.asData?.value;
    if (p == null || s == null) return;
    final now = [s.uplinkTotal.toInt(), s.downlinkTotal.toInt()];
    final last = (jsonDecode(p.getString(_lastKey) ?? '[0,0]') as List).cast<int>();
    final days = jsonDecode(p.getString(_daysKey) ?? '{}') as Map<String, dynamic>;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final old = (days[today] as List?)?.cast<int>() ?? [0, 0];
    // totals restart from zero when the core restarts
    days[today] = [for (var i = 0; i < 2; i++) old[i] + (now[i] >= last[i] ? now[i] - last[i] : now[i])];
    p.setString(_daysKey, jsonEncode(days));
    p.setString(_lastKey, jsonEncode(now));
  });
});

class ExtrasPage extends StatelessWidget {
  const ExtrasPage({super.key});

  @override
  Widget build(BuildContext context) {
    Widget tile(String title, Widget page) => ListTile(
      title: Text(title),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('امکانات بیشتر')),
      body: ListView(children: [tile('ادغام پروفایل‌ها', const MergePage()), tile('تاریخچه مصرف', const HistoryPage()), tile('گروه‌های مسیریابی آماده', const PresetsPage())]),
    );
  }
}

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  String _mb(int b) => '${(b / 1048576).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('تاریخچه مصرف')),
    body: FutureBuilder(
      future: SharedPreferences.getInstance(),
      builder: (context, snap) {
        final days = jsonDecode(snap.data?.getString(_daysKey) ?? '{}') as Map<String, dynamic>;
        final keys = (days.keys.toList()..sort()).reversed.take(30).toList();
        int sum(String k) => (days[k] as List).cast<int>().fold(0, (a, b) => a + b);
        final max = keys.fold(1, (m, k) => sum(k) > m ? sum(k) : m);
        return ListView(
          children: [
            for (final k in keys)
              ListTile(
                title: Text('$k  •  ${_mb(sum(k))}'),
                subtitle: LinearProgressIndicator(value: sum(k) / max),
              ),
          ],
        );
      },
    ),
  );
}

class MergePage extends ConsumerStatefulWidget {
  const MergePage({super.key});

  @override
  ConsumerState<MergePage> createState() => _MergeState();
}

class _MergeState extends ConsumerState<MergePage> {
  final _picked = <String>{};
  late final Future<List<ProfileEntity>> _profiles = _load();
  bool _busy = false;

  Future<List<ProfileEntity>> _load() async {
    final repo = await ref.read(profileRepositoryProvider.future);
    return (await repo.watchAll().first).getOrElse((_) => []);
  }

  Future<void> _merge() async {
    setState(() => _busy = true);
    var message = 'پروفایل ادغام‌شده ساخته شد';
    try {
      final repo = await ref.read(profileRepositoryProvider.future);
      final result = <String, List<Map<String, dynamic>>>{'outbounds': [], 'endpoints': []};
      final seen = <String>{};
      final tags = <String>{};
      for (final id in _picked) {
        final raw = (await repo.getRawConfig(id).run()).getOrElse((l) => throw l);
        final config = jsonDecode(raw) as Map<String, dynamic>;
        final renamed = <String, String>{};
        final added = <Map<String, dynamic>>[];
        for (final section in result.keys) {
          for (final item in (config[section] as List? ?? [])) {
            final o = Map<String, dynamic>.of(item as Map<String, dynamic>);
            // groups and built-ins are generated again by the core
            if (o.containsKey('outbounds') || const ['direct', 'block', 'dns'].contains(o['type'])) continue;
            final tag = o['tag'] as String;
            if (!seen.add(jsonEncode({...o}..remove('tag')))) continue; // duplicate server
            var unique = tag;
            for (var n = 2; !tags.add(unique); n++) {
              unique = '$tag $n';
            }
            renamed[tag] = unique;
            o['tag'] = unique;
            result[section]!.add(o);
            added.add(o);
          }
        }
        for (final o in added) {
          if (renamed[o['detour']] case final String t) o['detour'] = t;
        }
      }
      result.removeWhere((_, v) => v.isEmpty);
      (await repo.addLocal(jsonEncode(result), userOverride: const UserOverride(name: 'Merged')).run())
          .getOrElse((l) => throw l);
    } catch (e) {
      message = 'خطا: $e';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ادغام پروفایل‌ها')),
    body: FutureBuilder(
      future: _profiles,
      builder: (context, snap) => ListView(
        children: [
          for (final p in snap.data ?? <ProfileEntity>[])
            CheckboxListTile(
              title: Text(p.name),
              value: _picked.contains(p.id),
              onChanged: (v) => setState(() => v! ? _picked.add(p.id) : _picked.remove(p.id)),
            ),
        ],
      ),
    ),
    floatingActionButton: _picked.length < 2 || _busy
        ? null
        : FloatingActionButton.extended(onPressed: _merge, label: const Text('ادغام')),
  );
}
