/// The days of a period of the statistics, both included.
typedef DaySpan = ({DateTime from, DateTime to});

DateTime dayOf(DateTime value) => DateTime(value.year, value.month, value.day);

/// How many days, summer time or not.
int daysIn(DaySpan span) =>
    DateTime.utc(span.to.year, span.to.month, span.to.day)
        .difference(DateTime.utc(span.from.year, span.from.month, span.from.day))
        .inDays +
    1;

/// Periods by their names in the calendar. The current ones go to their last
/// day, still to come, so that they are the same period tomorrow.
const calendarPeriods = {'month', 'last_month', 'year', 'last_year'};

/// The days of a period with a name; null for `all`.
DaySpan? spanOf(String period, DateTime now) => switch (period) {
  'month' => monthSpan(now.year, now.month),
  'last_month' => monthSpan(now.year, now.month - 1),
  'year' => yearSpan(now.year),
  'last_year' => yearSpan(now.year - 1),
  _ => switch (int.tryParse(period)) {
    final days? => (
      from: DateTime(now.year, now.month, now.day - days + 1),
      to: dayOf(now),
    ),
    null => null,
  },
};

DaySpan monthSpan(int year, int month) =>
    (from: DateTime(year, month), to: DateTime(year, month + 1, 0));

DaySpan yearSpan(int year) => (from: DateTime(year), to: DateTime(year, 12, 31));

/// [span] without what is before [first] or after [last]; null when nothing
/// is left.
DaySpan? within(DaySpan span, DateTime first, DateTime last) {
  final from = span.from.isBefore(first) ? first : span.from;
  final to = span.to.isAfter(last) ? last : span.to;
  return from.isAfter(to) ? null : (from: from, to: to);
}

/// The name of the saved report of a period.
String listeningKey(String period, DaySpan? days, DateTime now) {
  final span = days ?? (calendarPeriods.contains(period) ? spanOf(period, now) : null);
  final zone = now.timeZoneOffset.inMinutes;
  return span == null
      ? '$period:zone:$zone'
      : 'custom:${span.from.toIso8601String()}:${span.to.toIso8601String()}:$zone';
}

/// From when to when the plays of a period are read, in UTC.
({DateTime from, DateTime until}) listeningReach(
  String period,
  DaySpan? days,
  DateTime now,
) {
  final span = days ?? spanOf(period, now);
  if (span == null) {
    return (
      from: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      until: now.toUtc(),
    );
  }
  final end = DateTime(span.to.year, span.to.month, span.to.day + 1);
  return (
    from: span.from.toUtc(),
    until: (end.isBefore(now) ? end : now).toUtc(),
  );
}

const _months = [
  'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', //
  'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
];
const _monthsEn = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _short = [
  'jan.', 'fev.', 'mar.', 'abr.', 'maio', 'jun.', //
  'jul.', 'ago.', 'set.', 'out.', 'nov.', 'dez.',
];

/// [month] from 1 to 12, as it begins a sentence.
String monthName(int month, {required bool english}) {
  final name = (english ? _monthsEn : _months)[month - 1];
  return name[0].toUpperCase() + name.substring(1);
}

/// "5 de março de 2026", for who listens to the screen.
String dayName(DateTime day, {required bool english}) => english
    ? '${_monthsEn[day.month - 1]} ${day.day}, ${day.year}'
    : '${day.day} de ${_months[day.month - 1]} de ${day.year}';

/// The dates of a period in the fewest words, always with the year.
String spanName(DaySpan span, {required bool english}) {
  final (:from, :to) = span;
  final sameYear = from.year == to.year;
  final sameMonth = sameYear && from.month == to.month;
  if (sameMonth &&
      from.day == 1 &&
      DateTime(to.year, to.month, to.day + 1).day == 1) {
    final name = monthName(from.month, english: english);
    return english ? '$name ${from.year}' : '$name de ${from.year}';
  }
  if (sameYear && from.month == 1 && from.day == 1 && to.month == 12 && to.day == 31) {
    return english ? 'Year ${from.year}' : 'Ano de ${from.year}';
  }
  final months = english
      ? [for (final m in _monthsEn) m.length < 5 ? m : m.substring(0, 3)]
      : _short;
  String day(DateTime d) =>
      english ? '${months[d.month - 1]} ${d.day}' : '${d.day} ${months[d.month - 1]}';
  final end = english ? '${day(to)}, ${to.year}' : '${day(to)} ${to.year}';
  if (sameMonth && from.day == to.day) return end;
  if (sameMonth) {
    return english
        ? '${day(from)} – ${to.day}, ${to.year}'
        : '${from.day} a $end';
  }
  final start = sameYear
      ? day(from)
      : english
      ? '${day(from)}, ${from.year}'
      : '${day(from)} ${from.year}';
  return english ? '$start – $end' : '$start a $end';
}

/// A date in the order of the language: dd/mm/aaaa, or mm/dd/yyyy.
String typedDay(DateTime day, {required bool english}) {
  String two(int n) => '$n'.padLeft(2, '0');
  return english
      ? '${two(day.month)}/${two(day.day)}/${day.year}'
      : '${two(day.day)}/${two(day.month)}/${day.year}';
}

/// What [typedDay] writes; null while it is not a day of the calendar.
DateTime? readDay(String text, {required bool english}) {
  final parts = RegExp(
    r'^\s*(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4})\s*$',
  ).firstMatch(text);
  if (parts == null) return null;
  final a = int.parse(parts[1]!), b = int.parse(parts[2]!);
  final day = english ? b : a, month = english ? a : b;
  final value = DateTime(int.parse(parts[3]!), month, day);
  return value.month == month && value.day == day ? value : null;
}
