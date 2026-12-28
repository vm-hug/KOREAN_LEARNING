String formatStudyDuration(int seconds) {
  if (seconds == 0) return '0 phút';
  final minutes = seconds ~/ 60;
  final remaining = seconds % 60;
  return [
    if (minutes > 0) '$minutes phút',
    if (remaining > 0) '$remaining giây',
  ].join(' ');
}
