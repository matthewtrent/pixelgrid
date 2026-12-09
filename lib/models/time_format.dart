/// Formats a number of seconds as `h:mm:ss`, for example `0:01:05`.
String formatClock(int totalSeconds) {
  final seconds = totalSeconds < 0 ? 0 : totalSeconds;
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

/// Formats a duration for stats: `m:ss` under an hour, `h:mm:ss` from an hour
/// up, and a dash when there is no value.
String formatDuration(int? totalSeconds) {
  if (totalSeconds == null) return '–';
  final seconds = totalSeconds < 0 ? 0 : totalSeconds;
  if (seconds >= 3600) return formatClock(seconds);
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}
