import 'package:shared_preferences/shared_preferences.dart';

class Prefs {
  static Future<void> saveNextExam(String subject, String isoDate) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('nextExamSubject', subject);
    await p.setString('nextExamDate', isoDate); // yyyy-mm-dd
  }
  static Future<(String?, String?)> getNextExam() async {
    final p = await SharedPreferences.getInstance();
    return (p.getString('nextExamSubject'), p.getString('nextExamDate'));
  }

  static Future<void> saveLastResource(String title) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('lastResource', title);
  }
  static Future<String?> getLastResource() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('lastResource');
  }

  static Future<void> saveLastQuiz(String title) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('lastQuiz', title);
  }
  static Future<String?> getLastQuiz() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('lastQuiz');
  }

  static Future<void> addStudyMinutes(int minutes) async {
    final p = await SharedPreferences.getInstance();
    final cur = p.getInt('studyMinutes') ?? 0;
    await p.setInt('studyMinutes', cur + minutes);
  }
  static Future<int> getStudyMinutes() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt('studyMinutes') ?? 0;
  }

  static Future<void> bumpStreakIfToday() async {
    final p = await SharedPreferences.getInstance();
    final last = p.getString('streakDate'); // yyyy-mm-dd
    final today = DateTime.now();
    final iso = '${today.year}-${today.month.toString().padLeft(2,'0')}-${today.day.toString().padLeft(2,'0')}';
    if (last != iso) {
      final cur = p.getInt('streak') ?? 0;
      await p.setInt('streak', cur + 1);
      await p.setString('streakDate', iso);
    }
  }
  static Future<int> getStreak() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt('streak') ?? 0;
  }
}
