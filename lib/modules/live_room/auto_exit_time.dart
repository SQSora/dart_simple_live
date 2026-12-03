String formatAutoExitMinutes(int minutes) {
  final safe = minutes < 0 ? 0 : minutes;
  final hours = safe ~/ 60;
  final remain = safe % 60;
  return "$hours小时$remain分钟";
}

String formatAutoExitCountdown(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final hours = safe ~/ 3600;
  final minutes = (safe % 3600) ~/ 60;
  final remain = safe % 60;
  return [
    hours,
    minutes,
    remain,
  ].map((value) => value.toString().padLeft(2, "0")).join(":");
}
