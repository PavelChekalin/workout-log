// Тесты этапа 4: код группы, ID телефона, QR и выход из группы.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workoutlog/data.dart';
import 'package:workoutlog/group_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('QR: кодирование и чтение своего кода', () {
    final qr = GroupQr(code: 'СБ-7K2', memberId: 'abc-123-def');
    final raw = qr.encode();
    expect(raw.startsWith(GroupQr.prefix), isTrue);
    final parsed = GroupQr.tryDecode(raw);
    expect(parsed, isNotNull);
    expect(parsed!.code, 'СБ-7K2');
    expect(parsed.memberId, 'abc-123-def');
  });

  test('QR: чужой/битый код не вступает в группу', () {
    expect(GroupQr.tryDecode('http://192.168.1.10:8765/connect'), isNull);
    expect(GroupQr.tryDecode('${GroupQr.prefix}не-база'), isNull);
    expect(GroupQr.tryDecode(''), isNull);
  });

  test('группа: ID стабилен, вступление и выход не трогают записи', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repo = Repository.instance;
    repo.people.clear();
    repo.exercises.clear();
    repo.sessions.clear();
    repo.workoutSets.clear();
    repo.schedule.clear();
    repo.dateSet.clear();
    await repo.init();

    final id = repo.memberId;
    expect(id.isNotEmpty, isTrue);
    // Повторный init не меняет ID (переживает перезапуск).
    await repo.init();
    expect(repo.memberId, id);

    final p = repo.addPerson('Паша');
    final e = repo.addExercise('Жим', {1});
    final session = repo.sessionForOrNew(DateTime.now(), e.id, p.id);
    session.sets.add(const SetEntry(60, 8));

    await repo.joinGroup('сб-7k2');
    expect(repo.groupCode, 'СБ-7K2');
    await repo.leaveGroup();
    expect(repo.groupCode, isEmpty);
    expect(repo.memberId, id);
    // Записи целы.
    expect(repo.people.length, 1);
    expect(repo.exercises.length, 1);
    expect(repo.sessions.isNotEmpty, isTrue);
  });
}
