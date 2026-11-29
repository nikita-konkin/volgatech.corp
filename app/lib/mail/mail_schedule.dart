import 'package:intl/intl.dart';

/// The available presets and their times in the device's local calendar.
Map<String, DateTime> scheduleOptions(DateTime now) {
  final today = DateTime(now.year, now.month, now.day, 18);
  final tomorrow = DateTime(now.year, now.month, now.day + 1, 8);
  final monday = DateTime(now.year, now.month, now.day + 8 - now.weekday, 8);
  return {
    if (now.hour < 17) 'Сегодня, 18:00': today,
    'Завтра, 8:00': tomorrow,
    if (tomorrow.weekday != DateTime.monday) 'В понедельник, 8:00': monday,
  };
}

/// Whether Exchange can be asked to send at [time].
bool canSchedule(DateTime time, DateTime now) =>
    !time.isBefore(now.add(const Duration(minutes: 2)));

/// Whether a letter queued for [time] is far enough from leaving to cancel.
bool canTakeBack(DateTime? time, DateTime now) =>
    time == null || time.isAfter(now.add(const Duration(minutes: 1)));

/// The full date and time shown alongside a preset or queued letter.
String scheduleDate(DateTime time) =>
    DateFormat('d MMMM y, H:mm', 'ru_RU').format(time.toLocal());

/// The local delivery time as used in the compose confirmation.
String scheduleConfirmation(DateTime time, DateTime now) {
  final local = time.toLocal();
  final date = DateTime(local.year, local.month, local.day);
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final day = switch (date) {
    _ when date == today => 'сегодня',
    _ when date == tomorrow => 'завтра',
    _ => DateFormat(local.year == now.year ? 'd MMMM' : 'd MMMM y', 'ru_RU')
        .format(local),
  };
  return '$day в ${DateFormat('H:mm', 'ru_RU').format(local)}';
}
