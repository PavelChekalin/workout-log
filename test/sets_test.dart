// Тесты наборов упражнений и миграции старых данных (Этап 1) + статистики
// по набору (Этап 2).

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
  repo.workoutSets.clear();
  repo.schedule.clear();
  repo.dateSet.clear();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('миграция: старые дни склеиваются в наборы, записи не теряются', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'workout_log_v1': '''
{
  "people": [{"id":"p1","name":"Паша"}],
  "exercises": [
    {"id":"e1","name":"Жим лёжа","weekdays":[1,3,5],"tech":"bench"},
    {"id":"e2","name":"Присед","weekdays":[2,4],"tech":"squat"}
  ],
  "sessions": [
    {"date":"2026-10-20","exerciseId":"e1","personId":"p1",
     "sets":[{"w":60,"r":8}]}
  ]
}''',
    });
    final repo = Repository.instance;
    repo.people.clear();
    repo.exercises.clear();
    repo.sessions.clear();
    repo.workoutSets.clear();
    repo.schedule.clear();
    repo.dateSet.clear();
    await repo.init();
    expect(repo.exercises.length, 2);
    expect(repo.sessions.length, 1);
    // e1 был в Пн/Ср/Пт -> один набор на 3 дня.
    expect(repo.workoutSets.length, 2);
    expect(repo.setForWeekday(1)!.exerciseIds, contains('e1'));
    expect(repo.setForWeekday(3)!.id, repo.setForWeekday(1)!.id);
    expect(repo.setForWeekday(5)!.id, repo.setForWeekday(1)!.id);
    expect(repo.setForWeekday(2)!.exerciseIds, contains('e2'));
    expect(repo.sessions.first.sets.first.weight, 60);
  });

  test('набор: добавление/удаление упражнения пересчитывает дни', () {
    final repo = newRepo();
    final a = repo.addExercise('Жим', {});
    final b = repo.addExercise('Тяга', {});
    final s = repo.createSet('Грудь');
    repo.assignWeekdaySet(2, s.id);

    repo.addExerciseToSet(s, a.id);
    expect(a.weekdays, {2});
    repo.addExerciseToSet(s, b.id);
    expect(b.weekdays, {2});
    repo.removeExerciseFromSet(s, a.id);
    expect(a.weekdays, isEmpty);
    expect(b.weekdays, {2});
  });

  test('подмена набора на дату не трогает расписание недели', () {
    final repo = newRepo();
    final a = repo.addExercise('Жим', {1});
    final s1 = repo.setForWeekday(1)!;
    final s2 = repo.createSet('Спина', exerciseIds: [a.id]);
    final date = DateTime(2026, 12, 1); // вторник

    expect(repo.setForDate(date), isNull);
    repo.assignDateSet(date, s2.id);
    expect(repo.setForDate(date)!.id, s2.id);
    // Понедельник остался прежним.
    expect(repo.setForWeekday(1)!.id, s1.id);
    expect(repo.setForWeekday(2), isNull);
    repo.assignDateSet(date, null);
    expect(repo.setForDate(date), isNull);
  });

  test('экспорт/импорт сохраняет наборы и расписание', () {
    final repo = newRepo();
    final a = repo.addExercise('Жим', {1});
    final s = repo.createSet('Грудь', exerciseIds: [a.id]);
    repo.assignWeekdaySet(3, s.id);
    final json = repo.exportJson();

    final repo2 = newRepo();
    expect(repo2.importJson(json), isTrue);
    expect(repo2.workoutSets.length, 2);
    expect(repo2.workoutSets.any((s) => s.name == 'Грудь'), isTrue);
    expect(repo2.setForWeekday(3)!.name, 'Грудь');
    expect(repo2.exercises.first.weekdays, {1, 3});
  });

  test('удаление набора чистит расписание, но не упражнения', () {
    final repo = newRepo();
    final a = repo.addExercise('Жим', {1});
    final s = repo.setForWeekday(1)!;
    final date = DateTime(2026, 12, 2);
    repo.assignDateSet(date, s.id);

    repo.deleteSet(s);
    expect(repo.workoutSets, isEmpty);
    expect(repo.schedule[1], isNull);
    expect(repo.dateSet[isoDate(date)], isNull);
    expect(repo.exercises.length, 1);
    expect(a.weekdays, isEmpty);
  });
}
