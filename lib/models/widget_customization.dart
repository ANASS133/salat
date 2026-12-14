/// Available visual color themes for home screen widgets.
enum SalatWidgetTheme {
  /// Deep Moroccan emerald with warm gold highlights.
  emerald('Emerald'),

  /// Pure obsidian dark theme with gold highlights.
  black('Black'),

  /// Crisp light ivory/white theme with emerald accents.
  white('White'),

  /// Warm brushed gold theme with deep ink text.
  gold('Gold');

  const SalatWidgetTheme(this.label);

  /// Human-readable display label.
  final String label;
}

/// Supported display languages inside home screen widgets.
enum SalatWidgetLanguage {
  /// English prayer and countdown labels.
  en('English'),

  /// Arabic prayer and countdown labels (RTL).
  ar('العربية');

  const SalatWidgetLanguage(this.label);

  /// Human-readable display label.
  final String label;
}

/// User-selected visual and localization preferences for home screen widgets.
class WidgetCustomization {
  /// Creates a [WidgetCustomization].
  const WidgetCustomization({
    this.theme = SalatWidgetTheme.emerald,
    this.opacity = 1.0,
    this.language = SalatWidgetLanguage.en,
  });

  /// Color theme applied to widget cards.
  final SalatWidgetTheme theme;

  /// Background opacity clamped between `0.4` and `1.0`.
  final double opacity;

  /// Display language inside widgets.
  final SalatWidgetLanguage language;

  /// Clamps [opacity] to the supported `0.4..1.0` range.
  double get clampedOpacity => opacity.clamp(0.4, 1.0);

  /// Returns a copy with overridden fields.
  WidgetCustomization copyWith({
    SalatWidgetTheme? theme,
    double? opacity,
    SalatWidgetLanguage? language,
  }) {
    return WidgetCustomization(
      theme: theme ?? this.theme,
      opacity: (opacity ?? this.opacity).clamp(0.4, 1.0),
      language: language ?? this.language,
    );
  }

  /// Serializes preferences to a JSON map.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'theme': theme.name,
      'opacity': clampedOpacity,
      'language': language.name,
    };
  }

  /// Deserializes preferences from a JSON map.
  factory WidgetCustomization.fromJson(Map<String, dynamic> json) {
    final themeName = json['theme']?.toString();
    final langName = json['language']?.toString();
    final rawOpacity = json['opacity'];

    final theme = SalatWidgetTheme.values.firstWhere(
      (t) => t.name == themeName,
      orElse: () => SalatWidgetTheme.emerald,
    );
    final language = SalatWidgetLanguage.values.firstWhere(
      (l) => l.name == langName,
      orElse: () => SalatWidgetLanguage.en,
    );
    final parsedOpacity = rawOpacity is num ? rawOpacity.toDouble() : 1.0;

    return WidgetCustomization(
      theme: theme,
      opacity: parsedOpacity.clamp(0.4, 1.0),
      language: language,
    );
  }
}
