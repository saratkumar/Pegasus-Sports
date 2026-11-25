import 'package:flutter/material.dart';

import '../services/attendance_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_toast.dart';
import '../utils/time_utils.dart';

/// Bottom sheet where a coach (or admin) marks who came to one session:
/// each booked person is Attended or No-show, with "Mark rest attended"
/// for the usual case. Opens for marking from
/// [AttendanceService.openBefore] before the start time.
Future<void> showAttendanceSheet(
  BuildContext context, {
  required String classId,
  required String className,
  required String sessionTime,
  required DateTime date,
  required String markedByRole,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.bg,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => _AttendanceSheet(
        scroll: scroll,
        classId: classId,
        className: className,
        sessionTime: sessionTime,
        date: date,
        markedByRole: markedByRole,
      ),
    ),
  );
}

class _AttendanceSheet extends StatefulWidget {
  final ScrollController scroll;
  final String classId;
  final String className;
  final String sessionTime;
  final DateTime date;
  final String markedByRole;

  const _AttendanceSheet({
    required this.scroll,
    required this.classId,
    required this.className,
    required this.sessionTime,
    required this.date,
    required this.markedByRole,
  });

  @override
  State<_AttendanceSheet> createState() => _AttendanceSheetState();
}

class _AttendanceSheetState extends State<_AttendanceSheet> {
  List<AttendanceEntry>? _entries;
  Object? _error;
  bool _busy = false;

  static const _attendedColor = Color(0xFF00B894);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final e =
          await AttendanceService.loadSession(widget.classId, widget.date);
      if (mounted) setState(() => _entries = e);
    } catch (err) {
      if (mounted) setState(() => _error = err);
    }
  }

  DateTime get _start =>
      combineDateAndTime(widget.date, widget.sessionTime) ??
      DateTime(widget.date.year, widget.date.month, widget.date.day);

  bool get _open =>
      !DateTime.now().isBefore(_start.subtract(AttendanceService.openBefore));

  Future<void> _set(
      List<AttendanceEntry> entries, AttendanceStatus? status) async {
    if (entries.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await AttendanceService.mark(
        entries,
        status,
        classId: widget.classId,
        className: widget.className,
        date: widget.date,
        sessionTime: widget.sessionTime,
        markedByRole: widget.markedByRole,
      );
    } catch (_) {
      if (mounted)
        AppToast.error(context, 'Could not save attendance. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Could not load the bookings: $_error',
              style: const TextStyle(color: AppColors.error)),
        ),
      );
    }
    final entries = _entries;
    if (entries == null) {
      return const Center(
          child: CircularProgressIndicator(color: AppColors.primary));
    }
    final attended =
        entries.where((e) => e.status == AttendanceStatus.attended).length;
    final noShow =
        entries.where((e) => e.status == AttendanceStatus.noShow).length;
    final unmarked = entries.where((e) => e.status == null).toList();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final d = widget.date;

    return ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
      children: [
        Text('Attendance · ${widget.className}',
            style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary)),
        const SizedBox(height: 2),
        Text(
            '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]} · ${widget.sessionTime}',
            style:
                const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 6, children: [
          _countPill('$attended attended', _attendedColor),
          _countPill('$noShow no-show', AppColors.error),
          _countPill('${unmarked.length} not marked', AppColors.textMuted),
        ]),
        const SizedBox(height: 12),
        if (!_open)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Row(children: [
              Icon(Icons.schedule, size: 18, color: AppColors.warning),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                    'Attendance can be marked from 15 minutes before the session starts.',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.textSecondary)),
              ),
            ]),
          )
        else if (unmarked.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _attendedColor),
              onPressed: _busy
                  ? null
                  : () => _set(unmarked, AttendanceStatus.attended),
              icon: const Icon(Icons.done_all, size: 18),
              label: Text(unmarked.length == entries.length
                  ? 'Mark everyone attended'
                  : 'Mark the rest attended (${unmarked.length})'),
            ),
          ),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text('No one booked this session',
                  style: TextStyle(color: AppColors.textSecondary)),
            ),
          )
        else
          for (final e in entries) _row(e),
      ],
    );
  }

  Widget _countPill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: color)),
      );

  Widget _row(AttendanceEntry e) {
    Widget choice(AttendanceStatus s, IconData icon, Color color) {
      final on = e.status == s;
      return ChoiceChip(
        avatar: Icon(icon, size: 16, color: on ? Colors.white : color),
        label: Text(s.label),
        selected: on,
        showCheckmark: false,
        selectedColor: color,
        labelStyle: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: on ? Colors.white : color),
        side: BorderSide(color: color.withValues(alpha: 0.5)),
        // Tapping the selected one again clears the mark.
        onSelected: !_open || _busy ? null : (_) => _set([e], on ? null : s),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(e.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary)),
          Text(
              e.status != null && e.markedByName.isNotEmpty
                  ? '${e.kind} · marked by ${e.markedByName}'
                  : e.kind,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [
            choice(AttendanceStatus.attended, Icons.check_circle_outline,
                _attendedColor),
            choice(AttendanceStatus.noShow, Icons.cancel_outlined,
                AppColors.error),
          ]),
        ],
      ),
    );
  }
}
