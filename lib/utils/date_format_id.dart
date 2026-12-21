const _monthsId = [
  '',
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

String formatTimestampId(DateTime dt) {
  final day = dt.day.toString().padLeft(2, '0');
  final month = _monthsId[dt.month];
  final hour = dt.hour.toString().padLeft(2, '0');
  final min = dt.minute.toString().padLeft(2, '0');
  return '$day $month ${dt.year} • $hour:$min';
}

String sourceLabelId(String source) {
  switch (source) {
    case 'camera':
      return 'Kamera';
    case 'sample':
      return 'Sampel Uji';
    default:
      return 'Galeri';
  }
}
