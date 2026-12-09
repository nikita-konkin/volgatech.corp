# Волгатех.Коллектив

[![CI](https://github.com/nikita-konkin/volgatech.corp/actions/workflows/ci.yml/badge.svg)](https://github.com/nikita-konkin/volgatech.corp/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/nikita-konkin/volgatech.corp?label=release)](https://github.com/nikita-konkin/volgatech.corp/releases/latest)

A fast, native rewrite of the ПГТУ / VolgaTech staff cabinet app («Личный кабинет
работника»), built with **Flutter** for Android, iOS and the browser (on an iPhone or a
computer). Client-only — it talks to the existing `api.volgatech.net` backend and
does not change it.

The Flutter app lives in [`app/`](app/). По-русски: [README.ru.md](README.ru.md).

<p align="center">
  <img src="docs/screenshots/schedule.webp" width="18%" alt="Расписание">
  <img src="docs/screenshots/week.webp" width="18%" alt="Обзор недели">
  <img src="docs/screenshots/memo.webp" width="18%" alt="Иностранные группы">
  <img src="docs/screenshots/profile.webp" width="18%" alt="Профиль">
  <img src="docs/screenshots/menu.webp" width="18%" alt="Меню">
  <br><sub>Расписание · Обзор недели · Иностранные группы · Профиль · Меню</sub>
</p>

<p align="center">
  <img src="docs/screenshots/mail-list.webp" width="18%" alt="Почта: Входящие">
  <img src="docs/screenshots/mail-swipe.webp" width="18%" alt="Почта: удаление свайпом">
  <img src="docs/screenshots/mail-compose.webp" width="18%" alt="Почта: новое письмо">
  <img src="docs/screenshots/mail-size.webp" width="18%" alt="Почта: размер ящика">
  <img src="docs/screenshots/mail-menu.webp" width="18%" alt="Почта: меню">
  <br><sub>Почта: Входящие · Удаление свайпом · Новое письмо · Размер ящика · Меню
  (example data)</sub>
</p>

## 📥 Download

Grab the latest APK from the
**[Releases page](https://github.com/nikita-konkin/volgatech.corp/releases/latest)**
(or its copy on [GitVerse](https://gitverse.ru/nikita-konkin/volgatech.corp/releases)).
Each release has two sets of the same app; for a 64-bit phone (most modern
devices) pick the `arm64-v8a` one:

| APK | «Почта» in the app |
|---|---|
| `app-mail-arm64-v8a-release.apk` | the **built-in mail client** (new in v0.5.0) |
| `app-arm64-v8a-release.apk` | the web mail (OWA) in a WebView, as before |

Both carry the same signature, so either installs over the other. From
v0.5.1 on, the app finds new releases itself and installs them (see below);
from v0.5.0 or older, install v0.5.1 by hand once.

> **Coming from v0.4.1 or older?** Uninstall the old app once before installing
> v0.4.2 — earlier builds were signed with a different key each time. From v0.4.2
> on, new versions install over the old one.

## 🌐 In the browser: iPhone and computer

The same app runs in a browser — on an iPhone, which has no App Store build
(that takes a paid Apple Developer account), and on any computer:

**https://nikita-konkin.gitverse.site/volgatech-corp/**
(or the copy at https://konkin-nikita.ru/volgatech.corp/)

### On an iPhone

1. Open the link in Safari.
2. Tap **Поделиться** → **На экран «Домой»** → **Добавить**.
3. Start «Волгатех» from the home screen and sign in there: the home-screen app
   keeps its own data, apart from Safari's.

Every screen is laid out for every iPhone from the first SE to the 17 Pro Max,
upright or turned sideways.

### On a computer

<img src="docs/screenshots/desktop.webp" width="100%" alt="Обзор недели в браузере на компьютере">

Open the link in Chrome, Edge, Firefox, Safari or Yandex Browser and sign in.
Chrome and Edge can also install it as an app of its own (the install icon at
the right of the address bar). In a window 1000 px wide or more:

- the menu stays open on the left, and each screen stays as you left it — the
  day, the month, an open week overview;
- lessons, exams and the memo keep to a readable width, and the week overview
  shows the days side by side;
- **←** and **→** change the day, the week or the month; the week overview has
  ‹ › for the week, and the schedule, exams and memo have a ⟳ button, since
  pulling a list down to refresh takes a finger.

A narrower window gets the phone layout, with the menu behind ☰.

### Unlike on Android

Schedule, week overview, exams, profile, the foreign-groups memo and the
hourly-load report all work, but:

- «Почта» opens the web mail in a new tab: the mail server doesn't let a web page
  talk to it, so there is no built-in mail client;
- there is no lock with Face ID, a fingerprint or a PIN;
- there are no reminders before lessons, no home-screen widget and no mail
  notifications: a web page can't wake up at a set time;
- updates need nothing: the site is rebuilt whenever the app changes, and the
  app loads the new version the next time it starts.

## Features

- **Login** with JWT + auto-refresh; tokens in the OS keystore, the password is
  never stored.
- **Расписание занятий** — day view, swipe between days, «Сегодня», offline
  cache, a week-type accent colour (red for week 1, blue for week 2), and an
  **«Обзор недели»** overview (Пн–Вс, lessons per day, gaps «окна», total
  pairs, tap a day to jump); the week goes to a calendar app with «В
  календарь». On Android: **reminders** before lessons and the **«Ближайшая
  пара»** home-screen widget; groups show their study form («ИТС-21 (оз)»)
  from the portal timetable, and a hint above the lessons signs in to the
  portal to load it.
- **Расписание экзаменов** — study-year picker, grouped by date, offline
  cache, «В календарь».
- **Профиль** — photo, birthday, and every appointment (main department first)
  with its **ставка / почасовая** load, department and start date, plus a
  combined-load line and work experience.
- **Иностранные группы** — the monthly «служебная записка» about classes taught
  to foreign students (groups with a 3-digit number, e.g. ИСТ-110), built from
  your schedule and shared as a .docx in the portal's own template.
- **Почасовая нагрузка** — «Приложение к форме 28» for the disciplines you
  tick, over any months, with lesson topics from a plan per discipline (or
  left for you to fill in), shared as a .docx; «Заполнить шапку формы 28»
  opens the header until it is complete. Each department (from the profile
  or added by hand) keeps its own disciplines and header, and the report
  names it.
- **Дисциплины** — every discipline in a semester's schedule with its groups
  and class counts, to look over and copy (one name or all of them); a held
  lesson or exam copies its name too.
- **Настройки** — theme (system / light / dark, and Liquid Glass: clear or
  matte, with a pattern of the season growing on it — autumn
  leaves, frost as fractal crystals, spring flowers, schoolchildren on kick
  scooters; picked by the date or in «Узор», with «Сила эффекта» and a slider
  for how much of it), an optional fingerprint / PIN **app-lock**,
  notifications, **«Отчёты об ошибках»** kept on the device to send by
  hand, and the privacy policy.
- **Обновления** — a new release on GitHub shows up as a banner in the app;
  «Обновить» downloads the right APK for the phone, checks it and opens the
  Android installer; after an update, a short «Что нового» says what
  changed.
- **Почта** — in the `app-mail-*` APKs, a **built-in client** for the
  university's Exchange mailbox (EWS): folders, search, pin and «В архив»,
  several messages at once, attachments that open in the app, replies with
  a signature, «Отправить позже» (the server sends it at the chosen time),
  address-book suggestions, «Автоответ», mailbox size, an
  unread badge and new-mail notifications, checked as often as you choose;
  links, phone numbers, addresses
  and dates in a letter open a sheet of actions, with find in a letter and
  pictures from the internet on request. The mail password is kept
  in the OS keystore and deleted on «Выйти из почты». In the plain APKs,
  OWA opens in-app (WebView) as before.
- **Портал** — the corporate portal opens **in-app** (WebView), keeping only
  the site session cookie, never the password.
- **Учебная нагрузка** — on Android, the portal's monthly teaching-load form,
  filled in from your schedule: only the chosen department's disciplines,
  every change listed before saving, several months at once, and the
  portal's sign-in as a native screen (the login is remembered, the
  password never).
- **Учебная нагрузка в браузере** — copy monthly hours from the timetable,
  preview and fill the portal form with the «Заполнить из Волгатех» bookmark,
  then save on the portal.
- Friendly Russian error/empty/retry states; honours OS font scaling.

## What's new — v0.5.12

- **Demo account for stores:** signing in as `demo` (any password) shows the
  app on made-up data — schedule, profile, exams and the built-in mail with
  «Отправить позже». It talks to a demo server (`demo-server/`, one
  `docker run`) and is on only in builds made with `--dart-define=DEMO_HOST`
  (the RuStore build). The portal is not part of the demo.

## What's new — v0.5.11

<img src="docs/screenshots/send-later.webp" width="15%" alt="Новое письмо: «Отправить позже» — сегодня, завтра, в понедельник или в своё время"> <img src="docs/screenshots/departments.webp" width="15%" alt="«Почасовая нагрузка»: выбор кафедры — из профиля или добавленной вручную"> <img src="docs/screenshots/whats-new-0.5.11.webp" width="15%" alt="Окно «Что нового в 0.5.11» после обновления">

- **«Отправить позже»** in a new letter: later today, tomorrow or Monday
  morning, or any date and time within a year. The university's Exchange
  server keeps the letter in «Исходящие» and sends it on time, even with the
  phone off. Until the last minute, «Не отправлять» takes it back and
  reopens it for editing.
- **Several departments in «Почасовая нагрузка»:** pick the department at
  the top — one from your profile, or one added by hand. Each keeps its own
  disciplines, topics and form 28 header; lesson plans stay shared.
- **The report names the department:** the .docx has a line with its full
  name under the title.

## What's new — v0.5.10

<img src="docs/screenshots/study-forms-hint.webp" width="15%" alt="Подсказка в расписании: показать форму обучения групп и войти на портал"> <img src="docs/screenshots/form28-header.webp" width="15%" alt="«Почасовая нагрузка»: кнопка «Заполнить шапку формы 28» над «Выбрать дисциплины»"> <img src="docs/screenshots/whats-new.webp" width="15%" alt="Окно «Что нового в 0.5.10» после обновления">

- **Study forms in one tap:** a hint above the lessons — «Показать форму
  обучения групп (оз, з, о)? Войти на портал ›» — signs in to the portal and
  loads the groups' study forms, without opening «Учебная нагрузка» first.
  The hint hides once the forms are loaded, or for good with ✕.
- **«Заполнить шапку формы 28»** in «Почасовая нагрузка», above «Выбрать
  дисциплины», while the header misses the teacher or the signer; the red
  «Заполните шапку» line opens it too.
- **«Что нового»:** after an update the app shows once, in a short dialog,
  what the new version brings.

## What's new — v0.5.9

<img src="docs/screenshots/study-forms.webp" width="15%" alt="Группы в расписании с формой обучения: (оз), (з), (о)"> <img src="docs/screenshots/mail-interval.webp" width="15%" alt="«Новые письма»: как часто проверять почту, последняя проверка в фоне и кнопки для Honor">

- **Study forms in the timetable:** once «Учебная нагрузка» has signed in to
  the portal, groups show their form — «ИТС-21 (оз)», «(з)» or «(о)» — from
  the portal's «Мое расписание занятий», and «Заполнить из расписания» picks
  the form row of the matching study form.
- **How often to check mail:** «Новые письма» → «Проверять почту» — every
  minute, every 5, 10, 15 or 30 minutes, every hour or once a day. Below 15
  minutes Android may check less often while the phone is idle.
- **Background mail on Honor and Huawei:** settings show when the last
  background check finished, with buttons for «Запуск приложений» and the
  battery exemption — without them these phones stop the checks once the app
  is swiped away. A failed background check goes to «Отчёты об ошибках».
- **Sent letters fixed:** a long Cyrillic recipient name and the letter's
  text arrive whole (the text could be lost before).
- **«Политика конфиденциальности»** in Settings.
- **Учебная нагрузка in the browser:** the «Заполнить из Волгатех» bookmark
  fills the portal's form with the month's hours from the web app.

From v0.5.1 the app offers this update by itself (**Настройки →
Обновления**).

## What's new — v0.5.8

<img src="docs/screenshots/workload-sign-in.webp" width="15%" alt="«Вход на портал» в разделе «Учебная нагрузка»"> <img src="docs/screenshots/workload-form.webp" width="15%" alt="Заполненная форма учебной нагрузки за месяц"> <img src="docs/screenshots/workload-review.webp" width="15%" alt="Проверка часов из расписания со сводкой по скрытым дисциплинам"> <img src="docs/screenshots/workload-confirm.webp" width="15%" alt="Подтверждение сохранения на портале со списком изменений и итогом часов">

- **«Учебная нагрузка»** in the menu (Android) fills the monthly
  teaching-load form on portal.volgatech.net («Нагрузка на первую половину
  дня»):
  - «Заполнить из расписания» offers the hours of the month's classes, only
    for the disciplines in the chosen department's form; classes of other
    departments are counted in a «Скрыто …» line instead.
  - Before saving, every change is listed, old → new, with the total; a thin
    bar shows how far the save has got, and leaving with unsaved hours asks
    first.
  - The form opens on the current month (the previous one during the first
    week) and on the department used last.
  - «Несколько месяцев» fills several months of the semester at once, with
    one review and one confirmation.
- **Portal sign-in on a native screen:** «Вход на портал» replaces the
  gateway's desktop page. The login is remembered, the password is never
  stored, and «Неверный логин или пароль» appears only when the portal says
  so — each failed attempt counts toward locking the account.

From v0.5.1 the app offers this update by itself (**Настройки →
Обновления**).

## What's new — v0.5.7

<img src="docs/screenshots/disciplines.webp" width="15%" alt="«Дисциплины»: все дисциплины семестра, каждую можно скопировать"> <img src="docs/screenshots/copy-name.webp" width="15%" alt="Удержание занятия копирует его название">

- **Copy a discipline's name:** hold a lesson in «Расписание занятий», a
  row in «Обзор недели» or an exam — the name goes to the clipboard (a
  right click does the same with a mouse).
- **«Дисциплины»** in the menu: every discipline in a semester's schedule,
  A–Z, with its groups and how many lectures, practicals and labs; the
  arrows switch semesters. Copy one name, or all of them at once, one per
  line.
- **Reports are saved as files too:** «Сформировать .docx» (memo and
  «Почасовая нагрузка») now asks — «Сохранить в файлы» on Android,
  «Скачать» in a browser, or «Отправить…» as before.
- **«Шапка и подпись»:** «Сохранить» is visible on the web again, and
  leaving with «назад» keeps what was typed.

From v0.5.1 the app offers this update by itself (**Настройки →
Обновления**).

## What's new — v0.5.6

<img src="docs/screenshots/mail-text.webp" width="15%" alt="Письмо: ссылки, телефоны и даты подчёркнуты, картинки из интернета скрыты"> <img src="docs/screenshots/mail-link.webp" width="15%" alt="Ссылка ведёт не на тот сайт, что в её тексте"> <img src="docs/screenshots/mail-tools.webp" width="15%" alt="Меню письма: поиск, ссылки, цитата, перевод, размер текста">

- **Letters you can work with** (in the `app-mail-*` APKs). Links, e-mail
  addresses, phone numbers and dates are tappable, in plain-text letters
  too, and a tap opens a sheet instead of leaving the app:
  - a **link** shows its full address with the site in bold, to open, copy
    (the address or its text) or share. When the text names one site and
    the link leads to another, the sheet warns that it looks like phishing;
  - **«Присоединиться»** above a letter that invites to a Телемост,
    Контур.Толк, VK Звонки, Zoom, Teams, Google Meet, SaluteJazz or МТС Линк
    meeting;
  - a **phone number** (+7…, 8…, a city number after «тел.», with «доб.»):
    call, SMS, copy, add to contacts;
  - an **address**: a new message here in the app, copy, add to contacts;
    a **date**: add it to the calendar.
- **⋮ in a letter:** find in the letter, all its links, reply quoting the
  text you selected, copy / share / translate the text, text size, a dark
  letter in the dark theme, save the sender to contacts (with the phone
  from the signature), unsubscribe from a mailing list.
- **Pictures from the internet** stay hidden until «Показать» (this
  letter), «Всегда» (this sender) or ⋮ → «Всегда показывать картинки» —
  loading them tells the sender the letter was opened. In letters the
  server marks `*** SPAM ***` they load only by hand. A tap on a picture
  opens it full screen to zoom, save or share. Narrow table columns no
  longer break words in two.
- **«Шаблоны»** when writing: phrases you often use, put in with a tap;
  the list is yours to change.
- **Matte Liquid Glass** has its own **«Сила эффекта»** slider now
  (Настройки → Тема оформления); clear and matte glass each keep theirs.

From v0.5.1 the app offers this update by itself (**Настройки →
Обновления**).

## What's new — v0.5.5

<img src="docs/screenshots/hourly-report.webp" width="15%" alt="Почасовая нагрузка: занятия за период с темами"> <img src="docs/screenshots/hourly-courses.webp" width="15%" alt="Дисциплины с почасовой нагрузкой"> <img src="docs/screenshots/hourly-topics.webp" width="15%" alt="Тематический план: темы и число занятий"> <img src="docs/screenshots/hourly-docx.webp" width="32%" alt="Готовое «Приложение к форме 28»">

- **Почасовая нагрузка** — a new section in the menu builds «Приложение к
  форме 28 — Отчет по видам выполненных работ» as a .docx from your
  schedule. Tick the disciplines with hourly-paid classes in
  **«Дисциплины»** (a whole discipline or some of its groups), pick any
  months, and the classes are listed with their date, 2 hours each, group,
  type (Лекция, Практика, Лабораторная) and discipline; groups taught
  together are one class. **«Темы занятий»** holds a plan per discipline
  and type — topics in order, each for so many classes in a row, pasted as
  a list («Pandas ×4») or taken from an earlier report. Topics count from
  the start of the semester, so the next report goes on where the last one
  stopped; any class's topic can be changed. Or switch «Заполнять темы»
  off and fill the column in by hand. The teacher line and the head of
  department's signature are remembered.
- **Mail refreshes again without a restart.** A connection that died
  halfway through an answer (the app asleep in the background, the mobile
  network dropping it) used to hold up every later refresh; now it is
  dropped after 30 s of silence and the next request starts afresh. While
  the mail list is open it also looks for new mail by itself every 2
  minutes.

From v0.5.1 the app offers this update by itself (**Настройки →
Обновления**).

## What's new — v0.5.4

<img src="docs/screenshots/mail-refused.webp" width="15%" alt="Почта: сервер не принял пароль — письма на месте, «Повторить» и «Ввести новый»">

- **Mail no longer forgets the password.** Until now a single refusal
  from the server — a dropped connection while signing in, the account
  locked for a moment — wiped the saved password, and new-mail
  notifications quietly stopped. Now the password is forgotten only on
  «Выйти» or when the server takes a new one. A refused password is tried
  once more on a fresh connection; if it is still refused, the checks
  pause for 1 hour, then 3, then 12, so a really wrong password can't lock
  the university account. One notification, «Почта не принимает пароль»,
  says so, and goes away once the server takes the password again.
- **The saved letters stay on screen** with a strip «Сервер не принял
  пароль» and two buttons: **«Повторить»** and **«Ввести новый»**.
  Each refusal and what the server answered (never the password) go to
  «Отчёты об ошибках».
- **The phone's password manager** now fills in the mail login and
  password and offers to save them after a successful sign-in.

From v0.5.1 the app offers this update by itself (**Настройки →
Обновления**).

## What's new — v0.5.3

<img src="docs/screenshots/android-glass-schedule.webp" width="15%" alt="Liquid Glass в приложении: расписание, осенние листья"> <img src="docs/screenshots/android-glass-settings.webp" width="15%" alt="Настройки: Liquid Glass и узор «Лето: самокаты»"> <img src="docs/screenshots/android-glass-mail.webp" width="15%" alt="Почта на стекле"> <img src="docs/screenshots/glass-seasons.webp" width="15%" alt="Узор по времени года в браузере">

- **Liquid Glass in the app** — until now only in the browser, now on
  Android too: **Настройки → Тема оформления → Liquid Glass**. Translucent
  panels over a coloured background, on top of the light or dark theme,
  clear or matte, with «Сила эффекта». The schedule, mail and every other
  screen turn to glass.
- **A pattern of the season** grows on the glass in fine raised lines:
  leaves in autumn, frost in winter, flowers in spring, schoolchildren on
  kick scooters in summer. It follows the date, or pick one in **«Узор»**;
  the slider under it («Листья», «Иней», «Цветы», «Самокаты») sets how much
  of it there is. The same in the browser.

From v0.5.1 the app offers this update by itself (**Настройки →
Обновления**).

## What's new — v0.5.2

<img src="docs/screenshots/widget.webp" width="15%" alt="Виджет «Ближайшая пара»"> <img src="docs/screenshots/reminder.webp" width="15%" alt="Напоминание о занятии"> <img src="docs/screenshots/mail-notify.webp" width="15%" alt="Уведомления о новых письмах"> <img src="docs/screenshots/mail-pick.webp" width="15%" alt="Почта: несколько писем выбрано"> <img src="docs/screenshots/crash-reports.webp" width="15%" alt="Отчёты об ошибках"> <img src="docs/screenshots/glass.webp" width="15%" alt="Liquid Glass в браузере">

**Schedule**

- **«Сегодня»** — one tap back to today from another day or week (on a
  computer, the Home key).
- **«В календарь»** — on the week overview and on the exams, the lessons or
  exams as a calendar file for Google Calendar, Outlook or the iPhone's
  calendar.
- **Reminders before lessons** (Android) — **Настройки → Уведомления →
  «Перед занятием»**: 10, 15 or 30 minutes before, with the subject and the
  room. They cover the weeks the app has loaded, one or two ahead, so open
  the schedule at least once a week.
- **«Ближайшая пара»**, a home-screen widget (Android) — the lesson on now or
  next, its time and room, and the one after it; it changes by itself as
  lessons start and end. Long-press the home screen → Виджеты →
  Волгатех.Коллектив.

**Mail** (the `app-mail-*` APKs)

- **New mail notifications** — **Настройки → Уведомления → «Новые письма»**:
  «Входящие» is checked every 15 minutes, even with the app closed; tapping
  a notification opens «Почта».
- **Several messages at once** — long-press one, tap the others, then mark
  them read or unread, archive, move, delete (one «Отменить» brings them all
  back), or pin them.
- **Pin and unpin, «В архив»** — from an open message or for several at
  once. Pins are Outlook on the web's own, so they show there too; the
  archive is the folder Outlook archives to, or «Архив», which the app
  offers to create.
- **Attachments open in the app** — pictures (pinch to zoom), PDFs page by
  page, and text files; anything else opens, saves or shares as before.

**Everywhere**

- **Отчёты об ошибках** — **Настройки → Ошибки**. Errors the app runs into
  are kept on the device and nowhere else. «Отправить» (or «Скопировать» in
  the browser) hands a report to the developer through the app of your
  choice; it has what broke and where, and no login, mail or schedule data.

**In the browser** (the site is updated with every change)

- **Liquid Glass** — **Настройки → Тема оформления**: translucent panels
  over a coloured background, on top of the light or dark theme. Solid
  again by itself when the system asks to reduce transparency or increase
  contrast.
- A layout for computers (see [On a computer](#on-a-computer)).
- A logo and a progress bar while the app loads, with a way to reload if
  it takes too long.
- Starts without the network after a single visit.

From v0.5.1 the app offers this update by itself (**Настройки →
Обновления**).

## What's new — v0.5.1

<img src="docs/screenshots/update.webp" width="30%" align="right" alt="Обновление">

- **Updates from inside the app** — when a new release appears on GitHub, a
  banner says «Доступна версия X · N МБ» over whatever screen is open (checked
  when the app opens or comes back, at most every 6 hours). «Обновить»
  downloads the APK for this phone — with or without the mail client, for its
  CPU type — checks it against the size and SHA-256 GitHub publishes, and
  opens the Android installer. The first time, Android asks to allow installs
  from Волгатех.Коллектив.
- «Позже» hides the banner for that version; **Настройки → Обновления** still
  offers it, checks on demand and links to the release notes.
- Android installs it only if it carries the app's own signing key, so the
  update can't be swapped for someone else's file.

<br clear="right">

## What's new — v0.5.0

- **Built-in mail client** — in the new `app-mail-*` APKs, «Почта» shows your
  university mailbox natively instead of the web page. Sign in once with the
  mail password (kept in the OS keystore).
  - **The list** — Outlook-style headings («Сегодня», «Вчера», «На этой
    неделе»…), unread dots, messages pinned in Outlook on top in a folding
    «Закреплённые» group, the size of every message, and rows **tinted by
    size**: yellow from 100 KB, orange at 1 MB, red from 10 MB. Pull to
    refresh; search; the folder picker shows unread counts.
  - **Swipe** left to delete (with «Отменить» for a few seconds), right to
    mark read / unread.
  - **Reading** — HTML mail with remote images blocked; attachments open,
    save to the phone or share; tap the sender line for everyone on the
    message; move a message to another folder.
  - **Writing** — reply and forward; suggestions from the university
    address book in «Кому» / «Копия»; attachments up to 18 MB; a signature
    (imported once from the web mail); 5 seconds to cancel sending; text left
    unsent is kept as a draft.
  - **Автоответ** — out-of-office replies, set on the mail server like in
    Outlook, so they work with the phone off.
  - **Размер ящика** — space used, per folder, with a fill bar next to
    «Входящие». The server doesn't tell the app the limit, so it can be typed
    in once from the web mail («…достигнет 512.00 МБ»).
  - **Unread badge** on «Почта» and on the ☰ button.
- The plain APKs keep opening the web mail, as before.

## What's new — v0.4.2

- **Updates install in place** — releases are now signed with one permanent
  key. Before, every build carried a new key and Android refused the update
  («Приложение не установлено: конфликт пакетов»). One-time: uninstall the old
  app first; you will need to sign in again and re-enter the memo header.

## What's new — v0.4.1

- **Настройки** show the installed version (was stuck at v0.1.0).
- **Dark theme** — buttons and checkboxes are a lighter blue, so «Сформировать
  .docx» no longer looks disabled.

## What's new — v0.4.0

- **Служебная записка по иностранным группам** — Menu → «Иностранные группы»
  lists the month's classes with foreign-student groups (3-digit numbers such as
  ИСТ-110…ИСТ-410), one row per class at 2 h, and shares the memo as a .docx
  filled into the portal's template (total in the last cell, e.g. «2/78»).
  Untick classes, add ones by hand, shorten subject names; the letterhead and
  signature fields are filled once and remembered. During the first ten days the
  previous month is preselected.
- **Faster, works offline** — the schedule shows the saved copy instantly and
  refreshes in the background; the next week is prefetched; loading
  placeholders in the week overview; the profile photo is cached.
- **Fewer surprise logouts** — a network hiccup while renewing the session no
  longer signs you out; when the session really expires you get a notice and
  land on the login screen.

## What's new — v0.3.2

- **Shared lessons** — when two groups are taught together in the same room at
  the same time, the schedule now shows **one card** with a «N групп вместе»
  badge and the group chips (instead of duplicate cards); the week overview
  merges those rows and counts distinct slots.
- **Classical lesson icons** — Лекции = book, Практические = pencil,
  Лабораторные = microscope.

## What's new — v0.3.1

- **Login accepts an e-mail** — typing your full corporate address
  (`KonkinNA@volgatech.net`) now logs in: it's reduced to the bare account name
  (`konkinna`), trimmed and lowercased.

## What's new — v0.3.0

- **«Обзор недели» — swipe between weeks** (horizontal drag, like the day view),
  with a loading bar while the next week loads.
- **Auto-scrolling lesson names** — long subject titles that don't fit now gently
  scroll instead of being cut off with «…».
- **«Профиль» in the menu** — an explicit drawer entry (the header photo was
  tappable but easy to miss).
- **Почасовая appointments** show an approximate annual load («≈N ч.») alongside
  the ставка rows and the combined-load line.

## What's new — v0.2.0

- **«Обзор недели»** — a whole-week schedule overview off the Расписание screen:
  Пн–Вс day cards, lessons per day, first–last span, gaps («окна»), total pairs,
  the week colour, and tap-a-day to jump. Pure aggregation over the already-loaded
  week — no extra network calls.
- **Профиль** enriched from the real `GetInfo` data: birthday, every appointment
  ranked with the main department first (+ «основное» badge), each with its rate
  and start date, a **ставка vs почасовая** split with a «Суммарная нагрузка»
  line, and corrected Russian plurals for стаж.
- **iOS** — the build is now verified on every push by a macOS CI job
  (`flutter build ios --no-codesign`); a signed release (device / TestFlight /
  App Store) is documented in [docs/IOS_RELEASE.md](docs/IOS_RELEASE.md).
- More unit tests (schedule week-summary, profile parsing, RU pluralisation).

## What's new — v0.1.0

- First public build.
- In-app **Почта** and **Портал** (WebView) replacing the old link-outs.
- App identity: name **«Волгатех.Коллектив»**, icon = cleaned official ВОЛГАТЕХ logo.
- Biometric / PIN **app-lock** (opt-in).
- Schedule **week-type colours** + swipe-between-days + skeleton loader.
- Fixes: release builds now have network access; schedule day no longer shifts
  by a day across time zones.
- 18 unit tests; GitHub Actions CI/CD.

## Build

```bash
cd app
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi   # Android: per-ABI APKs (arm64 ≈ 20 MB)
flutter build apk --release --split-per-abi --dart-define=MAIL=true   # …with the built-in mail client
flutter build apk --debug --dart-define=API=test   # against test-api.volgatech.net, marked «ТЕСТ»
flutter build ios --release --no-codesign      # iOS: unsigned build (needs macOS + Xcode)
flutter build web --release --no-web-resources-cdn   # the browser version, in build/web
```

To see the web build as an iPhone shows it, serve `build/web` and open it with the
phone's safe-area insets (top, right, bottom, left) in the address, e.g.
`http://localhost:8099/?insets=59,0,34,0` for an iPhone 15 in a 393×852 window;
`test/iphone_layout_test.dart` checks every screen at each iPhone's size, and
`test/desktop_layout_test.dart` the computer layout in windows from 800×600 to
1920×1080.

Requirements: Flutter **stable**, JDK 17, Android SDK (compileSdk 36). minSdk is
24 (Android 7.0). For iOS: macOS with **full Xcode** + CocoaPods; deployment
target is iOS 15.0. A **signed** iOS build (device install / TestFlight / App
Store) needs an Apple Developer account — see **[docs/IOS_RELEASE.md](docs/IOS_RELEASE.md)**.

App icons are generated from `app/assets/icon/` with:

```bash
cd app && dart run flutter_launcher_icons
```

## CI/CD

GitHub Actions (Flutter **stable** channel):

- [`ci.yml`](.github/workflows/ci.yml) — on every push/PR to `main`: a Linux job
  runs `flutter analyze` + `flutter test` and builds the release APKs and the
  web version, uploading the APKs as workflow artifacts.
- [`release.yml`](.github/workflows/release.yml) — on a `v*` tag: builds the
  per-ABI release APKs twice (`app-mail-*` with `--dart-define=MAIL=true`,
  and the plain `app-*`), signed with the release key from the repository
  secrets `ANDROID_KEYSTORE_BASE64` / `ANDROID_KEYSTORE_PASSWORD` (it refuses to
  publish without them, or if an APK carries another certificate), and attaches
  them to a GitHub Release. (A signed iOS
  release needs an Apple Developer account — see [docs/IOS_RELEASE.md](docs/IOS_RELEASE.md).)

- [`web.yml`](.github/workflows/web.yml) — when `main` changes: builds the web
  version and publishes it twice:
  - **GitHub Pages** (Settings → Pages → Source: GitHub Actions), served as
    https://konkin-nikita.ru/volgatech.corp/;
  - **GitVerse Pages**: with the variable `GITVERSE_REPO` = `owner/repo` and the
    secret `GITVERSE_TOKEN` set, the site, [README.ru.md](README.ru.md) (as its
    README) and the screenshots replace the files on that repository's default
    branch, and GitVerse publishes the branch's root as
    https://nikita-konkin.gitverse.site/volgatech-corp/ (its Settings → Pages:
    on, from the branch — allowed once the repository has any file in it).
- [`gitverse-release.yml`](.github/workflows/gitverse-release.yml) — copies a
  GitHub Release to the GitVerse repository's releases: its APKs and the
  «Что нового» of that version from README.ru.md. `release.yml` runs it after
  every release; by hand (Actions → GitVerse release → Run workflow) it copies
  any tag, the latest when none is given. Running it again only adds what's
  missing.

Cut a release:

```bash
git tag v0.2.0 && git push origin v0.2.0
```

## Roadmap

See [IMPROVEMENTS.md](IMPROVEMENTS.md).
