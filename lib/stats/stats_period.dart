/// The time ranges the stats screens offer. Totals are kept per calendar
/// month, so every period is a whole number of months.
enum StatsPeriod {
  thisMonth('This month'),
  lastMonth('Last month'),
  last3Months('Last 3 months'),
  thisYear('This year');

  final String label;
  const StatsPeriod(this.label);

  /// Month keys (YYYY-MM) covered, oldest first.
  List<String> months([DateTime? now]) {
    final n = now ?? DateTime.now();
    DateTime back(int i) => DateTime(n.year, n.month - i);
    final List<DateTime> list;
    switch (this) {
      case StatsPeriod.thisMonth:
        list = [back(0)];
      case StatsPeriod.lastMonth:
        list = [back(1)];
      case StatsPeriod.last3Months:
        list = [back(2), back(1), back(0)];
      case StatsPeriod.thisYear:
        list = [for (var m = 1; m <= n.month; m++) DateTime(n.year, m)];
    }
    return list.map(monthKey).toList();
  }
}

String monthKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';

String dateKey(DateTime d) =>
    '${monthKey(d)}-${d.day.toString().padLeft(2, '0')}';

const _monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "2026-11" → "Nov 2026".
String monthLabel(String key) {
  final parts = key.split('-');
  if (parts.length < 2) return key;
  final m = int.tryParse(parts[1]) ?? 1;
  return '${_monthNames[(m - 1).clamp(0, 11)]} ${parts[0]}';
}

/// "2026-11-30" → "30 Nov".
String shortDateLabel(String key) {
  final parts = key.split('-');
  if (parts.length < 3) return key;
  final m = int.tryParse(parts[1]) ?? 1;
  return '${int.tryParse(parts[2]) ?? parts[2]} ${_monthNames[(m - 1).clamp(0, 11)]}';
}
