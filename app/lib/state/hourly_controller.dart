import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../core/foreign_memo.dart' show shortPost;
import '../core/hourly_docx.dart';
import '../core/hourly_load.dart';
import '../core/prefs.dart';
import '../data/volgatech_api.dart';
import '../models/profile.dart';
import 'memo_controller.dart' show MemoController;

/// One class as the preview shows it.
class HourlyEntry {
  const HourlyEntry(this.lesson,
      {required this.groups,
      required this.included,
      required this.topic,
      this.planItem,
      this.edited = false});

  final HourlyClass lesson;

  /// The groups printed: the picked ones among those taught together.
  final List<String> groups;
  final bool included;

  /// What the topic column says; empty past the end of the plan.
  final String topic;

  /// Which item of its plan the topic came from, unless [edited].
  final int? planItem;

  /// Typed in for this class alone.
  final bool edited;

  HourlyRow get row => HourlyRow(
        date: lesson.date,
        hours: lesson.hours,
        groups: groups,
        type: lesson.type,
        discipline: lesson.discipline,
        topic: topic,
      );
}

/// «Почасовая нагрузка»: which disciplines go in, their topic plans, the
/// months reported and the finished «Приложение к форме 28». Everything the
/// user sets is remembered per user.
class HourlyController extends ChangeNotifier {
  HourlyController({
    required VolgatechApi api,
    required int personId,
    required Prefs prefs,
    required Future<Uint8List> Function() loadTemplate,
    PersonProfile? profile,
    DateTime? today,
  })  : _api = api,
        _personId = personId,
        _prefs = prefs,
        _profile = profile,
        _loadTemplate = loadTemplate {
    months = [MemoController.defaultMonth(today ?? DateTime.now())];
    _readDepartments();
    _readPlans();
  }

  final VolgatechApi _api;
  final int _personId;
  final Prefs _prefs;
  final Future<Uint8List> Function() _loadTemplate;
  PersonProfile? _profile;

  /// The months reported (first days), in order; never empty.
  late List<DateTime> months;
  bool loading = false;
  String? error;

  /// Whether the topic column is filled from the plans; off leaves it
  /// empty, for the teacher to fill in by hand.
  bool get fillTopics => _settings.fill;

  final Map<DateTime, List<HourlyClass>> _byMonth = {};
  final Map<String, _DepartmentSettings> _records = {};
  final Set<String> _manual = {};
  String? _selected;
  final Map<String, List<PlanTopic>> _plans = {};
  int _request = 0;
  bool _disposed = false;

  String get _prefix => 'hourly_$_personId';

  List<SalaryEntry> get _appointments {
    final salaries = _profile?.salaries ?? const <SalaryEntry>[];
    return [
      ...salaries.where((s) => s.isHourly),
      ...salaries.where((s) => !s.isHourly)
    ];
  }

  Iterable<String> get _names => _appointments
      .map((appointment) => appointment.departmentName?.trim() ?? '')
      .where((name) => name.isNotEmpty);

  Iterable<String> get _kept => _records.entries
      .where((entry) => entry.key.isNotEmpty && entry.value.filled)
      .map((entry) => entry.key);

  List<String> get departments {
    final names = {..._names, ..._manual, ..._kept};
    return names.isEmpty ? [''] : names.toList();
  }

  String get department {
    final names = departments;
    return names.contains(_selected) ? _selected! : names.first;
  }

  _DepartmentSettings get _settings =>
      _records.putIfAbsent(department, _DepartmentSettings.new);

  HourlyHeader get header => _settings.header ?? _defaultHeader();

  bool canRemoveDepartment(String name) =>
      name.isNotEmpty &&
      !_names.contains(name) &&
      departments.contains(name);

  Future<void> selectDepartment(String name) async {
    if (name == department || !departments.contains(name)) return;
    _selected = name;
    await _changeDepartments();
  }

  Future<void> addDepartment(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    if (!departments.contains(clean)) _manual.add(clean);
    _selected = clean;
    _promoteUnnamed();
    await _changeDepartments();
  }

  Future<void> removeDepartment(String name) async {
    if (!canRemoveDepartment(name)) return;
    _manual.remove(name);
    _records.remove(name);
    if (_selected == name) _selected = null;
    _rememberDepartment();
    await _changeDepartments();
  }

  void updateProfile(PersonProfile? profile) {
    if (identical(_profile, profile)) return;
    _profile = profile;
    final moved = _promoteUnnamed();
    if (_rememberDepartment() || moved) unawaited(_saveDepartments());
    _notify();
  }

  /// «Февраль — март 2026», «Сентябрь 2026», «Февраль, апрель 2026».
  String get periodLabel {
    final oneYear = months.every((m) => m.year == months.first.year);
    String named(DateTime m) {
      final n = DateFormat('LLLL', 'ru_RU').format(m);
      return oneYear ? n : '$n ${m.year}';
    }

    final text = months.length > 1 && monthsInARow(months)
        ? '${named(months.first)} — ${named(months.last)}'
        : months.map(named).join(', ');
    return text[0].toUpperCase() +
        text.substring(1) +
        (oneYear ? ' ${months.first.year}' : '');
  }

  String get _abbreviation {
    final name =
        department.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), ' ').trim();
    final words = RegExp(r'[\p{L}\p{N}]+', unicode: true)
        .allMatches(name)
        .map((match) => match[0]!)
        .toList();
    if (name.length <= 12 || words.length < 2) return name;
    return words
        .map((word) => String.fromCharCode(word.runes.first))
        .join()
        .toUpperCase();
  }

  String get fileName => [
        'Приложение к форме 28',
        _abbreviation,
        '${periodTag(months)}.docx',
      ].where((part) => part.isNotEmpty).join(' ');

  String get shareSubject => [
        'Отчет по видам выполненных работ',
        _abbreviation,
        periodLabel,
      ].where((part) => part.isNotEmpty).join(', ');

  /// The semester of the first month reported.
  String get semester => semesterLabel(months.first);

  /// That semester's disciplines, to pick from.
  List<HourlyCourse> get courses => coursesFrom([
        for (final m in semesterMonths(months.first)) ...?_byMonth[m],
      ]);

  bool isPicked(String discipline, String group) =>
      _settings.picked.contains(pickKey(discipline, group));

  bool get anyPicked => _settings.picked.isNotEmpty;

  String? pickedDepartment(String discipline, String group) {
    final pick = pickKey(discipline, group);
    final name = department;
    for (final MapEntry(:key, :value) in _records.entries) {
      if (key != name && value.picked.contains(pick)) return key;
    }
    return null;
  }

  /// The plans of the picked disciplines: discipline|type -> its classes in
  /// the semester (the most any picked group has).
  Map<String, int> get planSlots {
    final out = <String, int>{};
    for (final c in courses) {
      for (final MapEntry(key: group, value: types) in c.groups.entries) {
        if (!isPicked(c.discipline, group)) continue;
        types.forEach((t, n) {
          final k = '${c.discipline}|$t';
          if (n > (out[k] ?? 0)) out[k] = n;
        });
      }
    }
    return out;
  }

  List<PlanTopic> plan(String planKey) => _plans[planKey] ?? const [];

  /// Every class of the picked disciplines in the months reported, in date
  /// and time order, with its topic.
  List<HourlyEntry> get entries {
    final settings = _settings;
    final reported = {for (final m in months) m};
    final out = <HourlyEntry>[];
    // Topics run from the start of each semester, so a later report goes on
    // where the one before it stopped.
    final seen = <String, int>{};
    for (final c in _allClasses()) {
      final groups = pickedGroups(c, settings.picked);
      if (groups.isEmpty) continue;
      final included = !settings.excluded.contains(c.key);
      final track = '${semesterStart(c.date)}|${c.track}';
      final index = seen[track] ?? 0;
      if (included) seen[track] = index + 1;
      if (!reported.contains(DateTime(c.date.year, c.date.month))) continue;
      final typed = settings.topics[c.key];
      final fromPlan = topicAt(plan(c.planKey), index);
      out.add(HourlyEntry(
        c,
        groups: groups,
        included: included,
        topic: !settings.fill ? '' : typed ?? fromPlan?.title ?? '',
        planItem: typed == null ? fromPlan?.item : null,
        edited: typed != null,
      ));
    }
    return out;
  }

  List<HourlyRow> get rows => [
        for (final e in entries)
          if (e.included) e.row
      ];

  int get totalHours => rows.fold(0, (s, r) => s + r.hours);

  /// Loads the schedule of the months reported and of their semesters (for
  /// the disciplines and to count topics from the semester's start).
  Future<void> load({bool force = false}) async {
    final req = ++_request;
    final wanted = {
      for (final m in months) ...semesterMonths(m),
      ...months,
    }.where((m) => force || !_byMonth.containsKey(m)).toList();
    if (wanted.isEmpty) return;
    loading = true;
    error = null;
    _notify();
    try {
      final got = await Future.wait([
        for (final m in wanted)
          _api.getSchedule(_personId, m, DateTime(m.year, m.month + 1, 0)),
      ]);
      if (req != _request) return;
      for (var i = 0; i < wanted.length; i++) {
        _byMonth[wanted[i]] = hourlyClassesFrom(got[i]);
      }
    } catch (e) {
      if (req != _request) return;
      error = e.toString();
    } finally {
      if (req == _request) {
        loading = false;
        _notify();
      }
    }
  }

  Future<void> setMonths(Iterable<DateTime> picked) async {
    final ms = {for (final m in picked) DateTime(m.year, m.month)}.toList()
      ..sort();
    if (ms.isEmpty) return;
    months = ms;
    _notify();
    await load();
  }

  /// Moves the whole period a month on or back.
  Future<void> shift(int by) =>
      setMonths([for (final m in months) DateTime(m.year, m.month + by)]);

  /// Puts [discipline] in the report for [groups] (all of its groups when
  /// null), or takes it out.
  Future<void> setPicked(String discipline, bool on,
      {Iterable<String>? groups}) async {
    final all = groups ??
        [
          for (final c in courses)
            if (c.discipline == discipline) ...c.groups.keys,
        ];
    final keys = all.map((group) => pickKey(discipline, group)).toSet();
    final settings = _settings;
    if (on) {
      for (final record in _records.values) {
        record.picked.removeAll(keys);
      }
      settings.picked.addAll(keys);
    } else {
      settings.picked.removeAll(keys);
    }
    await _changeDepartments();
  }

  Future<void> savePlan(String planKey, List<PlanTopic> topics) async {
    final clean = [
      for (final t in topics)
        if (t.title.trim().isNotEmpty)
          PlanTopic(t.title.trim(), t.count.clamp(1, 99)),
    ];
    clean.isEmpty ? _plans.remove(planKey) : _plans[planKey] = clean;
    _notify();
    await _savePlans();
  }

  /// Plans read from an earlier report; returns how many disciplines and
  /// types got one. Only those taught this semester are taken.
  Future<int> importPlans(Map<String, List<PlanTopic>> plans) async {
    final known = {
      for (final c in courses)
        for (final t in c.types) '${c.discipline}|$t',
    };
    var n = 0;
    for (final MapEntry(:key, :value) in plans.entries) {
      if (!known.contains(key) || value.isEmpty) continue;
      _plans[key] = value;
      n++;
    }
    _notify();
    await _savePlans();
    return n;
  }

  Future<void> setIncluded(HourlyEntry e, bool included) async {
    final excluded = _settings.excluded;
    included ? excluded.remove(e.lesson.key) : excluded.add(e.lesson.key);
    await _changeDepartments();
  }

  /// [topic] for [e] alone; empty or null goes back to the plan's.
  Future<void> setTopic(HourlyEntry e, String? topic) async {
    final t = topic?.trim() ?? '';
    final topics = _settings.topics;
    t.isEmpty ? topics.remove(e.lesson.key) : topics[e.lesson.key] = t;
    await _changeDepartments();
  }

  /// Renames the plan item [e]'s topic came from: every class of that topic.
  Future<void> renamePlanTopic(HourlyEntry e, String title) async {
    final i = e.planItem;
    final t = title.trim();
    if (i == null || t.isEmpty) return;
    final p = [...plan(e.lesson.planKey)];
    p[i] = p[i].copyWith(title: t);
    await savePlan(e.lesson.planKey, p);
  }

  Future<void> setFillTopics(bool on) async {
    _settings.fill = on;
    await _changeDepartments();
  }

  Future<void> saveHeader(HourlyHeader h) async {
    _settings.header = h;
    await _changeDepartments();
  }

  /// The finished report for the classes that go in.
  Future<Uint8List> buildDocx() async {
    final name = department;
    final heading = header;
    final report = rows;
    return buildHourlyDocx(await _loadTemplate(), heading, report,
        department: name);
  }

  Iterable<HourlyClass> _allClasses() sync* {
    final ms = _byMonth.keys.toList()..sort();
    for (final m in ms) {
      yield* _byMonth[m]!;
    }
  }

  HourlyHeader _defaultHeader() {
    final name = department;
    final post = _appointments
        .where((appointment) =>
            name.isNotEmpty && appointment.departmentName?.trim() == name)
        .map((appointment) => shortPost(appointment.postName ?? ''))
        .where((post) => post.isNotEmpty)
        .firstOrNull;
    final main = _profile?.salariesMainFirst.firstOrNull;
    return HourlyHeader(
      teacherName: _profile?.personFIO ?? '',
      teacherPost: post ?? shortPost(main?.postName ?? ''),
    );
  }

  void _readDepartments() {
    if (_prefs.readJson('${_prefix}_departments')
        case final Map<String, Object?> json) {
      if (json['manual'] case final List<Object?> names) {
        _manual
            .addAll(names.whereType<String>().where((name) => name.isNotEmpty));
      }
      if (json['selected'] case final String name) _selected = name;
      if (json['settings'] case final Map<String, Object?> records) {
        for (final MapEntry(:key, :value) in records.entries) {
          if (value is Map<String, Object?>) {
            _records[key] = _DepartmentSettings.fromJson(value);
          }
        }
      }
      final moved = _promoteUnnamed();
      if (_rememberDepartment() || moved) unawaited(_saveDepartments());
      return;
    }
    final legacy = <String, Object?>{
      for (final field in ['picked', 'excluded', 'topics', 'fill', 'header'])
        field: _prefs.readJson('${_prefix}_$field'),
    };
    final migrate = legacy.values.any((value) => value != null);
    if (migrate) {
      _records[department] = _DepartmentSettings.fromJson(legacy);
    }
    if (_rememberDepartment() || migrate) unawaited(_saveDepartments());
  }

  bool _rememberDepartment() {
    final name = department;
    if (_selected != null || name.isEmpty) return false;
    _selected = name;
    return true;
  }

  bool _promoteUnnamed() {
    final name = departments.first;
    final settings = _records[''];
    if (name.isEmpty || settings == null) return false;
    _records.putIfAbsent(name, _DepartmentSettings.new).absorb(settings);
    _records.remove('');
    return true;
  }

  Future<void> _changeDepartments() {
    final write = _saveDepartments();
    _notify();
    return write;
  }

  Future<void> _saveDepartments() =>
      _prefs.writeJson('${_prefix}_departments', {
        'manual': _manual.toList(),
        'selected': _selected,
        'settings': {
          for (final MapEntry(:key, :value) in _records.entries)
            key: value.toJson()
        },
      });

  void _readPlans() {
    if (_prefs.readJson('${_prefix}_plans') case final Map<String, Object?> m) {
      m.forEach((k, v) {
        if (v is! List) return;
        _plans[k] = [
          for (final t in v)
            if (t is Map) PlanTopic.fromJson(Map<String, dynamic>.from(t)),
        ];
      });
    }
  }

  Future<void> _savePlans() => _prefs.writeJson('${_prefix}_plans', {
        for (final MapEntry(:key, :value) in _plans.entries)
          key: [for (final t in value) t.toJson()],
      });

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Report settings saved separately for each department.
final class _DepartmentSettings {
  _DepartmentSettings();

  _DepartmentSettings.fromJson(Map<String, Object?> json) {
    if (json['picked'] case final List<Object?> keys) {
      picked.addAll(keys.whereType<String>());
    }
    if (json['excluded'] case final List<Object?> keys) {
      excluded.addAll(keys.whereType<String>());
    }
    if (json['topics'] case final Map<String, Object?> values) {
      values.forEach((key, value) => topics[key] = '$value');
    }
    if (json['fill'] case final bool on) fill = on;
    if (json['header'] case final Map<String, Object?> value) {
      header = HourlyHeader.fromJson(value);
    }
  }

  final Set<String> picked = {};
  final Set<String> excluded = {};
  final Map<String, String> topics = {};
  bool fill = true;
  HourlyHeader? header;

  bool get filled =>
      picked.isNotEmpty ||
      excluded.isNotEmpty ||
      topics.isNotEmpty ||
      header != null;

  void absorb(_DepartmentSettings other) {
    picked.addAll(other.picked);
    excluded.addAll(other.excluded);
    other.topics.forEach((key, value) => topics.putIfAbsent(key, () => value));
    header ??= other.header;
  }

  Map<String, Object?> toJson() => {
        'picked': picked.toList(),
        'excluded': excluded.toList(),
        'topics': topics,
        'fill': fill,
        if (header != null) 'header': header!.toJson(),
      };
}
