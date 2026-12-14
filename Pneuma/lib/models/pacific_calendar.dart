// America/Los_Angeles calendar under the US daylight-saving rules in effect
// since 2007. Use UTC date labels for day arithmetic, never 24-hour local spans.
class PacificCalendar {
  static int offsetHours(DateTime instant) {
    final utc = instant.toUtc();
    final march = DateTime.utc(utc.year, 3, 1);
    final november = DateTime.utc(utc.year, 11, 1);
    final secondSunday = 1 + (7 - march.weekday) % 7 + 7;
    final firstSunday = 1 + (7 - november.weekday) % 7;
    final starts = DateTime.utc(utc.year, 3, secondSunday, 10);
    final ends = DateTime.utc(utc.year, 11, firstSunday, 9);
    return !utc.isBefore(starts) && utc.isBefore(ends) ? -7 : -8;
  }

  static DateTime wallTime(DateTime instant) =>
      instant.toUtc().add(Duration(hours: offsetHours(instant)));
  static DateTime date(DateTime instant) {
    final wall = wallTime(instant);
    return DateTime.utc(wall.year, wall.month, wall.day);
  }

  static DateTime midnight(DateTime dateLabel) {
    final candidate = DateTime.utc(
      dateLabel.year,
      dateLabel.month,
      dateLabel.day,
      8,
    );
    return DateTime.utc(
      dateLabel.year,
      dateLabel.month,
      dateLabel.day,
      -offsetHours(candidate),
    );
  }
}
