// ---------------------------------------------------------------------------
// Обмен ФАЙЛАМИ (правка 21.10.2026): экспорт/импорт файлом вдобавок к
// текстовому способу + отдельный файл одной тренировки для группы.
//
// Файл — обычный JSON с меткой:
//   {"wm_file":1,"kind":"history"|"workout","group":"СБ","purpose":"Диме",
//    "date":"2026-10-21","data":{...}}
// kind=history — вся история (при импорте ЗАМЕНЯЕТ данные, как текст).
// kind=workout — одна тренировка (при импорте ВЛИВАЕТСЯ в журнал).
//
// Если задан пароль группы — данные запираются ("enc":"sha256x"): посторонний
// ридер без пароля не прочтёт. Пароль в сам файл НЕ пишется.
// ---------------------------------------------------------------------------

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'data.dart';
import 'trainer_data.dart';

/// Файл заперт паролем, а пароль не передан.
class TransferPasswordNeeded implements Exception {}

/// Пароль передан, но не подошёл.
class TransferPasswordWrong implements Exception {}

/// Разобранный файл обмена.
class TransferFile {
  /// 'history' (вся история) | 'workout' (одна тренировка).
  final String kind;

  /// Данные в виде JSON-строки (стандартный JSON приложения).
  final String data;

  /// Метки файла (опционально): группа и кому предназначен.
  final String? group;
  final String? purpose;

  /// Дата тренировки 'yyyy-MM-dd' (только для kind=workout).
  final String? date;

  const TransferFile({
    required this.kind,
    required this.data,
    this.group,
    this.purpose,
    this.date,
  });

  DateTime? get dateAsDate =>
      date == null ? null : DateTime.tryParse(date!);
}

// ---------------------------------------------------------------------------
// Шифрование «замком» на пароле группы
//
// Не криптозащита уровня банка — обычный замок: посторонний ридер не
// прочитает без пароля. Ключевой поток — блоки sha256(пароль+счётчик),
// накладываемые XOR на данные. Пароль сверяется отдельной пометкой, чтобы
// понять «пароль не тот» без мусора на выходе.
// ---------------------------------------------------------------------------

/// Ключевой поток длиной [length] из блоков sha256(пароль+счётчик).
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

/// Пометка верного пароля (8 байт от ключа).
List<int> _checkBytes(String password, Uint8List salt) =>
    sha256.convert([...utf8.encode(password), ...salt, 87, 77]).bytes
        .take(8)
        .toList();

Map<String, dynamic> _encryptData(String plain, String password) {
  final rnd = Random.secure();
  final salt =
      Uint8List.fromList(List<int>.generate(16, (_) => rnd.nextInt(256)));
  final bytes = utf8.encode(plain);
  final key = _keystream(password, salt, bytes.length);
  final xored = List<int>.generate(bytes.length, (i) => bytes[i] ^ key[i]);
  return {
    'enc': 'sha256x',
    'salt': base64Encode(salt),
    'check': base64Encode(_checkBytes(password, salt)),
    'data': base64Encode(xored),
  };
}

/// Расшифровать данные файла. null — пароль не подошёл.
String? _decryptData(Map root, String password) {
  try {
    final salt = base64Decode(root['salt'] as String);
    final expect = root['check'] as String;
    if (base64Encode(_checkBytes(password, salt)) != expect) return null;
    final bytes = base64Decode(root['data'] as String);
    final key = _keystream(password, salt, bytes.length);
    final out = List<int>.generate(bytes.length, (i) => bytes[i] ^ key[i]);
    return utf8.decode(out);
  } catch (_) {
    return null;
  }
}

// ---------------------------------------------------------------------------
// Сборка файлов
// ---------------------------------------------------------------------------

String _wrap({
  required String kind,
  required String data,
  String? group,
  String? purpose,
  String? date,
  String? password,
}) {
  final out = <String, dynamic>{'wm_file': 1, 'kind': kind};
  if (group != null && group.trim().isNotEmpty) {
    out['group'] = group.trim();
  }
  if (purpose != null && purpose.trim().isNotEmpty) {
    out['purpose'] = purpose.trim();
  }
  if (date != null) out['date'] = date;
  if (password != null && password.isNotEmpty) {
    out.addAll(_encryptData(data, password));
  } else {
    out['data'] = jsonDecode(data);
  }
  return const JsonEncoder.withIndent('  ').convert(out);
}

/// Файл всей истории (полная копия журнала, метки group/purpose — опционально).
String buildHistoryJson(Repository repo,
    {String? group, String? purpose, String? password}) {
  return _wrap(
    kind: 'history',
    data: repo.exportJson(),
    group: group,
    purpose: purpose,
    date: isoDate(DateTime.now()),
    password: password,
  );
}

/// Файл ОДНОЙ тренировки [date]: участники и упражнения, где есть подходы,
/// сами подходы, заметка и время тренировки за эту дату.
String buildWorkoutJson(Repository repo, DateTime date,
    {String? group, String? purpose, String? password}) {
  final d = isoDate(date);
  final sessions =
      repo.sessions.where((s) => s.date == d && s.sets.isNotEmpty).toList();
  final exIds = sessions.map((s) => s.exerciseId).toSet();
  final pIds = sessions.map((s) => s.personId).toSet();
  final data = {
    'people': repo.people
        .where((p) => pIds.contains(p.id))
        .map((e) => e.toJson())
        .toList(),
    'exercises': repo.exercises
        .where((e) => exIds.contains(e.id))
        .map((e) => e.toJson())
        .toList(),
    'sessions': sessions.map((e) => e.toJson()).toList(),
    'notes': {
      if (repo.notes[d] != null) d: repo.notes[d],
    },
    'trainer': {
      'workouts': {
        if (repo.workouts[d] != null) d: repo.workouts[d]!.toJson(),
      },
    },
  };
  return _wrap(
    kind: 'workout',
    data: jsonEncode(data),
    group: group,
    purpose: purpose,
    date: d,
    password: password,
  );
}

// ---------------------------------------------------------------------------
// Разбор файла
// ---------------------------------------------------------------------------

/// Разобрать файл обмена. Бросает FormatException («это не наш файл»),
/// TransferPasswordNeeded (нужен пароль) или TransferPasswordWrong.
TransferFile parseTransferFile(String raw, {String? password}) {
  dynamic root;
  try {
    root = jsonDecode(raw);
  } catch (_) {
    throw const FormatException('Это не файл Журнала тренировок');
  }
  if (root is! Map || root['wm_file'] != 1) {
    throw const FormatException('Это не файл Журнала тренировок');
  }
  var data = root['data'];
  if (root['enc'] != null) {
    if (password == null || password.isEmpty) throw TransferPasswordNeeded();
    final text = _decryptData(root, password);
    if (text == null) throw TransferPasswordWrong();
    data = jsonDecode(text);
  }
  if (data is! Map) {
    throw const FormatException('В файле нет данных');
  }
  return TransferFile(
    kind: root['kind'] == 'workout' ? 'workout' : 'history',
    data: jsonEncode(data),
    group: root['group']?.toString(),
    purpose: root['purpose']?.toString(),
    date: root['date']?.toString(),
  );
}

// ---------------------------------------------------------------------------
// Вливание одной тренировки (kind=workout)
//
// Участники и упражнения ищутся по ИМЕНИ: нашлись — используем свои, нет —
// добавляем. Подходы за дату переносятся, только если у нас по этому
// человеку+упражнению за дату ещё пусто (чужие записи не затираем).
// ---------------------------------------------------------------------------

/// Влить тренировку из файла [f] в журнал. Возвращает строку-отчёт.
String mergeWorkout(Repository repo, TransferFile f) {
  final root = jsonDecode(f.data) as Map<String, dynamic>;
  var addedPeople = 0;
  var addedExercises = 0;
  var addedSets = 0;
  var skipped = 0;
  var addedNote = false;
  var addedTime = false;

  // Люди — по имени.
  final personByName = {for (final p in repo.people) p.name: p};
  for (final pj in (root['people'] as List? ?? const [])) {
    final m = (pj as Map).cast<String, dynamic>();
    final name = m['name'] as String? ?? '';
    if (name.isEmpty || personByName.containsKey(name)) continue;
    final p = repo.addPerson(name);
    personByName[name] = p;
    addedPeople++;
  }

  // Упражнения — по имени.
  final exByName = {for (final e in repo.exercises) e.name: e};
  for (final ej in (root['exercises'] as List? ?? const [])) {
    final m = (ej as Map).cast<String, dynamic>();
    final name = m['name'] as String? ?? '';
    if (name.isEmpty || exByName.containsKey(name)) continue;
    final e = repo.addExercise(
      name,
      ((m['weekdays'] as List?) ?? const [])
          .map((d) => (d as num).toInt())
          .toSet(),
      techId: m['tech'] as String?,
    );
    exByName[name] = e;
    addedExercises++;
  }

  // Сопоставление id из файла с нашими объектами.
  final pMap = <String, Person>{};
  for (final pj in (root['people'] as List? ?? const [])) {
    final m = (pj as Map).cast<String, dynamic>();
    final p = personByName[m['name'] as String? ?? ''];
    if (p != null && m['id'] is String) pMap[m['id'] as String] = p;
  }
  final eMap = <String, Exercise>{};
  for (final ej in (root['exercises'] as List? ?? const [])) {
    final m = (ej as Map).cast<String, dynamic>();
    final e = exByName[m['name'] as String? ?? ''];
    if (e != null && m['id'] is String) eMap[m['id'] as String] = e;
  }

  // Подходы за дату.
  final dateStr = f.date;
  final date = dateStr == null ? null : DateTime.tryParse(dateStr);
  if (date != null) {
    for (final sj in (root['sessions'] as List? ?? const [])) {
      final m = (sj as Map).cast<String, dynamic>();
      final p = pMap[m['personId'] as String? ?? ''];
      final e = eMap[m['exerciseId'] as String? ?? ''];
      if (p == null || e == null) continue;
      final sets = ((m['sets'] as List?) ?? const [])
          .map((s) => SetEntry.fromJson((s as Map).cast<String, dynamic>()))
          .toList();
      if (sets.isEmpty) continue;
      final local = repo.sessionFor(date, e.id, p.id);
      if (local != null && local.sets.isNotEmpty) {
        skipped++;
        continue;
      }
      final target = repo.sessionForOrNew(date, e.id, p.id);
      target.sets.addAll(sets.map((s) => SetEntry(s.weight, s.reps)));
      addedSets += sets.length;
    }

    // Заметка за дату — если у нас пусто.
    final notesMap = root['notes'];
    if (notesMap is Map && repo.noteFor(date) == null) {
      final n = notesMap[dateStr]?.toString();
      if (n != null && n.trim().isNotEmpty) {
        repo.setNote(date, n);
        addedNote = true;
      }
    }

    // Время тренировки — если у нас нет.
    final tr = root['trainer'];
    if (tr is Map && dateStr != null) {
      final w = tr['workouts'];
      if (w is Map &&
          w[dateStr] is Map &&
          repo.workoutOn(date) == null) {
        repo.workouts[dateStr] =
            WorkoutTime.fromJson((w[dateStr] as Map).cast<String, dynamic>());
        addedTime = true;
      }
    }
    repo.save();
  }

  final parts = <String>[
    'участников добавили: $addedPeople',
    'упражнений добавили: $addedExercises',
    'подходов влито: $addedSets',
  ];
  if (skipped > 0) parts.add('пропущено (уже записано): $skipped');
  if (addedNote) parts.add('заметка перенесена');
  if (addedTime) parts.add('время тренировки перенесено');
  return parts.join(', ');
}
