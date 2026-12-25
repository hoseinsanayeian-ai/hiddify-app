import 'package:hiddify/features/route_rules/notifier/rules_notifier.dart';
import 'package:hiddify/hiddifycore/generated/v2/config/route_rule.pb.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

const _url = 'https://raw.githubusercontent.com/SagerNet/sing-geosite/rule-set/geosite-';

const _presets = {
  'YouTube': 'youtube', 'Telegram': 'telegram', 'Instagram': 'instagram', 'WhatsApp': 'whatsapp',
  'TikTok': 'tiktok', 'Netflix': 'netflix', 'Google': 'google', 'Google Play': 'google-play',
  'Google FCM': 'googlefcm', 'Google Gemini': 'google-gemini', 'OpenAI': 'openai', 'Claude': 'anthropic',
  'GitHub': 'github', 'Apple': 'apple', 'Microsoft': 'microsoft', 'Bing': 'bing',
  'OneDrive': 'onedrive', 'Game': 'category-games',
};

// the Telegram apps connect by IP, so domains alone miss them
const _telegramIps = [
  '91.108.4.0/22', '91.108.8.0/22', '91.108.12.0/22', '91.108.16.0/22', '91.108.20.0/22',
  '91.108.56.0/22', '91.105.192.0/23', '149.154.160.0/20', '185.76.151.0/24',
  '2001:b28:f23d::/48', '2001:b28:f23f::/48', '2001:67c:4e8::/48',
];

const _labels = {'proxy': 'پروکسی', 'direct': 'مستقیم', 'block': 'مسدود', 'off': 'خاموش'};
const _outbounds = {'proxy': Outbound.proxy, 'direct': Outbound.direct, 'block': Outbound.block};

class PresetsPage extends ConsumerWidget {
  const PresetsPage({super.key});

  Future<void> _set(WidgetRef ref, String title, String choice) async {
    final notifier = ref.read(rulesNotifierProvider.notifier);
    final names = ['$title (preset)', '$title IP (preset)'];
    // list orders are renumbered after each delete, so look the rule up again every time
    for (final name in names) {
      for (final old in ref.read(rulesNotifierProvider).where((r) => r.name == name).toList()) {
        final current = ref.read(rulesNotifierProvider).where((r) => r.name == old.name).firstOrNull;
        if (current != null) await notifier.deleteRule(current.listOrder);
      }
    }
    final outbound = _outbounds[choice];
    if (outbound == null) return;
    await notifier.addRule(Rule(name: names[0], outbound: outbound, ruleSets: ['$_url${_presets[title]}.srs']));
    if (title == 'Telegram') {
      await notifier.addRule(Rule(name: names[1], outbound: outbound, ipCidrs: _telegramIps));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(rulesNotifierProvider);
    String choiceOf(String title) {
      final rule = rules.where((r) => r.name == '$title (preset)').firstOrNull;
      return _outbounds.entries.where((e) => e.value == rule?.outbound).firstOrNull?.key ?? 'off';
    }

    return Scaffold(
      appBar: AppBar(title: const Text('گروه‌های مسیریابی آماده')),
      body: ListView(
        children: [
          for (final title in _presets.keys)
            ListTile(
              title: Text(title),
              trailing: PopupMenuButton<String>(
                onSelected: (choice) => _set(ref, title, choice),
                itemBuilder: (_) => [for (final e in _labels.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
                child: Text(_labels[choiceOf(title)]!),
              ),
            ),
        ],
      ),
    );
  }
}
