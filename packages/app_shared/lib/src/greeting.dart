/// Time-of-day greeting used as the dashboard heading.
///
/// Morning runs until noon, afternoon until 17:00, evening after that.
String greetingFor(DateTime time) {
  if (time.hour < 12) return 'Good morning';
  if (time.hour < 17) return 'Good afternoon';
  return 'Good evening';
}
