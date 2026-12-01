// ---------------------------------------------------------------------------
// Синхронизация (Этап 5, 01.12.2026).
//
// Данные шифруются на телефоне ключом из КОДА ГРУППЫ (тот же замок sha256x,
// что и в файлах обмена). Сервер получает только шифрованный blob и хэш кода
// (gid) — сам код и пароль серверу НЕизвестны. HTTPS с доверием только к
// нашему сертификату. Без сети всё работает локально, отправка откладывается.
// Конфликт: побеждает более свежая запись (больше updated).
// ---------------------------------------------------------------------------

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';

/// Адрес нашего отдельного сервиса (не трогает taro).
const String kSyncUrl = 'https://191.101.236.171:8443';

/// Отпечаток сертификата — доверяем ТОЛЬКО ему, остальные отклоняем.
const String kSyncCertFingerprint =
    '13:F0:B9:B5:1C:9C:48:D6:66:D4:24:AC:49:94:49:78:1A:33:A9:91:AD:A9:16:A4:29:E3:07:6B:5F:94:39:73';

const String _pendingKey = 'workout_sync_pending';
const String _lastErrorKey = 'workout_sync_last_error';

/// Хэш кода группы: сервер не знает код, только gid.
String syncGid(String groupCode) =>
    sha256.convert(utf8.encode(groupCode.trim().toUpperCase())).toString();

// ---------- Замок sha256x (та же схема, что в transfer.dart) ----------

Uint8List _keystream(String password, Uint8List salt, int length) {
  final out = BytesBuilder();
  var counter = 0;
  while (out.length < length) {
    final block = sha256.convert([
      ...utf8.encode(password),
      ...salt,
      counter & 0xFF,
      (counter >> 8) & 0xFF,
      (counter >> 16) & 0xFF,
      (counter >> 24) & 0xFF,
    ]).bytes;
    out.add(block);
    counter++;
  }
  return Uint8List.fromList(out.takeBytes().sublist(0, length));
}

List<int> _checkBytes(String password, Uint8List salt) =>
    sha256.convert([...utf8.encode(password), ...salt, 87, 77]).bytes
        .take(8)
        .toList();

/// Зашифровать JSON журнала кодом группы.
String encryptForSync(String plain, String groupCode) {
  final rnd = Random.secure();
  final salt = Uint8List.fromList(List<int>.generate(16, (_) => rnd.nextInt(256)));
  final bytes = utf8.encode(plain);
  final key = _keystream(groupCode, salt, bytes.length);
  final xored = List<int>.generate(bytes.length, (i) => bytes[i] ^ key[i]);
  return jsonEncode({
    'enc': 'sha256x',
    'salt': base64Encode(salt),
    'check': base64Encode(_checkBytes(groupCode, salt)),
    'data': base64Encode(xored),
  });
}

/// Расшифровать blob. null — код группы не подошёл.
String? decryptForSync(String raw, String groupCode) {
  try {
    final root = jsonDecode(raw) as Map<String, dynamic>;
    final salt = base64Decode(root['salt'] as String);
    if (base64Encode(_checkBytes(groupCode, salt)) != root['check']) return null;
    final bytes = base64Decode(root['data'] as String);
    final key = _keystream(groupCode, salt, bytes.length);
    return utf8.decode(List<int>.generate(bytes.length, (i) => bytes[i] ^ key[i]));
  } catch (_) {
    return null;
  }
}

/// Результат отправки.
class PushResult {
  final bool ok;
  final bool conflict;
  final String error;
  final String? remoteBlob;
  final int? remoteUpdated;
  const PushResult(this.ok, this.conflict, this.error,
      [this.remoteBlob, this.remoteUpdated]);
  const PushResult.success()
      : ok = true,
        conflict = false,
        error = '',
        remoteBlob = null,
        remoteUpdated = null;
  const PushResult.offline(String why)
      : ok = false,
        conflict = false,
        error = why,
        remoteBlob = null,
        remoteUpdated = null;
}

class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  HttpClient _client() {
    final ctx = SecurityContext();
    final client = HttpClient(context: ctx)
      ..connectionTimeout = const Duration(seconds: 10)
      // Доверяем только нашему серту по отпечатку.
      ..badCertificateCallback = (X509Certificate cert, String host, int port) =>
          sha256.convert(cert.der).toString().toUpperCase() ==
          kSyncCertFingerprint.replaceAll(':', '');
    return client;
  }

  Future<bool> get pending async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_pendingKey) ?? false;
  }

  Future<String> get lastError async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastErrorKey) ?? '';
  }

  Future<void> _mark(bool ok, String error) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_pendingKey, !ok);
    if (error.isEmpty) {
      await prefs.remove(_lastErrorKey);
    } else {
      await prefs.setString(_lastErrorKey, error);
    }
  }

  /// Отправить текущую копию журнала. Ключ — код группы.
  Future<PushResult> push(Repository repo) async {
    final code = repo.groupCode;
    if (code.isEmpty) {
      return const PushResult.offline('Нет кода группы');
    }
    final blob = encryptForSync(repo.exportJson(), code);
    final gid = syncGid(code);
    final body = jsonEncode({
      'gid': gid,
      'updated': repo.lastUpdatedMs,
      'blob': blob,
      'member': repo.memberId,
    });
    try {
      final client = _client();
      final req = await client.postUrl(Uri.parse('$kSyncUrl/wl/push'));
      req.headers.contentType = ContentType.json;
      req.write(body);
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      client.close();
      if (res.statusCode == 200) {
        await _mark(true, '');
        return const PushResult.success();
      }
      if (res.statusCode == 409) {
        final root = jsonDecode(text) as Map<String, dynamic>;
        await _mark(false, 'На сервере более свежая запись');
        return PushResult(false, true, 'На сервере более свежая запись',
            root['blob']?.toString(), (root['updated'] as num?)?.toInt());
      }
      await _mark(false, 'Ошибка сервера: ${res.statusCode}');
      return PushResult.offline('Ошибка сервера: ${res.statusCode}');
    } catch (e) {
      await _mark(false, 'Нет связи');
      return const PushResult.offline('Нет связи — отправим позже');
    }
  }

  /// Забрать blob с сервера (расшифровывает вызывающая сторона).
  Future<(String blob, int updated)?> pull(Repository repo) async {
    final code = repo.groupCode;
    if (code.isEmpty) return null;
    try {
      final client = _client();
      final req = await client.getUrl(
          Uri.parse('$kSyncUrl/wl/pull?gid=${syncGid(code)}'));
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      client.close();
      if (res.statusCode != 200) return null;
      final root = jsonDecode(text) as Map<String, dynamic>;
      return (root['blob'] as String, (root['updated'] as num).toInt());
    } catch (_) {
      return null;
    }
  }

  /// Проверка связи (для экрана настроек).
  Future<bool> health() async {
    try {
      final client = _client();
      final req = await client.getUrl(Uri.parse('$kSyncUrl/wl/health'));
      final res = await req.close();
      await res.drain<void>();
      client.close();
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Отложенная отправка при старте/возврате в приложение.
  Future<PushResult> flushIfPending(Repository repo) async {
    if (!await pending) return const PushResult.success();
    return push(repo);
  }
}
