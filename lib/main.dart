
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

// OPEN RESOURCE LINK

Future<void> openResourceLink(
  BuildContext context,
  String rawUrl,
) async {
  final uri = Uri.tryParse(rawUrl.trim());

  if (uri == null ||
      !(uri.scheme == 'https' || uri.scheme == 'http') ||
      uri.host.isEmpty) {
    message(context, 'This resource link is invalid.');
    return;
  }

  try {
    // Telegram bot deep link: open Telegram app first.
    if ((uri.host == 't.me' || uri.host == 'www.t.me') &&
        uri.pathSegments.isNotEmpty) {
      final botName = uri.pathSegments.first;
      final startPayload = uri.queryParameters['start'];

      if (startPayload != null && startPayload.isNotEmpty) {
        final telegramUri = Uri(
          scheme: 'tg',
          host: 'resolve',
          queryParameters: {
            'domain': botName,
            'start': startPayload,
          },
        );

        final openedTelegram = await launchUrl(
          telegramUri,
          mode: LaunchMode.externalApplication,
        );

        if (openedTelegram) return;
      }
    }

    // For other links, or if Telegram app could not open, use original URL.
    final opened = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );

    if (!opened && context.mounted) {
      message(context, 'Could not open this link. Check the URL.');
    }
  } catch (_) {
    if (context.mounted) {
      message(context, 'Could not open this link.');
    }
  }
}

InputDecoration decoration(String label, IconData icon) {
  return InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: green),
    filled: true,
    fillColor: const Color(0xFFF8FAF5),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
    ),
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
          : Text(
              text,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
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
    case 'user-disabled':
      return 'This account has been disabled.';
    case 'too-many-requests':
      return 'Too many attempts. Try again later.';
    case 'network-request-failed':
      return 'Check your internet connection.';
    default:
      return 'Something went wrong. Please try again.';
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

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .snapshots(),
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
      if (mounted) message(context, 'Login failed. Please try again.');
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
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ForgotPasswordScreen(),
                        ),
                      );
                    },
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
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const SignupScreen(),
                      ),
                    );
                  },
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

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set({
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
      if (mounted) {
        message(context, 'Account created, but profile setup failed.');
      }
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
      if (mounted) message(context, 'Reset email sent. Check your inbox.');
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
            subtitle: 'Open a batch to manage its folders and resources',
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
            subtitle: 'Student management will be connected next',
            onTap: () => message(
              context,
              'Student management is coming in the next update.',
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

// BATCH MANAGEMENT

class ManageBatchesScreen extends StatelessWidget {
  const ManageBatchesScreen({super.key});

  CollectionReference<Map<String, dynamic>> get batches =>
      FirebaseFirestore.instance.collection('batches');

  Future<void> edit(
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

  Future<void> delete(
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
            child: const Text('DELETE', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (yes != true) return;
    try {
      await batches.doc(id).delete();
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
        stream: batches.snapshots(),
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
            children: [
              Text('${docs.length} batch(es)'),
              const SizedBox(height: 12),
              ...docs.map((doc) {
                final data = doc.data();
                final name = data['name']?.toString() ?? 'Untitled';
                final image = data['thumbnailUrl']?.toString() ?? '';
                final active = data['isActive'] == true;

                return Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: Color(0xFFE5EADF)),
                  ),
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
                        trailing: const Icon(
                          Icons.folder_open,
                          color: green,
                        ),
                      ),
                      const Divider(height: 1),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: () => edit(
                              context,
                              id: doc.id,
                              data: data,
                            ),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('EDIT'),
                          ),
                          TextButton.icon(
                            onPressed: () => delete(context, doc.id, name),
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
              }),
            ],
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

// BATCH EDITOR AND THUMBNAIL UPLOAD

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
      if (bytes.length > 2 * 1024 * 1024) {
        if (mounted) message(context, 'Image must be under 2 MB');
        return;
      }

      final file = picked.name.toLowerCase();
      if (!(file.endsWith('.jpg') ||
          file.endsWith('.jpeg') ||
          file.endsWith('.png') ||
          file.endsWith('.webp'))) {
        if (mounted) message(context, 'Choose JPG, PNG or WEBP');
        return;
      }

      if (mounted) {
        setState(() {
          image = picked;
          removeImage = false;
        });
      }
    } catch (_) {
      if (mounted) message(context, 'Could not open gallery');
    }
  }

  String mime(String file) {
    final f = file.toLowerCase();
    if (f.endsWith('.png')) return 'image/png';
    if (f.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  Future<String> uploadImage() async {
    final picked = image;
    if (picked == null) throw Exception('No image selected');

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Please login again');

    final bytes = await picked.readAsBytes();
    if (bytes.length > 2 * 1024 * 1024) {
      throw Exception('Image must be under 2 MB');
    }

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
        'mimeType': mime(picked.name),
      }),
    );

    if (response.statusCode != 200) {
      var error = 'Thumbnail upload failed';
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
      if (image != null) url = await uploadImage();
      if (removeImage) url = null;

      final data = <String, dynamic>{
        'name': batchName,
        'description': description.text.trim(),
        'price': cost,
        'isActive': active,
        'thumbnailUrl': url,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      final ref = FirebaseFirestore.instance.collection('batches');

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

  Widget preview() {
    if (image != null) {
      return FutureBuilder<Uint8List>(
        future: image!.readAsBytes(),
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return Image.memory(
              snapshot.data!,
              height: 150,
              width: double.infinity,
              fit: BoxFit.cover,
            );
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
              child: Text(
                'BATCH THUMBNAIL',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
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

// CHOOSE A BATCH FOR CONTENT MANAGEMENT

class ChooseBatchScreen extends StatelessWidget {
  const ChooseBatchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Choose Batch')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('batches').snapshots(),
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
              final data = doc.data();
              final name = data['name']?.toString() ?? 'Untitled Batch';

              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: lightGreen,
                    child: Icon(Icons.school, color: green),
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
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
      FirebaseFirestore.instance
          .collection('batches')
          .doc(batchId)
          .collection('items');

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
                child: Text(
                  'Could not load content. Check Firestore Rules.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(25),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.folder_open, size: 60, color: green),
                    SizedBox(height: 12),
                    Text(
                      'This folder is empty',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: dark,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Tap ADD NEW to create a folder or add a resource.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: secondaryText),
                    ),
                  ],
                ),
              ),
            );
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
              const SizedBox(height: 12),
              if (folders.isNotEmpty) ...[
                const Text(
                  'FOLDERS',
                  style: TextStyle(
                    color: dark,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                ...folders.map((doc) {
                  final data = doc.data();
                  final name = data['title']?.toString() ?? 'Untitled Folder';

                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 9),
                    child: ListTile(
                      leading: const Icon(
                        Icons.folder_rounded,
                        color: green,
                        size: 30,
                      ),
                      title: Text(
                        name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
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
                          PopupMenuItem(
                            value: 'edit',
                            child: Text('Edit'),
                          ),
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
                  style: TextStyle(
                    color: dark,
                    fontWeight: FontWeight.bold,
                  ),
                ),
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
                                errorBuilder: (_, __, ___) => const Icon(
                                  Icons.insert_drive_file,
                                  color: green,
                                ),
                              ),
                      ),
                      title: Text(
                        name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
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
                          PopupMenuItem(
                            value: 'copy',
                            child: Text('Copy Link'),
                          ),
                          PopupMenuItem(
                            value: 'edit',
                            child: Text('Edit'),
                          ),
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

// ADD / EDIT FOLDER OR RESOURCE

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
      if (bytes.length > 2 * 1024 * 1024) {
        if (mounted) message(context, 'Image must be under 2 MB');
        return;
      }

      final lower = picked.name.toLowerCase();
      if (!(lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.png') ||
          lower.endsWith('.webp'))) {
        if (mounted) message(context, 'Choose JPG, PNG or WEBP');
        return;
      }

      if (mounted) {
        setState(() {
          selectedImage = picked;
          removeImage = false;
        });
      }
    } catch (_) {
      if (mounted) message(context, 'Could not open gallery');
    }
  }

  String mimeType(String file) {
    final f = file.toLowerCase();
    if (f.endsWith('.png')) return 'image/png';
    if (f.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  Future<String> uploadImage() async {
    final picked = selectedImage;
    if (picked == null) throw Exception('No image selected');

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Please login again');

    final bytes = await picked.readAsBytes();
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
        'mimeType': mimeType(picked.name),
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
    final resultUrl = result['imageUrl']?.toString();
    if (resultUrl == null || resultUrl.isEmpty) {
      throw Exception('Image URL missing');
    }
    return resultUrl;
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
      if (selectedImage != null) thumbnail = await uploadImage();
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

      final collection = FirebaseFirestore.instance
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

  Widget imagePreview() {
    if (selectedImage != null) {
      return FutureBuilder<Uint8List>(
        future: selectedImage!.readAsBytes(),
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return Image.memory(
              snapshot.data!,
              height: 130,
              width: double.infinity,
              fit: BoxFit.cover,
            );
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

    return Container(
      height: 130,
      color: lightGreen,
      child: const Center(
        child: Icon(Icons.add_photo_alternate, color: green, size: 40),
      ),
    );
  }

  Widget placeholder() {
    return Container(
      height: 130,
      color: lightGreen,
      child: const Icon(Icons.image, color: green, size: 40),
    );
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
                    .map(
                      (c) => DropdownMenuItem(value: c, child: Text(c)),
                    )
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
                child: Text(
                  'OPTIONAL THUMBNAIL',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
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
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Colors.red,
                    ),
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

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'TOPRANK',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2),
        ),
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
                const Text(
                  'HELLO, STUDENT 👋',
                  style: TextStyle(
                    color: green,
                    fontWeight: FontWeight.bold,
                  ),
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
            'MY LEARNING',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Text(
            'Your purchased or assigned batches will appear here after the access system is connected.',
            style: TextStyle(color: secondaryText),
          ),
          const SizedBox(height: 20),
          const Icon(Icons.menu_book_outlined, size: 65, color: green),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: 0,
        selectedItemColor: green,
        unselectedItemColor: secondaryText,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.menu_book),
            label: 'My Batches',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
        onTap: (index) {
          if (index == 2) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ProfileScreen()),
            );
          }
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
