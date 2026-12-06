import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;

const Color lime = Color(0xFFA3E635);
const Color dark = Color(0xFF172015);
const Color background = Colors.white;
const Color lightGreen = Color(0xFFF7FEE7);
const Color secondaryText = Color(0xFF687364);
const Color green = Color(0xFF65A30D);

const String supabaseUrl =
    'https://vjldulmsdzmgszdknmhj.supabase.co';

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
          primary: lime,
          onPrimary: dark,
          surface: background,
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

// AUTH GATE

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }

        final user = authSnapshot.data;
        if (user == null) return const LoginScreen();

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .snapshots(),
          builder: (context, profileSnapshot) {
            if (profileSnapshot.connectionState ==
                ConnectionState.waiting) {
              return const LoadingScreen();
            }

            if (profileSnapshot.hasError) {
              return const AccessProblemScreen(
                message: 'Could not verify your account. Please try again.',
              );
            }

            if (!profileSnapshot.hasData ||
                !profileSnapshot.data!.exists) {
              return const AccessProblemScreen(
                message: 'Your account profile was not found.',
              );
            }

            final role = profileSnapshot.data!.data()?['role'];

            if (role == 'admin') return const AdminDashboard();
            if (role == 'student') return const HomeScreen();

            return const AccessProblemScreen(
              message: 'Your account role is not valid.',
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

class AccessProblemScreen extends StatelessWidget {
  final String message;

  const AccessProblemScreen({super.key, required this.message});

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
              const SizedBox(height: 18),
              const Text(
                'Account Verification',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: dark,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: secondaryText),
              ),
              const SizedBox(height: 22),
              ElevatedButton(
                onPressed: () async {
                  await FirebaseAuth.instance.signOut();
                },
                child: const Text('LOGOUT'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// COMMON MESSAGE

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}

// LOGIN SCREEN

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool loading = false;
  bool hidePassword = true;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (email.text.trim().isEmpty || password.text.isEmpty) {
      showMessage(context, 'Please enter email and password');
      return;
    }

    setState(() => loading = true);

    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.text.trim(),
        password: password.text,
      );
    } on FirebaseAuthException catch (e) {
      if (mounted) showMessage(context, authError(e.code));
    } catch (_) {
      if (mounted) showMessage(context, 'Something went wrong.');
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
                const SizedBox(height: 45),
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
                const SizedBox(height: 8),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Login to continue your learning journey.',
                    style: TextStyle(color: secondaryText),
                  ),
                ),
                const SizedBox(height: 25),
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: inputDecoration(
                    'Email Address',
                    Icons.email_outlined,
                  ),
                ),
                const SizedBox(height: 17),
                TextField(
                  controller: password,
                  obscureText: hidePassword,
                  decoration: inputDecoration(
                    'Password',
                    Icons.lock_outline,
                  ).copyWith(
                    suffixIcon: IconButton(
                      icon: Icon(
                        hidePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () {
                        setState(() => hidePassword = !hidePassword);
                      },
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
                    child: const Text(
                      'Forgot Password?',
                      style: TextStyle(color: green),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                primaryButton(
                  text: 'LOGIN',
                  loading: loading,
                  onPressed: login,
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'New student? ',
                      style: TextStyle(color: secondaryText),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SignupScreen(),
                          ),
                        );
                      },
                      child: const Text(
                        'Create Account',
                        style: TextStyle(
                          color: green,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// SIGNUP SCREEN

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final confirmPassword = TextEditingController();

  bool loading = false;
  bool hidePassword = true;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    confirmPassword.dispose();
    super.dispose();
  }

  Future<void> signup() async {
    if (name.text.trim().isEmpty ||
        email.text.trim().isEmpty ||
        password.text.isEmpty ||
        confirmPassword.text.isEmpty) {
      showMessage(context, 'Please fill all fields');
      return;
    }

    if (password.text.length < 6) {
      showMessage(context, 'Password must be at least 6 characters');
      return;
    }

    if (password.text != confirmPassword.text) {
      showMessage(context, 'Passwords do not match');
      return;
    }

    setState(() => loading = true);

    try {
      final credential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email.text.trim(),
        password: password.text,
      );

      final user = credential.user;

      if (user != null) {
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
      }

      if (mounted) showMessage(context, 'Account created successfully!');
    } on FirebaseAuthException catch (e) {
      if (mounted) showMessage(context, authError(e.code));
    } catch (_) {
      if (mounted) {
        showMessage(context, 'Account created, but profile setup failed.');
      }
    }

    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const BrandLogo(),
              const SizedBox(height: 35),
              const Text(
                'Join TOPRANK!',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: dark,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Create your student account.',
                style: TextStyle(color: secondaryText),
              ),
              const SizedBox(height: 28),
              TextField(
                controller: name,
                textCapitalization: TextCapitalization.words,
                decoration: inputDecoration('Full Name', Icons.person_outline),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: inputDecoration(
                  'Email Address',
                  Icons.email_outlined,
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: password,
                obscureText: hidePassword,
                decoration: inputDecoration(
                  'Password',
                  Icons.lock_outline,
                ).copyWith(
                  suffixIcon: IconButton(
                    icon: Icon(
                      hidePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () {
                      setState(() => hidePassword = !hidePassword);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: confirmPassword,
                obscureText: true,
                decoration: inputDecoration(
                  'Confirm Password',
                  Icons.lock_reset_outlined,
                ),
              ),
              const SizedBox(height: 25),
              primaryButton(
                text: 'CREATE ACCOUNT',
                loading: loading,
                onPressed: signup,
              ),
              const SizedBox(height: 15),
              const Text(
                'By creating an account, you agree to use TOPRANK responsibly.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: secondaryText),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// FORGOT PASSWORD

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final email = TextEditingController();
  bool loading = false;

  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  Future<void> resetPassword() async {
    if (email.text.trim().isEmpty) {
      showMessage(context, 'Enter your email address');
      return;
    }

    setState(() => loading = true);

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(
        email: email.text.trim(),
      );
      if (mounted) {
        showMessage(context, 'Password reset email sent. Check your inbox.');
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) showMessage(context, authError(e.code));
    } catch (_) {
      if (mounted) showMessage(context, 'Something went wrong');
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 25),
            const Text(
              'Forgot Password?',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: dark,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Enter your registered email. We will send you a password reset link.',
              style: TextStyle(color: secondaryText),
            ),
            const SizedBox(height: 25),
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: inputDecoration(
                'Email Address',
                Icons.email_outlined,
              ),
            ),
            const SizedBox(height: 22),
            primaryButton(
              text: 'SEND RESET LINK',
              loading: loading,
              onPressed: resetPassword,
            ),
          ],
        ),
      ),
    );
  }
}

// OWNER ADMIN DASHBOARD

class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'TOPRANK ADMIN',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Logout',
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(23),
            decoration: BoxDecoration(
              color: lightGreen,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.admin_panel_settings_rounded,
                  size: 45,
                  color: green,
                ),
                const SizedBox(height: 15),
                const Text(
                  'OWNER ADMIN',
                  style: TextStyle(
                    color: green,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Welcome ${user?.displayName?.isNotEmpty == true ? user!.displayName! : 'Admin'}!',
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w900,
                    color: dark,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  user?.email ?? '',
                  style: const TextStyle(color: secondaryText),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          const Text(
            'ADMIN PANEL',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w900,
              color: dark,
            ),
          ),
          const SizedBox(height: 15),
          AdminFeatureTile(
            icon: Icons.school_rounded,
            title: 'Manage Batches',
            subtitle: 'Create and manage student batches',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ManageBatchesScreen(),
                ),
              );
            },
          ),
          const AdminFeatureTile(
            icon: Icons.folder_rounded,
            title: 'Manage Folders',
            subtitle: 'Organise subjects and subfolders',
          ),
          const AdminFeatureTile(
            icon: Icons.link_rounded,
            title: 'Manage Study Content',
            subtitle: 'Add lectures, notes and resource links',
          ),
          const AdminFeatureTile(
            icon: Icons.people_alt_outlined,
            title: 'Manage Students',
            subtitle: 'View student accounts and access',
          ),
          const SizedBox(height: 20),
          const Text(
            'Manage Batches is connected to Firestore.',
            textAlign: TextAlign.center,
            style: TextStyle(color: secondaryText),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
            },
            icon: const Icon(Icons.logout),
            label: const Text('LOGOUT'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
              padding: const EdgeInsets.all(15),
            ),
          ),
        ],
      ),
    );
  }
}

class AdminFeatureTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const AdminFeatureTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5EADF)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          height: 48,
          width: 48,
          decoration: BoxDecoration(
            color: lightGreen,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: green, size: 27),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: dark,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            subtitle,
            style: const TextStyle(color: secondaryText),
          ),
        ),
        trailing: const Icon(Icons.chevron_right, color: green),
        onTap: onTap,
      ),
    );
  }
}

// MANAGE BATCHES

class ManageBatchesScreen extends StatelessWidget {
  const ManageBatchesScreen({super.key});

  CollectionReference<Map<String, dynamic>> get batches =>
      FirebaseFirestore.instance.collection('batches');

  Future<void> openEditor(
    BuildContext context, {
    String? documentId,
    Map<String, dynamic>? existing,
  }) async {
    await showDialog(
      context: context,
      builder: (_) => BatchEditorDialog(
        documentId: documentId,
        existing: existing,
      ),
    );
  }

  Future<void> deleteBatch(
    BuildContext context,
    String documentId,
    String batchName,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Batch?'),
        content: Text('Are you sure you want to delete "$batchName"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'DELETE',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await batches.doc(documentId).delete();
      if (context.mounted) {
        showMessage(context, 'Batch deleted successfully');
      }
    } catch (_) {
      if (context.mounted) {
        showMessage(context, 'Could not delete batch. Please try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Manage Batches',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: lime,
        foregroundColor: dark,
        onPressed: () => openEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('ADD BATCH'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: batches.snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Could not load batches. Check your connection.'),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: green),
            );
          }

          final documents = snapshot.data?.docs ?? [];

          if (documents.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(25),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.school_outlined,
                      size: 65,
                      color: green,
                    ),
                    const SizedBox(height: 15),
                    const Text(
                      'No Batches Yet',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                        color: dark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Tap the button below to create your first batch.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: secondaryText),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton.icon(
                      onPressed: () => openEditor(context),
                      icon: const Icon(Icons.add),
                      label: const Text('CREATE FIRST BATCH'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: lime,
                        foregroundColor: dark,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
            children: [
              Text(
                '${documents.length} batch(es)',
                style: const TextStyle(
                  color: secondaryText,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              ...documents.map((document) {
                final data = document.data();
                final name = data['name']?.toString() ?? 'Untitled Batch';
                final description =
                    data['description']?.toString() ?? '';
                final price = data['price'];
                final active = data['isActive'] == true;
                final thumbnailUrl =
                    data['thumbnailUrl']?.toString() ?? '';

                return Card(
                  color: Colors.white,
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(17),
                    side: const BorderSide(color: Color(0xFFE5EADF)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: thumbnailUrl.isNotEmpty
                                  ? Image.network(
                                      thumbnailUrl,
                                      height: 65,
                                      width: 75,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) =>
                                          batchPlaceholder(),
                                    )
                                  : batchPlaceholder(),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: dark,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    active ? 'Active' : 'Inactive',
                                    style: TextStyle(
                                      color: active ? green : Colors.red,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (value) {
                                if (value == 'edit') {
                                  openEditor(
                                    context,
                                    documentId: document.id,
                                    existing: data,
                                  );
                                } else if (value == 'delete') {
                                  deleteBatch(context, document.id, name);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Edit Batch'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text(
                                    'Delete Batch',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        if (description.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            description,
                            style: const TextStyle(color: secondaryText),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            const Icon(
                              Icons.currency_rupee,
                              size: 18,
                              color: green,
                            ),
                            Text(
                              '${price ?? 0}',
                              style: const TextStyle(
                                color: dark,
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              active ? 'Available' : 'Not available',
                              style: TextStyle(
                                color: active ? green : Colors.red,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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
    child: const Icon(
      Icons.school_rounded,
      color: green,
      size: 32,
    ),
  );
}

// ADD / EDIT BATCH DIALOG WITH GALLERY THUMBNAIL

class BatchEditorDialog extends StatefulWidget {
  final String? documentId;
  final Map<String, dynamic>? existing;

  const BatchEditorDialog({
    super.key,
    this.documentId,
    this.existing,
  });

  @override
  State<BatchEditorDialog> createState() => _BatchEditorDialogState();
}

class _BatchEditorDialogState extends State<BatchEditorDialog> {
  late final TextEditingController nameController;
  late final TextEditingController descriptionController;
  late final TextEditingController priceController;

  XFile? selectedImage;
  String? existingImageUrl;
  bool removeThumbnail = false;

  bool isActive = true;
  bool saving = false;

  bool get isEditing => widget.documentId != null;

  @override
  void initState() {
    super.initState();

    final data = widget.existing ?? {};

    nameController = TextEditingController(
      text: data['name']?.toString() ?? '',
    );

    descriptionController = TextEditingController(
      text: data['description']?.toString() ?? '',
    );

    priceController = TextEditingController(
      text: data['price']?.toString() ?? '',
    );

    existingImageUrl = data['thumbnailUrl']?.toString();
    isActive = data['isActive'] != false;
  }

  @override
  void dispose() {
    nameController.dispose();
    descriptionController.dispose();
    priceController.dispose();
    super.dispose();
  }

  Future<void> pickThumbnail() async {
    try {
      final picker = ImagePicker();

      final image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1200,
        maxHeight: 1200,
      );

      if (image == null) return;

      final bytes = await image.readAsBytes();

      if (bytes.length > 2 * 1024 * 1024) {
        if (mounted) {
          showMessage(context, 'Image must be smaller than 2 MB');
        }
        return;
      }

      final extension = image.name.toLowerCase();

      if (!(extension.endsWith('.jpg') ||
          extension.endsWith('.jpeg') ||
          extension.endsWith('.png') ||
          extension.endsWith('.webp'))) {
        if (mounted) {
          showMessage(
            context,
            'Please select a JPG, PNG or WEBP image',
          );
        }
        return;
      }

      if (!mounted) return;

      setState(() {
        selectedImage = image;
        removeThumbnail = false;
      });
    } catch (_) {
      if (mounted) {
        showMessage(context, 'Could not open gallery');
      }
    }
  }

  String getMimeType(String fileName) {
    final lower = fileName.toLowerCase();

    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';

    return 'image/jpeg';
  }

  Future<String> uploadThumbnail() async {
    final image = selectedImage;

    if (image == null) {
      throw Exception('No image selected');
    }

    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('Please login again');
    }

    final bytes = await image.readAsBytes();

    if (bytes.length > 2 * 1024 * 1024) {
      throw Exception('Image must be smaller than 2 MB');
    }

    final token = await user.getIdToken(true);

    if (token == null || token.isEmpty) {
      throw Exception('Could not verify your login');
    }

    final mimeType = getMimeType(image.name);

    final response = await http.post(
      Uri.parse(thumbnailFunctionUrl),
      headers: {
        'Authorization': 'Bearer $token',
        'apikey': supabasePublishableKey,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'imageBase64': base64Encode(bytes),
        'mimeType': mimeType,
      }),
    );

    if (response.statusCode != 200) {
      String errorMessage = 'Thumbnail upload failed';

      try {
        final result = jsonDecode(response.body);
        errorMessage = result['error']?.toString() ?? errorMessage;
      } catch (_) {}

      throw Exception(errorMessage);
    }

    final result = jsonDecode(response.body);
    final url = result['imageUrl']?.toString();

    if (url == null || url.isEmpty) {
      throw Exception('Upload completed but image URL is missing');
    }

    return url;
  }

  Widget thumbnailPreview() {
    if (selectedImage != null) {
      return FutureBuilder<Uint8List>(
        future: selectedImage!.readAsBytes(),
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return Image.memory(
              Uint8List.fromList(snapshot.data!),
              width: double.infinity,
              height: 155,
              fit: BoxFit.cover,
            );
          }

          if (snapshot.hasError) {
            return const SizedBox(
              height: 155,
              child: Center(child: Text('Could not preview image')),
            );
          }

          return const SizedBox(
            height: 155,
            child: Center(child: CircularProgressIndicator()),
          );
        },
      );
    }

    if (!removeThumbnail &&
        existingImageUrl != null &&
        existingImageUrl!.isNotEmpty) {
      return Image.network(
        existingImageUrl!,
        width: double.infinity,
        height: 155,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => batchPlaceholder(),
      );
    }

    return Container(
      height: 155,
      width: double.infinity,
      decoration: BoxDecoration(
        color: lightGreen,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.add_photo_alternate_outlined,
            size: 42,
            color: green,
          ),
          SizedBox(height: 8),
          Text(
            'No thumbnail selected',
            style: TextStyle(color: secondaryText),
          ),
        ],
      ),
    );
  }

  Future<void> saveBatch() async {
    final name = nameController.text.trim();
    final description = descriptionController.text.trim();
    final priceText = priceController.text.trim();
    final price = num.tryParse(priceText);

    if (name.isEmpty) {
      showMessage(context, 'Please enter batch name');
      return;
    }

    if (priceText.isEmpty || price == null || price < 0) {
      showMessage(context, 'Please enter a valid batch price');
      return;
    }

    setState(() => saving = true);

    try {
      String? thumbnailUrl = existingImageUrl;

      if (selectedImage != null) {
        thumbnailUrl = await uploadThumbnail();
      }

      if (removeThumbnail) {
        thumbnailUrl = null;
      }

      final data = <String, dynamic>{
        'name': name,
        'description': description,
        'price': price,
        'isActive': isActive,
        'thumbnailUrl': thumbnailUrl,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (isEditing) {
        await FirebaseFirestore.instance
            .collection('batches')
            .doc(widget.documentId)
            .update(data);
      } else {
        data['createdAt'] = FieldValue.serverTimestamp();

        await FirebaseFirestore.instance
            .collection('batches')
            .add(data);
      }

      if (!mounted) return;

      Navigator.pop(context);

      showMessage(
        context,
        isEditing
            ? 'Batch updated successfully'
            : 'Batch created successfully',
      );
    } catch (e) {
      if (mounted) {
        showMessage(
          context,
          e.toString().replaceFirst('Exception: ', ''),
        );
      }
    }

    if (mounted) {
      setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(isEditing ? 'Edit Batch' : 'Create New Batch'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              textCapitalization: TextCapitalization.words,
              decoration: inputDecoration(
                'Batch Name',
                Icons.school_outlined,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: descriptionController,
              maxLines: 3,
              decoration: inputDecoration(
                'Description',
                Icons.description_outlined,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: priceController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: inputDecoration(
                'Price (₹)',
                Icons.currency_rupee,
              ),
            ),
            const SizedBox(height: 18),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'BATCH THUMBNAIL',
                style: TextStyle(
                  color: dark,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: thumbnailPreview(),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: saving ? null : pickThumbnail,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('GALLERY'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Remove thumbnail',
                  onPressed: saving
                      ? null
                      : () {
                          setState(() {
                            selectedImage = null;
                            removeThumbnail = true;
                          });
                        },
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.red,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'JPG, PNG or WEBP • Maximum 2 MB',
              style: TextStyle(
                color: secondaryText,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Batch Active',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Enable or disable this batch'),
              value: isActive,
              activeThumbColor: green,
              onChanged: saving
                  ? null
                  : (value) {
                      setState(() => isActive = value);
                    },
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
          onPressed: saving ? null : saveBatch,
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
              : Text(isEditing ? 'SAVE CHANGES' : 'CREATE'),
        ),
      ],
    );
  }
}

// STUDENT HOME SCREEN

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'TOPRANK',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
          ),
        ),
        actions: [
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              );
            },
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
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'HELLO, STUDENT 👋',
                  style: TextStyle(
                    color: green,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Welcome ${user?.displayName?.isNotEmpty == true ? user!.displayName!.split(' ').first : 'Student'}!',
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w900,
                    color: dark,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Your learning journey starts here.',
                  style: TextStyle(color: secondaryText),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          const Text(
            'MY BATCHES',
            style: TextStyle(
              color: dark,
              fontWeight: FontWeight.w900,
              fontSize: 19,
            ),
          ),
          const SizedBox(height: 15),
          BatchCard(
            title: 'Class 10th Premium Batch',
            subtitle: 'Complete course • Lifetime access',
            icon: Icons.school_rounded,
            onTap: () => openBatch(context),
          ),
          const SizedBox(height: 12),
          BatchCard(
            title: 'Sample Learning Batch',
            subtitle: 'Demo batch preview',
            icon: Icons.menu_book_rounded,
            onTap: () => openBatch(context),
          ),
          const SizedBox(height: 25),
          const Text(
            'More batches will appear here after access is granted.',
            style: TextStyle(color: secondaryText),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        selectedItemColor: green,
        unselectedItemColor: secondaryText,
        backgroundColor: Colors.white,
        currentIndex: 0,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.menu_book_rounded),
            label: 'My Batches',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  void openBatch(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const BatchScreen()),
    );
  }
}

// PROFILE SCREEN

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
            const SizedBox(height: 18),
            Text(
              user?.displayName ?? 'Student',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: dark,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              user?.email ?? '',
              style: const TextStyle(color: secondaryText),
            ),
            const SizedBox(height: 30),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  await FirebaseAuth.instance.signOut();
                },
                icon: const Icon(Icons.logout),
                label: const Text('LOGOUT'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  padding: const EdgeInsets.all(15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// BATCH SCREEN

class BatchScreen extends StatelessWidget {
  const BatchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final subjects = [
      'Mathematics',
      'Science',
      'English',
      'Hindi',
      'Social Science',
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Class 10th Premium Batch')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: lightGreen,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.workspace_premium_rounded,
                  color: green,
                  size: 42,
                ),
                SizedBox(height: 15),
                Text(
                  'Class 10th Premium Batch',
                  style: TextStyle(
                    fontSize: 22,
                    color: dark,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'Lectures, notes and study material in one place.',
                  style: TextStyle(color: secondaryText),
                ),
                SizedBox(height: 15),
                Text(
                  'LIFETIME ACCESS',
                  style: TextStyle(
                    color: green,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          const Text(
            'SUBJECTS',
            style: TextStyle(
              fontSize: 19,
              color: dark,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          ...subjects.map(
            (subject) => FolderTile(
              title: subject,
              icon: Icons.menu_book_rounded,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FolderScreen(title: subject),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// FOLDER SCREEN

class FolderScreen extends StatelessWidget {
  final String title;

  const FolderScreen({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          FolderTile(
            title: 'Chapter 1',
            icon: Icons.folder_rounded,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SubFolderScreen()),
              );
            },
          ),
          FolderTile(
            title: 'Important Questions',
            icon: Icons.folder_rounded,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      const ContentScreen(title: 'Important Questions'),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// SUBFOLDER SCREEN

class SubFolderScreen extends StatelessWidget {
  const SubFolderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chapter 1')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          FolderTile(
            title: 'Lectures',
            icon: Icons.folder_rounded,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ContentScreen(title: 'Lectures'),
                ),
              );
            },
          ),
          FolderTile(
            title: 'Notes',
            icon: Icons.folder_rounded,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ContentScreen(title: 'Notes'),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// CONTENT SCREEN

class ContentScreen extends StatelessWidget {
  final String title;

  const ContentScreen({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.video_library_outlined,
              color: green,
              size: 60,
            ),
            SizedBox(height: 15),
            Text(
              'Study content will appear here.',
              style: TextStyle(
                fontSize: 17,
                color: dark,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Admin will add links and resources.',
              style: TextStyle(color: secondaryText),
            ),
          ],
        ),
      ),
    );
  }
}

// BATCH CARD

class BatchCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const BatchCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFEDF0E9)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          height: 52,
          width: 52,
          decoration: BoxDecoration(
            color: lightGreen,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: green, size: 28),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: dark,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Text(
            subtitle,
            style: const TextStyle(color: secondaryText),
          ),
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          color: green,
          size: 16,
        ),
        onTap: onTap,
      ),
    );
  }
}

// FOLDER TILE

class FolderTile extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onTap;

  const FolderTile({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5EADF)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 17,
          vertical: 7,
        ),
        leading: Icon(icon, color: green, size: 27),
        title: Text(
          title,
          style: const TextStyle(
            color: dark,
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: const Icon(Icons.chevron_right, color: green),
        onTap: onTap,
      ),
    );
  }
}

// BRAND LOGO

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 90,
          width: 90,
          decoration: BoxDecoration(
            color: lightGreen,
            borderRadius: BorderRadius.circular(28),
          ),
          child: const Icon(
            Icons.school_rounded,
            color: green,
            size: 55,
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'TOPRANK',
          style: TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.w900,
            color: dark,
            letterSpacing: 2,
          ),
        ),
        const SizedBox(height: 7),
        const Text(
          'Learn Smart. Rank Higher.',
          style: TextStyle(color: secondaryText, fontSize: 14),
        ),
      ],
    );
  }
}

// COMMON BUTTON

Widget primaryButton({
  required String text,
  required bool loading,
  required VoidCallback onPressed,
}) {
  return SizedBox(
    height: 55,
    width: double.infinity,
    child: ElevatedButton(
      onPressed: loading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: lime,
        foregroundColor: dark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
        ),
      ),
      child: loading
          ? const SizedBox(
              height: 23,
              width: 23,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: dark,
              ),
            )
          : Text(
              text,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
    ),
  );
}

// INPUT DECORATION

InputDecoration inputDecoration(String label, IconData icon) {
  return InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(color: secondaryText),
    prefixIcon: Icon(icon, color: green),
    filled: true,
    fillColor: const Color(0xFFF8FAF5),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(color: lime, width: 2),
    ),
  );
}

// FIREBASE ERROR MESSAGES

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
      return 'Too many attempts. Please try again later.';
    case 'network-request-failed':
      return 'Network error. Check your internet connection.';
    default:
      return 'Something went wrong. Please try again.';
  }
}
