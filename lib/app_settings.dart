import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// رقم الإصدار المعتمد للتطبيق.
const String appVersion = '1.1.0';

/// إعدادات المظهر واللغة (تلقائي يتبع إعدادات الهاتف)
class AppSettings extends ChangeNotifier with WidgetsBindingObserver {
  String theme = 'system'; // system | light | dark
  String lang = 'system'; // system | ar | en
  String adhanId = 'adhan_wadie'; // اسم ملف الأذان المختار بدون الامتداد
  String? customAdhanPath; // ملف أذان اختاره المستخدم من الاستديو

  bool get isEn => lang == 'system'
      ? WidgetsBinding.instance.platformDispatcher.locale.languageCode != 'ar'
      : lang == 'en';

  ThemeMode get themeMode => theme == 'dark'
      ? ThemeMode.dark
      : theme == 'light'
          ? ThemeMode.light
          : ThemeMode.system;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    theme = p.getString('app_theme') ?? 'system';
    lang = p.getString('app_lang') ?? 'system';
    adhanId = p.getString('adhan_id') ?? 'adhan_wadie';
    customAdhanPath = p.getString('custom_adhan_path');
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> set({String? newTheme, String? newLang}) async {
    theme = newTheme ?? theme;
    lang = newLang ?? lang;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString('app_theme', theme);
    await p.setString('app_lang', lang);
  }

  Future<void> setCustomAdhanPath(String path) async {
    customAdhanPath = path;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString('custom_adhan_path', path);
  }

  Future<void> setAdhan(String id) async {
    adhanId = id;
    notifyListeners(); // يعيد جدولة التنبيهات بالأذان الجديد
    final p = await SharedPreferences.getInstance();
    await p.setString('adhan_id', id);
  }

  @override
  void didChangeLocales(List<Locale>? locales) => notifyListeners();
}

final appSettings = AppSettings();

String tr(String ar, String en) => appSettings.isEn ? en : ar;

/// ترجمة نص ثابت مفتاحه العربي
String tx(String ar) => appSettings.isEn ? (_en[ar] ?? ar) : ar;

const Map<String, String> _en = {
  'تنبيه': 'Alerts',
  'موذني': "Moathni",
  'الصلاة': "Prayer",
  'القبلة': "Qibla",
  'الأذكار': "Adhkar",
  'التقويم والصيام': "Calendar",
  'الإعدادات': "Settings",
  'تحديث الموقع والمنطقة': "Update location",
  'الفجر': "Fajr",
  'الشروق': "Sunrise",
  'الظهر': "Dhuhr",
  'العصر': "Asr",
  'المغرب': "Maghrib",
  'العشاء': "Isha",
  'تجربة صوت الأذان': "Test adhan",
  'إيقاف': "Stop",
  'مكة المكرمة، السعودية': "Makkah, Saudi Arabia",
  'جاري تحديد الموقع...': "Locating...",
  'جاري تحديث الموقع الجغرافي...': "Updating location...",
  'GPS متوقف — يتم استخدام آخر موقع محفوظ': "GPS off — using saved location",
  'صلاحية الموقع غير مفعلة — آخر موقع محفوظ': "No location permission — using saved location",
  'تم الضبط حسب موقعك الحالي': "Set to your current location",
  'تعذر التحديث الآن — يتم استخدام آخر موقع': "Update failed — using last location",
  'أم القرى': "Umm al-Qura",
  'رابطة العالم الإسلامي': "Muslim World League",
  'الهيئة المصرية العامة للمساحة': "Egyptian Authority",
  'جامعة العلوم الإسلامية بكراتشي': "Karachi",
  'الجمعية الإسلامية لأمريكا الشمالية (ISNA)': "ISNA",
  'دبي': "Dubai",
  'الكويت': "Kuwait",
  'قطر': "Qatar",
  'سنغافورة': "Singapore",
  'الجمهور (شافعي، مالكي، حنبلي)': "Majority (Shafi, Maliki, Hanbali)",
  'الحنفي': "Hanafi",
  'لا يوجد صيام سنة محدد ليوم غد.': "No sunnah fast tomorrow.",
  'التاريخ الهجري والميلادي اليوم': "Today's date",
  'تنبيه الصيام ليوم غد': "Tomorrow's fasting",
  'تنبيه صيام الأيام البيض (١٣، ١٤، ١٥)': "White days reminder (13, 14, 15)",
  'تذكير مساء اليوم السابق للأيام البيض': "Reminder the evening before",
  'تنبيه صيام الاثنين والخميس': "Monday & Thursday reminder",
  'تذكير مساء الأحد والأربعاء الساعة ٨:٠٠ م': "Sunday & Wednesday at 8:00 PM",
  'إصلاح فارق الأيام بين الهجري والميلادي': "Hijri date correction",
  'اضبط فارق الأيام (من ناقص ٢ إلى زائد ٢) لمطابقة التاريخ الهجري مع الرؤية أو التقويم المعتمد.': "Adjust from -2 to +2 days to match your calendar.",
  'تعديل التاريخ الهجري:': "Hijri offset:",
  'إنقاص يوم هجري': "Minus one day",
  'إضافة يوم هجري': "Plus one day",
  'طريقة حساب أوقات الصلاة': "Calculation method",
  'المذهب الفقهي (حساب وقت العصر)': "Madhab (Asr time)",
  'تعديل دقائق كل صلاة (احتياط)': "Prayer minute offsets",
  'إعادة للـ ٠': "Reset",
  'أضف أو أنقص دقائق لمطابقة توقيت مدينتك أو مساجد منطقتك.': "Match your local mosque times.",
  'إنقاص دقيقة': "Minus a minute",
  'إضافة دقيقة': "Plus a minute",
  'تصميم وبرمجة': "Design & development",
  'طارق البحراني': "Tariq Al-Bahrani",
  'الاصدار V 1.0.0': "Version 1.0.0",
  'تعذر الوصول إلى مستشعر البوصلة في هذا الجهاز.': "Compass sensor unavailable.",
  'مستشعر البوصلة غير معاير حالياً.\nحرّك الهاتف في الهواء على شكل رقم (٨) بعيداً عن المغناطيس أو المعادن.': "Calibrate the compass: move the phone in a figure 8, away from metal.",
  'أنت الآن مواجِه للقبلة بدقة': "You are facing the Qibla",
  'أمام الهاتف': "Phone front",
  'الكعبة': "Kaaba",
  'أبقِ الهاتف مستوياً أفقياً وأدره حتى يشير السهم إلى الأعلى.': "Hold the phone flat and turn until the arrow points up.",
  'الصباح والمساء': "Morning & Evening",
  'السبحة الإلكترونية': "Tasbih",
  'أذكار الصباح': "Morning",
  'أذكار المساء': "Evening",
  'يُستحب بعد الفجر وحتى الشروق': "After Fajr until sunrise",
  'يُستحب بعد العصر وحتى الليل': "After Asr until night",
  'تصفير القسم': "Reset section",
  'تصفير الكل': "Reset all",
  'اكتمل ✓': "Done ✓",
  'تم تصفير أذكار الصباح': "Morning adhkar reset",
  'تم تصفير أذكار المساء': "Evening adhkar reset",
  'تم تصفير جميع أذكار الصباح والمساء': "All adhkar reset",
  'تم تصفير عداد السبحة الإلكترونية': "Tasbih counter reset",
  'اختر الذكر': "Choose dhikr",
  'هدف الدورة': "Cycle target",
  'مفتوح': "Open",
  'سبّح الآن': "Count",
  'تصفير': "Reset",
  'يُستحب الإكثار منها في الصباح والمساء': "Recommended often, morning and evening",
  'أذان الفجر': "Fajr adhan",
  'أذان الظهر': "Dhuhr adhan",
  'أذان العصر': "Asr adhan",
  'أذان المغرب': "Maghrib adhan",
  'أذان العشاء': "Isha adhan",
  'تذكير صيام السنة': "Sunnah fasting reminder",
  'تذكير الأيام البيض': "White days reminder",
  'الاثنين': "Monday",
  'الخميس': "Thursday",
};
