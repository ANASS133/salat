import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../data/islamic_reminders.dart';
import '../models/notification_settings.dart';
import '../models/prayer_times.dart';
import '../models/prayer_tracker.dart';
import '../models/widget_customization.dart';
import '../services/compass_service.dart';
import '../services/salat_api_service.dart';
import '../services/salat_local_store.dart';
import '../services/salat_notification_service.dart';
import '../services/salat_widget_bridge.dart';
import 'monthly_calendar_screen.dart';
import 'notification_settings_screen.dart';
import 'qibla_compass_screen.dart';
import 'widget_preview_screen.dart';

/// Home screen displaying daily Settat, Morocco prayer times and live countdown.
class SalatHomeScreen extends StatefulWidget {
  /// Creates a [SalatHomeScreen].
  const SalatHomeScreen({
    super.key,
    this.service,
    this.store,
    this.notificationService,
    this.compassService,
    this.widgetBridge,
    this.clock,
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  /// Optional injected API service (used in tests).
  final SalatApiService? service;

  /// Optional injected local store (used in tests).
  final SalatLocalStore? store;

  /// Optional injected notification service (used in tests).
  final SalatNotificationService? notificationService;

  /// Optional injected compass service (used in tests).
  final CompassService? compassService;

  /// Optional injected home widget bridge (used in tests).
  final SalatWidgetBridge? widgetBridge;

  /// Optional clock provider returning the current local [DateTime].
  final DateTime Function()? clock;

  /// Optional callback to toggle light/dark theme mode.
  final VoidCallback? onToggleTheme;

  /// Whether dark theme is currently active.
  final bool isDarkMode;

  @override
  State<SalatHomeScreen> createState() => _SalatHomeScreenState();
}

class _SalatHomeScreenState extends State<SalatHomeScreen> {
  static const Color _emeraldDark = Color(0xFF0B3D2E);
  static const Color _emeraldMid = Color(0xFF146C43);
  static const Color _goldAccent = Color(0xFFD4AF37);

  late final SalatLocalStore _store;
  late final SalatApiService _service;
  late final bool _ownsService;
  late final SalatNotificationService _notificationService;
  late final SalatWidgetBridge _widgetBridge;
  late DateTime _selectedDate;
  late DateTime _now;
  Timer? _ticker;

  PrayerTimesDay? _prayerTimes;
  PrayerTracker _tracker = PrayerTracker();
  WidgetCustomization _widgetCustomization = const WidgetCustomization();
  bool _isLoading = true;
  bool _ramadanMode = false;
  int _reminderOffset = 0;
  String? _errorMessage;

  DateTime _currentTime() => (widget.clock ?? DateTime.now)();

  DateTime _normalizeDate(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  bool get _isViewingToday => _selectedDate == _normalizeDate(_now);

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? SalatLocalStore(inMemoryOnly: widget.service != null);
    _ownsService = widget.service == null;
    _service = widget.service ?? SalatApiService(store: _store);
    _notificationService =
        widget.notificationService ?? const SalatNotificationService();
    _widgetBridge =
        widget.widgetBridge ?? SalatWidgetBridge(store: _store);
    _now = _currentTime();
    _selectedDate = _normalizeDate(_now);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _now = _currentTime();
      });
    });
    _restorePreferences();
    _loadPrayerTimes();
  }

  Future<void> _restorePreferences() async {
    final enabled = await _widgetBridge.loadRamadanMode();
    final customization = await _widgetBridge.loadCustomization();
    final trackingRaw =
        await _store.readString(SalatLocalStore.prayerTrackingKey);
    var loadedTracker = PrayerTracker();
    if (trackingRaw != null && trackingRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(trackingRaw);
        if (decoded is Map<String, dynamic>) {
          loadedTracker = PrayerTracker.fromJson(decoded);
        }
      } on FormatException {
        // Keep empty tracker.
      }
    }

    if (!mounted) return;
    setState(() {
      _ramadanMode = enabled;
      _widgetCustomization = customization;
      _tracker = loadedTracker;
    });
    final currentData = _prayerTimes;
    if (currentData != null && _isViewingToday) {
      unawaited(
        _widgetBridge.syncPrayerTimes(
          currentData,
          ramadanMode: enabled,
          customization: customization,
        ),
      );
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    if (_ownsService) {
      _service.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPrayerTimes({bool forceRefresh = false}) async {
    final requestedDate = _selectedDate;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await _service.fetchPrayerTimes(
        date: requestedDate,
        forceRefresh: forceRefresh,
      );
      if (!mounted || requestedDate != _selectedDate) return;
      setState(() {
        _prayerTimes = result;
        _isLoading = false;
      });
      if (_isViewingToday) {
        unawaited(
          _widgetBridge.syncPrayerTimes(
            result,
            ramadanMode: _ramadanMode,
            customization: _widgetCustomization,
          ),
        );
        unawaited(_prefetchMonthAndSchedule(result.date));
      }
    } on SalatApiException catch (error) {
      if (!mounted || requestedDate != _selectedDate) return;
      setState(() {
        _errorMessage = error.message;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || requestedDate != _selectedDate) return;
      setState(() {
        _errorMessage = 'Failed to load prayer times: $error';
        _isLoading = false;
      });
    }
  }

  void _selectDate(DateTime date) {
    final normalized = _normalizeDate(date);
    if (normalized == _selectedDate) return;
    setState(() {
      _selectedDate = normalized;
      _prayerTimes = null;
    });
    _loadPrayerTimes();
  }

  void _changeDay(int delta) {
    _selectDate(_selectedDate.add(Duration(days: delta)));
  }

  void _goToToday() {
    _selectDate(_currentTime());
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      _selectDate(picked);
    }
  }

  Future<void> _prefetchMonthAndSchedule(DateTime date) async {
    try {
      final monthDays = await _service.fetchMonthlyCalendar(
        year: date.year,
        month: date.month,
      );
      final rawNotif = await _store.readString(
        SalatLocalStore.notificationSettingsKey,
      );
      if (rawNotif == null || rawNotif.isEmpty) return;
      final decoded = jsonDecode(rawNotif);
      if (decoded is! Map<String, dynamic>) return;
      final settings = NotificationSettings.fromJson(decoded);
      if (!settings.enabled) return;

      final alarms = settings.buildUpcomingAlarms(monthDays, _currentTime());
      await _notificationService.scheduleAlarms(alarms);
    } catch (_) {
      // Background offline prefetch & scheduling should fail silently.
    }
  }

  Future<void> _togglePrayerCompletion(DateTime date, String prayerKey) async {
    final nextTracker = _tracker.toggle(date, prayerKey);
    setState(() {
      _tracker = nextTracker;
    });
    await _store.writeString(
      SalatLocalStore.prayerTrackingKey,
      jsonEncode(nextTracker.toJson()),
    );
  }

  Future<void> _toggleRamadanMode([bool? nextValue]) async {
    final enabled = nextValue ?? !_ramadanMode;
    setState(() {
      _ramadanMode = enabled;
    });
    await _widgetBridge.setRamadanMode(enabled);
    final currentData = _prayerTimes;
    if (currentData != null && _isViewingToday) {
      await _widgetBridge.syncPrayerTimes(
        currentData,
        ramadanMode: enabled,
        customization: _widgetCustomization,
      );
    }
  }

  void _openWidgetStudio() {
    final data = _prayerTimes;
    if (data == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WidgetPreviewScreen(
          prayerTimes: data,
          ramadanMode: _ramadanMode,
          customization: _widgetCustomization,
          bridge: _widgetBridge,
          clock: widget.clock,
          onRamadanModeChanged: (enabled) {
            if (!mounted) return;
            setState(() {
              _ramadanMode = enabled;
            });
          },
          onCustomizationChanged: (next) {
            if (!mounted) return;
            setState(() {
              _widgetCustomization = next;
            });
          },
        ),
      ),
    );
  }

  void _openMonthlyCalendar() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MonthlyCalendarScreen(
          service: _service,
          initialMonth: _selectedDate,
          clock: widget.clock,
          onSelectDate: _selectDate,
        ),
      ),
    );
  }

  void _openQiblaCompass() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QiblaCompassScreen(
          compassService: widget.compassService,
        ),
      ),
    );
  }

  void _openNotificationSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationSettingsScreen(
          apiService: _service,
          store: _store,
          notificationService: _notificationService,
          clock: widget.clock,
        ),
      ),
    );
  }

  String _formatCountdown(Duration duration) {
    final hours = duration.inHours.toString().padLeft(2, '0');
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  String _formatShortDate(DateTime date) {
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
      'Dec',
    ];
    final dd = date.day.toString().padLeft(2, '0');
    return '$dd ${months[date.month - 1]} ${date.year}';
  }

  IconData _iconForPrayer(String key) {
    switch (key) {
      case 'Fajr':
        return Icons.wb_twilight;
      case 'Sunrise':
        return Icons.wb_sunny_outlined;
      case 'Dhuhr':
        return Icons.light_mode;
      case 'Asr':
        return Icons.wb_sunny;
      case 'Maghrib':
        return Icons.nights_stay_outlined;
      case 'Isha':
        return Icons.dark_mode;
      default:
        return Icons.access_time;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = _prayerTimes;
    final nextInfo =
        (_isViewingToday && data != null) ? data.nextPrayerAt(_now) : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Salat · Settat',
          overflow: TextOverflow.ellipsis,
        ),
        centerTitle: false,
        actions: [
          IconButton(
            onPressed: _openMonthlyCalendar,
            tooltip: 'Monthly calendar',
            icon: const Icon(Icons.calendar_month_outlined),
          ),
          IconButton(
            onPressed: _openQiblaCompass,
            tooltip: 'Qibla compass',
            icon: const Icon(Icons.explore_outlined),
          ),
          IconButton(
            onPressed: _openNotificationSettings,
            tooltip: 'Adhan notifications',
            icon: const Icon(Icons.notifications_outlined),
          ),
          IconButton(
            onPressed: data == null ? null : _openWidgetStudio,
            tooltip: 'Home screen widgets',
            icon: const Icon(Icons.widgets_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: 'More options',
            onSelected: (value) {
              switch (value) {
                case 'ramadan':
                  _toggleRamadanMode();
                case 'theme':
                  widget.onToggleTheme?.call();
                case 'refresh':
                  if (!_isLoading) {
                    _loadPrayerTimes(forceRefresh: true);
                  }
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'ramadan',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    _ramadanMode ? Icons.bedtime : Icons.bedtime_outlined,
                    color: _ramadanMode ? _goldAccent : null,
                  ),
                  title: Text(
                    _ramadanMode ? 'Disable Ramadan Mode' : 'Ramadan Mode',
                  ),
                ),
              ),
              if (widget.onToggleTheme != null)
                PopupMenuItem<String>(
                  value: 'theme',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      widget.isDarkMode
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                    ),
                    title: Text(
                      widget.isDarkMode ? 'Light Theme' : 'Dark Theme',
                    ),
                  ),
                ),
              const PopupMenuItem<String>(
                value: 'refresh',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.refresh),
                  title: Text('Refresh'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadPrayerTimes(forceRefresh: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeroCard(theme, data, nextInfo),
                    const SizedBox(height: 12),
                    _buildDateNavigator(theme, data),
                    const SizedBox(height: 12),
                    if (_isLoading && data == null)
                      _buildLoadingState(theme)
                    else if (_errorMessage != null && data == null)
                      _buildErrorCard(theme, _errorMessage!)
                    else if (data != null) ...[
                      if (_isLoading)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: LinearProgressIndicator(minHeight: 2),
                        ),
                      if (_errorMessage != null) ...[
                        _buildErrorCard(theme, _errorMessage!),
                        const SizedBox(height: 12),
                      ],
                      _buildTrackingSummaryCard(theme, data),
                      const SizedBox(height: 12),
                      _buildPrayerList(theme, data, nextInfo),
                      const SizedBox(height: 12),
                      _buildFooterCard(theme, data),
                      const SizedBox(height: 12),
                      _buildDailyReminderCard(theme),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroCard(
    ThemeData theme,
    PrayerTimesDay? data,
    NextPrayerInfo? nextInfo,
  ) {
    final gregorianText =
        data?.gregorianLabel ?? _formatShortDate(_selectedDate);
    final hijriText = data?.hijriLabel ?? '';
    final hijriArabicText = data?.hijriArabicLabel ?? '';

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_emeraldDark, _emeraldMid],
        ),
        border: Border.all(
          color: _goldAccent.withValues(alpha: 0.45),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: _emeraldDark.withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _HeroBadge(
                icon: Icons.location_on,
                label: 'Settat, Morocco',
                accentColor: _goldAccent,
              ),
              _HeroBadge(
                icon: Icons.mosque_outlined,
                label: 'Morocco · Habous',
                accentColor: Colors.white70,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            gregorianText,
            style: theme.textTheme.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (hijriText.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  hijriText,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: _goldAccent,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (hijriArabicText.isNotEmpty)
                  Text(
                    hijriArabicText,
                    textDirection: TextDirection.rtl,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white70,
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          const Divider(color: Colors.white24, height: 1),
          const SizedBox(height: 16),
          if (_isViewingToday && nextInfo != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nextInfo.isTomorrow
                            ? 'NEXT PRAYER · TOMORROW'
                            : 'NEXT PRAYER',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: _goldAccent,
                          letterSpacing: 1.1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            data!.displayNameFor(nextInfo.prayer),
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            data.displayNameFor(nextInfo.prayer, arabic: true),
                            textDirection: TextDirection.rtl,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Adhan at ${nextInfo.prayer.time}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'STARTS IN',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white70,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatCountdown(nextInfo.remainingFrom(_now)),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: _goldAccent,
                        fontWeight: FontWeight.bold,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (data.isFriday) ...[
              const SizedBox(height: 14),
              _buildFridayBanner(theme),
            ],
            if (_ramadanMode) ...[
              const SizedBox(height: 14),
              _buildRamadanBanner(theme, data.fastingFocusAt(_now)),
            ],
          ] else if (!_isViewingToday)
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Schedule for $gregorianText',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                ActionChip(
                  onPressed: _goToToday,
                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                  side: BorderSide(color: _goldAccent.withValues(alpha: 0.7)),
                  label: const Text(
                    'Back to Today',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            )
          else
            Text(
              'Fetching Settat prayer schedule...',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Colors.white70,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFridayBanner(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _goldAccent.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          const Icon(Icons.mosque, size: 18, color: _goldAccent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Jumu'ah Mubarak · جمعة مباركة",
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: _goldAccent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  "Read Surah Al-Kahf and arrive early for Jumu'ah prayer.",
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRamadanBanner(ThemeData theme, FastingFocusInfo focus) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _goldAccent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _goldAccent.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.bedtime, size: 16, color: _goldAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${focus.title} · ${focus.timeLabel}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                _formatCountdown(focus.remainingFrom(_now)),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: _goldAccent,
                  fontWeight: FontWeight.bold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            focus.arabicTitle,
            textDirection: TextDirection.rtl,
            style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: focus.progress,
              minHeight: 4,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation<Color>(_goldAccent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateNavigator(ThemeData theme, PrayerTimesDay? data) {
    final colorScheme = theme.colorScheme;
    final dateLabel = data?.gregorianLabel ?? _formatShortDate(_selectedDate);

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          children: [
            IconButton(
              onPressed: () => _changeDay(-1),
              tooltip: 'Previous day',
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          dateLabel,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (!_isViewingToday)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ActionChip(
                  onPressed: _goToToday,
                  label: const Text('Today'),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            IconButton(
              onPressed: () => _changeDay(1),
              tooltip: 'Next day',
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState(ThemeData theme) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        child: Column(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              'Loading Settat prayer times...',
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard(ThemeData theme, String message) {
    final colorScheme = theme.colorScheme;
    return Card(
      elevation: 0,
      color: colorScheme.errorContainer.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.error.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(Icons.error_outline, color: colorScheme.error, size: 36),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => _loadPrayerTimes(forceRefresh: true),
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTrackingSummaryCard(ThemeData theme, PrayerTimesDay data) {
    final colorScheme = theme.colorScheme;
    final completed = _tracker.completedCount(data.date);
    final streak = _tracker.currentStreak(_normalizeDate(_now));

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.task_alt,
                  size: 18,
                  color: completed == 5 ? _emeraldMid : colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Daily Prayers · $completed / 5 completed',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (streak > 0)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: _goldAccent.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${streak}d streak',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: completed / 5,
                minHeight: 5,
                backgroundColor: colorScheme.surfaceContainerHighest,
                valueColor: const AlwaysStoppedAnimation<Color>(_emeraldMid),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrayerList(
    ThemeData theme,
    PrayerTimesDay data,
    NextPrayerInfo? nextInfo,
  ) {
    final colorScheme = theme.colorScheme;

    return Column(
      children: data.prayers.map((entry) {
        final isNext = _isViewingToday &&
            nextInfo != null &&
            !nextInfo.isTomorrow &&
            nextInfo.prayer.key == entry.key;
        final isCurrent = _isViewingToday &&
            nextInfo?.currentPrayer?.key == entry.key &&
            !isNext;
        final isPassed = _isViewingToday &&
            !isNext &&
            !isCurrent &&
            entry.dateTimeOn(data.date).isBefore(_now);
        final isCompleted =
            entry.isObligatory && _tracker.isCompleted(data.date, entry.key);
        final displayName = data.displayNameFor(entry);
        final arabicName = data.displayNameFor(entry, arabic: true);

        final Color cardColor;
        final BorderSide borderSide;
        if (isNext) {
          cardColor = colorScheme.primaryContainer.withValues(
            alpha: widget.isDarkMode ? 0.35 : 0.55,
          );
          borderSide = const BorderSide(color: _goldAccent, width: 1.6);
        } else if (isCurrent) {
          cardColor = colorScheme.secondaryContainer.withValues(
            alpha: widget.isDarkMode ? 0.3 : 0.45,
          );
          borderSide = BorderSide(
            color: colorScheme.primary.withValues(alpha: 0.45),
            width: 1,
          );
        } else if (!entry.isObligatory) {
          cardColor = colorScheme.surfaceContainerLowest;
          borderSide = BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.6),
          );
        } else {
          cardColor = colorScheme.surfaceContainerLow;
          borderSide = BorderSide(color: colorScheme.outlineVariant);
        }

        final opacity = isPassed && !isCompleted ? 0.6 : 1.0;

        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Opacity(
            opacity: opacity,
            child: Card(
              elevation: isNext ? 1 : 0,
              margin: EdgeInsets.zero,
              color: cardColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: borderSide,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isNext
                            ? _emeraldMid.withValues(alpha: 0.16)
                            : colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        _iconForPrayer(entry.key),
                        size: 20,
                        color: isNext
                            ? colorScheme.primary
                            : !entry.isObligatory
                                ? colorScheme.onSurfaceVariant
                                : colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                displayName,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: isNext || isCurrent
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: !entry.isObligatory
                                      ? colorScheme.onSurfaceVariant
                                      : colorScheme.onSurface,
                                ),
                              ),
                              if (isNext) ...[
                                const SizedBox(width: 8),
                                _StatusPill(
                                  label: 'Next',
                                  backgroundColor: _emeraldMid,
                                  foregroundColor: Colors.white,
                                ),
                              ] else if (isCurrent) ...[
                                const SizedBox(width: 8),
                                _StatusPill(
                                  label: 'Now',
                                  backgroundColor:
                                      colorScheme.primary.withValues(alpha: 0.14),
                                  foregroundColor: colorScheme.primary,
                                ),
                              ] else if (!entry.isObligatory) ...[
                                const SizedBox(width: 8),
                                _StatusPill(
                                  label: 'Shuruq',
                                  backgroundColor:
                                      colorScheme.surfaceContainerHighest,
                                  foregroundColor:
                                      colorScheme.onSurfaceVariant,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            arabicName,
                            textDirection: TextDirection.rtl,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      entry.time,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight:
                            isNext ? FontWeight.bold : FontWeight.w600,
                        color: isNext
                            ? colorScheme.primary
                            : !entry.isObligatory
                                ? colorScheme.onSurfaceVariant
                                : colorScheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (entry.isObligatory) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        onPressed: () =>
                            _togglePrayerCompletion(data.date, entry.key),
                        tooltip: 'Mark $displayName completed',
                        icon: Icon(
                          isCompleted
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: isCompleted
                              ? _emeraldMid
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildFooterCard(ThemeData theme, PrayerTimesDay data) {
    final colorScheme = theme.colorScheme;
    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _FooterMetric(
                    label: 'Imsak',
                    value: data.imsak,
                    highlight: _ramadanMode,
                  ),
                ),
                Expanded(
                  child: _FooterMetric(
                    label: 'Midnight',
                    value: data.midnight,
                  ),
                ),
                Expanded(
                  child: _FooterMetric(
                    label: 'Timezone',
                    value: data.timezone,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(color: colorScheme.outlineVariant, height: 1),
            const SizedBox(height: 10),
            Text(
              'Source: AlAdhan API · Method ${SalatApiService.moroccoMethodId} (${data.methodName})',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDailyReminderCard(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final reminder =
        IslamicReminders.forDate(_selectedDate, offset: _reminderOffset);

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _StatusPill(
                  label: reminder.kind.label,
                  backgroundColor: _emeraldMid.withValues(alpha: 0.14),
                  foregroundColor: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Daily Islamic Reminder',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _reminderOffset++;
                    });
                  },
                  icon: const Icon(Icons.auto_awesome, size: 16),
                  label: const Text('Next'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              reminder.arabic,
              textDirection: TextDirection.rtl,
              style: theme.textTheme.titleMedium?.copyWith(
                height: 1.6,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '"${reminder.translation}"',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              reminder.source,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroBadge extends StatelessWidget {
  const _HeroBadge({
    required this.icon,
    required this.label,
    required this.accentColor,
  });

  final IconData icon;
  final String label;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accentColor),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foregroundColor,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _FooterMetric extends StatelessWidget {
  const _FooterMetric({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: highlight
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
            fontWeight: highlight ? FontWeight.w700 : null,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: highlight ? theme.colorScheme.primary : null,
            fontWeight: highlight ? FontWeight.bold : FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
