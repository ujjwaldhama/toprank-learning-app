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
import 'package:google_mobile_ads/google_mobile_ads.dart';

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
  runApp(const TopRankBootstrap());
}

class TopRankBootstrap extends StatefulWidget {
  const TopRankBootstrap({super.key});

  @override
  State<TopRankBootstrap> createState() => _TopRankBootstrapState();
}

class _TopRankBootstrapState extends State<TopRankBootstrap> {
  late final Future<void> _startup = _initializeFirebase();

  Future<void> _initializeFirebase() async {
    await Firebase.initializeApp();
    _initializeOptionalServices();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _startup,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return StartupErrorApp(error: snapshot.error.toString());
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              backgroundColor: Colors.white,
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: lime),
                    SizedBox(height: 18),
                    Text('Starting TOPRANK...'),
                  ],
                ),
              ),
            ),
          );
        }
        return const TopRankApp();
      },
    );
  }
}

Future<void> _initializeOptionalServices() async {
  try {
    await MobileAds.instance.updateRequestConfiguration(
      RequestConfiguration(
        ageRestrictedTreatment: AgeRestrictedTreatment.teen,
        maxAdContentRating: MaxAdContentRating.t,
      ),
    );
    await MobileAds.instance.initialize();
  } catch (e, stack) {
    debugPrint('TOPRANK Ads initialization failed: $e');
    debugPrintStack(stackTrace: stack);
  }

  try {
    await TopRankNotifications.initialize();
  } catch (e, stack) {
    debugPrint('TOPRANK Notifications initialization failed: $e');
    debugPrintStack(stackTrace: stack);
  }
}

class StartupErrorApp extends StatelessWidget {
  final String error;
  const StartupErrorApp({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, color: Colors.red, size: 56),
                    const SizedBox(height: 16),
                    const Text(
                      'TOPRANK startup error',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'App could not connect to Firebase during startup. Share this error with the app developer:',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    SelectableText(error, textAlign: TextAlign.center),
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
            if (role == 'student') return const HomeScreen();

            return const ProblemScreen(text: 'Invalid account role.');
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
            subtitle: 'Give or cancel lifetime batch access',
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
                      subtitle: Text(
                        '${active ? 'Active' : 'Inactive'} • ₹${data['price'] ?? 0}',
                      ),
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
  late final TextEditingController price;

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
    price = TextEditingController(text: data['price']?.toString() ?? '');
    imageUrl = data['thumbnailUrl']?.toString();
    active = data['isActive'] != false;
  }

  @override
  void dispose() {
    name.dispose();
    description.dispose();
    price.dispose();
    super.dispose();
  }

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
    final cost = num.tryParse(price.text.trim());

    if (batchName.isEmpty) {
      message(context, 'Enter batch name');
      return;
    }
    if (cost == null || cost < 0) {
      message(context, 'Enter a valid price');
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
        'price': cost,
        'isActive': active,
        'thumbnailUrl': url,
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
            TextField(
              controller: price,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: decoration('Price (₹)', Icons.currency_rupee),
            ),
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

// PAYMENT SETTINGS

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
          BottomNavigationBarItem(
            icon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.explore),
            label: 'Explore',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.menu_book),
            label: 'My Batches',
          ),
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
      ],
    );
  }
}

// REWARDED ADS CONFIGURATION

const String adsWorkerUrl =
    'https://toprank-notification-worker.toprank-notification-sender.workers.dev';
const String rewardedAdUnitId = 'ca-app-pub-5659609052580285/4421457009';

// REWARDED BATCH UNLOCK

class RewardedBatchUnlockButton extends StatefulWidget {
  final String batchId;
  final String batchName;

  const RewardedBatchUnlockButton({
    super.key,
    required this.batchId,
    required this.batchName,
  });

  @override
  State<RewardedBatchUnlockButton> createState() =>
      _RewardedBatchUnlockButtonState();
}

class _RewardedBatchUnlockButtonState
    extends State<RewardedBatchUnlockButton> {
  bool busy = false;

  Future<String?> _getRewardSession(String uid, String idToken) async {
    final response = await http.post(
      Uri.parse('$adsWorkerUrl/ads/session'),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'batchId': widget.batchId}),
    );

    if (response.statusCode != 200) {
      throw Exception('Could not start ad reward session.');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return data['sessionId']?.toString();
  }

  Future<void> watchAd() async {
    if (busy) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      message(context, 'Please login again.');
      return;
    }

    setState(() => busy = true);

    try {
      final idToken = await user.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        throw Exception('Login verification failed.');
      }

      final sessionId = await _getRewardSession(user.uid, idToken);
      if (sessionId == null || sessionId.isEmpty) {
        throw Exception('Could not prepare the reward session.');
      }

      RewardedAd.load(
        adUnitId: rewardedAdUnitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            ad.setServerSideOptions(
              ServerSideVerificationOptions(
                userId: user.uid,
                customData: sessionId,
              ),
            );

            ad.fullScreenContentCallback = FullScreenContentCallback(
              onAdDismissedFullScreenContent: (ad) {
                ad.dispose();
                if (mounted) setState(() => busy = false);
              },
              onAdFailedToShowFullScreenContent: (ad, error) {
                ad.dispose();
                if (mounted) {
                  setState(() => busy = false);
                  message(context, 'Ad could not be shown. Please try again.');
                }
              },
            );

            ad.show(
              onUserEarnedReward: (ad, reward) {
                if (mounted) {
                  message(
                    context,
                    'Reward received. Verifying it securely...',
                  );
                }
              },
            );
          },
          onAdFailedToLoad: (error) {
            if (mounted) {
              setState(() => busy = false);
              message(context, 'Ad is not available right now. Try again later.');
            }
          },
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        message(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();

    final progressRef = db
        .collection('users')
        .doc(user.uid)
        .collection('adUnlockProgress')
        .doc(widget.batchId);

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: progressRef.snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() ?? {};
        final count = (data['rewardCount'] as num?)?.toInt() ?? 0;
        final progress = count.clamp(0, 6);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Watch 6 rewarded ads to unlock ${widget.batchName} for 6 hours. '
              'Progress: $progress/6',
              style: const TextStyle(
                color: secondaryText,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 9),
            primaryButton(
              text: busy ? 'LOADING AD...' : 'WATCH REWARDED AD',
              loading: busy,
              onPressed: busy ? null : watchAd,
            ),
          ],
        );
      },
    );
  }
}

// EXPLORE BATCHES

class ExploreBatchesScreen extends StatelessWidget {
  const ExploreBatchesScreen({super.key});

  bool _hasActiveAccess(Map<String, dynamic>? access) {
    if (access == null) return false;
    if (access['source'] == 'admin') return true;
    final expiry = access['expiresAt'];
    return expiry is Timestamp && expiry.toDate().isAfter(DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db
          .collection('batches')
          .where('isActive', isEqualTo: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Could not load batches.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snapshot.data!.docs;
        if (docs.isEmpty) {
          return const Center(child: Text('No batches available right now.'));
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: docs.map((doc) {
            final data = doc.data();

            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: db
                  .collection('users')
                  .doc(uid)
                  .collection('batchAccess')
                  .doc(doc.id)
                  .snapshots(),
              builder: (context, access) {
                final accessData = access.data?.data();
                final hasAccess = _hasActiveAccess(accessData);
                final name = data['name']?.toString() ?? 'Batch';
                final image = data['thumbnailUrl']?.toString() ?? '';

                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (image.isNotEmpty)
                        Image.network(
                          image,
                          height: 160,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => batchPlaceholder(),
                        )
                      else
                        batchPlaceholder(),
                      Padding(
                        padding: const EdgeInsets.all(15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              data['description']?.toString() ?? '',
                              style: const TextStyle(color: secondaryText),
                            ),
                            const SizedBox(height: 12),
                            if (access.connectionState == ConnectionState.waiting)
                              const LinearProgressIndicator()
                            else if (hasAccess)
                              primaryButton(
                                text: 'OPEN BATCH',
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => StudentBatchContentScreen(
                                      batchId: doc.id,
                                      batchName: name,
                                    ),
                                  ),
                                ),
                              )
                            else
                              RewardedBatchUnlockButton(
                                batchId: doc.id,
                                batchName: name,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          }).toList(),
        );
      },
    );
  }
}

// MANAGE STUDENTS, GIVE SUBSCRIPTION AND CANCEL SUBSCRIPTION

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
        title: const Text('Cancel Subscription?'),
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
            child: const Text('CANCEL SUBSCRIPTION'),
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
        message(context, 'Subscription cancelled. Batch access revoked.');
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
                        'ACTIVE SUBSCRIPTIONS',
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
                                'No active subscriptions.',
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
                        label: const Text('GIVE SUBSCRIPTION'),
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
      stream: db
          .collection('users')
          .doc(uid)
          .collection('batchAccess')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Could not load your batches.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snapshot.data!.docs.where((accessDoc) {
          final accessData = accessDoc.data();
          if (accessData['source'] == 'admin') return true;
          final expiry = accessData['expiresAt'];
          return expiry is Timestamp && expiry.toDate().isAfter(DateTime.now());
        }).toList();
        if (docs.isEmpty) {
          return const Center(
            child: Text('You do not have any active batch access right now.'),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: docs.map((accessDoc) {
            final batchId = accessDoc.id;

            return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              future: db.collection('batches').doc(batchId).get(),
              builder: (context, batch) {
                if (!batch.hasData || !batch.data!.exists) {
                  return const SizedBox.shrink();
                }

                final data = batch.data!.data()!;
                final name = data['name']?.toString() ?? 'Batch';
                final image = data['thumbnailUrl']?.toString() ?? '';

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: image.isEmpty
                        ? const Icon(Icons.school, color: green)
                        : Image.network(
                            image,
                            width: 50,
                            height: 50,
                            fit: BoxFit.cover,
                          ),
                    title: Text(
                      name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(accessDoc.data()['source'] == 'admin' ? 'Lifetime access' : 'Access active for 6 hours'),
                    trailing: const Icon(Icons.chevron_right, color: green),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => StudentBatchContentScreen(
                          batchId: batchId,
                          batchName: name,
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          }).toList(),
        );
      },
    );
  }
}

// READ-ONLY STUDENT CONTENT

class StudentBatchContentScreen extends StatelessWidget {
  final String batchId;
  final String batchName;
  final String parentId;
  final String title;

  const StudentBatchContentScreen({
    super.key,
    required this.batchId,
    required this.batchName,
    this.parentId = '',
    String? title,
  }) : title = title ?? batchName;

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;

    // Stream keeps the screen updated if admin cancels access.
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: db
          .collection('users')
          .doc(uid)
          .collection('batchAccess')
          .doc(batchId)
          .snapshots(),
      builder: (context, access) {
        if (access.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }

        final accessData = access.data?.data();
        final expiry = accessData?['expiresAt'];
        final hasValidAccess = access.data?.exists == true &&
            (accessData?['source'] == 'admin' ||
                (expiry is Timestamp &&
                    expiry.toDate().isAfter(DateTime.now())));

        if (access.hasError || !hasValidAccess) {
          return Scaffold(
            appBar: AppBar(title: const Text('Batch Locked')),
            body: const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Your access to this batch is not active. Contact support if you need help.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: db
                .collection('batches')
                .doc(batchId)
                .collection('items')
                .where('parentId', isEqualTo: parentId)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(
                  child: Text('Could not load batch content.'),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final docs = snapshot.data!.docs;
              if (docs.isEmpty) {
                return const Center(child: Text('No content in this folder.'));
              }

              final folders =
                  docs.where((d) => d.data()['type'] == 'folder').toList();
              final resources =
                  docs.where((d) => d.data()['type'] == 'resource').toList();

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (folders.isNotEmpty) ...[
                    const Text(
                      'FOLDERS',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    ...folders.map((doc) {
                      final data = doc.data();
                      final name = data['title']?.toString() ?? 'Folder';

                      return Card(
                        child: ListTile(
                          leading: const Icon(
                            Icons.folder_rounded,
                            color: green,
                            size: 30,
                          ),
                          title: Text(name),
                          trailing: const Icon(
                            Icons.chevron_right,
                            color: green,
                          ),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => StudentBatchContentScreen(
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
                    const SizedBox(height: 16),
                    const Text(
                      'STUDY RESOURCES',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    ...resources.map((doc) {
                      final data = doc.data();
                      final name = data['title']?.toString() ?? 'Resource';
                      final category =
                          data['category']?.toString() ?? 'Other';
                      final url = data['url']?.toString() ?? '';
                      final thumb = data['thumbnailUrl']?.toString() ?? '';

                      return Card(
                        child: ListTile(
                          leading: thumb.isEmpty
                              ? const Icon(
                                  Icons.insert_drive_file,
                                  color: green,
                                )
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
                          trailing: IconButton(
                            icon: const Icon(Icons.open_in_new, color: green),
                            onPressed: () {
                              if (url.isNotEmpty) {
                                openResourceLink(context, url);
                              } else {
                                message(context, 'Resource link is missing.');
                              }
                            },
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
