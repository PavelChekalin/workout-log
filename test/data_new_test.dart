// Тесты данных пакета 21.10.2026: перестановка упражнений дня,
// итоги тренировок по дате, режим записи «за круг».

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workoutlog/data.dart';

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
  TestWidgetsFlutterBinding.ensureInitialized();

  test('перестановка упражнений дня не теряет объекты', () {
    final repo = newRepo();
    final a = repo.addExercise('Жим лёжа', {1, 3, 5});
    final b = repo.addExercise('Тяга', {1, 3, 5});
    final c = repo.addExercise('Присед', {1, 3, 5});

    repo.reorderExercisesForDay(1, [c.id, a.id, b.id]);
    final order = repo
        .exercises
        .where((e) => e.weekdays.contains(1))
        .map((e) => e.id)
        .toList();
    expect(order, [c.id, a.id, b.id]);
    // Все три объекта на месте, ничего не потерялось.
    expect(repo.exercises.length, 3);
    // Перестановка одного дня не задела другие дни.
    repo.reorderExercisesForDay(3, [b.id, c.id, a.id]);
    final day3 = repo
        .exercises
        .where((e) => e.weekdays.contains(3))
        .map((e) => e.id)
        .toList();
    expect(day3, [b.id, c.id, a.id]);
    expect(repo.exercises.length, 3);
  });

  test('итоги тренировки по дате: запись, чтение, перезапись', () {
    final repo = newRepo();
    final date = DateTime(2026, 10, 20);
    expect(repo.hasSummary(date), isFalse);
    expect(repo.summaryFor(date, 'p1'), isNull);

    repo.setSummary(date, 'p1', {'squat': 'easy', 'row': 'hard'});
    expect(repo.hasSummary(date), isTrue);
    final got = repo.summaryFor(date, 'p1');
    expect(got, {'squat': 'easy', 'row': 'hard'});

    // Перезапись — старые значения не прилипают.
    repo.setSummary(date, 'p1', {'squat': 'hard'});
    expect(repo.summaryFor(date, 'p1'), {'squat': 'hard'});

    // Другая дата и другой человек не мешают.
    repo.setSummary(DateTime(2026, 10, 21), 'p2', {'row': 'failed'});
    expect(repo.summaryFor(date, 'p2'), isNull);
    expect(repo.summaryFor(DateTime(2026, 10, 21), 'p1'), isNull);
  });

  test('режим записи: по умолчанию «каждый подход», переключается', () async {
    final repo = newRepo();
    await repo.init();
    expect(repo.roundMode, isFalse);
    await repo.setRecordMode('round');
    await repo.init(); // перечитываем
    expect(repo.roundMode, isTrue);
    await repo.setRecordMode('each');
    await repo.init();
    expect(repo.roundMode, isFalse);
  });

  test('пароль группы сохраняется', () async {
    final repo = newRepo();
    await repo.init();
    expect(repo.groupPassword, '');
    await repo.setGroupPassword('секрет');
    await repo.init();
    expect(repo.groupPassword, 'секрет');
  });
}
