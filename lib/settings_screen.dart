import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data.dart';
import 'coach_lines.dart';
import 'group_screen.dart';
import 'reminders.dart';
import 'trainer_screen.dart';
import 'transfer.dart';
import 'trial.dart';
import 'ui.dart';

/// Настройки: тема оформления, участники и резервная копия данных.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final repo = Repository.instance;

  /// Поле пароля группы (пишется в хранилище по мере ввода).
  late final TextEditingController _groupCtrl =
      TextEditingController(text: repo.groupPassword);

  @override
  void dispose() {
    _groupCtrl.dispose();
    super.dispose();
  }

  /// Пересчитать расписание напоминаний под текущие программы.
  Future<void> _rescheduleReminders() async {
    final (h, m) = Reminders.parseTime(repo.remindersTime);
    await Reminders.reschedule(repo,
        enabled: repo.remindersOn, hour: h, minute: m);
  }

  Future<void> _toggleReminders(bool on) async {
    if (on) {
      await Reminders.init();
      final ok = await Reminders.requestPermission();
      if (!ok) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Разрешение на уведомления не выдано. Разреши их для '
                'приложения в настройках телефона — и включим напоминания.')));
        return;
      }
    }
    await repo.setReminders(on);
    if (!mounted) return;
    setState(() {});
    await _rescheduleReminders();
  }

  Future<void> _pickReminderTime() async {
    final (h, m) = Reminders.parseTime(repo.remindersTime);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: h, minute: m),
    );
    if (picked == null || !mounted) return;
    final time =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    await repo.setReminders(true, time: time);
    if (!mounted) return;
    setState(() {});
    await _rescheduleReminders();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(
        // Запас снизу — кнопки управления телефона перекрывают низ экрана.
        padding: EdgeInsets.fromLTRB(
            12, 12, 12, 12 + MediaQuery.of(context).viewPadding.bottom + 40),
        children: [
          const _SectionTitle('Оформление'),
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Тема'),
                  const SizedBox(height: 8),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(value: ThemeMode.system, label: Text('Системная')),
                      ButtonSegment(value: ThemeMode.light, label: Text('Светлая')),
                      ButtonSegment(value: ThemeMode.dark, label: Text('Тёмная')),
                    ],
                    selected: {appThemeMode.value},
                    onSelectionChanged: (s) {
                      final mode = s.first;
                      appThemeMode.value = mode;
                      repo.setThemeName(themeModeName(mode));
                      setState(() {});
                    },
                  ),
                ],
              ),
            ),
          ),
          const _SectionTitle('Отдых между подходами'),
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Использовать таймер отдыха'),
                  subtitle: const Text(
                      'После записанного подхода на экране идёт обратный '
                      'отсчёт, по концу — вибрация и звук. Кому отдыхать по '
                      'часам не нужно — выключите здесь.'),
                  value: repo.restTimerEnabled,
                  onChanged: (v) {
                    repo.setRestTimerEnabled(v);
                    setState(() {});
                  },
                ),
                if (repo.restTimerEnabled) ...[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Сколько отдыхать'),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          children: [
                            for (final (sec, label) in const [
                              (60, '1 мин'),
                              (120, '2 мин'),
                              (180, '3 мин'),
                              (300, '5 мин'),
                            ])
                              ChoiceChip(
                                label: Text(label),
                                selected: repo.restSeconds == sec,
                                onSelected: (_) {
                                  repo.setRestSeconds(sec);
                                  setState(() {});
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const _SectionTitle('Видео'),
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Куда сохранять видео'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('Галерея'),
                        selected: repo.videoStorage == 'gallery',
                        onSelected: (_) {
                          repo.setVideoStorage('gallery');
                          setState(() {});
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Память приложения'),
                        selected: repo.videoStorage == 'app',
                        onSelected: (_) {
                          repo.setVideoStorage('app');
                          setState(() {});
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    repo.videoStorage == 'gallery'
                        ? 'Видео ляжет в папку «Видео/WorkoutLog» и будет видно в '
                            'Галереи телефона.'
                        : 'Видео будет храниться только внутри приложения. '
                            'ВНИМАНИЕ: при удалении приложения эти видео '
                            'удалятся вместе с ним — восстановить их нельзя. '
                            'Если видео нужны на телефоне — выберите «Галерея».',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: repo.videoStorage == 'app'
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'SD-карта не поддерживается: Android 11+ запрещает '
                    'приложениям писать на вторую карту памяти.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const _SectionTitle('Тренер'),
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ListTile(
                  title: Text('Как тренер говорит'),
                  subtitle: Text(
                      'Уровень человечности реплик. Фразы показываются '
                      'редко — один раз на событие.'),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Wrap(
                    spacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('Робот'),
                        selected: repo.trainerTone == CoachTone.robot,
                        onSelected: (_) {
                          repo.setTrainerTone(CoachTone.robot);
                          setState(() {});
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Тренер'),
                        selected: repo.trainerTone == CoachTone.coach,
                        onSelected: (_) {
                          repo.setTrainerTone(CoachTone.coach);
                          setState(() {});
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Приятель'),
                        selected: repo.trainerTone == CoachTone.buddy,
                        onSelected: (_) {
                          repo.setTrainerTone(CoachTone.buddy);
                          setState(() {});
                        },
                      ),
                    ],
                  ),
                ),
                const ListTile(
                  title: Text('Как записываем подходы'),
                  subtitle: Text(
                      '«За круг» — все участники по очереди записывают по '
                      'одному подходу (как в зале: сделал подход — отошёл). '
                      '«Каждый подход» — привычный способ.'),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Wrap(
                    spacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('Каждый подход'),
                        selected: !repo.roundMode,
                        onSelected: (_) {
                          repo.setRecordMode('each');
                          setState(() {});
                        },
                      ),
                      ChoiceChip(
                        label: const Text('За круг'),
                        selected: repo.roundMode,
                        onSelected: (_) {
                          repo.setRecordMode('round');
                          setState(() {});
                        },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const TrainerScreen())),
                        icon: const Icon(Icons.fitness_center),
                        label: const Text('Анкета и программа'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: repo.remindersOn,
                    title: const Text('Напоминания о тренировках'),
                    subtitle: Text(repo.remindersOn
                        ? 'В тренировочные дни, в ${repo.remindersTime}. '
                            'Текст — из программ участников.'
                        : 'Выключены. Включим — телефон напомнит '
                            'в тренировочный день.'),
                    onChanged: (v) => _toggleReminders(v),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.schedule),
                    title: const Text('Время напоминания'),
                    trailing: Text(repo.remindersTime,
                        style: Theme.of(context).textTheme.titleMedium),
                    enabled: repo.remindersOn,
                    onTap: repo.remindersOn ? _pickReminderTime : null,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text(
                    'Напоминание приходит только в те дни, где у кого-то '
                    'запланирована тренировка. Уведомления локальные — '
                    'ничего не уходит в интернет.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const _SectionTitle('Участники'),
          ...repo.people.map(_personTile),
          const SizedBox(height: 4),
          if (repo.canAddPerson)
            OutlinedButton.icon(
              onPressed: () => _showPersonDialog(null),
              icon: const Icon(Icons.person_add),
              label: const Text('Добавить участника'),
            )
          else
            OutlinedButton.icon(
              onPressed: null,
              icon: const Icon(Icons.person_off_outlined),
              label: Text('Лимит ${Repository.maxPeople} участников'),
            ),
          const _SectionTitle('Данные'),
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.upload_file),
                  title: const Text('Экспорт текстом'),
                  subtitle: const Text('Показать все данные текстом — можно скопировать и сохранить'),
                  onTap: _showExport,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.download),
                  title: const Text('Импорт текстом'),
                  subtitle: const Text('Вставить сохранённый текст и восстановить данные'),
                  onTap: _showImport,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.save_alt),
                  title: const Text('Сохранить копию в файл'),
                  subtitle: const Text(
                      'Файл ляжет в «Загрузки» телефона — переживёт удаление и переустановку приложения'),
                  onTap: _exportToFile,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.file_open),
                  title: const Text('Загрузить копию из файла'),
                  subtitle: const Text(
                      'Выбрать файл из «Загрузок» и восстановить данные (полная замена)'),
                  onTap: _importFromFile,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.fitness_center),
                  title: const Text('Отправить тренировку (файл)'),
                  subtitle: const Text(
                      'Одна тренировка за дату — участникам группы, чтобы у них она влилась в журнал'),
                  onTap: _sendWorkoutFile,
                ),
              ],
            ),
          ),
          const _SectionTitle('Группа и QR'),
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ListTile(
              leading: const Icon(Icons.qr_code_2),
              title: const Text('Группа, ID и QR-код'),
              subtitle: Text(repo.groupCode.isEmpty
                  ? 'Вы не в группе — вступите по QR друга'
                  : 'Группа ${repo.groupCode} · ID ${repo.memberId.substring(0, repo.memberId.length > 8 ? 8 : repo.memberId.length)}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const GroupScreen())),
            ),
          ),
          const _SectionTitle('Файлы для группы'),
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _groupCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Пароль группы',
                      hintText: 'Пусто = файлы без пароля',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => repo.setGroupPassword(v),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Если пароль задан — все файлы (копия и тренировки) '
                    'запираются им: посторонний не прочитает. Участники '
                    'группы вводят тот же пароль при загрузке файла. '
                    'Пароль передаётся словами, не через файлы.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!Trial.unlocked) ...[
            const _SectionTitle('Пробный период'),
            Builder(
              builder: (context) {
                final left = Trial.daysLeft;
                final soon = left <= 7;
                return Card(
                  color: soon
                      ? Theme.of(context).colorScheme.errorContainer
                      : Theme.of(context).colorScheme.surfaceContainerHigh,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(soon ? Icons.hourglass_bottom : Icons.event_note,
                                color: soon
                                    ? Theme.of(context).colorScheme.error
                                    : Theme.of(context).colorScheme.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                soon
                                    ? 'Пробный период заканчивается: '
                                        'осталось $left ${_daysWord(left)}'
                                    : 'Пробный период: осталось $left ${_daysWord(left)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Успей написать отзыв боту ${Trial.botMention} — '
                          'он пришлёт код, и приложение останется '
                          'разблокированным навсегда. Код можно ввести '
                          'в любой момент, даже после окончания срока.',
                          style: TextStyle(
                              fontSize: 12.5,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final uri = Uri.parse(Trial.botUrl);
                              if (await canLaunchUrl(uri)) {
                                await launchUrl(uri,
                                    mode: LaunchMode.externalApplication);
                              }
                            },
                            icon: const Icon(Icons.send, size: 18),
                            label: Text('Открыть ${Trial.botMention}'),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
          const _SectionTitle('О приложении'),
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('О приложении'),
              subtitle: const Text('Версия, что за приложение и где данные'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const AboutScreen())),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _personTile(Person person) {
    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        leading: personAvatar(person, radius: 20),
        title: Text(person.name),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Изменить имя',
              icon: const Icon(Icons.edit),
              onPressed: () => _showPersonDialog(person),
            ),
            IconButton(
              tooltip: 'Удалить',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _confirmDelete(person),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPersonDialog(Person? person) async {
    final res = await showDialog<_PersonResult>(
      context: context,
      builder: (_) => _PersonDialog(person: person),
    );
    if (res == null || res.name.isEmpty) return;
    if (person == null) {
      final p = repo.addPerson(res.name);
      if (res.photo != null) repo.setAvatar(p, res.photo);
    } else {
      repo.renamePerson(person, res.name);
      // Фото может измениться (в т.ч. на null — «убрать фото»),
      // поэтому ставим всегда, если оно не совпадает с текущим.
      if (!_sameBytes(person.avatar, res.photo)) {
        repo.setAvatar(person, res.photo);
      }
    }
    setState(() {});
  }

  /// Совпадают ли два фото (или оба пустые).
  static bool _sameBytes(Uint8List? a, Uint8List? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _confirmDelete(Person person) {
    if (repo.people.length <= 1) {
      _snack('Должен остаться хотя бы один человек');
      return;
    }
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Удалить ${person.name}?'),
        content: const Text('Все его записи тренировок тоже будут удалены.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
          FilledButton(
            onPressed: () {
              repo.deletePerson(person);
              // Участник ушёл — его дни тренировок могли выпасть из текста
              // напоминаний, пересчитаем.
              if (repo.remindersOn) _rescheduleReminders();
              Navigator.pop(context);
              setState(() {});
            },
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
  }

  Future<void> _showExport() async {
    final data = repo.exportJson();
    final copied = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Резервная копия'),
        content: SizedBox(
          width: 600,
          child: SingleChildScrollView(
            child: SelectableText(
              data,
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Закрыть'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.copy),
            label: const Text('Копировать'),
          ),
        ],
      ),
    );
    if (copied != true) return;
    await Clipboard.setData(ClipboardData(text: data));
    _snack('Данные скопированы. Сохраните их в заметках или отправьте себе.');
  }

  Future<void> _showImport() async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Восстановить из копии'),
        content: SizedBox(
          width: 600,
          child: TextField(
            controller: controller,
            autofocus: true,
            minLines: 4,
            maxLines: 10,
            decoration: const InputDecoration(
              hintText: 'Вставьте сюда сохранённый текст',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Восстановить'),
          ),
        ],
      ),
    );
    if (text == null || text.trim().isEmpty) return;
    final ok = repo.importJson(text);
    if (ok) {
      setState(() {});
      _snack('Данные восстановлены');
    } else {
      _snack('Не получилось прочитать текст — проверьте, что скопировано целиком');
    }
  }

  // ---------- Файловый обмен (правка 21.10.2026) ----------

  /// Сохранить копию всей истории файлом и отправить системным окном
  /// «Поделиться» (Android 11+ приложениям писать в «Загрузки» напрямую
  /// запрещает — оттуда файл и ляжет в «Загрузки» через «Сохранить»).
  Future<void> _exportToFile() async {
    final marks = await _askMarks();
    if (marks == null) return;
    try {
      final text = buildHistoryJson(repo,
          group: marks.$1,
          purpose: marks.$2,
          password: repo.groupPassword.isEmpty ? null : repo.groupPassword);
      final name =
          'Журнал-тренировок-копия-${isoDate(DateTime.now())}.json';
      final file = File('${Directory.systemTemp.path}/$name');
      await file.writeAsString(text, flush: true);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/json')],
        text: 'Копия журнала тренировок — сохраните в Загрузки или отправьте',
      );
    } catch (_) {
      _snack('Не получилось подготовить файл');
    }
  }

  /// Загрузить копию из файла: определяем метку — история или тренировка.
  Future<void> _importFromFile() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final bytes = res.files.first.bytes;
    if (bytes == null || bytes.isEmpty) {
      _snack('Файл пустой');
      return;
    }
    final raw = utf8.decode(bytes, allowMalformed: true);

    // Пароль: если файл заперт — спросим.
    String? password = repo.groupPassword.isEmpty ? null : repo.groupPassword;
    TransferFile? parsed;
    try {
      parsed = parseTransferFile(raw, password: password);
    } on TransferPasswordNeeded {
      password = await _askPassword();
      if (password == null) return;
      try {
        parsed = parseTransferFile(raw, password: password);
      } on TransferPasswordWrong {
        _snack('Пароль не подошёл');
        return;
      } on FormatException catch (e) {
        _snack(e.message);
        return;
      }
    } on TransferPasswordWrong {
      _snack('Пароль не подошёл');
      return;
    } on FormatException catch (e) {
      _snack(e.message);
      return;
    }

    if (parsed.kind == 'workout') {
      // Одна тренировка — вливаем, ничего не заменяя.
      final ok = await _confirm(
        title: 'Влить тренировку?',
        message:
            'Тренировка за ${parsed.date ?? '?'}'
            '${parsed.group == null ? '' : '\nГруппа: ${parsed.group}'}'
            '${parsed.purpose == null ? '' : '\nДля: ${parsed.purpose}'}'
            '\n\nЗаписи добавятся к вашим, ничего не затирается.',
        action: 'Влить',
      );
      if (ok != true) return;
      final report = mergeWorkout(repo, parsed);
      setState(() {});
      _snack('Готово: $report');
      return;
    }

    // История — полная замена (как текстовый импорт).
    final ok = await _confirm(
      title: 'Заменить все данные?',
      message:
          'Это ФАЙЛ ИСТОРИИ'
          '${parsed.group == null ? '' : '\nГруппа: ${parsed.group}'}'
          '${parsed.purpose == null ? '' : '\nДля: ${parsed.purpose}'}'
          '\n\nВСЕ текущие данные будут заменены данными из файла!',
      action: 'Заменить',
    );
    if (ok != true) return;
    final done = repo.importJson(parsed.data);
    if (done) {
      setState(() {});
      _snack('Данные восстановлены из файла');
    } else {
      _snack('Не получилось прочитать файл');
    }
  }

  /// Отправить файл ОДНОЙ тренировки участникам группы (п.6).
  Future<void> _sendWorkoutFile() async {
    // Выбор даты: последние записанные даты сверху.
    final dates = repo.recordedDates().toList()..sort((a, b) => b.compareTo(a));
    if (dates.isEmpty) {
      _snack('Пока нет записанных тренировок');
      return;
    }
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: SizedBox(
          height: 420,
          child: ListView(
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Какую тренировку отправить?',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              for (final d in dates.take(60))
                ListTile(
                  title: Text(formatDateRu(DateTime.parse(d))),
                  subtitle: Text(_workoutSummaryLine(DateTime.parse(d))),
                  onTap: () => Navigator.pop(context, DateTime.parse(d)),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;

    // Метка адресата/группы (правка 21.10.2026: п.6 — чтобы файлы группы
    // было видно, кому и от кого).
    final marks = await _askMarks();
    if (marks == null) return;

    final text = buildWorkoutJson(repo, picked,
        group: marks.$1,
        purpose: marks.$2,
        password: repo.groupPassword.isEmpty ? null : repo.groupPassword);
    final name = 'Тренировка-${isoDate(picked)}.json';
    final file = File('${Directory.systemTemp.path}/$name');
    try {
      await file.writeAsString(text, flush: true);
    } catch (_) {
      _snack('Не получилось подготовить файл');
      return;
    }
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'application/json')],
      text: 'Тренировка ${formatDateRu(picked)} · подходов: ${_daySetsCount(picked)} · '
          'тоннаж ≈ ${grouped(_dayVolume(picked))} кг',
    );
  }

  int _daySetsCount(DateTime date) {
    var n = 0;
    for (final p in repo.people) {
      n += repo.dayStats(date, p.id).$1;
    }
    return n;
  }

  double _dayVolume(DateTime date) {
    var v = 0.0;
    for (final p in repo.people) {
      v += repo.dayStats(date, p.id).$2;
    }
    return v;
  }

  String _workoutSummaryLine(DateTime date) {
    final n = _daySetsCount(date);
    if (n == 0) return 'подходов нет';
    return '$n подх. · ${grouped(_dayVolume(date))} кг';
  }

  Future<String?> _askPassword() {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Файл заперт паролем'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Пароль группы',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена')),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text),
            child: const Text('Открыть'),
          ),
        ],
      ),
    );
  }

  /// Диалог меток файла: группа и кому предназначен (оба необязательны).
  /// Возвращает (группа, адресат) или null — отменили.
  Future<(String?, String)?> _askMarks() {
    final groupCtrl = TextEditingController();
    final toCtrl = TextEditingController();
    return showDialog<(String?, String)>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Метка файла'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: groupCtrl,
              decoration: const InputDecoration(
                labelText: 'Группа (необязательно)',
                hintText: 'Например: СБ',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: toCtrl,
              decoration: const InputDecoration(
                labelText: 'Кому предназначен (необязательно)',
                hintText: 'Например: Дима',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена')),
          FilledButton(
            onPressed: () => Navigator.pop(
                context, (groupCtrl.text.trim(), toCtrl.text.trim())),
            child: const Text('Отправить'),
          ),
        ],
      ),
    );
  }

  Future<bool?> _confirm(
      {required String title, required String message, required String action}) {
    return showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

/// Результат диалога участника: имя и выбранное фото (null — фото нет).
class _PersonResult {
  final String name;
  final Uint8List? photo;
  const _PersonResult(this.name, this.photo);
}

/// Диалог участника: имя + фото-аватарка (выбрать из галереи или убрать).
/// Ничего не пишет в хранилище — результат применяет вызвавшая сторона.
class _PersonDialog extends StatefulWidget {
  final Person? person;
  const _PersonDialog({this.person});

  @override
  State<_PersonDialog> createState() => _PersonDialogState();
}

class _PersonDialogState extends State<_PersonDialog> {
  late final TextEditingController _controller;
  Uint8List? _photo;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.person?.name ?? '');
    _photo = widget.person?.avatar;
    // Чтобы буква в кружке обновлялась, пока печатаете имя.
    _controller.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;
      setState(() => _photo = bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не получилось выбрать фото')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(context, _PersonResult(name, _photo));
  }

  @override
  Widget build(BuildContext context) {
    // Превью: фото из диалога, буква — по набираемому имени.
    final previewPerson = Person(
      id: widget.person?.id ?? 'preview',
      name: _controller.text.trim(),
      avatar: _photo,
    );

    return AlertDialog(
      title: Text(widget.person == null ? 'Новый участник' : 'Участник'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                personAvatar(previewPerson, radius: 40),
                Material(
                  color: Theme.of(context).colorScheme.primary,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _pickPhoto,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.camera_alt, size: 18, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _pickPhoto,
              icon: const Icon(Icons.photo_library_outlined, size: 18),
              label: Text(_photo == null ? 'Выбрать фото' : 'Заменить фото'),
            ),
            if (_photo != null)
              TextButton.icon(
                onPressed: () => setState(() => _photo = null),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Убрать фото'),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Имя'),
              onSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
        FilledButton(onPressed: _save, child: const Text('Сохранить')),
      ],
    );
  }
}

/// Склонение «день/дня/дней» для счётчика триала.
String _daysWord(int n) {
  final mod10 = n % 10, mod100 = n % 100;
  if (mod10 == 1 && mod100 != 11) return 'день';
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'дня';
  return 'дней';
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 16, 6, 6),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          letterSpacing: 1,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

/// Страница «О приложении» (правка Паши 14.10): версия, что за приложение,
/// что умеет тренер, где хранятся данные и совет сделать копию.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(title: const Text('О приложении')),
      body: ListView(
        // Запас снизу — низ экрана перекрывают кнопки управления телефона.
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 16 + MediaQuery.of(context).viewPadding.bottom + 48),
        children: [
          Center(
            child: Icon(Icons.fitness_center,
                size: 56, color: theme.colorScheme.primary),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text('Журнал тренировок',
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold)),
          ),
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (_, snap) => Center(
              child: Text(
                'Версия ${snap.data?.version ?? '…'}'
                '+${snap.data?.buildNumber ?? ''}',
                style: TextStyle(fontSize: 13, color: muted),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const _AboutCard(
            icon: Icons.menu_book,
            title: 'Что это',
            text: 'Дневник тренировок для себя и друзей: подходы, веса, '
                'статистика, таймер отдыха, видео техники и заметки.',
          ),
          const _AboutCard(
            icon: Icons.fitness_center,
            title: 'Тренер',
            text: 'Офлайн-тренер без интернета: анкета, подбор программы, '
                'план на сегодня, подбадривание во время тренировки и отчёт '
                'по циклу. Всё считается по правилам — никакого облака.',
          ),
          const _AboutCard(
            icon: Icons.lock_outline,
            title: 'Где данные',
            text: 'Только на этом устройстве — интернет приложению не нужен. '
                'Копию можно сохранить и восстановить в разделе «Данные» '
                'экрана «Настройки».',
          ),
          Card(
            color: theme.colorScheme.surfaceContainerHigh,
            elevation: 0,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Сейчас в приложении',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(
                    'Участников: ${repo.people.length} · '
                    'Упражнений: ${repo.exercises.length} · '
                    'Записей тренировок: ${repo.sessions.length}',
                    style: TextStyle(fontSize: 13.5, color: muted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            color: theme.colorScheme.surfaceContainerHigh,
            elevation: 0,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ListTile(
              leading: Icon(
                  Trial.unlocked
                      ? Icons.verified_outlined
                      : Icons.hourglass_bottom,
                  color: theme.colorScheme.primary),
              title: const Text('Пробный период'),
              subtitle: Text(Trial.unlocked
                  ? 'Разблокировано навсегда'
                  : Trial.daysLeft > 0
                      ? 'Осталось дней: ${Trial.daysLeft} из ${Trial.days}'
                      : 'Пробный период закончился'),
            ),
          ),
          Card(
            color: theme.colorScheme.surfaceContainerHigh,
            elevation: 0,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: const _FeedbackCard(),
          ),
          const SizedBox(height: 8),
          Text(
            'Совет: раз в месяц сохраняйте резервную копию '
            '(экран «Настройки» → «Данные») — если телефон потеряется, '
            'данные не потеряются.',
            style: TextStyle(fontSize: 12.5, color: muted),
          ),
        ],
      ),
    );
  }
}

/// Карточка «Жалоба, вопрос или предложение» (правка Паши 20.10).
///
/// Механика: интернета в приложении нет, поэтому сообщение собирается
/// вручную — пишем текст (что хотелось бы видеть или что сломалось) и жмём
/// «Скопировать»: в буфер попадает текст + последняя ошибка приложения
/// (если была). Дальше Паша вставляет это в Телеграм.
class _FeedbackCard extends StatefulWidget {
  const _FeedbackCard();

  @override
  State<_FeedbackCard> createState() => _FeedbackCardState();
}

class _FeedbackCardState extends State<_FeedbackCard> {
  static const String _prefsKey = 'workout_feedback';
  final TextEditingController _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Черновик сохраняется сразу — закрыл экран, не потерял.
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey) ?? '';
    if (!mounted) return;
    if (saved.isNotEmpty) _controller.text = saved;
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, _controller.text.trim());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Что уйдёт в буфер: пожелание + лог последней ошибки (если был).
  String _message() {
    final b = StringBuffer();
    final wish = _controller.text.trim();
    b.writeln(wish.isEmpty
        ? 'Жалоба, вопрос или предложение из «Журнала тренировок»:'
        : wish);
    final err = ErrorLog.lastError;
    if (err != null) {
      b.writeln();
      b.writeln('--- Последняя ошибка приложения ---');
      b.write(err);
    }
    return b.toString();
  }

  Future<void> _copy() async {
    await _save();
    await Clipboard.setData(ClipboardData(text: _message()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Скопировано — вставь в Телеграм')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final hasError = ErrorLog.lastError != null;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.bug_report_outlined, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Жалоба, вопрос или предложение',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
            'Напиши, что хотелось бы видеть в приложении или что сломалось. '
            'Интернета здесь нет — текст копируется в буфер, дальше вставь '
            'его в Телеграм.',
            style: TextStyle(fontSize: 12.5, color: muted),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _controller,
            minLines: 3,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Например: хочу видеть вес до подхода и после',
              isDense: true,
            ),
            onChanged: (_) => _save(),
          ),
          if (hasError) ...[
            const SizedBox(height: 6),
            Text('К сообщению приложится последняя ошибка приложения.',
                style: TextStyle(fontSize: 12, color: muted)),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _copy,
              icon: const Icon(Icons.copy),
              label: const Text('Скопировать для Телеграма'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Карточка-абзац на странице «О приложении».
class _AboutCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  const _AboutCard({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.surfaceContainerHigh,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 22, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(text, style: const TextStyle(height: 1.35)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
