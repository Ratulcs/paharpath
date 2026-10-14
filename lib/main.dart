import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'firebase_options.dart';

// ---------------- EMAILJS CONFIG ----------------
const String emailJsServiceId = 'service_nttr91j';
const String emailJsTemplateId = 'template_r4z4iia';
const String emailJsPublicKey = 'cJJRbyepmdY2wFe_I';

const int otpValidMinutes = 15;

// ---------------- DROPDOWN OPTIONS ----------------
const List<String> districts = [
  'Bandarban',
  'Rangamati',
  'Khagrachhari',
];

const List<String> accountTypes = [
  'Tourist',
  'Local Guide',
  'Hotel / Resort Owner',
];

String generateOtp() {
  final r = Random.secure();
  return (100000 + r.nextInt(900000)).toString();
}

String formatTime(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  final ap = t.hour >= 12 ? 'PM' : 'AM';
  return '$h:$m $ap';
}

/// Sends the OTP email through EmailJS. Returns null on success, or an error message.
Future<String?> sendOtpEmail(String email, String otp, DateTime expiry) async {
  try {
    final res = await http
        .post(
          Uri.parse('https://api.emailjs.com/api/v1.0/email/send'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'service_id': emailJsServiceId,
            'template_id': emailJsTemplateId,
            'user_id': emailJsPublicKey,
            'template_params': {
              'passcode': otp,
              'time': formatTime(expiry),
              'email': email,
            },
          }),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode == 200) return null;
    return 'Could not send the code (${res.statusCode}): ${res.body}';
  } on TimeoutException {
    return 'Request timed out, please try again';
  } catch (_) {
    return 'Please check your internet connection';
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PaharPathApp());
}

class PaharPathApp extends StatelessWidget {
  const PaharPathApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PaharPath',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1B5E20),
          primary: const Color(0xFF1B5E20),
          secondary: const Color(0xFFF57C00),
        ),
        scaffoldBackgroundColor: const Color(0xFFF5F5F5),
      ),
      home: const SplashScreen(),
    );
  }
}

// ---------------- SPLASH SCREEN ----------------
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await Future.wait([
      Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      ),
      Future.delayed(const Duration(milliseconds: 800)),
    ]);
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const AuthGate()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1B5E20),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.terrain, size: 50, color: Color(0xFF1B5E20)),
            ),
            const SizedBox(height: 20),
            const Text(
              'PaharPath',
              style: TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Smart Travel Guide for the Hill Districts',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- AUTH GATE ----------------
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.userChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snap.data;
        if (user != null) {
          return HomeScreen(user: user);
        }
        return const AuthScreen();
      },
    );
  }
}

// ---------------- HOME SCREEN (places list with pagination) ----------------
class HomeScreen extends StatefulWidget {
  final User user;
  const HomeScreen({super.key, required this.user});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String baseUrl = 'http://192.168.1.108:5000';

  List<dynamic> places = [];
  int page = 1, totalPages = 1;
  bool loading = false;
  String? error, district;

  @override
  void initState() {
    super.initState();
    fetchPlaces();
  }

  Future<void> fetchPlaces() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      var url = '$baseUrl/api/places?page=$page&limit=5';
      if (district != null) url += '&district=$district';
      final res =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        places = body['data'] ?? [];
        totalPages = body['totalPages'] ?? 1;
      } else {
        error = 'Server error (${res.statusCode})';
      }
    } catch (_) {
      error = 'Could not load places. Is the server running?';
    }
    if (mounted) setState(() => loading = false);
  }

  void goTo(int p) {
    page = p;
    fetchPlaces();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('PaharPath'),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: DropdownButtonFormField<String?>(
            value: district,
            decoration: const InputDecoration(
                labelText: 'Filter by district',
                border: OutlineInputBorder()),
            items: [
              const DropdownMenuItem<String?>(
                  value: null, child: Text('All districts')),
              ...districts.map(
                  (d) => DropdownMenuItem<String?>(value: d, child: Text(d))),
            ],
            onChanged: (v) {
              district = v;
              goTo(1);
            },
          ),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : error != null
                  ? Center(child: Text(error!))
                  : ListView.builder(
                      itemCount: places.length,
                      itemBuilder: (_, i) {
                        final p = places[i];
                        return Card(
                          margin: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          child: ListTile(
                            title: Text(p['name'] ?? ''),
                            subtitle:
                                Text('${p['district']} • ${p['category']}'),
                            trailing: Text('৳${p['entryFee'] ?? 0}'),
                          ),
                        );
                      },
                    ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ElevatedButton(
                onPressed: page > 1 && !loading ? () => goTo(page - 1) : null,
                child: const Text('Prev'),
              ),
              Text('Page $page of $totalPages'),
              ElevatedButton(
                onPressed:
                    page < totalPages && !loading ? () => goTo(page + 1) : null,
                child: const Text('Next'),
              ),
            ],
          ),
        ),
      ]),
    );
  }
}

// ---------------- LOGIN / REGISTER / OTP SCREEN ----------------
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool isLogin = true;
  bool loading = false;
  final usernameController = TextEditingController();
  final emailController = TextEditingController();
  final phoneController = TextEditingController();
  final passwordController = TextEditingController();

  String? usernameStatus;
  String? selectedDistrict;
  String? selectedAccountType;

  // OTP step state
  bool otpMode = false;
  final codeController = TextEditingController();
  String pendingUsername = '';
  String pendingEmail = '';
  String pendingPassword = '';
  String currentOtp = '';
  DateTime currentExpiry = DateTime.now();
  int attempts = 0;
  int cooldown = 0;
  Timer? timer;

  @override
  void dispose() {
    timer?.cancel();
    usernameController.dispose();
    emailController.dispose();
    phoneController.dispose();
    passwordController.dispose();
    codeController.dispose();
    super.dispose();
  }

  void checkUsername(String value) {
    setState(() {
      if (value.isEmpty) {
        usernameStatus = null;
      } else if (value.length < 4) {
        usernameStatus = 'Too short';
      } else {
        usernameStatus = 'Available';
      }
    });
  }

  void showMsg(String m) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  String errorText(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Incorrect email or password';
      case 'email-already-in-use':
        return 'An account already exists with this email';
      case 'weak-password':
        return 'Password must be at least 6 characters';
      case 'invalid-email':
        return 'Invalid email address';
      case 'network-request-failed':
        return 'Please check your internet connection';
      case 'too-many-requests':
        return 'Too many attempts, please try again later';
      default:
        return e.message ?? 'Something went wrong';
    }
  }

  void startCooldown() {
    timer?.cancel();
    setState(() => cooldown = 30);
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => cooldown = cooldown > 0 ? cooldown - 1 : 0);
      if (cooldown == 0) t.cancel();
    });
  }

  Future<void> submit() async {
    final username = usernameController.text.trim();
    final email = emailController.text.trim();
    final phone = phoneController.text.trim();
    final pass = passwordController.text.trim();

    if (email.isEmpty || pass.isEmpty) {
      showMsg('Please enter your email and password');
      return;
    }

    if (!isLogin) {
      if (username.length < 4) {
        showMsg('Username must be at least 4 characters');
        return;
      }
      if (phone.length < 10) {
        showMsg('Please enter a valid phone number');
        return;
      }
      if (selectedDistrict == null) {
        showMsg('Please select a hill district');
        return;
      }
      if (selectedAccountType == null) {
        showMsg('Please select an account type');
        return;
      }
      if (pass.length < 6) {
        showMsg('Password must be at least 6 characters');
        return;
      }
    }

    setState(() => loading = true);

    try {
      if (isLogin) {
        await FirebaseAuth.instance
            .signInWithEmailAndPassword(email: email, password: pass);
      } else {
        final otp = generateOtp();
        final expiry =
            DateTime.now().add(const Duration(minutes: otpValidMinutes));
        final err = await sendOtpEmail(email, otp, expiry);
        if (err != null) {
          showMsg(err);
        } else if (mounted) {
          setState(() {
            pendingUsername = username;
            pendingEmail = email;
            pendingPassword = pass;
            currentOtp = otp;
            currentExpiry = expiry;
            attempts = 0;
            codeController.clear();
            otpMode = true;
          });
          startCooldown();
        }
      }
    } on FirebaseAuthException catch (e) {
      showMsg(errorText(e));
    } catch (_) {
      showMsg('Something went wrong, please try again');
    }

    if (mounted) setState(() => loading = false);
  }

  Future<void> resendOtp() async {
    setState(() => loading = true);
    final otp = generateOtp();
    final expiry = DateTime.now().add(const Duration(minutes: otpValidMinutes));
    final err = await sendOtpEmail(pendingEmail, otp, expiry);
    if (!mounted) return;
    if (err != null) {
      showMsg(err);
    } else {
      setState(() {
        currentOtp = otp;
        currentExpiry = expiry;
        attempts = 0;
        codeController.clear();
      });
      startCooldown();
      showMsg('A new code has been sent');
    }
    setState(() => loading = false);
  }

  Future<void> verifyOtp() async {
    final code = codeController.text.trim();
    if (code.length != 6) {
      showMsg('Please enter the 6-digit code');
      return;
    }
    if (DateTime.now().isAfter(currentExpiry)) {
      showMsg('This code has expired. Please request a new one');
      return;
    }
    if (attempts >= 5) {
      showMsg('Too many wrong attempts. Please request a new code');
      return;
    }
    if (code != currentOtp) {
      attempts++;
      showMsg('Incorrect code');
      return;
    }

    setState(() => loading = true);
    try {
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: pendingEmail,
        password: pendingPassword,
      );
      try {
        await cred.user?.updateDisplayName(pendingUsername);
      } catch (_) {}
    } on FirebaseAuthException catch (e) {
      showMsg(errorText(e));
    } catch (_) {
      showMsg('Something went wrong, please try again');
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> forgotPassword() async {
    final email = emailController.text.trim();
    if (email.isEmpty) {
      showMsg('Please enter your email first');
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      showMsg('Password reset email sent');
    } on FirebaseAuthException catch (e) {
      showMsg(errorText(e));
    }
  }

  Widget buildDropdown({
    required String label,
    required String hint,
    required List<String> items,
    required String? value,
    required void Function(String?) onChanged,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: value,
          hint: Text(hint),
          items: items
              .map((e) => DropdownMenuItem<String>(value: e, child: Text(e)))
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget buildOtpView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        const Text(
          'Enter verification code',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1B5E20),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'We sent a 6-digit code to $pendingEmail. Check your inbox and spam folder.',
          style: const TextStyle(fontSize: 14, color: Colors.grey),
        ),
        const SizedBox(height: 30),
        TextField(
          controller: codeController,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 28, letterSpacing: 8),
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            counterText: '',
            hintText: '------',
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E20),
            ),
            onPressed: loading ? null : verifyOtp,
            child: loading
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2),
                  )
                : const Text(
                    'Verify',
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: TextButton(
            onPressed: (cooldown > 0 || loading) ? null : resendOtp,
            child: Text(
              cooldown > 0 ? 'Resend code in ${cooldown}s' : 'Resend code',
              style: TextStyle(
                color: cooldown > 0 ? Colors.grey : const Color(0xFF1B5E20),
              ),
            ),
          ),
        ),
        Center(
          child: TextButton(
            onPressed: loading
                ? null
                : () {
                    timer?.cancel();
                    setState(() => otpMode = false);
                  },
            child: const Text('Change email',
                style: TextStyle(color: Color(0xFF1B5E20))),
          ),
        ),
      ],
    );
  }

  Widget buildFormView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(
          isLogin ? 'Welcome Back' : 'Create Account',
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1B5E20),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          isLogin ? 'Login to continue exploring' : 'Join PaharPath today',
          style: const TextStyle(fontSize: 14, color: Colors.grey),
        ),
        const SizedBox(height: 30),
        if (!isLogin) ...[
          TextField(
            controller: usernameController,
            onChanged: checkUsername,
            decoration: InputDecoration(
              labelText: 'Username',
              border: const OutlineInputBorder(),
              suffixIcon: usernameStatus == null
                  ? null
                  : Icon(
                      usernameStatus == 'Available'
                          ? Icons.check_circle
                          : Icons.error,
                      color: usernameStatus == 'Available'
                          ? Colors.green
                          : Colors.red,
                    ),
              helperText: usernameStatus,
              helperStyle: TextStyle(
                color:
                    usernameStatus == 'Available' ? Colors.green : Colors.red,
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        TextField(
          controller: emailController,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Email',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        if (!isLogin) ...[
          TextField(
            controller: phoneController,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Phone Number',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          buildDropdown(
            label: 'District',
            hint: 'Select your district',
            items: districts,
            value: selectedDistrict,
            onChanged: (v) => setState(() => selectedDistrict = v),
          ),
          const SizedBox(height: 16),
          buildDropdown(
            label: 'I am a',
            hint: 'Select account type',
            items: accountTypes,
            value: selectedAccountType,
            onChanged: (v) => setState(() => selectedAccountType = v),
          ),
          const SizedBox(height: 16),
        ],
        TextField(
          controller: passwordController,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Password',
            border: OutlineInputBorder(),
          ),
        ),
        if (isLogin)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: forgotPassword,
              child: const Text('Forgot password?',
                  style: TextStyle(color: Color(0xFF1B5E20))),
            ),
          ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E20),
            ),
            onPressed: loading ? null : submit,
            child: loading
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2),
                  )
                : Text(
                    isLogin ? 'Login' : 'Register',
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: TextButton(
            onPressed: () {
              setState(() {
                isLogin = !isLogin;
              });
            },
            child: Text(
              isLogin
                  ? "Don't have an account? Register"
                  : "Already have an account? Login",
              style: const TextStyle(color: Color(0xFF1B5E20)),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: otpMode ? buildOtpView() : buildFormView(),
        ),
      ),
    );
  }
}