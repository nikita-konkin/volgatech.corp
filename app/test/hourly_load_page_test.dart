import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:volgatech_pro/core/prefs.dart';
import 'package:volgatech_pro/core/session.dart';
import 'package:volgatech_pro/data/volgatech_api.dart';
import 'package:volgatech_pro/models/profile.dart';
import 'package:volgatech_pro/models/schedule.dart';
import 'package:volgatech_pro/state/auth_controller.dart';
import 'package:volgatech_pro/state/memo_controller.dart';
import 'package:volgatech_pro/ui/hourly_load_page.dart';
import 'package:volgatech_pro/ui/hourly_setup_pages.dart';

import 'fakes.dart';

Future<void> _page(WidgetTester tester, Map<String, Object> saved,
    {PersonProfile? profile, FakeApi? api}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(saved);
  FlutterSecureStorage.setMockInitialValues({});
  final prefs = await Prefs.load();
  final source = api ?? (FakeApi()..onSchedule = (first) async => []);
  final auth = AuthController(source, Session(), FakeCache())
    ..personId = 7
    ..profile = profile;
  addTearDown(auth.dispose);
  await tester.pumpWidget(MultiProvider(
    providers: [
      Provider<VolgatechApi>.value(value: source),
      Provider<Prefs>.value(value: prefs),
      ChangeNotifierProvider<AuthController>.value(value: auth),
    ],
    child: const MaterialApp(home: HourlyLoadPage()),
  ));
  await tester.pumpAndSettle();
}

String _name() {
  final r = Random();
  const letters = 'абвгдежзиклмнопрстуфхцчшэюя';
  return [
    for (var w = 0; w < 3; w++)
      String.fromCharCodes([
        for (var i = 0; i < 3 + r.nextInt(7); i++)
          letters.codeUnitAt(r.nextInt(letters.length))
      ])
  ].join(' ');
}

void main() {
  setUpAll(() => initializeDateFormatting('ru_RU'));

  testWidgets('The only profile department is shown on the report page',
      (tester) async {
    final name = _name();
    await _page(tester, {},
        profile: PersonProfile(personId: 7, salaries: [
          SalaryEntry(departmentName: name, salaryType: 2),
        ]));
    expect(find.text(name), findsOneWidget,
        reason: 'The report hid the name of the only department');
  });

  testWidgets('A teacher can add and remove a department from the chooser',
      (tester) async {
    final name = _name();
    await _page(tester, {});
    await tester.tap(find.text('Кафедра не указана'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Добавить кафедру…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), name);
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Удалить кафедру'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(find.text('Кафедра не указана'), findsOneWidget,
        reason: 'The manually added department could not be removed');
  });

  testWidgets('The discipline picker shows the current owner of a group',
      (tester) async {
    final owner = _name();
    final target = _name();
    final discipline = _name();
    final shown = MemoController.defaultMonth(DateTime.now());
    final api = FakeApi()
      ..onSchedule = (first) async => [
            if (first == shown)
              day(DateTime(first.year, first.month, 11), [
                ScheduleEvent(
                  timeBegin: '13:45:00',
                  description: discipline,
                  fullDescription: 'ВТ-91',
                  typeWorkName: 'Лекции',
                  category: 'TimeTable',
                ),
              ]),
          ];
    await _page(tester, {},
        api: api,
        profile: PersonProfile(personId: 7, salaries: [
          SalaryEntry(departmentName: owner, salaryType: 2),
          SalaryEntry(departmentName: target),
        ]));
    await tester.tap(find.byTooltip('Дисциплины'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(discipline));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text(owner));
    await tester.pumpAndSettle();
    await tester.tap(find.text(target));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Дисциплины'));
    await tester.pumpAndSettle();
    expect(find.textContaining('в: $owner'), findsOneWidget,
        reason: 'The picker did not show the department that owns the group');
  });

  testWidgets('An incomplete header offers to fill the form 28 header',
      (tester) async {
    await _page(tester, {});
    expect(find.text('Заполнить шапку формы 28'), findsOneWidget,
        reason: 'The empty screen did not offer to fill the header');
  });

  testWidgets('The header button opens the header page', (tester) async {
    await _page(tester, {});
    await tester.tap(find.text('Заполнить шапку формы 28'));
    await tester.pumpAndSettle();
    expect(find.byType(HourlyHeaderPage), findsOneWidget,
        reason: 'The header button did not open the header page');
  });

  testWidgets('The header warning opens the header page', (tester) async {
    await _page(tester, {});
    await tester.tap(find.textContaining('Заполните шапку'));
    await tester.pumpAndSettle();
    expect(find.byType(HourlyHeaderPage), findsOneWidget,
        reason: 'The header warning did not open the header page');
  });

  testWidgets('A complete header dont offer to fill it again', (tester) async {
    await _page(tester, {
      'hourly_7_header':
          '{"teacherName": "${_name()}", "signerName": "${_name()}"}',
    });
    expect(find.text('Заполнить шапку формы 28'), findsNothing,
        reason: 'The header button stayed although the header is complete');
  });

  testWidgets('pick a discipline, give it topics, or leave them empty',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await Prefs.load();
    // Classes in the month shown alone, so the plan starts there.
    final shown = MemoController.defaultMonth(DateTime.now());
    final api = FakeApi()
      ..onSchedule = (first) async => [
            if (first == shown)
              for (final d in [3, 10])
                day(DateTime(first.year, first.month, d), [
                  const ScheduleEvent(
                    timeBegin: '08:00:00',
                    description: 'Машинное обучение и анализ данных',
                    fullDescription: 'ИСТ-310',
                    typeWorkName: 'Практические',
                    category: 'TimeTable',
                  ),
                  const ScheduleEvent(
                    timeBegin: '09:45:00',
                    description: 'Физика',
                    fullDescription: 'ИСТ-23',
                    typeWorkName: 'Лекции',
                    category: 'TimeTable',
                  ),
                ]),
          ];
    final auth = AuthController(api, Session(), FakeCache())..personId = 7;
    addTearDown(auth.dispose);

    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<VolgatechApi>.value(value: api),
        Provider<Prefs>.value(value: prefs),
        ChangeNotifierProvider<AuthController>.value(value: auth),
      ],
      child: const MaterialApp(home: HourlyLoadPage()),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Выбрать дисциплины'), findsOneWidget);

    await tester.tap(find.text('Выбрать дисциплины'));
    await tester.pumpAndSettle();
    expect(find.text('Физика'), findsOneWidget);
    await tester.tap(find.text('Машинное обучение и анализ данных'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('2 занятия · 4 ч.'), findsOneWidget);
    expect(find.text('Практика · Машинное обучение и анализ данных'),
        findsNWidgets(2));
    expect(find.text('Тема не указана'), findsNWidgets(2));

    // A plan pasted in: the first topic for both classes.
    await tester.tap(find.byTooltip('Темы занятий'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Вставить список'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextField), 'Pandas для МО ×2\nСтатистика');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Pandas для МО'), findsOneWidget);
    expect(find.text('× 2'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Pandas для МО'), findsNWidgets(2));

    // «Не заполнять»: the column is left for the teacher.
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Pandas для МО'), findsNothing);
    expect(find.textContaining('Колонка останется пустой'), findsOneWidget);

    // Any months: February and April.
    await tester.tap(find.byIcon(Icons.arrow_drop_down));
    await tester.pumpAndSettle();
    expect(find.byType(FilterChip), findsNWidgets(12));
    expect(tester.takeException(), isNull);
  });
}
