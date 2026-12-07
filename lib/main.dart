import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:image_picker/image_picker.dart';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

import 'firebase_options.dart';
import 'widgets/rating_section.dart';
import 'widgets/embedded_video_player.dart' show videoRouteObserver;
import 'widgets/video_section.dart';
import 'screens/map_screen.dart';
import 'screens/chat_screen.dart';
import 'services/graphql_service.dart';
import 'services/place_service.dart';
import 'widgets/animations/animated_like_button.dart';
import 'widgets/animations/fade_slide_in.dart';
import 'widgets/animations/page_transitions.dart';
import 'widgets/animations/shimmer_box.dart';
import 'screens/report_screen.dart';

// ---------------- EMAILJS CONFIG ----------------
const String emailJsServiceId = 'service_nttr91j';
const String emailJsTemplateId = 'template_r4z4iia';
const String emailJsPublicKey = 'cJJRbyepmdY2wFe_I';

const int otpValidMinutes = 15;

// ---------------- CLOUDINARY CONFIG ----------------
const String cloudName = 'mswcq9dz';
const String uploadPreset = 'flutter_upload';

class UploadResult {
  const UploadResult({this.url, this.error, this.cancelled = false});

  final String? url;
  final String? error;
  final bool cancelled;
}

Future<UploadResult> pickAndUploadImage({VoidCallback? onUploadStarted}) async {
  try {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
    );
    if (picked == null) return const UploadResult(cancelled: true);

    onUploadStarted?.call();

    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
    );
    final request = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = uploadPreset
      ..files.add(await http.MultipartFile.fromPath('file', picked.path));

    final response = await request.send().timeout(const Duration(seconds: 30));
    final body = await response.stream.bytesToString();
    debugPrint('Cloudinary status: ${response.statusCode}');
    debugPrint('Cloudinary response: $body');

    if (response.statusCode != 200) {
      var errorMessage = 'Cloudinary upload failed (${response.statusCode})';
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map) {
          final cloudinaryError = decoded['error'];
          if (cloudinaryError is Map) {
            final message = cloudinaryError['message'];
            if (message is String && message.isNotEmpty) {
              errorMessage = message;
            }
          }
        }
      } on FormatException {
        if (body.isNotEmpty) errorMessage = body;
      }
      return UploadResult(error: errorMessage);
    }

    final url = jsonDecode(body)['secure_url'] as String;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      return UploadResult(
        url: url,
        error: 'Image uploaded, but no signed-in user was found to save it.',
      );
    }

    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'photoUrl': url,
      }, SetOptions(merge: true));
    } on FirebaseException catch (error) {
      return UploadResult(
        url: url,
        error: 'Image uploaded, but profile save failed (${error.code}).',
      );
    }
    return UploadResult(url: url);
  } catch (error) {
    debugPrint('Image upload failed: $error');
    return UploadResult(error: error.toString());
  }
}

// True while the registration flow is creating the account, so AuthGate
// does not swap the screen (and hide errors) mid-registration.
final ValueNotifier<bool> registering = ValueNotifier(false);

// ---------------- DROPDOWN OPTIONS ----------------
const List<String> districts = ['Bandarban', 'Rangamati', 'Khagrachhari'];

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

/// Converts a Bangladeshi phone number to international format (+8801XXXXXXXXX).
String normalizePhone(String p) {
  p = p.replaceAll(RegExp(r'[\s-]'), '');
  if (p.startsWith('+')) return p;
  if (p.startsWith('880')) return '+$p';
  if (p.startsWith('0')) return '+88$p';
  return '+880$p';
}

String normalizeUsername(String username) => username.trim().toLowerCase();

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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const PaharPathApp());
}

class PaharPathApp extends StatelessWidget {
  const PaharPathApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PaharPath',
      debugShowCheckedModeBanner: false,
      navigatorObservers: [videoRouteObserver],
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
    await Future.delayed(const Duration(milliseconds: 800));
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
              child: const Icon(
                Icons.terrain,
                size: 50,
                color: Color(0xFF1B5E20),
              ),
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
    return ValueListenableBuilder<bool>(
      valueListenable: registering,
      builder: (_, busy, __) => StreamBuilder<User?>(
        stream: FirebaseAuth.instance.userChanges(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final user = snap.data;
          if (user != null && !busy) return HomeScreen(user: user);
          return const AuthScreen();
        },
      ),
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
  static const String baseUrl = PlaceService.baseUrl;

  final Map<String, String> types = {
    'places': 'Places',
    'waterfalls': 'Waterfalls',
    'foods': 'Foods',
    'restaurants': 'Restaurants',
    'hotels': 'Hotels',
    'vehicles': 'Vehicles',
  };
  String type = 'places';

  String priceText(Map p) {
    if (p['entryFee'] != null) {
      return p['entryFee'] == 0 ? 'Free entry' : '৳${p['entryFee']} entry';
    }
    final v = p['price'] ?? 0;
    switch (type) {
      case 'hotels':
        return '৳$v/night';
      case 'restaurants':
        return '৳$v/person';
      case 'vehicles':
        return '৳$v/trip';
      default:
        return '৳$v';
    }
  }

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
      final body = await GraphQLService.fetchCategory(
        category: type,
        page: page,
        district: district,
      );
      places = body['data'] as List<dynamic>;
      totalPages = body['totalPages'] as int;
    } on Exception catch (graphqlError) {
      try {
        var url = '$baseUrl/api/$type?page=$page&limit=5';
        if (district != null) url += '&district=$district';
        final res = await http
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) {
          final body = jsonDecode(res.body);
          places = body['data'] ?? [];
          totalPages = body['totalPages'] ?? 1;
        } else {
          error =
              'GraphQL unavailable ($graphqlError); '
              'REST server error (${res.statusCode}).';
        }
      } on Exception catch (restError) {
        error =
            'GraphQL unavailable ($graphqlError); '
            'could not load places from REST ($restError).';
      }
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const ChatScreen()),
        ),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.chat_bubble_outline),
        label: const Text('Travel Assistant'),
      ),
      appBar: AppBar(
        title: const Text('PaharPath'),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Report',
            icon: const Icon(Icons.picture_as_pdf),
            onPressed: () => Navigator.push(
              context,
              FadeSlidePageRoute<void>(
                builder: (_) => ReportScreen(district: district),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Places map',
            icon: const Icon(Icons.map_outlined),
            onPressed: () => Navigator.push(
              context,
              FadeSlidePageRoute<void>(
                builder: (_) => MapScreen(initialDistrict: district),
              ),
            ),
          ),
          IconButton(
            tooltip: 'My Plans',
            icon: const Icon(Icons.event),
            onPressed: () => Navigator.push(
              context,
              FadeSlidePageRoute<void>(
                builder: (_) => MyPlansScreen(user: widget.user),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
          IconButton(
            tooltip: 'Show JWT',
            icon: const Icon(Icons.vpn_key),
            onPressed: () async {
              final t = await FirebaseAuth.instance.currentUser?.getIdToken();
              debugPrint('JWT: $t');
              if (!context.mounted) return;
              showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('JWT Token'),
                  content: SingleChildScrollView(
                    child: SelectableText(t ?? 'No token'),
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Upload Image',
            icon: const Icon(Icons.cloud_upload),
            onPressed: () async {
              var loadingDialogShown = false;
              final result = await pickAndUploadImage(
                onUploadStarted: () {
                  if (!context.mounted) return;
                  loadingDialogShown = true;
                  showDialog<void>(
                    context: context,
                    barrierDismissible: false,
                    builder: (_) => const AlertDialog(
                      content: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(width: 16),
                          Text('Uploading image...'),
                        ],
                      ),
                    ),
                  );
                },
              );
              if (!context.mounted) return;
              if (loadingDialogShown) {
                Navigator.of(context, rootNavigator: true).pop();
              }
              showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  title: Text(
                    result.cancelled
                        ? 'Upload cancelled'
                        : result.url == null
                        ? 'Upload failed'
                        : 'Uploaded Image',
                  ),
                  content: result.url == null
                      ? Text(result.error ?? 'No image was uploaded.')
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.network(result.url!),
                            if (result.error != null) ...[
                              const SizedBox(height: 12),
                              Text(result.error!),
                            ],
                          ],
                        ),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(
              children: [
                for (final e in types.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _AnimatedCategoryChip(
                      label: e.value,
                      selected: type == e.key,
                      onTap: () {
                        type = e.key;
                        goTo(1);
                      },
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: DropdownButtonFormField<String?>(
              value: district,
              decoration: const InputDecoration(
                labelText: 'Filter by district',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('All districts'),
                ),
                ...districts.map(
                  (d) => DropdownMenuItem<String?>(value: d, child: Text(d)),
                ),
              ],
              onChanged: (v) {
                district = v;
                goTo(1);
              },
            ),
          ),
          VideoSection(district: district, compact: true),
          Expanded(
            child: loading
                ? const _PlaceSkeletonList()
                : error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(error!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: fetchPlaces,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: places.length,
                    itemBuilder: (_, i) {
                      final p = places[i];
                      final itemId =
                          ('$type-${p['_id'] ?? p['id'] ?? p['name']}')
                              .replaceAll('/', '_')
                              .replaceAll(' ', '_');
                      final name = p['name'] is String
                          ? p['name'] as String
                          : '';
                      return FadeSlideIn(
                        key: ValueKey('$type-$district-$page-$itemId'),
                        delay: Duration(milliseconds: i < 7 ? i * 45 : 300),
                        child: Card(
                          margin: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: ListTile(
                            title: Hero(
                              tag: 'place-title-$itemId',
                              child: Material(
                                type: MaterialType.transparency,
                                child: Text(name),
                              ),
                            ),
                            subtitle:
                                StreamBuilder<
                                  QuerySnapshot<Map<String, dynamic>>
                                >(
                                  stream: FirebaseFirestore.instance
                                      .collection('reactions')
                                      .doc(itemId)
                                      .collection('votes')
                                      .snapshots(),
                                  builder: (context, snap) {
                                    if (snap.hasError) {
                                      return const Text(
                                        'Reaction counts unavailable',
                                        style: TextStyle(fontSize: 11),
                                      );
                                    }
                                    final votes = snap.data?.docs ?? [];
                                    final likes = votes
                                        .where(
                                          (doc) => doc.data()['value'] == 1,
                                        )
                                        .length;
                                    final dislikes = votes
                                        .where(
                                          (doc) => doc.data()['value'] == -1,
                                        )
                                        .length;
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${p['district']} • ${p['category']}',
                                        ),
                                        Row(
                                          children: [
                                            const Icon(
                                              Icons.thumb_up_outlined,
                                              size: 13,
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              '$likes',
                                              style: const TextStyle(
                                                fontSize: 11,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            const Icon(
                                              Icons.thumb_down_outlined,
                                              size: 13,
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              '$dislikes',
                                              style: const TextStyle(
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    );
                                  },
                                ),
                            trailing: Text(priceText(p)),
                            // Tap to open the real-time comments screen
                            onTap: () => Navigator.push(
                              context,
                              FadeSlidePageRoute<void>(
                                builder: (_) =>
                                    CommentsScreen(itemId: itemId, title: name),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 76),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ElevatedButton(
                  onPressed: page > 1 && !loading ? () => goTo(page - 1) : null,
                  child: const Text('Prev'),
                ),
                Text('Page $page of $totalPages'),
                ElevatedButton(
                  onPressed: page < totalPages && !loading
                      ? () => goTo(page + 1)
                      : null,
                  child: const Text('Next'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedCategoryChip extends StatelessWidget {
  const _AnimatedCategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 260);
    final color = selected ? const Color(0xFF1B5E20) : Colors.white;
    return AnimatedContainer(
      duration: duration,
      curve: Curves.easeOutCubic,
      transform: Matrix4.diagonal3Values(
        selected && !reduceMotion ? 1.04 : 1,
        selected && !reduceMotion ? 1.04 : 1,
        1,
      ),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected ? const Color(0xFF1B5E20) : Colors.black12,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: duration,
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: animation,
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                  child: Icon(
                    selected ? Icons.check : Icons.circle_outlined,
                    key: ValueKey(selected),
                    size: 16,
                    color: selected ? Colors.white : const Color(0xFF1B5E20),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.black87,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlaceSkeletonList extends StatelessWidget {
  const _PlaceSkeletonList();

  @override
  Widget build(BuildContext context) => ListView.builder(
    itemCount: 5,
    itemBuilder: (_, _) => Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const ShimmerBox(width: 44, height: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ShimmerBox(width: 150, height: 16),
                  const SizedBox(height: 8),
                  ShimmerBox(
                    width: MediaQuery.sizeOf(context).width * 0.42,
                    height: 12,
                  ),
                ],
              ),
            ),
            const ShimmerBox(width: 52, height: 16),
          ],
        ),
      ),
    ),
  );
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

  // Email OTP step state
  bool otpMode = false;
  final codeController = TextEditingController();
  String pendingUsername = '';
  String pendingEmail = '';
  String pendingPassword = '';
  String pendingPhone = '';
  String pendingDistrict = '';
  String pendingAccountType = '';
  String currentOtp = '';
  DateTime currentExpiry = DateTime.now();
  int attempts = 0;
  int cooldown = 0;
  Timer? usernameTimer;
  Timer? timer;

  // Phone OTP step state
  bool phoneOtpMode = false;
  String? phoneVerificationId;
  final phoneOtpController = TextEditingController();

  @override
  void dispose() {
    timer?.cancel();
    usernameTimer?.cancel();
    usernameController.dispose();
    emailController.dispose();
    phoneController.dispose();
    passwordController.dispose();
    codeController.dispose();
    phoneOtpController.dispose();
    super.dispose();
  }

  void checkUsername(String value) {
    usernameTimer?.cancel();
    final name = normalizeUsername(value);
    if (name.isEmpty) {
      setState(() => usernameStatus = null);
      return;
    }
    if (name.length < 4) {
      setState(() => usernameStatus = 'Too short');
      return;
    }
    setState(() => usernameStatus = 'Checking...');
    usernameTimer = Timer(const Duration(milliseconds: 500), () async {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('usernames')
            .doc(name)
            .get();
        if (!mounted || normalizeUsername(usernameController.text) != name) {
          return;
        }
        setState(() => usernameStatus = doc.exists ? 'Taken' : 'Available');
      } on FirebaseException catch (e, stackTrace) {
        debugPrint(
          'USERNAME CHECK FIREBASE ERROR: code=${e.code}, '
          'message=${e.message}, exception=$e\n$stackTrace',
        );
        if (mounted && normalizeUsername(usernameController.text) == name) {
          setState(() => usernameStatus = 'Could not check');
        }
      } catch (e, stackTrace) {
        debugPrint('USERNAME CHECK ERROR: $e\n$stackTrace');
        if (mounted && normalizeUsername(usernameController.text) == name) {
          setState(() => usernameStatus = 'Could not check');
        }
      }
    });
  }

  void showMsg(String m) {
    if (!mounted) return;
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
      case 'invalid-phone-number':
        return 'Invalid phone number';
      case 'invalid-verification-code':
        return 'Incorrect SMS code';
      case 'session-expired':
        return 'SMS code expired. Please resend';
      case 'credential-already-in-use':
      case 'provider-already-linked':
        return 'This phone number is already used by another account';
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

  // ---------------- STEP 1: submit form ----------------
  Future<void> submit() async {
    final username = normalizeUsername(usernameController.text);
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
      if (usernameStatus != 'Available') {
        showMsg('Please choose an available username');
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
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: pass,
        );
        return;
      } else {
        final otp = generateOtp();
        final expiry = DateTime.now().add(
          const Duration(minutes: otpValidMinutes),
        );
        final err = await sendOtpEmail(email, otp, expiry);
        if (err != null) {
          showMsg(err);
        } else if (mounted) {
          setState(() {
            pendingUsername = username;
            pendingEmail = email;
            pendingPassword = pass;
            pendingPhone = normalizePhone(phone);
            pendingDistrict = selectedDistrict!;
            pendingAccountType = selectedAccountType!;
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

  // ---------------- STEP 2: email OTP ----------------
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

    // Email verified -> now verify phone by SMS
    await sendPhoneOtp();
  }

  // ---------------- STEP 3: phone OTP ----------------
  Future<void> sendPhoneOtp() async {
    setState(() => loading = true);
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: pendingPhone,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (_) {},
        verificationFailed: (e) {
          if (!mounted) return;
          showMsg(errorText(e));
          setState(() => loading = false);
        },
        codeSent: (id, _) {
          if (!mounted) return;
          setState(() {
            phoneVerificationId = id;
            phoneOtpMode = true;
            phoneOtpController.clear();
            loading = false;
          });
          showMsg('SMS code sent to $pendingPhone');
        },
        codeAutoRetrievalTimeout: (id) => phoneVerificationId = id,
      );
    } catch (_) {
      showMsg('Could not send SMS, please try again');
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> verifyPhoneOtp() async {
    final code = phoneOtpController.text.trim();
    if (code.length != 6 || phoneVerificationId == null) {
      showMsg('Please enter the 6-digit SMS code');
      return;
    }
    setState(() => loading = true);
    registering.value = true;

    UserCredential? cred;
    try {
      final phoneCred = PhoneAuthProvider.credential(
        verificationId: phoneVerificationId!,
        smsCode: code,
      );

      // Create the account (email + password)
      cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: pendingEmail,
        password: pendingPassword,
      );

      // Link the verified phone number to this account
      await cred.user!.linkWithCredential(phoneCred);

      // Reserve the username
      final db = FirebaseFirestore.instance;
      final uref = db
          .collection('usernames')
          .doc(normalizeUsername(pendingUsername));
      final uid = cred.user!.uid;
      await db.runTransaction((tx) async {
        final snap = await tx.get(uref);
        if (snap.exists) throw Exception('taken');
        tx.set(uref, {'uid': uid});
      });

      // Save profile
      await db.collection('users').doc(uid).set({
        'username': pendingUsername,
        'email': pendingEmail,
        'phone': pendingPhone,
        'district': pendingDistrict,
        'accountType': pendingAccountType,
        'emailVerified': true,
        'phoneVerified': true,
        'createdAt': FieldValue.serverTimestamp(),
      });

      await cred.user!.updateDisplayName(pendingUsername);
    } on FirebaseAuthException catch (e) {
      debugPrint('AUTH ERROR: ${e.code} ${e.message}');
      try {
        await cred?.user?.delete();
      } catch (_) {}
      showMsg('${errorText(e)} [${e.code}]');
    } on FirebaseException catch (e) {
      debugPrint('FIREBASE ERROR: ${e.code} ${e.message}');
      try {
        await cred?.user?.delete();
      } catch (_) {}
      showMsg('Database error: ${e.code}');
    } catch (e) {
      debugPrint('OTHER ERROR: $e');
      try {
        await cred?.user?.delete();
      } catch (_) {}
      showMsg(
        e.toString().contains('taken')
            ? 'Username was just taken. Please choose another'
            : 'Error: $e',
      );
    }

    registering.value = false;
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

  // ---------------- UI HELPERS ----------------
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
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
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
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Text(
                    'Verify Email',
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
            child: const Text(
              'Change email',
              style: TextStyle(color: Color(0xFF1B5E20)),
            ),
          ),
        ),
      ],
    );
  }

  Widget buildPhoneOtpView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        const Text(
          'Verify your phone',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1B5E20),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'We sent a 6-digit SMS code to $pendingPhone',
          style: const TextStyle(fontSize: 14, color: Colors.grey),
        ),
        const SizedBox(height: 30),
        TextField(
          controller: phoneOtpController,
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
            onPressed: loading ? null : verifyPhoneOtp,
            child: loading
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Text(
                    'Verify & Create Account',
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: TextButton(
            onPressed: loading ? null : sendPhoneOtp,
            child: const Text(
              'Resend SMS',
              style: TextStyle(color: Color(0xFF1B5E20)),
            ),
          ),
        ),
        Center(
          child: TextButton(
            onPressed: loading
                ? null
                : () => setState(() {
                    phoneOtpMode = false;
                    otpMode = false;
                  }),
            child: const Text(
              'Change phone number',
              style: TextStyle(color: Color(0xFF1B5E20)),
            ),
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
                color: usernameStatus == 'Available'
                    ? Colors.green
                    : Colors.red,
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
              hintText: '01XXXXXXXXX',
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
              child: const Text(
                'Forgot password?',
                style: TextStyle(color: Color(0xFF1B5E20)),
              ),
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
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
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
          child: phoneOtpMode
              ? buildPhoneOtpView()
              : (otpMode ? buildOtpView() : buildFormView()),
        ),
      ),
    );
  }
}

class ReactionBar extends StatelessWidget {
  final String itemId;

  const ReactionBar({super.key, required this.itemId});

  Future<void> _vote(BuildContext context, int value) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please log in to react.')));
      return;
    }

    final vote = FirebaseFirestore.instance
        .collection('reactions')
        .doc(itemId)
        .collection('votes')
        .doc(user.uid);
    try {
      final currentVote = await vote.get();
      if (currentVote.data()?['value'] == value) {
        await vote.delete();
      } else {
        await vote.set({
          'value': value,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    } on FirebaseException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save reaction: ${e.code}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final votes = FirebaseFirestore.instance
        .collection('reactions')
        .doc(itemId)
        .collection('votes');
    final currentUid = FirebaseAuth.instance.currentUser?.uid;

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: votes.snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Text('Could not load reactions: ${snap.error}'),
          );
        }
        final docs = snap.data?.docs ?? [];
        final likes = docs.where((doc) => doc.data()['value'] == 1).length;
        final dislikes = docs.where((doc) => doc.data()['value'] == -1).length;
        final myVote = currentUid == null
            ? null
            : docs
                  .where((doc) => doc.id == currentUid)
                  .firstOrNull
                  ?.data()['value'];

        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedLikeButton(
              tooltip: 'Like',
              onPressed: () => _vote(context, 1),
              icon: myVote == 1 ? Icons.thumb_up : Icons.thumb_up_outlined,
              count: likes,
              selected: myVote == 1,
              selectedColor: const Color(0xFF1B5E20),
            ),
            const SizedBox(width: 20),
            AnimatedLikeButton(
              tooltip: 'Dislike',
              onPressed: () => _vote(context, -1),
              icon: myVote == -1 ? Icons.thumb_down : Icons.thumb_down_outlined,
              count: dislikes,
              selected: myVote == -1,
              selectedColor: Colors.red.shade700,
            ),
          ],
        );
      },
    );
  }
}

String formatPlanDate(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

class PlanVisitCard extends StatelessWidget {
  final String itemId;
  final String title;

  const PlanVisitCard({super.key, required this.itemId, required this.title});

  String get _type => itemId.split('-').first;

  DocumentReference<Map<String, dynamic>> _planReference(String uid) =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('plans')
          .doc(itemId);

  void _showLoginMessage(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Please log in to plan your visit.')),
    );
  }

  Future<void> _pickDate(
    BuildContext context,
    User? user, {
    Map<String, dynamic>? existingPlan,
  }) async {
    if (user == null) {
      _showLoginMessage(context);
      return;
    }

    final today = DateUtils.dateOnly(DateTime.now());
    final lastDate = today.add(const Duration(days: 365));
    DateTime? startDate;
    DateTime? endDate;

    if (_type == 'hotels') {
      final range = await showDateRangePicker(
        context: context,
        firstDate: today,
        lastDate: lastDate,
        helpText: 'Select check-in and check-out dates',
      );
      if (!context.mounted || range == null) return;
      startDate = range.start;
      endDate = range.end;
    } else {
      final savedValue = existingPlan?['startDate'];
      final savedDate = savedValue is Timestamp ? savedValue.toDate() : today;
      final initialDate =
          savedDate.isBefore(today) || savedDate.isAfter(lastDate)
          ? today
          : DateUtils.dateOnly(savedDate);
      final date = await showDatePicker(
        context: context,
        initialDate: initialDate,
        firstDate: today,
        lastDate: lastDate,
      );
      if (!context.mounted || date == null) return;
      startDate = date;
    }

    if (!context.mounted) return;
    await _savePlan(
      context,
      user,
      startDate,
      endDate,
      isExistingPlan: existingPlan != null,
    );
  }

  Future<void> _savePlan(
    BuildContext context,
    User user,
    DateTime startDate,
    DateTime? endDate, {
    required bool isExistingPlan,
  }) async {
    final planData = <String, dynamic>{
      'title': title,
      'type': _type,
      'startDate': Timestamp.fromDate(DateUtils.dateOnly(startDate)),
      if (endDate != null)
        'endDate': Timestamp.fromDate(DateUtils.dateOnly(endDate)),
      if (!isExistingPlan) 'createdAt': FieldValue.serverTimestamp(),
    };
    try {
      await _planReference(user.uid).set(planData, SetOptions(merge: true));
      if (!context.mounted) return;
    } on FirebaseException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save visit plan: ${e.code}')),
      );
    }
  }

  Future<void> _removePlan(BuildContext context, User? user) async {
    if (user == null) {
      _showLoginMessage(context);
      return;
    }
    try {
      await _planReference(user.uid).delete();
      if (!context.mounted) return;
    } on FirebaseException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not remove visit plan: ${e.code}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.event, color: Color(0xFF1B5E20)),
                SizedBox(width: 8),
                Text(
                  'Plan your visit',
                  style: TextStyle(
                    color: Color(0xFF1B5E20),
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (user == null)
              FilledButton(
                onPressed: () => _pickDate(context, null),
                child: const Text('Pick visit date'),
              )
            else
              StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: _planReference(user.uid).snapshots(),
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Text('Could not load visit plan: ${snap.error}');
                  }
                  if (!snap.hasData) {
                    return const SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF1B5E20),
                      ),
                    );
                  }

                  final plan = snap.data!.data();
                  if (plan == null) {
                    return FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1B5E20),
                      ),
                      onPressed: () => _pickDate(context, user),
                      child: const Text('Pick visit date'),
                    );
                  }

                  final startValue = plan['startDate'];
                  final startDate = startValue is Timestamp
                      ? startValue.toDate()
                      : null;
                  final endValue = plan['endDate'];
                  final endDate = endValue is Timestamp
                      ? endValue.toDate()
                      : null;
                  final dateLabel = startDate == null
                      ? 'Visit date unavailable'
                      : _type == 'hotels' && endDate != null
                      ? 'Check-in: ${formatPlanDate(startDate)}  '
                            'Check-out: ${formatPlanDate(endDate)} '
                            '(${endDate.difference(startDate).inDays} nights)'
                      : 'Visit date: ${formatPlanDate(startDate)}';

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(dateLabel),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFF1B5E20),
                            ),
                            onPressed: () =>
                                _pickDate(context, user, existingPlan: plan),
                            child: const Text('Change'),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFF1B5E20),
                            ),
                            onPressed: () => _removePlan(context, user),
                            child: const Text('Remove'),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class MyPlansScreen extends StatelessWidget {
  final User user;

  const MyPlansScreen({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final plans = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('plans')
        .orderBy('startDate')
        .snapshots();

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Plans'),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: plans,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Could not load plans: ${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('No plans yet'));
          }

          return ListView.separated(
            itemCount: docs.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final plan = docs[index];
              final data = plan.data();
              final title = data['title'] is String
                  ? data['title'] as String
                  : plan.id;
              final startDate = data['startDate'];
              final dateLabel = startDate is Timestamp
                  ? formatPlanDate(startDate.toDate())
                  : 'Date unavailable';

              return ListTile(
                leading: const Icon(Icons.event, color: Color(0xFF1B5E20)),
                title: Text(title),
                subtitle: Text(dateLabel),
                onTap: () => Navigator.push(
                  context,
                  FadeSlidePageRoute<void>(
                    builder: (_) =>
                        CommentsScreen(itemId: plan.id, title: title),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// ---------------- REAL-TIME COMMENTS ----------------
class CommentsScreen extends StatefulWidget {
  final String itemId;
  final String title;
  const CommentsScreen({super.key, required this.itemId, required this.title});

  @override
  State<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends State<CommentsScreen> {
  final controller = TextEditingController();
  final Map<String, Map<String, dynamic>> _pendingComments = {};
  bool _sending = false;

  bool get _hasDetailVideos =>
      widget.itemId.startsWith('places-') ||
      widget.itemId.startsWith('waterfalls-');

  String get _videoPlaceId {
    final separator = widget.itemId.indexOf('-');
    return separator == -1
        ? widget.itemId
        : widget.itemId.substring(separator + 1);
  }

  CollectionReference get _comments => FirebaseFirestore.instance
      .collection('comments')
      .doc(widget.itemId)
      .collection('items');

  Future<void> send() async {
    if (_sending) return;
    final text = controller.text.trim();
    if (text.isEmpty) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to comment.')),
      );
      return;
    }

    final comment = _comments.doc();
    final localCreatedAt = DateTime.now();
    final pendingData = <String, dynamic>{
      'text': text,
      'uid': user.uid,
      'userName': user.displayName ?? 'User',
      'createdAt': localCreatedAt,
    };
    setState(() {
      _sending = true;
      _pendingComments[comment.id] = pendingData;
    });

    try {
      await comment.set({
        ...pendingData,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      controller.clear();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Comment sent')));
    } on FirebaseException catch (e) {
      debugPrint('COMMENT SEND ERROR: ${e.code} ${e.message}');
      _pendingComments.remove(comment.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send comment: ${e.code}')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> deleteComment(String commentId) async {
    try {
      await _comments.doc(commentId).delete();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Comment deleted')));
    } on FirebaseException catch (e) {
      debugPrint('COMMENT DELETE ERROR: ${e.code} ${e.message}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete comment: ${e.code}')),
        );
      }
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Hero(
          tag: 'place-title-${widget.itemId}',
          child: Material(
            type: MaterialType.transparency,
            child: Text(widget.title),
          ),
        ),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          PlanVisitCard(itemId: widget.itemId, title: widget.title),
          if (widget.itemId.startsWith('places-'))
            RatingSection(placeName: widget.title),
          ReactionBar(itemId: widget.itemId),
          const Divider(height: 1),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _comments
                  .orderBy('createdAt', descending: true)
                  .snapshots(),
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(
                    child: Text('Could not load comments: ${snap.error}'),
                  );
                }
                if (!snap.hasData && _pendingComments.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snap.data?.docs ?? [];
                final visibleComments = <Map<String, dynamic>>[];
                final seenIds = <String>{};
                final confirmedPendingIds = <String>[];
                for (final doc in docs) {
                  final data = doc.data() as Map<String, dynamic>;
                  final pendingData = _pendingComments[doc.id];
                  final isPending =
                      pendingData != null && doc.metadata.hasPendingWrites;
                  visibleComments.add({
                    'id': doc.id,
                    'data': isPending ? pendingData : data,
                  });
                  seenIds.add(doc.id);
                  if (pendingData != null && !doc.metadata.hasPendingWrites) {
                    confirmedPendingIds.add(doc.id);
                  }
                }
                for (final entry in _pendingComments.entries) {
                  if (!seenIds.contains(entry.key)) {
                    visibleComments.add({'id': entry.key, 'data': entry.value});
                  }
                }
                if (confirmedPendingIds.isNotEmpty) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    setState(() {
                      for (final id in confirmedPendingIds) {
                        _pendingComments.remove(id);
                      }
                    });
                  });
                }
                visibleComments.sort((a, b) {
                  DateTime? timestampFor(Map<String, dynamic> comment) {
                    final createdAt =
                        (comment['data'] as Map<String, dynamic>)['createdAt'];
                    if (createdAt is Timestamp) return createdAt.toDate();
                    if (createdAt is DateTime) return createdAt;
                    return null;
                  }

                  final aTime = timestampFor(a);
                  final bTime = timestampFor(b);
                  if (aTime == null) return bTime == null ? 0 : 1;
                  if (bTime == null) return -1;
                  return bTime.compareTo(aTime);
                });
                if (visibleComments.isEmpty && !_hasDetailVideos) {
                  return const Center(child: Text('No comments yet'));
                }
                final videoItemCount = _hasDetailVideos ? 1 : 0;
                return ListView.builder(
                  itemCount: visibleComments.length + videoItemCount,
                  itemBuilder: (_, i) {
                    if (_hasDetailVideos && i == 0) {
                      return VideoSection(
                        key: ValueKey(widget.itemId),
                        placeId: _videoPlaceId,
                      );
                    }
                    if (visibleComments.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: Text('No comments yet')),
                      );
                    }
                    final comment = visibleComments[i - videoItemCount];
                    final d = comment['data'] as Map<String, dynamic>;
                    final createdAt = d['createdAt'];
                    final time = createdAt is Timestamp
                        ? createdAt.toDate()
                        : createdAt is DateTime
                        ? createdAt
                        : null;
                    final currentUid = FirebaseAuth.instance.currentUser?.uid;
                    final isOwnComment =
                        currentUid != null && d['uid'] == currentUid;
                    return ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.person)),
                      title: Text(d['userName'] ?? ''),
                      subtitle: Text(d['text'] ?? ''),
                      trailing: isOwnComment
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  time == null ? '' : formatTime(time),
                                  style: const TextStyle(fontSize: 11),
                                ),
                                IconButton(
                                  tooltip: 'Delete comment',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () =>
                                      deleteComment(comment['id'] as String),
                                ),
                              ],
                            )
                          : Text(
                              time == null ? '' : formatTime(time),
                              style: const TextStyle(fontSize: 11),
                            ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      decoration: const InputDecoration(
                        hintText: 'Write a comment...',
                        border: OutlineInputBorder(),
                      ),
                      maxLength: 499,
                      enabled: !_sending,
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _sending ? null : send,
                    icon: _sending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send),
                    label: Text(_sending ? 'Sending...' : 'Send'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
