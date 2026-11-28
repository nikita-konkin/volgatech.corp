import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:enough_mail/enough_mail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:volgatech_pro/core/prefs.dart';
import 'package:volgatech_pro/mail/compose.dart';
import 'package:volgatech_pro/mail/ews_client.dart';
import 'package:volgatech_pro/mail/ews_mail_service.dart';
import 'package:volgatech_pro/mail/mail_controller.dart';
import 'package:volgatech_pro/mail/mail_credentials.dart';
import 'package:volgatech_pro/mail/mail_models.dart';
import 'package:volgatech_pro/mail/mail_schedule.dart';
import 'package:volgatech_pro/mail/ui/compose_page.dart';
import 'package:volgatech_pro/mail/ui/message_page.dart';
import 'package:volgatech_pro/mail/ui/message_tile.dart';
import 'package:volgatech_pro/mail/ui/search_page.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';
import 'package:xml/xml.dart';

import 'fakes.dart';
import 'mail_controller_test.dart' show FakeMailService;

/// Supplies a reader WebView that can render without a platform plugin.
final class _ReaderPlatform extends WebViewPlatform {
  @override
  PlatformWebViewController createPlatformWebViewController(
          PlatformWebViewControllerCreationParams params) =>
      _ReaderController(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
          PlatformNavigationDelegateCreationParams params) =>
      _ReaderDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
          PlatformWebViewWidgetCreationParams params) =>
      _ReaderWidget(params);
}

/// Accepts the reader's configuration and local HTML.
final class _ReaderController extends PlatformWebViewController {
  _ReaderController(super.params) : super.implementation();

  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}

  @override
  Future<void> enableZoom(bool enabled) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
      PlatformNavigationDelegate delegate) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async {}
}

/// Accepts the reader's navigation callbacks without opening any pages.
final class _ReaderDelegate extends PlatformNavigationDelegate {
  _ReaderDelegate(super.params) : super.implementation();

  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback call) async {}

  @override
  Future<void> setOnPageFinished(PageEventCallback call) async {}
}

/// Fits in the reader layout without opening a native WebView.
final class _ReaderWidget extends PlatformWebViewWidget {
  _ReaderWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

String token() => (Random().nextInt(1 << 30) + (1 << 30)).toRadixString(36);

MailHeader header({DateTime? sendAt}) => MailHeader(
      id: token(),
      seq: 0,
      fromName: token(),
      fromEmail: '${token()}@example.test',
      subject: token(),
      date: null,
      sendAt: sendAt,
    );

MailFolder folder(FolderRole role) =>
    MailFolder(name: token(), path: token(), role: role);

Future<MailController> controller(FakeMailService server) async {
  FlutterSecureStorage.setMockInitialValues({});
  final store = MailCredentialStore();
  await store.save(MailCredentials(server.acceptedLogin, 'secret'));
  final mail =
      MailController(service: server, store: store, cache: FakeCache());
  await mail.start();
  return mail;
}

Future<void> page(WidgetTester tester, MailController mail, Widget child,
    {String label = 'Открыть'}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await Prefs.load();
  await initializeDateFormatting('ru_RU');
  await tester.pumpWidget(MultiProvider(
    providers: [
      Provider.value(value: prefs),
      ChangeNotifierProvider.value(value: mail),
    ],
    child: MaterialApp(
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ru')],
      locale: const Locale('ru'),
      home: Scaffold(body: Builder(builder: (context) {
        return TextButton(
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => child)),
          child: Text(label),
        );
      })),
    ),
  ));
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  test('A letter leaving within a minute cannot be taken back', () {
    final now = DateTime(2027, 3, Random().nextInt(28) + 1, 9, 30);
    expect(
        canTakeBack(
            now.add(Duration(seconds: Random().nextInt(55) + 1)), now),
        isFalse,
        reason: 'A letter about to leave could still be taken back');
  });

  test('A letter leaving later can be taken back', () {
    final now = DateTime(2027, 5, Random().nextInt(28) + 1, 14, 5);
    expect(
        canTakeBack(
            now.add(Duration(minutes: Random().nextInt(600) + 2)), now),
        isTrue,
        reason: 'A letter far from its send time could not be taken back');
  });

  test('CreateItem carries the chosen UTC time after the MIME content', () {
    final mime = utf8.encode(token());
    final time = DateTime(2027, 4, 17, 14, Random().nextInt(60), 39);
    final request = createItemSoap(mime, sendAt: time);
    expect(
      request,
      '<m:CreateItem MessageDisposition="SendAndSaveCopy">'
      '<m:SavedItemFolderId><t:DistinguishedFolderId Id="sentitems"/>'
      '</m:SavedItemFolderId><m:Items><t:Message>'
      '<t:MimeContent CharacterSet="UTF-8">${base64Encode(mime)}</t:MimeContent>'
      '<t:ExtendedProperty><t:ExtendedFieldURI PropertyTag="0x3FEF" '
      'PropertyType="SystemTime"/><t:Value>${time.toUtc().toIso8601String()}'
      '</t:Value></t:ExtendedProperty></t:Message></m:Items></m:CreateItem>',
      reason: 'The scheduled request lost the MIME, Sent Items or UTC time',
    );
  });

  test('The distinguished Outbox gets its Russian title', () {
    final id = token();
    final request = XmlDocument.parse(soapEnvelope(getSystemFoldersSoap));
    final folders =
        request.findAllElements('DistinguishedFolderId', namespace: ewsTypes);
    String response(XmlElement folder) {
      final key = folder.getAttribute('Id') == 'outbox' ? id : token();
      return '<m:GetFolderResponseMessage><t:FolderId Id="$key"/>'
          '</m:GetFolderResponseMessage>';
    }

    final roles = parseRoles(XmlDocument.parse(soapEnvelope(
      '<m:ResponseMessages>${folders.map(response).join()}</m:ResponseMessages>',
    )));
    final result = parseFolders(
      XmlDocument.parse(soapEnvelope('<t:Folder><t:FolderId Id="$id"/>'
          '<t:DisplayName>${token()}</t:DisplayName></t:Folder>')),
      roles,
    );
    expect((
      result.single.role,
      result.single.title
    ), (
      FolderRole.outbox,
      'Исходящие'
    ), reason: 'The distinguished Outbox did not receive its Russian title');
  });

  test('FindItem asks for the Outbox send time', () {
    final soap = findItemsSoap(token(), 0, 7, outbox: true);
    expect(soap, contains('PropertyTag="0x3FEF" PropertyType="SystemTime"'),
        reason: 'FindItem did not request the deferred send time');
  });

  test('The Outbox send time survives parsing and caching', () {
    final time = DateTime.utc(2027, 6, 13, 19, Random().nextInt(60));
    final doc = XmlDocument.parse(soapEnvelope('<m:RootFolder><t:Items>'
        '<t:Message><t:ItemId Id="${token()}"/>'
        '<t:ExtendedProperty><t:ExtendedFieldURI PropertyTag="0x3FEF"/>'
        '<t:Value>$time</t:Value></t:ExtendedProperty>'
        '<t:ExtendedProperty><t:ExtendedFieldURI PropertyTag="0x1081"/>'
        '<t:Value>103</t:Value></t:ExtendedProperty>'
        '</t:Message></t:Items></m:RootFolder>'));
    final copy = parseItems(doc, offset: 0).headers.single.copyWith(seen: true);
    final cached = MailHeader.fromJson(copy.toJson());
    expect((cached.sendAt, cached.answered), (time, true),
        reason: 'The cached header lost the send time or its reply flag');
  });

  test('The afternoon presets include today before five', () {
    final now = DateTime(2027, 4, 30, 16, Random().nextInt(60));
    expect(
        scheduleOptions(now),
        {
          'Сегодня, 18:00': DateTime(2027, 4, 30, 18),
          'Завтра, 8:00': DateTime(2027, 5, 1, 8),
          'В понедельник, 8:00': DateTime(2027, 5, 3, 8),
        },
        reason: 'The preset times crossed the month boundary incorrectly');
  });

  test('The evening presets omit today and a duplicate Monday', () {
    final now = DateTime(2027, 5, 2, 17, Random().nextInt(60));
    expect(scheduleOptions(now), {'Завтра, 8:00': DateTime(2027, 5, 3, 8)},
        reason: 'An expired or duplicate preset was offered');
  });

  test('A custom time must be at least two minutes ahead', () {
    final now = DateTime(2027, 12, 22, 23, 59, 1 + Random().nextInt(59));
    final minimum = now.add(const Duration(minutes: 2));
    expect((
      canSchedule(minimum, now),
      canSchedule(minimum.subtract(const Duration(seconds: 1)), now)
    ), (
      true,
      false
    ), reason: 'The two-minute boundary was applied incorrectly');
  });

  test('Confirmation phrases use a Russian calendar date and local time',
      () async {
    await initializeDateFormatting('ru_RU');
    final minute = 11 + Random().nextInt(48);
    final now = DateTime(2027, 11, 30, 16, minute);
    expect((
      scheduleConfirmation(DateTime(2027, 12, 1, 8), now),
      scheduleConfirmation(DateTime(2027, 12, 3, 9, minute), now)
    ), (
      'завтра в 8:00',
      '3 декабря в 9:$minute'
    ), reason: 'The confirmation lost the local date or time');
  });

  for (final role in [FolderRole.outbox, FolderRole.sent]) {
    test('Scheduling refreshes the open ${role.name} folder', () async {
      final box = folder(role);
      final server = FakeMailService()..extraFolders = [box];
      final mail = await controller(server);
      await mail.openFolder(box);
      server.requestedFolders.clear();
      final draft =
          ComposeDraft(to: '${token()}@example.test', subject: token());
      final time = DateTime(2027, 8, 28, 9, Random().nextInt(60));
      await mail.schedule(draft, time);
      final (mime, sentAt) = server.scheduled.single;
      expect((
        MimeMessage.parseFromText(mime).decodeSubject(),
        sentAt,
        server.requestedFolders.single
      ), (
        draft.subject,
        time,
        box
      ), reason: 'The schedule or the open folder refresh was lost');
    });
  }

  test('Taking back a letter recovers the MIME before deleting it', () async {
    final box = folder(FolderRole.outbox);
    final item = header();
    final draft = ComposeDraft(
      to: '${token()}@example.test',
      cc: '${token()}@example.test',
      subject: token(),
      text: token(),
      inReplyTo: '<${token()}@example.test>',
      attachments: [
        DraftAttachment('${token()}.txt', 'text/plain',
            Uint8List.fromList([Random().nextInt(256), 73, 17]))
      ],
    );
    final server = FakeMailService()
      ..extraFolders = [box]
      ..outgoing[item.id] = MimeMessage.parseFromData(buildMime(draft));
    final mail = await controller(server);
    await mail.openFolder(box);
    final result = (await mail.takeBack(item))!;
    expect([
      result.to,
      result.cc,
      result.subject,
      result.text,
      result.inReplyTo,
      result.signedAlready,
      result.attachments.single.name,
      result.attachments.single.bytes,
      server.deleted[item.id],
    ], [
      draft.to,
      draft.cc,
      draft.subject,
      draft.text,
      draft.inReplyTo,
      true,
      draft.attachments.single.name,
      draft.attachments.single.bytes,
      box.path,
    ], reason: 'Taking back the letter lost its contents or left it queued');
  });

  test('A letter that disappears during deletion refreshes Outbox', () async {
    final box = folder(FolderRole.outbox);
    final item = header();
    final server = FakeMailService()
      ..extraFolders = [box]
      ..outgoing[item.id] = MimeMessage.parseFromData(
          buildMime(ComposeDraft(to: '${token()}@example.test', text: token())))
      ..alreadySent = true;
    final mail = await controller(server);
    await mail.openFolder(box);
    server.requestedFolders.clear();
    final result = await mail.takeBack(item);
    expect((result, server.requestedFolders.single), (null, box),
        reason: 'A disappeared letter was recovered or Outbox was left stale');
  });

  testWidgets('An Outbox row shows its scheduled time', (tester) async {
    final box = folder(FolderRole.outbox);
    final server = FakeMailService()..extraFolders = [box];
    final mail = await controller(server);
    await mail.openFolder(box);
    final minute = 11 + Random().nextInt(48);
    final item = header(sendAt: DateTime(2027, 12, 3, 9, minute).toUtc());
    await page(tester, mail, Scaffold(body: MessageTile(item)));
    expect(find.text('Отправка: 3 декабря 2027, 9:$minute'), findsOneWidget,
        reason: 'The Outbox row hid the scheduled date and time');
  });

  testWidgets('Opening a disappeared Outbox letter reports it and refreshes',
      (tester) async {
    final box = folder(FolderRole.outbox);
    final server = FakeMailService()..extraFolders = [box];
    final mail = await controller(server);
    await mail.openFolder(box);
    server.requestedFolders.clear();
    await page(tester, mail, MessagePage(header: header()));
    expect((
      find.text('Письма уже нет в исходящих').evaluate().length,
      server.requestedFolders.single
    ), (
      1,
      box
    ), reason: 'The missing-letter notice or Outbox refresh was lost');
  });

  testWidgets('Taking back an Outbox search result reopens it in Compose',
      (tester) async {
    final platform = WebViewPlatform.instance;
    WebViewPlatform.instance = _ReaderPlatform();
    addTearDown(() {
      if (platform != null) WebViewPlatform.instance = platform;
    });
    final box = folder(FolderRole.outbox);
    final id = token();
    final draft = ComposeDraft(to: '${token()}@example.test', subject: token());
    final server = FakeMailService()
      ..extraFolders = [box]
      ..outgoing[id] = MimeMessage.parseFromData(buildMime(draft));
    final mail = await controller(server);
    await mail.openFolder(box);
    await page(tester, mail, const SearchPage());
    await tester.enterText(find.byType(TextField), draft.subject);
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(MessageTile), matching: find.text(draft.subject)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Не отправлять'));
    await tester.pumpAndSettle();
    final form = find.byType(ComposePage);
    final editor = tester.widget<ComposePage>(form);
    final label =
        MaterialLocalizations.of(tester.element(form)).backButtonTooltip;
    await tester.tap(find.byTooltip(label));
    await tester.pumpAndSettle();
    final prefs = tester.element(find.byType(SearchPage)).read<Prefs>();
    expect([
      editor.draft.to,
      find.text('Ничего не найдено').evaluate().length,
      prefs.mailDraft
    ], [
      draft.to,
      1,
      draft.toJson()
    ], reason: 'The editor, saved draft or updated search results were lost');
  });

  testWidgets('Compose confirms the server schedule after closing',
      (tester) async {
    final server = FakeMailService();
    final mail = await controller(server);
    final draft = ComposeDraft(to: '${token()}@example.test', subject: token());
    await page(tester, mail, ComposePage(draft: draft));
    await tester.tap(find.byTooltip('Отправить позже'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Завтра, 8:00'));
    await tester.pumpAndSettle();
    expect((
      find.byType(ComposePage).evaluate().length,
      find.text('Письмо уйдёт завтра в 8:00').evaluate().length,
      server.scheduled.single.$2.hour
    ), (
      0,
      1,
      8
    ), reason: 'Compose did not close and report the server schedule');
  });

  testWidgets('Compose validates the copied recipients before scheduling',
      (tester) async {
    final server = FakeMailService();
    final mail = await controller(server);
    final draft = ComposeDraft(to: '${token()}@example.test', cc: token());
    await page(tester, mail, ComposePage(draft: draft));
    await tester.tap(find.byTooltip('Отправить позже'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Завтра, 8:00'));
    await tester.pumpAndSettle();
    expect((
      server.scheduled.isEmpty,
      find.textContaining('Проверьте адреса').evaluate().length
    ), (
      true,
      1
    ), reason: 'An invalid copied recipient went to the server');
  });

  testWidgets('The custom date and time pickers both use Russian',
      (tester) async {
    final mail = await controller(FakeMailService());
    final draft = ComposeDraft(to: '${token()}@example.test');
    await page(tester, mail, ComposePage(draft: draft));
    await tester.tap(find.byTooltip('Отправить позже'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Выбрать дату и время…'));
    await tester.pumpAndSettle();
    final picker = tester.element(find.byType(DatePickerDialog));
    final date = Localizations.localeOf(picker);
    await tester.tap(find.text(MaterialLocalizations.of(picker).okButtonLabel));
    await tester.pumpAndSettle();
    final time =
        Localizations.localeOf(tester.element(find.byType(TimePickerDialog)));
    expect((date.languageCode, time.languageCode), ('ru', 'ru'),
        reason: 'A custom schedule picker did not use Russian');
  });

  testWidgets('Compose keeps a failed schedule as a local draft',
      (tester) async {
    final server = FakeMailService()..rejectSend = true;
    final mail = await controller(server);
    final draft = ComposeDraft(to: '${token()}@example.test', text: token());
    await page(tester, mail, ComposePage(draft: draft));
    await tester.tap(find.byTooltip('Отправить позже'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Завтра, 8:00'));
    await tester.pumpAndSettle();
    final form = tester.element(find.byType(ComposePage));
    expect(form.read<Prefs>().mailDraft, draft.toJson(),
        reason: 'The failed server request lost the local draft');
  });
}
