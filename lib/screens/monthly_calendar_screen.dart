import 'package:material_ui/material_ui.dart';

import '../models/prayer_times.dart';
import '../services/salat_api_service.dart';

/// Displays an entire offline-cached month of Settat prayer timings.
class MonthlyCalendarScreen extends StatefulWidget {
  /// Creates a [MonthlyCalendarScreen].
  const MonthlyCalendarScreen({
    super.key,
    required this.service,
    required this.initialMonth,
    this.clock,
    this.onSelectDate,
  });

  /// API & offline-cache service.
  final SalatApiService service;

  /// Initial calendar month to display.
  final DateTime initialMonth;

  /// Optional clock provider for highlighting today.
  final DateTime Function()? clock;

  /// Optional callback invoked when the user taps a day row.
  final ValueChanged<DateTime>? onSelectDate;

  @override
  State<MonthlyCalendarScreen> createState() => _MonthlyCalendarScreenState();
}

class _MonthlyCalendarScreenState extends State<MonthlyCalendarScreen> {
  static const Color _emeraldMid = Color(0xFF146C43);
  static const Color _goldAccent = Color(0xFFD4AF37);

  late int _year;
  late int _month;
  List<PrayerTimesDay> _days = const [];
  bool _isLoading = true;
  bool _isCachedOffline = false;
  String? _errorMessage;

  DateTime _today() {
    final now = (widget.clock ?? DateTime.now)();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void initState() {
    super.initState();
    _year = widget.initialMonth.year;
    _month = widget.initialMonth.month;
    _loadMonth();
  }

  Future<void> _loadMonth({bool forceRefresh = false}) async {
    final targetYear = _year;
    final targetMonth = _month;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final hadCache = await widget.service.hasCachedMonth(targetYear, targetMonth);

    try {
      final result = await widget.service.fetchMonthlyCalendar(
        year: targetYear,
        month: targetMonth,
        forceRefresh: forceRefresh,
      );
      final cachedNow =
          await widget.service.hasCachedMonth(targetYear, targetMonth);
      if (!mounted || targetYear != _year || targetMonth != _month) return;
      setState(() {
        _days = result;
        _isCachedOffline = cachedNow || hadCache;
        _isLoading = false;
      });
    } on SalatApiException catch (error) {
      if (!mounted || targetYear != _year || targetMonth != _month) return;
      setState(() {
        _errorMessage = error.message;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || targetYear != _year || targetMonth != _month) return;
      setState(() {
        _errorMessage = 'Failed to load monthly schedule: $error';
        _isLoading = false;
      });
    }
  }

  void _shiftMonth(int delta) {
    final shifted = DateTime(_year, _month + delta, 1);
    setState(() {
      _year = shifted.year;
      _month = shifted.month;
      _days = const [];
    });
    _loadMonth();
  }

  String _monthTitle() {
    const names = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${names[_month - 1]} $_year';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final today = _today();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Monthly Calendar'),
        actions: [
          IconButton(
            onPressed:
                _isLoading ? null : () => _loadMonth(forceRefresh: true),
            tooltip: 'Refresh month',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Card(
                  elevation: 0,
                  color: colorScheme.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => _shiftMonth(-1),
                          tooltip: 'Previous month',
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                _monthTitle(),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _isCachedOffline
                                    ? 'Settat · Saved Offline'
                                    : 'Settat · Method 21',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: _isCachedOffline
                                      ? _emeraldMid
                                      : colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => _shiftMonth(1),
                          tooltip: 'Next month',
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_days.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 58,
                        child: Text(
                          'Day',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                      Expanded(child: _HeaderCell('Fajr')),
                      Expanded(child: _HeaderCell('Dhuhr')),
                      Expanded(child: _HeaderCell('Asr')),
                      Expanded(child: _HeaderCell('Maghrib')),
                      Expanded(child: _HeaderCell('Isha')),
                    ],
                  ),
                ),
              Expanded(
                child: _buildBody(theme, colorScheme, today),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    ThemeData theme,
    ColorScheme colorScheme,
    DateTime today,
  ) {
    if (_isLoading && _days.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorMessage != null && _days.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 36, color: colorScheme.error),
              const SizedBox(height: 12),
              Text(_errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _loadMonth(forceRefresh: true),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      itemCount: _days.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final day = _days[index];
        final isToday = day.date == today;
        final isFriday = day.isFriday;
        final fajr = day.prayers.firstWhere((p) => p.key == 'Fajr').time;
        final dhuhr = day.prayers.firstWhere((p) => p.key == 'Dhuhr').time;
        final asr = day.prayers.firstWhere((p) => p.key == 'Asr').time;
        final maghrib = day.prayers.firstWhere((p) => p.key == 'Maghrib').time;
        final isha = day.prayers.firstWhere((p) => p.key == 'Isha').time;

        final hijriShort = day.hijriLabel.split(' ').take(2).join(' ');

        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            widget.onSelectDate?.call(day.date);
            Navigator.of(context).pop();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: isToday
                  ? colorScheme.primaryContainer.withValues(alpha: 0.55)
                  : isFriday
                      ? _goldAccent.withValues(alpha: 0.12)
                      : colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isToday
                    ? _emeraldMid
                    : isFriday
                        ? _goldAccent.withValues(alpha: 0.7)
                        : colorScheme.outlineVariant,
                width: isToday ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 58,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${day.date.day.toString().padLeft(2, '0')} ${isFriday ? 'Fri' : _weekdayShort(day.date.weekday)}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: isFriday ? _emeraldMid : null,
                        ),
                      ),
                      if (hijriShort.isNotEmpty)
                        Text(
                          hijriShort,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(child: _TimeCell(fajr)),
                Expanded(
                  child: _TimeCell(
                    dhuhr,
                    highlight: isFriday,
                  ),
                ),
                Expanded(child: _TimeCell(asr)),
                Expanded(child: _TimeCell(maghrib)),
                Expanded(child: _TimeCell(isha)),
              ],
            ),
          ),
        );
      },
    );
  }

  String _weekdayShort(int weekday) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return names[weekday - 1];
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
    );
  }
}

class _TimeCell extends StatelessWidget {
  const _TimeCell(this.time, {this.highlight = false});

  final String time;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Text(
      time,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 12,
        fontWeight: highlight ? FontWeight.bold : FontWeight.w500,
        color: highlight ? const Color(0xFF146C43) : null,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
