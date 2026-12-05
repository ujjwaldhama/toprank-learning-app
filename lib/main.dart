
import 'package:flutter/material.dart';

void main() {
  runApp(const TopRankApp());
}

const Color lime = Color(0xFFA3E635);
const Color dark = Color(0xFF172015);
const Color background = Color(0xFFFFFFFF);
const Color lightGreen = Color(0xFFF7FEE7);
const Color secondaryText = Color(0xFF687364);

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
          centerTitle: false,
        ),
        useMaterial3: true,
      ),
      home: const LoginScreen(),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final password = TextEditingController();

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void login() {
    if (email.text.trim().isEmpty || password.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter email and password'),
        ),
      );
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => const HomeScreen(),
      ),
    );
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
                Container(
                  height: 90,
                  width: 90,
                  decoration: BoxDecoration(
                    color: lightGreen,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: const Icon(
                    Icons.school_rounded,
                    color: Color(0xFF65A30D),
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
                  style: TextStyle(
                    color: secondaryText,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 55),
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
                  obscureText: true,
                  decoration: inputDecoration(
                    'Password',
                    Icons.lock_outline,
                  ),
                ),
                const SizedBox(height: 25),
                SizedBox(
                  height: 55,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: login,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: lime,
                      foregroundColor: dark,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: const Text(
                      'LOGIN',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'New student? Signup coming soon.',
                  style: TextStyle(color: secondaryText),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration inputDecoration(String label, IconData icon) {
  return InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(color: secondaryText),
    prefixIcon: Icon(
      icon,
      color: Color(0xFF65A30D),
    ),
    filled: true,
    fillColor: const Color(0xFFF8FAF5),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(
        color: Color(0xFFE5E7EB),
      ),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(
        color: Color(0xFFE5E7EB),
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(
        color: lime,
        width: 2,
      ),
    ),
  );
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
            onPressed: () {},
            icon: const Icon(Icons.notifications_none),
          ),
          IconButton(
            onPressed: () {},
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
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'HELLO, STUDENT 👋',
                  style: TextStyle(
                    color: Color(0xFF65A30D),
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                SizedBox(height: 12),
                Text(
                  'Ready to achieve\nyour goals?',
                  style: TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.w900,
                    color: dark,
                  ),
                ),
                SizedBox(height: 10),
                Text(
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
      bottomNavigationBar: const BottomNavigationBar(
        selectedItemColor: Color(0xFF65A30D),
        unselectedItemColor: secondaryText,
        backgroundColor: Colors.white,
        currentIndex: 0,
        items: [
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
      MaterialPageRoute(
        builder: (_) => const BatchScreen(),
      ),
    );
  }
}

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
        side: const BorderSide(
          color: Color(0xFFEDF0E9),
        ),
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
          child: Icon(
            icon,
            color: Color(0xFF65A30D),
            size: 28,
          ),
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
          color: Color(0xFF65A30D),
          size: 16,
        ),
        onTap: onTap,
      ),
    );
  }
}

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
      appBar: AppBar(
        title: const Text('Class 10th Premium Batch'),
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
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.workspace_premium_rounded,
                  color: Color(0xFF65A30D),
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
                    color: Color(0xFF65A30D),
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

class FolderScreen extends StatelessWidget {
  final String title;

  const FolderScreen({
    super.key,
    required this.title,
  });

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
                MaterialPageRoute(
                  builder: (_) => const SubFolderScreen(),
                ),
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
                  builder: (_) => const ContentScreen(
                    title: 'Important Questions',
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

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
                  builder: (_) => const ContentScreen(
                    title: 'Lectures',
                  ),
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
                  builder: (_) => const ContentScreen(
                    title: 'Notes',
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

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
        side: const BorderSide(
          color: Color(0xFFE5EADF),
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 17,
          vertical: 7,
        ),
        leading: Icon(
          icon,
          color: Color(0xFF65A30D),
          size: 27,
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: dark,
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: const Icon(
          Icons.chevron_right,
          color: Color(0xFF65A30D),
        ),
        onTap: onTap,
      ),
    );
  }
}

class ContentScreen extends StatelessWidget {
  final String title;

  const ContentScreen({
    super.key,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(
              Icons.video_library_outlined,
              color: Color(0xFF65A30D),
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
