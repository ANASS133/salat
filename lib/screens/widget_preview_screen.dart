import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/prayer_times.dart';
import '../models/widget_customization.dart';
import '../services/salat_widget_bridge.dart';

/// Studio screen displaying live interactive previews of all home screen and
/// lock screen widget styles, plus Ramadan mode, customization, and pinning.
class WidgetPreviewScreen extends StatefulWidget {
  /// Creates a [WidgetPreviewScreen].
  const WidgetPreviewScreen({
    super.key,
    required this.prayerTimes,
    required this.ramadanMode,
    required this.onRamadanModeChanged,
    required this.customization,
    required this.onCustomizationChanged,
    required this.bridge,
    this.clock,
  });

  /// Prayer schedule to render in the widget previews.
  final PrayerTimesDay prayerTimes;

  /// Initial Ramadan / Fasting Mode state.
  final bool ramadanMode;

  /// Callback invoked when the user toggles Ramadan / Fasting Mode.
  final ValueChanged<bool> onRamadanModeChanged;

  /// Initial visual & language customization.
  final WidgetCustomization customization;

  /// Callback invoked when the user changes theme, opacity, or language.
  final ValueChanged<WidgetCustomization> onCustomizationChanged;

  /// Bridge used to sync and pin native home screen widgets.
  final SalatWidgetBridge bridge;

  /// Optional clock function for deterministic testing.
  final DateTime Function()? clock;

  @override
  State<WidgetPreviewScreen> createState() => _WidgetPreviewScreenState();
}

class _WidgetPreviewScreenState extends State<WidgetPreviewScreen> {
  static const Color _goldAccent = Color(0xFFD4AF37);

  late bool _ramadanMode;
  late WidgetCustomization _customization;
  late DateTime _now;
  Timer? _ticker;

  DateTime _currentTime() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _ramadanMode = widget.ramadanMode;
    _customization = widget.customization;
    _now = _currentTime();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _now = _currentTime();
      });
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _toggleRamadanMode(bool value) async {
    setState(() {
      _ramadanMode = value;
    });
    widget.onRamadanModeChanged(value);
    await widget.bridge.setRamadanMode(value);
    await widget.bridge.syncPrayerTimes(
      widget.prayerTimes,
      ramadanMode: value,
      customization: _customization,
    );
  }

  Future<void> _updateCustomization(WidgetCustomization next) async {
    setState(() {
      _customization = next;
    });
    widget.onCustomizationChanged(next);
    await widget.bridge.saveCustomization(next);
    await widget.bridge.syncPrayerTimes(
      widget.prayerTimes,
      ramadanMode: _ramadanMode,
      customization: next,
    );
  }

  Future<void> _syncNow() async {
    final synced = await widget.bridge.syncPrayerTimes(
      widget.prayerTimes,
      ramadanMode: _ramadanMode,
      customization: _customization,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          synced
              ? 'Home screen widgets synced for ${widget.prayerTimes.city}.'
              : 'Preview updated (native widget sync is available on Android/iOS).',
        ),
      ),
    );
  }

  Future<void> _pinWidget(SalatWidgetSize size, String label) async {
    final pinned = await widget.bridge.requestPinWidget(size);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          pinned
              ? '$label pin request sent to your launcher.'
              : 'Launcher pinning is available on supported Android devices.',
        ),
      ),
    );
  }

  String _formatShortRemaining(Duration duration, bool arabic) {
    final totalMinutes = duration.inMinutes;
    if (totalMinutes < 1) return arabic ? 'الآن' : 'Now';
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    if (arabic) {
      if (hours > 0) {
        return 'بعد $hoursس ${minutes.toString().padLeft(2, '0')}د';
      }
      return 'بعد $minutesد';
    }
    if (hours > 0) {
      return 'in ${hours}h ${minutes.toString().padLeft(2, '0')}m';
    }
    return 'in ${minutes}m';
  }

  String _formatClockRemaining(Duration duration) {
    final hours = duration.inHours.toString().padLeft(2, '0');
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = widget.prayerTimes;
    final palette = _WidgetPalette.fromCustomization(_customization);
    final isArabic = _customization.language == SalatWidgetLanguage.ar;

    final nextInfo = data.nextPrayerAt(_now);
    final prayerProgress = data.progressAt(_now);
    final fastingInfo = data.fastingFocusAt(_now);

    final activeTitle = _ramadanMode
        ? (isArabic ? fastingInfo.arabicTitle : fastingInfo.title)
        : data.displayNameFor(nextInfo.prayer, arabic: isArabic);
    final activeSub = _ramadanMode
        ? (isArabic ? fastingInfo.title : fastingInfo.arabicTitle)
        : data.displayNameFor(nextInfo.prayer, arabic: !isArabic);
    final activeTime =
        _ramadanMode ? fastingInfo.timeLabel : nextInfo.prayer.time;
    final activeRemaining = _ramadanMode
        ? fastingInfo.remainingFrom(_now)
        : nextInfo.remainingFrom(_now);
    final activeProgress =
        _ramadanMode ? fastingInfo.progress : prayerProgress;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Home Screen Widgets'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildControlsCard(theme),
                  const SizedBox(height: 16),
                  _buildSectionHeader(
                    theme,
                    title: '1. Small Widget (2×2) — Next Prayer Countdown',
                    subtitle: 'At-a-glance countdown & prayer interval bar.',
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Directionality(
                      textDirection:
                          isArabic ? TextDirection.rtl : TextDirection.ltr,
                      child: _buildSmallWidgetPreview(
                        palette: palette,
                        isArabic: isArabic,
                        cityLabel: isArabic ? 'سطات' : data.city,
                        title: activeTitle,
                        subLabel: activeSub,
                        time: activeTime,
                        remaining:
                            _formatShortRemaining(activeRemaining, isArabic),
                        progress: activeProgress,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.center,
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          _pinWidget(SalatWidgetSize.small, 'Small Widget'),
                      icon: const Icon(Icons.add_to_home_screen),
                      label: const Text('Pin Small Widget'),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _buildSectionHeader(
                    theme,
                    title: '2. Medium Widget (4×2) — Daily Prayer Strip',
                    subtitle:
                        'All 5 obligatory prayers with active & passed styling.',
                  ),
                  const SizedBox(height: 8),
                  Directionality(
                    textDirection:
                        isArabic ? TextDirection.rtl : TextDirection.ltr,
                    child: _buildMediumWidgetPreview(
                      palette: palette,
                      isArabic: isArabic,
                      data: data,
                      nextInfo: nextInfo,
                      fastingInfo: fastingInfo,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.center,
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          _pinWidget(SalatWidgetSize.medium, 'Medium Widget'),
                      icon: const Icon(Icons.add_to_home_screen),
                      label: const Text('Pin Medium Widget'),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _buildSectionHeader(
                    theme,
                    title: '3. Large Widget (4×4) — Full Schedule + Sunnah Times',
                    subtitle:
                        'All 6 daily timings plus Imsak & Midnight footer.',
                  ),
                  const SizedBox(height: 8),
                  Directionality(
                    textDirection:
                        isArabic ? TextDirection.rtl : TextDirection.ltr,
                    child: _buildLargeWidgetPreview(
                      palette: palette,
                      isArabic: isArabic,
                      data: data,
                      nextInfo: nextInfo,
                      fastingInfo: fastingInfo,
                      progress: activeProgress,
                      countdown: _formatClockRemaining(activeRemaining),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.center,
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          _pinWidget(SalatWidgetSize.large, 'Large Widget'),
                      icon: const Icon(Icons.add_to_home_screen),
                      label: const Text('Pin Large Widget'),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _buildSectionHeader(
                    theme,
                    title: '4. Lock Screen / Accessory Widgets',
                    subtitle:
                        'Inline status pill and circular prayer-interval gauge.',
                  ),
                  const SizedBox(height: 8),
                  _buildLockScreenPreviews(
                    shortLabel: _ramadanMode
                        ? (fastingInfo.phase == FastingPhase.fasting
                            ? (isArabic ? 'الإفطار' : 'Iftar')
                            : (isArabic ? 'الإمساك' : 'Imsak'))
                        : data.displayNameFor(
                            nextInfo.prayer,
                            arabic: isArabic,
                          ),
                    time: activeTime,
                    remainingShort:
                        _formatShortRemaining(activeRemaining, isArabic),
                    progress: activeProgress,
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlsCard(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final opacityPercent = (_customization.clampedOpacity * 100).round();

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            value: _ramadanMode,
            onChanged: _toggleRamadanMode,
            secondary: Icon(
              _ramadanMode ? Icons.bedtime : Icons.bedtime_outlined,
              color: _ramadanMode ? _goldAccent : colorScheme.primary,
            ),
            title: const Text(
              'Ramadan / Fasting Mode',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Focuses widgets on Suhoor (Imsak) and Iftar (Maghrib) countdowns.',
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Widget Theme',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: SalatWidgetTheme.values.map((widgetTheme) {
                    return ChoiceChip(
                      label: Text(widgetTheme.label),
                      selected: _customization.theme == widgetTheme,
                      onSelected: (_) => _updateCustomization(
                        _customization.copyWith(theme: widgetTheme),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Transparency',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '$opacityPercent%',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: _customization.clampedOpacity,
                  min: 0.4,
                  max: 1.0,
                  divisions: 6,
                  label: '$opacityPercent%',
                  onChanged: (value) => _updateCustomization(
                    _customization.copyWith(opacity: value),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Widget Language',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: SalatWidgetLanguage.values.map((lang) {
                    return ChoiceChip(
                      label: Text(lang.label),
                      selected: _customization.language == lang,
                      onSelected: (_) => _updateCustomization(
                        _customization.copyWith(language: lang),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: _syncNow,
                    icon: const Icon(Icons.sync),
                    label: const Text('Sync Home Widgets Now'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(
    ThemeData theme, {
    required String title,
    required String subtitle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildSmallWidgetPreview({
    required _WidgetPalette palette,
    required bool isArabic,
    required String cityLabel,
    required String title,
    required String subLabel,
    required String time,
    required String remaining,
    required double progress,
  }) {
    return Container(
      width: 196,
      height: 196,
      padding: const EdgeInsets.all(16),
      decoration: palette.cardDecoration(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.location_on, size: 13, color: palette.accentText),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  cityLabel,
                  style: TextStyle(
                    color: palette.secondaryText,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_ramadanMode)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: palette.pillHighlightBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: palette.accentText),
                  ),
                  child: Text(
                    isArabic ? 'صيام' : 'Fasting',
                    style: TextStyle(
                      color: palette.accentText,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const Spacer(),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: palette.primaryText,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            subLabel,
            style: TextStyle(color: palette.secondaryText, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                time,
                style: TextStyle(
                  color: palette.accentText,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  remaining,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.secondaryText,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: palette.progressTrack,
              valueColor: AlwaysStoppedAnimation<Color>(palette.accentText),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMediumWidgetPreview({
    required _WidgetPalette palette,
    required bool isArabic,
    required PrayerTimesDay data,
    required NextPrayerInfo nextInfo,
    required FastingFocusInfo fastingInfo,
  }) {
    final obligatory = data.prayers.where((p) => p.isObligatory).toList();
    final cityText = isArabic ? 'سطات' : data.city;
    final hijriText = isArabic ? data.hijriArabicLabel : data.hijriLabel;
    final focusName = _ramadanMode
        ? (isArabic ? fastingInfo.arabicTitle : fastingInfo.title)
        : data.displayNameFor(nextInfo.prayer, arabic: isArabic);
    final rem = _ramadanMode
        ? fastingInfo.remainingFrom(_now)
        : nextInfo.remainingFrom(_now);
    final pillText = '$focusName · ${_formatShortRemaining(rem, isArabic)}';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: palette.cardDecoration(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.location_on, size: 14, color: palette.accentText),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '$cityText · $hijriText',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.primaryText,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.pillHighlightBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.accentText),
                ),
                child: Text(
                  pillText,
                  style: TextStyle(
                    color: palette.accentText,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: obligatory.map((entry) {
              final isNext =
                  !nextInfo.isTomorrow && nextInfo.prayer.key == entry.key;
              final isPassed =
                  !isNext && entry.dateTimeOn(data.date).isBefore(_now);

              return Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: isNext
                        ? palette.pillHighlightBg
                        : isPassed
                            ? palette.pillDimBg
                            : palette.pillNormalBg,
                    borderRadius: BorderRadius.circular(10),
                    border:
                        isNext ? Border.all(color: palette.accentText) : null,
                  ),
                  child: Column(
                    children: [
                      Text(
                        data.displayNameFor(entry, arabic: isArabic),
                        style: TextStyle(
                          color: isNext
                              ? palette.accentText
                              : isPassed
                                  ? palette.mutedText
                                  : palette.secondaryText,
                          fontSize: 11,
                          fontWeight:
                              isNext ? FontWeight.bold : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        entry.time,
                        style: TextStyle(
                          color: isPassed
                              ? palette.mutedText
                              : palette.primaryText,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildLargeWidgetPreview({
    required _WidgetPalette palette,
    required bool isArabic,
    required PrayerTimesDay data,
    required NextPrayerInfo nextInfo,
    required FastingFocusInfo fastingInfo,
    required double progress,
    required String countdown,
  }) {
    final locationLabel =
        isArabic ? 'سطات، المغرب' : '${data.city}, ${data.country}';
    final dateLabel = isArabic
        ? '${data.gregorianLabel} · ${data.hijriArabicLabel}'
        : '${data.gregorianLabel} · ${data.hijriLabel}';
    final nextTitle = _ramadanMode
        ? (isArabic ? fastingInfo.arabicTitle : fastingInfo.title)
        : data.displayNameFor(nextInfo.prayer, arabic: isArabic);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: palette.cardDecoration(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      locationLabel,
                      style: TextStyle(
                        color: palette.primaryText,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      dateLabel,
                      style: TextStyle(
                        color: palette.secondaryText,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    nextTitle,
                    style: TextStyle(
                      color: palette.accentText,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    countdown,
                    style: TextStyle(
                      color: palette.primaryText,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: palette.progressTrack,
              valueColor: AlwaysStoppedAnimation<Color>(palette.accentText),
            ),
          ),
          const SizedBox(height: 10),
          ...data.prayers.map((entry) {
            final isNext =
                !nextInfo.isTomorrow && nextInfo.prayer.key == entry.key;
            final primaryName = data.displayNameFor(entry, arabic: isArabic);
            final secondaryName =
                data.displayNameFor(entry, arabic: !isArabic);
            return Container(
              margin: const EdgeInsets.only(bottom: 5),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: isNext
                    ? palette.pillHighlightBg
                    : palette.pillNormalBg,
                borderRadius: BorderRadius.circular(10),
                border: isNext ? Border.all(color: palette.accentText) : null,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      primaryName,
                      style: TextStyle(
                        color: isNext
                            ? palette.accentText
                            : entry.isObligatory
                                ? palette.primaryText
                                : palette.secondaryText,
                        fontWeight:
                            isNext ? FontWeight.bold : FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Text(
                    secondaryName,
                    style: TextStyle(
                      color: palette.secondaryText,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    entry.time,
                    style: TextStyle(
                      color: isNext ? palette.accentText : palette.primaryText,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isArabic
                    ? 'الإمساك: ${data.imsak}'
                    : 'Imsak: ${data.imsak}',
                style: TextStyle(
                  color:
                      _ramadanMode ? palette.accentText : palette.secondaryText,
                  fontSize: 12,
                  fontWeight: _ramadanMode ? FontWeight.bold : FontWeight.w500,
                ),
              ),
              Text(
                isArabic
                    ? 'منتصف الليل: ${data.midnight}'
                    : 'Midnight: ${data.midnight}',
                style: TextStyle(color: palette.secondaryText, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLockScreenPreviews({
    required String shortLabel,
    required String time,
    required String remainingShort,
    required double progress,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A2226), Color(0xFF0E1418)],
        ),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'INLINE ACCESSORY',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 10,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.mosque_outlined,
                        size: 14,
                        color: _goldAccent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '$shortLabel · $time ($remainingShort)',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Column(
            children: [
              const Text(
                'CIRCULAR',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 10,
                  letterSpacing: 0.9,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: 66,
                height: 66,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 66,
                      height: 66,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 5,
                        backgroundColor: Colors.white12,
                        valueColor:
                            const AlwaysStoppedAnimation<Color>(_goldAccent),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.wb_twilight,
                          size: 14,
                          color: _goldAccent,
                        ),
                        Text(
                          time,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WidgetPalette {
  const _WidgetPalette({
    required this.gradientColors,
    required this.borderColor,
    required this.primaryText,
    required this.secondaryText,
    required this.mutedText,
    required this.accentText,
    required this.pillNormalBg,
    required this.pillDimBg,
    required this.pillHighlightBg,
    required this.progressTrack,
  });

  final List<Color> gradientColors;
  final Color borderColor;
  final Color primaryText;
  final Color secondaryText;
  final Color mutedText;
  final Color accentText;
  final Color pillNormalBg;
  final Color pillDimBg;
  final Color pillHighlightBg;
  final Color progressTrack;

  BoxDecoration cardDecoration({required double radius}) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: gradientColors,
      ),
      border: Border.all(color: borderColor, width: 1.2),
    );
  }

  factory _WidgetPalette.fromCustomization(WidgetCustomization custom) {
    final alpha = custom.clampedOpacity;
    switch (custom.theme) {
      case SalatWidgetTheme.emerald:
        return _WidgetPalette(
          gradientColors: [
            const Color(0xFF0B3D2E).withValues(alpha: alpha),
            const Color(0xFF146C43).withValues(alpha: alpha),
          ],
          borderColor: const Color(0xFFD4AF37).withValues(alpha: 0.6),
          primaryText: Colors.white,
          secondaryText: Colors.white70,
          mutedText: Colors.white54,
          accentText: const Color(0xFFD4AF37),
          pillNormalBg: Colors.white.withValues(alpha: 0.12),
          pillDimBg: Colors.white.withValues(alpha: 0.06),
          pillHighlightBg: const Color(0xFFD4AF37).withValues(alpha: 0.24),
          progressTrack: Colors.white24,
        );
      case SalatWidgetTheme.black:
        return _WidgetPalette(
          gradientColors: [
            const Color(0xFF0C0D10).withValues(alpha: alpha),
            const Color(0xFF1C2026).withValues(alpha: alpha),
          ],
          borderColor: const Color(0xFFD4AF37).withValues(alpha: 0.55),
          primaryText: Colors.white,
          secondaryText: Colors.white70,
          mutedText: Colors.white54,
          accentText: const Color(0xFFD4AF37),
          pillNormalBg: Colors.white.withValues(alpha: 0.1),
          pillDimBg: Colors.white.withValues(alpha: 0.05),
          pillHighlightBg: const Color(0xFFD4AF37).withValues(alpha: 0.22),
          progressTrack: Colors.white24,
        );
      case SalatWidgetTheme.white:
        return _WidgetPalette(
          gradientColors: [
            const Color(0xFFFFFFFF).withValues(alpha: alpha),
            const Color(0xFFF3EFE6).withValues(alpha: alpha),
          ],
          borderColor: const Color(0xFF0F5132).withValues(alpha: 0.35),
          primaryText: const Color(0xFF102A1E),
          secondaryText: const Color(0xFF3E5A4C),
          mutedText: const Color(0xFF7B8E84),
          accentText: const Color(0xFF0F5132),
          pillNormalBg: const Color(0xFF0F5132).withValues(alpha: 0.08),
          pillDimBg: const Color(0xFF0F5132).withValues(alpha: 0.04),
          pillHighlightBg: const Color(0xFF0F5132).withValues(alpha: 0.16),
          progressTrack: const Color(0xFF0F5132).withValues(alpha: 0.15),
        );
      case SalatWidgetTheme.gold:
        return _WidgetPalette(
          gradientColors: [
            const Color(0xFFF5D77F).withValues(alpha: alpha),
            const Color(0xFFD4AF37).withValues(alpha: alpha),
          ],
          borderColor: const Color(0xFF4A3806).withValues(alpha: 0.4),
          primaryText: const Color(0xFF231902),
          secondaryText: const Color(0xFF4A3806),
          mutedText: const Color(0xFF735D1E),
          accentText: const Color(0xFF0B3D2E),
          pillNormalBg: const Color(0xFF231902).withValues(alpha: 0.09),
          pillDimBg: const Color(0xFF231902).withValues(alpha: 0.04),
          pillHighlightBg: const Color(0xFF0B3D2E).withValues(alpha: 0.16),
          progressTrack: const Color(0xFF231902).withValues(alpha: 0.18),
        );
    }
  }
}
