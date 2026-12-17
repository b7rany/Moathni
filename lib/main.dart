import 'app_settings.dart';
import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'arabic_format.dart';
import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'adhkar_and_tasbih_screen.dart';
import 'notifications_and_adhan.dart';
import 'qibla_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appSettings.load();
  await AdhanAndFastingService.init();
  runApp(const MoathniApp());
}

class MoathniApp extends StatelessWidget {
  const MoathniApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appSettings,
      builder: (context, _) => MaterialApp(
      title: 'Moathni',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF0D3B2E),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF0D3B2E),
      ),
      themeMode: appSettings.themeMode,
      builder: (context, child) => Directionality(
        textDirection: appSettings.isEn ? TextDirection.ltr : TextDirection.rtl,
        child: child!,
      ),
      home: MoathniHome(),
    ));
  }
}

class MoathniHome extends StatefulWidget {
  const MoathniHome({super.key});

  @override
  State<MoathniHome> createState() => _MoathniHomeState();
}

class _MoathniHomeState extends State<MoathniHome> {
  int _currentTab = 0;

  double _lat = 21.4225;
  double _lng = 39.8262;
  String _placeName = 'مكة المكرمة، السعودية';
  String _statusText = 'جاري تحديد الموقع...';
  bool _loadingLocation = false;

  String _selectedMethodKey = 'umm_al_qura';
  String _selectedMadhabKey = 'shafi';

  // فارق الأيام بين التقويم الهجري والميلادي (-2 إلى +2 يوم)
  int _hijriDayOffset = 0;

  // فروق الدقائق الاحتياطية لكل صلاة (بالدقائق، موجبة أو سالبة)
  Map<String, int> _prayerOffsets = {
    'fajr': 0,
    'dhuhr': 0,
    'asr': 0,
    'maghrib': 0,
    'isha': 0,
  };

  DateTime? _fajrTime;
  DateTime? _sunriseTime;
  DateTime? _dhuhrTime;
  DateTime? _asrTime;
  DateTime? _maghribTime;
  DateTime? _ishaTime;
  DateTime? _tomorrowFajrTime;

  double _qiblaDirection = 0.0;

  bool _notifyMonThu = true;
  bool _notifyWhiteDays = true;
  bool _ramadanSuhoorEnabled = true;
  bool _ramadanIftarEnabled = true;
  int _suhoorLeadMinutes = 30;
  int _iftarLeadMinutes = 15;

  Timer? _countdownTimer;
  String _nextPrayerName = 'الفجر';
  Duration _timeRemaining = Duration.zero;
  bool _isPlayingAdhan = false;

  static const Map<String, String> _methodLabels = {
    'umm_al_qura': 'أم القرى',
    'muslim_world_league': 'رابطة العالم الإسلامي',
    'egyptian': 'الهيئة المصرية العامة للمساحة',
    'karachi': 'جامعة العلوم الإسلامية بكراتشي',
    'north_america': 'الجمعية الإسلامية لأمريكا الشمالية (ISNA)',
    'dubai': 'دبي',
    'kuwait': 'الكويت',
    'qatar': 'قطر',
    'singapore': 'سنغافورة',
  };

  static const Map<String, String> _madhabLabels = {
    'shafi': 'الجمهور (شافعي، مالكي، حنبلي)',
    'hanafi': 'الحنفي',
  };

  static const Map<String, String> _adjustablePrayerLabels = {
    'fajr': 'الفجر',
    'dhuhr': 'الظهر',
    'asr': 'العصر',
    'maghrib': 'المغرب',
    'isha': 'العشاء',
  };

  @override
  void initState() {
    super.initState();
    _loadSavedDataAndRefresh();
    _startTicker();
    appSettings.addListener(_recalculateTimesAndSchedules);
  }

  @override
  void dispose() {
    appSettings.removeListener(_recalculateTimesAndSchedules);
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _pickCustomAdhan() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.audio,
        allowMultiple: false,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      final bytes = picked.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw Exception(tr('تعذر قراءة الملف الصوتي', 'Could not read audio file'));
      }
      final directory = await getApplicationDocumentsDirectory();
      final extension = (picked.extension ?? 'mp3').toLowerCase();
      if (!['mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac'].contains(extension)) {
        throw Exception(tr('صيغة الملف الصوتي غير مدعومة', 'Unsupported audio format'));
      }
      final saved = File('${directory.path}/custom_adhan.$extension');
      await saved.writeAsBytes(bytes, flush: true);
      await appSettings.setCustomAdhanPath(saved.path);
      await AdhanAndFastingService.stopAdhan();
      if (mounted) {
        setState(() => _isPlayingAdhan = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('تم حفظ صوت الأذان من الاستديو', 'Adhan audio saved from your device'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${tr('تعذر تحميل الأذان', 'Could not import adhan')}: $e')),
        );
      }
    }
  }

  void _startTicker() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_fajrTime != null) {
        _updateNextPrayerCountdown();
      }
    });
  }

  CalculationParameters _buildCalculationParameters() {
    CalculationMethod method;
    switch (_selectedMethodKey) {
      case 'muslim_world_league':
        method = CalculationMethod.muslim_world_league;
        break;
      case 'egyptian':
        method = CalculationMethod.egyptian;
        break;
      case 'karachi':
        method = CalculationMethod.karachi;
        break;
      case 'north_america':
        method = CalculationMethod.north_america;
        break;
      case 'dubai':
        method = CalculationMethod.dubai;
        break;
      case 'kuwait':
        method = CalculationMethod.kuwait;
        break;
      case 'qatar':
        method = CalculationMethod.qatar;
        break;
      case 'singapore':
        method = CalculationMethod.singapore;
        break;
      case 'umm_al_qura':
      default:
        method = CalculationMethod.umm_al_qura;
        break;
    }

    final params = method.getParameters();
    params.madhab =
        _selectedMadhabKey == 'hanafi' ? Madhab.hanafi : Madhab.shafi;
    return params;
  }

  Future<void> _loadSavedDataAndRefresh() async {
    final prefs = await SharedPreferences.getInstance();
    _lat = prefs.getDouble('lat') ?? 21.4225;
    _lng = prefs.getDouble('lng') ?? 39.8262;
    _placeName = prefs.getString('place_name') ?? 'مكة المكرمة، السعودية';
    _selectedMethodKey = prefs.getString('calc_method') ?? 'umm_al_qura';
    _selectedMadhabKey = prefs.getString('madhab_key') ?? 'shafi';
    _hijriDayOffset = (prefs.getInt('hijri_day_offset') ?? 0).clamp(-2, 2);
    _notifyMonThu = prefs.getBool('notify_mon_thu') ?? true;
    _notifyWhiteDays = prefs.getBool('notify_white_days') ?? true;
    _ramadanSuhoorEnabled = prefs.getBool('ramadan_suhoor_enabled') ?? true;
    _ramadanIftarEnabled = prefs.getBool('ramadan_iftar_enabled') ?? true;
    _suhoorLeadMinutes = prefs.getInt('ramadan_suhoor_lead') ?? 30;
    _iftarLeadMinutes = prefs.getInt('ramadan_iftar_lead') ?? 15;

    _prayerOffsets = {
      'fajr': prefs.getInt('offset_fajr') ?? 0,
      'dhuhr': prefs.getInt('offset_dhuhr') ?? 0,
      'asr': prefs.getInt('offset_asr') ?? 0,
      'maghrib': prefs.getInt('offset_maghrib') ?? 0,
      'isha': prefs.getInt('offset_isha') ?? 0,
    };

    _recalculateTimesAndSchedules();
    await _fetchCurrentLocation();
  }

  Future<void> _updateCalculationMethod(String methodKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('calc_method', methodKey);
    setState(() => _selectedMethodKey = methodKey);
    _recalculateTimesAndSchedules();
  }

  Future<void> _updateMadhab(String madhabKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('madhab_key', madhabKey);
    setState(() => _selectedMadhabKey = madhabKey);
    _recalculateTimesAndSchedules();
  }

  Future<void> _changeHijriDayOffset(int deltaDays) async {
    final updated = (_hijriDayOffset + deltaDays).clamp(-2, 2);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('hijri_day_offset', updated);
    setState(() => _hijriDayOffset = updated);
    _recalculateTimesAndSchedules();
  }

  Future<void> _changePrayerOffset(String prayerKey, int deltaMinutes) async {
    final current = _prayerOffsets[prayerKey] ?? 0;
    final updated = (current + deltaMinutes).clamp(-60, 60);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('offset_$prayerKey', updated);

    setState(() {
      _prayerOffsets[prayerKey] = updated;
    });
    _recalculateTimesAndSchedules();
  }

  Future<void> _resetAllPrayerOffsets() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in _adjustablePrayerLabels.keys) {
      await prefs.setInt('offset_$key', 0);
    }

    setState(() {
      _prayerOffsets = {
        'fajr': 0,
        'dhuhr': 0,
        'asr': 0,
        'maghrib': 0,
        'isha': 0,
      };
    });
    _recalculateTimesAndSchedules();
  }

  Future<void> _fetchCurrentLocation() async {
    setState(() {
      _loadingLocation = true;
      _statusText = 'جاري تحديث الموقع الجغرافي...';
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _loadingLocation = false;
          _statusText = 'GPS متوقف — يتم استخدام آخر موقع محفوظ';
        });
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        setState(() {
          _loadingLocation = false;
          _statusText = 'صلاحية الموقع غير مفعلة — آخر موقع محفوظ';
        });
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
      );

      String resolvedPlace = _placeName;
      try {
        final placemarks = await placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );
        if (placemarks.isNotEmpty) {
          final place = placemarks.first;
          final area = (place.subAdministrativeArea?.isNotEmpty == true)
              ? place.subAdministrativeArea!
              : (place.locality ?? place.administrativeArea ?? '');
          final country = place.country ?? '';
          final combined =
              [area, country].where((part) => part.trim().isNotEmpty).join('، ');
          if (combined.isNotEmpty) {
            resolvedPlace = combined;
          }
        }
      } catch (_) {}

      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('lat', position.latitude);
      await prefs.setDouble('lng', position.longitude);
      await prefs.setString('place_name', resolvedPlace);

      setState(() {
        _lat = position.latitude;
        _lng = position.longitude;
        _placeName = resolvedPlace;
        _statusText = 'تم الضبط حسب موقعك الحالي';
        _loadingLocation = false;
      });

      _recalculateTimesAndSchedules();
    } catch (_) {
      setState(() {
        _loadingLocation = false;
        _statusText = 'تعذر التحديث الآن — يتم استخدام آخر موقع';
      });
    }
  }

  void _recalculateTimesAndSchedules() {
    final coordinates = Coordinates(_lat, _lng);
    final params = _buildCalculationParameters();

    final now = DateTime.now();
    final times = PrayerTimes(coordinates, DateComponents.from(now), params);
    final tomorrow = now.add(const Duration(days: 1));
    final tomorrowTimes =
        PrayerTimes(coordinates, DateComponents.from(tomorrow), params);

    final fajr =
        times.fajr.add(Duration(minutes: _prayerOffsets['fajr'] ?? 0));
    final sunrise = times.sunrise;
    final dhuhr =
        times.dhuhr.add(Duration(minutes: _prayerOffsets['dhuhr'] ?? 0));
    final asr = times.asr.add(Duration(minutes: _prayerOffsets['asr'] ?? 0));
    final maghrib =
        times.maghrib.add(Duration(minutes: _prayerOffsets['maghrib'] ?? 0));
    final isha =
        times.isha.add(Duration(minutes: _prayerOffsets['isha'] ?? 0));
    final tomorrowFajr = tomorrowTimes.fajr
        .add(Duration(minutes: _prayerOffsets['fajr'] ?? 0));

    setState(() {
      _fajrTime = fajr;
      _sunriseTime = sunrise;
      _dhuhrTime = dhuhr;
      _asrTime = asr;
      _maghribTime = maghrib;
      _ishaTime = isha;
      _tomorrowFajrTime = tomorrowFajr;
      _qiblaDirection = Qibla(coordinates).direction;
    });

    _updateNextPrayerCountdown();

    final days = List.generate(7, (d) {
      final t = PrayerTimes(
          coordinates, DateComponents.from(now.add(Duration(days: d))), params);
      DateTime adj(DateTime v, String k) =>
          v.add(Duration(minutes: _prayerOffsets[k] ?? 0));
      return [
        adj(t.fajr, 'fajr'),
        adj(t.dhuhr, 'dhuhr'),
        adj(t.asr, 'asr'),
        adj(t.maghrib, 'maghrib'),
        adj(t.isha, 'isha'),
      ];
    });
    AdhanAndFastingService.scheduleAdjustedPrayers(days);

    AdhanAndFastingService.scheduleFastingReminders(
      notifyMonThu: _notifyMonThu,
      notifyWhiteDays: _notifyWhiteDays,
      hijriDayOffset: _hijriDayOffset,
    );

    final ramadanDays = List.generate(35, (d) {
      final date = now.add(Duration(days: d));
      final t = PrayerTimes(
        coordinates,
        DateComponents.from(date),
        params,
      );
      return [
        t.fajr.add(Duration(minutes: _prayerOffsets['fajr'] ?? 0)),
        t.maghrib.add(Duration(minutes: _prayerOffsets['maghrib'] ?? 0)),
      ];
    });
    AdhanAndFastingService.scheduleRamadanSuhoorIftar(
      ramadanDays,
      suhoorEnabled: _ramadanSuhoorEnabled,
      iftarEnabled: _ramadanIftarEnabled,
      suhoorLeadMinutes: _suhoorLeadMinutes,
      iftarLeadMinutes: _iftarLeadMinutes,
      hijriDayOffset: _hijriDayOffset,
    );
  }

  void _updateNextPrayerCountdown() {
    if (_fajrTime == null ||
        _sunriseTime == null ||
        _dhuhrTime == null ||
        _asrTime == null ||
        _maghribTime == null ||
        _ishaTime == null ||
        _tomorrowFajrTime == null) {
      return;
    }

    final now = DateTime.now();
    final schedule = [
      {'name': 'الفجر', 'time': _fajrTime!},
      {'name': 'الشروق', 'time': _sunriseTime!},
      {'name': 'الظهر', 'time': _dhuhrTime!},
      {'name': 'العصر', 'time': _asrTime!},
      {'name': 'المغرب', 'time': _maghribTime!},
      {'name': 'العشاء', 'time': _ishaTime!},
      {'name': 'الفجر', 'time': _tomorrowFajrTime!},
    ];

    DateTime targetTime = _tomorrowFajrTime!;
    String targetName = 'الفجر';

    for (final item in schedule) {
      final t = item['time'] as DateTime;
      if (t.isAfter(now)) {
        targetTime = t;
        targetName = item['name'] as String;
        break;
      }
    }

    final diff = targetTime.difference(now);
    setState(() {
      _nextPrayerName = targetName;
      _timeRemaining = diff.isNegative ? Duration.zero : diff;
    });
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours.toString().padLeft(2, '0');
    final minutes = (d.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return arabicDigits('$hours:$minutes:$seconds');
  }

  String _formatSignedDays(int days) {
    final sign = days > 0 ? '+' : (days < 0 ? '-' : '');
    return '\u200E$sign${arabicDigits(days.abs())}\u200F ${tr('يوم', 'days')}';
  }

  String _formatOffsetBadge(int minutes) {
    final sign = minutes > 0 ? '+' : (minutes < 0 ? '-' : '');
    return '\u200E$sign${arabicDigits(minutes.abs())}\u200F ${tr('د', 'min')}';
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      _buildPrayersTab(),
      QiblaScreen(qiblaDirection: _qiblaDirection, placeName: tx(_placeName)),
      AdhkarAndTasbihScreen(),
      _buildCalendarFastingTab(),
      _buildSettingsTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
  borderRadius: BorderRadius.circular(8),
  child: Image.asset('assets/icon.png', width: 34, height: 34),
),
            const SizedBox(width: 8),
            Text(
              tx('موذني'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          if (_currentTab < 2)
          IconButton(
            onPressed: _loadingLocation ? null : _fetchCurrentLocation,
            icon: const Icon(Icons.my_location),
            tooltip: tx('تحديث الموقع والمنطقة'),
          ),
        ],
      ),
      body: tabs[_currentTab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentTab,
        onDestinationSelected: (idx) => setState(() => _currentTab = idx),
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.mosque_outlined),
            selectedIcon: Icon(Icons.mosque),
            label: tx('الصلاة'),
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: tx('القبلة'),
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_stories_outlined),
            selectedIcon: Icon(Icons.auto_stories),
            label: tx('الأذكار'),
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_outlined),
            selectedIcon: Icon(Icons.notifications),
            label: tx('تنبيه'),
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: tx('الإعدادات'),
          ),
        ],
      ),
    );
  }

  Widget _buildPrayersTab() {
    if (_fajrTime == null ||
        _sunriseTime == null ||
        _dhuhrTime == null ||
        _asrTime == null ||
        _maghribTime == null ||
        _ishaTime == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final now = DateTime.now();
    final hijri = AdhanAndFastingService.adjustedHijriForDate(
      now,
      hijriDayOffset: _hijriDayOffset,
    );
    final miladiText = arabicDate(now);

    final rows = [
      {'name': 'الفجر', 'time': _fajrTime!, 'offset': _prayerOffsets['fajr'] ?? 0},
      {'name': 'الشروق', 'time': _sunriseTime!, 'offset': 0},
      {'name': 'الظهر', 'time': _dhuhrTime!, 'offset': _prayerOffsets['dhuhr'] ?? 0},
      {'name': 'العصر', 'time': _asrTime!, 'offset': _prayerOffsets['asr'] ?? 0},
      {'name': 'المغرب', 'time': _maghribTime!, 'offset': _prayerOffsets['maghrib'] ?? 0},
      {'name': 'العشاء', 'time': _ishaTime!, 'offset': _prayerOffsets['isha'] ?? 0},
    ];

    // أقرب صلاة (الشروق ليس صلاة، فنميّز الظهر بدلاً منه)
    final highlighted =
        _nextPrayerName == 'الشروق' ? 'الظهر' : _nextPrayerName;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF0D3B2E),
            borderRadius: BorderRadius.circular(20),
          ),
          child: CustomPaint(
            painter: MosquePainter(),
            child: SizedBox(
              width: double.infinity,
              child: Column(
            children: [
              Text(
                tx(_placeName),
                style: const TextStyle(
                  color: Color(0xFFD4AF37),
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                tx(_statusText),
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
              const SizedBox(height: 4),
              Text(
                '${arabicDigits(hijri.hDay)} ${hijriMonthName(hijri.hMonth)} ${arabicDigits(hijri.hYear)} ${tr('هـ', 'AH')}\n$miladiText ${tr('م', '')}',
                style: const TextStyle(color: Colors.white, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const Divider(color: Colors.white24, height: 10),
              Text(
                tr('الصلاة القادمة: $_nextPrayerName', 'Next prayer: ${tx(_nextPrayerName)}'),
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
              Text(
                _formatDuration(_timeRemaining),
                style: const TextStyle(
                  color: Color(0xFFD4AF37),
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
            ],
          ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ...rows.asMap().entries.map((entry) {
          final row = entry.value;
          final isNext = row['name'] == highlighted;
          final shade = entry.key.isOdd
              ? (isDark ? const Color(0xFF2A3A32) : const Color(0xFFD5E5DC))
              : (isDark ? const Color(0xFF1B241F) : const Color(0xFFF0F6F2));
          final int offset = row['offset'] as int;
          return Card(
            color: isNext ? const Color(0x552F80ED) : shade,
            elevation: isNext ? 0 : 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: isNext
                  ? const BorderSide(color: Color(0xFF2F80ED), width: 2)
                  : BorderSide.none,
            ),
            margin: const EdgeInsets.only(bottom: 5),
            child: ListTile(
              dense: true,
              visualDensity: const VisualDensity(vertical: -2),
              leading: Icon(Icons.schedule, color: Theme.of(context).colorScheme.primary),
              title: Row(
                children: [
                  Text(
                    tx(row['name'] as String),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
                  ),
                  if (offset != 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD4AF37).withOpacity(0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _formatOffsetBadge(offset),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              trailing: Text(
                arabicTime(row['time'] as DateTime),
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildCalendarFastingTab() {
    final now = DateTime.now();
    final hijriNow = AdhanAndFastingService.adjustedHijriForDate(
      now,
      hijriDayOffset: _hijriDayOffset,
    );
    final tomorrow = now.add(const Duration(days: 1));
    final hijriTomorrow = AdhanAndFastingService.adjustedHijriForDate(
      tomorrow,
      hijriDayOffset: _hijriDayOffset,
    );

    final isTomorrowMonThu = tomorrow.weekday == DateTime.monday ||
        tomorrow.weekday == DateTime.thursday;
    final isTomorrowWhite = hijriTomorrow.hDay == 13 ||
        hijriTomorrow.hDay == 14 ||
        hijriTomorrow.hDay == 15;

    String fastingSummary = tx('لا يوجد صيام سنة محدد ليوم غد.');
    if (isTomorrowWhite && isTomorrowMonThu) {
      fastingSummary =
          tr('غداً يوافق صيام الأيام البيض وصيام (${arabicWeekday(tomorrow)}) معاً.', 'Tomorrow is a white day and a ${arabicWeekday(tomorrow)} fast.');
    } else if (isTomorrowWhite) {
      fastingSummary =
          tr('غداً من الأيام البيض (${arabicDigits(hijriTomorrow.hDay)} ${hijriMonthName(hijriTomorrow.hMonth)}).', 'Tomorrow is a white day (${hijriTomorrow.hDay} ${hijriMonthName(hijriTomorrow.hMonth)}).');
    } else if (isTomorrowMonThu) {
      fastingSummary =
          tr('غداً يوم ${arabicWeekday(tomorrow)} وهو من أيام صيام السنة.', 'Tomorrow (${arabicWeekday(tomorrow)}) is a sunnah fast.');
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: SwitchListTile(
            secondary: const Icon(Icons.notifications_off),
            title: Text(tr('وضع صامت', 'Silent mode')),
            subtitle: Text(tr('كتم جميع التنبيهات: الأذان والصيام',
                'Mute all adhan and fasting alerts')),
            value: AdhanAndFastingService.muted,
            onChanged: (val) async {
              await AdhanAndFastingService.setMuted(val);
              setState(() => _isPlayingAdhan = false);
              _recalculateTimesAndSchedules();
            },
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.volume_up),
            title: Text(tx('تجربة صوت الأذان')),
            trailing: Icon(_isPlayingAdhan ? Icons.stop : Icons.play_arrow),
            onTap: () async {
              if (_isPlayingAdhan) {
                await AdhanAndFastingService.stopAdhan();
              } else {
                await AdhanAndFastingService.playAdhanPreview();
              }
              setState(() => _isPlayingAdhan = !_isPlayingAdhan);
            },
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text(
                    tr('صوت الأذان', 'Adhan sound'),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                for (final o in adhanOptions)
                  RadioListTile<String>(
                    value: o.id,
                    groupValue: AdhanAndFastingService.selectedAdhan.id,
                    onChanged: (v) async {
                      if (v == null) return;
                      await AdhanAndFastingService.stopAdhan();
                      await appSettings.setAdhan(v);
                      if (mounted) setState(() => _isPlayingAdhan = false);
                    },
                    title: Text(o.name),
                    secondary: IconButton(
                      icon: const Icon(Icons.play_arrow),
                      onPressed: () async {
                        await AdhanAndFastingService.playAdhanPreview(o.id);
                        if (mounted) setState(() => _isPlayingAdhan = true);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.library_music_outlined),
            title: Text(tr('اختيار أذان من الاستديو', 'Choose adhan from audio library')),
            subtitle: Text(appSettings.customAdhanPath == null
                ? tr('اختر ملفاً صوتياً من هاتفك لحفظه داخل التطبيق', 'Choose an audio file to store inside the app')
                : tr('تم حفظ الملف؛ يستخدم للمعاينة داخل التطبيق. إشعارات الصلاة تستخدم صوت وديع حمادي المضمّن.', 'File saved for in-app preview. Prayer notifications continue using the bundled Wadie Hammadi sound.')),
            trailing: const Icon(Icons.folder_open),
            onTap: _pickCustomAdhan,
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.notifications_active),
            title: Text(tr('تجربة إشعار الأذان بعد ١٠ ثوانٍ',
                'Test adhan notification in 10 seconds')),
            subtitle: Text(tr('اتركه يعمل دون إغلاق التطبيق للتأكد من وصول الإشعار',
                'Verifies that scheduled notifications work')),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final err = await AdhanAndFastingService.scheduleTestAdhan();
              final n = await AdhanAndFastingService.pendingCount();
              messenger.showSnackBar(SnackBar(
                content: Text(err == null
                    ? tr('تمت الجدولة ✓ (المجدول الآن: $n). سيصل الإشعار بعد قليل.',
                        'Scheduled ✓ (pending: $n).')
                    : tr('فشلت الجدولة: $err', 'Scheduling failed: $err')),
                duration: const Duration(seconds: 8),
              ));
            },
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx('التاريخ الهجري والميلادي اليوم'),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                Text(
                  '${tr('الهجري', 'Hijri')}: ${arabicDigits(hijriNow.hDay)} ${hijriMonthName(hijriNow.hMonth)} ${arabicDigits(hijriNow.hYear)} ${tr('هـ', 'AH')}',
                  style: const TextStyle(fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  '${tr('الميلادي', 'Gregorian')}: ${arabicWeekday(now)}، ${arabicDate(now)}',
                  style: const TextStyle(fontSize: 15),
                ),
                if (_hijriDayOffset != 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${tr('مطبّق عليه فارق هجري', 'Hijri offset')}: ${_formatSignedDays(_hijriDayOffset)}',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          color: (isTomorrowWhite || isTomorrowMonThu)
              ? const Color(0xFFD4AF37).withOpacity(0.18)
              : null,
          child: ListTile(
            leading: Icon(Icons.nights_stay, color: Theme.of(context).colorScheme.primary),
            title: Text(
              tx('تنبيه الصيام ليوم غد'),
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(fastingSummary),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('مواعيد السحور والإفطار في رمضان', 'Ramadan suhoor & iftar'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('تنبيه السحور', 'Suhoor reminder')),
                  subtitle: Text(tr('قبل الفجر بـ ${_suhoorLeadMinutes} دقيقة', '${_suhoorLeadMinutes} minutes before Fajr')),
                  value: _ramadanSuhoorEnabled,
                  onChanged: (value) async {
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setBool('ramadan_suhoor_enabled', value);
                    setState(() => _ramadanSuhoorEnabled = value);
                    _recalculateTimesAndSchedules();
                  },
                ),
                DropdownButtonFormField<int>(
                  value: _suhoorLeadMinutes,
                  decoration: InputDecoration(labelText: tr('وقت تنبيه السحور قبل الفجر', 'Suhoor alert lead time')),
                  items: [15, 30, 45, 60].map((v) => DropdownMenuItem(value: v, child: Text('$v ${tr('دقيقة', 'minutes')}'))).toList(),
                  onChanged: (value) async {
                    if (value == null) return;
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setInt('ramadan_suhoor_lead', value);
                    setState(() => _suhoorLeadMinutes = value);
                    _recalculateTimesAndSchedules();
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('تنبيه الإفطار', 'Iftar reminder')),
                  subtitle: Text(tr('قبل المغرب بـ ${_iftarLeadMinutes} دقيقة', '${_iftarLeadMinutes} minutes before Maghrib')),
                  value: _ramadanIftarEnabled,
                  onChanged: (value) async {
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setBool('ramadan_iftar_enabled', value);
                    setState(() => _ramadanIftarEnabled = value);
                    _recalculateTimesAndSchedules();
                  },
                ),
                DropdownButtonFormField<int>(
                  value: _iftarLeadMinutes,
                  decoration: InputDecoration(labelText: tr('وقت تنبيه الإفطار قبل المغرب', 'Iftar alert lead time')),
                  items: [5, 10, 15, 30].map((v) => DropdownMenuItem(value: v, child: Text('$v ${tr('دقيقة', 'minutes')}'))).toList(),
                  onChanged: (value) async {
                    if (value == null) return;
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setInt('ramadan_iftar_lead', value);
                    setState(() => _iftarLeadMinutes = value);
                    _recalculateTimesAndSchedules();
                  },
                ),
                const SizedBox(height: 4),
                Text(tr('تُجدول التنبيهات في أيام رمضان فقط، وتتجدد حسب موقعك ومواقيت الصلاة.', 'Reminders are scheduled only during Ramadan and update with your location and prayer times.'),
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          title: Text(tx('تنبيه صيام الأيام البيض (١٣، ١٤، ١٥)')),
          subtitle: Text(tx('تذكير مساء اليوم السابق للأيام البيض')),
          value: _notifyWhiteDays,
          onChanged: (val) async {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('notify_white_days', val);
            setState(() => _notifyWhiteDays = val);
            _recalculateTimesAndSchedules();
          },
        ),
        SwitchListTile(
          title: Text(tx('تنبيه صيام الاثنين والخميس')),
          subtitle: Text(tx('تذكير مساء الأحد والأربعاء الساعة ٨:٠٠ م')),
          value: _notifyMonThu,
          onChanged: (val) async {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('notify_mon_thu', val);
            setState(() => _notifyMonThu = val);
            _recalculateTimesAndSchedules();
          },
        ),
      ],
    );
  }

  void _showWhatsNew() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('ما الجديد في موذني؟', 'What is new in Moathni?')),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${tr('الإصدار', 'Version')} $appVersion',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              for (final item in [
                tr('اعتماد أذان وديع حمادي اليمني كالصوت الافتراضي.', 'Wadie Hammadi Yemeni adhan is now the default sound.'),
                tr('إضافة اختيار ملف أذان من الاستديو للمعاينة داخل التطبيق.', 'Choose an adhan audio file from your device for in-app preview.'),
                tr('إضافة تذكير مستقل للسحور قبل الفجر والإفطار قبل المغرب في رمضان.', 'Separate Ramadan suhoor and iftar reminders.'),
                tr('التحكم في تفعيل تذكيري السحور والإفطار وتحديد وقت كل منهما.', 'Enable or disable each Ramadan reminder and set its lead time.'),
                tr('إزالة تنزيل ملفات أذان إضافية أثناء البناء لتقليل أخطاء الاتصال.', 'Remove external adhan downloads during builds to reduce network failures.'),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle_outline, size: 19),
                      const SizedBox(width: 8),
                      Expanded(child: Text(item)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(tr('إغلاق', 'Close')),
          ),
        ],
      ),
    );
  }
  Widget _buildSettingsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.new_releases_outlined),
            title: Text(tr('ما الجديد في الإصدار $appVersion؟', 'What is new in version $appVersion?')),
            subtitle: Text(tr('عرض المزايا والتحديثات الأخيرة', 'View the latest features and updates')),
            trailing: const Icon(Icons.chevron_right),
            onTap: _showWhatsNew,
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(tr('المظهر', 'Theme'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: 'system', label: Text(tr('تلقائي', 'Auto'))),
                    ButtonSegment(value: 'light', label: Text(tr('نهاري', 'Light'))),
                    ButtonSegment(value: 'dark', label: Text(tr('ليلي', 'Dark'))),
                  ],
                  selected: {appSettings.theme},
                  onSelectionChanged: (v) => appSettings.set(newTheme: v.first),
                ),
                const SizedBox(height: 14),
                Text(tr('اللغة', 'Language'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: 'system', label: Text(tr('تلقائي', 'Auto'))),
                    ButtonSegment(value: 'ar', label: Text('العربية')),
                    ButtonSegment(value: 'en', label: Text('English')),
                  ],
                  selected: {appSettings.lang},
                  onSelectionChanged: (v) => appSettings.set(newLang: v.first),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx('إصلاح فارق الأيام بين الهجري والميلادي'),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 4),
                Text(
                  tx('اضبط فارق الأيام (من ناقص ٢ إلى زائد ٢) لمطابقة التاريخ الهجري مع الرؤية أو التقويم المعتمد.'),
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tx('تعديل التاريخ الهجري:'),
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    Row(
                      children: [
                        IconButton.filledTonal(
                          onPressed: _hijriDayOffset > -2
                              ? () => _changeHijriDayOffset(-1)
                              : null,
                          icon: const Icon(Icons.remove),
                          tooltip: tx('إنقاص يوم هجري'),
                        ),
                        SizedBox(
                          width: 72,
                          child: Text(
                            _formatSignedDays(_hijriDayOffset),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        IconButton.filledTonal(
                          onPressed: _hijriDayOffset < 2
                              ? () => _changeHijriDayOffset(1)
                              : null,
                          icon: const Icon(Icons.add),
                          tooltip: tx('إضافة يوم هجري'),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx('طريقة حساب أوقات الصلاة'),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _selectedMethodKey,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                  items: _methodLabels.entries
                      .map(
                        (entry) => DropdownMenuItem<String>(
                          value: entry.key,
                          child: Text(tx(entry.value)),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      _updateCalculationMethod(val);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx('المذهب الفقهي (حساب وقت العصر)'),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 10),
                ..._madhabLabels.entries.map(
                  (entry) => RadioListTile<String>(
                    title: Text(tx(entry.value)),
                    value: entry.key,
                    groupValue: _selectedMadhabKey,
                    onChanged: (val) {
                      if (val != null) {
                        _updateMadhab(val);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tx('تعديل دقائق كل صلاة (احتياط)'),
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    TextButton(
                      onPressed: _resetAllPrayerOffsets,
                      child: Text(tx('إعادة للـ ٠')),
                    ),
                  ],
                ),
                Text(
                  tx('أضف أو أنقص دقائق لمطابقة توقيت مدينتك أو مساجد منطقتك.'),
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                ..._adjustablePrayerLabels.entries.map((entry) {
                  final key = entry.key;
                  final label = tx(entry.value);
                  final val = _prayerOffsets[key] ?? 0;

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          label,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Row(
                          children: [
                            IconButton.filledTonal(
                              onPressed: () => _changePrayerOffset(key, -1),
                              icon: const Icon(Icons.remove),
                              tooltip: tx('إنقاص دقيقة'),
                            ),
                            SizedBox(
                              width: 58,
                              child: Text(
                                _formatOffsetBadge(val),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            IconButton.filledTonal(
                              onPressed: () => _changePrayerOffset(key, 1),
                              icon: const Icon(Icons.add),
                              tooltip: tx('إضافة دقيقة'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: Column(
            children: [
              ClipRRect(
  borderRadius: BorderRadius.circular(18),
  child: Image.asset('assets/icon.png', width: 80, height: 80),
),
              const SizedBox(height: 10),
              Text(tx('تصميم وبرمجة'), style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              SizedBox(height: 4),
              Text(
                tx('طارق البحراني'),
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
              ),
              SizedBox(height: 4),
              Text(
                '${tr('الإصدار V ', 'Version ')}$appVersion',
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// مسجد خافت للزينة خلف مربع الصلاة القادمة
class MosquePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final paint = Paint()..color = const Color(0x29D4AF37);
    canvas.drawRect(Rect.fromLTRB(w * .18, h * .72, w * .82, h), paint);
    canvas.drawArc(Rect.fromLTRB(w * .3, h * .36, w * .7, h * 1.08),
        3.1416, 3.1416, true, paint);
    for (final x in [w * .07, w * .89]) {
      canvas.drawRect(Rect.fromLTWH(x, h * .42, w * .04, h * .58), paint);
      canvas.drawPath(
          Path()
            ..moveTo(x - 3, h * .42)
            ..lineTo(x + w * .02, h * .22)
            ..lineTo(x + w * .04 + 3, h * .42)
            ..close(),
          paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
