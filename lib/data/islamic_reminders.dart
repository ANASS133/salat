/// Category of an Islamic daily reminder.
enum ReminderKind {
  /// A verse from the Noble Quran.
  quran('Quran'),

  /// An authentic narration from the Prophet (peace be upon him).
  hadith('Hadith');

  const ReminderKind(this.label);

  /// Human-readable display badge label.
  final String label;
}

/// An offline Quranic verse or authentic Hadith reminder.
class IslamicReminder {
  /// Creates an [IslamicReminder].
  const IslamicReminder({
    required this.kind,
    required this.arabic,
    required this.translation,
    required this.source,
  });

  /// Quran or Hadith classification.
  final ReminderKind kind;

  /// Original Arabic text.
  final String arabic;

  /// Clear English translation.
  final String translation;

  /// Citation (Surah/Ayah or Hadith collection).
  final String source;
}

/// Curated offline collection of daily Quranic verses and authentic Hadiths.
class IslamicReminders {
  const IslamicReminders._();

  /// All curated reminders.
  static const List<IslamicReminder> all = [
    IslamicReminder(
      kind: ReminderKind.quran,
      arabic: 'إِنَّ الصَّلَاةَ كَانَتْ عَلَى الْمُؤْمِنِينَ كِتَابًا مَّوْقُوتًا',
      translation:
          'Indeed, prayer has been decreed upon the believers a decree of specified times.',
      source: 'Surah An-Nisa (4:103)',
    ),
    IslamicReminder(
      kind: ReminderKind.quran,
      arabic: 'حَافِظُوا عَلَى الصَّلَوَاتِ وَالصَّلَاةِ الْوُسْطَىٰ وَقُومُوا لِلَّهِ قَانِتِينَ',
      translation:
          'Maintain with care the [obligatory] prayers and [in particular] the middle prayer and stand before Allah, devoutly obedient.',
      source: 'Surah Al-Baqarah (2:238)',
    ),
    IslamicReminder(
      kind: ReminderKind.hadith,
      arabic: 'أَحَبُّ الأَعْمَالِ إِلَى اللَّهِ الصَّلاَةُ عَلَى وَقْتِهَا',
      translation:
          'The most beloved deed to Allah is the prayer offered on time.',
      source: 'Sahih al-Bukhari 527',
    ),
    IslamicReminder(
      kind: ReminderKind.quran,
      arabic: 'أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ',
      translation:
          'Unquestionably, by the remembrance of Allah hearts are assured.',
      source: 'Surah Ar-Ra\'d (13:28)',
    ),
    IslamicReminder(
      kind: ReminderKind.hadith,
      arabic: 'مَنْ صَلَّى الْبَرْدَيْنِ دَخَلَ الْجَنَّةَ',
      translation:
          'Whoever prays the two cool prayers (Fajr and Asr) will enter Paradise.',
      source: 'Sahih al-Bukhari 574',
    ),
    IslamicReminder(
      kind: ReminderKind.quran,
      arabic: 'وَاسْتَعِينُوا بِالصَّبْرِ وَالصَّلَاةِ ۚ وَإِنَّهَا لَكَبِيرَةٌ إِلَّا عَلَى الْخَاشِعِينَ',
      translation:
          'And seek help through patience and prayer, and indeed, it is difficult except for the humbly submissive.',
      source: 'Surah Al-Baqarah (2:45)',
    ),
    IslamicReminder(
      kind: ReminderKind.hadith,
      arabic: 'أَقْرَبُ مَا يَكُونُ الْعَبْدُ مِنْ رَبِّهِ وَهُوَ سَاجِدٌ فَأَكْثِرُوا الدُّعَاءَ',
      translation:
          'The closest a servant comes to his Lord is when he is prostrating, so make abundant supplication.',
      source: 'Sahih Muslim 482',
    ),
    IslamicReminder(
      kind: ReminderKind.quran,
      arabic: 'فَإِذَا قُضِيَتِ الصَّلَاةُ فَانتَشِرُوا فِي الْأَرْضِ وَابْتَغُوا مِن فَضْلِ اللَّهِ',
      translation:
          'And when the prayer has been concluded, disperse within the land and seek from the bounty of Allah.',
      source: 'Surah Al-Jumu\'ah (62:10)',
    ),
    IslamicReminder(
      kind: ReminderKind.hadith,
      arabic: 'خَيْرُ يَوْمٍ طَلَعَتْ عَلَيْهِ الشَّمْسُ يَوْمُ الْجُمُعَةِ',
      translation:
          'The best day on which the sun rises is Friday.',
      source: 'Sahih Muslim 854',
    ),
    IslamicReminder(
      kind: ReminderKind.quran,
      arabic: 'فَإِنَّ مَعَ الْعُسْرِ يُسْرًا ۝ إِنَّ مَعَ الْعُسْرِ يُسْرًا',
      translation:
          'For indeed, with hardship will be ease. Indeed, with hardship will be ease.',
      source: 'Surah Ash-Sharh (94:5-6)',
    ),
    IslamicReminder(
      kind: ReminderKind.hadith,
      arabic: 'الطُّهُورُ شَطْرُ الإِيمَانِ وَالْحَمْدُ لِلَّهِ تَمْلَأُ الْمِيزَانَ',
      translation:
          'Purity is half of faith, and Alhamdulillah (praise be to Allah) fills the scale.',
      source: 'Sahih Muslim 223',
    ),
    IslamicReminder(
      kind: ReminderKind.quran,
      arabic: 'رَبِّ اجْعَلْنِي مُقِيمَ الصَّلَاةِ وَمِن ذُرِّيَّتِي ۚ رَبَّنَا وَتَقَبَّلْ دُعَاءِ',
      translation:
          'My Lord, make me an establisher of prayer, and [many] from my descendants. Our Lord, and accept my supplication.',
      source: 'Surah Ibrahim (14:40)',
    ),
    IslamicReminder(
      kind: ReminderKind.hadith,
      arabic: 'بَشِّرِ الْمَشَّائِينَ فِي الظُّلَمِ إِلَى الْمَسَاجِدِ بِالنُّورِ التَّامِّ يَوْمَ الْقِيَامَةِ',
      translation:
          'Give glad tidings to those who walk to the mosques in darkness of complete light on the Day of Resurrection.',
      source: 'Sunan Abi Dawud 561',
    ),
    IslamicReminder(
      kind: ReminderKind.quran,
      arabic: 'وَأَقِمِ الصَّلَاةَ لِذِكْرِي',
      translation: 'And establish prayer for My remembrance.',
      source: 'Surah Ta-Ha (20:14)',
    ),
  ];

  /// Returns a deterministic reminder for [date].
  static IslamicReminder forDate(DateTime date, {int offset = 0}) {
    final startOfYear = DateTime(date.year, 1, 1);
    final dayOfYear = DateTime(date.year, date.month, date.day)
        .difference(startOfYear)
        .inDays;
    final index = (dayOfYear + offset) % all.length;
    return all[index < 0 ? index + all.length : index];
  }
}
