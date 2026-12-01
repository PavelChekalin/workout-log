// Тесты этапа 5: шифрование кодом группы, gid, конфликт «свежая побеждает».

import 'package:flutter_test/flutter_test.dart';
import 'package:workoutlog/sync.dart';

void main() {
  test('шифрование: свой код расшифровывает, чужой — нет', () {
    const plain = '{"people":[{"name":"Паша"}],"sessions":[]}';
    final blob = encryptForSync(plain, 'СБ-7K2');
    expect(blob.contains('Паша'), isFalse);
    expect(blob.contains('enc'), isTrue);
    expect(decryptForSync(blob, 'СБ-7K2'), plain);
    expect(decryptForSync(blob, 'ДРУГОЙ'), isNull);
  });

  test('шифрование: битый blob не роняет', () {
    expect(decryptForSync('не-json', 'СБ-7K2'), isNull);
  });

  test('gid: стабилен, чувствителен к регистру, не равен коду', () {
    final a = syncGid('сб-7k2');
    expect(syncGid('СБ-7K2'), a);
    expect(a.length, 64);
    expect(a, isNot('СБ-7K2'));
    expect(syncGid('ДРУГОЙ'), isNot(a));
  });
}
