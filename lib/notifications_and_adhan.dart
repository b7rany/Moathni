import 'app_settings.dart';
import 'package:audioplayers/audioplayers.dart';
import 'arabic_format.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class AdhanAndFastingService {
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

    await _notificationsPlugin.initialize(initSettings);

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

  static Future<void> scheduleAdjustedPrayers({
    required DateTime fajr,
    required DateTime dhuhr,
    required DateTime asr,
    required DateTime maghrib,
    required DateTime isha,
  }) async {
    await _configureLocalTimeZone();

    final items = [
      {'id': 101, 'title': tx('أذان الفجر'), 'time': fajr},
      {'id': 102, 'title': tx('أذان الظهر'), 'time': dhuhr},
      {'id': 103, 'title': tx('أذان العصر'), 'time': asr},
      {'id': 104, 'title': tx('أذان المغرب'), 'time': maghrib},
      {'id': 105, 'title': tx('أذان العشاء'), 'time': isha},
    ];

    final now = DateTime.now();

    for (final item in items) {
      final int id = item['id'] as int;
      final DateTime time = item['time'] as DateTime;
      await _notificationsPlugin.cancel(id);

      if (time.isAfter(now)) {
        await _scheduleNotification(
          id: id,
          title: tx('مؤذني'),
          body: tr('حان الآن وقت ${item['title']}', 'It is time: ${item['title']}'),
          scheduledTime: time,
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
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'moathni_channel_id',
      'تنبيهات مؤذني',
      channelDescription: 'تنبيهات أوقات الصلاة والصيام',
      importance: Importance.max,
      priority: Priority.high,
      sound: RawResourceAndroidNotificationSound('adhan'),
      playSound: true,
    );

    const details = NotificationDetails(android: androidDetails);

    await _notificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(scheduledTime, tz.local),
      details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }
}
