import 'dart:async';
import 'dart:convert';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;
import 'package:shared_preferences/shared_preferences.dart';
import 'app_config.dart';
import 'chat_screen.dart';
import 'feed_tab.dart';
import 'audio_tab.dart';
import 'edit_profile.dart';
import 'friends_tab.dart';
import 'gallery_screen.dart';
import 'messages_tab.dart';
import 'profile_tab.dart';
import 'search_screen.dart';
import 'groups_module.dart';
import 'settings_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await AppSettingsController.instance.load();
  } catch (e, st) {
    debugPrint('Settings load error: $e\n$st');
  }
  try {
    await NotificationService.instance.init();
  } catch (e, st) {
    debugPrint('Notification init error: $e\n$st');
  }
  try {
    await GlobalAudioService.instance.init();
  } catch (e, st) {
    debugPrint('Audio init error: $e\n$st');
  }
  runApp(const VBidlyatneApp());
}

class VBidlyatneApp extends StatefulWidget {
  const VBidlyatneApp({super.key});

  @override
  State<VBidlyatneApp> createState() => _VBidlyatneAppState();
}

class _VBidlyatneAppState extends State<VBidlyatneApp> {
  String? _sessionCookie;
  bool _isReady = false;

  @override
  void initState() {
    super.initState();
    AppLinkHandler.setGuestRouteHandler(_handleGuestUri);
    AppLinkHandler.initDeepLinks();
    _loadSavedState();
  }

  @override
  void dispose() {
    AppLinkHandler.setGuestRouteHandler(null);
    super.dispose();
  }

  Future<bool> _handleGuestUri(Uri uri) async {
    final path = uri.path.toLowerCase();
    final nav = AppLinkHandler.navigatorKey.currentState;
    if (nav == null) return false;

    SiteInfoPageType? infoType;
    if (path.contains('about.php')) {
      infoType = SiteInfoPageType.about;
    } else if (path.contains('rules.php')) {
      infoType = SiteInfoPageType.rules;
    } else if (path.contains('jobs.php')) {
      infoType = SiteInfoPageType.jobs;
    } else if (path.contains('legal.php')) {
      final doc = (uri.queryParameters['doc'] ?? '').toLowerCase();
      infoType = doc == 'privacy'
          ? SiteInfoPageType.privacy
          : SiteInfoPageType.terms;
    }

    if (infoType != null) {
      nav.push(
        MaterialPageRoute(
          builder: (_) => SiteInfoPageScreen(type: infoType!),
        ),
      );
      return true;
    }
    return false;
  }

  Future<void> _loadSavedState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _sessionCookie = prefs.getString('session_cookie');
    } catch (_) {}
    if (mounted) {
      setState(() => _isReady = true);
    }
  }

  Future<void> _onAuthSuccess(String cookie) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('session_cookie', cookie);
    setState(() => _sessionCookie = cookie);
  }

  Future<void> _onLogout() async {
    VbWebSocketService.instance.disconnect();
    if (_sessionCookie != null) {
      try {
        await http.get(
          Uri.parse('$baseUrl/pages/auth/logout.php'),
          headers: {'Cookie': ApiClient.withTimezoneCookie(_sessionCookie!)},
        );
      } catch (_) {}
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('session_cookie');
    await prefs.remove('saved_email');
    await prefs.remove('saved_password');
    await prefs.remove('cfg_my_user_id');
    await prefs.remove('cfg_my_username');
    await prefs.remove('cfg_bg_conv_state');
    await prefs.remove('cfg_last_seen_post_id');
    await prefs.remove('cfg_seen_comment_ids');
    await prefs.remove('cfg_seen_comment_ids_v2');
    await prefs.remove('cfg_my_post_reactions');
    await prefs.remove('cfg_seen_friend_req_ids');
    await prefs.remove('cfg_seen_wall_friends');
    await prefs.remove('cfg_seen_wall_post_ids');
    await prefs.remove('cfg_inapp_notifications');
    await NotificationService.instance.reloadInbox(forceReloadPrefs: false);
    setState(() => _sessionCookie = null);
  }

  @override
  Widget build(BuildContext context) {
    if (!_isReady) {
      return const MaterialApp(
        home: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }

    return AnimatedBuilder(
      animation: AppSettingsController.instance,
      builder: (context, _) {
        final settings = AppSettingsController.instance;
        return MaterialApp(
          navigatorKey: AppLinkHandler.navigatorKey,
          title: settings.tr('ВБыдлятне', 'VBidlyatne'),
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(settings),
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(settings.fontScale),
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: _sessionCookie == null
              ? AuthScreen(
                  currentThemeName: settings.themeName,
                  onThemeSelected: settings.setThemeName,
                  onAuthSuccess: _onAuthSuccess,
                )
              : MainShell(
                  sessionCookie: _sessionCookie!,
                  currentThemeName: settings.themeName,
                  onThemeSelected: settings.setThemeName,
                  onLogout: _onLogout,
                ),
        );
      },
    );
  }
}

class AuthScreen extends StatefulWidget {
  final String currentThemeName;
  final Function(String) onThemeSelected;
  final Function(String) onAuthSuccess;

  const AuthScreen({
    super.key,
    required this.currentThemeName,
    required this.onThemeSelected,
    required this.onAuthSuccess,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegisterMode = false;
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _error;
  String? _infoMessage;

  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  late final TapGestureRecognizer _termsTap;
  late final TapGestureRecognizer _privacyTap;

  @override
  void initState() {
    super.initState();
    _termsTap = TapGestureRecognizer()
      ..onTap = () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const SiteInfoPageScreen(type: SiteInfoPageType.terms),
            ),
          );
    _privacyTap = TapGestureRecognizer()
      ..onTap = () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const SiteInfoPageScreen(type: SiteInfoPageType.privacy),
            ),
          );
  }

  @override
  void dispose() {
    _termsTap.dispose();
    _privacyTap.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final username = _usernameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (email.isEmpty ||
        password.isEmpty ||
        (_isRegisterMode && (username.isEmpty || confirmPassword.isEmpty))) {
      setState(() {
        _error = AppLocale.tr('Заполните все поля', 'Fill in all fields');
        _infoMessage = null;
      });
      return;
    }

    if (_isRegisterMode && password != confirmPassword) {
      setState(() {
        _error = AppLocale.tr('Пароли не совпадают', 'Passwords do not match');
        _infoMessage = null;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      _infoMessage = null;
    });

    try {
      if (_isRegisterMode) {
        final url = Uri.parse('$baseUrl/pages/auth/login.php?tab=register');
        final request = http.Request('POST', url)
          ..followRedirects = false
          ..bodyFields = {
            'username': username,
            'email': email,
            'password': password,
            'password_confirm': confirmPassword,
            'register': '1',
          };

        final response = await http.Response.fromStream(await request.send());
        final rawCookie = response.headers['set-cookie'];
        final location = response.headers['location'] ?? '';
        final cookie = ApiClient.extractSessionCookie(rawCookie);

        final isRedirectSuccess = response.statusCode == 302 &&
            cookie.contains('PHPSESSID') &&
            !location.contains('login.php');

        if (isRedirectSuccess) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('saved_email', email);
          await prefs.setString('saved_password', password);
          widget.onAuthSuccess(cookie);
        } else {
          final doc = html_parser.parse(response.body);
          final serverError = doc
              .querySelector('.error, .error-message, .alert-danger, .auth-error')
              ?.text
              .trim();
          final serverSuccess = doc
              .querySelector('.success, .success-message, .alert-success')
              ?.text
              .trim();

          setState(() {
            if (serverSuccess != null && serverSuccess.isNotEmpty) {
              _isRegisterMode = false;
              _infoMessage = serverSuccess;
            } else {
              _error = (serverError != null && serverError.isNotEmpty)
                  ? serverError
                  : AppLocale.tr(
                      'Ошибка регистрации. Проверьте введённые данные',
                      'Registration error. Check your details',
                    );
            }
            _isLoading = false;
          });
        }
      } else {
        final url = Uri.parse('$baseUrl/pages/auth/login.php?tab=login');
        final request = http.Request('POST', url)
          ..followRedirects = false
          ..bodyFields = {'email': email, 'password': password, 'login': '1'};

        final response = await http.Response.fromStream(await request.send());
        final rawCookie = response.headers['set-cookie'];
        final location = response.headers['location'] ?? '';
        final isSuccess = response.statusCode == 302 &&
            rawCookie != null &&
            rawCookie.contains('PHPSESSID') &&
            !location.contains('login.php');

        if (isSuccess) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('saved_email', email);
          await prefs.setString('saved_password', password);

          final cookie = ApiClient.extractSessionCookie(rawCookie);
          widget.onAuthSuccess(cookie);
        } else {
          setState(() {
            _error = AppLocale.tr('Неверная почта или пароль', 'Invalid email or password');
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      setState(() {
        _error = AppLocale.tr('Ошибка сети: $e', 'Network error: $e');
        _isLoading = false;
      });
    }
  }

  Future<void> _showForgotPasswordDialog() async {
    final ctrl = TextEditingController(text: _emailController.text.trim());
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocale.tr('Восстановление пароля', 'Password recovery')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              AppLocale.tr(
                'Введите почту, указанную при регистрации. На неё придёт ссылка для сброса пароля.',
                'Enter your registration email to receive a password reset link.',
              ),
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: AppLocale.tr('Электронная почта', 'Email'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLocale.tr('Отмена', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(AppLocale.tr('Отправить', 'Send')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (email == null || email.isEmpty) return;

    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/pages/auth/forgot_password.php'),
            body: {'email': email},
          )
          .timeout(const Duration(seconds: 15));

      final doc = html_parser.parse(res.body);
      final okMsg = doc
          .querySelector('.success, .success-message, .alert-success')
          ?.text
          .trim();
      final errMsg = doc
          .querySelector('.error, .error-message, .alert-danger')
          ?.text
          .trim();

      if (!mounted) return;
      setState(() {
        if (errMsg != null && errMsg.isNotEmpty) {
          _error = errMsg;
          _infoMessage = null;
        } else {
          _error = null;
          _infoMessage = (okMsg != null && okMsg.isNotEmpty)
              ? okMsg
              : AppLocale.tr(
                  'Если аккаунт с такой почтой существует, инструкция отправлена',
                  'If an account with this email exists, reset instructions were sent',
                );
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = AppLocale.tr('Ошибка сети: $e', 'Network error: $e'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppSettingsController.instance;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('ВБыдлятне', 'VBidlyatne')),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: s.tr('Настройки и внешний вид', 'Settings & appearance'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: AutofillGroup(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _isRegisterMode
                      ? s.tr('Регистрация', 'Sign Up')
                      : s.tr('Вход', 'Sign In'),
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 24),
                if (_isRegisterMode) ...[
                  TextField(
                    controller: _usernameController,
                    decoration: InputDecoration(
                      labelText: s.tr('Имя пользователя', 'Username'),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                TextField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: InputDecoration(
                    labelText: s.tr('Электронная почта', 'Email'),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  autofillHints: const [AutofillHints.password],
                  decoration: InputDecoration(
                    labelText: s.tr('Пароль', 'Password'),
                    suffixIcon: IconButton(
                      icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                ),
                if (_isRegisterMode) ...[
                  const SizedBox(height: 14),
                  TextField(
                    controller: _confirmPasswordController,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      labelText: s.tr('Подтвердите пароль', 'Confirm password'),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
                if (_infoMessage != null) ...[
                  const SizedBox(height: 12),
                  Text(_infoMessage!, style: const TextStyle(color: Colors.green)),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _submit,
                    child: _isLoading
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Theme.of(context).colorScheme.onPrimary,
                            ),
                          )
                        : Text(_isRegisterMode
                            ? s.tr('Зарегистрироваться', 'Register')
                            : s.tr('Войти', 'Log in')),
                  ),
                ),
                if (_isRegisterMode) ...[
                  const SizedBox(height: 10),
                  Text.rich(
                    TextSpan(
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                      children: [
                        TextSpan(
                          text: s.tr(
                            'Нажимая «Зарегистрироваться», вы соглашаетесь с ',
                            'By registering, you agree to the ',
                          ),
                        ),
                        TextSpan(
                          text: s.tr(
                            'пользовательским соглашением',
                            'terms of service',
                          ),
                          recognizer: _termsTap,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                        TextSpan(text: s.tr(' и ', ' and ')),
                        TextSpan(
                          text: s.tr(
                            'политикой конфиденциальности',
                            'privacy policy',
                          ),
                          recognizer: _privacyTap,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                        const TextSpan(text: '.'),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => setState(() {
                    _isRegisterMode = !_isRegisterMode;
                    _error = null;
                  }),
                  child: Text(_isRegisterMode
                      ? s.tr('Уже есть аккаунт? Войти', 'Already have an account? Sign in')
                      : s.tr('Нет аккаунта? Зарегистрироваться', 'No account? Sign up')),
                ),
                if (!_isRegisterMode)
                  TextButton(
                    onPressed: _isLoading ? null : _showForgotPasswordDialog,
                    child: Text(s.tr('Забыли пароль?', 'Forgot password?')),
                  ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 6),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 4,
                  runSpacing: 0,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SiteInfoPageScreen(type: SiteInfoPageType.about),
                        ),
                      ),
                      child: Text(s.tr('О нас', 'About'), style: const TextStyle(fontSize: 12)),
                    ),
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SiteInfoPageScreen(type: SiteInfoPageType.rules),
                        ),
                      ),
                      child: Text(s.tr('Правила', 'Rules'), style: const TextStyle(fontSize: 12)),
                    ),
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SiteInfoPageScreen(type: SiteInfoPageType.jobs),
                        ),
                      ),
                      child: Text(s.tr('Вакансии', 'Jobs'), style: const TextStyle(fontSize: 12)),
                    ),
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SiteInfoPageScreen(type: SiteInfoPageType.terms),
                        ),
                      ),
                      child: Text(s.tr('Соглашение', 'Terms'), style: const TextStyle(fontSize: 12)),
                    ),
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SiteInfoPageScreen(type: SiteInfoPageType.privacy),
                        ),
                      ),
                      child: Text(s.tr('Конфиденциальность', 'Privacy'), style: const TextStyle(fontSize: 12)),
                    ),
                    TextButton.icon(
                      onPressed: () => AppExternalLinks.open(
                        context,
                        'https://t.me/vbidlyatne',
                      ),
                      icon: const Icon(Icons.send_outlined, size: 14),
                      label: const Text('Telegram', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  s.tr(
                    'ВБыдлятне © 2025. Все права атакованы.',
                    'VBidlyatne © 2025. All rights attacked.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AudioMiniPlayer extends StatefulWidget {
  const _AudioMiniPlayer();

  @override
  State<_AudioMiniPlayer> createState() => _AudioMiniPlayerState();
}

class _AudioMiniPlayerState extends State<_AudioMiniPlayer> {
  double? _dragMs;

  String _fmt(Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final m = total ~/ 60;
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: GlobalAudioService.instance,
      builder: (context, _) {
        final audio = GlobalAudioService.instance;
        if (audio.currentIndex < 0) return const SizedBox.shrink();

        final accent = AppSettingsController.instance.effectiveAccentColor(context);
        final maxMs = audio.duration.inMilliseconds > 0
            ? audio.duration.inMilliseconds.toDouble()
            : 1.0;
        final currentMs = (_dragMs ?? audio.position.inMilliseconds.toDouble())
            .clamp(0.0, maxMs);
        final displayPos = Duration(milliseconds: currentMs.round());

        return Container(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
          color: Theme.of(context).cardColor,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    icon: const Icon(Icons.skip_previous, size: 22),
                    onPressed: audio.previous,
                  ),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                    icon: Icon(
                      audio.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
                      color: accent,
                      size: 28,
                    ),
                    onPressed: () => audio.playAt(audio.currentIndex, audio.playlist),
                  ),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    icon: const Icon(Icons.skip_next, size: 22),
                    onPressed: audio.next,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: InkWell(
                      onTap: () => showFullAudioPlayer(context),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: EmojiText(
                          audio.currentTitle,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${_fmt(displayPos)} / ${_fmt(audio.duration)}',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    icon: const Icon(Icons.keyboard_arrow_up, size: 20, color: Colors.grey),
                    tooltip: AppLocale.tr('Развернуть плеер', 'Expand player'),
                    onPressed: () => showFullAudioPlayer(context),
                  ),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    icon: const Icon(Icons.close, size: 18, color: Colors.grey),
                    onPressed: audio.stop,
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2.5,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                  activeTrackColor: accent,
                  thumbColor: accent,
                ),
                child: Slider(
                  value: currentMs,
                  min: 0.0,
                  max: maxMs,
                  onChanged: audio.duration.inMilliseconds > 0
                      ? (v) => setState(() => _dragMs = v)
                      : null,
                  onChangeEnd: audio.duration.inMilliseconds > 0
                      ? (v) {
                          setState(() => _dragMs = null);
                          audio.seek(Duration(milliseconds: v.round()));
                        }
                      : null,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class MainShell extends StatefulWidget {
  final String sessionCookie;
  final String currentThemeName;
  final Function(String) onThemeSelected;
  final VoidCallback onLogout;
  const MainShell({
    super.key,
    required this.sessionCookie,
    required this.currentThemeName,
    required this.onThemeSelected,
    required this.onLogout,
  });
  @override
  State createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  late int _currentIndex;
  int _unreadMessages = 0;
  late final Set<int> _visitedTabs;
  final _feedKey = GlobalKey<NewsfeedTabState>();
  final _messagesKey = GlobalKey<MessagesTabState>();
  final _friendsKey = GlobalKey<FriendsTabState>();
  final _profileKey = GlobalKey<ProfileTabState>();
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  Timer? _updatesTimer;

  @override
  void initState() {
    super.initState();
    _currentIndex = AppSettingsController.instance.startTabIndex.clamp(0, 5);
    _visitedTabs = {_currentIndex};
    WidgetsBinding.instance.addObserver(this);
    _fetchUnreadCount();
    VbWebSocketService.instance.ensureConnected(widget.sessionCookie);
    _wsSub = VbWebSocketService.instance.events.listen((msg) {
      if (msg['type'] == 'notification' || msg['type'] == 'new_message') {
        _fetchUnreadCount();
        _messagesKey.currentState?.loadConversations();
        NotificationService.instance.handleWsNotification(msg);
      }
    });

    NotificationService.instance.reloadInbox(forceReloadPrefs: false);
    NotificationService.instance.checkAllUpdates(cookie: widget.sessionCookie);
    _updatesTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      NotificationService.instance.checkAllUpdates(cookie: widget.sessionCookie);
    });

    AppLinkHandler.setInternalRouteHandler(_handleInternalUri);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ApiClient.checkAndInstallOta(context);
    });
  }

  @override
  void dispose() {
    AppLinkHandler.setInternalRouteHandler(null);
    _updatesTimer?.cancel();
    _wsSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _handleInternalUri(Uri uri) async {
    if (!mounted) return;
    final path = uri.path.toLowerCase();
    final qp = uri.queryParameters;

    void pushPage(Widget page) {
      final nav = AppLinkHandler.navigatorKey.currentState ?? Navigator.of(context);
      nav.push(MaterialPageRoute(builder: (_) => page));
    }

    void switchTab(int idx) {
      final nav = AppLinkHandler.navigatorKey.currentState ?? Navigator.of(context);
      nav.popUntil((r) => r.isFirst);
      setState(() {
        _visitedTabs.add(idx);
        _currentIndex = idx;
      });
    }

    if (path.contains('about.php')) {
      pushPage(const SiteInfoPageScreen(type: SiteInfoPageType.about));
      return;
    }
    if (path.contains('rules.php')) {
      pushPage(const SiteInfoPageScreen(type: SiteInfoPageType.rules));
      return;
    }
    if (path.contains('jobs.php')) {
      pushPage(const SiteInfoPageScreen(type: SiteInfoPageType.jobs));
      return;
    }
    if (path.contains('legal.php')) {
      final doc = (qp['doc'] ?? '').toLowerCase();
      pushPage(
        SiteInfoPageScreen(
          type: doc == 'privacy'
              ? SiteInfoPageType.privacy
              : SiteInfoPageType.terms,
        ),
      );
      return;
    }

    if (path.contains('group_members.php')) {
      final gid = qp['id'] ?? '';
      if (gid.isNotEmpty) {
        pushPage(
          GroupMembersScreen(
            sessionCookie: widget.sessionCookie,
            groupId: gid,
            groupTitle: AppLocale.tr('Сообщество', 'Group'),
          ),
        );
        return;
      }
    }

    if (path.contains('manage_group.php')) {
      final gid = qp['id'] ?? '';
      if (gid.isNotEmpty) {
        pushPage(
          ManageGroupScreen(
            sessionCookie: widget.sessionCookie,
            groupId: gid,
          ),
        );
        return;
      }
    }

    if (path.contains('group.php')) {
      final gid = qp['id'] ?? '';
      if (gid.isNotEmpty) {
        pushPage(
          GroupDetailScreen(
            sessionCookie: widget.sessionCookie,
            groupId: gid,
            initialTitle: AppLocale.tr('Сообщество', 'Group'),
            isAdmin: false,
          ),
        );
        return;
      }
    }

    if (path.contains('groups.php')) {
      final uid = qp['user_id'] ?? '';
      if (uid.isNotEmpty) {
        pushPage(
          Scaffold(
            appBar: AppBar(title: Text(AppLocale.tr('Сообщества', 'Groups'))),
            body: GroupsTab(sessionCookie: widget.sessionCookie, userId: uid),
          ),
        );
      } else {
        switchTab(3);
      }
      return;
    }

    if (path.contains('gallery.php')) {
      final uid = qp['user_id'] ?? '';
      pushPage(
        GalleryScreen(
          sessionCookie: widget.sessionCookie,
          userId: uid.isNotEmpty ? uid : null,
        ),
      );
      return;
    }

    if (path.contains('audio.php')) {
      final uid = qp['user_id'] ?? '';
      final pid = qp['playlist_id'] ?? '';
      if (uid.isNotEmpty || pid.isNotEmpty) {
        pushPage(
          Scaffold(
            appBar: AppBar(title: Text(AppLocale.tr('Аудиозаписи', 'Audio'))),
            body: AudioTab(
              sessionCookie: widget.sessionCookie,
              userId: uid.isNotEmpty ? uid : null,
              playlistId: pid.isNotEmpty ? pid : null,
            ),
          ),
        );
      } else {
        switchTab(4);
      }
      return;
    }

    if (path.contains('friends.php')) {
      final uid = qp['user_id'] ?? '';
      if (uid.isNotEmpty) {
        pushPage(
          Scaffold(
            appBar: AppBar(title: Text(AppLocale.tr('Друзья', 'Friends'))),
            body: FriendsTab(sessionCookie: widget.sessionCookie, userId: uid),
          ),
        );
      } else {
        switchTab(2);
      }
      return;
    }

    if (path.contains('search.php')) {
      pushPage(SearchScreen(sessionCookie: widget.sessionCookie));
      return;
    }

    if (path.contains('edit_profile.php')) {
      pushPage(EditProfileScreen(sessionCookie: widget.sessionCookie));
      return;
    }

    if (path.contains('profile/index.php') ||
        (qp.containsKey('user_id') && !path.contains('group'))) {
      final uid = qp['user_id'] ?? '';
      if (uid.isNotEmpty) {
        pushPage(
          Scaffold(
            appBar: AppBar(title: Text(AppLocale.tr('Профиль', 'Profile'))),
            body: ProfileTab(sessionCookie: widget.sessionCookie, userId: uid),
          ),
        );
      } else {
        switchTab(5);
      }
      return;
    }

    if (path.contains('/messages') ||
        path.contains('conversation.php') ||
        path.contains('chat.php')) {
      final convId = int.tryParse(
            qp['id'] ?? qp['conv_id'] ?? qp['conversation_id'] ?? '',
          ) ??
          0;
      if (convId > 0) {
        pushPage(
          ChatScreen(
            sessionCookie: widget.sessionCookie,
            conversationId: convId,
            title: AppLocale.tr('Чат #$convId', 'Chat #$convId'),
          ),
        );
      } else {
        switchTab(1);
        _messagesKey.currentState?.loadConversations();
      }
      return;
    }

    if (path.contains('newsfeed.php') || path.isEmpty || path == '/') {
      final fragId = int.tryParse(
            RegExp(r'post[-_]?(\d+)').firstMatch(uri.fragment)?.group(1) ?? '',
          ) ??
          0;
      final postId = int.tryParse(qp['post_id'] ?? '') ?? fragId;
      switchTab(0);
      if (postId > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _feedKey.currentState?.openPostById(postId);
        });
      }
      return;
    }

    await InAppBrowserSheet.show(
      AppLinkHandler.navigatorKey.currentContext ?? context,
      uri,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      VbWebSocketService.instance.ensureConnected(widget.sessionCookie);
      _fetchUnreadCount();
      _messagesKey.currentState?.loadConversations();
      NotificationService.instance.reloadInbox();
      NotificationService.instance.checkAllUpdates(cookie: widget.sessionCookie);
    }
  }

  String _formatNotifTime(int ms) {
    if (ms <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    return '$dd.$mo $hh:$mm';
  }

  IconData _iconForNotifType(String type) {
    switch (type) {
      case 'message':
        return Icons.chat_bubble_outline;
      case 'comment':
        return Icons.comment_outlined;
      case 'reply':
        return Icons.reply;
      case 'reaction':
        return AppSettingsController.instance.useThumbReactions
            ? Icons.thumb_up_outlined
            : Icons.emoji_emotions_outlined;
      case 'friend_request':
        return Icons.person_add_outlined;
      case 'wall':
        return Icons.article_outlined;
      default:
        return Icons.newspaper;
    }
  }

  Future<void> _openNotificationsSheet() async {
    await NotificationService.instance.reloadInbox(forceReloadPrefs: false);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        expand: false,
        builder: (ctx, scrollCtrl) => ValueListenableBuilder<List<AppNotificationItem>>(
          valueListenable: NotificationService.instance.inboxNotifier,
          builder: (context, items, _) {
            final unreadCount = items.where((e) => !e.isRead).length;
            final accent = AppSettingsController.instance.effectiveAccentColor(context);
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          AppLocale.tr(
                            unreadCount > 0 ? 'Уведомления ($unreadCount)' : 'Уведомления',
                            unreadCount > 0 ? 'Notifications ($unreadCount)' : 'Notifications',
                          ),
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (unreadCount > 0)
                        TextButton.icon(
                          onPressed: NotificationService.instance.markAllRead,
                          icon: const Icon(Icons.done_all, size: 18),
                          label: Text(
                            AppLocale.tr('Прочитать все', 'Mark all read'),
                          ),
                        ),
                      if (items.isNotEmpty)
                        IconButton(
                          tooltip: AppLocale.tr('Очистить всё', 'Clear all'),
                          onPressed: NotificationService.instance.clearAllNotifications,
                          icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: items.isEmpty
                      ? Center(
                          child: Text(
                            AppLocale.tr('Уведомлений пока нет', 'No notifications yet'),
                            style: const TextStyle(color: Colors.grey),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollCtrl,
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final n = items[i];
                            return Dismissible(
                              key: ValueKey('notif_${n.id}'),
                              direction: DismissDirection.startToEnd,
                              background: Container(
                                color: Colors.red,
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.symmetric(horizontal: 20),
                                child: const Icon(Icons.delete_outline, color: Colors.white),
                              ),
                              onDismissed: (_) =>
                                  NotificationService.instance.removeNotification(n.id),
                              child: ListTile(
                                tileColor: n.isRead ? null : accent.withValues(alpha: 0.08),
                                leading: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: accent.withValues(alpha: 0.16),
                                      child: Icon(_iconForNotifType(n.type), color: accent, size: 20),
                                    ),
                                    if (!n.isRead)
                                      const Positioned(
                                        right: -1,
                                        top: -1,
                                        child: SizedBox(
                                          width: 9,
                                          height: 9,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: Colors.red,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                title: EmojiText(
                                  n.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: n.isRead ? FontWeight.w500 : FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (n.body.isNotEmpty)
                                      EmojiText(
                                        n.body,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _formatNotifTime(n.createdAtMs),
                                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                                    ),
                                  ],
                                ),
                                onTap: () async {
                                  NotificationService.instance.markRead(n.id);
                                  Navigator.pop(ctx);

                                  if (n.payload.startsWith('chat:')) {
                                    final convId = int.tryParse(n.payload.substring(5)) ?? 0;
                                    setState(() {
                                      _visitedTabs.add(1);
                                      _currentIndex = 1;
                                    });
                                    if (convId > 0 && mounted) {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => ChatScreen(
                                            sessionCookie: widget.sessionCookie,
                                            conversationId: convId,
                                            title: n.title.isNotEmpty
                                                ? n.title
                                                : AppLocale.tr('Чат #$convId', 'Chat #$convId'),
                                          ),
                                        ),
                                      );
                                      _fetchUnreadCount();
                                    }
                                    _messagesKey.currentState?.loadConversations();
                                    return;
                                  }

                                  if (n.payload.startsWith('post:')) {
                                    final postId = int.tryParse(n.payload.substring(5)) ?? 0;
                                    setState(() {
                                      _visitedTabs.add(0);
                                      _currentIndex = 0;
                                    });
                                    if (postId > 0) {
                                      WidgetsBinding.instance.addPostFrameCallback((_) {
                                        _feedKey.currentState?.openPostById(
                                          postId,
                                          expandComments:
                                              n.type == 'comment' || n.type == 'reply',
                                        );
                                      });
                                    }
                                    return;
                                  }

                                  if (n.payload == 'friends' ||
                                      n.payload.startsWith('friend:') ||
                                      n.type == 'friend_request') {
                                    setState(() {
                                      _visitedTabs.add(2);
                                      _currentIndex = 2;
                                    });
                                    WidgetsBinding.instance.addPostFrameCallback((_) {
                                      _friendsKey.currentState?.loadFriends();
                                    });
                                    return;
                                  }

                                  if (n.payload.startsWith('wall:')) {
                                    final uid = n.payload.substring(5);
                                    if (uid.isNotEmpty && mounted) {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => Scaffold(
                                            appBar: AppBar(
                                              title: EmojiText(
                                                n.title.contains('•')
                                                    ? n.title.split('•').last.trim()
                                                    : AppLocale.tr('Профиль', 'Profile'),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            body: ProfileTab(
                                              sessionCookie: widget.sessionCookie,
                                              userId: uid,
                                            ),
                                          ),
                                        ),
                                      );
                                      return;
                                    }
                                  }

                                  if (n.payload == 'wall' ||
                                      n.payload == 'profile' ||
                                      n.type == 'wall') {
                                    setState(() {
                                      _visitedTabs.add(5);
                                      _currentIndex = 5;
                                    });
                                    WidgetsBinding.instance.addPostFrameCallback((_) {
                                      _profileKey.currentState?.loadProfile();
                                    });
                                    return;
                                  }

                                  final targetTab = n.type == 'message' ? 1 : 0;
                                  setState(() {
                                    _visitedTabs.add(targetTab);
                                    _currentIndex = targetTab;
                                  });
                                  if (targetTab == 1) {
                                    _messagesKey.currentState?.loadConversations();
                                  }
                                },
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future _fetchUnreadCount() async {
    try {
      final res = await ApiClient.get(
        '$baseUrl/pages/api/unread_count.php',
        widget.sessionCookie,
        expectJson: true,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (mounted) {
          setState(() {
            _unreadMessages = int.tryParse(data['count']?.toString() ?? '0') ?? 0;
          });
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = AppSettingsController.instance;
    final titles = [
      s.tr('Новости', 'News'),
      s.tr('Сообщения', 'Messages'),
      s.tr('Друзья', 'Friends'),
      s.tr('Сообщества', 'Groups'),
      s.tr('Аудиозаписи', 'Audio'),
      s.tr('Моя страница', 'My Profile'),
    ];

    return Scaffold(
      appBar: AppBar(
        title: EmojiText(titles[_currentIndex], maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          ValueListenableBuilder<List<AppNotificationItem>>(
            valueListenable: NotificationService.instance.inboxNotifier,
            builder: (context, items, _) {
              final hasUnread = items.any((n) => !n.isRead);
              return IconButton(
                tooltip: s.tr('Уведомления', 'Notifications'),
                onPressed: _openNotificationsSheet,
                icon: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(hasUnread ? Icons.notifications_active : Icons.notifications_none),
                    if (hasUnread)
                      const Positioned(
                        right: -1,
                        top: -1,
                        child: SizedBox(
                          width: 9,
                          height: 9,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: s.tr('Настройки и внешний вид', 'Settings & appearance'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SettingsScreen(sessionCookie: widget.sessionCookie),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: s.tr('Поиск', 'Search'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SearchScreen(sessionCookie: widget.sessionCookie),
              ),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          _visitedTabs.contains(0)
              ? NewsfeedTab(key: _feedKey, sessionCookie: widget.sessionCookie)
              : const SizedBox.shrink(),
          _visitedTabs.contains(1)
              ? MessagesTab(
                  key: _messagesKey,
                  sessionCookie: widget.sessionCookie,
                  onReadUpdated: _fetchUnreadCount,
                )
              : const SizedBox.shrink(),
          _visitedTabs.contains(2)
              ? FriendsTab(key: _friendsKey, sessionCookie: widget.sessionCookie)
              : const SizedBox.shrink(),
          _visitedTabs.contains(3)
              ? GroupsTab(sessionCookie: widget.sessionCookie)
              : const SizedBox.shrink(),
          _visitedTabs.contains(4)
              ? AudioTab(sessionCookie: widget.sessionCookie)
              : const SizedBox.shrink(),
          _visitedTabs.contains(5)
              ? ProfileTab(
                  key: _profileKey,
                  sessionCookie: widget.sessionCookie,
                  onLogout: widget.onLogout,
                )
              : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _AudioMiniPlayer(),
          BottomNavigationBar(
            currentIndex: _currentIndex,
            type: BottomNavigationBarType.fixed,
            selectedFontSize: 11,
            unselectedFontSize: 10,
            onTap: (index) {
              setState(() {
                _visitedTabs.add(index);
                _currentIndex = index;
              });
              _fetchUnreadCount();
              if (index == 1) {
                _messagesKey.currentState?.loadConversations();
              }
            },
            items: [
              BottomNavigationBarItem(
                icon: const Icon(Icons.newspaper),
                label: s.tr('Лента', 'Feed'),
              ),
              BottomNavigationBarItem(
                icon: Badge(
                  isLabelVisible: _unreadMessages > 0,
                  label: Text('$_unreadMessages'),
                  child: const Icon(Icons.message),
                ),
                label: s.tr('Чаты', 'Chats'),
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.people),
                label: s.tr('Друзья', 'Friends'),
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.groups),
                label: s.tr('Группы', 'Groups'),
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.music_note),
                label: s.tr('Музыка', 'Music'),
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.person),
                label: s.tr('Профиль', 'Profile'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}