import 'package:flutter/material.dart';
import '../../models/class_model.dart';
import '../../models/membership_plan_model.dart';
import '../../models/user_model.dart';
import '../../services/class_reschedule_service.dart';
import '../../services/class_service.dart';
import '../../services/membership_plan_service.dart';
import '../../services/notifications.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_toast.dart';
import '../../utils/error_reporter.dart';

/// Opens the class create/edit form from anywhere (e.g. the Roster).
/// [existing] edits that class — every session of it, unless [sessionDate]
/// is given: then only that one date is edited (it becomes its own session;
/// other weeks stay the same). [onDate] (new classes only) pre-sets a
/// one-off session on that date; the admin can switch it to weekly.
/// Returns true if the class was saved.
Future<bool> openClassForm(BuildContext context,
    {ClassModel? existing, DateTime? onDate, DateTime? sessionDate}) async {
  final saved = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
        builder: (_) => _ClassFormScreen(
            existing: existing, initialDate: onDate, sessionDate: sessionDate)),
  );
  return saved == true;
}

class ClassManagementScreen extends StatelessWidget {
  const ClassManagementScreen({super.key});

  Future<void> _openForm(BuildContext context, [ClassModel? existing]) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _ClassFormScreen(existing: existing)),
    );
  }

  Future<void> _delete(BuildContext context, ClassModel cls) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Delete Class?',
            style: TextStyle(
                color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
        content: const Text(
            'This will permanently remove the class. Existing bookings are unaffected.',
            style: TextStyle(color: AppColors.textSecondary)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel',
                  style: TextStyle(color: AppColors.primary))),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.error,
                  foregroundColor: Colors.white),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      await ClassService.deleteClass(cls.id!);
      if (context.mounted) AppToast.success(context, 'Class deleted');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Classes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Class'),
      ),
      body: StreamBuilder<List<ClassModel>>(
        stream: ClassService.streamClasses(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting &&
              !snap.hasData) {
            return const Center(
                child: CircularProgressIndicator(color: AppColors.primary));
          }
          final classes = snap.data ?? [];
          if (classes.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.fitness_center,
                      size: 56, color: AppColors.textMuted),
                  const SizedBox(height: 14),
                  const Text('No classes yet',
                      style: TextStyle(
                          color: AppColors.textSecondary, fontSize: 15)),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: () => _openForm(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Add First Class'),
                  ),
                ],
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
            itemCount: classes.length,
            itemBuilder: (ctx, i) => _ClassCard(
              cls: classes[i],
              onEdit: () => _openForm(context, classes[i]),
              onDelete: () => _delete(context, classes[i]),
            ),
          );
        },
      ),
    );
  }
}

// ── Class card ────────────────────────────────────────────────────────────────

class _ClassCard extends StatelessWidget {
  final ClassModel cls;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ClassCard(
      {required this.cls, required this.onEdit, required this.onDelete});

  static const _abbr = {
    'Monday': 'Mon',
    'Tuesday': 'Tue',
    'Wednesday': 'Wed',
    'Thursday': 'Thu',
    'Friday': 'Fri',
    'Saturday': 'Sat',
    'Sunday': 'Sun',
  };
  static const _ordered = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday'
  ];

  static String _formatDay(String day, String occurrence) {
    if (occurrence == 'daily') {
      return 'Every day';
    }
    if (occurrence == 'once') {
      return 'Once';
    }
    if (occurrence == 'monthly') {
      return 'Monthly';
    }
    final days =
        day.split(',').map((d) => d.trim()).where((d) => d.isNotEmpty).toSet();
    if (days.length == 7) {
      return 'Every day';
    }
    if (days.length == 5 &&
        !days.contains('Saturday') &&
        !days.contains('Sunday')) {
      return 'Weekdays';
    }
    if (days.length == 2 &&
        days.contains('Saturday') &&
        days.contains('Sunday')) {
      return 'Weekends';
    }
    final sorted =
        _ordered.where(days.contains).map((d) => _abbr[d] ?? d).toList();
    return sorted.isEmpty ? day : sorted.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final active = cls.isActive;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color:
            active ? AppColors.card : AppColors.error.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: active
                ? AppColors.divider
                : AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Opacity(
        opacity: active ? 1 : 0.7,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: (active ? AppColors.primary : AppColors.textMuted)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.fitness_center,
                  color: active ? AppColors.primary : AppColors.textMuted,
                  size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                      child: Text(cls.mode,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      margin: const EdgeInsets.only(left: 6),
                      decoration: BoxDecoration(
                        color:
                            (active ? const Color(0xFF00D4AA) : AppColors.error)
                                .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(active ? 'Active' : 'Inactive',
                          style: TextStyle(
                              fontSize: 10,
                              color: active
                                  ? const Color(0xFF00D4AA)
                                  : AppColors.error,
                              fontWeight: FontWeight.w700)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      margin: const EdgeInsets.only(left: 6),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(cls.type,
                          style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600)),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                      '${_formatDay(cls.day, cls.occurrence)} · ${cls.startTime} · ${cls.duration} · Cap: ${cls.groupSize}',
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textSecondary)),
                  Text('${cls.location} · ${cls.coach}',
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textMuted)),
                  if (cls.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(cls.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ],
              ),
            ),
            Column(children: [
              IconButton(
                icon: const Icon(Icons.edit_outlined,
                    color: AppColors.primary, size: 20),
                onPressed: onEdit,
                tooltip: 'Edit',
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline,
                    color: AppColors.error, size: 20),
                onPressed: onDelete,
                tooltip: 'Delete',
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

// ── Class form screen ─────────────────────────────────────────────────────────

/// One session time in the form. [coach] is null when the session uses the
/// class's main coach; set it to give just this time a different coach.
/// [classId] is the saved class this time came from (editing), so saving
/// updates that class — and keeps its bookings — instead of making a new one.
typedef _Slot = ({TimeOfDay start, TimeOfDay end, String? coach, String? classId});

/// One class the form will save: a distinct time (and coach) with the days
/// it runs, plus the saved classes its times came from.
typedef _Want = ({
  TimeOfDay start,
  TimeOfDay end,
  String coach,
  String day,
  List<String> fromIds,
});

class _ClassFormScreen extends StatefulWidget {
  final ClassModel? existing;

  /// New class only: start as a one-off session on this date.
  final DateTime? initialDate;

  /// Edit only this date of [existing] (a repeating class).
  final DateTime? sessionDate;
  const _ClassFormScreen({this.existing, this.initialDate, this.sessionDate});

  @override
  State<_ClassFormScreen> createState() => _ClassFormScreenState();
}

class _ClassFormScreenState extends State<_ClassFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _mode;
  late final TextEditingController _startTime;
  late final TextEditingController _duration;
  late final TextEditingController _groupSize;
  late final TextEditingController _location;
  late final TextEditingController _description;

  String _type = '';
  String? _selectedFacilityId;
  String? _selectedCoach;
  String _occurrence = 'weekly';
  Set<String> _selectedDays = {'Monday'};
  DateTime? _specificDate;
  TimeOfDay? _startTimeOfDay;
  TimeOfDay? _endTimeOfDay;
  // New classes only: further sessions on the same day(s), each with its
  // own start and end time. Each one is saved as its own class (same
  // details, its own duration), so every session books, fills and cancels
  // independently.
  final List<_Slot> _extraSlots = [];
  // New weekly classes only: "Different times on different days" — each
  // selected day gets its own list of sessions (e.g. Monday 1–2pm and
  // 2–3pm, Tuesday 5–6pm and 9–10pm) instead of one shared set of times.
  bool _perDayTimes = false;
  final Map<String, List<_Slot>> _daySlots = {};
  bool _isActive = true;
  bool _saving = false;
  bool _loadingData = true;

  List<Map<String, dynamic>> _facilities = [];
  List<Map<String, dynamic>> _types = [];
  List<UserModel> _coaches = [];
  Map<String, String> _typeImages = {};
  List<MembershipPlanModel> _plans = [];
  // Editing a whole class: the other active classes with the same name and
  // coach — i.e. its other time slots — shown so the admin can see slots
  // added earlier (each slot is a separate class).
  List<ClassModel> _siblings = [];
  // Editing a whole class: every class saved with it (its other time
  // slots, see [_groupOf]) — the form shows and saves them as one.
  List<ClassModel> _group = [];
  String? _groupId;
  late Set<String> _selectedPlanNames;

  static const _weekdayOrder = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _mode = TextEditingController(text: e?.mode ?? '');
    _startTime = TextEditingController(text: e?.startTime ?? '');
    _duration = TextEditingController(text: e?.duration ?? '');
    _groupSize = TextEditingController(text: e?.groupSize ?? '');
    _location = TextEditingController(text: e?.location ?? '');
    _description = TextEditingController(text: e?.description ?? '');
    _occurrence = e?.occurrence ?? 'weekly';
    _isActive = e?.isActive ?? true;
    _selectedFacilityId = e?.facilityId;
    _selectedCoach = e?.coach.isNotEmpty == true ? e!.coach : null;
    _selectedPlanNames = Set.of(e?.allowedPlanNames ?? const []);
    if (e != null && e.day.isNotEmpty) {
      final parsed = e.day
          .split(',')
          .map((d) => d.trim())
          .where((d) => d.isNotEmpty)
          .toSet();
      _selectedDays = parsed.isEmpty ? {'Monday'} : parsed;
    }
    final sd = widget.sessionDate;
    if (e != null && sd != null) {
      // This date's own capacity (a per-session override may apply).
      final cap = e.effectiveCapacity(sd);
      if (cap > 0) _groupSize.text = cap.toString();
    }
    final onDate = widget.initialDate;
    if (e == null && onDate != null) {
      // "Add session" from the Roster: a one-off on that day by default;
      // the day is also ticked in case the admin switches to Weekly.
      _occurrence = 'once';
      _specificDate = DateTime(onDate.year, onDate.month, onDate.day);
      _selectedDays = {_weekdayOrder[onDate.weekday - 1]};
    }
    if (e?.specificDate != null) {
      final parts = e!.specificDate!.split('-');
      if (parts.length == 3) {
        _specificDate = DateTime(
            int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
      }
    }
    _startTimeOfDay = e != null ? _parseTimeOfDay(e.startTime) : null;
    final durationMinutes =
        e != null ? _parseDurationMinutes(e.duration) : null;
    if (_startTimeOfDay != null && durationMinutes != null) {
      _endTimeOfDay = _addMinutes(_startTimeOfDay!, durationMinutes);
    }
    _loadData();
  }

  // ── Time helpers ─────────────────────────────────────────────────────────

  static TimeOfDay? _parseTimeOfDay(String text) {
    try {
      final cleaned = text.toUpperCase().replaceAll(' ', '');
      final isPM = cleaned.contains('PM');
      final isAM = cleaned.contains('AM');
      final digits = cleaned.replaceAll('AM', '').replaceAll('PM', '');
      final parts = digits.split(':');
      int hour = int.parse(parts[0]);
      final minute = parts.length > 1 ? int.parse(parts[1]) : 0;
      if (isPM && hour != 12) hour += 12;
      if (isAM && hour == 12) hour = 0;
      return TimeOfDay(hour: hour, minute: minute);
    } catch (_) {
      return null;
    }
  }

  static int? _parseDurationMinutes(String text) {
    final lower = text.toLowerCase();
    final hrMatch = RegExp(r'(\d+)\s*hr').firstMatch(lower);
    final minMatch = RegExp(r'(\d+)\s*min').firstMatch(lower);
    if (hrMatch == null && minMatch == null) return null;
    final hrs = hrMatch != null ? int.parse(hrMatch.group(1)!) : 0;
    final mins = minMatch != null ? int.parse(minMatch.group(1)!) : 0;
    final total = hrs * 60 + mins;
    return total == 0 ? null : total;
  }

  static TimeOfDay _addMinutes(TimeOfDay time, int minutes) {
    final total = (time.hour * 60 + time.minute + minutes) % (24 * 60);
    return TimeOfDay(hour: total ~/ 60, minute: total % 60);
  }

  static String _formatTimeOfDay(TimeOfDay t) {
    final hour12 = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final minute = t.minute.toString().padLeft(2, '0');
    final period = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour12:$minute $period';
  }

  static String _formatDurationMinutes(int minutes) {
    if (minutes <= 0) return '';
    final hrs = minutes ~/ 60;
    final mins = minutes % 60;
    if (hrs > 0 && mins > 0) return '$hrs hr $mins mins';
    if (hrs > 0) return '$hrs hr';
    return '$mins mins';
  }

  int? get _durationMinutes {
    if (_startTimeOfDay == null || _endTimeOfDay == null) return null;
    return _minutesBetween(_startTimeOfDay!, _endTimeOfDay!);
  }

  /// Minutes from [start] to [end], wrapping past midnight.
  static int _minutesBetween(TimeOfDay start, TimeOfDay end) {
    final diff =
        (end.hour * 60 + end.minute) - (start.hour * 60 + start.minute);
    return diff > 0 ? diff : diff + 24 * 60;
  }

  static int _toMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTimeOfDay ?? const TimeOfDay(hour: 7, minute: 0),
    );
    if (picked == null) return;
    setState(() {
      _startTimeOfDay = picked;
      _startTime.text = _formatTimeOfDay(picked);
      final mins = _durationMinutes;
      _duration.text = mins != null ? _formatDurationMinutes(mins) : '';
    });
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _endTimeOfDay ??
          (_startTimeOfDay != null
              ? _addMinutes(_startTimeOfDay!, 60)
              : const TimeOfDay(hour: 8, minute: 0)),
    );
    if (picked == null) return;
    setState(() {
      _endTimeOfDay = picked;
      final mins = _durationMinutes;
      _duration.text = mins != null ? _formatDurationMinutes(mins) : '';
    });
  }

  /// Editing just one date of a repeating class (from the Roster).
  bool get _sessionOnly =>
      widget.existing != null &&
      widget.sessionDate != null &&
      widget.existing!.occurrence != 'once';

  static String _fmtSessionDate(DateTime d) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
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
    return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
  }

  /// Whether the form is in "different times on different days" mode.
  /// Available when creating a class and when editing a whole class (not a
  /// single date from the Roster).
  bool get _perDayMode =>
      !_sessionOnly && _occurrence == 'weekly' && _perDayTimes;

  List<String> get _orderedSelectedDays =>
      _weekdayOrder.where(_selectedDays.contains).toList();

  /// Turning per-day times on starts each selected day with whatever times
  /// were already entered, so nothing has to be typed twice.
  void _setPerDayTimes(bool on) {
    setState(() {
      _perDayTimes = on;
      if (!on) return;
      final shared = <_Slot>[
        if (_startTimeOfDay != null && _endTimeOfDay != null)
          (
            start: _startTimeOfDay!,
            end: _endTimeOfDay!,
            coach: null,
            classId: widget.existing?.id,
          ),
        ..._extraSlots,
      ];
      for (final day in _orderedSelectedDays) {
        _daySlots.putIfAbsent(day, () => List.of(shared));
      }
    });
  }

  /// Picks a start then an end time for one more session on [day].
  Future<void> _addDaySlot(String day) async {
    final slots = _daySlots.putIfAbsent(day, () => []);
    final start = await showTimePicker(
      context: context,
      helpText: '$day — START TIME'.toUpperCase(),
      initialTime: slots.isNotEmpty
          ? slots.last.end
          : const TimeOfDay(hour: 9, minute: 0),
    );
    if (start == null || !mounted) return;
    if (slots.any((s) => s.start == start)) {
      AppToast.warning(
          context, '$day already has a session at ${_formatTimeOfDay(start)}');
      return;
    }
    final end = await showTimePicker(
      context: context,
      helpText: '$day — END TIME'.toUpperCase(),
      initialTime: _addMinutes(start, 60),
    );
    if (end == null || !mounted) return;
    if (end == start) {
      AppToast.warning(context, 'End time must be different from start time');
      return;
    }
    setState(() {
      slots
        ..add((start: start, end: end, coach: null, classId: null))
        ..sort((a, b) => _toMinutes(a.start).compareTo(_toMinutes(b.start)));
    });
  }

  /// The coach a slot will actually get.
  String _slotCoach(_Slot slot) => slot.coach ?? (_selectedCoach ?? '');

  /// The main Coach field is only needed by times left on "Class coach".
  /// In per-day mode every time can have its own coach, and then the main
  /// field may stay empty. Otherwise the main time always uses it.
  bool get _mainCoachNeeded =>
      !_perDayMode ||
      _orderedSelectedDays
          .any((d) => (_daySlots[d] ?? const <_Slot>[]).any((s) => s.coach == null));

  /// One session time: the time on the left, its own coach dropdown on the
  /// right ("Class coach" = whatever the main Coach field says), and a
  /// remove button.
  Widget _slotRow(_Slot slot,
      {required ValueChanged<_Slot> onChanged,
      required VoidCallback onDeleted}) {
    final names =
        _coaches.map((c) => c.name).where((n) => n.isNotEmpty).toList();
    if (slot.coach != null && !names.contains(slot.coach)) {
      names.insert(0, slot.coach!);
    }
    final main = _selectedCoach ?? '';
    const sameAs = '\u0000class';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 4, 0, 4),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: slot.coach != null
                ? AppColors.primary.withValues(alpha: 0.5)
                : AppColors.divider),
      ),
      child: Row(
        children: [
          // Tap the time to change it (start, then end).
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () async {
              final start = await showTimePicker(
                context: context,
                helpText: 'START TIME',
                initialTime: slot.start,
              );
              if (start == null || !mounted) return;
              final end = await showTimePicker(
                context: context,
                helpText: 'END TIME',
                initialTime: _addMinutes(
                    start, _minutesBetween(slot.start, slot.end)),
              );
              if (end == null || !mounted) return;
              if (end == start) {
                AppToast.warning(
                    context, 'End time must be different from start time');
                return;
              }
              onChanged((
                start: start,
                end: end,
                coach: slot.coach,
                classId: slot.classId,
              ));
            },
            child: SizedBox(
              width: 128,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  '${_formatTimeOfDay(slot.start)} – ${_formatTimeOfDay(slot.end)}',
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                      decoration: TextDecoration.underline,
                      decorationStyle: TextDecorationStyle.dotted),
                ),
              ),
            ),
          ),
          const Icon(Icons.person_outline,
              size: 16, color: AppColors.textMuted),
          const SizedBox(width: 4),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                isDense: true,
                value: slot.coach ?? sameAs,
                style:
                    const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                items: [
                  DropdownMenuItem(
                    value: sameAs,
                    child: Text(
                        main.isEmpty ? 'Class coach' : 'Class coach ($main)',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.textSecondary)),
                  ),
                  for (final n in names)
                    DropdownMenuItem(
                      value: n,
                      child: Text(n, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  final coach = (v == sameAs || v == main) ? null : v;
                  onChanged((
                    start: slot.start,
                    end: slot.end,
                    coach: coach,
                    classId: slot.classId,
                  ));
                },
              ),
            ),
          ),
          IconButton(
            tooltip: 'Remove this time',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, size: 18),
            onPressed: onDeleted,
          ),
        ],
      ),
    );
  }

  /// Picks a start time, then an end time, for one more session.
  Future<void> _addExtraSlot() async {
    final lastEnd =
        _extraSlots.isNotEmpty ? _extraSlots.last.end : _endTimeOfDay;
    final start = await showTimePicker(
      context: context,
      helpText: 'START TIME',
      initialTime: lastEnd ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (start == null || !mounted) return;
    final isDuplicate =
        start == _startTimeOfDay || _extraSlots.any((s) => s.start == start);
    if (isDuplicate) {
      AppToast.warning(
          context, 'A session at ${_formatTimeOfDay(start)} is already added');
      return;
    }
    final end = await showTimePicker(
      context: context,
      helpText: 'END TIME',
      initialTime: _addMinutes(start, _durationMinutes ?? 60),
    );
    if (end == null || !mounted) return;
    if (end == start) {
      AppToast.warning(context, 'End time must be different from start time');
      return;
    }
    setState(() {
      _extraSlots
        ..add((start: start, end: end, coach: null, classId: null))
        ..sort((a, b) => _toMinutes(a.start).compareTo(_toMinutes(b.start)));
    });
  }

  /// Same class (name + coach + recurrence), other time slot, still active.
  static bool _isSibling(ClassModel a, ClassModel b) =>
      a.id != b.id &&
      a.isActive &&
      a.mode.trim().toLowerCase() == b.mode.trim().toLowerCase() &&
      a.coach.trim().toLowerCase() == b.coach.trim().toLowerCase() &&
      a.occurrence == b.occurrence;

  /// Same details apart from time, days and coach. Classes saved together
  /// before group ids existed look exactly like this.
  static bool _sameDetails(ClassModel a, ClassModel b) =>
      a.mode.trim().toLowerCase() == b.mode.trim().toLowerCase() &&
      a.occurrence == b.occurrence &&
      a.specificDate == b.specificDate &&
      a.type == b.type &&
      a.location == b.location &&
      a.facilityId == b.facilityId &&
      a.groupSize == b.groupSize &&
      a.description.trim() == b.description.trim() &&
      a.isActive == b.isActive &&
      a.allowedPlanNames.toSet().length == b.allowedPlanNames.toSet().length &&
      a.allowedPlanNames.toSet().containsAll(b.allowedPlanNames);

  /// The set of classes [e] was saved with (its other time slots): the same
  /// group id, or — for classes saved before group ids — the same details.
  static List<ClassModel> _groupOf(ClassModel e, List<ClassModel> all) {
    final fresh = all.firstWhere((c) => c.id == e.id, orElse: () => e);
    final group = fresh.groupId != null
        ? all
            .where((c) =>
                c.groupId == fresh.groupId && c.occurrence == fresh.occurrence)
            .toList()
        : all
            .where((c) =>
                c.id == fresh.id || (c.groupId == null && _sameDetails(c, fresh)))
            .toList();
    if (!group.any((c) => c.id == fresh.id)) group.add(fresh);
    // Every time must be readable — saving removes classes the form no
    // longer lists, so it must never silently leave one out.
    final unreadable = group.any((c) =>
        _parseTimeOfDay(c.startTime) == null ||
        _parseDurationMinutes(c.duration) == null);
    return unreadable ? [fresh] : group;
  }

  /// Lays out the class's whole set the way it was entered: per day for a
  /// weekly class, otherwise the main time plus the other times.
  void _applyGroup(List<ClassModel> group) {
    final e = widget.existing!;
    _group = group;
    _groupId = group.map((c) => c.groupId).whereType<String>().firstOrNull;
    if (group.length < 2) return;
    final weekly = _occurrence == 'weekly';
    // Main coach: the one most times use (weekly), or this class's own.
    var main = e.coach;
    if (weekly) {
      final counts = <String, int>{};
      for (final c in group) {
        counts[c.coach] = (counts[c.coach] ?? 0) + 1;
      }
      main = counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    }
    _selectedCoach = main.isEmpty ? null : main;
    _Slot slotOf(ClassModel c) {
      final s = _parseTimeOfDay(c.startTime)!;
      return (
        start: s,
        end: _addMinutes(s, _parseDurationMinutes(c.duration)!),
        coach: c.coach == main ? null : c.coach,
        classId: c.id,
      );
    }

    int byStart(_Slot a, _Slot b) =>
        _toMinutes(a.start).compareTo(_toMinutes(b.start));
    if (weekly) {
      _perDayTimes = true;
      _daySlots.clear();
      final days = <String>{};
      for (final c in group) {
        for (final d in c.day.split(',').map((d) => d.trim())) {
          if (d.isEmpty) continue;
          days.add(d);
          _daySlots.putIfAbsent(d, () => []).add(slotOf(c));
        }
      }
      for (final l in _daySlots.values) {
        l.sort(byStart);
      }
      if (days.isNotEmpty) _selectedDays = days;
    } else {
      _extraSlots
        ..clear()
        ..addAll(group.where((c) => c.id != e.id).map(slotOf))
        ..sort(byStart);
    }
  }

  Future<void> _loadData() async {
    final existing = widget.existing;
    final loadGroup = existing != null && !_sessionOnly;
    try {
      final results = await Future.wait([
        ClassService.getFacilities(),
        ClassService.getClassTypes(),
        ClassService.getCoaches(),
        MembershipPlanService.getActivePlans(),
        if (loadGroup) ClassService.getClasses(),
      ]);
      if (!mounted) return;
      final facilities = results[0] as List<Map<String, dynamic>>;
      final types = results[1] as List<Map<String, dynamic>>;
      final coaches = results[2] as List<UserModel>;
      final plans = results[3] as List<MembershipPlanModel>;
      if (loadGroup) {
        final all = results[4] as List<ClassModel>;
        final group = _groupOf(existing, all);
        int mins(ClassModel c) {
          final t = _parseTimeOfDay(c.startTime);
          return t == null ? 24 * 60 : _toMinutes(t);
        }

        _applyGroup(group);
        // Older separate classes with the same name and coach, for reference.
        _siblings = all
            .where((c) =>
                _isSibling(c, existing) && !group.any((g) => g.id == c.id))
            .toList()
          ..sort((a, b) => mins(a).compareTo(mins(b)));
      }

      final typeImages = Map.fromEntries(
        types.map((t) => MapEntry(
            t['name']?.toString() ?? '', t['imageUrl']?.toString() ?? '')),
      );

      // Determine initial type
      final existingType = widget.existing?.type ?? '';
      String initialType;
      if (existingType.isNotEmpty &&
          types.any((t) => t['name'] == existingType)) {
        initialType = existingType;
      } else {
        initialType =
            types.isNotEmpty ? (types.first['name']?.toString() ?? '') : '';
      }

      setState(() {
        _facilities = facilities;
        _types = types;
        _coaches = coaches;
        _typeImages = typeImages;
        _type = initialType;
        _plans = plans;
        _loadingData = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingData = false);
    }
  }

  @override
  void dispose() {
    _mode.dispose();
    _startTime.dispose();
    _duration.dispose();
    _groupSize.dispose();
    _location.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final coachName = (_selectedCoach ?? '').trim();
    if (coachName.isEmpty && _mainCoachNeeded) {
      AppToast.error(
          context,
          _perDayMode
              ? 'Select a coach, or pick one next to every time'
              : 'Please select a coach');
      return;
    }
    final perDay = _perDayMode;
    if (perDay) {
      final days = _orderedSelectedDays;
      if (days.isEmpty) {
        AppToast.error(context, 'Select at least one day');
        return;
      }
      final missing =
          days.where((d) => (_daySlots[d] ?? const []).isEmpty).toList();
      if (missing.isNotEmpty) {
        AppToast.error(
            context, 'Add at least one time for ${missing.join(', ')}');
        return;
      }
    } else if (_startTimeOfDay == null || _endTimeOfDay == null) {
      AppToast.error(context, 'Please pick a start and end time');
      return;
    }

    // Build day value
    final String dayValue;
    if (_occurrence == 'weekly') {
      final sorted = _weekdayOrder.where(_selectedDays.contains).toList();
      if (sorted.isEmpty) {
        AppToast.error(context, 'Select at least one day');
        return;
      }
      dayValue = sorted.join(',');
    } else if (_occurrence == 'daily') {
      dayValue = 'Daily';
    } else {
      dayValue = '';
    }

    setState(() => _saving = true);

    // Resolve location from facility or manual field
    final fac = _selectedFacilityId != null
        ? _facilities.firstWhere((f) => f['id'] == _selectedFacilityId,
            orElse: () => {})
        : {};
    final locationLabel = fac.isNotEmpty
        ? (fac['name']?.toString() ?? _location.text.trim())
        : _location.text.trim();
    final detailLabel =
        fac.isNotEmpty ? (fac['address']?.toString() ?? '') : '';

    final specificDateStr = _specificDate != null
        ? '${_specificDate!.year}-'
            '${_specificDate!.month.toString().padLeft(2, '0')}-'
            '${_specificDate!.day.toString().padLeft(2, '0')}'
        : null;

    ClassModel buildClass(String startTime, String duration,
            {String? id, String? day, String? coach, String? groupId}) =>
        ClassModel(
          id: id,
          day: day ?? dayValue,
          mode: _mode.text.trim(),
          coach: coach ?? coachName,
          location: locationLabel,
          facilityId: _selectedFacilityId,
          groupSize: _groupSize.text.trim(),
          duration: duration,
          detailLocation: detailLabel,
          startTime: startTime,
          type: _type,
          image: _typeImages[_type] ?? '',
          description: _description.text.trim(),
          isActive: _isActive,
          occurrence: _occurrence,
          specificDate: specificDateStr,
          allowedPlanNames: _selectedPlanNames.toList(),
          groupId: groupId,
        );

    void stopSaving() {
      if (mounted) setState(() => _saving = false);
    }

    // Only this one date (from the Roster): the series stays as it is.
    if (_sessionOnly) {
      try {
        await ClassRescheduleService.editSession(
          cls: widget.existing!,
          date: widget.sessionDate!,
          edited: buildClass(_startTime.text.trim(), _duration.text.trim(),
              id: widget.existing!.id),
        );
        if (mounted) {
          Navigator.pop(context, true);
          AppToast.success(
              context, 'Updated ${_fmtSessionDate(widget.sessionDate!)} only');
        }
      } catch (err, st) {
        stopSaving();
        if (mounted) {
          reportError(context, err, st,
              userMessage: 'Could not save this class. Please try again.',
              reason: 'Class save failed');
        }
      }
      return;
    }

    // What the form says: one class per distinct time (and coach), on every
    // day that has it — e.g. 1–2pm on Monday and Tuesday is one class
    // running both days — so each session still books and fills on its own.
    final wants = <_Want>[];
    if (perDay) {
      final byKey = <String,
          ({
        TimeOfDay start,
        TimeOfDay end,
        String coach,
        List<String> days,
        List<String> fromIds
      })>{};
      for (final day in _orderedSelectedDays) {
        for (final slot in _daySlots[day]!) {
          final coach = _slotCoach(slot);
          // The same time with a different coach on another day stays separate.
          final key = '${_toMinutes(slot.start)}-${_toMinutes(slot.end)}'
              '-${coach.toLowerCase()}';
          final g = byKey.putIfAbsent(
              key,
              () => (
                    start: slot.start,
                    end: slot.end,
                    coach: coach,
                    days: <String>[],
                    fromIds: <String>[]
                  ));
          g.days.add(day);
          final id = slot.classId;
          if (id != null && !g.fromIds.contains(id)) g.fromIds.add(id);
        }
      }
      for (final g in byKey.values) {
        wants.add((
          start: g.start,
          end: g.end,
          coach: g.coach,
          day: g.days.join(','),
          fromIds: g.fromIds,
        ));
      }
    } else {
      wants.add((
        start: _startTimeOfDay!,
        end: _endTimeOfDay!,
        coach: coachName,
        day: dayValue,
        fromIds: [if (widget.existing?.id != null) widget.existing!.id!],
      ));
      for (final slot in _extraSlots) {
        wants.add((
          start: slot.start,
          end: slot.end,
          coach: _slotCoach(slot),
          day: dayValue,
          fromIds: [if (slot.classId != null) slot.classId!],
        ));
      }
    }
    wants.sort((a, b) => _toMinutes(a.start).compareTo(_toMinutes(b.start)));

    // The saved classes this form came from (editing): the whole set.
    final saved = <String, ClassModel>{
      for (final c in (_group.isNotEmpty
          ? _group
          : [if (widget.existing != null) widget.existing!]))
        if (c.id != null) c.id!: c,
    };
    // Each time keeps the saved class it came from — first one still at the
    // same start time, then any — so its bookings stay with it.
    final reuse = <int, ClassModel>{};
    final claimed = <String>{};
    for (final sameTimeOnly in [true, false]) {
      for (var i = 0; i < wants.length; i++) {
        if (reuse.containsKey(i)) continue;
        for (final id in wants[i].fromIds) {
          final old = saved[id];
          if (old == null || claimed.contains(id)) continue;
          if (sameTimeOnly &&
              old.startTime != _formatTimeOfDay(wants[i].start)) {
            continue;
          }
          reuse[i] = old;
          claimed.add(id);
          break;
        }
      }
    }
    final removed =
        saved.values.where((c) => !claimed.contains(c.id)).toList();
    final groupId = _groupId ?? ClassService.newId();
    Set<String> daysOf(String day) =>
        day.split(',').map((d) => d.trim()).where((d) => d.isNotEmpty).toSet();

    var created = 0;
    var bookingsMoved = 0;
    try {
      // A time that people have booked is never removed by a save.
      final blocked = <String>[];
      for (final c in removed) {
        final n = await ClassRescheduleService.upcomingBookingCount(c);
        if (n > 0) blocked.add('${_classLabel(c)} ($n booked)');
      }
      if (blocked.isNotEmpty) {
        stopSaving();
        if (mounted) {
          AppToast.error(
              context,
              'Cancel or reschedule these from the Roster before removing '
              'them: ${blocked.join(', ')}');
        }
        return;
      }

      // A booked time that changes moves its bookings to the new time.
      final moves = <int, int>{};
      for (final e in reuse.entries) {
        final old = e.value;
        final w = wants[e.key];
        if (old.startTime == _formatTimeOfDay(w.start) && old.day == w.day) {
          continue;
        }
        final n = await ClassRescheduleService.bookingsToMove(
            cls: old, newDays: daysOf(w.day), newStart: w.start);
        if (n > 0) moves[e.key] = n;
      }

      if (removed.isNotEmpty || moves.isNotEmpty) {
        if (!mounted) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Confirm changes'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final c in removed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('Remove ${_classLabel(c)} (no bookings)'),
                  ),
                for (final m in moves.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('${_classLabel(reuse[m.key]!)} → '
                        '${_dayShort(wants[m.key].day)}'
                        '${_formatTimeOfDay(wants[m.key].start)}: '
                        '${m.value} booking${m.value == 1 ? '' : 's'} move, '
                        'and those clients get a "Session Rescheduled" email'),
                  ),
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Go back')),
              ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Save')),
            ],
          ),
        );
        if (ok != true) {
          stopSaving();
          return;
        }
      }

      final existing = widget.existing;
      String? keptCoach;
      for (var i = 0; i < wants.length; i++) {
        final w = wants[i];
        final old = reuse[i];
        final model = buildClass(
          _formatTimeOfDay(w.start),
          _formatDurationMinutes(_minutesBetween(w.start, w.end)),
          id: old?.id,
          day: w.day,
          coach: w.coach,
          groupId: groupId,
        );
        if (old == null) {
          await ClassService.createClass(model);
          created++;
          continue;
        }
        if (moves.containsKey(i)) {
          final r = await ClassRescheduleService.rescheduleWholeClass(
              cls: old,
              newDays: daysOf(w.day),
              newStart: w.start,
              newEnd: w.end);
          bookingsMoved += r.bookingsMoved;
        }
        await ClassService.updateClass(old.id!, model);
        if (old.id == existing?.id) keptCoach = model.coach;
      }
      for (final c in removed) {
        await ClassService.deleteClass(c.id!);
      }

      final oldCoach = existing?.coach ?? '';
      if (oldCoach.isNotEmpty && keptCoach != null && keptCoach != oldCoach) {
        await Future.wait([
          NotificationService.showTrainerRemoved(_mode.text.trim()),
          NotificationService.showTrainerAssigned(
              _mode.text.trim(), 'all upcoming sessions'),
        ]);
      }

      if (mounted) {
        Navigator.pop(context, true);
        AppToast.success(
            context,
            saved.isNotEmpty
                ? [
                    'Class updated',
                    if (created > 0)
                      '$created new time${created == 1 ? '' : 's'} added',
                    if (removed.isNotEmpty)
                      '${removed.length} time${removed.length == 1 ? '' : 's'} removed',
                    if (bookingsMoved > 0)
                      '$bookingsMoved booking${bookingsMoved == 1 ? '' : 's'} moved',
                  ].join(' · ')
                : created == 1
                    ? 'Class created'
                    : '$created classes created (one per time slot)');
      }
    } catch (err, st) {
      stopSaving();
      if (mounted) {
        reportError(
          context,
          err,
          st,
          userMessage: 'Could not save this class. Please try again.',
          reason: 'Class save failed',
        );
      }
    }
  }

  /// "Mon, Wed · 6:00 PM (Brandon)" — for messages about one saved class.
  static String _classLabel(ClassModel c) =>
      '${c.occurrence == 'weekly' ? _dayShort(c.day) : ''}${c.startTime}'
      '${c.coach.isNotEmpty ? ' (${c.coach})' : ''}';

  /// "Monday,Wednesday" → "Mon, Wed · "; empty when there are no weekdays.
  static String _dayShort(String day) {
    final names = day
        .split(',')
        .map((d) => d.trim())
        .where((d) => d.isNotEmpty && d != 'Daily')
        .map((d) => d.length >= 3 ? d.substring(0, 3) : d)
        .toList();
    return names.isEmpty ? '' : '${names.join(', ')} · ';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.existing == null ? 'New Class' : 'Edit Class')),
      body: _loadingData
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : Form(
              key: _formKey,
              child: ListView(
                // Extra bottom inset so the final button never renders
                // under the system nav/gesture bar on edge-to-edge Android
                // — a plain ListView body isn't safe-area-aware by default.
                padding: EdgeInsets.fromLTRB(
                    16, 16, 16, 16 + MediaQuery.of(context).padding.bottom),
                children: [
                  if (_sessionOnly) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.event_note,
                              size: 18, color: AppColors.warning),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Editing only ${_fmtSessionDate(widget.sessionDate!)}. '
                              'Every other week of this class stays the same. '
                              "This session's bookings stay with it.",
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ] else if (widget.existing != null &&
                      widget.existing!.occurrence != 'once') ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline,
                              size: 18, color: AppColors.primary),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Changes here apply to every session of this '
                              'class. To change only one date, use '
                              'Reschedule / Cancel in the Roster.',
                              style: TextStyle(
                                  fontSize: 12, color: AppColors.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _field(_mode, 'Class Name', required: true),
                  const SizedBox(height: 12),
                  _field(_description, 'Description', maxLines: 3),
                  const SizedBox(height: 12),
                  _typeDropdown(),
                  const SizedBox(height: 12),
                  _planWhitelist(),
                  const SizedBox(height: 12),
                  _coachDropdown(),
                  const SizedBox(height: 12),
                  _facilityDropdown(),
                  const SizedBox(height: 12),
                  // Manual location — hidden if facility auto-fills it
                  if (_selectedFacilityId == null)
                    Column(children: [
                      _field(_location, 'Location (optional)'),
                      const SizedBox(height: 12),
                    ]),
                  if (_perDayMode)
                    const Row(children: [
                      Icon(Icons.info_outline,
                          size: 14, color: AppColors.textMuted),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                            'Times are set per day — see the days below.',
                            style: TextStyle(
                                fontSize: 12, color: AppColors.textMuted)),
                      ),
                    ])
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child: _timeField(
                                'Start Time', _startTimeOfDay, _pickStartTime)),
                        const SizedBox(width: 12),
                        Expanded(
                            child: _timeField(
                                'End Time', _endTimeOfDay, _pickEndTime)),
                      ],
                    ),
                  if (!_perDayMode && _durationMinutes != null) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      const Icon(Icons.schedule,
                          size: 14, color: AppColors.textMuted),
                      const SizedBox(width: 6),
                      Text(
                          'Duration: ${_formatDurationMinutes(_durationMinutes!)}',
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.textMuted)),
                    ]),
                  ],
                  if (!_sessionOnly && !_perDayMode) ...[
                    const SizedBox(height: 8),
                    _extraSlotsSection(),
                  ],
                  const SizedBox(height: 12),
                  _field(_groupSize, 'Capacity',
                      required: true, keyboardType: TextInputType.number),
                  const SizedBox(height: 16),
                  if (!_sessionOnly) ...[
                    const Text('Occurrence',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary)),
                    const SizedBox(height: 8),
                    _OccurrencePicker(
                      value: _occurrence,
                      onChanged: (v) => setState(() {
                        _occurrence = v;
                        if (v != 'once' && v != 'monthly') _specificDate = null;
                      }),
                    ),
                    const SizedBox(height: 12),
                    if (_occurrence == 'weekly')
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _WeekDayPicker(
                            selected: _selectedDays,
                            onChanged: (days) => setState(() {
                              _selectedDays = days;
                              // A newly ticked day starts with no times in
                              // per-day mode; the admin adds them.
                              if (_perDayTimes) {
                                for (final d in days) {
                                  _daySlots.putIfAbsent(d, () => []);
                                }
                              }
                            }),
                          ),
                          if (!_sessionOnly) ...[
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: _perDayTimes,
                              onChanged: _setPerDayTimes,
                              title: const Text(
                                  'Different times on different days',
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimary)),
                              subtitle: const Text(
                                  'e.g. Monday 1–2pm and 2–3pm, Tuesday 5–6pm and 9–10pm',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary)),
                            ),
                            if (_perDayTimes) _perDaySlotsSection(),
                          ],
                        ],
                      )
                    else if (_occurrence == 'daily')
                      const Row(children: [
                        Icon(Icons.info_outline,
                            size: 14, color: AppColors.textMuted),
                        SizedBox(width: 6),
                        Text('Runs every day',
                            style: TextStyle(
                                fontSize: 12, color: AppColors.textMuted)),
                      ])
                    else
                      _datePicker(),
                  ],
                  const SizedBox(height: 16),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _isActive,
                    onChanged: (v) => setState(() => _isActive = v),
                    activeThumbColor: const Color(0xFF00D4AA),
                    title: const Text('Active',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary)),
                    subtitle: const Text(
                        'Inactive classes are hidden from clients and trainers',
                        style: TextStyle(
                            fontSize: 12, color: AppColors.textSecondary)),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : Text(widget.existing == null
                            ? 'Create Class'
                            : 'Save Changes'),
                  ),
                ],
              ),
            ),
    );
  }

  // ── Sub-widgets ──────────────────────────────────────────────────────────

  /// One block per selected day: its sessions (tap ✕ to remove) and an
  /// "Add time" button.
  Widget _perDaySlotsSection() {
    final days = _orderedSelectedDays;
    if (days.isEmpty) {
      return const Text('Select the days above first.',
          style: TextStyle(fontSize: 12, color: AppColors.textMuted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final day in days)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(day,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary)),
                const SizedBox(height: 6),
                if ((_daySlots[day] ?? const []).isEmpty)
                  const Text('No times yet',
                      style: TextStyle(fontSize: 12, color: AppColors.error))
                else
                  Column(
                    children: [
                      for (final (i, slot) in _daySlots[day]!.indexed)
                        _slotRow(
                          slot,
                          onChanged: (u) =>
                              setState(() => _daySlots[day]![i] = u),
                          onDeleted: () =>
                              setState(() => _daySlots[day]!.removeAt(i)),
                        ),
                    ],
                  ),
                TextButton.icon(
                  onPressed: () => _addDaySlot(day),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add time'),
                ),
              ],
            ),
          ),
        const Text(
          'Pick a coach next to any time that has a different coach. Each time '
          'is created as its own class, so members book each one separately. '
          'The same time and coach on several days becomes one class running '
          'on those days.',
          style: TextStyle(fontSize: 11, color: AppColors.textMuted),
        ),
      ],
    );
  }

  Widget _extraSlotsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_siblings.isNotEmpty) ...[
          const Text(
            'Other times already set up for this class',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final c in _siblings)
                Chip(
                  avatar: const Icon(Icons.event_available, size: 16),
                  label: Text(
                      '${c.occurrence == 'weekly' ? '${c.day.split(',').map((d) => d.trim().length >= 3 ? d.trim().substring(0, 3) : d.trim()).join(', ')} · ' : ''}'
                      '${c.startTime}${c.duration.isNotEmpty ? ' (${c.duration})' : ''}'),
                ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Each is its own class — open it from the Classes list to change it.',
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
          const SizedBox(height: 8),
        ],
        if (_extraSlots.isNotEmpty) ...[
          const Text(
            'Also at',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 6),
          Column(
            children: [
              for (final (i, slot) in _extraSlots.indexed)
                _slotRow(
                  slot,
                  onChanged: (u) => setState(() => _extraSlots[i] = u),
                  onDeleted: () => setState(() => _extraSlots.removeAt(i)),
                ),
            ],
          ),
        ],
        TextButton.icon(
          onPressed: _startTimeOfDay == null ? null : _addExtraSlot,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add another time slot'),
        ),
        if (_extraSlots.isNotEmpty)
          const Text(
            'Pick a coach next to any time slot that has a different coach. '
            'Each time slot is created as its own class, so members book each '
            'one separately.',
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
      ],
    );
  }

  Widget _typeDropdown() {
    if (_types.isEmpty) {
      return TextFormField(
        enabled: false,
        decoration: InputDecoration(
          labelText: 'Type (add types in Class Types screen first)',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: _type.isNotEmpty ? _type : null,
      decoration: InputDecoration(
        labelText: 'Type',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      items: _types
          .map((t) => DropdownMenuItem(
                value: t['name']?.toString() ?? '',
                child: Text(t['name']?.toString() ?? ''),
              ))
          .toList(),
      onChanged: (v) => setState(() => _type = v ?? _type),
      validator: (v) => (v == null || v.isEmpty) ? 'Select a type' : null,
    );
  }

  /// Tristate reflecting whether none/some/all currently-loaded plans are
  /// selected — drives the "Select all" checkbox in [_planWhitelist].
  bool? get _selectAllPlansValue {
    if (_plans.isEmpty || _selectedPlanNames.isEmpty) return false;
    if (_plans.every((p) => _selectedPlanNames.contains(p.name))) return true;
    return null;
  }

  /// Which membership plans can book this class. Empty selection means
  /// unrestricted — any plan (or the admin-granted credit pool) works,
  /// same as every class behaves today.
  Widget _planWhitelist() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.divider),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Allowed Membership Plans',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary)),
          const SizedBox(height: 4),
          const Text(
              'Leave all unchecked to allow any plan (unrestricted, the default).',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
          if (_plans.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('No membership plans found.',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Checkbox(
                    tristate: true,
                    value: _selectAllPlansValue,
                    activeColor: AppColors.primary,
                    onChanged: (_) => setState(() {
                      final allSelected = _plans
                          .every((p) => _selectedPlanNames.contains(p.name));
                      _selectedPlanNames =
                          allSelected ? {} : _plans.map((p) => p.name).toSet();
                    }),
                  ),
                  const Text('Select all',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary)),
                ],
              ),
            ),
            SizedBox(
              height: 220,
              child: Scrollbar(
                thumbVisibility: true,
                child: ListView.builder(
                  itemCount: _plans.length,
                  itemBuilder: (_, i) {
                    final p = _plans[i];
                    return CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: _selectedPlanNames.contains(p.name),
                      activeColor: AppColors.primary,
                      title: Text(p.name,
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.textPrimary)),
                      onChanged: (checked) => setState(() {
                        if (checked == true) {
                          _selectedPlanNames.add(p.name);
                        } else {
                          _selectedPlanNames.remove(p.name);
                        }
                      }),
                    );
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _coachDropdown() {
    // Build items — include existing coach name if it's not in the list
    final names =
        _coaches.map((c) => c.name).where((n) => n.isNotEmpty).toList();
    if (_selectedCoach != null &&
        _selectedCoach!.isNotEmpty &&
        !names.contains(_selectedCoach)) {
      names.insert(0, _selectedCoach!);
    }
    if (names.isEmpty) {
      return TextFormField(
        enabled: false,
        decoration: InputDecoration(
          labelText: 'Coach (no trainers or admins found in Firestore)',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: (_selectedCoach != null && names.contains(_selectedCoach))
          ? _selectedCoach
          : null,
      decoration: InputDecoration(
        labelText: _mainCoachNeeded
            ? 'Coach'
            : 'Coach (optional — every time has its own coach)',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        prefixIcon: const Icon(Icons.person_outline,
            size: 18, color: AppColors.textMuted),
      ),
      items:
          names.map((n) => DropdownMenuItem(value: n, child: Text(n))).toList(),
      onChanged: (v) => setState(() => _selectedCoach = v),
      validator: (v) =>
          ((v == null || v.isEmpty) && _mainCoachNeeded) ? 'Select a coach' : null,
    );
  }

  Widget _facilityDropdown() {
    if (_facilities.isEmpty) {
      return TextFormField(
        enabled: false,
        decoration: InputDecoration(
          labelText: 'Facility (add in Facilities screen first)',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: _selectedFacilityId,
      decoration: InputDecoration(
        labelText: 'Facility (optional)',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      items: [
        const DropdownMenuItem(value: null, child: Text('— None —')),
        ..._facilities.map((f) => DropdownMenuItem(
              value: f['id']?.toString(),
              child: Text(f['name']?.toString() ?? ''),
            )),
      ],
      onChanged: (v) {
        setState(() => _selectedFacilityId = v);
        if (v == null) return;
        final fac =
            _facilities.firstWhere((f) => f['id'] == v, orElse: () => {});
        if (fac.isNotEmpty && _location.text.trim().isEmpty) {
          _location.text = fac['name']?.toString() ?? '';
        }
      },
    );
  }

  Widget _timeField(String label, TimeOfDay? value, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(
              color: value == null ? AppColors.error : AppColors.divider),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(children: [
          const Icon(Icons.access_time, size: 16, color: AppColors.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value == null ? '$label *' : _formatTimeOfDay(value),
              style: TextStyle(
                color:
                    value == null ? AppColors.textMuted : AppColors.textPrimary,
                fontSize: 14,
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _datePicker() {
    return GestureDetector(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: _specificDate ?? DateTime.now(),
          firstDate: DateTime(2020),
          lastDate: DateTime(2030),
        );
        if (picked != null) setState(() => _specificDate = picked);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(
              color:
                  _specificDate == null ? AppColors.error : AppColors.divider),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(children: [
          const Icon(Icons.calendar_today_outlined,
              size: 16, color: AppColors.textMuted),
          const SizedBox(width: 10),
          Text(
            _specificDate == null
                ? (_occurrence == 'once'
                    ? 'Pick the class date *'
                    : 'Pick reference date *')
                : '${_specificDate!.day}/${_specificDate!.month}/${_specificDate!.year}',
            style: TextStyle(
              color: _specificDate == null
                  ? AppColors.textMuted
                  : AppColors.textPrimary,
              fontSize: 14,
            ),
          ),
        ]),
      ),
    );
  }

  Widget _field(
    TextEditingController ctrl,
    String label, {
    bool required = false,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: ctrl,
      keyboardType: keyboardType,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      validator: required
          ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null
          : null,
    );
  }
}

// ── Week-day multi-selector ───────────────────────────────────────────────────

class _WeekDayPicker extends StatelessWidget {
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  const _WeekDayPicker({required this.selected, required this.onChanged});

  static const _full = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _abbr = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Repeat on',
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary)),
        const SizedBox(height: 8),
        Row(
          children: List.generate(7, (i) {
            final day = _full[i];
            final lbl = _abbr[i];
            final sel = selected.contains(day);
            return Expanded(
              child: GestureDetector(
                onTap: () {
                  final next = Set<String>.from(selected);
                  if (sel) {
                    if (next.length > 1) next.remove(day);
                  } else {
                    next.add(day);
                  }
                  onChanged(next);
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 4),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: sel ? AppColors.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: sel ? AppColors.primary : AppColors.divider,
                      width: sel ? 1.5 : 1,
                    ),
                  ),
                  child: Text(lbl,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: sel ? Colors.white : AppColors.textSecondary,
                      )),
                ),
              ),
            );
          }),
        ),
        if (selected.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('Select at least one day',
                style: TextStyle(fontSize: 11, color: AppColors.error)),
          ),
      ],
    );
  }
}

// ── Occurrence picker ─────────────────────────────────────────────────────────

class _OccurrencePicker extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const _OccurrencePicker({required this.value, required this.onChanged});

  static const _options = [
    ('weekly', Icons.repeat, 'Weekly'),
    ('daily', Icons.repeat_one, 'Daily'),
    ('monthly', Icons.calendar_view_month, 'Monthly'),
    ('once', Icons.looks_one_outlined, 'Once'),
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: _options.map((opt) {
        final (key, icon, label) = opt;
        final selected = value == key;
        return Expanded(
          child: GestureDetector(
            onTap: () => onChanged(key),
            child: Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.primary.withValues(alpha: 0.12)
                    : AppColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected
                      ? AppColors.primary.withValues(alpha: 0.5)
                      : AppColors.divider,
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon,
                      size: 18,
                      color:
                          selected ? AppColors.primary : AppColors.textMuted),
                  const SizedBox(height: 4),
                  Text(label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w400,
                        color: selected
                            ? AppColors.primary
                            : AppColors.textSecondary,
                      )),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
