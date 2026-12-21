import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settings = AppSettings();
  await settings.load();

  final prefs = await SharedPreferences.getInstance();
  final hasAccount =
      await _secureStorage.read(key: 'password_hash') != null;
  final loggedIn = hasAccount && (prefs.getBool('logged_in') ?? false);

  runApp(
    StudyPlannerApp(
      settings: settings,
      initiallyLoggedIn: loggedIn,
      hasAccount: hasAccount,
    ),
  );
}

// =====================================================
// ابزارهای عمومی
// =====================================================

String normalizeDigits(String input) {
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  const ar = '٠١٢٣٤٥٦٧٨٩';

  var result = input;
  for (var i = 0; i < 10; i++) {
    result = result.replaceAll(fa[i], '$i');
    result = result.replaceAll(ar[i], '$i');
  }
  return result;
}

String normalizePersian(String input) {
  return normalizeDigits(input)
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll('\u200c', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();
}

int? timeToMinutes(String value) {
  final normalized = normalizeDigits(value).trim();
  final match =
      RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(normalized);

  if (match == null) return null;

  return int.parse(match.group(1)!) * 60 +
      int.parse(match.group(2)!);
}

bool isValidIranianPhone(String value) {
  final phone = normalizeDigits(value).replaceAll(' ', '').trim();
  return RegExp(r'^09\d{9}$').hasMatch(phone);
}

bool isValidNationalId(String value) {
  final code = normalizeDigits(value).replaceAll(' ', '').trim();

  if (!RegExp(r'^\d{10}$').hasMatch(code)) return false;
  if (RegExp(r'^(\d)\1{9}$').hasMatch(code)) return false;

  final digits = code.split('').map(int.parse).toList();
  final check = digits[9];

  var sum = 0;
  for (var i = 0; i < 9; i++) {
    sum += digits[i] * (10 - i);
  }

  final remainder = sum % 11;
  return remainder < 2
      ? check == remainder
      : check == 11 - remainder;
}

String? validatePassword(String? value) {
  final password = value ?? '';

  if (password.runes.length < 8) {
    return 'رمز باید حداقل ۸ کاراکتر باشد';
  }

  if (!RegExp(r'[A-Za-z\u0600-\u06FF]').hasMatch(password)) {
    return 'حداقل یک حرف لازم است';
  }

  if (!RegExp(r'[0-9۰-۹٠-٩]').hasMatch(password)) {
    return 'حداقل یک عدد لازم است';
  }

  if (!RegExp(r'[^A-Za-z0-9\u0600-\u06FF۰-۹٠-٩\s]')
      .hasMatch(password)) {
    return 'حداقل یک کاراکتر ویژه لازم است';
  }

  return null;
}

int gregorianDayNumber(DateTime date) {
  final utc = DateTime.utc(date.year, date.month, date.day);
  return utc.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
}

int daysBetweenGregorian(DateTime first, DateTime second) {
  return gregorianDayNumber(second) - gregorianDayNumber(first);
}

// =====================================================
// تنظیمات برنامه
// =====================================================

class AppSettings extends ChangeNotifier {
  bool isDarkMode = false;
  double fontSize = 16;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();

    isDarkMode = prefs.getBool('dark_mode') ?? false;
    fontSize = (prefs.getDouble('font_size') ?? 16)
        .clamp(12, 24)
        .toDouble();
  }

  Future<void> setDarkMode(bool value) async {
    isDarkMode = value;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dark_mode', value);
  }

  Future<void> setFontSize(double value) async {
    fontSize = value.clamp(12, 24).toDouble();
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('font_size', fontSize);
  }
}

// =====================================================
// الگوریتم دقیق‌تر تقویم جلالی
// روش Break Years
// =====================================================

class JalaliDate {
  final int year;
  final int month;
  final int day;

  const JalaliDate(this.year, this.month, this.day);

  static const List<int> _breaks = [
    -61, 9, 38, 199, 426, 686, 756, 818, 1111, 1181,
    1210, 1635, 2060, 2097, 2192, 2262, 2324, 2394,
    2456, 3178,
  ];

  static int _div(int a, int b) => a ~/ b;

  static int _mod(int a, int b) => a - _div(a, b) * b;

  static bool _isSupportedYear(int year) {
    return year >= _breaks.first && year < _breaks.last;
  }

  static ({int leap, int gy, int march}) _jalCal(int jy) {
    if (!_isSupportedYear(jy)) {
      throw RangeError(
        'سال $jy خارج از محدوده پشتیبانی الگوریتم جلالی است.',
      );
    }

    final gy = jy + 621;
    var leapJ = -14;
    var jp = _breaks.first;
    var jump = 0;

    for (var i = 1; i < _breaks.length; i++) {
      final jm = _breaks[i];
      jump = jm - jp;

      if (jy < jm) break;

      leapJ += _div(jump, 33) * 8 +
          _div(_mod(jump, 33), 4);

      jp = jm;
    }

    var n = jy - jp;

    leapJ += _div(n, 33) * 8 +
        _div(_mod(n, 33) + 3, 4);

    if (_mod(jump, 33) == 4 && jump - n == 4) {
      leapJ++;
    }

    final leapG = _div(gy, 4) -
        _div((_div(gy, 100) + 1) * 3, 4) -
        150;

    final march = 20 + leapJ - leapG;

    if (jump - n < 6) {
      n = n - jump + _div(jump + 4, 33) * 33;
    }

    var leap = _mod(_mod(n + 1, 33) - 1, 4);
    if (leap == -1) leap = 4;

    return (leap: leap, gy: gy, march: march);
  }

  static bool isLeap(int year) {
    return _jalCal(year).leap == 0;
  }

  static int monthLength(int year, int month) {
    if (month < 1 || month > 12) {
      throw RangeError('ماه شمسی باید بین ۱ تا ۱۲ باشد.');
    }

    if (month <= 6) return 31;
    if (month <= 11) return 30;

    return isLeap(year) ? 30 : 29;
  }

  static bool isValid(int year, int month, int day) {
    if (!_isSupportedYear(year)) return false;
    if (month < 1 || month > 12) return false;
    if (day < 1) return false;

    return day <= monthLength(year, month);
  }

  static int _gregorianToDayNumber(int gy, int gm, int gd) {
    var d = _div(
      (gy + _div(gm - 8, 6) + 100100) * 1461,
      4,
    );

    d += _div(
      153 * _mod(gm + 9, 12) + 2,
      5,
    );

    d += gd - 34840408;

    d -= _div(
      _div(gy + 100100 + _div(gm - 8, 6), 100) * 3,
      4,
    );

    return d;
  }

  static List<int> _dayNumberToGregorian(int jdn) {
    var j = 4 * jdn + 139361631;

    j += _div(
      _div(4 * jdn + 183187720, 146097) * 3,
      4,
    ) * 4;

    final i = _div(_mod(j, 1461), 4) * 5 + 308;

    final gd = _div(_mod(i, 153), 5) + 1;
    final gm = _mod(_div(i, 153), 12) + 1;
    final gy = _div(j, 1461) - 100100 + _div(8 - gm, 6);

    return [gy, gm, gd];
  }

  static int _jalaliToDayNumber(int jy, int jm, int jd) {
    if (!isValid(jy, jm, jd)) {
      throw ArgumentError('تاریخ شمسی نامعتبر است.');
    }

    final cal = _jalCal(jy);
    final firstDay = _gregorianToDayNumber(
      cal.gy,
      3,
      cal.march,
    );

    final monthOffset = jm <= 7
        ? (jm - 1) * 31
        : 186 + (jm - 7) * 30;

    return firstDay + monthOffset + jd - 1;
  }

  static List<int> _dayNumberToJalali(int jdn) {
    final gregorian = _dayNumberToGregorian(jdn);

    var jy = gregorian[0] - 621;
    final cal = _jalCal(jy);

    final firstDay = _gregorianToDayNumber(
      cal.gy,
      3,
      cal.march,
    );

    var k = jdn - firstDay;

    if (k >= 0) {
      if (k <= 185) {
        final jm = 1 + _div(k, 31);
        final jd = _mod(k, 31) + 1;
        return [jy, jm, jd];
      }

      k -= 186;
    } else {
      jy--;
      k += 179;

      if (_jalCal(jy).leap == 1) {
        k++;
      }
    }

    final jm = 7 + _div(k, 30);
    final jd = _mod(k, 30) + 1;

    return [jy, jm, jd];
  }

  factory JalaliDate.fromGregorian(DateTime date) {
    final jdn = _gregorianToDayNumber(
      date.year,
      date.month,
      date.day,
    );

    final result = _dayNumberToJalali(jdn);

    return JalaliDate(
      result[0],
      result[1],
      result[2],
    );
  }

  DateTime toGregorian() {
    final jdn = _jalaliToDayNumber(year, month, day);
    final result = _dayNumberToGregorian(jdn);

    return DateTime.utc(
      result[0],
      result[1],
      result[2],
    );
  }

  static JalaliDate? tryParse(String input) {
    final normalized = normalizeDigits(input.trim());

    final match = RegExp(
      r'^(\d{1,4})[\/\-](\d{1,2})[\/\-](\d{1,2})$',
    ).firstMatch(normalized);

    if (match == null) return null;

    final y = int.tryParse(match.group(1)!);
    final m = int.tryParse(match.group(2)!);
    final d = int.tryParse(match.group(3)!);

    if (y == null || m == null || d == null) return null;
    if (!isValid(y, m, d)) return null;

    return JalaliDate(y, m, d);
  }

  String format() {
    return '${year.toString().padLeft(4, '0')}/'
        '${month.toString().padLeft(2, '0')}/'
        '${day.toString().padLeft(2, '0')}';
  }

  @override
  String toString() => format();

  @override
  bool operator ==(Object other) {
    return other is JalaliDate &&
        year == other.year &&
        month == other.month &&
        day == other.day;
  }

  @override
  int get hashCode => Object.hash(year, month, day);
}

// =====================================================
// رمز عبور: PBKDF2-HMAC-SHA256
// =====================================================

class PasswordHasher {
  static const int iterations = 120000;
  static const int keyLength = 32;
  static const int saltLength = 16;

  static Future<List<int>> _pbkdf2(
    String password,
    List<int> salt,
  ) async {
    final passwordBytes = utf8.encode(password);
    final hmac = Hmac(sha256, passwordBytes);

    final blockInput = <int>[
      ...salt,
      0,
      0,
      0,
      1,
    ];

    var u = hmac.convert(blockInput).bytes;
    final result = List<int>.from(u);

    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;

      for (var j = 0; j < result.length; j++) {
        result[j] ^= u[j];
      }

      if (i % 2000 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    return result.take(keyLength).toList();
  }

  static Future<void> save(String password) async {
    final random = Random.secure();

    final salt = List<int>.generate(
      saltLength,
      (_) => random.nextInt(256),
    );

    final derivedKey = await _pbkdf2(password, salt);

    await _secureStorage.write(
      key: 'password_salt',
      value: base64Encode(salt),
    );

    await _secureStorage.write(
      key: 'password_hash',
      value: base64Encode(derivedKey),
    );

    await _secureStorage.write(
      key: 'password_iterations',
      value: iterations.toString(),
    );
  }

  static Future<bool> verify(String password) async {
    final saltText =
        await _secureStorage.read(key: 'password_salt');
    final hashText =
        await _secureStorage.read(key: 'password_hash');
    final iterationsText =
        await _secureStorage.read(key: 'password_iterations');

    if (saltText == null || hashText == null) return false;

    try {
      final salt = base64Decode(saltText);
      final expected = base64Decode(hashText);
      final actual = await _pbkdf2(password, salt);

      if (actual.length != expected.length) return false;

      var difference = 0;
      for (var i = 0; i < actual.length; i++) {
        difference |= actual[i] ^ expected[i];
      }

      return difference == 0;
    } catch (_) {
      return false;
    }
  }

  static Future<void> delete() async {
    await _secureStorage.delete(key: 'password_salt');
    await _secureStorage.delete(key: 'password_hash');
    await _secureStorage.delete(key: 'password_iterations');
  }
}

// =====================================================
// ذخیره و بازیابی داده‌های JSON
// =====================================================

class JsonStore {
  static Future<List<T>> readList<T>(
    String key,
    T Function(Map<String, dynamic>) fromJson,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);

    if (raw == null || raw.trim().isEmpty) {
      return <T>[];
    }

    dynamic decoded;

    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return <T>[];
    }

    if (decoded is! List) return <T>[];

    final result = <T>[];

    for (final item in decoded) {
      if (item is! Map) continue;

      try {
        result.add(
          fromJson(Map<String, dynamic>.from(item)),
        );
      } catch (_) {
        // رکورد خراب نباید مانع بازیابی بقیه اطلاعات شود.
      }
    }

    return result;
  }

  static Future<void> writeList<T>(
    String key,
    List<T> values,
    Map<String, dynamic> Function(T) toJson,
  ) async {
    final prefs = await SharedPreferences.getInstance();

    final encoded = jsonEncode(
      values.map(toJson).toList(),
    );

    await prefs.setString(key, encoded);
  }

  static Future<void> deleteAccountData() async {
    final prefs = await SharedPreferences.getInstance();

    const accountKeys = [
      'phone',
      'nationalId',
      'firstName',
      'lastName',
      'logged_in',
      'timetable',
      'exams',
    ];

    for (final key in accountKeys) {
      await prefs.remove(key);
    }

    await PasswordHasher.delete();
  }
}

// =====================================================
// مدل‌ها
// =====================================================

class ClassSlot {
  final String day;
  final String subject;
  final String start;
  final String end;

  const ClassSlot({
    required this.day,
    required this.subject,
    required this.start,
    required this.end,
  });

  Map<String, dynamic> toJson() => {
        'day': day,
        'subject': subject,
        'start': start,
        'end': end,
      };

  factory ClassSlot.fromJson(Map<String, dynamic> json) {
    return ClassSlot(
      day: (json['day'] ?? '').toString(),
      subject: (json['subject'] ?? '').toString(),
      start: (json['start'] ?? '').toString(),
      end: (json['end'] ?? '').toString(),
    );
  }
}

class ExamEntry {
  final String subject;
  final String date;
  final String topics;

  const ExamEntry({
    required this.subject,
    required this.date,
    required this.topics,
  });

  Map<String, dynamic> toJson() => {
        'subject': subject,
        'date': date,
        'topics': topics,
      };

  factory ExamEntry.fromJson(Map<String, dynamic> json) {
    return ExamEntry(
      subject: (json['subject'] ?? '').toString(),
      date: (json['date'] ?? '').toString(),
      topics: (json['topics'] ?? '').toString(),
    );
  }
}

class QuizQuestion {
  final String question;
  final List<String> options;
  final int correctIndex;

  const QuizQuestion({
    required this.question,
    required this.options,
    required this.correctIndex,
  });

  Map<String, dynamic> toJson() => {
        'question': question,
        'options': options,
        'correctIndex': correctIndex,
      };

  factory QuizQuestion.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];

    final options = rawOptions is List
        ? rawOptions.map((e) => e.toString()).toList()
        : <String>[];

    final rawIndex = json['correctIndex'];
    final index = rawIndex is int ? rawIndex : 0;

    return QuizQuestion(
      question: (json['question'] ?? '').toString(),
      options: options,
      correctIndex: index >= 0 && index < options.length ? index : 0,
    );
  }
}

// =====================================================
// قالب ظاهری
// =====================================================

class AppTheme {
  static const primary = Color(0xFF2563EB);

  static ThemeData light(double fontSize) {
    return _build(Brightness.light, fontSize);
  }

  static ThemeData dark(double fontSize) {
    return _build(Brightness.dark, fontSize);
  }

  static ThemeData _build(
    Brightness brightness,
    double fontSize,
  ) {
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: brightness,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: brightness == Brightness.light
          ? Colors.white
          : const Color(0xFF101827),
      appBarTheme: AppBarTheme(
        backgroundColor: brightness == Brightness.light
            ? Colors.white
            : const Color(0xFF101827),
        foregroundColor: scheme.primary,
        elevation: 0,
        centerTitle: true,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: brightness == Brightness.light
            ? const Color(0xFFEFF6FF)
            : const Color(0xFF1E293B),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      textTheme: ThemeData(brightness: brightness)
          .textTheme
          .apply(fontSizeFactor: fontSize / 16),
    );
  }
}// =====================================================
// برنامه اصلی
// =====================================================

class StudyPlannerApp extends StatelessWidget {
  final AppSettings settings;
  final bool initiallyLoggedIn;
  final bool hasAccount;

  const StudyPlannerApp({
    super.key,
    required this.settings,
    required this.initiallyLoggedIn,
    required this.hasAccount,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) {
        return MaterialApp(
          title: 'برنامه‌ریز مطالعه',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(settings.fontSize),
          darkTheme: AppTheme.dark(settings.fontSize),
          themeMode:
              settings.isDarkMode ? ThemeMode.dark : ThemeMode.light,
          locale: const Locale('fa'),
          supportedLocales: const [
            Locale('fa'),
            Locale('en'),
          ],
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: !hasAccount
                ? RegisterScreen(settings: settings)
                : initiallyLoggedIn
                    ? HomeShell(settings: settings)
                    : LoginScreen(settings: settings),
          ),
        );
      },
    );
  }
}

// =====================================================
// ثبت‌نام
// =====================================================

class RegisterScreen extends StatefulWidget {
  final AppSettings settings;

  const RegisterScreen({super.key, required this.settings});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _nationalId = TextEditingController();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _password = TextEditingController();

  bool _obscure = true;
  bool _saving = false;

  @override
  void dispose() {
    _phone.dispose();
    _nationalId.dispose();
    _firstName.dispose();
    _lastName.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    try {
      final prefs = await SharedPreferences.getInstance();

      await PasswordHasher.save(_password.text);

      await prefs.setString('phone', normalizeDigits(_phone.text.trim()));
      await prefs.setString(
        'nationalId',
        normalizeDigits(_nationalId.text.trim()),
      );
      await prefs.setString('firstName', _firstName.text.trim());
      await prefs.setString('lastName', _lastName.text.trim());
      await prefs.setBool('logged_in', true);

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => HomeShell(settings: widget.settings),
        ),
        (_) => false,
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ذخیره اطلاعات انجام نشد؛ دوباره تلاش کنید.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType keyboard = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboard,
      textDirection: TextDirection.rtl,
      decoration: InputDecoration(labelText: label),
      validator: validator,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 20),
                    Text(
                      'ثبت‌نام',
                      style: Theme.of(context)
                          .textTheme
                          .headlineMedium
                          ?.copyWith(
                            color: AppTheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 8),
                    const Text('برای شروع اطلاعات خود را وارد کنید'),
                    const SizedBox(height: 28),
                    _field(
                      _firstName,
                      'نام',
                      validator: (v) =>
                          v == null || v.trim().isEmpty
                              ? 'نام را وارد کنید'
                              : null,
                    ),
                    const SizedBox(height: 14),
                    _field(
                      _lastName,
                      'نام خانوادگی',
                      validator: (v) =>
                          v == null || v.trim().isEmpty
                              ? 'نام خانوادگی را وارد کنید'
                              : null,
                    ),
                    const SizedBox(height: 14),
                    _field(
                      _phone,
                      'شماره تلفن',
                      keyboard: TextInputType.phone,
                      validator: (v) =>
                          v == null || !isValidIranianPhone(v)
                              ? 'شماره معتبر نیست؛ مانند 09123456789'
                              : null,
                    ),
                    const SizedBox(height: 14),
                    _field(
                      _nationalId,
                      'کد ملی',
                      keyboard: TextInputType.number,
                      validator: (v) =>
                          v == null || !isValidNationalId(v)
                              ? 'کد ملی معتبر نیست'
                              : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _password,
                      obscureText: _obscure,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: 'رمز عبور',
                        helperText:
                            'حداقل ۸ کاراکتر: حرف، عدد و کاراکتر ویژه',
                        suffixIcon: IconButton(
                          tooltip:
                              _obscure ? 'نمایش رمز' : 'مخفی کردن رمز',
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_off
                                : Icons.visibility,
                          ),
                          onPressed: () {
                            setState(() => _obscure = !_obscure);
                          },
                        ),
                      ),
                      validator: validatePassword,
                    ),
                    const SizedBox(height: 26),
                    ElevatedButton(
                      onPressed: _saving ? null : _submit,
                      child: _saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                          : const Text('ثبت‌نام و ورود'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =====================================================
// ورود
// =====================================================

class LoginScreen extends StatefulWidget {
  final AppSettings settings;

  const LoginScreen({super.key, required this.settings});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();

  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_busy || !_formKey.currentState!.validate()) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final ok = await PasswordHasher.verify(_password.text);

      if (!mounted) return;

      if (!ok) {
        setState(() {
          _error = 'رمز عبور نادرست است.';
          _busy = false;
        });
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('logged_in', true);

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => HomeShell(settings: widget.settings),
        ),
        (_) => false,
      );
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _error = 'خطا در بررسی رمز عبور.';
        _busy = false;
      });
    }
  }

  Future<void> _resetAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذف حساب؟'),
          content: const Text(
            'اطلاعات حساب، برنامه کلاسی و امتحانات حذف می‌شوند. '
            'تنظیمات ظاهری برنامه حفظ خواهد شد.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('انصراف'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف حساب'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;

    try {
      await JsonStore.deleteAccountData();

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => RegisterScreen(settings: widget.settings),
        ),
        (_) => false,
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حذف حساب انجام نشد.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 20),
                    Text(
                      'ورود',
                      style: Theme.of(context)
                          .textTheme
                          .headlineMedium
                          ?.copyWith(
                            color: AppTheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 8),
                    const Text('برای ادامه رمز عبور خود را وارد کنید'),
                    const SizedBox(height: 28),
                    TextFormField(
                      controller: _password,
                      obscureText: _obscure,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: 'رمز عبور',
                        errorText: _error,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_off
                                : Icons.visibility,
                          ),
                          onPressed: () {
                            setState(() => _obscure = !_obscure);
                          },
                        ),
                      ),
                      validator: (v) =>
                          v == null || v.isEmpty
                              ? 'رمز را وارد کنید'
                              : null,
                    ),
                    const SizedBox(height: 26),
                    ElevatedButton(
                      onPressed: _busy ? null : _login,
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                          : const Text('ورود'),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _resetAccount,
                      child: const Text('فراموشی رمز / حذف حساب'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =====================================================
// پوسته اصلی برنامه
// =====================================================

class HomeShell extends StatefulWidget {
  final AppSettings settings;

  const HomeShell({super.key, required this.settings});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 1;

  @override
  Widget build(BuildContext context) {
    final pages = [
      SettingsTab(settings: widget.settings),
      const HomeTab(),
      const ExamPlanTab(),
      const QuizTab(),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          children: pages,
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _index,
          onTap: (value) => setState(() => _index = value),
          type: BottomNavigationBarType.fixed,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.settings_outlined),
              activeIcon: Icon(Icons.settings),
              label: 'تنظیمات',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home),
              label: 'خانه',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.event_note_outlined),
              activeIcon: Icon(Icons.event_note),
              label: 'امتحان',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.quiz_outlined),
              activeIcon: Icon(Icons.quiz),
              label: 'تست',
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================
// تنظیمات
// =====================================================

class SettingsTab extends StatefulWidget {
  final AppSettings settings;

  const SettingsTab({super.key, required this.settings});

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  String _userName = '';
  String _phone = '';

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    final prefs = await SharedPreferences.getInstance();

    if (!mounted) return;

    setState(() {
      _userName =
          '${prefs.getString('firstName') ?? ''} '
          '${prefs.getString('lastName') ?? ''}'.trim();

      _phone = prefs.getString('phone') ?? '';
    });
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('logged_in', false);

    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => LoginScreen(settings: widget.settings),
      ),
      (_) => false,
    );
  }

  Future<void> _showAccountDialog() async {
    final prefs = await SharedPreferences.getInstance();

    if (!mounted) return;

    final first = TextEditingController(
      text: prefs.getString('firstName') ?? '',
    );
    final last = TextEditingController(
      text: prefs.getString('lastName') ?? '',
    );
    final phone = TextEditingController(
      text: prefs.getString('phone') ?? '',
    );
    final nationalId = TextEditingController(
      text: prefs.getString('nationalId') ?? '',
    );

    final formKey = GlobalKey<FormState>();

    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('ویرایش حساب کاربری'),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: first,
                      decoration: const InputDecoration(labelText: 'نام'),
                      validator: (v) =>
                          v == null || v.trim().isEmpty
                              ? 'نام الزامی است'
                              : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: last,
                      decoration: const InputDecoration(
                        labelText: 'نام خانوادگی',
                      ),
                      validator: (v) =>
                          v == null || v.trim().isEmpty
                              ? 'نام خانوادگی الزامی است'
                              : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: phone,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'شماره تلفن',
                      ),
                      validator: (v) =>
                          v != null && isValidIranianPhone(v)
                              ? null
                              : 'شماره تلفن معتبر نیست',
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: nationalId,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'کد ملی',
                      ),
                      validator: (v) =>
                          v != null && isValidNationalId(v)
                              ? null
                              : 'کد ملی معتبر نیست',
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('انصراف'),
              ),
              ElevatedButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;

                  try {
                    await prefs.setString(
                      'firstName',
                      first.text.trim(),
                    );
                    await prefs.setString(
                      'lastName',
                      last.text.trim(),
                    );
                    await prefs.setString(
                      'phone',
                      normalizeDigits(phone.text.trim()),
                    );
                    await prefs.setString(
                      'nationalId',
                      normalizeDigits(nationalId.text.trim()),
                    );

                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext, true);
                    }
                  } catch (_) {
                    if (dialogContext.mounted) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(
                          content: Text('ذخیره اطلاعات ناموفق بود.'),
                        ),
                      );
                    }
                  }
                },
                child: const Text('ذخیره'),
              ),
            ],
          ),
        ),
      );

      if (saved == true) {
        await _loadUser();

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('اطلاعات حساب ذخیره شد'),
          ),
        );
      }
    } finally {
      first.dispose();
      last.dispose();
      phone.dispose();
      nationalId.dispose();
    }
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          color: AppTheme.primary,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تنظیمات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _section('حساب کاربری'),
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppTheme.primary,
                child: Icon(Icons.person, color: Colors.white),
              ),
              title: Text(
                _userName.isEmpty ? 'کاربر' : _userName,
              ),
              subtitle: Text(
                _phone.isEmpty
                    ? 'مشاهده و ویرایش اطلاعات حساب'
                    : _phone,
              ),
              trailing: const Icon(Icons.chevron_left),
              onTap: _showAccountDialog,
            ),
          ),
          const SizedBox(height: 24),
          _section('ظاهر برنامه'),
          SwitchListTile(
            title: const Text('حالت تیره'),
            value: widget.settings.isDarkMode,
            onChanged: widget.settings.setDarkMode,
          ),
          ListTile(
            title: const Text('اندازه متن'),
            subtitle: Slider(
              value: widget.settings.fontSize,
              min: 12,
              max: 24,
              divisions: 12,
              label: widget.settings.fontSize.round().toString(),
              onChanged: widget.settings.setFontSize,
            ),
          ),
          const SizedBox(height: 24),
          _section('درباره'),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('نسخه برنامه'),
            subtitle: Text('2.0.0'),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: _logout,
            icon: const Icon(Icons.logout),
            label: const Text('خروج از حساب'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        ],
      ),
    );
  }
}// =====================================================
// صفحه خانه و برنامه کلاسی
// =====================================================

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  static const List<String> _days = [
    'شنبه',
    'یکشنبه',
    'دوشنبه',
    'سه‌شنبه',
    'چهارشنبه',
    'پنجشنبه',
    'جمعه',
  ];

  final List<ClassSlot> _slots = [];
  final _formKey = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _start = TextEditingController();
  final _end = TextEditingController();

  String _day = 'شنبه';
  bool _loading = true;
  bool _saving = false;
  int? _editingIndex;

  Future<void> _saveQueue = Future<void>.value();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _subject.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final loaded = await JsonStore.readList<ClassSlot>(
        'timetable',
        ClassSlot.fromJson,
      );

      if (!mounted) return;

      setState(() {
        _slots
          ..clear()
          ..addAll(
            loaded.where((slot) {
              final start = timeToMinutes(slot.start);
              final end = timeToMinutes(slot.end);

              return _days.contains(slot.day) &&
                  slot.subject.trim().isNotEmpty &&
                  start != null &&
                  end != null &&
                  end > start;
            }),
          );

        _sortSlots();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('بازیابی برنامه کلاسی ناموفق بود.');
    }
  }

  void _sortSlots() {
    _slots.sort((a, b) {
      final dayCompare =
          _days.indexOf(a.day).compareTo(_days.indexOf(b.day));

      if (dayCompare != 0) return dayCompare;

      return (timeToMinutes(a.start) ?? 0)
          .compareTo(timeToMinutes(b.start) ?? 0);
    });
  }

  Future<void> _save() {
    final snapshot = _slots.map((e) => e).toList();

    _saveQueue = _saveQueue.then((_) async {
      await JsonStore.writeList<ClassSlot>(
        'timetable',
        snapshot,
        (slot) => slot.toJson(),
      );
    });

    return _saveQueue;
  }

  bool _hasOverlap({
    required String day,
    required int start,
    required int end,
    int? ignoredIndex,
  }) {
    for (var i = 0; i < _slots.length; i++) {
      if (i == ignoredIndex) continue;

      final slot = _slots[i];
      if (slot.day != day) continue;

      final oldStart = timeToMinutes(slot.start);
      final oldEnd = timeToMinutes(slot.end);

      if (oldStart == null || oldEnd == null) continue;

      if (start < oldEnd && end > oldStart) {
        return true;
      }
    }

    return false;
  }

  Future<void> _submitSlot() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    final start = timeToMinutes(_start.text);
    final end = timeToMinutes(_end.text);

    if (start == null || end == null || end <= start) {
      _message('ساعت پایان باید بعد از ساعت شروع باشد.');
      return;
    }

    if (_hasOverlap(
      day: _day,
      start: start,
      end: end,
      ignoredIndex: _editingIndex,
    )) {
      _message('این ساعت با یکی از کلاس‌های همان روز تداخل دارد.');
      return;
    }

    final slot = ClassSlot(
      day: _day,
      subject: _subject.text.trim(),
      start: _start.text.trim(),
      end: _end.text.trim(),
    );

    setState(() => _saving = true);

    try {
      setState(() {
        if (_editingIndex == null) {
          _slots.add(slot);
        } else {
          _slots[_editingIndex!] = slot;
        }

        _sortSlots();
        _clearForm();
      });

      await _save();

      if (!mounted) return;

      _message('برنامه با موفقیت ذخیره شد.');
    } catch (_) {
      if (!mounted) return;
      _message('ذخیره برنامه ناموفق بود.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _clearForm() {
    _subject.clear();
    _start.clear();
    _end.clear();
    _editingIndex = null;
  }

  void _editSlot(int index) {
    final slot = _slots[index];

    setState(() {
      _editingIndex = index;
      _day = slot.day;
      _subject.text = slot.subject;
      _start.text = slot.start;
      _end.text = slot.end;
    });
  }

  Future<void> _removeSlot(int index) async {
    final removed = _slots.removeAt(index);

    setState(() {});

    try {
      await _save();
      if (!mounted) return;
      _message('کلاس حذف شد.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _slots.insert(index, removed));
      _message('حذف کلاس ذخیره نشد.');
    }
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _buildPlan() {
    if (_slots.isEmpty) {
      return 'ابتدا کلاس‌های خود را وارد کنید.';
    }

    final byDay = <String, List<ClassSlot>>{};

    for (final slot in _slots) {
      byDay.putIfAbsent(slot.day, () => []).add(slot);
    }

    final buffer = StringBuffer(
      '📅 برنامه مطالعه پیشنهادی:\n\n',
    );

    for (final day in _days.where(byDay.containsKey)) {
      buffer.writeln('• $day:');

      for (final slot in byDay[day]!) {
        buffer.writeln(
          '   - ${slot.subject} '
          '(${slot.start} تا ${slot.end})',
        );
      }

      buffer.writeln('   ⇒ یک ساعت مرور و ۳۰ دقیقه تمرین');
      buffer.writeln();
    }

    buffer.writeln(
      '💡 زمان مطالعه آزاد را متناسب با وقت خود تنظیم کنید.',
    );

    return buffer.toString();
  }

  Future<void> _showPlan() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('برنامه مطالعه'),
          content: SingleChildScrollView(
            child: Text(_buildPlan()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('بستن'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('خانه')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'برنامه کلاسی خود را وارد کنید',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      DropdownButtonFormField<String>(
                        value: _day,
                        decoration: const InputDecoration(
                          labelText: 'روز',
                        ),
                        items: _days
                            .map(
                              (day) => DropdownMenuItem(
                                value: day,
                                child: Text(day),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _day = value);
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _subject,
                        decoration: const InputDecoration(
                          labelText: 'نام درس',
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                                ? 'نام درس را وارد کنید'
                                : null,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _start,
                              keyboardType: TextInputType.datetime,
                              textDirection: TextDirection.ltr,
                              decoration: const InputDecoration(
                                labelText: 'شروع',
                                hintText: '08:00',
                              ),
                              validator: (value) =>
                                  timeToMinutes(value ?? '') == null
                                      ? 'مثل 08:00'
                                      : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _end,
                              keyboardType: TextInputType.datetime,
                              textDirection: TextDirection.ltr,
                              decoration: const InputDecoration(
                                labelText: 'پایان',
                                hintText: '09:30',
                              ),
                              validator: (value) =>
                                  timeToMinutes(value ?? '') == null
                                      ? 'مثل 09:30'
                                      : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: _saving ? null : _submitSlot,
                        icon: Icon(
                          _editingIndex == null ? Icons.add : Icons.save,
                        ),
                        label: Text(
                          _editingIndex == null
                              ? 'افزودن به برنامه'
                              : 'ذخیره ویرایش',
                        ),
                      ),
                      if (_editingIndex != null)
                        TextButton(
                          onPressed: () {
                            setState(_clearForm);
                          },
                          child: const Text('لغو ویرایش'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                if (_slots.isNotEmpty) ...[
                  const Text(
                    'کلاس‌های ثبت‌شده',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ...List.generate(_slots.length, (index) {
                    final slot = _slots[index];

                    return Card(
                      child: ListTile(
                        title: Text(slot.subject),
                        subtitle: Text(
                          '${slot.day} • ${slot.start} تا ${slot.end}',
                        ),
                        leading: const Icon(Icons.menu_book_outlined),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'edit') {
                              _editSlot(index);
                            } else if (value == 'delete') {
                              _removeSlot(index);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text('ویرایش'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('حذف'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _showPlan,
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('ساخت برنامه مطالعه'),
                  ),
                ] else
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: Text('هنوز کلاسی ثبت نکرده‌اید.'),
                  ),
              ],
            ),
    );
  }
}

// =====================================================
// برنامه امتحانات
// =====================================================

class ExamPlanTab extends StatefulWidget {
  const ExamPlanTab({super.key});

  @override
  State<ExamPlanTab> createState() => _ExamPlanTabState();
}

class _ExamPlanTabState extends State<ExamPlanTab> {
  final List<ExamEntry> _exams = [];

  final _formKey = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _date = TextEditingController();
  final _topics = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  int? _editingIndex;

  Future<void> _saveQueue = Future<void>.value();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _subject.dispose();
    _date.dispose();
    _topics.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final loaded = await JsonStore.readList<ExamEntry>(
        'exams',
        ExamEntry.fromJson,
      );

      if (!mounted) return;

      setState(() {
        _exams
          ..clear()
          ..addAll(
            loaded.where(
              (exam) =>
                  exam.subject.trim().isNotEmpty &&
                  JalaliDate.tryParse(exam.date) != null,
            ),
          );

        _sortExams();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('بازیابی امتحانات ناموفق بود.');
    }
  }

  void _sortExams() {
    _exams.sort((a, b) {
      final first = JalaliDate.tryParse(a.date)!.toGregorian();
      final second = JalaliDate.tryParse(b.date)!.toGregorian();

      return first.compareTo(second);
    });
  }

  Future<void> _save() {
    final snapshot = _exams.toList();

    _saveQueue = _saveQueue.then((_) async {
      await JsonStore.writeList<ExamEntry>(
        'exams',
        snapshot,
        (exam) => exam.toJson(),
      );
    });

    return _saveQueue;
  }

  Future<void> _submitExam() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    final parsedDate = JalaliDate.tryParse(_date.text);

    if (parsedDate == null) {
      _message('تاریخ شمسی معتبر نیست.');
      return;
    }

    final exam = ExamEntry(
      subject: _subject.text.trim(),
      date: parsedDate.format(),
      topics: _topics.text.trim(),
    );

    setState(() => _saving = true);

    try {
      setState(() {
        if (_editingIndex == null) {
          _exams.add(exam);
        } else {
          _exams[_editingIndex!] = exam;
        }

        _sortExams();
        _clearForm();
      });

      await _save();

      if (!mounted) return;
      _message('امتحان ذخیره شد.');
    } catch (_) {
      if (!mounted) return;
      _message('ذخیره امتحان ناموفق بود.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _clearForm() {
    _subject.clear();
    _date.clear();
    _topics.clear();
    _editingIndex = null;
  }

  void _editExam(int index) {
    final exam = _exams[index];

    setState(() {
      _editingIndex = index;
      _subject.text = exam.subject;
      _date.text = exam.date;
      _topics.text = exam.topics;
    });
  }

  Future<void> _removeExam(int index) async {
    final removed = _exams.removeAt(index);

    setState(() {});

    try {
      await _save();

      if (!mounted) return;
      _message('امتحان حذف شد.');
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _exams.insert(index, removed);
        _sortExams();
      });

      _message('حذف امتحان ذخیره نشد.');
    }
  }

  void _message(String value) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value)),
    );
  }

  int _daysUntil(JalaliDate date) {
    final examDate = date.toGregorian();

    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);

    return daysBetweenGregorian(today, examDate);
  }

  String _buildExamPlan() {
    if (_exams.isEmpty) {
      return 'ابتدا امتحانات خود را وارد کنید.';
    }

    final sorted = [..._exams]
      ..sort((a, b) {
        return JalaliDate.tryParse(a.date)!
            .toGregorian()
            .compareTo(
              JalaliDate.tryParse(b.date)!.toGregorian(),
            );
      });

    final buffer = StringBuffer(
      '📚 برنامه مطالعه امتحانات:\n\n',
    );

    for (final exam in sorted) {
      final date = JalaliDate.tryParse(exam.date)!;
      final daysLeft = _daysUntil(date);

      final topicList = exam.topics
          .split(RegExp(r'[,،\n]+'))
          .map((topic) => topic.trim())
          .where((topic) => topic.isNotEmpty)
          .toList();

      buffer.writeln(
        '• ${exam.subject} — ${exam.date} (شمسی)',
      );

      if (daysLeft < 0) {
        buffer.writeln('   این تاریخ گذشته است.');
      } else if (daysLeft == 0) {
        buffer.writeln('   ⏳ امتحان امروز است.');
      } else {
        buffer.writeln('   ⏳ $daysLeft روز مانده');
      }

      if (topicList.isNotEmpty && daysLeft >= 0) {
        final perDay =
            (topicList.length / (daysLeft + 1)).ceil();

        buffer.writeln(
          '   📖 ${topicList.length} مبحث؛ '
          'حدود $perDay مبحث در روز',
        );
      }

      buffer.writeln('   مباحث: ${exam.topics}');
      buffer.writeln();
    }

    buffer.writeln(
      '💡 هر شب مرور کوتاه مطالب خوانده‌شده را در برنامه قرار دهید.',
    );

    return buffer.toString();
  }

  Future<void> _showPlan() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('برنامه امتحانات'),
          content: SingleChildScrollView(
            child: Text(_buildExamPlan()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('بستن'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('برنامه‌ریزی امتحان'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'امتحانات و مباحث خود را وارد کنید',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _subject,
                        decoration: const InputDecoration(
                          labelText: 'نام درس',
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                                ? 'نام درس را وارد کنید'
                                : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _date,
                        keyboardType: TextInputType.datetime,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'تاریخ امتحان (شمسی)',
                          hintText: '1405/03/25',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'تاریخ را وارد کنید';
                          }

                          if (JalaliDate.tryParse(value) == null) {
                            return 'تاریخ شمسی معتبر نیست';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _topics,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'مباحث (با ویرگول جدا کنید)',
                          hintText: 'فصل ۱، فصل ۲، فصل ۳',
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                                ? 'مباحث را وارد کنید'
                                : null,
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: _saving ? null : _submitExam,
                        icon: Icon(
                          _editingIndex == null
                              ? Icons.add
                              : Icons.save,
                        ),
                        label: Text(
                          _editingIndex == null
                              ? 'افزودن امتحان'
                              : 'ذخیره ویرایش',
                        ),
                      ),
                      if (_editingIndex != null)
                        TextButton(
                          onPressed: () {
                            setState(_clearForm);
                          },
                          child: const Text('لغو ویرایش'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                if (_exams.isNotEmpty) ...[
                  const Text(
                    'امتحانات ثبت‌شده',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ...List.generate(_exams.length, (index) {
                    final exam = _exams[index];
                    final daysLeft = _daysUntil(
                      JalaliDate.tryParse(exam.date)!,
                    );

                    return Card(
                      child: ListTile(
                        title: Text(exam.subject),
                        subtitle: Text(
                          '${exam.date}\n'
                          '${exam.topics}\n'
                          '${daysLeft < 0 ? 'گذشته' : daysLeft == 0 ? 'امروز' : '$daysLeft روز باقی‌مانده'}',
                        ),
                        isThreeLine: true,
                        leading: const Icon(Icons.event),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'edit') {
                              _editExam(index);
                            } else if (value == 'delete') {
                              _removeExam(index);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text('ویرایش'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('حذف'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _showPlan,
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('ساخت برنامه امتحان'),
                  ),
                ] else
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: Text('هنوز امتحانی ثبت نکرده‌اید.'),
                  ),
              ],
            ),
    );
  }
}// =====================================================
// تست‌ساز از PDF
// =====================================================

class QuizTab extends StatefulWidget {
  const QuizTab({super.key});

  @override
  State<QuizTab> createState() => _QuizTabState();
}

class _QuizTabState extends State<QuizTab> {
  String? _pdfText;
  String _fileName = '';

  final TextEditingController _topic = TextEditingController();
  final List<QuizQuestion> _questions = [];

  bool _loading = false;
  int? _selectedOption;
  int _currentQuestion = 0;
  int _correctCount = 0;
  bool _showResult = false;

  static const int _maxPdfBytes = 30 * 1024 * 1024;
  static const int _maxQuestions = 10;

  @override
  void dispose() {
    _topic.dispose();
    super.dispose();
  }

  void _msg(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _pickPdf() async {
    if (_loading) return;

    setState(() => _loading = true);

    PdfDocument? document;

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        withData: true,
      );

      if (!mounted) return;

      if (result == null || result.files.isEmpty) {
        return;
      }

      final file = result.files.first;

      if (file.size > _maxPdfBytes) {
        _msg('حجم فایل بیش از حد مجاز است. حداکثر حجم ۳۰ مگابایت است.');
        return;
      }

      final bytes = file.bytes;

      if (bytes == null || bytes.isEmpty) {
        _msg('فایل خوانده نشد.');
        return;
      }

      document = PdfDocument(inputBytes: bytes);

      final buffer = StringBuffer();
      final pageCount = document.pages.count;

      for (var i = 0; i < pageCount; i++) {
        if (!mounted) return;

        final extracted = PdfTextExtractor(document).extractText(
          startPageIndex: i,
          endPageIndex: i,
        );

        if (extracted.trim().isNotEmpty) {
          buffer.writeln(extracted);
        }

        // فرصت اجرای سایر کارهای رابط کاربری
        if (i % 5 == 0) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      final extractedText = _normalizePdfText(buffer.toString());

      if (!mounted) return;

      if (extractedText.isEmpty) {
        _msg(
          'متنی در PDF پیدا نشد. ممکن است فایل اسکن‌شده یا تصویری باشد.',
        );
        return;
      }

      setState(() {
        _pdfText = extractedText;
        _fileName = file.name;

        _questions.clear();
        _showResult = false;
        _currentQuestion = 0;
        _correctCount = 0;
        _selectedOption = null;
      });

      _msg('PDF با موفقیت خوانده شد.');
    } catch (_) {
      if (mounted) {
        _msg('خطا در خواندن فایل PDF. سالم بودن فایل را بررسی کنید.');
      }
    } finally {
      document?.dispose();

      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  String _normalizePdfText(String text) {
    return normalizeDigits(text)
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\u200c', ' ')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  List<String> _extractSentences(String text) {
    final parts = text.split(
      RegExp(r'(?<=[.!?؟؛])\s+|[\n]+'),
    );

    final result = <String>[];
    final seen = <String>{};

    for (final part in parts) {
      final sentence = part
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      if (sentence.length < 20) continue;

      final normalized = normalizePersian(sentence);

      if (seen.add(normalized)) {
        result.add(sentence);
      }
    }

    return result;
  }

  List<String> _extractWords(String text) {
    final matches = RegExp(
      r'[\u0600-\u06FFa-zA-Z0-9]{3,}',
    ).allMatches(text);

    final words = <String>[];
    final seen = <String>{};

    for (final match in matches) {
      final word = match.group(0)!.trim();
      final normalized = normalizePersian(word);

      if (normalized.length < 3) continue;

      if (seen.add(normalized)) {
        words.add(word);
      }
    }

    return words;
  }

  String? _replaceKeyword(String sentence, String keyword) {
    final normalizedSentence = normalizePersian(sentence);
    final normalizedKeyword = normalizePersian(keyword);

    if (normalizedKeyword.isEmpty ||
        !normalizedSentence.contains(normalizedKeyword)) {
      return null;
    }

    final escaped = RegExp.escape(keyword.trim());

    final pattern = RegExp(
      escaped,
      caseSensitive: false,
    );

    if (!pattern.hasMatch(sentence)) return null;

    return sentence.replaceFirst(pattern, '______');
  }

  List<String> _pickDistractors({
    required String correct,
    required List<String> keywords,
    required List<String> words,
  }) {
    final candidates = <String>[];
    final seen = <String>{};

    void addCandidate(String value) {
      final candidate = value.trim();
      final normalized = normalizePersian(candidate);
      final normalizedCorrect = normalizePersian(correct);

      if (candidate.length < 2) return;
      if (normalized == normalizedCorrect) return;
      if (normalized.isEmpty) return;
      if (normalized.contains(normalizedCorrect)) return;
      if (normalizedCorrect.contains(normalized)) return;

      if (seen.add(normalized)) {
        candidates.add(candidate);
      }
    }

    for (final keyword in keywords) {
      addCandidate(keyword);
    }

    for (final word in words) {
      addCandidate(word);
    }

    candidates.shuffle(Random.secure());

    return candidates.take(3).toList();
  }

  void _generateQuestions() {
    if (_pdfText == null || _pdfText!.isEmpty) {
      _msg('ابتدا یک PDF آپلود کنید.');
      return;
    }

    final rawTopic = _topic.text.trim();

    if (rawTopic.isEmpty) {
      _msg('مباحث را با ویرگول از هم جدا کنید.');
      return;
    }

    final keywords = rawTopic
        .split(RegExp(r'[,،\n]+'))
        .map((value) => value.trim())
        .where((value) => value.length >= 2)
        .toSet()
        .toList();

    if (keywords.isEmpty) {
      _msg('کلیدواژه معتبر وارد کنید.');
      return;
    }

    final sentences = _extractSentences(_pdfText!);
    final words = _extractWords(_pdfText!);

    final questions = <QuizQuestion>[];
    final usedSentences = <String>{};

    for (final keyword in keywords) {
      final normalizedKeyword = normalizePersian(keyword);

      for (final sentence in sentences) {
        if (questions.length >= _maxQuestions) break;

        final normalizedSentence = normalizePersian(sentence);

        if (!normalizedSentence.contains(normalizedKeyword)) {
          continue;
        }

        if (!usedSentences.add(normalizedSentence)) {
          continue;
        }

        final blanked = _replaceKeyword(sentence, keyword);

        if (blanked == null) continue;

        final distractors = _pickDistractors(
          correct: keyword,
          keywords: keywords,
          words: words,
        );

        if (distractors.length < 3) continue;

        final options = <String>[
          keyword,
          ...distractors,
        ];

        // اطمینان از یکتا بودن گزینه‌ها
        final uniqueOptions = <String>[];
        final uniqueNormalized = <String>{};

        for (final option in options) {
          final normalized = normalizePersian(option);

          if (uniqueNormalized.add(normalized)) {
            uniqueOptions.add(option);
          }
        }

        if (uniqueOptions.length != 4) continue;

        uniqueOptions.shuffle(Random.secure());

        final correctIndex = uniqueOptions.indexWhere(
          (option) =>
              normalizePersian(option) == normalizedKeyword,
        );

        if (correctIndex < 0) continue;

        questions.add(
          QuizQuestion(
            question: 'جای خالی را پر کنید:\n\n$blanked',
            options: uniqueOptions,
            correctIndex: correctIndex,
          ),
        );
      }

      if (questions.length >= _maxQuestions) break;
    }

    if (questions.isEmpty) {
      _msg(
        'سؤال مناسبی پیدا نشد. '
        'کلیدواژه‌ها را بررسی کنید یا مباحث بیشتری وارد کنید.',
      );
      return;
    }

    setState(() {
      _questions
        ..clear()
        ..addAll(questions);

      _currentQuestion = 0;
      _correctCount = 0;
      _selectedOption = null;
      _showResult = false;
    });

    _msg('${questions.length} سؤال ساخته شد.');
  }

  void _answer(int index) {
    if (_selectedOption != null) return;
    if (_currentQuestion >= _questions.length) return;

    setState(() {
      _selectedOption = index;

      if (index ==
          _questions[_currentQuestion].correctIndex) {
        _correctCount++;
      }
    });
  }

  void _next() {
    if (_selectedOption == null) return;

    if (_currentQuestion + 1 >= _questions.length) {
      setState(() => _showResult = true);
      return;
    }

    setState(() {
      _currentQuestion++;
      _selectedOption = null;
    });
  }

  void _reset() {
    setState(() {
      _questions.clear();
      _currentQuestion = 0;
      _correctCount = 0;
      _selectedOption = null;
      _showResult = false;
      _pdfText = null;
      _fileName = '';
      _topic.clear();
    });
  }

  Widget _buildQuestion() {
    final question = _questions[_currentQuestion];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'سؤال ${_currentQuestion + 1} از ${_questions.length}',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: (_currentQuestion + 1) / _questions.length,
          minHeight: 6,
          borderRadius: BorderRadius.circular(8),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              question.question,
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ...List.generate(question.options.length, (index) {
          final option = question.options[index];

          final isSelected = _selectedOption == index;
          final isCorrect = index == question.correctIndex;

          Color? cardColor;
          IconData? trailingIcon;
          Color? iconColor;

          if (_selectedOption != null) {
            if (isCorrect) {
              cardColor = Colors.green.withOpacity(0.12);
              trailingIcon = Icons.check_circle;
              iconColor = Colors.green;
            } else if (isSelected) {
              cardColor = Colors.red.withOpacity(0.12);
              trailingIcon = Icons.cancel;
              iconColor = Colors.red;
            }
          }

          return Card(
            color: cardColor,
            child: ListTile(
              title: Text(option),
              leading: Radio<int>(
                value: index,
                groupValue: _selectedOption,
                onChanged: _selectedOption == null
                    ? (value) {
                        if (value != null) _answer(value);
                      }
                    : null,
              ),
              onTap: _selectedOption == null
                  ? () => _answer(index)
                  : null,
              trailing: trailingIcon == null
                  ? null
                  : Icon(
                      trailingIcon,
                      color: iconColor,
                    ),
            ),
          );
        }),
        const SizedBox(height: 8),
        if (_selectedOption != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _selectedOption == question.correctIndex
                  ? 'آفرین! پاسخ درست است.'
                  : 'پاسخ درست: ${question.options[question.correctIndex]}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color:
                    _selectedOption == question.correctIndex
                        ? Colors.green
                        : Colors.red,
              ),
            ),
          ),
        ElevatedButton(
          onPressed: _selectedOption == null ? null : _next,
          child: Text(
            _currentQuestion + 1 >= _questions.length
                ? 'مشاهده نتیجه'
                : 'سؤال بعدی',
          ),
        ),
      ],
    );
  }

  Widget _buildResult() {
    final percentage = _questions.isEmpty
        ? 0
        : (_correctCount / _questions.length * 100).round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(
              Icons.emoji_events,
              size: 48,
              color: Colors.amber,
            ),
            const SizedBox(height: 8),
            Text(
              'نتیجه آزمون',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(
              '$_correctCount از ${_questions.length}',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text('درصد پاسخ صحیح: $percentage٪'),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _currentQuestion = 0;
                  _correctCount = 0;
                  _selectedOption = null;
                  _showResult = false;
                });
              },
              child: const Text('شرکت دوباره در آزمون'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _reset,
              child: const Text('انتخاب PDF جدید'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تست از کتاب'),
      ),
      body: _loading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('در حال خواندن فایل PDF...'),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  '۱) فایل PDF کتاب را انتخاب کنید',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: _pickPdf,
                  icon: const Icon(Icons.upload_file),
                  label: const Text('انتخاب فایل PDF'),
                ),
                if (_fileName.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'فایل انتخاب‌شده: $_fileName',
                      style: const TextStyle(color: Colors.green),
                    ),
                  ),
                const SizedBox(height: 24),
                const Text(
                  '۲) کلیدواژه‌ها و مباحث را وارد کنید',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _topic,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'مباحث',
                    hintText: 'فتوسنتز، کلروپلاست، انرژی',
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed:
                      _pdfText == null ? null : _generateQuestions,
                  icon: const Icon(Icons.quiz),
                  label: const Text('تولید تست'),
                ),
                const SizedBox(height: 24),
                if (_questions.isNotEmpty && !_showResult)
                  _buildQuestion()
                else if (_showResult)
                  _buildResult(),
              ],
            ),
    );
  }
}
