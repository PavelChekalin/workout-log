import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'trainer_data.dart';

// ---------------------------------------------------------------------------
// Модели
// ---------------------------------------------------------------------------

/// Человек: Паша, Антон, Дима и т.д.
class Person {
  final String id;
  String name;

  /// Фото-аватарка (сжатый JPEG байтами). null — рисуем букву имени.
  /// Хранится прямо в JSON (base64), поэтому переживает экспорт/импорт.
  Uint8List? avatar;

  Person({required this.id, required this.name, this.avatar});

  factory Person.fromJson(Map<String, dynamic> j) => Person(
        id: j['id'] as String,
        name: j['name'] as String,
        avatar: j['av'] == null
            ? null
            : base64Decode(j['av'] as String),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (avatar != null) 'av': base64Encode(avatar!),
      };
}

/// Упражнение: название + дни недели (1 = Пн ... 7 = Вс).
/// [techId] — привязка к записи справочника техники (может быть null).
class Exercise {
  final String id;
  String name;
  final Set<int> weekdays;
  String? techId;

  Exercise(
      {required this.id,
      required this.name,
      Set<int>? weekdays,
      this.techId})
      : weekdays = weekdays ?? <int>{};

  factory Exercise.fromJson(Map<String, dynamic> j) => Exercise(
        id: j['id'] as String,
        name: j['name'] as String,
        weekdays: ((j['weekdays'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toSet(),
        techId: j['tech'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'weekdays': weekdays.toList(),
        if (techId != null) 'tech': techId,
      };
}

/// Набор упражнений (Этап 1, 30.11.2026): имя + состав. Набор назначается
/// на день недели (расписание) или подменяется на конкретную дату перед
/// тренировкой. Состав — список id упражнений; порядок показа — общий
/// список упражнений (как и раньше по дням недели).
class WorkoutSet {
  final String id;
  String name;
  final List<String> exerciseIds;

  WorkoutSet(
      {required this.id, required this.name, List<String>? exerciseIds})
      : exerciseIds = exerciseIds ?? <String>[];

  factory WorkoutSet.fromJson(Map<String, dynamic> j) => WorkoutSet(
        id: j['id'] as String,
        name: j['name'] as String,
        exerciseIds: ((j['ex'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'ex': exerciseIds};
}

/// Один подход. weight — вес в кг (может быть null, если упражнение без веса).
class SetEntry {
  final double? weight;
  final int reps;
  const SetEntry(this.weight, this.reps);

  factory SetEntry.fromJson(Map<String, dynamic> j) => SetEntry(
        j['w'] == null ? null : (j['w'] as num).toDouble(),
        (j['r'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {'w': weight, 'r': reps};
}

/// Запись тренировки: один человек — одно упражнение — одна дата — подходы.
class Session {
  final String date; // 'yyyy-MM-dd'
  final String exerciseId;
  final String personId;
  final List<SetEntry> sets;

  Session({
    required this.date,
    required this.exerciseId,
    required this.personId,
    List<SetEntry>? sets,
  }) : sets = sets ?? <SetEntry>[];

  factory Session.fromJson(Map<String, dynamic> j) => Session(
        date: j['date'] as String,
        exerciseId: j['exerciseId'] as String,
        personId: j['personId'] as String,
        sets: ((j['sets'] as List?) ?? const [])
            .map((e) => SetEntry.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'date': date,
        'exerciseId': exerciseId,
        'personId': personId,
        'sets': sets.map((e) => e.toJson()).toList(),
      };
}

/// Записанное видео: привязано к дате и упражнению. В записи хранится
/// ТОЛЬКО ссылка на файл (путь или content://), само видео — нет.
class VideoNote {
  final String date; // 'yyyy-MM-dd'
  final String exerciseId;
  final String path;
  final int createdAt; // мс с эпохи — для порядка в списке

  VideoNote({
    required this.date,
    required this.exerciseId,
    required this.path,
    required this.createdAt,
  });

  factory VideoNote.fromJson(Map<String, dynamic> j) => VideoNote(
        date: j['date'] as String,
        exerciseId: j['ex'] as String,
        path: j['path'] as String,
        createdAt: (j['created'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'date': date,
        'ex': exerciseId,
        'path': path,
        'created': createdAt,
      };
}

// ---------------------------------------------------------------------------
// Формат чисел и дат
// ---------------------------------------------------------------------------

/// Красивый вид числа: 60.0 -> "60", 62.5 -> "62.5".
String fmtNumber(double d) =>
    (d.isFinite && d == d.roundToDouble()) ? d.toInt().toString() : d.toString();

/// Вид подхода: "60×10", а если веса нет — "×12".
String fmtSet(SetEntry s) {
  final w = s.weight == null ? null : fmtNumber(s.weight!);
  return w == null ? '\u00d7${s.reps}' : '$w\u00d7${s.reps}';
}

/// Дата в формате ISO: 'yyyy-MM-dd'.
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

String _uid() {
  final r = Random();
  return '${DateTime.now().microsecondsSinceEpoch}-${r.nextInt(1 << 31)}';
}

const List<String> _monthsGenitive = [
  'января', 'февраля', 'марта', 'апреля', 'мая', 'июня',
  'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря',
];

const List<String> _weekdaysFull = [
  'понедельник', 'вторник', 'среда', 'четверг', 'пятница', 'суббота', 'воскресенье',
];

const List<String> weekdaysShort = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

/// "7 октября, среда"
String formatDateRu(DateTime d) =>
    '${d.day} ${_monthsGenitive[d.month - 1]}, ${_weekdaysFull[d.weekday - 1]}';

/// "Пн, 7 октября"
String formatDateShortRu(DateTime d) =>
    '${weekdaysShort[d.weekday - 1]}, ${d.day} ${_monthsGenitive[d.month - 1]}';

/// Название дня недели в именительном падеже: "сегодня пятница".
String weekdayNameRu(int isoDay) => _weekdaysFull[isoDay - 1];

// Винительный падеж — для конструкции "на ..." ("упражнения на пятницу").
const List<String> _weekdaysAcc = [
  'понедельник', 'вторник', 'среду', 'четверг', 'пятницу', 'субботу', 'воскресенье',
];

/// Название дня недели в винительном падеже: "на пятницу".
String weekdayNameRuAcc(int isoDay) => _weekdaysAcc[isoDay - 1];

/// Начало недели (понедельник) для даты.
DateTime weekStart(DateTime d) =>
    DateTime(d.year, d.month, d.day).subtract(Duration(days: d.weekday - 1));

// ---------------------------------------------------------------------------
// Хранилище — всё в одном JSON внутри приложения, без интернета
// ---------------------------------------------------------------------------

class Repository {
  Repository._();
  static final Repository instance = Repository._();

  static const String _prefsKey = 'workout_log_v1';
  static const String _themeKey = 'workout_theme';
  static const String _restEnabledKey = 'workout_rest_enabled';
  static const String _restSecondsKey = 'workout_rest_seconds';
  static const String _videoStorageKey = 'workout_video_storage';
  static const String _recordModeKey = 'workout_record_mode';
  static const String _groupPasswordKey = 'workout_group_password';
  static const String _memberIdKey = 'workout_member_id';
  static const String _groupCodeKey = 'workout_group_code';
  static const String _updatedKey = 'workout_updated_ms';

  /// 'system' | 'light' | 'dark'
  String _themeName = 'dark';
  String get themeName => _themeName;

  /// Показывать ли таймер отдыха между подходами.
  bool _restTimerEnabled = true;
  bool get restTimerEnabled => _restTimerEnabled;

  /// Сколько отдыхать, секунд (по умолчанию 2 минуты).
  int _restSeconds = 120;
  int get restSeconds => _restSeconds;

  /// Куда сохранять видео: 'gallery' (Галерея) | 'app' (память приложения).
  String _videoStorage = 'gallery';
  String get videoStorage => _videoStorage;

  /// Как записываем подходы (правка 21.10.2026): 'each' (каждый подход
  /// отдельно) | 'round' (за круг: все участники по очереди — один круг).
  String _recordMode = 'each';
  String get recordMode => _recordMode;
  bool get roundMode => _recordMode == 'round';

  /// Пароль группы для файлов обмена. Хранится отдельно от журнала и в
  /// экспорт НЕ попадает — передаётся участникам устно.
  String _groupPassword = '';
  String get groupPassword => _groupPassword;

  /// ID этого телефона в группе (стабильный, живёт в настройках).
  /// Нужен, чтобы отличать участников при синхронизации и в QR-коде.
  String _memberId = '';
  String get memberId => _memberId;

  /// Код группы (короткий, например «СБ-7K2»): по нему участники находят
  /// друг друга и шифруют данные. Пусто — телефон не в группе.
  String _groupCode = '';
  String get groupCode => _groupCode;

  /// Метка последнего изменения (мс) — для разрешения конфликтов при sync.
  int _lastUpdatedMs = 0;
  int get lastUpdatedMs => _lastUpdatedMs;

  final List<Person> people = [];
  final List<Exercise> exercises = [];
  final List<Session> sessions = [];

  /// Наборы упражнений (Этап 1).
  final List<WorkoutSet> workoutSets = [];

  /// Расписание: день недели 1..7 -> id набора.
  final Map<int, String> schedule = {};

  /// Подмена набора на конкретную дату 'yyyy-MM-dd' -> id набора
  /// (кнопка «Сменить набор» — расписание не ломается).
  final Map<String, String> dateSet = {};

  /// Записанные видео: только ссылки на файлы.
  final List<VideoNote> videos = [];

  // ---------- Тренер (данные офлайн-тренера, блок "trainer" в JSON) ----------

  /// Лимит участников (согласовано с Пашей 14.10: «чтобы весь зал не записался»).
  static const int maxPeople = 4;

  /// Уровень человечности реплик: 'robot' | 'coach' (по умолчанию) | 'buddy'.
  String _trainerTone = 'coach';
  String get trainerTone => _trainerTone;

  /// Напоминания о тренировках: по умолчанию выключены (решение Паши 14.10).
  bool _remindersOn = false;
  bool get remindersOn => _remindersOn;

  /// Во сколько напоминать ('HH:mm').
  String _remindersTime = '18:00';
  String get remindersTime => _remindersTime;

  /// Приветствие-онбординг уже показывали.
  bool _trainerOnboarded = false;
  bool get trainerOnboarded => _trainerOnboarded;

  /// Анкеты тренера по участникам (personId -> профиль).
  final Map<String, TrainerProfile> trainerProfiles = {};

  /// Тренировки по датам ('yyyy-MM-dd') — для панели активной тренировки.
  final Map<String, WorkoutTime> workouts = {};

  /// Заметки к тренировке по датам ('yyyy-MM-dd').
  final Map<String, String> notes = {};

  /// Внесённые итоги тренировок (правка 21.10.2026): дата -> personId ->
  /// techId -> результат ('easy' | 'hard' | 'failed'). Позволяет вносить
  /// итог постфактум и видеть, за какие даты итог уже внесён.
  final Map<String, Map<String, Map<String, String>>> summaries = {};

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw != null) {
      try {
        _loadFrom(raw);
      } catch (_) {
        // Файл повреждён — не роняем приложение, начнём с пустого
      }
    }
    _themeName = prefs.getString(_themeKey) ?? 'dark';
    _restTimerEnabled = prefs.getBool(_restEnabledKey) ?? true;
    _restSeconds = prefs.getInt(_restSecondsKey) ?? 120;
    _videoStorage = prefs.getString(_videoStorageKey) ?? 'gallery';
    _recordMode = prefs.getString(_recordModeKey) ?? 'each';
    _groupPassword = prefs.getString(_groupPasswordKey) ?? '';
    _memberId = prefs.getString(_memberIdKey) ?? '';
    _groupCode = prefs.getString(_groupCodeKey) ?? '';
    _lastUpdatedMs = prefs.getInt(_updatedKey) ?? 0;
    // ID создаём один раз при первом запуске — он не меняется при обновлении.
    if (_memberId.isEmpty) {
      _memberId = _uid();
      await prefs.setString(_memberIdKey, _memberId);
    }
  }

  Future<void> setRecordMode(String mode) async {
    _recordMode = mode == 'round' ? 'round' : 'each';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_recordModeKey, _recordMode);
  }

  Future<void> setGroupPassword(String password) async {
    _groupPassword = password.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_groupPasswordKey, _groupPassword);
  }

  /// Вступить в группу по коду из QR. Пароль (ключ шифрования) задаётся
  /// отдельно в Настройках — в QR его НЕ передаём (передаём устно).
  Future<void> joinGroup(String code) async {
    _groupCode = code.trim().toUpperCase();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_groupCodeKey, _groupCode);
  }

  /// Выйти из группы: записи тренировок НЕ удаляются, очищается только
  /// принадлежность к группе.
  Future<void> leaveGroup() async {
    _groupCode = '';
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_groupCodeKey);
  }

  Future<void> setThemeName(String value) async {
    _themeName = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, value);
  }

  Future<void> setRestTimerEnabled(bool value) async {
    _restTimerEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_restEnabledKey, value);
  }

  Future<void> setRestSeconds(int seconds) async {
    _restSeconds = seconds;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_restSecondsKey, seconds);
  }

  Future<void> setVideoStorage(String value) async {
    _videoStorage = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_videoStorageKey, value);
  }

  // ---------- Тренер: настройки ----------

  Future<void> setTrainerTone(String tone) async {
    _trainerTone = tone;
    save();
  }

  Future<void> setReminders(bool on, {String? time}) async {
    _remindersOn = on;
    if (time != null) _remindersTime = time;
    save();
  }

  void setTrainerOnboarded() {
    _trainerOnboarded = true;
    save();
  }

  /// Анкета участника (null — ещё не пройдена).
  TrainerProfile? trainerProfile(String personId) => trainerProfiles[personId];

  /// Создать или заменить анкету участника.
  void setTrainerProfile(String personId, TrainerProfile profile) {
    trainerProfiles[personId] = profile;
    save();
  }

  void deleteTrainerProfile(String personId) {
    trainerProfiles.remove(personId);
    save();
  }

  // ---------- Тренер: время тренировок ----------

  /// Тренировка за дату (null — не запускали).
  WorkoutTime? workoutOn(DateTime date) => workouts[isoDate(date)];

  /// Начать тренировку. Если уже идёт — вернёт как есть. Если была
  /// завершена или на паузе — продолжит НОВЫМ отрезком (прежний уходит
  /// в done, разрыв между заходами не считается ни во времени, ни в
  /// калориях).
  WorkoutTime startWorkout(DateTime date) {
    final key = isoDate(date);
    final existing = workouts[key];
    if (existing != null) {
      if (existing.running) {
        return existing;
      }
      final finished = existing.end;
      if (finished != null) {
        existing.done.add([existing.start, finished]);
      }
      existing.start = _hhmm(date);
      existing.end = null;
      existing.paused = false;
      existing.lastAct = existing.start;
      save();
      return existing;
    }
    final w = WorkoutTime(start: _hhmm(date), lastAct: _hhmm(date));
    workouts[key] = w;
    save();
    return w;
  }

  /// Пауза (решение Паши 14.10): текущий отрезок закрывается, ставится
  /// пометка «на паузе» — время уже в done, можно возобновить.
  void pauseWorkout(DateTime date) {
    final w = workouts[isoDate(date)];
    if (w == null || !w.running) return;
    w.end = _hhmm(date);
    w.paused = true;
    save();
  }

  /// Закончить тренировку (с подтверждения): конец — текущее время,
  /// пометка «на паузе» снимается.
  void endWorkout(DateTime date) {
    final w = workouts[isoDate(date)];
    if (w == null) return;
    w.end ??= _hhmm(date);
    w.paused = false;
    save();
  }

  /// Отметить активность: записали подход в идущей тренировке.
  void touchWorkout(DateTime date) {
    final w = workouts[isoDate(date)];
    if (w == null || !w.running) return;
    w.lastAct = _hhmm(date);
    save();
  }

  /// Авто-закрытие (решение Паши 14.10): идущая тренировка без подходов
  /// дольше [idle] закрывается сама — конец ставится по последней
  /// активности (старт/возобновление/подход). Ещё закрываем «идущие»
  /// тренировки прошлых дней — иначе их таймер тянет вечно и портит
  /// статистику. Возвращает true, если что-то закрыли.
  bool closeIdleWorkouts(DateTime now,
      {Duration idle = const Duration(hours: 2)}) {
    var closed = false;
    final today = isoDate(now);
    for (final e in workouts.entries) {
      final w = e.value;
      if (w.end != null) continue; // закончена или на паузе — не трогаем
      if (e.key != today) {
        w.end = w.lastAct ?? w.start;
        closed = true;
        continue;
      }
      final last = _todayAt(now, w.lastAct ?? w.start);
      if (last == null) continue;
      if (now.difference(last) >= idle) {
        w.end = w.lastAct ?? w.start;
        closed = true;
      }
    }
    if (closed) save();
    return closed;
  }

  /// 'HH:mm' как время в переданный день (null — мусор в поле).
  static DateTime? _todayAt(DateTime day, String hhmm) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hhmm.trim());
    if (m == null) return null;
    final h = int.tryParse(m.group(1)!);
    final min = int.tryParse(m.group(2)!);
    if (h == null || min == null || h > 23 || min > 59) return null;
    return DateTime(day.year, day.month, day.day, h, min);
  }

  static String _hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}';

  /// Полностью убрать тренировку дня (если передумали).
  void removeWorkout(DateTime date) {
    workouts.remove(isoDate(date));
    save();
  }

  Future<void> save() async {
    _lastUpdatedMs = DateTime.now().millisecondsSinceEpoch;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(_toJson()));
    await prefs.setInt(_updatedKey, _lastUpdatedMs);
  }

  // ---------- Люди ----------

  Person addPerson(String name) {
    final p = Person(id: _uid(), name: name);
    people.add(p);
    save();
    return p;
  }

  /// Можно ли добавить ещё участника (лимит 4).
  bool get canAddPerson => people.length < maxPeople;

  void renamePerson(Person p, String name) {
    p.name = name;
    save();
  }

  /// Поставить или убрать фото-аватарку участника.
  void setAvatar(Person p, Uint8List? photo) {
    p.avatar = photo;
    save();
  }

  /// Удаление человека со всеми его записями. Нельзя удалить последнего.
  bool deletePerson(Person p) {
    if (people.length <= 1) return false;
    people.remove(p);
    sessions.removeWhere((s) => s.personId == p.id);
    trainerProfiles.remove(p.id);
    save();
    return true;
  }

  // ---------- Упражнения ----------

  Exercise addExercise(String name, Set<int> weekdays, {String? techId}) {
    final e = Exercise(
        id: _uid(), name: name, weekdays: {...weekdays}, techId: techId);
    exercises.add(e);
    // Старый вызов «упражнение на дни недели»: кладём в наборы дней
    // (создавая их при необходимости) — главный экран показывает наборы.
    for (final wd in weekdays) {
      addExerciseToSet(ensureWeekdaySet(wd), e.id);
    }
    save();
    return e;
  }

  /// Обновить имя/технику. [weekdays] — старая семантика «дни недели»:
  /// null — дни не трогаем (новый диалог правит наборы через
  /// [setExerciseSets]); непустое значение переносит упражнение в наборы
  /// этих дней.
  void updateExercise(Exercise e, String name, Set<int>? weekdays,
      {String? techId, bool clearTech = false}) {
    e.name = name;
    if (clearTech) {
      e.techId = null;
    } else if (techId != null) {
      e.techId = techId;
    }
    if (weekdays != null) {
      e.weekdays
        ..clear()
        ..addAll(weekdays);
      _syncExerciseWeekdays(e, weekdays);
    }
    save();
  }

  /// Привести наборы к дню недели [weekdays]: добавить в наборы этих дней,
  /// убрать из наборов остальных (если этот набор не назначен ни на один
  /// день из переданных).
  void _syncExerciseWeekdays(Exercise e, Set<int> weekdays) {
    final keep = <String>{};
    for (final wd in weekdays) {
      keep.add(ensureWeekdaySet(wd).id);
    }
    for (var wd = 1; wd <= 7; wd++) {
      if (weekdays.contains(wd)) continue;
      final s = setForWeekday(wd);
      if (s == null || keep.contains(s.id)) continue;
      s.exerciseIds.remove(e.id);
    }
    for (final wd in weekdays) {
      final s = setForWeekday(wd)!;
      if (!s.exerciseIds.contains(e.id)) s.exerciseIds.add(e.id);
    }
    _recomputeWeekdays();
  }

  void deleteExercise(Exercise e) {
    exercises.remove(e);
    sessions.removeWhere((s) => s.exerciseId == e.id);
    for (final s in workoutSets) {
      s.exerciseIds.remove(e.id);
    }
    save();
  }

  // ---------- Наборы (Этап 1) ----------

  WorkoutSet? setById(String? id) {
    if (id == null) return null;
    for (final s in workoutSets) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Набор, назначенный на день недели.
  WorkoutSet? setForWeekday(int weekday) => setById(schedule[weekday]);

  /// id набора для даты: подмена на дату, иначе расписание дня недели.
  String? setIdForDate(DateTime date) =>
      dateSet[isoDate(date)] ?? schedule[date.weekday];

  /// Набор для даты (null — не назначен).
  WorkoutSet? setForDate(DateTime date) => setById(setIdForDate(date));

  WorkoutSet createSet(String name, {List<String>? exerciseIds}) {
    final trimmed = name.trim();
    final s = WorkoutSet(
        id: _uid(),
        name: trimmed.isEmpty ? 'Набор' : trimmed,
        exerciseIds: [...?exerciseIds]);
    workoutSets.add(s);
    save();
    return s;
  }

  void renameSet(WorkoutSet s, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    s.name = trimmed;
    save();
  }

  /// Удалить набор: расписание и подмены чистятся, упражнения остаются
  /// в журнале (просто перестают показываться на эти дни).
  void deleteSet(WorkoutSet s) {
    workoutSets.remove(s);
    schedule.removeWhere((_, id) => id == s.id);
    dateSet.removeWhere((_, id) => id == s.id);
    _recomputeWeekdays();
    save();
  }

  /// Набор дня: подхватить существующий или создать «Пн»...«Вс».
  WorkoutSet ensureWeekdaySet(int weekday) {
    final existing = setForWeekday(weekday);
    if (existing != null) return existing;
    final s = WorkoutSet(id: _uid(), name: weekdaysShort[weekday - 1]);
    workoutSets.add(s);
    schedule[weekday] = s.id;
    return s;
  }

  /// Положить упражнение в набор (если его ещё нет).
  void addExerciseToSet(WorkoutSet s, String exerciseId) {
    if (s.exerciseIds.contains(exerciseId)) return;
    s.exerciseIds.add(exerciseId);
    _recomputeWeekdays();
    save();
  }

  /// Убрать упражнение из набора.
  void removeExerciseFromSet(WorkoutSet s, String exerciseId) {
    if (!s.exerciseIds.remove(exerciseId)) return;
    _recomputeWeekdays();
    save();
  }

  /// Сменить состав упражнения по наборам: убрать из всех, кроме [setIds],
  /// добавить в указанные. Дни недели пересчитываются.
  void setExerciseSets(Exercise e, Set<String> setIds) {
    var changed = false;
    for (final s in workoutSets) {
      final want = setIds.contains(s.id);
      final has = s.exerciseIds.contains(e.id);
      if (want && !has) {
        s.exerciseIds.add(e.id);
        changed = true;
      }
      if (!want && has) {
        s.exerciseIds.remove(e.id);
        changed = true;
      }
    }
    if (!changed) return;
    _recomputeWeekdays();
    save();
  }

  /// Дни недели, на которые назначен хотя бы один набор с упражнением.
  Set<int> weekdaysOf(Exercise e) {
    final out = <int>{};
    schedule.forEach((wd, setId) {
      final s = setById(setId);
      if (s != null && s.exerciseIds.contains(e.id)) out.add(wd);
    });
    return out;
  }

  /// Legacy-поле weekdays — проекция расписания (для совместимости JSON
  /// и старых файлов обмена). Источник истины — наборы + расписание.
  void _recomputeWeekdays() {
    for (final e in exercises) {
      e.weekdays
        ..clear()
        ..addAll(weekdaysOf(e));
    }
  }

  /// Упражнения для даты: состав набора дня (подмена ?? расписание).
  /// Если наборов в приложении нет вообще — старая логика по дням недели
  /// (данные до миграции).
  List<Exercise> exercisesForDate(DateTime date) {
    final setId = setIdForDate(date);
    if (setId != null) {
      final s = setById(setId);
      if (s == null) return const [];
      final byId = {for (final e in exercises) e.id: e};
      return [
        for (final id in s.exerciseIds)
          if (byId[id] != null) byId[id]!,
      ];
    }
    if (workoutSets.isEmpty) {
      return exercises
          .where((e) => e.weekdays.contains(date.weekday))
          .toList();
    }
    return const [];
  }

  /// Назначить/убрать набор на день недели (расписание).
  void assignWeekdaySet(int weekday, String? setId) {
    if (setId == null) {
      schedule.remove(weekday);
    } else {
      schedule[weekday] = setId;
    }
    _recomputeWeekdays();
    save();
  }

  /// Подмена набора на дату (null — вернуться к расписанию).
  void assignDateSet(DateTime date, String? setId) {
    final key = isoDate(date);
    if (setId == null) {
      dateSet.remove(key);
    } else {
      dateSet[key] = setId;
    }
    save();
  }

  /// Порядок упражнений набора = порядок общего списка: переставить
  /// позиции [newOrder] среди упражнений набора.
  void reorderExercisesInSet(WorkoutSet s, List<String> newOrder) {
    final byId = {for (final e in exercises) e.id: e};
    final inSet = s.exerciseIds.toSet();
    final ordered = <Exercise>[
      for (final id in newOrder)
        if (inSet.contains(id) && byId.containsKey(id)) byId[id]!,
    ];
    if (ordered.length != inSet.length) return; // неполный список — не трогаем
    var i = 0;
    for (var k = 0; k < exercises.length && i < ordered.length; k++) {
      if (inSet.contains(exercises[k].id)) {
        exercises[k] = ordered[i];
        i++;
      }
    }
    save();
  }

  /// Кандидат для предложения перед «Начать» (Этап 1): набор недельной
  /// давности (если в тот день были записи), иначе последняя тренировка,
  /// иначе расписание на сегодня. Второй элемент — дата-источник
  /// (null = расписание на сегодня).
  (WorkoutSet?, DateTime?) suggestedSetBeforeStart(DateTime today) {
    final weekAgo = today.subtract(const Duration(days: 7));
    if (_hasRecords(weekAgo)) {
      final s = setForDate(weekAgo);
      if (s != null) return (s, weekAgo);
    }
    DateTime? last;
    final todayKey = isoDate(today);
    for (final key in recordedDates()) {
      if (key.compareTo(todayKey) >= 0) continue;
      if (last == null || key.compareTo(isoDate(last)) > 0) {
        final parsed = DateTime.tryParse(key);
        if (parsed != null) last = DateTime(parsed.year, parsed.month, parsed.day);
      }
    }
    if (last != null) {
      final s = setForDate(last);
      if (s != null) return (s, last);
    }
    return (setForDate(today), null);
  }

  /// Были ли записи за дату (подходы, тренировка, заметка, видео).
  bool _hasRecords(DateTime date) {
    final key = isoDate(date);
    if (workouts.containsKey(key)) return true;
    for (final s in sessions) {
      if (s.date == key && s.sets.isNotEmpty) return true;
    }
    if (notes.containsKey(key)) return true;
    for (final v in videos) {
      if (v.date == key) return true;
    }
    return false;
  }

  /// Перенос старых галочек дней в наборы: для каждого дня, где есть
  /// упражнения, — набор «Пн»...«Вс» на этот день. Одинаковые составы
  /// склеиваются в один набор на несколько дней (Пн=Ср=Пт — один «Пн»).
  /// Записи тренировок привязаны к упражнениям и не трогаются.
  void _migrateWeekdaysToSets() {
    final bySignature = <String, WorkoutSet>{};
    for (var wd = 1; wd <= 7; wd++) {
      final ids = <String>[];
      for (final e in exercises) {
        if (e.weekdays.contains(wd)) ids.add(e.id);
      }
      if (ids.isEmpty) continue;
      final sig = ids.join(',');
      final same = bySignature[sig];
      if (same != null) {
        schedule[wd] = same.id;
        continue;
      }
      final s = WorkoutSet(
          id: _uid(), name: weekdaysShort[wd - 1], exerciseIds: ids);
      workoutSets.add(s);
      schedule[wd] = s.id;
      bySignature[sig] = s;
    }
  }

  /// Перетаскивание плиток (правка 21.10.2026): [newOrder] — id упражнений
  /// одного дня недели в новом порядке. Порядок упражнений других дней не
  /// меняется.
  void reorderExercisesForDay(int weekday, List<String> newOrder) {
    // Сначала собираем объекты (нельзя искать по списку, пока его перезаписываем).
    final byId = {for (final e in exercises) e.id: e};
    final ordered = <Exercise>[
      for (final id in newOrder)
        if (byId.containsKey(id)) byId[id]!,
    ];
    var i = 0;
    for (var k = 0; k < exercises.length && i < ordered.length; k++) {
      if (exercises[k].weekdays.contains(weekday) &&
          ordered.any((e) => e.id == exercises[k].id)) {
        exercises[k] = ordered[i];
        i++;
      }
    }
    save();
  }

  // ---------- Итоги тренировок (постфактум) ----------

  /// Итоги тренировки за дату по участникам (пусто — итог не вносили).
  Map<String, String>? summaryFor(DateTime date, String personId) =>
      summaries[isoDate(date)]?[personId];

  /// Есть ли внесённые итоги за дату хотя бы у одного участника.
  bool hasSummary(DateTime date) => summaries[isoDate(date)]?.isNotEmpty ?? false;

  /// Записать итог тренировки: дата -> personId -> результаты по технике.
  void setSummary(DateTime date, String personId,
      Map<String, String> results) {
    final key = isoDate(date);
    if (results.isEmpty) {
      summaries[key]?.remove(personId);
      if (summaries[key] != null && summaries[key]!.isEmpty) {
        summaries.remove(key);
      }
    } else {
      (summaries[key] ??= {})[personId] = {...results};
    }
    save();
  }

  // ---------- Записи тренировок ----------

  Session? sessionFor(DateTime date, String exerciseId, String personId) {
    final d = isoDate(date);
    for (final s in sessions) {
      if (s.date == d && s.exerciseId == exerciseId && s.personId == personId) {
        return s;
      }
    }
    return null;
  }

  Session sessionForOrNew(DateTime date, String exerciseId, String personId) {
    final existing = sessionFor(date, exerciseId, personId);
    if (existing != null) return existing;
    final s =
        Session(date: isoDate(date), exerciseId: exerciseId, personId: personId);
    sessions.add(s);
    return s;
  }

  /// Что этот человек делал ровно неделю назад по этому упражнению.
  List<SetEntry>? lastWeekSets(
      DateTime date, String exerciseId, String personId) {
    final target = isoDate(date.subtract(const Duration(days: 7)));
    for (final s in sessions) {
      if (s.date == target &&
          s.exerciseId == exerciseId &&
          s.personId == personId &&
          s.sets.isNotEmpty) {
        return s.sets;
      }
    }
    return null;
  }

  /// Последний подход человека по упражнению (чтобы предзаполнить вес).
  SetEntry? lastSet(String exerciseId, String personId) {
    Session? best;
    for (final s in sessions) {
      if (s.exerciseId == exerciseId &&
          s.personId == personId &&
          s.sets.isNotEmpty) {
        if (best == null || s.date.compareTo(best.date) > 0) best = s;
      }
    }
    if (best == null || best.sets.isEmpty) return null;
    return best.sets.last;
  }

  /// Рекорд за всё время: самый тяжёлый взятый вес человека по упражнению.
  /// При одинаковом весе выигрывает тот, кто сделал больше повторений.
  /// Если веса не было вовсе (упражнение без веса) — берём больше повторов.
  SetEntry? personalRecord(String exerciseId, String personId) {
    SetEntry? best;
    var bestWeight = -1.0;
    var bestReps = -1;
    var seenWeight = false;
    for (final s in sessions) {
      if (s.exerciseId != exerciseId || s.personId != personId) continue;
      for (final e in s.sets) {
        final w = e.weight;
        if (w != null) {
          if (!seenWeight || w > bestWeight ||
              (w == bestWeight && e.reps > bestReps)) {
            best = e;
            bestWeight = w;
            bestReps = e.reps;
            seenWeight = true;
          }
        } else if (!seenWeight && e.reps > bestReps) {
          best = e;
          bestReps = e.reps;
        }
      }
    }
    return best;
  }

  /// Суммарный объём (тоннаж) подходов: сумма вес × повторы.
  double volume(List<SetEntry> sets) =>
      sets.fold(0.0, (sum, e) => sum + (e.weight ?? 0) * e.reps);

  /// Итог дня для человека: (число подходов, тоннаж в кг).
  (int, double) dayStats(DateTime date, String personId) {
    final d = isoDate(date);
    var setCount = 0;
    var vol = 0.0;
    for (final s in sessions) {
      if (s.date == d && s.personId == personId) {
        setCount += s.sets.length;
        vol += volume(s.sets);
      }
    }
    return (setCount, vol);
  }

  /// Даты, где есть хоть один подход, заметка или видео (для календаря).
  Set<String> recordedDates() {
    final s = <String>{};
    for (final sess in sessions) {
      if (sess.sets.isNotEmpty) s.add(sess.date);
    }
    s.addAll(notes.keys);
    for (final v in videos) {
      s.add(v.date);
    }
    return s;
  }

  /// Подходы самой свежей прошлой тренировки по упражнению (строго раньше даты).
  List<SetEntry>? previousSessionSets(
      DateTime beforeDate, String exerciseId, String personId) {
    final limit = isoDate(beforeDate);
    Session? best;
    for (final s in sessions) {
      if (s.exerciseId != exerciseId ||
          s.personId != personId ||
          s.sets.isEmpty) {
        continue;
      }
      if (s.date.compareTo(limit) >= 0) continue;
      if (best == null || s.date.compareTo(best.date) > 0) best = s;
    }
    return best?.sets;
  }

  // ---------- Заметки к тренировке ----------

  String? noteFor(DateTime date) {
    final n = notes[isoDate(date)];
    return (n == null || n.trim().isEmpty) ? null : n;
  }

  void setNote(DateTime date, String text) {
    final key = isoDate(date);
    final t = text.trim();
    if (t.isEmpty) {
      notes.remove(key);
    } else {
      notes[key] = t;
    }
    save();
  }

  // ---------- Видео ----------

  /// Видео упражнения за конкретную дату (свежие сверху).
  List<VideoNote> videosFor(DateTime date, String exerciseId) {
    final d = isoDate(date);
    final list = videos
        .where((v) => v.date == d && v.exerciseId == exerciseId)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  VideoNote addVideo(DateTime date, String exerciseId, String path) {
    final v = VideoNote(
      date: isoDate(date),
      exerciseId: exerciseId,
      path: path,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    videos.add(v);
    save();
    return v;
  }

  /// Убрать запись о видео (сам файл может удалить приложение).
  void removeVideo(VideoNote v) {
    videos.remove(v);
    save();
  }

  // ---------- Экспорт / импорт ----------

  String exportJson() => const JsonEncoder.withIndent('  ').convert(_toJson());

  /// Полностью заменяет данные содержимым JSON. true — успех.
  /// Импорт авторитетен: если в файле нет блока trainer — настройки
  /// тренера сбрасываются к значениям по умолчанию (импорт = полная замена).
  bool importJson(String raw) {
    try {
      _loadFrom(raw);
      save();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---------- JSON ----------

  Map<String, dynamic> _toJson() => {
        'people': people.map((e) => e.toJson()).toList(),
        'exercises': exercises.map((e) => e.toJson()).toList(),
        'sessions': sessions.map((e) => e.toJson()).toList(),
        'notes': notes,
        'videos': videos.map((e) => e.toJson()).toList(),
        'sets': workoutSets.map((e) => e.toJson()).toList(),
        'schedule': {
          for (final e in schedule.entries) e.key.toString(): e.value,
        },
        'dateSets': dateSet,
        'trainer': {
          'tone': _trainerTone,
          'reminders': {'on': _remindersOn, 'time': _remindersTime},
          'onboarded': _trainerOnboarded,
          'people': trainerProfiles.map((k, v) => MapEntry(k, v.toJson())),
          'workouts': workouts.map((k, v) => MapEntry(k, v.toJson())),
          'summaries': summaries,
        },
      };

  void _loadFrom(String raw) {
    final root = jsonDecode(raw) as Map<String, dynamic>;
    people.clear();
    exercises.clear();
    sessions.clear();
    notes.clear();
    videos.clear();
    trainerProfiles.clear();
    workouts.clear();
    summaries.clear();
    workoutSets.clear();
    schedule.clear();
    dateSet.clear();
    for (final p in (root['people'] as List? ?? const [])) {
      people.add(Person.fromJson((p as Map).cast<String, dynamic>()));
    }
    for (final e in (root['exercises'] as List? ?? const [])) {
      exercises.add(Exercise.fromJson((e as Map).cast<String, dynamic>()));
    }
    // Наборы (Этап 1). Старый файл без блока sets — мигрируем дни недели
    // в наборы «Пн»...«Вс» (записи тренировок не трогаем).
    final setsRaw = root['sets'];
    if (setsRaw == null) {
      _migrateWeekdaysToSets();
    } else {
      for (final s in (setsRaw as List)) {
        workoutSets
            .add(WorkoutSet.fromJson((s as Map).cast<String, dynamic>()));
      }
      final sc = root['schedule'];
      if (sc is Map) {
        sc.forEach((k, v) {
          final wd = int.tryParse(k.toString());
          if (wd != null && wd >= 1 && wd <= 7) schedule[wd] = v.toString();
        });
      }
      final ds = root['dateSets'];
      if (ds is Map) {
        ds.forEach((k, v) => dateSet[k.toString()] = v.toString());
      }
      // Битые ссылки (набор удалён или файл правили руками) — убрать.
      schedule.removeWhere((_, id) => setById(id) == null);
      dateSet.removeWhere((_, id) => setById(id) == null);
    }
    for (final s in (root['sessions'] as List? ?? const [])) {
      sessions.add(Session.fromJson((s as Map).cast<String, dynamic>()));
    }
    for (final v in (root['videos'] as List? ?? const [])) {
      videos.add(VideoNote.fromJson((v as Map).cast<String, dynamic>()));
    }
    final n = root['notes'];
    if (n is Map) {
      n.forEach((k, v) => notes[k.toString()] = v.toString());
    }
    // Блок тренера. Сначала сбрасываем всё к дефолтам (импорт = полная
    // замена), потом — если блок есть — читаем из него.
    _trainerTone = 'coach';
    _remindersOn = false;
    _remindersTime = '18:00';
    _trainerOnboarded = false;
    final t = root['trainer'];
    if (t is Map) {
      _trainerTone = t['tone'] as String? ?? 'coach';
      final r = t['reminders'];
      if (r is Map) {
        _remindersOn = r['on'] as bool? ?? false;
        _remindersTime = r['time'] as String? ?? '18:00';
      }
      _trainerOnboarded = t['onboarded'] as bool? ?? false;
      final tp = t['people'];
      if (tp is Map) {
        tp.forEach((k, v) {
          trainerProfiles[k.toString()] =
              TrainerProfile.fromJson((v as Map).cast<String, dynamic>());
        });
      }
      final tw = t['workouts'];
      if (tw is Map) {
        tw.forEach((k, v) {
          workouts[k.toString()] =
              WorkoutTime.fromJson((v as Map).cast<String, dynamic>());
        });
      }
      final ts = t['summaries'];
      if (ts is Map) {
        ts.forEach((date, byPerson) {
          if (byPerson is! Map) return;
          final perDate = <String, Map<String, String>>{};
          byPerson.forEach((personId, results) {
            if (results is! Map) return;
            final perPerson = <String, String>{};
            results.forEach((k, v) => perPerson[k.toString()] = v.toString());
            perDate[personId.toString()] = perPerson;
          });
          summaries[date.toString()] = perDate;
        });
      }
    }
    // Дни недели — проекция расписания (после миграции/чтения наборов).
    _recomputeWeekdays();
  }
}
