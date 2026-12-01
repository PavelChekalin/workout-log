// ---------------------------------------------------------------------------
// Стартовый экран про данные (Этап 5, 01.12.2026).
// Показывается один раз после обновления: простыми словами объясняет, где
// живут записи, как они шифруются и как устроена синхронизация.
// ---------------------------------------------------------------------------

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings_screen.dart';

const String _seenKey = 'workout_data_notice_v1';

/// Нужно ли показать экран (вызывается при старте).
Future<bool> dataNoticeNeeded() async {
  final prefs = await SharedPreferences.getInstance();
  return !(prefs.getBool(_seenKey) ?? false);
}

class DataNoticeScreen extends StatelessWidget {
  final VoidCallback? onDone;
  const DataNoticeScreen({super.key, this.onDone});

  void _done(BuildContext context) {
    onDone?.call();
    // Если экрана нет в home (открыт через push) — закрываем.
    if (Navigator.canPop(context)) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('О ваших данных')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, 20 + MediaQuery.of(context).viewPadding.bottom + 48),
        children: [
          Icon(Icons.lock_outline, size: 56, color: cs.primary),
          const SizedBox(height: 16),
          Text('Ваши записи — только ваши',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          _line(cs, Icons.phone_android, 'Обычно всё хранится прямо в телефоне. '
              'Интернет приложению не нужен — работает даже без сети.'),
          _line(cs, Icons.qr_code_2, 'Когда вы вступаете в группу по QR, '
              'записи шифруются кодом группы. Код знаете только вы — '
              'на сервер он не отправляется.'),
          _line(cs, Icons.cloud_upload_outlined, 'На наш сервер уходит только '
              'зашифрованный «чемодан» — по защищённому соединению HTTPS. '
              'Сервер не может прочитать, что внутри.'),
          _line(cs, Icons.offline_bolt_outlined, 'Если сети нет — приложение '
              'работает как обычно, а отправка дождётся связи. '
              'Если на сервере запись свежее — она победит.'),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool(_seenKey, true);
              if (context.mounted) {
                await Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen()));
              }
            },
            child: const Text('Настроить синхронизацию'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool(_seenKey, true);
              if (context.mounted) _done(context);
            },
            child: const Text('Понятно, потом'),
          ),
        ],
      ),
    );
  }

  Widget _line(ColorScheme cs, IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: cs.primary, size: 24),
            const SizedBox(width: 14),
            Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
          ],
        ),
      );
}
