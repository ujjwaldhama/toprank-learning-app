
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

final db = FirebaseFirestore.instance;
final auth = FirebaseAuth.instance;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const TopRankApp());
}

class TopRankApp extends StatelessWidget {
  const TopRankApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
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
      final payload = uri.queryParameters['start'];
      if (payload != null && payload.isNotEmpty) {
        final telegramUri = Uri(
          scheme: 'tg',
          host: 'resolve',
          queryParameters: {
            'domain': uri.pathSegments.first,
            'start': payload,
          },
        );
        if (await launchUrl(
          telegramUri,
          mode: LaunchMode.externalApplication,
        )) return;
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

Widget batchPlaceholder() {
  return Container(
    height: 65,
    width: 75,
    color: lightGreen,
    child: const Icon(Icons.school, color: green, size: 32),
  );
}

Future<String> uploadImageToSupabase(XFile picked) async {
  final user = auth.currentUser;
  if (user == null) throw Exception('Please login again');

  final bytes = await picked.readAsBytes();
  if (bytes.length > 2 * 1024 * 1024) {
    throw Exception('Image must be under 2 MB');
  }

  final name = picked.name.toLowerCase();
  String mime = 'image/jpeg';
  if (name.endsWith('.png')) mime = 'image/png';
  if (name.endsWith('.webp')) mime = 'image/webp';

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
      'mimeType': mime,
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

// AUTH GATE

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: auth.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }
        final user = snapshot.data;
        if (user == null) return const LoginScreen();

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
  Widget build(BuildContext context) => const Scaffold(
        body: Center(child: CircularProgressIndicator(color: green)),
      );
}

class ProblemScreen extends StatelessWidget {
  final String text;
  const ProblemScreen({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 55, color: green),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(text, textAlign: TextAlign.center),
            ),
            ElevatedButton(
              onPressed: () => auth.signOut(),
              child: const Text('LOGOUT'),
            ),
          ],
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
      await auth.signInWithEmailAndPassword(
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
                      icon: Icon(hide ? Icons.visibility : Icons.visibility_off),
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
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SignupScreen()),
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
      final credential = await auth.createUserWithEmailAndPassword(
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
      if (mounted) message(context, 'Account profile setup failed.');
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
      await auth.sendPasswordResetEmail(email: email.text.trim());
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

// BRAND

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

// ADMIN DASHBOARD

class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final user = auth.currentUser;
    return Scaffold(
      appBar: AppBar(
        title: const Text('TOPRANK ADMIN',
            style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            onPressed: () => auth.signOut(),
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
                const Icon(Icons.admin_panel_settings, color: green, size: 42),
                const SizedBox(height: 12),
                const Text('OWNER ADMIN',
                    style: TextStyle(color: green, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(
                  'Welcome ${user?.displayName?.isNotEmpty == true ? user!.displayName! : 'Admin'}!',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: dark,
                  ),
                ),
                Text(user?.email ?? '',
                    style: const TextStyle(color: secondaryText)),
              ],
            ),
          ),
          const SizedBox(height: 25),
          const Text('ADMIN PANEL',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          AdminTile(
            icon: Icons.school,
            title: 'Manage Batches',
            subtitle: 'Create, edit and delete batches',
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ManageBatchesScreen())),
          ),
          AdminTile(
            icon: Icons.folder,
            title: 'Manage Folders & Content',
            subtitle: 'Manage folders and resources',
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ChooseBatchScreen())),
          ),
          AdminTile(
            icon: Icons.payments,
            title: 'Pending Payments',
            subtitle: 'Verify payments and approve subscriptions',
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const AdminPaymentsScreen())),
          ),
          AdminTile(
            icon: Icons.card_giftcard,
            title: 'Give Subscription',
            subtitle: 'Manually assign a batch to a student',
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const GiveSubscriptionScreen())),
          ),
          AdminTile(
            icon: Icons.account_balance_wallet,
            title: 'Payment Settings',
            subtitle: 'Set UPI ID and upload QR code',
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const PaymentSettingsScreen())),
          ),
          AdminTile(
            icon: Icons.people,
            title: 'Manage Students',
            subtitle: 'View registered students',
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ManageStudentsScreen())),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => auth.signOut(),
            icon: const Icon(Icons.logout),
            label: const Text('LOGOUT'),
          ),
        ],
      ),
    );
  }
}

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
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.bold, color: dark)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right, color: green),
      ),
    );
  }
}

// PAYMENT SETTINGS WITH QR

class PaymentSettingsScreen extends StatefulWidget {
  const PaymentSettingsScreen({super.key});

  @override
  State<PaymentSettingsScreen> createState() => _PaymentSettingsScreenState();
}

class _PaymentSettingsScreenState extends State<PaymentSettingsScreen> {
  final upi = TextEditingController();
  XFile? qrImage;
  String? qrImageUrl;
  bool removeQr = false;
  bool loading = false;
  bool fetching = true;

  @override
  void initState() {
    super.initState();
    loadSettings();
  }

  Future<void> loadSettings() async {
    try {
      final doc = await db.collection('appSettings').doc('payment').get();
      if (doc.exists && mounted) {
        upi.text = doc.data()?['upiId']?.toString() ?? '';
        qrImageUrl = doc.data()?['qrCodeUrl']?.toString();
      }
    } catch (_) {
      if (mounted) message(context, 'Could not load payment settings');
    }
    if (mounted) setState(() => fetching = false);
  }

  @override
  void dispose() {
    upi.dispose();
    super.dispose();
  }

  Future<void> pickQr() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      final file = picked.name.toLowerCase();
      if (bytes.length > 2 * 1024 * 1024) {
        message(context, 'QR image must be under 2 MB');
        return;
      }
      if (!(file.endsWith('.jpg') ||
          file.endsWith('.jpeg') ||
          file.endsWith('.png') ||
          file.endsWith('.webp'))) {
        message(context, 'Choose JPG, PNG or WEBP');
        return;
      }

      setState(() {
        qrImage = picked;
        removeQr = false;
      });
    } catch (_) {
      if (mounted) message(context, 'Could not open gallery');
    }
  }

  Widget qrPreview() {
    if (qrImage != null) {
      return FutureBuilder<Uint8List>(
        future: qrImage!.readAsBytes(),
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return Image.memory(
              snapshot.data!,
              height: 220,
              width: 220,
              fit: BoxFit.contain,
            );
          }
          return const SizedBox(
            height: 220,
            child: Center(child: CircularProgressIndicator()),
          );
        },
      );
    }

    if (!removeQr && qrImageUrl != null && qrImageUrl!.isNotEmpty) {
      return Image.network(
        qrImageUrl!,
        height: 220,
        width: 220,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.qr_code_2, size: 100, color: green),
      );
    }

    return const SizedBox(
      height: 180,
      child: Center(
        child: Icon(Icons.qr_code_2, size: 100, color: green),
      ),
    );
  }

  Future<void> save() async {
    final value = upi.text.trim();
    if (!value.contains('@') || value.length < 5) {
      message(context, 'Enter a valid UPI ID');
      return;
    }

    setState(() => loading = true);
    try {
      String? url = qrImageUrl;
      if (qrImage != null) {
        url = await uploadImageToSupabase(qrImage!);
      }
      if (removeQr) url = null;

      await db.collection('appSettings').doc('payment').set({
        'upiId': value,
        'qrCodeUrl': url,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        setState(() {
          qrImageUrl = url;
          qrImage = null;
          removeQr = false;
        });
        message(context, 'Payment settings saved');
      }
    } catch (e) {
      if (mounted) {
        message(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Payment Settings')),
      body: fetching
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Parent/Guardian UPI ID',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Use a UPI account managed by your parent or guardian.',
                  style: TextStyle(color: secondaryText),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: upi,
                  decoration: decoration(
                    'UPI ID',
                    Icons.account_balance_wallet,
                  ),
                ),
                const SizedBox(height: 25),
                const Text(
                  'OFFICIAL UPI QR CODE',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFFE5EADF)),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: qrPreview(),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: loading ? null : pickQr,
                  icon: const Icon(Icons.photo_library),
                  label: const Text('UPLOAD QR FROM GALLERY'),
                ),
                TextButton.icon(
                  onPressed: loading
                      ? null
                      : () => setState(() {
                            qrImage = null;
                            removeQr = true;
                          }),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  label: const Text(
                    'REMOVE QR',
                    style: TextStyle(color: Colors.red),
                  ),
                ),
                const Text(
                  'JPG, PNG or WEBP • Maximum 2 MB. Confirm the QR belongs to the intended parent/guardian UPI account.',
                  style: TextStyle(fontSize: 12, color: secondaryText),
                ),
                const SizedBox(height: 22),
                primaryButton(
                  text: 'SAVE PAYMENT SETTINGS',
                  loading: loading,
                  onPressed: save,
                ),
              ],
            ),
    );
  }
}

// BATCH MANAGEMENT

class ManageBatchesScreen extends StatelessWidget {
  const ManageBatchesScreen({super.key});

  Future<void> edit(BuildContext context,
      {String? id, Map<String, dynamic>? data}) async {
    await showDialog(
      context: context,
      builder: (_) => BatchEditorDialog(documentId: id, existing: data),
    );
  }

  Future<void> delete(BuildContext context, String id, String name) async {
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
            child: const Text('DELETE', style: TextStyle(color: Colors.red)),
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
        onPressed: () => edit(context),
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
                      title: Text(name,
                          style: const TextStyle(
                              color: dark, fontWeight: FontWeight.bold)),
                      subtitle: Text(
                        '${active ? 'Active' : 'Inactive'} • ₹${data['price'] ?? 0}',
                      ),
                      trailing: const Icon(Icons.folder_open, color: green),
                    ),
                    const Divider(height: 1),
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: () =>
                              edit(context, id: doc.id, data: data),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('EDIT'),
                        ),
                        TextButton.icon(
                          onPressed: () => delete(context, doc.id, name),
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          label: const Text('DELETE',
                              style: TextStyle(color: Colors.red)),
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

  Future<void> pickImage() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final file = picked.name.toLowerCase();
      if (bytes.length > 2 * 1024 * 1024) {
        message(context, 'Image must be under 2 MB');
        return;
      }
      if (!(file.endsWith('.jpg') ||
          file.endsWith('.jpeg') ||
          file.endsWith('.png') ||
          file.endsWith('.webp'))) {
        message(context, 'Choose JPG, PNG or WEBP');
        return;
      }
      setState(() {
        image = picked;
        removeImage = false;
      });
    } catch (_) {
      if (mounted) message(context, 'Could not open gallery');
    }
  }

  Widget preview() {
    if (image != null) {
      return FutureBuilder<Uint8List>(
        future: image!.readAsBytes(),
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return Image.memory(snapshot.data!,
                height: 150, width: double.infinity, fit: BoxFit.cover);
          }
          return const SizedBox(
            height: 150,
            child: Center(child: CircularProgressIndicator()),
          );
        },
      );
    }
    if (!removeImage && imageUrl != null && imageUrl!.isNotEmpty) {
      return Image.network(
        imageUrl!,
        height: 150,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => batchPlaceholder(),
      );
    }
    return Container(
      height: 150,
      color: lightGreen,
      child: const Center(
        child: Icon(Icons.add_photo_alternate, color: green, size: 45),
      ),
    );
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
      if (image != null) url = await uploadImageToSupabase(image!);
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
      if (editing) {
        await ref.doc(widget.documentId).update(data);
      } else {
        data['createdAt'] = FieldValue.serverTimestamp();
        await ref.add(data);
      }
      if (!mounted) return;
      Navigator.pop(context);
      message(context, editing ? 'Batch updated' : 'Batch created');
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
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: decoration('Price (₹)', Icons.currency_rupee),
            ),
            const SizedBox(height: 16),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('BATCH THUMBNAIL',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: preview(),
            ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: saving ? null : pickImage,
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
            const Text('JPG, PNG or WEBP • Maximum 2 MB',
                style: TextStyle(fontSize: 11, color: secondaryText)),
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
              backgroundColor: lime, foregroundColor: dark),
          child: saving
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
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
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: lightGreen,
                    child: Icon(Icons.school, color: green),
                  ),
                  title: Text(name,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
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

// ADMIN FOLDER MANAGER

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

  Future<void> openEditor(BuildContext context,
      {String? id, Map<String, dynamic>? data, String? forcedType}) async {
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
      BuildContext context, String id, String itemName) async {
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
            child: const Text('DELETE', style: TextStyle(color: Colors.red)),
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
              child: Padding(
                padding: EdgeInsets.all(25),
                child: Text('Could not load content. Check Firestore Rules.',
                    textAlign: TextAlign.center),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs;
          final folders =
              docs.where((d) => d.data()['type'] == 'folder').toList();
          final resources =
              docs.where((d) => d.data()['type'] == 'resource').toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
            children: [
              Text('${folders.length} folder(s) • ${resources.length} resource(s)',
                  style: const TextStyle(color: secondaryText)),
              const SizedBox(height: 12),
              if (folders.isNotEmpty) ...[
                const Text('FOLDERS',
                    style: TextStyle(color: dark, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ...folders.map((doc) {
                  final data = doc.data();
                  final name = data['title']?.toString() ?? 'Untitled Folder';
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 9),
                    child: ListTile(
                      leading: const Icon(Icons.folder_rounded,
                          color: green, size: 30),
                      title: Text(name,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            openEditor(context,
                                id: doc.id, data: data, forcedType: 'folder');
                          } else if (value == 'delete') {
                            deleteItem(context, doc.id, name);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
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
                const Text('STUDY RESOURCES',
                    style: TextStyle(color: dark, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ...resources.map((doc) {
                  final data = doc.data();
                  final name = data['title']?.toString() ?? 'Untitled Resource';
                  final category = data['category']?.toString() ?? 'Other';
                  final url = data['url']?.toString() ?? '';
                  final thumb = data['thumbnailUrl']?.toString() ?? '';
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: thumb.isEmpty
                            ? const SizedBox(
                                width: 45,
                                height: 45,
                                child: ColoredBox(
                                  color: lightGreen,
                                  child: Icon(Icons.link, color: green),
                                ),
                              )
                            : Image.network(
                                thumb,
                                width: 45,
                                height: 45,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    const Icon(Icons.insert_drive_file,
                                        color: green),
                              ),
                      ),
                      title: Text(name,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(category),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            openEditor(context,
                                id: doc.id, data: data, forcedType: 'resource');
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
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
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
              if (docs.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Text('This folder is empty. Tap ADD NEW to add content.'),
                ),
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
    'Video', 'Notes', 'PDF', 'Document', 'Website',
    'Test', 'Image', 'Audio', 'Other'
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

  Future<void> pickImage() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final lower = picked.name.toLowerCase();
      if (bytes.length > 2 * 1024 * 1024) {
        message(context, 'Image must be under 2 MB');
        return;
      }
      if (!(lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.png') ||
          lower.endsWith('.webp'))) {
        message(context, 'Choose JPG, PNG or WEBP');
        return;
      }
      setState(() {
        selectedImage = picked;
        removeImage = false;
      });
    } catch (_) {
      if (mounted) message(context, 'Could not open gallery');
    }
  }

  Widget imagePreview() {
    if (selectedImage != null) {
      return FutureBuilder<Uint8List>(
        future: selectedImage!.readAsBytes(),
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return Image.memory(snapshot.data!,
                height: 130, width: double.infinity, fit: BoxFit.cover);
          }
          return const SizedBox(
            height: 130,
            child: Center(child: CircularProgressIndicator()),
          );
        },
      );
    }
    if (!removeImage && oldImageUrl != null && oldImageUrl!.isNotEmpty) {
      return Image.network(
        oldImageUrl!,
        height: 130,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => placeholder(),
      );
    }
    return placeholder();
  }

  Widget placeholder() => Container(
        height: 130,
        color: lightGreen,
        child: const Center(
          child: Icon(Icons.add_photo_alternate, color: green, size: 40),
        ),
      );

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
        thumbnail = await uploadImageToSupabase(selectedImage!);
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

      if (editing) {
        await collection.doc(widget.itemId).update(data);
      } else {
        data['createdAt'] = FieldValue.serverTimestamp();
        await collection.add(data);
      }

      if (!mounted) return;
      Navigator.pop(context);
      message(context, editing ? 'Updated successfully' : 'Created successfully');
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
      title: Text(editing
          ? (type == 'folder' ? 'Edit Folder' : 'Edit Resource')
          : (type == 'folder' ? 'Create Folder' : 'Add Resource')),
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
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('OPTIONAL THUMBNAIL',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: imagePreview(),
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: saving ? null : pickImage,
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
              const Text('JPG, PNG or WEBP • Maximum 2 MB',
                  style: TextStyle(fontSize: 11, color: secondaryText)),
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
              backgroundColor: lime, foregroundColor: dark),
          child: saving
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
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

  final pages = const [
    StudentWelcomeScreen(),
    ExploreBatchesScreen(),
    MyBatchesScreen(),
    MyPaymentRequestsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('TOPRANK',
            style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
        actions: [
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) => setState(() => index = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.explore), label: 'Explore'),
          NavigationDestination(icon: Icon(Icons.menu_book), label: 'My Batches'),
          NavigationDestination(icon: Icon(Icons.receipt_long), label: 'Payments'),
        ],
      ),
    );
  }
}

class StudentWelcomeScreen extends StatelessWidget {
  const StudentWelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = auth.currentUser;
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
              const Text('HELLO, STUDENT 👋',
                  style: TextStyle(color: green, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Text(
                'Welcome ${user?.displayName?.split(' ').first ?? 'Student'}!',
                style: const TextStyle(
                    fontSize: 24, fontWeight: FontWeight.bold, color: dark),
              ),
              const SizedBox(height: 8),
              const Text('Your learning journey starts here.',
                  style: TextStyle(color: secondaryText)),
            ],
          ),
        ),
        const SizedBox(height: 25),
        const Text('START LEARNING',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        const Text(
          'Explore available batches and request access after making payment.',
          style: TextStyle(color: secondaryText),
        ),
        const SizedBox(height: 18),
        const Icon(Icons.menu_book_outlined, size: 65, color: green),
      ],
    );
  }
}

// EXPLORE BATCHES

class ExploreBatchesScreen extends StatelessWidget {
  const ExploreBatchesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('batches')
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
          children: [
            const Text('EXPLORE BATCHES',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ...docs.map((doc) => BatchCard(
                  batchId: doc.id,
                  data: doc.data(),
                  showPurchase: true,
                )),
          ],
        );
      },
    );
  }
}

// MY BATCHES

class MyBatchesScreen extends StatelessWidget {
  const MyBatchesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = auth.currentUser!.uid;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('users').doc(uid)
          .collection('batchAccess').snapshots(),
      builder: (context, accessSnapshot) {
        if (accessSnapshot.hasError) {
          return const Center(child: Text('Could not load your batches.'));
        }
        if (!accessSnapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final accessDocs = accessSnapshot.data!.docs;
        if (accessDocs.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(25),
              child: Text('You have no active subscriptions yet.',
                  textAlign: TextAlign.center),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('MY BATCHES',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ...accessDocs.map((access) {
              return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                future: db.collection('batches').doc(access.id).get(),
                builder: (context, batchSnapshot) {
                  if (!batchSnapshot.hasData ||
                      !batchSnapshot.data!.exists) {
                    return const SizedBox.shrink();
                  }
                  final data = batchSnapshot.data!.data()!;
                  return BatchCard(
                    batchId: access.id,
                    data: data,
                    showPurchase: false,
                  );
                },
              );
            }),
          ],
        );
      },
    );
  }
}

class BatchCard extends StatelessWidget {
  final String batchId;
  final Map<String, dynamic> data;
  final bool showPurchase;

  const BatchCard({
    super.key,
    required this.batchId,
    required this.data,
    required this.showPurchase,
  });

  @override
  Widget build(BuildContext context) {
    final name = data['name']?.toString() ?? 'Batch';
    final description = data['description']?.toString() ?? '';
    final image = data['thumbnailUrl']?.toString() ?? '';
    final price = data['price'] ?? 0;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5EADF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: image.isEmpty
                ? Container(
                    height: 140,
                    color: lightGreen,
                    child: const Icon(Icons.school, color: green, size: 55),
                  )
                : Image.network(
                    image,
                    height: 140,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => batchPlaceholder(),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold, color: dark)),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(description,
                      style: const TextStyle(color: secondaryText)),
                ],
                const SizedBox(height: 10),
                Text('₹$price',
                    style: const TextStyle(
                        color: green,
                        fontSize: 20,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                primaryButton(
                  text: showPurchase ? 'VIEW & PURCHASE' : 'OPEN BATCH',
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => showPurchase
                          ? PurchaseBatchScreen(batchId: batchId, data: data)
                          : StudentBatchContentScreen(
                              batchId: batchId, batchName: name),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// PURCHASE BATCH WITH QR

class PurchaseBatchScreen extends StatefulWidget {
  final String batchId;
  final Map<String, dynamic> data;

  const PurchaseBatchScreen({
    super.key,
    required this.batchId,
    required this.data,
  });

  @override
  State<PurchaseBatchScreen> createState() => _PurchaseBatchScreenState();
}

class _PurchaseBatchScreenState extends State<PurchaseBatchScreen> {
  final holder = TextEditingController();
  String upiId = '';
  String? qrCodeUrl;
  bool settingsLoading = true;
  bool loading = false;
  bool alreadyHasAccess = false;

  @override
  void initState() {
    super.initState();
    loadPaymentSettings();
    checkAccess();
  }

  Future<void> loadPaymentSettings() async {
    try {
      final doc = await db.collection('appSettings').doc('payment').get();
      if (doc.exists) {
        final data = doc.data()!;
        upiId = data['upiId']?.toString() ?? '';
        qrCodeUrl = data['qrCodeUrl']?.toString();
      }
    } catch (_) {
      if (mounted) message(context, 'Could not load payment settings');
    }
    if (mounted) setState(() => settingsLoading = false);
  }

  Future<void> checkAccess() async {
    final user = auth.currentUser;
    if (user == null) return;
    try {
      final doc = await db.collection('users').doc(user.uid)
          .collection('batchAccess').doc(widget.batchId).get();
      if (mounted) setState(() => alreadyHasAccess = doc.exists);
    } catch (_) {}
  }

  @override
  void dispose() {
    holder.dispose();
    super.dispose();
  }

  Future<void> openUpi() async {
    if (upiId.isEmpty) {
      message(context, 'Payment UPI ID is not configured yet.');
      return;
    }
    final price = widget.data['price'].toString();
    final name = widget.data['name']?.toString() ?? 'TOPRANK';
    final uri = Uri(
      scheme: 'upi',
      host: 'pay',
      queryParameters: {
        'pa': upiId,
        'pn': 'TOPRANK',
        'am': price,
        'cu': 'INR',
        'tn': 'TOPRANK $name',
      },
    );

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) message(context, 'Could not open UPI app.');
    } catch (_) {
      if (mounted) message(context, 'Could not open payment app.');
    }
  }

  Future<void> copyUpi() async {
    if (upiId.isEmpty) {
      message(context, 'UPI ID is not available');
      return;
    }
    await Clipboard.setData(ClipboardData(text: upiId));
    if (mounted) message(context, 'UPI ID copied');
  }

  Future<void> pay() async {
    final user = auth.currentUser;
    if (user == null) return;

    if (alreadyHasAccess) {
      message(context, 'You already have access to this batch.');
      return;
    }

    final holderName = holder.text.trim();
    if (holderName.isEmpty) {
      message(context, 'Enter UPI account holder name');
      return;
    }

    setState(() => loading = true);
    try {
      final access = await db.collection('users').doc(user.uid)
          .collection('batchAccess').doc(widget.batchId).get();
      if (access.exists) {
        if (mounted) {
          setState(() => alreadyHasAccess = true);
          message(context, 'You already have access to this batch.');
        }
        return;
      }

      final existing = await db.collection('paymentRequests')
          .where('uid', isEqualTo: user.uid)
          .where('batchId', isEqualTo: widget.batchId)
          .where('status', isEqualTo: 'pending')
          .get();

      if (existing.docs.isNotEmpty) {
        if (mounted) message(context, 'You already have a pending request.');
        return;
      }

      await db.collection('paymentRequests').add({
        'uid': user.uid,
        'studentName': user.displayName ?? 'Student',
        'studentEmail': user.email ?? '',
        'batchId': widget.batchId,
        'batchName': widget.data['name']?.toString() ?? 'Batch',
        'price': widget.data['price'],
        'upiHolderName': holderName,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        message(context, 'Request submitted. Admin will verify payment.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) message(context, 'Request failed: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.data['name']?.toString() ?? 'Batch';
    final price = widget.data['price'] ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Purchase Batch')),
      body: alreadyHasAccess
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(25),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check_circle, color: green, size: 65),
                    const SizedBox(height: 12),
                    const Text(
                      'You already have access to this batch.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 15),
                    primaryButton(
                      text: 'OPEN BATCH',
                      onPressed: () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => StudentBatchContentScreen(
                            batchId: widget.batchId,
                            batchName: name,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(name,
                    style: const TextStyle(
                        fontSize: 23, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text('Amount: ₹$price',
                    style: const TextStyle(
                        color: green,
                        fontSize: 22,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 18),
                const Text(
                  'Pay using the official QR code or UPI button below. After payment, return here and submit your request.',
                  style: TextStyle(color: secondaryText, height: 1.5),
                ),
                const SizedBox(height: 18),
                if (settingsLoading)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  if (qrCodeUrl != null && qrCodeUrl!.isNotEmpty) ...[
                    const Center(
                      child: Text(
                        'SCAN UPI QR CODE',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFFE5EADF)),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Image.network(
                          qrCodeUrl!,
                          height: 220,
                          width: 220,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const SizedBox(
                            height: 180,
                            child: Center(child: Text('QR could not load')),
                          ),
                        ),
                      ),
                    ),
                  ] else
                    const Text(
                      'QR code has not been added yet.',
                      textAlign: TextAlign.center,
                    ),
                  const SizedBox(height: 15),
                  if (upiId.isNotEmpty)
                    Card(
                      child: ListTile(
                        title: const Text('UPI ID'),
                        subtitle: Text(
                          upiId,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        trailing: IconButton(
                          onPressed: copyUpi,
                          icon: const Icon(Icons.copy, color: green),
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 15),
                primaryButton(
                  text: 'PAY WITH UPI APP',
                  onPressed: settingsLoading ? null : openUpi,
                ),
                const SizedBox(height: 25),
                TextField(
                  controller: holder,
                  decoration: decoration(
                    'UPI Account Holder Name',
                    Icons.person,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'The name is not proof of payment. Admin will verify the actual transaction before granting access.',
                  style: TextStyle(color: secondaryText, fontSize: 12),
                ),
                const SizedBox(height: 18),
                primaryButton(
                  text: 'PAYMENT DONE',
                  loading: loading,
                  onPressed: pay,
                ),
              ],
            ),
    );
  }
}

// STUDENT PAYMENT REQUESTS

class MyPaymentRequestsScreen extends StatelessWidget {
  const MyPaymentRequestsScreen({super.key});

  Color statusColor(String status) {
    if (status == 'approved') return green;
    if (status == 'fake_payment') return Colors.red;
    return Colors.orange;
  }

  String statusText(String status) {
    if (status == 'approved') return 'APPROVED';
    if (status == 'fake_payment') return 'FAKE PAYMENT';
    return 'PENDING';
  }

  @override
  Widget build(BuildContext context) {
    final uid = auth.currentUser!.uid;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('paymentRequests')
          .where('uid', isEqualTo: uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Could not load payment requests.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snapshot.data!.docs;
        docs.sort((a, b) {
          final at = a.data()['createdAt'] as Timestamp?;
          final bt = b.data()['createdAt'] as Timestamp?;
          return (bt?.millisecondsSinceEpoch ?? 0)
              .compareTo(at?.millisecondsSinceEpoch ?? 0);
        });
        if (docs.isEmpty) {
          return const Center(child: Text('No payment requests yet.'));
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('MY PAYMENT REQUESTS',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ...docs.map((doc) {
              final data = doc.data();
              final status = data['status']?.toString() ?? 'pending';
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  title: Text(data['batchName']?.toString() ?? 'Batch',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    '₹${data['price'] ?? 0}\n${data['upiHolderName'] ?? ''}',
                  ),
                  isThreeLine: true,
                  trailing: Text(
                    statusText(status),
                    style: TextStyle(
                      color: statusColor(status),
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

// ADMIN PAYMENTS

class AdminPaymentsScreen extends StatelessWidget {
  const AdminPaymentsScreen({super.key});

  Future<void> approve(
    BuildContext context,
    String requestId,
    Map<String, dynamic> data,
  ) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Approve Payment?'),
        content: const Text(
          'Only approve after confirming the actual payment in the parent/guardian payment account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('APPROVE'),
          ),
        ],
      ),
    );
    if (yes != true) return;

    try {
      final uid = data['uid'].toString();
      final batchId = data['batchId'].toString();
      final requestRef = db.collection('paymentRequests').doc(requestId);
      final accessRef = db.collection('users').doc(uid)
          .collection('batchAccess').doc(batchId);

      final batch = db.batch();
      batch.set(accessRef, {
        'batchId': batchId,
        'batchName': data['batchName'],
        'grantedAt': FieldValue.serverTimestamp(),
        'source': 'payment',
      });
      batch.update(requestRef, {
        'status': 'approved',
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewedBy': auth.currentUser?.uid,
      });
      await batch.commit();

      if (context.mounted) {
        message(context, 'Payment approved. Batch access granted.');
      }
    } catch (e) {
      if (context.mounted) message(context, 'Approval failed: $e');
    }
  }

  Future<void> markFake(BuildContext context, String requestId) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mark Fake Payment?'),
        content: const Text('Student will see Fake Payment status.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('MARK FAKE',
                style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await db.collection('paymentRequests').doc(requestId).update({
        'status': 'fake_payment',
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewedBy': auth.currentUser?.uid,
      });
      if (context.mounted) message(context, 'Marked as fake payment');
    } catch (_) {
      if (context.mounted) message(context, 'Could not update request');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pending Payments')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('paymentRequests')
            .where('status', isEqualTo: 'pending')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load requests.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('No pending payments.'));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: docs.map((doc) {
              final data = doc.data();
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 14),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(data['studentName']?.toString() ?? 'Student',
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.bold)),
                      Text(data['studentEmail']?.toString() ?? ''),
                      const Divider(height: 22),
                      Text('Batch: ${data['batchName'] ?? ''}'),
                      Text('Amount: ₹${data['price'] ?? 0}'),
                      Text('UPI holder: ${data['upiHolderName'] ?? ''}'),
                      const SizedBox(height: 12),
                      const Text(
                        'Verify the received amount and transaction in the payment account. Holder name alone is not proof.',
                        style: TextStyle(color: secondaryText, fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () => approve(context, doc.id, data),
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: lime, foregroundColor: dark),
                              child: const Text('APPROVE'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => markFake(context, doc.id),
                              child: const Text('FAKE PAYMENT',
                                  style: TextStyle(color: Colors.red)),
                            ),
                          ),
                        ],
                      ),
                    ],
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

// ADMIN GIVE SUBSCRIPTION

class GiveSubscriptionScreen extends StatefulWidget {
  const GiveSubscriptionScreen({super.key});

  @override
  State<GiveSubscriptionScreen> createState() => _GiveSubscriptionScreenState();
}

class _GiveSubscriptionScreenState extends State<GiveSubscriptionScreen> {
  String? selectedUser;
  String? selectedBatch;
  bool loading = false;

  Future<void> give() async {
    if (selectedUser == null || selectedBatch == null) {
      message(context, 'Select student and batch');
      return;
    }
    setState(() => loading = true);
    try {
      final batchDoc = await db.collection('batches').doc(selectedBatch).get();
      if (!batchDoc.exists) throw Exception('Batch not found');
      final batchName = batchDoc.data()?['name'] ?? 'Batch';
      await db.collection('users').doc(selectedUser)
          .collection('batchAccess').doc(selectedBatch).set({
        'batchId': selectedBatch,
        'batchName': batchName,
        'grantedAt': FieldValue.serverTimestamp(),
        'source': 'admin_manual',
      });
      if (mounted) message(context, 'Subscription granted successfully');
    } catch (e) {
      if (mounted) message(context, 'Could not grant subscription: $e');
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Give Subscription')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('SELECT STUDENT',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: db.collection('users')
                .where('role', isEqualTo: 'student').snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final docs = snapshot.data!.docs;
              return DropdownButtonFormField<String>(
                value: selectedUser,
                decoration: decoration('Choose Student', Icons.person),
                items: docs.map((doc) {
                  final data = doc.data();
                  final label =
                      '${data['name'] ?? 'Student'} (${data['email'] ?? ''})';
                  return DropdownMenuItem(
                    value: doc.id,
                    child: Text(label, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: (value) => setState(() => selectedUser = value),
              );
            },
          ),
          const SizedBox(height: 22),
          const Text('SELECT BATCH',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: db.collection('batches').snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final docs = snapshot.data!.docs;
              return DropdownButtonFormField<String>(
                value: selectedBatch,
                decoration: decoration('Choose Batch', Icons.school),
                items: docs.map((doc) => DropdownMenuItem(
                  value: doc.id,
                  child: Text(doc.data()['name']?.toString() ?? 'Batch'),
                )).toList(),
                onChanged: (value) => setState(() => selectedBatch = value),
              );
            },
          ),
          const SizedBox(height: 25),
          primaryButton(
            text: 'GIVE SUBSCRIPTION',
            loading: loading,
            onPressed: give,
          ),
        ],
      ),
    );
  }
}

// MANAGE STUDENTS

class ManageStudentsScreen extends StatelessWidget {
  const ManageStudentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Students')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('users')
            .where('role', isEqualTo: 'student').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load students.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('No students registered.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final data = docs[index].data();
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: lightGreen,
                    child: Icon(Icons.person, color: green),
                  ),
                  title: Text(data['name']?.toString() ?? 'Student'),
                  subtitle: Text(data['email']?.toString() ?? ''),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// STUDENT READ-ONLY CONTENT

class StudentBatchContentScreen extends StatefulWidget {
  final String batchId;
  final String batchName;
  final String parentId;
  final String? title;

  const StudentBatchContentScreen({
    super.key,
    required this.batchId,
    required this.batchName,
    this.parentId = '',
    this.title,
  });

  @override
  State<StudentBatchContentScreen> createState() =>
      _StudentBatchContentScreenState();
}

class _StudentBatchContentScreenState
    extends State<StudentBatchContentScreen> {
  late Future<bool> accessFuture;

  @override
  void initState() {
    super.initState();
    accessFuture = checkAccess();
  }

  Future<bool> checkAccess() async {
    final user = auth.currentUser;
    if (user == null) return false;
    final doc = await db.collection('users').doc(user.uid)
        .collection('batchAccess').doc(widget.batchId).get();
    return doc.exists;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title ?? widget.batchName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: FutureBuilder<bool>(
        future: accessFuture,
        builder: (context, accessSnapshot) {
          if (!accessSnapshot.hasData) {
            if (accessSnapshot.hasError) {
              return const Center(child: Text('Could not verify batch access.'));
            }
            return const Center(child: CircularProgressIndicator());
          }

          if (accessSnapshot.data != true) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(25),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_outline, size: 65, color: green),
                    SizedBox(height: 12),
                    Text(
                      'This batch is locked. Purchase the batch to access its content.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: db.collection('batches').doc(widget.batchId)
                .collection('items')
                .where('parentId', isEqualTo: widget.parentId)
                .snapshots(),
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
              final folders =
                  docs.where((d) => d.data()['type'] == 'folder').toList();
              final resources =
                  docs.where((d) => d.data()['type'] == 'resource').toList();

              if (docs.isEmpty) {
                return const Center(child: Text('No content available yet.'));
              }

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    '${folders.length} folder(s) • ${resources.length} resource(s)',
                    style: const TextStyle(color: secondaryText),
                  ),
                  const SizedBox(height: 12),
                  if (folders.isNotEmpty) ...[
                    const Text('FOLDERS',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    ...folders.map((doc) {
                      final data = doc.data();
                      final name =
                          data['title']?.toString() ?? 'Untitled Folder';
                      return Card(
                        elevation: 0,
                        child: ListTile(
                          leading: const Icon(Icons.folder_rounded,
                              color: green, size: 30),
                          title: Text(name),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => StudentBatchContentScreen(
                                batchId: widget.batchId,
                                batchName: widget.batchName,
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
                    const Text('STUDY RESOURCES',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    ...resources.map((doc) {
                      final data = doc.data();
                      final name =
                          data['title']?.toString() ?? 'Untitled Resource';
                      final category =
                          data['category']?.toString() ?? 'Other';
                      final url = data['url']?.toString() ?? '';
                      final thumb =
                          data['thumbnailUrl']?.toString() ?? '';

                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: thumb.isEmpty
                                ? const SizedBox(
                                    height: 45,
                                    width: 45,
                                    child: ColoredBox(
                                      color: lightGreen,
                                      child: Icon(Icons.link, color: green),
                                    ),
                                  )
                                : Image.network(
                                    thumb,
                                    width: 45,
                                    height: 45,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) =>
                                        const Icon(Icons.insert_drive_file,
                                            color: green),
                                  ),
                          ),
                          title: Text(name),
                          subtitle: Text(category),
                          trailing: const Icon(Icons.open_in_new, color: green),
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
          );
        },
      ),
    );
  }
}

// PROFILE

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = auth.currentUser;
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
            Text(user?.displayName ?? 'Student',
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.bold, color: dark)),
            const SizedBox(height: 6),
            Text(user?.email ?? ''),
            const SizedBox(height: 25),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => auth.signOut(),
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
