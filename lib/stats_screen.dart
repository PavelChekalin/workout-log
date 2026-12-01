import 'package:flutter/material.dart';

import 'data.dart';
import 'ui.dart';

/// Статистика (Этап 2): можно смотреть по одному упражнению или по набору.
/// 1) сверху — по каждому участнику: эта неделя, прошлая, рекорд за всё время;
/// 2) ниже — история по датам (новые сверху) и график лучшего веса.
class StatsScreen extends StatefulWidget {
  final String? initialExerciseId;
  const StatsScreen({super.key, this.initialExerciseId});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  final repo = Repository.instance;

  /// false — одно упражнение, true — все упражнения выбранного набора.
  bool bySet = false;
  String? selectedId;
  String? selectedSetId;

  /// Имена участников, линии которых скрыты на графике (этап 3).
  final Set<String> hiddenPeople = <String>{};

  /// id упражнений, по которым считаем статистику.
  Set<String> get ids {
    if (bySet) {
      return repo.setById(selectedSetId)?.exerciseIds.toSet() ?? <String>{};
    }
    return selectedId == null ? <String>{} : {selectedId!};
  }

  @override
  void initState() {
    super.initState();
    if (repo.exercises.isNotEmpty) {
      selectedId = widget.initialExerciseId != null &&
              repo.exercises.any((e) => e.id == widget.initialExerciseId)
          ? widget.initialExerciseId
          : repo.exercises.first.id;
      // Если пришли с упражнения — откроем набор, в который оно входит.
      if (repo.workoutSets.isNotEmpty) {
        final own = repo.workoutSets.where(
            (s) => s.exerciseIds.contains(selectedId));
        selectedSetId = own.isNotEmpty ? own.first.id : repo.workoutSets.first.id;
      }
    } else if (repo.workoutSets.isNotEmpty) {
      bySet = true;
      selectedSetId = repo.workoutSets.first.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final nothing = repo.exercises.isEmpty && repo.workoutSets.isEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Статистика')),
      body: nothing
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Сначала добавьте упражнения или наборы.',
                    textAlign: TextAlign.center),
              ),
            )
          : ListView(
              padding: EdgeInsets.fromLTRB(
                  16, 16, 16, 16 + MediaQuery.of(context).viewPadding.bottom + 48),
              children: [
                Text('Показывать:',
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),
                DropdownButton<bool>(
                  value: bySet,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: false, child: Text('Упражнение')),
                    DropdownMenuItem(value: true, child: Text('Набор')),
                  ],
                  onChanged: (v) => setState(() => bySet = v ?? false),
                ),
                const SizedBox(height: 8),
                _selectionDropdown(),
                if (ids.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      bySet ? 'В этом наборе упражнений нет.' : 'Выберите упражнение.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Theme.of(context).disabledColor),
                    ),
                  )
                else ...[
                  const SizedBox(height: 16),
                  if (repo.people.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text('Нет участников — добавьте их в Настройках.',
                          textAlign: TextAlign.center),
                    )
                  else
                    ...repo.people.map(_personCard),
                  const SizedBox(height: 8),
                  Text('Прогресс — лучший вес',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  _progressSection(),
                  const SizedBox(height: 24),
                  Text('История',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  ..._history(),
                ],
              ],
            ),
    );
  }

  /// Выпадающий список: набор или упражнение в зависимости от режима.
  Widget _selectionDropdown() {
    if (bySet) {
      if (repo.workoutSets.isEmpty) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('Наборов пока нет — создайте их в «Наборах».'),
        );
      }
      return DropdownButton<String>(
        value: repo.setById(selectedSetId) == null
            ? repo.workoutSets.first.id
            : selectedSetId,
        isExpanded: true,
        items: repo.workoutSets
            .map((s) => DropdownMenuItem(value: s.id, child: Text(s.name)))
            .toList(),
        onChanged: (v) => setState(() => selectedSetId = v),
      );
    }
    if (repo.exercises.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Text('Упражнений пока нет — добавьте на главном экране.'),
      );
    }
    return DropdownButton<String>(
      value: selectedId,
      isExpanded: true,
      items: repo.exercises
          .map((e) => DropdownMenuItem(value: e.id, child: Text(e.name)))
          .toList(),
      onChanged: (v) => setState(() => selectedId = v),
    );
  }

  Widget _personCard(Person person) {
    final thisStart = weekStart(DateTime.now());
    final lastStart = thisStart.subtract(const Duration(days: 7));

    final thisWeek = _setsInWeek(ids, person.id, thisStart);
    final lastWeek = _setsInWeek(ids, person.id, lastStart);
    final record = _bestRecord(ids, person.id);
    final color = personColor(person.id);

    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                personAvatar(person, radius: 15),
                const SizedBox(width: 10),
                Text(person.name,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _statCell('Эта неделя', thisWeek, color)),
                Expanded(child: _statCell('Прошлая', lastWeek, color)),
                Expanded(child: _recordCell(record, color)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Ячейка недели: сколько подходов + три лучших (лучший — цветом).
  Widget _statCell(String title, List<SetEntry> sets, Color color) {
    final top = _top(sets, 3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: TextStyle(
                fontSize: 11.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 3),
        Text(
          sets.isEmpty ? '—' : '${sets.length} подх.',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
        for (var i = 0; i < top.length; i++)
          Text(
            fmtSet(top[i]),
            style: i == 0
                ? TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 15, color: color)
                : TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
      ],
    );
  }

  /// Ячейка рекорда: самый тяжёлый взятый вес за всё время.
  Widget _recordCell(SetEntry? record, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.emoji_events, size: 14, color: color),
            const SizedBox(width: 3),
            Text('Рекорд',
                style: TextStyle(
                    fontSize: 11.5,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
        const SizedBox(height: 3),
        const Text('за всё время',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        Text(
          record == null ? '—' : fmtSet(record),
          style: TextStyle(
              fontWeight: FontWeight.bold, fontSize: 15, color: color),
        ),
      ],
    );
  }

  List<Widget> _history() {
    final list = repo.sessions
        .where((s) => ids.contains(s.exerciseId) && s.sets.isNotEmpty)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    if (list.isEmpty) {
      return [
        Text('Записей пока нет.',
            style: TextStyle(color: Theme.of(context).disabledColor)),
      ];
    }

    return list.map((s) {
      final person = repo.people.where((p) => p.id == s.personId).toList();
      final name = person.isEmpty ? '—' : person.first.name;
      final ex = repo.exercises.where((e) => e.id == s.exerciseId).toList();
      // В режиме набора подписываем, какое упражнение набора сделали.
      final label = bySet && ex.isNotEmpty ? '${ex.first.name}: ' : '';
      final setsStr = s.sets.map((e) => fmtSet(e)).join('   ');
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              formatDateShortRu(DateTime.parse(s.date)),
              style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600),
            ),
            Text('$name: $label$setsStr'),
          ],
        ),
      );
    }).toList();
  }

  /// Подходы человека за неделю, начинающуюся с [start], по всем [ids].
  List<SetEntry> _setsInWeek(Set<String> ids, String personId, DateTime start) {
    final end = start.add(const Duration(days: 7));
    final result = <SetEntry>[];
    for (final s in repo.sessions) {
      if (!ids.contains(s.exerciseId) ||
          s.personId != personId ||
          s.sets.isEmpty) {
        continue;
      }
      final d = DateTime.parse(s.date);
      if (!d.isBefore(start) && d.isBefore(end)) {
        result.addAll(s.sets);
      }
    }
    return result;
  }

  /// Лучший рекорд среди всех упражнений набора.
  SetEntry? _bestRecord(Set<String> ids, String personId) {
    SetEntry? best;
    for (final id in ids) {
      final e = repo.personalRecord(id, personId);
      if (e == null) continue;
      if (best == null ||
          (e.weight ?? 0) > (best.weight ?? 0) ||
          ((e.weight ?? 0) == (best.weight ?? 0) && e.reps > best.reps)) {
        best = e;
      }
    }
    return best;
  }

  /// Лучшие подходы: по весу × повторениям, не больше [count].
  List<SetEntry> _top(List<SetEntry> sets, int count) {
    final sorted = [...sets]
      ..sort((a, b) => ((b.weight ?? 0) * b.reps)
          .compareTo((a.weight ?? 0) * a.reps));
    return sorted.take(count).toList();
  }

  /// График «лучший вес по датам» — по линии на каждого участника.
  Widget _progressSection() {
    final dates = <String>{};
    for (final s in repo.sessions) {
      if (ids.contains(s.exerciseId) && s.sets.any((e) => e.weight != null)) {
        dates.add(s.date);
      }
    }
    if (dates.isEmpty) {
      return Text(
        'Пока нет данных с весом — график появится, когда будете записывать кг.',
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      );
    }
    final sorted = dates.toList()..sort();

    // Все линии (для легенды-фильтра) и видимые (для отрисовки).
    final allSeries = repo.people.map((p) {
      final values = <double?>[];
      for (final d in sorted) {
        double? best;
        for (final s in repo.sessions) {
          if (!ids.contains(s.exerciseId) ||
              s.personId != p.id ||
              s.date != d) {
            continue;
          }
          for (final e in s.sets) {
            final w = e.weight;
            if (w == null) continue;
            if (best == null || w > best) best = w;
          }
        }
        values.add(best);
      }
      return _Series(p.name, personColor(p.id), values, p.id);
    }).toList();
    final visible = allSeries.where((s) => !hiddenPeople.contains(s.personId)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text('Все линии скрыты — нажмите имя ниже, чтобы показать.',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          )
        else
          SizedBox(
            height: 190,
            child: CustomPaint(
              size: Size.infinite,
              painter: _ChartPainter(visible, Theme.of(context).colorScheme, sorted),
            ),
          ),
        const SizedBox(height: 6),
        Text('Кто на графике (нажмите, чтобы убрать/вернуть):',
            style: TextStyle(
                fontSize: 11.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final s in allSeries)
              FilterChip(
                avatar: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: s.color, shape: BoxShape.circle),
                ),
                label: Text(s.label, style: const TextStyle(fontSize: 12)),
                selected: !hiddenPeople.contains(s.personId),
                onSelected: (on) => setState(() {
                  if (on) {
                    hiddenPeople.remove(s.personId);
                  } else {
                    hiddenPeople.add(s.personId);
                  }
                }),
              ),
          ],
        ),
      ],
    );
  }
}

/// Одна линия на графике: подпись, цвет и значения (null — нет данных в точке).
class _Series {
  final String label;
  final Color color;
  final List<double?> values;
  final String personId;
  _Series(this.label, this.color, this.values, this.personId);
}

/// Простой график без сторонних библиотек: сетка + ломаные линии по людям.
class _ChartPainter extends CustomPainter {
  final List<_Series> series;
  final ColorScheme scheme;
  final List<String> dates;

  _ChartPainter(this.series, this.scheme, this.dates);

  @override
  void paint(Canvas canvas, Size size) {
    const left = 40.0, right = 12.0, top = 10.0, bottom = 22.0;
    final plotW = size.width - left - right;
    final plotH = size.height - top - bottom;
    if (plotW <= 0 || plotH <= 0) return;

    final all = <double>[];
    for (final s in series) {
      for (final v in s.values) {
        if (v != null) all.add(v);
      }
    }
    if (all.isEmpty) return;

    var minV = all.reduce((a, b) => a < b ? a : b);
    var maxV = all.reduce((a, b) => a > b ? a : b);
    if (minV == maxV) {
      minV -= 5;
      maxV += 5;
    }
    final pad = (maxV - minV) * 0.12;
    minV -= pad;
    maxV += pad;

    final grid = Paint()
      ..color = scheme.outlineVariant.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    final textStyle = TextStyle(color: scheme.onSurfaceVariant, fontSize: 10);

    void drawLabel(String t, Offset o, {bool right = false, bool center = false}) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: textStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = right
          ? o.dx - tp.width
          : center
              ? o.dx - tp.width / 2
              : o.dx;
      tp.paint(canvas, Offset(dx, o.dy - tp.height / 2));
    }

    String fmtV(double v) =>
        v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

    final n = series.isEmpty ? 0 : series.first.values.length;
    double yOf(double v) => top + (maxV - v) / (maxV - minV) * plotH;
    double xOf(int i) =>
        n <= 1 ? left + plotW / 2 : left + plotW * i / (n - 1);

    for (final frac in const [0.0, 0.5, 1.0]) {
      final y = top + plotH * frac;
      canvas.drawLine(Offset(left, y), Offset(left + plotW, y), grid);
      final v = maxV - (maxV - minV) * frac;
      drawLabel(fmtV(v), Offset(left - 6, y), right: true);
    }

    for (final s in series) {
      final line = Paint()
        ..color = s.color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final dot = Paint()..color = s.color;
      final path = Path();
      var started = false;
      for (var i = 0; i < s.values.length; i++) {
        final v = s.values[i];
        if (v == null) {
          started = false;
          continue;
        }
        final p = Offset(xOf(i), yOf(v));
        if (!started) {
          path.moveTo(p.dx, p.dy);
          started = true;
        } else {
          path.lineTo(p.dx, p.dy);
        }
        canvas.drawCircle(p, 3, dot);
      }
      canvas.drawPath(path, line);
    }

    // Подписи по оси X: первая и последняя даты.
    if (dates.isNotEmpty) {
      String shortDate(String iso) {
        final p = iso.split('-');
        if (p.length < 3) return iso;
        return '${int.parse(p[2])}.${int.parse(p[1])}';
      }

      drawLabel(shortDate(dates.first),
          Offset(xOf(0), size.height - 8), center: true);
      if (n > 1) {
        drawLabel(shortDate(dates.last),
            Offset(xOf(n - 1), size.height - 8), center: true);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) => true;
}
