// ---------------------------------------------------------------------------
// Экран «Группа» (Этап 4, 01.12.2026).
//
// У каждого телефона есть стабильный ID и код группы. Свой QR показывает
// ID + код; чужой QR scanning'ом читаем камерой и вступаем в его группу.
// «Выход» убирает код группы, но НЕ трогает локальные записи тренировок.
// Пароль группы (ключ шифрования) в QR не кладём — только устно.
// ---------------------------------------------------------------------------

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'data.dart';
import 'sync.dart';

/// Формат строки QR: WLG1|base64(JSON). Префикс отличает наш QR от чужих
/// (например, от QR «Моста»).
class GroupQr {
  static const prefix = 'WLG1|';

  final String code;
  final String memberId;

  const GroupQr({required this.code, required this.memberId});

  String encode() {
    final json = jsonEncode({'c': code, 'm': memberId});
    return prefix + base64Url.encode(utf8.encode(json));
  }

  /// null — это не наш QR или он испорчен.
  static GroupQr? tryDecode(String raw) {
    final text = raw.trim();
    if (!text.startsWith(prefix)) return null;
    try {
      final json = utf8.decode(base64Url.decode(text.substring(prefix.length)));
      final root = jsonDecode(json) as Map<String, dynamic>;
      final code = root['c']?.toString().trim() ?? '';
      final member = root['m']?.toString().trim() ?? '';
      if (code.isEmpty || member.isEmpty) return null;
      return GroupQr(code: code, memberId: member);
    } catch (_) {
      return null;
    }
  }
}

/// Экран группы: код, ID, свой QR, сканер и выход.
class GroupScreen extends StatefulWidget {
  const GroupScreen({super.key});

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> {
  final repo = Repository.instance;

  ColorScheme get _cs => Theme.of(context).colorScheme;

  @override
  Widget build(BuildContext context) {
    final inGroup = repo.groupCode.isNotEmpty;
    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('Группа')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 16 + MediaQuery.of(context).viewPadding.bottom + 48),
        children: [
          Card(
            color: _cs.surfaceContainerHigh,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Код группы',
                      style: TextStyle(fontSize: 12, color: _cs.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  Text(inGroup ? repo.groupCode : 'Вы не в группе',
                      style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: inGroup ? _cs.primary : _cs.onSurfaceVariant)),
                  const SizedBox(height: 14),
                  Text('Мой ID',
                      style: TextStyle(fontSize: 12, color: _cs.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  Text(_shortId(repo.memberId),
                      style: const TextStyle(
                          fontFamily: 'monospace', fontSize: 14)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Покажите свой QR другу — он вступит в вашу группу. '
            'Или отсканируйте его QR, чтобы вступить в его группу.',
            style: TextStyle(color: _cs.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: inGroup ? _showMyQr : null,
            icon: const Icon(Icons.qr_code),
            label: const Text('Показать мой QR'),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: _scanQr,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Сканировать QR группы'),
          ),
          const SizedBox(height: 8),
          if (inGroup) ...[
            OutlinedButton.icon(
              onPressed: _syncNow,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: const Text('Отправить копию на сервер'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _pullFromServer,
              icon: const Icon(Icons.cloud_download_outlined),
              label: const Text('Забрать свежую копию с сервера'),
            ),
            const SizedBox(height: 8),
          ],
          if (inGroup)
            OutlinedButton.icon(
              onPressed: _confirmLeave,
              icon: const Icon(Icons.logout),
              label: const Text('Выйти из группы'),
            ),
          const SizedBox(height: 16),
          Text(
            'Записи тренировок при выходе не удаляются. Пароль группы '
            '(ключ шифрования) задаётся в Настройках и в QR не передаётся — '
            'сообщите его друзьям устно.',
            style: TextStyle(fontSize: 12, color: _cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  /// Короткая форма ID: первые 8 символов (на экране и в QR — полный).
  static String _shortId(String id) => id.length > 8 ? id.substring(0, 8) : id;

  void _showMyQr() {
    final payload = GroupQr(code: repo.groupCode, memberId: repo.memberId).encode();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('QR группы ${repo.groupCode}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              QrImageView(
                data: payload,
                version: QrVersions.auto,
                size: 240,
                backgroundColor: Colors.white,
              ),
              const SizedBox(height: 8),
              Text(_shortId(repo.memberId),
                  style: const TextStyle(fontFamily: 'monospace')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Закрыть')),
        ],
      ),
    );
  }

  Future<void> _scanQr() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const _GroupQrScanner()),
    );
    if (code == null || !mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Вступить в группу?'),
        content: Text('Код группы: $code\n\nВаши записи останутся на телефоне.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Вступить')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await repo.joinGroup(code);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Вы в группе $code')));
  }

  Future<void> _syncNow() async {
    final res = await SyncService.instance.push(repo);
    if (!mounted) return;
    if (res.ok) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Копия отправлена (зашифрована)')));
      return;
    }
    if (res.conflict) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('На сервере свежее — заберите копию кнопкой ниже')));
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(res.error)));
  }

  /// Забрать свежую копию: расшифровать кодом группы и заменить локальную.
  Future<void> _pullFromServer() async {
    final got = await SyncService.instance.pull(repo);
    if (got == null || !mounted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('На сервере нет копии или нет связи')));
      }
      return;
    }
    final (blob, updated) = got;
    if (updated <= repo.lastUpdatedMs) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Локальная копия не старше серверной')));
      return;
    }
    final plain = decryptForSync(blob, repo.groupCode);
    if (plain == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не расшифровалось — проверьте код группы')));
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Забрать свежую копию?'),
        content: const Text('Текущие записи на телефоне будут ЗАМЕНЕНЫ копией с сервера.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Заменить')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    if (repo.importJson(plain)) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Копия с сервера загружена')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Файл повреждён — ничего не изменено')));
    }
  }

  Future<void> _confirmLeave() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Выйти из группы?'),
        content: const Text(
            'Код группы будет удалён. Все записи тренировок останутся.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Выйти')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await repo.leaveGroup();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Вы вышли из группы — записи целы')));
  }
}

/// Экран камеры: читаем QR и возвращаем код нашей группы.
class _GroupQrScanner extends StatefulWidget {
  const _GroupQrScanner();

  @override
  State<_GroupQrScanner> createState() => _GroupQrScannerState();
}

class _GroupQrScannerState extends State<_GroupQrScanner> {
  bool _handled = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Наведите камеру на QR')),
      body: MobileScanner(
        onDetect: (capture) {
          if (_handled) return;
          final raw = capture.barcodes.firstOrNull?.rawValue;
          if (raw == null) return;
          final parsed = GroupQr.tryDecode(raw);
          if (parsed == null) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('Это не QR группы Журнала тренировок')));
            _handled = true;
            Future.delayed(const Duration(seconds: 2), () {
              if (mounted) setState(() => _handled = false);
            });
            return;
          }
          _handled = true;
          Navigator.pop(context, parsed.code);
        },
      ),
    );
  }
}
