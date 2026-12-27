import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

const Color lime = Color(0xFFA3E635);
const Color dark = Color(0xFF172015);
const Color green = Color(0xFF65A30D);
const Color background = Colors.white;
const Color lightGreen = Color(0xFFF7FEE7);
const Color secondaryText = Color(0xFF687364);

const String supabaseUrl = 'https://vjldulmsdzmgszdknmhj.supabase.co';
const String supabasePublishableKey =
    'sb_publishable_XSgH-Sqa-uLDItvnzDYNzQ_4ecK8lZB';
const String thumbnailFunctionUrl =
    '$supabaseUrl/functions/v1/admin-thumbnail-upload';

const String notificationWorkerUrl =
    'https://toprank-notification-worker.toprank-notification-sender.workers.dev/';

const String accessBackendUrl =
    'https://toprank-access-postback.toprank-notification-sender.workers.dev';

/// After an item is saved, optionally publish it to every student and ask
/// the trusted Cloudflare Worker to deliver the FCM push notification.
Future<String?> offerNotifyAllStudents(
  BuildContext context, {
  required String itemName,
  required String type,
  required String batchId,
  String? itemId,
  String? resourceUrl,
}) async {
  final shouldNotify = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Notify All Students?'),
      content: Text('Do you want to notify all students about \"$itemName\"?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: lime,
            foregroundColor: dark,
          ),
          child: const Text('NOTIFY ALL'),
        ),
      ],
    ),
  );

  if (shouldNotify != true) return null;

  try {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'Saved, but admin session was not available to notify.';

    final announcementData = <String, dynamic>{
      'title': itemName,
      'message': '$itemName is now available on TOPRANK.',
      'batchId': batchId,
      'createdBy': user.uid,
      'targetRole': 'student',
      'type': type,
      'createdAt': FieldValue.serverTimestamp(),
    };
    if (itemId != null && itemId.isNotEmpty) {
      announcementData['itemId'] = itemId;
    }
    if (resourceUrl != null && resourceUrl.trim().isNotEmpty) {
      announcementData['resourceUrl'] = resourceUrl.trim();
    }

    final announcement =
        await db.collection('announcements').add(announcementData);
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      return 'Announcement saved in the notification bell, but push could not be sent.';
    }

    final response = await http.post(
      Uri.parse(notificationWorkerUrl),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'announcementId': announcement.id}),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return 'Notification sent to students.';
    }
    return 'Push failed (${response.statusCode}): ${response.body}';
  } catch (e) {
    return 'Announcement/push error: ${e.toString().replaceFirst('Exception: ', '')}';
  }
}

final db = FirebaseFirestore.instance;
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await TopRankNotifications.initialize();
  runApp(const TopRankApp());
}


// TOPRANK NOTIFICATIONS
class TopRankNotifications {
  static final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();
  static const String channelId = 'toprank_hourly';
  static const List<String> _messages = [
    'TOPRANK: Padhai se dosti kar lo, marks khud impress honge 😎',
    'Book khol lo! Knowledge loading... 99% 📚',
    'Aaj ka goal: excuses ko logout karo 😂',
    'Brain ko bhi thoda workout chahiye. Study time! 🧠',
    'Rank ka sapna hai? Notes se rishta pakka rakho ✨',
    'Ek topic aur! Future wala tum thanks bolega 🚀',
    'Scroll kam, score zyada. TOPRANK reminder 😁',
    'Padhne baitho, warna kitab tumhe miss karegi 📖',
    'Aaj ka revision kal ka confidence hai 💪',
    'Marks bolenge, attendance nahi! Chalo padho 😄',
    'Your brain called. It wants new information ☎️',
    'Chhota break khatam? Learning mode ON 🔥',
    'Dimaag ki battery charge karo: ek chapter revise karo ⚡',
    'Topper bhi kabhi beginner tha. Keep going 🌟',
    'Aaj ka 30-minute focus, kal ka proud moment 🏆',
    'Procrastination ko bolo: not today 😂',
    'Ek page hi sahi, par aaj kuch naya seekho!',
    'TOPRANK check: ambition high, distractions low 😎',
    'Chalo genius ji, ek question solve ho jaye 🧩',
    'Study streak ko break mat hone do 🔥',
    'Notifications dekh li? Ab textbook bhi dekh lo 😜',
    'Future bright chahiye? Aaj thoda revise karo 💡',
    'Aaj ka mission: confusion ko clear karna 🎯',
    'Padhai ka time hai. Bahane vacation par bhejo 🏖️',
    'You can do it! Bas shuru karna hai 💚',
    'Ek aur concept unlock karo 🔓',
    'Knowledge is the only flex that keeps growing 😁',
    'Chalo, 10 minute focus challenge? ⏱️',
    'TOPRANK reminder: slow progress is still progress 🌱',
    'Aaj apne kal wale version se better bano ⭐',
  ];

  static Future<void> initialize() async {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: android);
    await plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (_) {
        appNavigatorKey.currentState?.push(
          MaterialPageRoute(builder: (_) => const NotificationCenterScreen()),
        );
      },
    );
    final androidPlugin =
        plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();

    await FirebaseMessaging.instance.requestPermission(
      alert: true, badge: true, sound: true,
    );
    FirebaseMessaging.onMessage.listen((RemoteMessage event) async {
      final title = event.notification?.title ?? 'TOPRANK';
      final body = event.notification?.body ?? 'A new update is available.';
      await show(title, body, id: DateTime.now().millisecondsSinceEpoch ~/ 1000);
    });
    FirebaseMessaging.onMessageOpenedApp.listen((_) {
      appNavigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const NotificationCenterScreen()),
      );
    });
    await saveCurrentUserToken();
    FirebaseMessaging.instance.onTokenRefresh.listen((_) => saveCurrentUserToken());
    await scheduleHourlyReminders();
  }

  static Future<void> saveCurrentUserToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await db.collection('users').doc(user.uid).set({
          'fcmTokens': FieldValue.arrayUnion([token]),
        }, SetOptions(merge: true));
      }
    } catch (_) {}
  }

  static Future<void> show(String title, String body, {int id = 1}) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        'TOPRANK Study Reminders',
        channelDescription: 'Hourly learning reminders and announcements',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.reminder,
        playSound: true,
      ),
    );
    await plugin.show(id, title, body, details);
  }

  static Future<void> scheduleHourlyReminders() async {
    final prefs = await SharedPreferences.getInstance();
    final now = tz.TZDateTime.now(tz.local);
    final dayKey = '${now.year}-${now.month}-${now.day}';
    var queue = prefs.getStringList('toprank_hourly_queue') ?? [];
    final savedDay = prefs.getString('toprank_hourly_day');
    if (savedDay != dayKey || queue.isEmpty) {
      queue = List<String>.from(_messages)..shuffle();
      await prefs.setString('toprank_hourly_day', dayKey);
      await prefs.setStringList('toprank_hourly_queue', queue);
    }

    await plugin.cancelAll();
    var index = 0;
    for (var hour = now.hour + 1; hour < 24 && index < queue.length; hour++) {
      final when = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour);
      await plugin.zonedSchedule(
        4000 + hour,
        'TOPRANK 📚',
        queue[index],
        when,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            'TOPRANK Study Reminders',
            channelDescription: 'Hourly learning reminders',
            importance: Importance.max,
            priority: Priority.max,
            category: AndroidNotificationCategory.reminder,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'hourly',
      );
      index++;
    }
    await prefs.setStringList('toprank_hourly_queue', queue);
  }
}

class TopRankApp extends StatelessWidget {
  const TopRankApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'TOPRANK',
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: background,
        colorScheme: ColorScheme.fromSeed(
          seedColor: lime,
          brightness: Brightness.light,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: background,
          foregroundColor: dark,
          elevation: 0,
        ),
        useMaterial3: true,
      ),
      home: const AuthGate(),
    );
  }
}

void message(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text)),
  );
}

InputDecoration decoration(String label, IconData icon) {
  return InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: green),
    filled: true,
    fillColor: const Color(0xFFF8FAF5),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFE5EADF)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: lime, width: 2),
    ),
  );
}

Widget primaryButton({
  required String text,
  required VoidCallback? onPressed,
  bool loading = false,
}) {
  return SizedBox(
    height: 52,
    width: double.infinity,
    child: ElevatedButton(
      onPressed: loading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: lime,
        foregroundColor: dark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      child: loading
          ? const SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
    ),
  );
}

String authError(String code) {
  switch (code) {
    case 'email-already-in-use':
      return 'This email is already registered.';
    case 'invalid-email':
      return 'Please enter a valid email address.';
    case 'weak-password':
      return 'Please choose a stronger password.';
    case 'user-not-found':
      return 'No account found with this email.';
    case 'wrong-password':
    case 'invalid-credential':
      return 'Incorrect email or password.';
    case 'too-many-requests':
      return 'Too many attempts. Try again later.';
    case 'network-request-failed':
      return 'Check your internet connection.';
    default:
      return 'Something went wrong. Please try again.';
  }
}

Future<void> openResourceLink(BuildContext context, String rawUrl) async {
  final uri = Uri.tryParse(rawUrl.trim());

  if (uri == null ||
      !(uri.scheme == 'https' || uri.scheme == 'http') ||
      uri.host.isEmpty) {
    message(context, 'This resource link is invalid.');
    return;
  }

  try {
    if (uri.host == 't.me' && uri.pathSegments.isNotEmpty) {
      final botName = uri.pathSegments.first;
      final payload = uri.queryParameters['start'];

      if (payload != null && payload.isNotEmpty) {
        final tgUri = Uri(
          scheme: 'tg',
          host: 'resolve',
          queryParameters: {'domain': botName, 'start': payload},
        );

        if (await launchUrl(
          tgUri,
          mode: LaunchMode.externalApplication,
        )) {
          return;
        }
      }
    }

    final opened = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );

    if (!opened && context.mounted) {
      message(context, 'Could not open this link.');
    }
  } catch (_) {
    if (context.mounted) message(context, 'Could not open this link.');
  }
}

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 82,
          width: 82,
          decoration: BoxDecoration(
            color: lightGreen,
            borderRadius: BorderRadius.circular(25),
          ),
          child: const Icon(Icons.school, size: 50, color: green),
        ),
        const SizedBox(height: 15),
        const Text(
          'TOPRANK',
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
            color: dark,
          ),
        ),
        const Text(
          'Learn Smart. Rank Higher.',
          style: TextStyle(color: secondaryText),
        ),
      ],
    );
  }
}

/// Confirms the signed-in Firebase user with the TOPRANK Access Backend.
/// This verifies identity only; it does not grant or change batch access.
Future<bool> verifyFirebaseUserWithAccessBackend(User user) async {
  try {
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) return false;

    final response = await http.post(
      Uri.parse('$accessBackendUrl/auth/verify'),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
    ).timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) return false;
    final result = jsonDecode(response.body);
    return result is Map &&
        result['authenticated'] == true &&
        result['uid'] == user.uid;
  } catch (_) {
    return false;
  }
}

// AUTH GATE

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, auth) {
        if (auth.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }

        final user = auth.data;
        if (user == null) return const LoginScreen();
        return FutureBuilder<bool>(
          future: verifyFirebaseUserWithAccessBackend(user),
          builder: (context, verification) {
            if (verification.connectionState == ConnectionState.waiting) {
              return const LoadingScreen();
            }

            if (verification.data != true) {
              return const ProblemScreen(
                text: 'Secure sign-in verification failed. Check your internet connection and log in again.',
              );
            }

            TopRankNotifications.saveCurrentUserToken();
            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: db.collection('users').doc(user.uid).snapshots(),
              builder: (context, profile) {
                if (profile.connectionState == ConnectionState.waiting) {
                  return const LoadingScreen();
                }

                if (profile.hasError ||
                    !profile.hasData ||
                    !profile.data!.exists) {
                  return const ProblemScreen(
                    text: 'Account profile could not be verified.',
                  );
                }

                final role = profile.data!.data()?['role'];
                if (role == 'admin') return const AdminDashboard();
                if (role == 'student') {
                  return StudentHomeWithWelcomePopup(userId: user.uid);
                }

                return const ProblemScreen(text: 'Invalid account role.');
              },
            );
          },
        );
      },
    );
  }
}

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator(color: green)),
    );
  }
}

class ProblemScreen extends StatelessWidget {
  final String text;
  const ProblemScreen({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(25),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 55, color: green),
              const SizedBox(height: 15),
              Text(text, textAlign: TextAlign.center),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () => FirebaseAuth.instance.signOut(),
                child: const Text('LOGOUT'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// STUDENT LOGIN WELCOME POPUP
class StudentHomeWithWelcomePopup extends StatefulWidget {
  final String userId;

  const StudentHomeWithWelcomePopup({super.key, required this.userId});

  @override
  State<StudentHomeWithWelcomePopup> createState() =>
      _StudentHomeWithWelcomePopupState();
}

class _StudentHomeWithWelcomePopupState
    extends State<StudentHomeWithWelcomePopup> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showWelcomePopup());
  }

  Future<void> _showWelcomePopup() async {
    if (_shown || !mounted) return;
    _shown = true;

    final prefs = await SharedPreferences.getInstance();
    final hidePermanently =
        prefs.getBool('toprank_instagram_popup_hidden_${widget.userId}') ??
            false;
    if (hidePermanently || !mounted) return;

    final dontShowAgain = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => const _TopRankInstagramDialog(),
    );

    if (dontShowAgain == true) {
      await prefs.setBool(
        'toprank_instagram_popup_hidden_${widget.userId}',
        true,
      );
    }
  }

  @override
  Widget build(BuildContext context) => const HomeScreen();
}

class _TopRankInstagramDialog extends StatefulWidget {
  const _TopRankInstagramDialog();

  @override
  State<_TopRankInstagramDialog> createState() =>
      _TopRankInstagramDialogState();
}

class _TopRankInstagramDialogState extends State<_TopRankInstagramDialog> {
  bool _dontShowAgain = false;

  static const String _instagramUrl = 'https://www.instagram.com/uzix_apks/';

  Future<void> _joinUs() async {
    Navigator.of(context).pop(_dontShowAgain);
    final uri = Uri.parse(_instagramUrl);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2196F3), Color(0xFF16C7E8)],
          ),
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
              color: Color(0x55000000),
              blurRadius: 22,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 18,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white70, width: 1.5),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  children: [
                    Container(
                      height: 66,
                      width: 66,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Icon(
                        Icons.school_rounded,
                        color: Color(0xFF1688D4),
                        size: 42,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(width: 2, height: 58, color: Colors.white70),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TOPRANK',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 25,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1,
                            ),
                          ),
                          Text(
                            'Learn Smart. Rank Higher.',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white70, width: 1.5),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Column(
                  children: [
                    Text(
                      'Stay Connected With TOPRANK!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Get the latest updates, study resources and announcements. Follow us on Instagram.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        height: 1.4,
                      ),
                    ),
                    SizedBox(height: 10),
                    Text(
                      '@uzix_apks',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0x33204B70),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _dontShowAgain,
                  onChanged: (value) =>
                      setState(() => _dontShowAgain = value),
                  activeColor: Colors.white,
                  activeTrackColor: const Color(0xFF126CA8),
                  inactiveThumbColor: Colors.white,
                  inactiveTrackColor: Colors.white38,
                  title: const Text(
                    "Don't show again",
                    style: TextStyle(color: Colors.white, fontSize: 15),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () =>
                          Navigator.of(context).pop(_dontShowAgain),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF168FE5),
                        foregroundColor: Colors.white,
                        elevation: 3,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text(
                        'CLOSE',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _joinUs,
                      icon: const Icon(Icons.camera_alt_outlined, size: 19),
                      label: const Text(
                        'JOIN US',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF168FE5),
                        foregroundColor: Colors.white,
                        elevation: 3,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// LOGIN

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool loading = false;
  bool hide = true;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (email.text.trim().isEmpty || password.text.isEmpty) {
      message(context, 'Enter email and password');
      return;
    }

    setState(() => loading = true);
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.text.trim(),
        password: password.text,
      );
    } on FirebaseAuthException catch (e) {
      if (mounted) message(context, authError(e.code));
    } catch (_) {
      if (mounted) message(context, 'Login failed.');
    }

    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(25),
            child: Column(
              children: [
                const BrandLogo(),
                const SizedBox(height: 40),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Welcome Back!',
                    style: TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.bold,
                      color: dark,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: decoration('Email Address', Icons.email_outlined),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: password,
                  obscureText: hide,
                  decoration: decoration('Password', Icons.lock_outline)
                      .copyWith(
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => hide = !hide),
                      icon: Icon(
                        hide ? Icons.visibility : Icons.visibility_off,
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ForgotPasswordScreen(),
                      ),
                    ),
                    child: const Text('Forgot Password?'),
                  ),
                ),
                const SizedBox(height: 10),
                primaryButton(
                  text: 'LOGIN',
                  loading: loading,
                  onPressed: login,
                ),
                const SizedBox(height: 15),
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SignupScreen(),
                    ),
                  ),
                  child: const Text('Create Student Account'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// SIGNUP

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final confirm = TextEditingController();
  bool loading = false;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> signup() async {
    if (name.text.trim().isEmpty ||
        email.text.trim().isEmpty ||
        password.text.isEmpty ||
        confirm.text.isEmpty) {
      message(context, 'Please fill all fields');
      return;
    }

    if (password.text.length < 6) {
      message(context, 'Password must be at least 6 characters');
      return;
    }

    if (password.text != confirm.text) {
      message(context, 'Passwords do not match');
      return;
    }

    setState(() => loading = true);
    try {
      final credential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email.text.trim(),
        password: password.text,
      );

      final user = credential.user!;
      await user.updateDisplayName(name.text.trim());

      await db.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'name': name.text.trim(),
        'email': email.text.trim(),
        'role': 'student',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (mounted) message(context, 'Account created successfully');
    } on FirebaseAuthException catch (e) {
      if (mounted) message(context, authError(e.code));
    } catch (_) {
      if (mounted) message(context, 'Profile setup failed.');
    }

    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const BrandLogo(),
          const SizedBox(height: 25),
          TextField(
            controller: name,
            decoration: decoration('Full Name', Icons.person_outline),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: decoration('Email Address', Icons.email_outlined),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: password,
            obscureText: true,
            decoration: decoration('Password', Icons.lock_outline),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: confirm,
            obscureText: true,
            decoration: decoration('Confirm Password', Icons.lock_reset),
          ),
          const SizedBox(height: 22),
          primaryButton(
            text: 'CREATE ACCOUNT',
            loading: loading,
            onPressed: signup,
          ),
        ],
      ),
    );
  }
}

// FORGOT PASSWORD

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final email = TextEditingController();
  bool loading = false;

  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  Future<void> reset() async {
    if (email.text.trim().isEmpty) {
      message(context, 'Enter your email');
      return;
    }

    setState(() => loading = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(
        email: email.text.trim(),
      );
      if (mounted) message(context, 'Reset email sent.');
    } on FirebaseAuthException catch (e) {
      if (mounted) message(context, authError(e.code));
    } catch (_) {
      if (mounted) message(context, 'Could not send reset email.');
    }

    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reset Password')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            TextField(
              controller: email,
              decoration: decoration('Email Address', Icons.email_outlined),
            ),
            const SizedBox(height: 20),
            primaryButton(
              text: 'SEND RESET LINK',
              loading: loading,
              onPressed: reset,
            ),
          ],
        ),
      ),
    );
  }
}

// COMMON ADMIN TILE

class AdminTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const AdminTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5EADF)),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.all(15),
        leading: CircleAvatar(
          backgroundColor: lightGreen,
          child: Icon(icon, color: green),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, color: dark),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right, color: green),
      ),
    );
  }
}

// ADMIN DASHBOARD

class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'TOPRANK ADMIN',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        actions: [
          IconButton(
            onPressed: () => FirebaseAuth.instance.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: lightGreen,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.admin_panel_settings,
                  color: green,
                  size: 42,
                ),
                const SizedBox(height: 12),
                const Text(
                  'OWNER ADMIN',
                  style: TextStyle(
                    color: green,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Welcome ${user?.displayName?.isNotEmpty == true ? user!.displayName! : 'Admin'}!',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: dark,
                  ),
                ),
                Text(
                  user?.email ?? '',
                  style: const TextStyle(color: secondaryText),
                ),
              ],
            ),
          ),
          const SizedBox(height: 25),
          const Text(
            'ADMIN PANEL',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          AdminTile(
            icon: Icons.school,
            title: 'Manage Batches',
            subtitle: 'Create, edit and delete batches',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const ManageBatchesScreen(),
              ),
            ),
          ),
          AdminTile(
            icon: Icons.photo_library,
            title: 'Manage Home Thumbnails',
            subtitle: 'Add, view and delete Home screen banners',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const ManageHomeBannersScreen(),
              ),
            ),
          ),
          AdminTile(
            icon: Icons.folder,
            title: 'Manage Folders & Content',
            subtitle: 'Manage folders, videos, PDFs and links',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const ChooseBatchScreen(),
              ),
            ),
          ),
          AdminTile(
            icon: Icons.people,
            title: 'Manage Students',
            subtitle: 'Grant or revoke lifetime batch access',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const ManageStudentsScreen(),
              ),
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => FirebaseAuth.instance.signOut(),
            icon: const Icon(Icons.logout),
            label: const Text('LOGOUT'),
          ),
        ],
      ),
    );
  }
}

// IMAGE UPLOAD HELPER

String imageMime(String file) {
  final f = file.toLowerCase();
  if (f.endsWith('.png')) return 'image/png';
  if (f.endsWith('.webp')) return 'image/webp';
  return 'image/jpeg';
}

Future<String> uploadSelectedImage(XFile picked) async {
  final bytes = await picked.readAsBytes();

  if (bytes.length > 2 * 1024 * 1024) {
    throw Exception('Image must be under 2 MB');
  }

  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw Exception('Please login again');

  final token = await user.getIdToken(true);
  if (token == null || token.isEmpty) {
    throw Exception('Could not verify login');
  }

  final response = await http.post(
    Uri.parse(thumbnailFunctionUrl),
    headers: {
      'Authorization': 'Bearer $token',
      'apikey': supabasePublishableKey,
      'Content-Type': 'application/json',
    },
    body: jsonEncode({
      'imageBase64': base64Encode(bytes),
      'mimeType': imageMime(picked.name),
    }),
  );

  if (response.statusCode != 200) {
    var error = 'Image upload failed';
    try {
      error = jsonDecode(response.body)['error']?.toString() ?? error;
    } catch (_) {}
    throw Exception(error);
  }

  final result = jsonDecode(response.body);
  final url = result['imageUrl']?.toString();

  if (url == null || url.isEmpty) {
    throw Exception('Image URL missing from response');
  }

  return url;
}

Future<XFile?> chooseImage(BuildContext context) async {
  try {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1200,
      maxHeight: 1200,
    );

    if (picked == null) return null;

    final lower = picked.name.toLowerCase();
    if (!(lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp'))) {
      if (context.mounted) message(context, 'Choose JPG, PNG or WEBP');
      return null;
    }

    final bytes = await picked.readAsBytes();
    if (bytes.length > 2 * 1024 * 1024) {
      if (context.mounted) message(context, 'Image must be under 2 MB');
      return null;
    }

    return picked;
  } catch (_) {
    if (context.mounted) message(context, 'Could not open gallery');
    return null;
  }
}

// BATCH MANAGEMENT

class ManageBatchesScreen extends StatelessWidget {
  const ManageBatchesScreen({super.key});

  Future<void> openEditor(
    BuildContext context, {
    String? id,
    Map<String, dynamic>? data,
  }) async {
    await showDialog(
      context: context,
      builder: (_) => BatchEditorDialog(
        documentId: id,
        existing: data,
      ),
    );
  }

  Future<void> deleteBatch(
    BuildContext context,
    String id,
    String name,
  ) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Batch?'),
        content: Text('Delete "$name"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );

    if (yes != true) return;

    try {
      await db.collection('batches').doc(id).delete();
      if (context.mounted) message(context, 'Batch deleted');
    } catch (_) {
      if (context.mounted) message(context, 'Could not delete batch');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Batches')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: lime,
        foregroundColor: dark,
        onPressed: () => openEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('ADD BATCH'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('batches').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load batches.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('No batches created yet.'));
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
            children: docs.map((doc) {
              final data = doc.data();
              final name = data['name']?.toString() ?? 'Untitled';
              final image = data['thumbnailUrl']?.toString() ?? '';
              final active = data['isActive'] == true;

              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 12),
                child: Column(
                  children: [
                    ListTile(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FolderManagerScreen(
                            batchId: doc.id,
                            batchName: name,
                            parentId: '',
                            title: name,
                          ),
                        ),
                      ),
                      contentPadding: const EdgeInsets.all(12),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: image.isEmpty
                            ? batchPlaceholder()
                            : Image.network(
                                image,
                                height: 62,
                                width: 68,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    batchPlaceholder(),
                              ),
                      ),
                      title: Text(
                        name,
                        style: const TextStyle(
                          color: dark,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(active ? 'Active' : 'Inactive'),
                      trailing: const Icon(Icons.folder_open, color: green),
                    ),
                    const Divider(height: 1),
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: () => openEditor(
                            context,
                            id: doc.id,
                            data: data,
                          ),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('EDIT'),
                        ),
                        TextButton.icon(
                          onPressed: () =>
                              deleteBatch(context, doc.id, name),
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                          label: const Text(
                            'DELETE',
                            style: TextStyle(color: Colors.red),
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => FolderManagerScreen(
                                batchId: doc.id,
                                batchName: name,
                                parentId: '',
                                title: name,
                              ),
                            ),
                          ),
                          child: const Text('OPEN CONTENT'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}

Widget batchPlaceholder() {
  return Container(
    height: 65,
    width: 75,
    color: lightGreen,
    child: const Icon(Icons.school, color: green, size: 32),
  );
}

class BatchEditorDialog extends StatefulWidget {
  final String? documentId;
  final Map<String, dynamic>? existing;

  const BatchEditorDialog({super.key, this.documentId, this.existing});

  @override
  State<BatchEditorDialog> createState() => _BatchEditorDialogState();
}

class _BatchEditorDialogState extends State<BatchEditorDialog> {
  late final TextEditingController name;
  late final TextEditingController description;
  DateTime? startDate;
  DateTime? endDate;

  XFile? image;
  String? imageUrl;
  bool removeImage = false;
  bool active = true;
  bool saving = false;

  bool get editing => widget.documentId != null;

  @override
  void initState() {
    super.initState();
    final data = widget.existing ?? {};
    name = TextEditingController(text: data['name']?.toString() ?? '');
    description =
        TextEditingController(text: data['description']?.toString() ?? '');
    imageUrl = data['thumbnailUrl']?.toString();
    final savedStart = data['startDate']; final savedEnd = data['endDate'];
    startDate = savedStart is Timestamp ? savedStart.toDate() : (savedStart is DateTime ? savedStart : null);
    endDate = savedEnd is Timestamp ? savedEnd.toDate() : (savedEnd is DateTime ? savedEnd : null);
    active = data['isActive'] != false;
  }

  @override
  void dispose() {
    name.dispose();
    description.dispose();
    super.dispose();
  }

  Future<void> chooseBatchDate(bool isStart) async {
    final current = isStart ? startDate : endDate;
    final picked = await showDatePicker(context: context, initialDate: current ?? DateTime.now(),
      firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (picked != null && mounted) setState(() {
      if (isStart) { startDate = picked; if (endDate != null && endDate!.isBefore(picked)) endDate = null; }
      else { endDate = picked; }
    });
  }

  String displayBatchDate(DateTime? date) => date == null ? 'Select date' :
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  Future<void> pick() async {
    final picked = await chooseImage(context);
    if (picked != null && mounted) {
      setState(() {
        image = picked;
        removeImage = false;
      });
    }
  }

  Future<void> save() async {
    final batchName = name.text.trim();

    if (batchName.isEmpty) {
      message(context, 'Enter batch name');
      return;
    }

    setState(() => saving = true);

    try {
      var url = imageUrl;
      if (image != null) url = await uploadSelectedImage(image!);
      if (removeImage) url = null;

      final data = <String, dynamic>{
        'name': batchName,
        'description': description.text.trim(),
        'isActive': active,
        'thumbnailUrl': url,
        'startDate': startDate == null ? null : Timestamp.fromDate(startDate!),
        'endDate': endDate == null ? null : Timestamp.fromDate(endDate!),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      final ref = db.collection('batches');

      String? notifyResult;
      if (editing) {
        await ref.doc(widget.documentId).update(data);
      } else {
        data['createdAt'] = FieldValue.serverTimestamp();
        final batchRef = await ref.add(data);
        notifyResult = await offerNotifyAllStudents(
          context,
          itemName: batchName,
          type: 'batch',
          batchId: batchRef.id,
        );
      }

      if (!mounted) return;
      Navigator.pop(context);
      message(
        context,
        editing ? 'Batch updated' : (notifyResult ?? 'Batch created'),
      );
    } catch (e) {
      if (mounted) {
        message(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }

    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(editing ? 'Edit Batch' : 'Create Batch'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: decoration('Batch Name', Icons.school),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: description,
              maxLines: 3,
              decoration: decoration('Description', Icons.description),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: saving ? null : () => chooseBatchDate(true),
                icon: const Icon(Icons.calendar_today),
                label: Text('Start: ${displayBatchDate(startDate)}'),
              )),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton.icon(
                onPressed: saving ? null : () => chooseBatchDate(false),
                icon: const Icon(Icons.event),
                label: Text('End: ${displayBatchDate(endDate)}'),
              )),
            ]),
            const SizedBox(height: 15),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'BATCH THUMBNAIL',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 8),
            if (image != null)
              FutureBuilder<Uint8List>(
                future: image!.readAsBytes(),
                builder: (context, snapshot) => snapshot.hasData
                    ? Image.memory(
                        snapshot.data!,
                        height: 140,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      )
                    : const SizedBox(
                        height: 140,
                        child: Center(child: CircularProgressIndicator()),
                      ),
              )
            else if (!removeImage && imageUrl?.isNotEmpty == true)
              Image.network(
                imageUrl!,
                height: 140,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => batchPlaceholder(),
              )
            else
              Container(
                height: 140,
                color: lightGreen,
                child: const Center(
                  child: Icon(
                    Icons.add_photo_alternate,
                    color: green,
                    size: 40,
                  ),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: saving ? null : pick,
                    icon: const Icon(Icons.photo_library),
                    label: const Text('GALLERY'),
                  ),
                ),
                IconButton(
                  onPressed: saving
                      ? null
                      : () => setState(() {
                            image = null;
                            removeImage = true;
                          }),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ],
            ),
            const Text(
              'JPG, PNG or WEBP • Maximum 2 MB',
              style: TextStyle(fontSize: 11, color: secondaryText),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Batch Active'),
              value: active,
              activeThumbColor: green,
              onChanged: saving ? null : (v) => setState(() => active = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          onPressed: saving ? null : save,
          style: ElevatedButton.styleFrom(
            backgroundColor: lime,
            foregroundColor: dark,
          ),
          child: saving
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(editing ? 'SAVE CHANGES' : 'CREATE'),
        ),
      ],
    );
  }
}

// CHOOSE BATCH

class ChooseBatchScreen extends StatelessWidget {
  const ChooseBatchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Choose Batch')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('batches').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load batches.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('Create a batch first.'));
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: docs.map((doc) {
              final name = doc.data()['name']?.toString() ?? 'Untitled Batch';

              return Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: lightGreen,
                    child: Icon(Icons.school, color: green),
                  ),
                  title: Text(name),
                  subtitle: const Text('Manage folders and resources'),
                  trailing: const Icon(Icons.chevron_right, color: green),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => FolderManagerScreen(
                        batchId: doc.id,
                        batchName: name,
                        parentId: '',
                        title: name,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}

// FOLDER MANAGER

class FolderManagerScreen extends StatelessWidget {
  final String batchId;
  final String batchName;
  final String parentId;
  final String title;

  const FolderManagerScreen({
    super.key,
    required this.batchId,
    required this.batchName,
    required this.parentId,
    required this.title,
  });

  CollectionReference<Map<String, dynamic>> get items =>
      db.collection('batches').doc(batchId).collection('items');

  Future<void> openEditor(
    BuildContext context, {
    String? id,
    Map<String, dynamic>? data,
    String? forcedType,
  }) async {
    await showDialog(
      context: context,
      builder: (_) => ItemEditorDialog(
        batchId: batchId,
        parentId: parentId,
        itemId: id,
        existing: data,
        forcedType: forcedType,
      ),
    );
  }

  Future<void> deleteItem(
    BuildContext context,
    String id,
    String itemName,
  ) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Item?'),
        content: Text('Delete "$itemName"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );

    if (yes != true) return;

    try {
      await items.doc(id).delete();
      if (context.mounted) message(context, 'Deleted successfully');
    } catch (_) {
      if (context.mounted) message(context, 'Could not delete item');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: lime,
        foregroundColor: dark,
        onPressed: () {
          showModalBottomSheet(
            context: context,
            builder: (sheetContext) => SafeArea(
              child: Wrap(
                children: [
                  ListTile(
                    leading: const Icon(Icons.create_new_folder, color: green),
                    title: const Text('Create Folder'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      openEditor(context, forcedType: 'folder');
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.link, color: green),
                    title: const Text('Add Study Resource'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      openEditor(context, forcedType: 'resource');
                    },
                  ),
                ],
              ),
            ),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('ADD NEW'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: items.where('parentId', isEqualTo: parentId).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Could not load content. Check Firestore Rules.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('This folder is empty.'));
          }

          final folders =
              docs.where((d) => d.data()['type'] == 'folder').toList();
          final resources =
              docs.where((d) => d.data()['type'] == 'resource').toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
            children: [
              Text(
                '${folders.length} folder(s) • ${resources.length} resource(s)',
                style: const TextStyle(color: secondaryText),
              ),
              if (folders.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'FOLDERS',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ...folders.map((doc) {
                  final data = doc.data();
                  final name = data['title']?.toString() ?? 'Untitled Folder';

                  return Card(
                    child: ListTile(
                      leading: const Icon(
                        Icons.folder_rounded,
                        color: green,
                        size: 30,
                      ),
                      title: Text(name),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            openEditor(
                              context,
                              id: doc.id,
                              data: data,
                              forcedType: 'folder',
                            );
                          } else if (value == 'delete') {
                            deleteItem(context, doc.id, name);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete'),
                          ),
                        ],
                      ),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FolderManagerScreen(
                            batchId: batchId,
                            batchName: batchName,
                            parentId: doc.id,
                            title: name,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
              if (resources.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text(
                  'STUDY RESOURCES',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ...resources.map((doc) {
                  final data = doc.data();
                  final name = data['title']?.toString() ?? 'Untitled';
                  final category = data['category']?.toString() ?? 'Other';
                  final url = data['url']?.toString() ?? '';
                  final thumb = data['thumbnailUrl']?.toString() ?? '';

                  return Card(
                    child: ListTile(
                      leading: thumb.isEmpty
                          ? const Icon(Icons.insert_drive_file, color: green)
                          : Image.network(
                              thumb,
                              width: 45,
                              height: 45,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const Icon(Icons.insert_drive_file),
                            ),
                      title: Text(name),
                      subtitle: Text(category),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            openEditor(
                              context,
                              id: doc.id,
                              data: data,
                              forcedType: 'resource',
                            );
                          } else if (value == 'delete') {
                            deleteItem(context, doc.id, name);
                          } else if (value == 'copy') {
                            Clipboard.setData(ClipboardData(text: url));
                            message(context, 'Link copied');
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'copy', child: Text('Copy Link')),
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete'),
                          ),
                        ],
                      ),
                      onTap: () {
                        if (url.isNotEmpty) {
                          openResourceLink(context, url);
                        } else {
                          message(context, 'Resource link is missing.');
                        }
                      },
                    ),
                  );
                }),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ITEM EDITOR

class ItemEditorDialog extends StatefulWidget {
  final String batchId;
  final String parentId;
  final String? itemId;
  final Map<String, dynamic>? existing;
  final String? forcedType;

  const ItemEditorDialog({
    super.key,
    required this.batchId,
    required this.parentId,
    this.itemId,
    this.existing,
    this.forcedType,
  });

  @override
  State<ItemEditorDialog> createState() => _ItemEditorDialogState();
}

class _ItemEditorDialogState extends State<ItemEditorDialog> {
  late final TextEditingController title;
  late final TextEditingController description;
  late final TextEditingController url;
  late String type;
  late String category;

  XFile? selectedImage;
  String? oldImageUrl;
  bool removeImage = false;
  bool saving = false;

  bool get editing => widget.itemId != null;

  final categories = const [
    'Video',
    'Notes',
    'PDF',
    'Document',
    'Website',
    'Test',
    'Image',
    'Audio',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    final data = widget.existing ?? {};
    type = widget.forcedType ?? data['type']?.toString() ?? 'folder';
    category = data['category']?.toString() ?? 'Video';
    title = TextEditingController(text: data['title']?.toString() ?? '');
    description =
        TextEditingController(text: data['description']?.toString() ?? '');
    url = TextEditingController(text: data['url']?.toString() ?? '');
    oldImageUrl = data['thumbnailUrl']?.toString();
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    url.dispose();
    super.dispose();
  }

  Future<void> pick() async {
    final picked = await chooseImage(context);
    if (picked != null && mounted) {
      setState(() {
        selectedImage = picked;
        removeImage = false;
      });
    }
  }

  Future<void> save() async {
    final itemTitle = title.text.trim();

    if (itemTitle.isEmpty) {
      message(context, 'Enter a title');
      return;
    }

    if (type == 'resource') {
      final parsed = Uri.tryParse(url.text.trim());
      if (url.text.trim().isEmpty ||
          parsed == null ||
          !(parsed.scheme == 'https' || parsed.scheme == 'http') ||
          parsed.host.isEmpty) {
        message(context, 'Enter a valid link starting with https://');
        return;
      }
    }

    setState(() => saving = true);

    try {
      var thumbnail = oldImageUrl;
      if (selectedImage != null) {
        thumbnail = await uploadSelectedImage(selectedImage!);
      }
      if (removeImage) thumbnail = null;

      final data = <String, dynamic>{
        'type': type,
        'title': itemTitle,
        'parentId': widget.parentId,
        'description': description.text.trim(),
        'thumbnailUrl': thumbnail,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (type == 'resource') {
        data['url'] = url.text.trim();
        data['category'] = category;
      } else {
        data['url'] = '';
        data['category'] = 'Folder';
      }

      final collection = db
          .collection('batches')
          .doc(widget.batchId)
          .collection('items');

      String? notifyResult;
      if (editing) {
        await collection.doc(widget.itemId).update(data);
      } else {
        data['createdAt'] = FieldValue.serverTimestamp();
        final itemRef = await collection.add(data);
        notifyResult = await offerNotifyAllStudents(
          context,
          itemName: itemTitle,
          type: type,
          batchId: widget.batchId,
          itemId: itemRef.id,
          resourceUrl: type == 'resource' ? url.text.trim() : null,
        );
      }

      if (!mounted) return;
      Navigator.pop(context);
      message(
        context,
        editing ? 'Updated successfully' : (notifyResult ?? 'Created successfully'),
      );
    } catch (e) {
      if (mounted) {
        message(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }

    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        editing
            ? (type == 'folder' ? 'Edit Folder' : 'Edit Resource')
            : (type == 'folder' ? 'Create Folder' : 'Add Resource'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              decoration: decoration(
                type == 'folder' ? 'Folder Name' : 'Resource Title',
                type == 'folder' ? Icons.folder : Icons.title,
              ),
            ),
            const SizedBox(height: 12),
            if (type == 'resource') ...[
              DropdownButtonFormField<String>(
                value: category,
                decoration: decoration('Category', Icons.category),
                items: categories
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: saving
                    ? null
                    : (value) {
                        if (value != null) setState(() => category = value);
                      },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: url,
                keyboardType: TextInputType.url,
                decoration: decoration('Resource URL', Icons.link),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: description,
              maxLines: 3,
              decoration: decoration('Description (optional)', Icons.notes),
            ),
            const SizedBox(height: 15),
            if (type == 'resource') ...[
              if (selectedImage != null)
                FutureBuilder<Uint8List>(
                  future: selectedImage!.readAsBytes(),
                  builder: (context, snapshot) => snapshot.hasData
                      ? Image.memory(
                          snapshot.data!,
                          height: 120,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        )
                      : const SizedBox(
                          height: 120,
                          child: Center(child: CircularProgressIndicator()),
                        ),
                )
              else if (!removeImage && oldImageUrl?.isNotEmpty == true)
                Image.network(
                  oldImageUrl!,
                  height: 120,
                  width: double.infinity,
                  fit: BoxFit.cover,
                )
              else
                Container(
                  height: 120,
                  color: lightGreen,
                  child: const Icon(
                    Icons.add_photo_alternate,
                    color: green,
                    size: 40,
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: saving ? null : pick,
                      icon: const Icon(Icons.photo_library),
                      label: const Text('GALLERY'),
                    ),
                  ),
                  IconButton(
                    onPressed: saving
                        ? null
                        : () => setState(() {
                              selectedImage = null;
                              removeImage = true;
                            }),
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                  ),
                ],
              ),
              const Text(
                'JPG, PNG or WEBP • Maximum 2 MB',
                style: TextStyle(fontSize: 11, color: secondaryText),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          onPressed: saving ? null : save,
          style: ElevatedButton.styleFrom(
            backgroundColor: lime,
            foregroundColor: dark,
          ),
          child: saving
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(editing ? 'SAVE' : 'CREATE'),
        ),
      ],
    );
  }
}

// STUDENT HOME

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      const StudentWelcome(),
      const ExploreBatchesScreen(),
      const MyBatchesScreen(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'TOPRANK',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2),
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const NotificationCenterScreen(),
              ),
            ),
            icon: const Icon(Icons.notifications_none),
          ),
          IconButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ProfileScreen()),
            ),
            icon: const Icon(Icons.person_outline),
          ),
        ],
      ),
      body: pages[index],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: index,
        selectedItemColor: green,
        unselectedItemColor: secondaryText,
        onTap: (value) => setState(() => index = value),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.explore), label: 'Explore'),
          BottomNavigationBarItem(icon: Icon(Icons.menu_book), label: 'My Batches'),
        ],
      ),
    );
  }
}

class StudentWelcome extends StatelessWidget {
  const StudentWelcome({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const HomeBannerCarousel(),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: lightGreen,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'HELLO, STUDENT 👋',
                style: TextStyle(color: green, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                'Welcome ${user?.displayName?.split(' ').first ?? 'Student'}!',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: dark,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Your learning journey starts here.',
                style: TextStyle(color: secondaryText),
              ),
            ],
          ),
        ),
        const SizedBox(height: 25),
        const Text(
          'Explore available batches and start learning.',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}

// HOME FEATURED THUMBNAILS

class HomeBannerCarousel extends StatefulWidget {
  const HomeBannerCarousel({super.key});

  @override
  State<HomeBannerCarousel> createState() => _HomeBannerCarouselState();
}

class _HomeBannerCarouselState extends State<HomeBannerCarousel> {
  final PageController _controller = PageController();
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || !_controller.hasClients) return;
      _page++;
      _controller.animateToPage(
        _page,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('homeBanners').orderBy('createdAt').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError || !snapshot.hasData ||
            snapshot.data!.docs.isEmpty) {
          return const SizedBox.shrink();
        }

        final banners = snapshot.data!.docs;
        return SizedBox(
          height: 168,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: PageView.builder(
              controller: _controller,
              itemCount: null,
              onPageChanged: (value) => _page = value,
              itemBuilder: (context, index) {
                final data = banners[index % banners.length].data();
                final imageUrl = data['imageUrl']?.toString() ?? '';
                final linkUrl = data['linkUrl']?.toString() ?? '';
                final title = data['title']?.toString() ?? '';

                return Material(
                  color: lightGreen,
                  child: InkWell(
                    onTap: () => openResourceLink(context, linkUrl),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Center(
                            child: Icon(Icons.broken_image_outlined,
                                color: green, size: 38),
                          ),
                        ),
                        if (title.trim().isNotEmpty)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              color: Colors.black.withValues(alpha: 0.55),
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class ManageHomeBannersScreen extends StatelessWidget {
  const ManageHomeBannersScreen({super.key});

  Future<void> _addBanner(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => const HomeBannerEditorDialog(),
    );
    if (result == true && context.mounted) {
      message(context, 'Home thumbnail added successfully.');
    }
  }

  Future<void> _deleteBanner(
    BuildContext context,
    String id,
    String title,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Thumbnail?'),
        content: Text('Delete "${title.isEmpty ? 'this thumbnail' : title}" from Home?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await db.collection('homeBanners').doc(id).delete();
      if (context.mounted) message(context, 'Thumbnail removed from Home.');
    } catch (e) {
      if (context.mounted) message(context, 'Delete failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Home Thumbnails')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addBanner(context),
        backgroundColor: lime,
        foregroundColor: dark,
        icon: const Icon(Icons.add_photo_alternate_outlined),
        label: const Text('ADD THUMBNAIL'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('homeBanners').orderBy('createdAt').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load thumbnails.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(
              child: Text('No Home thumbnails yet. Tap ADD THUMBNAIL.'),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data();
              final title = data['title']?.toString() ?? '';
              return Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Image.network(
                        data['imageUrl']?.toString() ?? '',
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Center(
                          child: Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
                    ListTile(
                      title: Text(title.isEmpty ? 'Untitled thumbnail' : title),
                      subtitle: Text(
                        data['linkUrl']?.toString() ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: 'Delete thumbnail',
                        onPressed: () =>
                            _deleteBanner(context, doc.id, title),
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.red),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class HomeBannerEditorDialog extends StatefulWidget {
  const HomeBannerEditorDialog({super.key});

  @override
  State<HomeBannerEditorDialog> createState() => _HomeBannerEditorDialogState();
}

class _HomeBannerEditorDialogState extends State<HomeBannerEditorDialog> {
  final _titleController = TextEditingController();
  final _linkController = TextEditingController();
  XFile? _image;
  bool _saving = false;

  @override
  void dispose() {
    _titleController.dispose();
    _linkController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await chooseImage(context);
    if (picked != null && mounted) setState(() => _image = picked);
  }

  Future<void> _save() async {
    final link = _linkController.text.trim();
    final uri = Uri.tryParse(link);
    if (_image == null) {
      message(context, 'Please select a thumbnail image.');
      return;
    }
    if (uri == null ||
        !(uri.scheme == 'https' || uri.scheme == 'http') ||
        uri.host.isEmpty) {
      message(context, 'Please enter a valid http or https link.');
      return;
    }

    setState(() => _saving = true);
    try {
      final imageUrl = await uploadSelectedImage(_image!);
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('Please login again.');

      await db.collection('homeBanners').add({
        'title': _titleController.text.trim(),
        'imageUrl': imageUrl,
        'linkUrl': link,
        'createdAt': FieldValue.serverTimestamp(),
        'createdBy': user.uid,
      });

      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        message(context, 'Could not add thumbnail: ${e.toString()}');
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Home Thumbnail'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OutlinedButton.icon(
              onPressed: _saving ? null : _pickImage,
              icon: const Icon(Icons.image_outlined),
              label: Text(_image == null ? 'CHOOSE IMAGE' : _image!.name),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              decoration: decoration('Title (optional)', Icons.title),
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _linkController,
              decoration: decoration('Destination URL', Icons.link),
              keyboardType: TextInputType.url,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: lime,
            foregroundColor: dark,
          ),
          child: _saving
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('SAVE'),
        ),
      ],
    );
  }
}

// EXPLORE BATCHES

class ExploreBatchesScreen extends StatelessWidget {
  const ExploreBatchesScreen({super.key});

  String _date(dynamic value) {
    final d = value is Timestamp ? value.toDate() : value is DateTime ? value : null;
    if (d == null) return 'Not set';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('batches').where('isActive', isEqualTo: true).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return const Center(child: Text('Could not load batches.'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snapshot.data!.docs;
        if (docs.isEmpty) return const Center(child: Text('No batches available right now.'));
        return ListView(padding: const EdgeInsets.all(16), children: docs.map((doc) {
          final data = doc.data();
          return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: db.collection('users').doc(uid).collection('batchAccess').doc(doc.id).snapshots(),
            builder: (context, access) {
              final a = access.data?.data() ?? <String, dynamic>{};
              final exp = a['expiresAt']; final src = a['source'];
              final hasAccess = access.data?.exists == true &&
                (src == 'admin' || src == 'self' || src == 'payment' ||
                (src == 'rewarded_ads' && exp is Timestamp && exp.toDate().isAfter(DateTime.now())));
              final name = data['name']?.toString() ?? 'Batch';
              final image = data['thumbnailUrl']?.toString() ?? '';
              return Card(margin: const EdgeInsets.only(bottom: 16), clipBehavior: Clip.antiAlias,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (image.isNotEmpty) Image.network(image, height: 160, width: double.infinity, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => batchPlaceholder()) else batchPlaceholder(),
                  Padding(padding: const EdgeInsets.all(15), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Row(children: [
                      const Icon(Icons.calendar_month, size: 16, color: secondaryText),
                      const SizedBox(width: 6),
                      Expanded(child: Text('Start: ${_date(data['startDate'])}  •  End: ${_date(data['endDate'])}',
                        style: const TextStyle(color: secondaryText, fontSize: 12))),
                    ]),
                    const SizedBox(height: 6),
                    const Row(children: [
                      Icon(Icons.menu_book, size: 16, color: secondaryText), SizedBox(width: 6),
                      Expanded(child: Text('Complete Batch Lectures and Notes',
                        style: TextStyle(color: secondaryText, fontSize: 12))),
                    ]),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(child: OutlinedButton(
                        style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF2563EB),
                          side: const BorderSide(color: Color(0xFF2563EB)), padding: const EdgeInsets.symmetric(vertical: 13)),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => StudentBatchContentScreen(batchId: doc.id, batchName: name, previewOnly: true))),
                        child: const Text('STUDY', style: TextStyle(fontWeight: FontWeight.bold)))),
                      const SizedBox(width: 10),
                      Expanded(child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF65A30D), foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13)),
                        onPressed: access.connectionState == ConnectionState.waiting || hasAccess ? null : () async {
                          try {
                            await db.collection('users').doc(uid).collection('batchAccess').doc(doc.id).set({
                              'batchId': doc.id, 'batchName': name, 'grantedAt': FieldValue.serverTimestamp(),
                              'grantedBy': uid, 'source': 'self',
                            });
                            if (context.mounted) message(context, 'Batch added to My Batches.');
                          } catch (e) {
                            if (context.mounted) message(context, 'Could not add batch: $e');
                          }
                        },
                        child: Text(hasAccess ? 'ENROLLED' : 'ENROLL NOW', style: const TextStyle(fontWeight: FontWeight.bold)))),
                    ]),
                  ])),
                ]));
            },
          );
        }).toList());
      },
    );
  }
}

// MANAGE STUDENTS AND LIFETIME ACCESS

class ManageStudentsScreen extends StatelessWidget {
  const ManageStudentsScreen({super.key});

  Future<void> giveAccess(
    BuildContext context,
    String studentId,
    String studentName,
  ) async {
    final batches = await db.collection('batches').get();

    if (!context.mounted) return;

    if (batches.docs.isEmpty) {
      message(context, 'Create a batch first.');
      return;
    }

    String? selectedId = batches.docs.first.id;

    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Give Access to $studentName'),
          content: DropdownButtonFormField<String>(
            value: selectedId,
            isExpanded: true,
            items: batches.docs.map((doc) {
              return DropdownMenuItem(
                value: doc.id,
                child: Text(doc.data()['name']?.toString() ?? 'Batch'),
              );
            }).toList(),
            onChanged: (value) {
              setDialogState(() => selectedId = value);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, selectedId),
              child: const Text('GIVE ACCESS'),
            ),
          ],
        ),
      ),
    );

    if (chosen == null) return;

    final batchDoc = batches.docs.firstWhere((d) => d.id == chosen);
    final adminUid = FirebaseAuth.instance.currentUser?.uid ?? '';

    try {
      await db
          .collection('users')
          .doc(studentId)
          .collection('batchAccess')
          .doc(chosen)
          .set({
        'batchId': chosen,
        'batchName': batchDoc.data()['name'] ?? '',
        'grantedAt': FieldValue.serverTimestamp(),
        'grantedBy': adminUid,
        'source': 'admin',
      });

      if (context.mounted) message(context, 'Batch access granted.');
    } catch (e) {
      if (context.mounted) message(context, 'Could not grant access: $e');
    }
  }

  Future<void> cancelSubscription(
    BuildContext context,
    String studentId,
    String batchId,
    String batchName,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Revoke Batch Access?'),
        content: Text(
          'Cancel "$batchName" access for this student? The student will no longer be able to open this batch.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('KEEP ACCESS'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('REVOKE ACCESS'),
          ),
        ],
      ),
    );

    if (confirm != true) return;


    try {
      // First revoke the actual batch access.
      await db
          .collection('users')
          .doc(studentId)
          .collection('batchAccess')
          .doc(batchId)
          .delete();

      if (context.mounted) {
        message(context, 'Batch access revoked.');
      }
    } catch (e) {
      if (context.mounted) {
        message(
          context,
          'Access may have been revoked, but an update failed: $e',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Students')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('users').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load students.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final students = snapshot.data!.docs
              .where((d) => d.data()['role'] == 'student')
              .toList();

          if (students.isEmpty) {
            return const Center(child: Text('No students found.'));
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: students.map((doc) {
              final data = doc.data();
              final name = data['name']?.toString() ?? 'Student';
              final email = data['email']?.toString() ?? '';

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  leading: const CircleAvatar(
                    backgroundColor: lightGreen,
                    child: Icon(Icons.person, color: green),
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: dark,
                    ),
                  ),
                  subtitle: Text(email),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    const Divider(),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'ACTIVE BATCH ACCESS',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: dark,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: db
                          .collection('users')
                          .doc(doc.id)
                          .collection('batchAccess')
                          .snapshots(),
                      builder: (context, accessSnapshot) {
                        if (accessSnapshot.hasError) {
                          return const Padding(
                            padding: EdgeInsets.all(8),
                            child: Text(
                              'Could not load subscriptions.',
                              style: TextStyle(color: Colors.red),
                            ),
                          );
                        }

                        if (!accessSnapshot.hasData) {
                          return const Padding(
                            padding: EdgeInsets.all(12),
                            child: Center(
                              child: CircularProgressIndicator(),
                            ),
                          );
                        }

                        final accessDocs = accessSnapshot.data!.docs;

                        if (accessDocs.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 10),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'No active batch access.',
                                style: TextStyle(color: secondaryText),
                              ),
                            ),
                          );
                        }

                        return Column(
                          children: accessDocs.map((accessDoc) {
                            final accessData = accessDoc.data();
                            final batchId = accessDoc.id;
                            final batchName =
                                accessData['batchName']?.toString() ??
                                    'Batch';

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: lightGreen,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.school,
                                    color: green,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      batchName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => cancelSubscription(
                                      context,
                                      doc.id,
                                      batchId,
                                      batchName,
                                    ),
                                    style: TextButton.styleFrom(
                                      foregroundColor: Colors.red,
                                    ),
                                    child: const Text('CANCEL'),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => giveAccess(context, doc.id, name),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: lime,
                          foregroundColor: dark,
                        ),
                        icon: const Icon(Icons.add),
                        label: const Text('GIVE LIFETIME ACCESS'),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}

// MY BATCHES

class MyBatchesScreen extends StatelessWidget {
  const MyBatchesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('users').doc(uid).collection('batchAccess').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return const Center(child: Text('Could not load your batches.'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snapshot.data!.docs.where((doc) {
          final d = doc.data(); final src = d['source']; final exp = d['expiresAt'];
          return src == 'admin' || src == 'self' || src == 'payment' ||
            (src == 'rewarded_ads' && exp is Timestamp && exp.toDate().isAfter(DateTime.now()));
        }).toList();
        if (docs.isEmpty) return const Center(child: Text('No active batches. Explore batches to enroll.'));
        return ListView(padding: const EdgeInsets.all(16), children: docs.map((accessDoc) {
          final id = accessDoc.id;
          return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            future: db.collection('batches').doc(id).get(),
            builder: (context, batch) {
              if (!batch.hasData || !batch.data!.exists) return const SizedBox.shrink();
              final data = batch.data!.data()!; final name = data['name']?.toString() ?? 'Batch';
              final image = data['thumbnailUrl']?.toString() ?? '';
              return Card(margin: const EdgeInsets.only(bottom: 12), child: ListTile(
                leading: image.isEmpty ? const Icon(Icons.school, color: green) :
                  ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(image, width: 54, height: 54,
                    fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.school, color: green))),
                title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('Open batch overview and content'),
                trailing: const Icon(Icons.chevron_right, color: green),
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => StudentBatchContentScreen(batchId: id, batchName: name))),
              ));
            },
          );
        }).toList());
      },
    );
  }
}

// READ-ONLY STUDENT CONTENT

class StudentBatchContentScreen extends StatelessWidget {
  final String batchId, batchName, parentId, title;
  final bool previewOnly;
  const StudentBatchContentScreen({super.key, required this.batchId, required this.batchName,
    this.previewOnly = false, this.parentId = '', String? title}) : title = title ?? batchName;

  bool _valid(DocumentSnapshot<Map<String, dynamic>>? doc) {
    if (doc == null || !doc.exists) return false;
    final d = doc.data() ?? <String, dynamic>{}; final src = d['source']; final exp = d['expiresAt'];
    return src == 'admin' || src == 'self' || src == 'payment' ||
      (src == 'rewarded_ads' && exp is Timestamp && exp.toDate().isAfter(DateTime.now()));
  }

  Widget _contentList(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('batches').doc(batchId).collection('items')
        .where('parentId', isEqualTo: parentId).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return const Center(child: Text('Could not load batch content.'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snapshot.data!.docs;
        if (docs.isEmpty) return const Center(child: Text('No content in this folder.'));
        final folders = docs.where((d) => d.data()['type'] == 'folder').toList();
        final resources = docs.where((d) => d.data()['type'] == 'resource').toList();
        return ListView(padding: const EdgeInsets.all(16), children: [
          if (folders.isNotEmpty) ...[
            const Text('FOLDERS', style: TextStyle(fontWeight: FontWeight.bold)), const SizedBox(height: 8),
            ...folders.map((doc) {
              final name = doc.data()['title']?.toString() ?? 'Folder';
              return Card(child: ListTile(leading: const Icon(Icons.folder_rounded, color: green, size: 30),
                title: Text(name), trailing: const Icon(Icons.chevron_right, color: green),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) =>
                  StudentBatchContentScreen(batchId: batchId, batchName: batchName, previewOnly: previewOnly,
                    parentId: doc.id, title: name)))));
            }),
          ],
          if (resources.isNotEmpty) ...[
            const SizedBox(height: 16), const Text('STUDY RESOURCES', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ...resources.map((doc) {
              final d = doc.data(); final name = d['title']?.toString() ?? 'Resource';
              final category = d['category']?.toString() ?? 'Other'; final url = d['url']?.toString() ?? '';
              final thumb = d['thumbnailUrl']?.toString() ?? '';
              return Card(child: ListTile(
                leading: thumb.isEmpty ? const Icon(Icons.insert_drive_file, color: green) :
                  Image.network(thumb, width: 45, height: 45, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(Icons.insert_drive_file)),
                title: Text(name), subtitle: Text(category),
                trailing: IconButton(icon: const Icon(Icons.open_in_new, color: green),
                  onPressed: () { if (url.isNotEmpty) openResourceLink(context, url);
                    else message(context, 'Resource link is missing.'); }),
                onTap: () { if (url.isNotEmpty) openResourceLink(context, url);
                  else message(context, 'Resource link is missing.'); },
              ));
            }),
          ],
        ]);
      },
    );
  }

  Widget _overview() {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: db.collection('batches').doc(batchId).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return const Center(child: Text('Could not load batch overview.'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final d = snapshot.data!.data() ?? <String, dynamic>{};
        final description = d['description']?.toString().trim() ?? '';
        final image = d['thumbnailUrl']?.toString() ?? '';
        return ListView(padding: const EdgeInsets.all(16), children: [
          if (image.isNotEmpty) ClipRRect(borderRadius: BorderRadius.circular(14),
            child: Image.network(image, height: 190, width: double.infinity, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => batchPlaceholder())),
          const SizedBox(height: 16),
          Text(batchName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Text(description.isEmpty ? 'No batch description available.' : description,
            style: const TextStyle(color: secondaryText, height: 1.5)),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: db.collection('users').doc(uid).collection('batchAccess').doc(batchId).snapshots(),
      builder: (context, access) {
        if (!previewOnly) {
          if (access.connectionState == ConnectionState.waiting) return const LoadingScreen();
          if (access.hasError || !_valid(access.data)) return Scaffold(
            appBar: AppBar(title: const Text('Batch Locked')),
            body: const Center(child: Padding(padding: EdgeInsets.all(24),
              child: Text('Your access to this batch is not active. Contact support if you need help.',
                textAlign: TextAlign.center))));
        }
        if (parentId.isNotEmpty) return Scaffold(
          appBar: AppBar(title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
          body: _contentList(context));
        return DefaultTabController(length: 2, child: Scaffold(
          appBar: AppBar(title: Text(batchName, maxLines: 1, overflow: TextOverflow.ellipsis),
            bottom: const TabBar(tabs: [
              Tab(text: 'OVERVIEW', icon: Icon(Icons.info_outline)),
              Tab(text: 'CONTENT', icon: Icon(Icons.menu_book_outlined)),
            ])),
          body: TabBarView(children: [_overview(), _contentList(context)]),
        ));
      },
    );
  }
}

// PROFILE


class NotificationCenterScreen extends StatelessWidget {
  const NotificationCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('announcements').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load notifications.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs.toList()
            ..sort((a, b) {
              final av = a.data()['createdAt'];
              final bv = b.data()['createdAt'];
              final at = av is Timestamp ? av.millisecondsSinceEpoch : 0;
              final bt = bv is Timestamp ? bv.millisecondsSinceEpoch : 0;
              return bt.compareTo(at);
            });
          if (docs.isEmpty) {
            return const Center(child: Text('No notifications yet.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final data = docs[index].data();
              final title = data['title']?.toString() ?? 'TOPRANK Update';
              final body = data['message']?.toString() ?? '';
              final url = data['resourceUrl']?.toString() ?? '';
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: lightGreen,
                    child: Icon(Icons.notifications_active, color: green),
                  ),
                  title: Text(title,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(body),
                  trailing: url.isNotEmpty
                      ? const Icon(Icons.open_in_new, color: green)
                      : null,
                  onTap: url.isEmpty
                      ? null
                      : () => openResourceLink(context, url),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(title: const Text('My Profile')),
      body: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            const CircleAvatar(
              radius: 42,
              backgroundColor: lightGreen,
              child: Icon(Icons.person, size: 48, color: green),
            ),
            const SizedBox(height: 16),
            Text(
              user?.displayName ?? 'Student',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: dark,
              ),
            ),
            const SizedBox(height: 6),
            Text(user?.email ?? ''),
            const SizedBox(height: 25),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => FirebaseAuth.instance.signOut(),
                icon: const Icon(Icons.logout),
                label: const Text('LOGOUT'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
