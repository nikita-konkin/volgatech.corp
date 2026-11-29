import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:volgatech_pro/core/hourly_docx.dart';
import 'package:volgatech_pro/core/hourly_load.dart';
import 'package:volgatech_pro/core/prefs.dart';
import 'package:volgatech_pro/models/profile.dart';
import 'package:volgatech_pro/models/schedule.dart';
import 'package:volgatech_pro/state/hourly_controller.dart';

import 'fakes.dart';

String _name(String noun) => '$noun ${Random().nextInt(1 << 30)}';

Future<HourlyController> _open({
  PersonProfile? profile,
  FakeApi? api,
}) async {
  final controller = HourlyController(
    api: api ?? FakeApi(),
    personId: profile?.personId ?? 7,
    prefs: await Prefs.load(),
    profile: profile,
    today: DateTime(2026, 4, 5),
    loadTemplate: () => File(kHourlyTemplateAsset).readAsBytes(),
  );
  addTearDown(controller.dispose);
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Departments follow hourly appointments and then profile order',
      () async {
    SharedPreferences.setMockInitialValues({});
    final main = _name('Кафедра метрологии');
    final hourly = _name('Институт оптики');
    final chair = _name('Кафедра геодезии');
    final manual = _name('Центр лингвистики');
    final controller = await _open(
      profile: PersonProfile(personId: 7, salaries: [
        SalaryEntry(departmentName: main, isMainJob: true),
        SalaryEntry(departmentName: hourly, salaryType: 2),
        SalaryEntry(departmentName: main, salaryType: 2),
        const SalaryEntry(departmentName: '   '),
        SalaryEntry(departmentName: chair),
      ]),
    );
    final initial = controller.department;
    await controller.addDepartment('  $manual  ');
    await controller.addDepartment(main);
    await controller.removeDepartment(main);
    expect([
      initial,
      controller.departments
    ], [
      hourly,
      [hourly, main, chair, manual]
    ],
        reason:
            'The list lost its order or accepted a duplicate or removal from the profile');
  });

  test('The current manual department is remembered and can be removed',
      () async {
    SharedPreferences.setMockInitialValues({});
    final name = _name('Центр спектрометрии');
    final controller = await _open();
    await controller.addDepartment(name);
    final reopened = await _open();
    final before = [reopened.department, reopened.departments];
    await reopened.removeDepartment(name);
    final after = await _open();
    expect([
      before,
      after.department,
      after.departments
    ], [
      [
        name,
        [name]
      ],
      '',
      [''],
    ], reason: 'The manual selection or its removal was lost on reopening');
  });

  test('Legacy picks, topics and headers migrate once to the hourly department',
      () async {
    final discipline = _name('Кристаллография');
    final group = _name('ГС-17');
    final topic = _name('Фотонные решётки');
    final signer = _name('Н. В. Долгих');
    final hourly = _name('Институт материаловедения');
    final main = _name('Кафедра механики');
    final date = DateTime(2026, 3, 16);
    final days = [
      ScheduleDay(date: date, events: [
        ScheduleEvent(
          timeBegin: '13:45:00',
          description: discipline,
          fullDescription: group,
          typeWorkName: 'Лекции',
          category: 'TimeTable',
        ),
      ]),
    ];
    final lesson = hourlyClassesFrom(days).single;
    final key = pickKey(discipline, lesson.groups.single);
    SharedPreferences.setMockInitialValues({
      'hourly_7_picked': jsonEncode([key]),
      'hourly_7_topics': jsonEncode({lesson.key: topic}),
      'hourly_7_excluded': jsonEncode([lesson.key]),
      'hourly_7_fill': 'false',
      'hourly_7_header': jsonEncode({'signerName': signer}),
    });
    final profile = PersonProfile(personId: 7, salaries: [
      SalaryEntry(departmentName: main, isMainJob: true),
      SalaryEntry(departmentName: hourly, salaryType: 2),
    ]);
    final api = FakeApi()
      ..onSchedule = (month) async => month.month == 3 ? days : [];
    await _open(api: api, profile: profile);
    final prefs = await SharedPreferences.getInstance();
    for (final field in ['picked', 'topics', 'excluded', 'fill', 'header']) {
      await prefs.remove('hourly_7_$field');
    }
    final controller = await _open(api: api, profile: profile);
    await controller.load();
    final fill = controller.fillTopics;
    await controller.setFillTopics(true);
    final entry = controller.entries.firstOrNull;
    if (entry != null) await controller.setTopic(entry, null);
    await controller.selectDepartment(main);
    await prefs.setString('hourly_7_topics', jsonEncode({lesson.key: topic}));
    final reopened = await _open(api: api, profile: profile);
    final selected = reopened.department;
    final picked = reopened.anyPicked;
    await reopened.selectDepartment(hourly);
    await reopened.load();
    expect(
      (
        entry?.topic,
        entry?.included,
        fill,
        selected,
        picked,
        reopened.anyPicked,
        reopened.entries.firstOrNull?.topic,
        reopened.header.signerName
      ),
      (topic, false, false, main, false, true, '', signer),
      reason:
          'Legacy settings were lost, copied to the wrong department or restored over an edit',
    );
  });

  test('The departments keep independent settings and share plans', () async {
    SharedPreferences.setMockInitialValues({});
    final first = _name('Институт береговой инженерии');
    final second = _name('Центр миграции птиц');
    final discipline = _name('Топонимика');
    final group = _name('ГЭ-41');
    final topic = _name('Картографирование берегов');
    final plan = '$discipline|Лекция';
    final signer = _name('Е. Р. Малинин');
    final profile =
        PersonProfile(personId: 7, personFIO: _name('Г. О. Рябин'), salaries: [
      SalaryEntry(
          departmentName: first,
          postName: 'старший преподаватель',
          salaryType: 2),
      SalaryEntry(departmentName: second, postName: 'доцент', isMainJob: true),
    ]);
    final controller = await _open(profile: profile);
    final post = controller.header.teacherPost;
    await controller.setPicked(discipline, true, groups: [group]);
    await controller.setFillTopics(false);
    await controller.saveHeader(HourlyHeader(signerName: signer));
    await controller.savePlan(plan, [PlanTopic(topic, 3)]);
    await controller.selectDepartment(second);
    final before = [
      controller.header.teacherPost,
      controller.fillTopics,
      controller.header.signerPost,
      controller.header.signerName,
      controller.pickedDepartment(discipline, group),
      controller.plan(plan)
    ];
    await controller.setPicked(discipline, true, groups: [group]);
    final reopened = await _open(profile: profile);
    await reopened.selectDepartment(first);
    final after = (
      reopened.isPicked(discipline, group),
      reopened.fillTopics,
      reopened.header.signerName,
      reopened.pickedDepartment(discipline, group)
    );
    expect([
      post,
      before,
      after,
    ], [
      'ст. преподаватель',
      [
        'доцент',
        true,
        'Зав. кафедрой',
        '',
        first,
        [PlanTopic(topic, 3)]
      ],
      (false, false, signer, second),
    ],
        reason:
            'The group move duplicated a pick, shared departmental settings or hid the topic plan');
  });

  test(
      'An unnamed report follows the default department when the profile arrives',
      () async {
    final discipline = _name('Радиоастрономия');
    final group = _name('ПА-25');
    final name = _name('Кафедра акустики');
    SharedPreferences.setMockInitialValues({
      'hourly_7_picked': jsonEncode([pickKey(discipline, group)]),
    });
    final controller = await _open();
    controller.updateProfile(PersonProfile(personId: 7, salaries: [
      SalaryEntry(departmentName: name, postName: 'профессор', isMainJob: true),
    ]));
    expect((
      controller.department,
      controller.isPicked(discipline, group)
    ), (
      name,
      true
    ), reason: 'The legacy pick stayed in an inaccessible unnamed department');
  });

  test('The export filename and subject use the short department name',
      () async {
    await initializeDateFormatting('ru_RU');
    SharedPreferences.setMockInitialValues({});
    final name = 'Институт прикладной гидрологии ${Random().nextInt(999)}';
    final controller = await _open();
    await controller.addDepartment(name);
    final short = 'ИПГ${name.split(' ').last[0]}';
    expect((
      controller.fileName,
      controller.shareSubject
    ), (
      'Приложение к форме 28 $short 03.26.docx',
      'Отчет по видам выполненных работ, $short, Март 2026'
    ),
        reason:
            'The filename or share subject lacks the department abbreviation');
  });

  test(
      'The exported document puts the full department on a line below the title',
      () async {
    final name = _name('Кафедра оптики & фотоники');
    final docx = buildHourlyDocx(
      await File(kHourlyTemplateAsset).readAsBytes(),
      const HourlyHeader(),
      [
        HourlyRow(
            date: DateTime(2026, 8, 12),
            hours: 4,
            groups: ['ТП-61'],
            type: 'Лекция',
            discipline: _name('Голография'),
            topic: _name('Интерференция')),
      ],
      department: name,
    );
    final xml = utf8.decode(
        ZipDecoder().decodeBytes(docx).findFile('word/document.xml')!.content);
    final paragraphs = RegExp(r'<w:p(?: [^>]*)?>.*?</w:p>').allMatches(xml);
    final titles = paragraphs.map((paragraph) => paragraph[0]!).toList();
    final title = titles
        .indexWhere((paragraph) => paragraph.contains('Приложение к форме 28'));
    expect(
        titles[title + 1].contains(name.replaceFirst('&', '&amp;')) &&
            !xml.contains('{{'),
        isTrue,
        reason:
            'The department line was missing, misplaced or left an unfilled marker');
  });

  test('A department renamed in the profile keeps its settings reachable',
      () async {
    SharedPreferences.setMockInitialValues({});
    final old = _name('Кафедра оптики');
    final renamed = _name('Кафедра фотоники');
    final controller = await _open(
        profile: PersonProfile(
            personId: 7,
            salaries: [SalaryEntry(departmentName: old, salaryType: 2)]));
    await controller.saveHeader(HourlyHeader(signerName: _name('Петрова')));
    final reopened = await _open(
        profile: PersonProfile(
            personId: 7,
            salaries: [SalaryEntry(departmentName: renamed, salaryType: 2)]));
    expect(reopened.departments, [renamed, old],
        reason:
            'The renamed department hid the settings saved under its old name');
  });

  test('Unnamed settings merge into a department that already has its own',
      () async {
    final name = _name('Кафедра геодезии');
    final discipline = _name('Картография');
    final group = 'ГД-${Random().nextInt(90) + 10}';
    SharedPreferences.setMockInitialValues({
      'hourly_7_departments': jsonEncode({
        'manual': <String>[],
        'settings': {
          '': {
            'picked': [pickKey(discipline, group)]
          },
          name: {
            'picked': [pickKey(_name('Геодезия'), 'ГД-1')]
          },
        },
      }),
    });
    final controller = await _open(
        profile: PersonProfile(
            personId: 7,
            salaries: [SalaryEntry(departmentName: name, salaryType: 2)]));
    expect(controller.isPicked(discipline, group), isTrue,
        reason: 'The unnamed picks were dropped instead of merged');
  });

  test('A report without a department has no empty line under the title',
      () async {
    Future<int> count(String department) async {
      final docx = buildHourlyDocx(
        await File(kHourlyTemplateAsset).readAsBytes(),
        const HourlyHeader(),
        [
          HourlyRow(
              date: DateTime(2026, 9, Random().nextInt(28) + 1),
              hours: 2,
              groups: ['ТП-${Random().nextInt(90) + 10}'],
              type: 'Практика',
              discipline: _name('Оптика'),
              topic: _name('Линзы')),
        ],
        department: department,
      );
      final xml = utf8.decode(ZipDecoder()
          .decodeBytes(docx)
          .findFile('word/document.xml')!
          .content);
      return RegExp(r'<w:p[ >]').allMatches(xml).length;
    }

    expect(await count(''), await count(_name('Кафедра оптики')) - 1,
        reason: 'The report kept an empty department paragraph');
  });
}
