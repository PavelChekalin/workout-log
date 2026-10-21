// Тесты файлового обмена (правка 21.10.2026): метки файла, пароль,
// вливание одной тренировки.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workoutlog/data.dart';
import 'package:workoutlog/transfer.dart';

Repository newRepo() {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final repo = Repository.instance;
  repo.people.clear();
  repo.exercises.clear();
  repo.sessions.clear();
  repo.videos.clear();
  repo.notes.clear();
  repo.workouts.clear();
  repo.summaries.clear();
  repo.trainerProfiles.clear();
  return repo;
}

void main() {
  test('файл истории имеет метку wm_file и kind=history', () {
    final repo = newRepo();
    final text = buildHistoryJson(repo);
    final root = jsonDecode(text) as Map<String, dynamic>;
    expect(root['wm_file'], 1);
    expect(root['kind'], 'history');
    expect(root['data'], isA<Map>());
  });

  test('разбор файла истории возвращает данные приложения', () {
    final repo = newRepo();
    final text = buildHistoryJson(repo, group: 'СБ', purpose: 'Дима');
    final f = parseTransferFile(text);
    expect(f.kind, 'history');
    expect(f.group, 'СБ');
    expect(f.purpose, 'Дима');
    // data — стандартный JSON приложения: разбирается и грузится.
    expect(repo.importJson(f.data), isTrue);
  });

  test('чужой текст — не наш файл', () {
    expect(() => parseTransferFile('просто текст'), throwsFormatException);
    expect(() => parseTransferFile('{"a":1}'), throwsFormatException);
  });

  test('файл с паролем: без пароля просит, неверный пароль ругается', () {
    final repo = newRepo();
    final text = buildHistoryJson(repo, password: 'секрет');
    expect(() => parseTransferFile(text), throwsA(isA<TransferPasswordNeeded>()));
    expect(
        () => parseTransferFile(text, password: 'не тот'),
        throwsA(isA<TransferPasswordWrong>()));
    final ok = parseTransferFile(text, password: 'секрет');
    expect(ok.kind, 'history');
  });

  test('шифр: данные в закрытом файле не читаются глазами', () {
    final repo = newRepo();
    final text = buildHistoryJson(repo, password: 'секрет');
    expect(text.contains('people'), isFalse);
    expect(text.contains('"enc"'), isTrue);
  });

  test('файл тренировки: вливание добавляет записи, ничего не затирая', () {
    final repo = newRepo();
    final p = repo.addPerson('Паша');
    final e = repo.addExercise('Жим лёжа', {1, 3, 5});
    final date = DateTime(2026, 10, 20);
    final s = repo.sessionForOrNew(date, e.id, p.id);
    s.sets.add(const SetEntry(40, 10));
    repo.save();

    final text = buildWorkoutJson(repo, date, group: 'СБ');
    final f = parseTransferFile(text);
    expect(f.kind, 'workout');
    expect(f.date, '2026-10-20');
    expect(f.group, 'СБ');

    // «Чужой» журнал: свои люди и упражнения — но дата пуста.
    final repo2 = newRepo();
    final p2 = repo2.addPerson('Паша');
    repo2.addExercise('Жим лёжа', {1});
    final report = mergeWorkout(repo2, f);
    expect(report, contains('подходов влито: 1'));
    final s2 = repo2.sessionFor(date, repo2.exercises.first.id, p2.id);
    expect(s2, isNotNull);
    expect(s2!.sets.single.weight, 40);
    expect(s2.sets.single.reps, 10);
  });

  test('повторное вливание той же тренировки не дублирует записи', () {
    final repo = newRepo();
    final p = repo.addPerson('Паша');
    final e = repo.addExercise('Жим лёжа', {1});
    final date = DateTime(2026, 10, 20);
    final s = repo.sessionForOrNew(date, e.id, p.id);
    s.sets.add(const SetEntry(40, 10));
    repo.save();
    final text = buildWorkoutJson(repo, date);
    final f = parseTransferFile(text);

    final report = mergeWorkout(repo, f);
    expect(report, contains('подходов влито: 0'));
    final s2 = repo.sessionFor(date, e.id, p.id);
    expect(s2!.sets.length, 1);
  });

  test('вливание создаёт недостающих участников и упражнения', () {
    final repo = newRepo();
    final p = repo.addPerson('Антон');
    final e = repo.addExercise('Тяга', {2});
    final date = DateTime(2026, 10, 21);
    repo.sessionForOrNew(date, e.id, p.id).sets.add(const SetEntry(50, 8));
    repo.save();
    final text = buildWorkoutJson(repo, date);
    final f = parseTransferFile(text);

    final repo2 = newRepo();
    repo2.addPerson('Паша'); // свои люди другие
    final report = mergeWorkout(repo2, f);
    expect(report, contains('участников добавили: 1'));
    expect(report, contains('упражнений добавили: 1'));
    expect(repo2.people.map((x) => x.name), contains('Антон'));
  });
}
