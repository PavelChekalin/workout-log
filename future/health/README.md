# Модуль часов и браслетов — ВРЕМЕННО ВНЕ ПРИЛОЖЕНИЯ

> Убран из «Журнала тренировок» 20.10.2026 по решению Паши.
> Приложение должно работать у всех, а данные с часов пока не завелись
> ни у одного (у Тоши — Realme Watch, у Паши — Honor GS Pro, HUAWEI Health →
> Health Sync → Health Connect не завелось). Модуль будет сделан и
> проверен ОТДЕЛЬНО, и только потом вернётся в приложение.

## Что здесь лежит

- `health.dart` — тонкий мост к Health Connect: шаги и пульс за сегодня
  (`HealthBridge.load()`, `requestAccess()`, `revokeAccess()`,
  `installHealthConnect()`). Код рабочий, но **не подключён** к приложению.

## Что было убрано из приложения (чтобы вернуть — отменить эти правки)

1. `pubspec.yaml` — зависимость `health: 11.1.1` (проверенная версия:
   12.x/13.x шлют запрос разрешений по новому действию `androidx.health.*`,
   которое старые контроллеры Health Connect (Realme, APEX v17) не понимают —
   окно разрешений молча не открывается).
2. `lib/main.dart` — строка «шаги и пульс за сегодня» сверху на «Сегодня»,
   чтение данных при возврате в приложение.
3. `lib/settings_screen.dart` — раздел «Данные с часов и браслетов»
   («Чьи данные показывать», «Дать доступ» / «Забрать» / «Установить»).
4. `lib/data.dart` — профиль владельца (`workout_health_profile`).
5. `android/app/src/main/AndroidManifest.xml` — разрешения
   `health.READ_STEPS`, `health.READ_HEART_RATE`, `ACTIVITY_RECOGNITION`
   и запрос пакета Health Connect.
6. `android/.../MainActivity.kt` — канал `workout/health`, запрос разрешений,
   открытие дома Health Connect.

## Важно помнить (грабли 15–16.10.2026)

- Прямое окно Health Connect (`PermissionsActivity`) на Realme помечено
  `android:permission="android.permission.GRANT_RUNTIME_PERMISSIONS"` —
  обычным приложениям запрещено: `SecurityException`, окно закрывается за
  4 мс, «реакции нет».
- Пакет `health` на Android 14+ шлёт `androidx.health.ACTION_REQUEST_PERMISSIONS`
  — контроллер прошивки Realme его не знает; на SDK<34 — классическое
  `android.health.connect.action.REQUEST_HEALTH_PERMISSIONS` (работает).
- В итоге в v19 доступ просили обычным системным запросом
  (`ActivityCompat.requestPermissions`), а если не вышло — открывали дом
  Health Connect (`android.health.connect.action.MANAGE_HEALTH_DATA`),
  где доступ выдаётся вручную: Приложения → Журнал тренировок → Шаги/Пульс.
- Данные Health Connect видит только владелец телефона: у троих на одном
  телефоне — одна полочка. Для каждого пользователя своё устройство.
- `MainActivity` наследуется от `FlutterFragmentActivity` — именно он нужен
  health-плагину. Класс оставлен на месте, чтобы вернуть модуль было проще.
