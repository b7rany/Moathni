import 'app_settings.dart';

/// تنسيق عربي للأرقام والتواريخ والأوقات
String arabicDigits(Object value) => appSettings.isEn
    ? value.toString()
    : value.toString().replaceAllMapped(
    RegExp(r'[0-9]'), (m) => '٠١٢٣٤٥٦٧٨٩'[int.parse(m[0]!)]);

const _hijriMonths = [
  'محرم', 'صفر', 'ربيع الأول', 'ربيع الآخر', 'جمادى الأولى', 'جمادى الآخرة',
  'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة',
];

const _months = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

const _weekdays = [
  'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد',
];

const _hijriEn = [
  'Muharram', 'Safar', 'Rabi I', 'Rabi II', 'Jumada I', 'Jumada II',
  'Rajab', 'Shaban', 'Ramadan', 'Shawwal', 'Dhu al-Qadah', 'Dhu al-Hijjah',
];
const _monthsEn = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _weekdaysEn = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
];

String hijriMonthName(int month) =>
    (appSettings.isEn ? _hijriEn : _hijriMonths)[month - 1];

String arabicWeekday(DateTime d) =>
    (appSettings.isEn ? _weekdaysEn : _weekdays)[d.weekday - 1];

String arabicDate(DateTime d) =>
    arabicDigits('${d.day} ${(appSettings.isEn ? _monthsEn : _months)[d.month - 1]} ${d.year}');

String arabicTime(DateTime d) {
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  final period = d.hour < 12 ? tr('ص', 'AM') : tr('م', 'PM');
  return arabicDigits('${hour.toString().padLeft(2, '0')}:$minute $period');
}
