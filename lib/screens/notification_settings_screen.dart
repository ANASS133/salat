import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../models/notification_settings.dart';
import '../models/prayer_times.dart';
import '../services/salat_api_service.dart';
import '../services/salat_local_store.dart';
import '../services/salat_notification_service.dart';

/// Configures Adhan notifications, audio alerts, and 5/10/15-minute reminders.
class NotificationSettingsScreen extends StatefulWidget {
  /// Creates a [NotificationSettingsScreen].
  const NotificationSettingsScreen({
    super.key,
    required this.apiService,
    required this.store,
    required this.notificationService,
    this.clock,
  });

  /// API & offline calendar service used to source upcoming prayer times.
  final SalatApiService apiService;

  /// Local persistence store for saving preferences.
  final SalatLocalStore store;

  /// Native notification bridge.
  final SalatNotificationService notificationService;

  /// Optional clock provider for deterministic scheduling.
  final DateTime Function()? clock;

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  static const List<(String, String)> _prayerRows = [
    ('Fajr', 'الفجر'),
    ('Dhuhr', "Dhuhr / Jumu'ah · الظهر"),
    ('Asr', 'العصر'),
    ('Maghrib', 'المغرب'),
    ('Isha', 'العشاء'),
  ];

  NotificationSettings _settings = const NotificationSettings();
  bool _isLoading = true;
  bool _isSyncing = false;
  int _scheduledCount = 0;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final raw =
        await widget.store.readString(SalatLocalStore.notificationSettingsKey);
    var loaded = const NotificationSettings();
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          loaded = NotificationSettings.fromJson(decoded);
        }
      } on FormatException {
        // Keep defaults.
      }
    }
    if (!mounted) return;
    setState(() {
      _settings = loaded;
      _isLoading = false;
    });
    if (loaded.enabled) {
      await _rescheduleAlarms(loaded, requestPerm: false);
    }
  }

  Future<void> _updateSettings(
    NotificationSettings next, {
    bool requestPerm = false,
  }) async {
    setState(() {
      _settings = next;
    });
    await widget.store.writeString(
      SalatLocalStore.notificationSettingsKey,
      jsonEncode(next.toJson()),
    );
    await _rescheduleAlarms(next, requestPerm: requestPerm);
  }

  Future<void> _rescheduleAlarms(
    NotificationSettings settings, {
    required bool requestPerm,
  }) async {
    setState(() {
      _isSyncing = true;
    });

    if (!settings.enabled) {
      await widget.notificationService.cancelAll();
      if (!mounted) return;
      setState(() {
        _scheduledCount = 0;
        _isSyncing = false;
      });
      return;
    }

    if (requestPerm) {
      await widget.notificationService.requestPermission();
    }

    final now = _now();
    final days = <PrayerTimesDay>[];
    try {
      final currentMonth = await widget.apiService.fetchMonthlyCalendar(
        year: now.year,
        month: now.month,
      );
      days.addAll(currentMonth);

      final weekAhead = now.add(const Duration(days: 7));
      if (weekAhead.month != now.month || weekAhead.year != now.year) {
        final nextMonth = await widget.apiService.fetchMonthlyCalendar(
          year: weekAhead.year,
          month: weekAhead.month,
        );
        days.addAll(nextMonth);
      }
    } catch (_) {
      // Fallback to today if monthly fetch is offline without cache.
      try {
        final today = await widget.apiService.fetchPrayerTimes(date: now);
        days.add(today);
      } catch (_) {}
    }

    final planned = settings.buildUpcomingAlarms(days, now);
    final nativeCount = await widget.notificationService.scheduleAlarms(planned);
    if (!mounted) return;
    setState(() {
      _scheduledCount = nativeCount > 0 ? nativeCount : planned.length;
      _isSyncing = false;
    });
  }

  Future<void> _sendTest() async {
    await widget.notificationService.requestPermission();
    final sent = await widget.notificationService
        .sendTestNotification(adhanAudio: _settings.adhanAudio);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sent
              ? 'Test Adhan notification sent.'
              : 'Native notifications are available on Android and iOS devices.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Adhan & Reminders'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Card(
                          elevation: 0,
                          color: colorScheme.surfaceContainerLow,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(color: colorScheme.outlineVariant),
                          ),
                          child: Column(
                            children: [
                              SwitchListTile(
                                value: _settings.enabled,
                                onChanged: (value) => _updateSettings(
                                  _settings.copyWith(enabled: value),
                                  requestPerm: value,
                                ),
                                secondary: Icon(
                                  _settings.enabled
                                      ? Icons.notifications_active
                                      : Icons.notifications_off_outlined,
                                  color: colorScheme.primary,
                                ),
                                title: const Text(
                                  'Enable Adhan Notifications',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text(
                                  _settings.enabled
                                      ? '$_scheduledCount alarms planned for the next 7 days'
                                      : 'Turn on to schedule daily prayer alerts.',
                                ),
                              ),
                              const Divider(height: 1),
                              SwitchListTile(
                                value: _settings.adhanAudio,
                                onChanged: _settings.enabled
                                    ? (value) => _updateSettings(
                                          _settings.copyWith(adhanAudio: value),
                                        )
                                    : null,
                                secondary: const Icon(Icons.volume_up_outlined),
                                title: const Text('Adhan Chime Audio'),
                                subtitle: const Text(
                                  'Play bundled chime sound at prayer times.',
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Card(
                          elevation: 0,
                          color: colorScheme.surfaceContainerLow,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(color: colorScheme.outlineVariant),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Pre-Prayer Reminder',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Receive an early reminder before each Adhan.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: NotificationSettings.reminderChoices
                                      .map((minutes) {
                                    final selected =
                                        _settings.reminderMinutesBefore ==
                                            minutes;
                                    final label = minutes == 0
                                        ? 'Off'
                                        : '$minutes min before';
                                    return ChoiceChip(
                                      label: Text(label),
                                      selected: selected,
                                      onSelected: _settings.enabled
                                          ? (_) => _updateSettings(
                                                _settings.copyWith(
                                                  reminderMinutesBefore:
                                                      minutes,
                                                ),
                                              )
                                          : null,
                                    );
                                  }).toList(),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Card(
                          elevation: 0,
                          color: colorScheme.surfaceContainerLow,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(color: colorScheme.outlineVariant),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 16, 16, 6),
                                child: Text(
                                  'Prayers',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              ..._prayerRows.map((row) {
                                final key = row.$1;
                                final subtitle = row.$2;
                                final isOn = _settings.isPrayerEnabled(key);
                                return SwitchListTile(
                                  value: isOn,
                                  title: Text(key),
                                  subtitle: Text(subtitle),
                                  onChanged: _settings.enabled
                                      ? (value) {
                                          final updatedMap =
                                              Map<String, bool>.from(
                                            _settings.enabledPrayers,
                                          )..[key] = value;
                                          _updateSettings(
                                            _settings.copyWith(
                                              enabledPrayers: updatedMap,
                                            ),
                                          );
                                        }
                                      : null,
                                );
                              }),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (_isSyncing)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: LinearProgressIndicator(minHeight: 2),
                          ),
                        FilledButton.tonalIcon(
                          onPressed: _sendTest,
                          icon: const Icon(Icons.notifications_outlined),
                          label: const Text('Send Test Notification'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
