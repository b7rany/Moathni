import 'app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';
import 'arabic_format.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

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
    await androidPlugin?.requestNotificationsPermission();
    await androidPlugin?.requestExactAlarmsPermission();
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

  static Future<void> playAdhanPreview() async {
    try {
      await _audioPlayer.stop();
      await _audioPlayer.play(AssetSource('adhan.mp3'));
      _isPlayingAdhan = true;
      _audioPlayer.onPlayerComplete.listen((_) {
        _isPlayingAdhan = false;
      });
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
        await _scheduleNotification(
          id: id,
          title: tx('موذني'),
          body: tr('حان الآن وقت $name', 'It is time: $name'),
          scheduledTime: days[day][i],
          isAdhan: true,
        );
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

  static Future<void> _scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    bool isAdhan = false,
  }) async {
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        isAdhan ? 'moathni_adhan_v2' : 'moathni_fasting_v2',
        isAdhan ? 'الأذان' : 'تنبيهات الصيام',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        visibility: NotificationVisibility.public,
        audioAttributesUsage: isAdhan
            ? AudioAttributesUsage.alarm
            : AudioAttributesUsage.notification,
        sound: isAdhan
            ? const RawResourceAndroidNotificationSound('adhan')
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
}
