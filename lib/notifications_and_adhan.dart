import 'app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';
import 'arabic_format.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// خيار أذان. الـ id هو اسم الملف بدون .mp3 (حروف إنجليزية صغيرة وأرقام و _ فقط)
/// الملف يوضع في assets/ ويُنسخ تلقائياً إلى res/raw عند البناء.
class AdhanOption {
  final String id;
  final String ar;
  final String en;
  const AdhanOption(this.id, this.ar, this.en);
  String get name => tr(ar, en);
}

const List<AdhanOption> adhanOptions = [
  AdhanOption('adhan_wadie', 'أذان وديع حمادي اليمني (افتراضي)', 'Wadie Hammadi – Yemen (default)'),
  AdhanOption('adhan_bell', 'جرس التنبيه', 'Notification bell'),
  AdhanOption('adhan', 'الأذان الحالي في التطبيق', 'Current in-app adhan'),
  AdhanOption('adhan_general', 'أذان جميل – آدم (CC0)', 'Beautiful Adhan – Adam (CC0)'),
  AdhanOption('adhan_makkah', 'أذان مكة – تسجيل 2013 (CC BY 3.0)', 'Makkah Adhan – 2013 (CC BY 3.0)'),
  AdhanOption('adhan_doha_fajr', 'أذان الدوحة – الفجر (Public Domain Mark)', 'Doha Adhan – Fajr (Public Domain Mark)'),
  AdhanOption('adhan_doha_dhuhr', 'أذان الدوحة – الظهر (Public Domain Mark)', 'Doha Adhan – Dhuhr (Public Domain Mark)'),
  AdhanOption('adhan_doha_asr', 'أذان الدوحة – العصر (Public Domain Mark)', 'Doha Adhan – Asr (Public Domain Mark)'),
  AdhanOption('adhan_doha_maghrib', 'أذان الدوحة – المغرب (Public Domain Mark)', 'Doha Adhan – Maghrib (Public Domain Mark)'),
  AdhanOption('adhan_doha_isha', 'أذان الدوحة – العشاء (Public Domain Mark)', 'Doha Adhan – Isha (Public Domain Mark)'),
  AdhanOption('adhan_muslim_call', 'أذان – عائشة (CC0)', 'Adhan – Aishatu98 (CC0)'),
  AdhanOption('adhan_short', 'نداء الصلاة – عائشة (CC0)', 'Call to prayer – Aishatu98 (CC0)'),
];

@pragma('vm:entry-point')
void onNotificationAction(NotificationResponse response) {}

class AdhanAndFastingService {
  static bool muted = false;

  static Future<void> setMuted(bool value) async {
    muted = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('mute_all', value);
    if (value) {
      await stopAdhan();
      await _notificationsPlugin.cancelAll();
    }
  }

  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  static final AudioPlayer _audioPlayer = AudioPlayer();
  static bool _isPlayingAdhan = false;
  static String? lastError;

  static AdhanOption get selectedAdhan => adhanOptions.firstWhere(
        (o) => o.id == appSettings.adhanId,
        orElse: () => adhanOptions.first,
      );

  static bool get isPlayingAdhan => _isPlayingAdhan;

  static Future<void> init() async {
    tz.initializeTimeZones();
    await _configureLocalTimeZone();

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);

    await _notificationsPlugin.initialize(
      initSettings,
      onDidReceiveBackgroundNotificationResponse: onNotificationAction,
    );
    muted =
        (await SharedPreferences.getInstance()).getBool('mute_all') ?? false;

    final androidPlugin =
        _notificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    // قنوات قديمة بصوت ثابت لا يمكن تغييره، نحذفها لتُنشأ قناة جديدة
    await androidPlugin?.deleteNotificationChannel('moathni_adhan_v2');
    await androidPlugin?.requestNotificationsPermission();
    await androidPlugin?.requestExactAlarmsPermission();
    _audioPlayer.onPlayerComplete.listen((_) => _isPlayingAdhan = false);
  }

  static Future<void> _configureLocalTimeZone() async {
    try {
      final String timeZoneName = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timeZoneName));
    } catch (_) {
      final int offsetHours = DateTime.now().timeZoneOffset.inHours;
      if (offsetHours == 3) {
        tz.setLocalLocation(tz.getLocation('Asia/Aden'));
      } else {
        tz.setLocalLocation(tz.UTC);
      }
    }
  }

  static HijriCalendar adjustedHijriForDate(
    DateTime gregorianDate, {
    int hijriDayOffset = 0,
  }) {
    final shiftedDate = gregorianDate.add(Duration(days: hijriDayOffset));
    return HijriCalendar.fromDate(shiftedDate);
  }

  static Future<void> playAdhanPreview([String? id]) async {
    try {
      await _audioPlayer.stop();
      await _audioPlayer.play(AssetSource('${id ?? selectedAdhan.id}.mp3'));
      _isPlayingAdhan = true;
    } catch (_) {
      _isPlayingAdhan = false;
    }
  }

  static Future<void> stopAdhan() async {
    await _audioPlayer.stop();
    _isPlayingAdhan = false;
  }

  /// جدولة الأذان لعدة أيام حتى يعمل دون فتح التطبيق يومياً
  static Future<void> scheduleAdjustedPrayers(
      List<List<DateTime>> days) async {
    await _configureLocalTimeZone();
    for (var id = 101; id <= 105; id++) {
      await _notificationsPlugin.cancel(id);
    }
    final names = [
      'أذان الفجر', 'أذان الظهر', 'أذان العصر', 'أذان المغرب', 'أذان العشاء',
    ];
    final now = DateTime.now();

    for (var day = 0; day < days.length; day++) {
      for (var i = 0; i < 5; i++) {
        final id = 1000 + day * 10 + i;
        await _notificationsPlugin.cancel(id);
        if (muted || !days[day][i].isAfter(now)) continue;
        final name = tx(names[i]);
        try {
          await _scheduleNotification(
            id: id,
            title: tx('موذني'),
            body: tr('حان الآن وقت $name', 'It is time: $name'),
            scheduledTime: days[day][i],
            isAdhan: true,
          );
        } catch (e) {
          lastError = e.toString();
        }
      }
    }
  }

  static Future<void> scheduleFastingReminders({
    required bool notifyMonThu,
    required bool notifyWhiteDays,
    int hijriDayOffset = 0,
  }) async {
    await _configureLocalTimeZone();
    await _notificationsPlugin.cancel(201);
    await _notificationsPlugin.cancel(202);
    if (muted) return;

    final now = DateTime.now();

    if (notifyMonThu) {
      DateTime nextReminder = DateTime(now.year, now.month, now.day, 20, 0);
      while (!(nextReminder.weekday == DateTime.sunday ||
              nextReminder.weekday == DateTime.wednesday) ||
          nextReminder.isBefore(now)) {
        nextReminder = nextReminder.add(const Duration(days: 1));
      }

      final targetDayName =
          nextReminder.weekday == DateTime.sunday ? tx('الاثنين') : tx('الخميس');

      await _scheduleNotification(
        id: 201,
        title: tx('تذكير صيام السنة'),
        body: tr('غداً بإذن الله صيام يوم $targetDayName، لا تنسَ السحور والنية.', 'Fasting tomorrow ($targetDayName). Remember suhoor.'),
        scheduledTime: nextReminder,
      );
    }

    if (notifyWhiteDays) {
      final reminderTimeToday = DateTime(now.year, now.month, now.day, 20, 0);
      final tomorrow = now.add(const Duration(days: 1));
      final tomorrowHijri =
          adjustedHijriForDate(tomorrow, hijriDayOffset: hijriDayOffset);

      if ((tomorrowHijri.hDay == 13 ||
              tomorrowHijri.hDay == 14 ||
              tomorrowHijri.hDay == 15) &&
          reminderTimeToday.isAfter(now)) {
        await _scheduleNotification(
          id: 202,
          title: tx('تذكير الأيام البيض'),
          body:
              tr('غداً ${arabicDigits(tomorrowHijri.hDay)} ${hijriMonthName(tomorrowHijri.hMonth)} من الأيام البيض المستحب صيامها.', 'Tomorrow ${tomorrowHijri.hDay} ${hijriMonthName(tomorrowHijri.hMonth)} is a white day.'),
          scheduledTime: reminderTimeToday,
        );
      }
    }
  }


  /// جدولة تذكيري السحور والإفطار خلال شهر رمضان فقط.
  /// كل عنصر في القائمة يحتوي وقت الفجر ثم وقت المغرب لذلك اليوم.
  static Future<void> scheduleRamadanSuhoorIftar(
    List<List<DateTime>> days, {
    required bool suhoorEnabled,
    required bool iftarEnabled,
    required int suhoorLeadMinutes,
    required int iftarLeadMinutes,
    int hijriDayOffset = 0,
  }) async {
    await _configureLocalTimeZone();
    for (var id = 3000; id < 3070; id++) {
      await _notificationsPlugin.cancel(id);
    }
    if (muted) return;

    final now = DateTime.now();
    for (var day = 0; day < days.length; day++) {
      if (days[day].length < 2) continue;
      final fajr = days[day][0];
      final maghrib = days[day][1];
      final hijri = adjustedHijriForDate(fajr, hijriDayOffset: hijriDayOffset);
      if (hijri.hMonth != 9) continue;

      final suhoorTime = fajr.subtract(Duration(minutes: suhoorLeadMinutes));
      final iftarTime = maghrib.subtract(Duration(minutes: iftarLeadMinutes));

      if (suhoorEnabled && suhoorTime.isAfter(now)) {
        await _scheduleNotification(
          id: 3000 + day * 2,
          title: tx('موعد السحور'),
          body: tr('اقترب موعد الإمساك، استعد للسحور.', 'Suhoor reminder: prepare before Fajr.'),
          scheduledTime: suhoorTime,
        );
      }
      if (iftarEnabled && iftarTime.isAfter(now)) {
        await _scheduleNotification(
          id: 3001 + day * 2,
          title: tx('موعد الإفطار'),
          body: tr('اقترب موعد الإفطار، تقبل الله صيامكم.', 'Iftar is approaching. May your fast be accepted.'),
          scheduledTime: iftarTime,
        );
      }
    }
  }

  static Future<void> _scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    bool isAdhan = false,
  }) async {
    final adhanId = selectedAdhan.id;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        isAdhan ? 'moathni_adhan_v3_$adhanId' : 'moathni_fasting_v2',
        isAdhan ? 'الأذان' : 'تنبيهات الصيام',
        channelDescription: isAdhan ? 'تنبيهات أوقات الأذان' : 'تذكيرات الصيام',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        visibility: NotificationVisibility.public,
        audioAttributesUsage: isAdhan
            ? AudioAttributesUsage.alarm
            : AudioAttributesUsage.notification,
        sound: isAdhan
            ? RawResourceAndroidNotificationSound(adhanId)
            : null,
        playSound: true,
        actions: [
          AndroidNotificationAction(
            'dismiss',
            isAdhan ? tr('إيقاف الأذان', 'Stop adhan') : tr('تجاهل', 'Dismiss'),
            cancelNotification: true,
          ),
        ],
      ),
    );

    Future<void> schedule(AndroidScheduleMode mode) =>
        _notificationsPlugin.zonedSchedule(
          id,
          title,
          body,
          tz.TZDateTime.from(scheduledTime, tz.local),
          details,
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (_) {
      // عند عدم منح صلاحية المنبهات الدقيقة
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  /// إشعار تجريبي بعد ١٠ ثوانٍ لاختبار مسار الجدولة نفسه. يرجع نص الخطأ إن وجد.
  static Future<String?> scheduleTestAdhan() async {
    try {
      await _configureLocalTimeZone();
      await _scheduleNotification(
        id: 999,
        title: tx('موذني'),
        body: tr('تجربة إشعار الأذان', 'Adhan notification test'),
        scheduledTime: DateTime.now().add(const Duration(seconds: 10)),
        isAdhan: true,
      );
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  static Future<int> pendingCount() async =>
      (await _notificationsPlugin.pendingNotificationRequests()).length;
}
