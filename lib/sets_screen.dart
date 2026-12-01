// ---------------------------------------------------------------------------
// Экран «Наборы» (Этап 1, 30.11.2026).
//
// Набор — группа упражнений на день («Спина», «Ноги»...). Здесь:
//   * расписание: день недели -> набор (пользователь сам настраивает дни);
//   * список наборов: переименовать, состав, удалить;
//   * готовые наборы из каталога (Спина, Ноги, Грудь, Руки, Плечи, Корпус).
//
// Подмена набора на конкретную дату — кнопка «Сменить» на главном экране,
// здесь её нет: расписание здесь, разовые дни — там.
// ---------------------------------------------------------------------------

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'catalog.dart';
import 'data.dart';
import 'trainer_apply.dart';

/// Общий лист выбора набора на дату: «Сменить набор» на главном и в Тренере.
/// Возвращает true, если выбор изменился.
Future<bool> showSetPickerSheet(BuildContext context, DateTime date) async {
  final repo = Repository.instance;
  final current = repo.setIdForDate(date);
  final picked = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Набор на ${formatDateShortRu(date)}',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          for (final s in repo.workoutSets)
            RadioListTile<String>(
              value: s.id,
              groupValue: current,
              title: Text(s.name),
              subtitle: Text('упражнений: ${s.exerciseIds.length}'),
              onChanged: (v) => Navigator.pop(ctx, v),
            ),
          RadioListTile<String>(
            value: '',
            groupValue: current ?? '',
            title: const Text('Без набора'),
            onChanged: (v) => Navigator.pop(ctx, v),
          ),
        ],
      ),
    ),
  );
  if (picked == null) return false;
  repo.assignDateSet(date, picked.isEmpty ? null : picked);
  return true;
}

/// Готовые наборы: имя -> ключи техники из каталога (все 25 упражнений).
const Map<String, List<String>> kReadySets = {
  'Спина': ['row_barbell', 'pulldown', 'row_cable', 'pullup', 'hyperext'],
  'Ноги': ['squat', 'deadlift', 'rdl', 'legpress', 'lunge', 'calf'],
  'Грудь': ['bench', 'bench_dumbbell', 'fly', 'dip'],
  'Руки': ['curl_barbell', 'curl_hammer', 'triceps_fr', 'triceps_push'],
  'Плечи': ['ohp', 'lateral_raise', 'shrug'],
  'Корпус': ['plank', 'crunch', 'legraise'],
};

class SetsScreen extends StatefulWidget {
  const SetsScreen({super.key});

  @override
  State<SetsScreen> createState() => _SetsScreenState();
}

class _SetsScreenState extends State<SetsScreen> {
  final repo = Repository.instance;

  ColorScheme get _cs => Theme.of(context).colorScheme;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Наборы'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Расписание на неделю',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
          Text(
            'Какой набор в какой день. Набор не назначен — день свободный.',
            style: TextStyle(fontSize: 12, color: _cs.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          for (var wd = 1; wd <= 7; wd++) _scheduleRow(wd),
          const Divider(height: 32),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Мои наборы',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ),
                TextButton.icon(
                  onPressed: _createSet,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Набор'),
                ),
                TextButton.icon(
                  onPressed: _readySetsSheet,
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: const Text('Готовые'),
                ),
              ],
            ),
          ),
          if (repo.workoutSets.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(
                'Наборов пока нет. Возьмите готовый (Спина, Ноги, Грудь…) '
                'или создайте свой.',
                style: TextStyle(color: _cs.onSurfaceVariant),
              ),
            )
          else
            for (final s in repo.workoutSets) _setCard(s),
        ],
      ),
    );
  }

  // ---------- Расписание ----------

  Widget _scheduleRow(int wd) {
    final set = repo.setForWeekday(wd);
    return ListTile(
      dense: true,
      leading: SizedBox(
        width: 34,
        child: Text(weekdaysShort[wd - 1],
            style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      title: Text(
        set?.name ?? 'Свободный день',
        style: set == null
            ? TextStyle(color: _cs.onSurfaceVariant)
            : const TextStyle(fontWeight: FontWeight.w600),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _pickWeekdaySet(wd),
    );
  }

  Future<void> _pickWeekdaySet(int wd) async {
    final currentId = repo.schedule[wd];
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text('Набор на ${weekdaysShort[wd - 1]}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            for (final s in repo.workoutSets)
              RadioListTile<String>(
                value: s.id,
                groupValue: currentId,
                title: Text(s.name),
                subtitle: Text('упражнений: ${s.exerciseIds.length}'),
                onChanged: (v) => Navigator.pop(ctx, v),
              ),
            RadioListTile<String>(
              value: '',
              groupValue: currentId ?? '',
              title: const Text('Свободный день'),
              subtitle: const Text('Набор не показывать'),
              onChanged: (v) => Navigator.pop(ctx, v),
            ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    repo.assignWeekdaySet(wd, picked.isEmpty ? null : picked);
    setState(() {});
  }

  // ---------- Список наборов ----------

  Widget _setCard(WorkoutSet s) {
    final days = [
      for (final e in repo.schedule.entries)
        if (e.value == s.id) weekdaysShort[e.key - 1],
    ];
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      elevation: 0,
      color: _cs.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        title: Text(s.name,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(days.isEmpty
            ? 'упражнений: ${s.exerciseIds.length} · не назначен на дни'
            : 'упражнений: ${s.exerciseIds.length} · ${days.join(', ')}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Изменить',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _openEdit(s),
            ),
            IconButton(
              tooltip: 'Удалить',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _deleteSet(s),
            ),
          ],
        ),
        onTap: () => _openEdit(s),
      ),
    );
  }

  Future<void> _openEdit(WorkoutSet s) async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => SetEditScreen(setId: s.id)));
    if (mounted) setState(() {});
  }

  Future<void> _createSet() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новый набор'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Название',
            hintText: 'Например: Спина',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('Создать')),
        ],
      ),
    );
    controller.dispose();
    final trimmed = name?.trim();
    if (trimmed == null || trimmed.isEmpty || !mounted) return;
    final s = repo.createSet(trimmed);
    await _openEdit(s);
  }

  Future<void> _deleteSet(WorkoutSet s) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Удалить набор «${s.name}»?'),
        content: const Text(
            'Упражнения останутся в журнале, но этот набор перестанет '
            'показываться в дни, куда был назначен.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Удалить')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    repo.deleteSet(s);
    setState(() {});
  }

  // ---------- Готовые наборы ----------

  Future<void> _readySetsSheet() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text('Готовые наборы',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            for (final entry in kReadySets.entries)
              ListTile(
                leading: const Icon(Icons.fitness_center),
                title: Text(entry.key),
                subtitle: Text('упражнений: ${entry.value.length}'),
                onTap: () => Navigator.pop(ctx, entry.key),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    if (repo.workoutSets.any((s) => s.name == picked)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Набор «$picked» уже есть — откройте его в списке')));
      return;
    }
    _addReadySet(picked, kReadySets[picked]!);
  }

  /// Создать готовый набор: подхватить упражнения по технике или создать.
  void _addReadySet(String name, List<String> techIds) {
    final ids = <String>[];
    for (final t in techIds) {
      final ex = exerciseByTech(repo, t) ??
          repo.addExercise(techById(t)?.name ?? t, const {}, techId: t);
      ids.add(ex.id);
    }
    final s = repo.createSet(name, exerciseIds: ids);
    setState(() {});
    _openEdit(s);
  }
}

/// Редактор набора: название, состав (порядок перетаскиванием, убрать),
/// добавление упражнений из журнала.
class SetEditScreen extends StatefulWidget {
  final String setId;

  const SetEditScreen({super.key, required this.setId});

  @override
  State<SetEditScreen> createState() => _SetEditScreenState();
}

class _SetEditScreenState extends State<SetEditScreen> {
  final repo = Repository.instance;
  late final TextEditingController _name;

  WorkoutSet? get _set => repo.setById(widget.setId);

  ColorScheme get _cs => Theme.of(context).colorScheme;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: _set?.name ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final set = _set;
    if (set == null) {
      // Набор удалили, пока мы были на экране.
      return Scaffold(
        appBar: AppBar(title: const Text('Набор')),
        body: const Center(child: Text('Набор удалён')),
      );
    }
    final byId = {for (final e in repo.exercises) e.id: e};
    final items = [
      for (final id in set.exerciseIds)
        if (byId[id] != null) byId[id]!,
    ];

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Набор'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Название'),
              onChanged: (v) {
                repo.renameSet(set, v);
              },
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Упражнения (${items.length})',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _addExerciseSheet(set),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Упражнение'),
                ),
              ],
            ),
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                'Пусто. Добавьте упражнение кнопкой выше — '
                'оно появится в дни этого набора.',
                style: TextStyle(color: _cs.onSurfaceVariant),
              ),
            )
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: items.length,
              onReorderStart: (_) => HapticFeedback.mediumImpact(),
              onReorder: (oldIndex, newIndex) {
                if (newIndex > oldIndex) newIndex--;
                final item = items.removeAt(oldIndex);
                items.insert(newIndex, item);
                repo.reorderExercisesInSet(set, items.map((e) => e.id).toList());
                setState(() {});
              },
              itemBuilder: (_, i) => ListTile(
                key: ValueKey(items[i].id),
                leading: const Icon(Icons.drag_handle),
                title: Text(items[i].name),
                trailing: IconButton(
                  tooltip: 'Убрать из набора',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    repo.removeExerciseFromSet(set, items[i].id);
                    setState(() {});
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Лист добавления: все упражнения журнала, которых ещё нет в наборе
  /// (в том числе «вне наборов» — их так можно вернуть).
  Future<void> _addExerciseSheet(WorkoutSet set) async {
    final have = set.exerciseIds.toSet();
    final candidates =
        repo.exercises.where((e) => !have.contains(e.id)).toList();
    final picked = await showModalBottomSheet<Exercise>(
      context: context,
      builder: (ctx) => SafeArea(
        child: candidates.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                    'Все упражнения журнала уже в этом наборе. '
                    'Новые добавляйте кнопкой «Упражнение» на главном экране.'),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text('Добавить упражнение',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                  for (final e in candidates)
                    ListTile(
                      title: Text(e.name),
                      trailing: const Icon(Icons.add),
                      onTap: () => Navigator.pop(ctx, e),
                    ),
                ],
              ),
      ),
    );
    if (picked == null || !mounted) return;
    repo.addExerciseToSet(set, picked.id);
    setState(() {});
  }
}
