import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/api_client.dart';
import 'core/app_lock.dart';
import 'core/cache.dart';
import 'core/crash_log.dart';
import 'core/lesson_reminders.dart';
import 'core/lesson_widget.dart';
import 'core/notifications.dart';
import 'core/photo_store.dart';
import 'core/prefs.dart';
import 'core/session.dart';
import 'core/session_endpoints.dart';
import 'data/portal_timetable_store.dart';
import 'data/volgatech_api.dart';
import 'mail/ews_mail_service.dart';
import 'mail/mail_alerts.dart';
import 'mail/mail_background.dart';
import 'mail/mail_badge.dart';
import 'mail/mail_config.dart';
import 'mail/mail_credentials.dart';
import 'mail/mail_refusals.dart';
import 'state/auth_controller.dart';
import 'state/theme_controller.dart';
import 'state/updater.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ru_RU', null);

  final session = Session();
  final client = ApiClient(session);
  final endpoints = SessionEndpoints(session);
  final api = VolgatechApi(client);
  final cache = JsonCache();
  final prefs = await Prefs.load();
  // From here on, what goes wrong is written down on the device (Settings →
  // «Отчёты об ошибках»), for its owner to send if they like.
  final crashes =
      CrashLog(prefs, platform: kIsWeb ? 'браузер' : defaultTargetPlatform.name)
        ..install();
  unawaited(PackageInfo.fromPlatform()
      .then((i) => crashes.version = '${i.version}+${i.buildNumber}')
      .catchError((_) => ''));
  // A build without the mail client never keeps the mail password, even one
  // left behind by a MAIL build installed over before.
  if (!kNativeMail) unawaited(MailCredentialStore().clear());

  if (Notifications.supported) unawaited(Notifications.start());
  final mailAlerts = MailAlerts.supported
      ? (MailAlerts(prefs, LocalMailAlerts(), BackgroundMailCheck(prefs))
        ..resume().ignore())
      : null;

  final auth = AuthController(api, session, cache);
  final reminders = LessonReminders(prefs, LocalReminderPlatform());
  final lessonWidget = LessonWidget();
  if (LessonReminders.supported) {
    // Signed out, the phone stops showing that person's lessons.
    whenSignedOut(auth, () {
      unawaited(reminders.forget());
      unawaited(lessonWidget.forget());
    });
  }
  unawaited(auth.bootstrap());

  runApp(
    MultiProvider(
      providers: [
        Provider<Session>.value(value: session),
        Provider<SessionEndpoints>.value(value: endpoints),
        Provider<VolgatechApi>.value(value: api),
        Provider<JsonCache>.value(value: cache),
        Provider<PhotoStore>.value(value: PhotoStore(api, cache)),
        Provider<Prefs>.value(value: prefs),
        ChangeNotifierProvider(create: (_) => PortalTimetableStore(prefs)),
        ChangeNotifierProvider<CrashLog>.value(value: crashes),
        ChangeNotifierProvider<ThemeController>(
          create: (_) => ThemeController(prefs),
        ),
        ChangeNotifierProvider<AppLock>(
          create: (_) => AppLock(prefs),
        ),
        ChangeNotifierProvider<Updater>(create: (_) => Updater(prefs: prefs)),
        ChangeNotifierProvider<LessonReminders>.value(value: reminders),
        Provider<LessonWidget>.value(value: lessonWidget),
        if (mailAlerts != null)
          ChangeNotifierProvider<MailAlerts>.value(value: mailAlerts),
        if (kNativeMail)
          ChangeNotifierProvider<MailBadge>(
            create: (_) => MailBadge(
              prefs: prefs,
              store: MailCredentialStore(),
              service: () => EwsMailService(endpoints: endpoints),
              onRefused: (e) => crashes.record(refusalReport(e),
                  StackTrace.fromString('счётчик непрочитанных')),
            )..watch(),
          ),
        ChangeNotifierProvider<AuthController>.value(value: auth),
      ],
      child: const VolgatechApp(),
    ),
  );
}
