import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_config.dart';
import 'feed_tab.dart';

class EditProfileScreen extends StatefulWidget {
  final String sessionCookie;
  const EditProfileScreen({super.key, required this.sessionCookie});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  bool _isLoading = true;
  bool _isSaving = false;
  bool _hasChanges = false;
  bool _canDeleteAvatar = false;
  String _currentAvatarUrl = '';
  File? _newAvatarFile;

  final _usernameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _birthDateCtrl = TextEditingController();
  final _hometownCtrl = TextEditingController();

  String _political = '';
  String _army = '';
  String _religion = '';
  String _marital = '';
  String _hierarchy = '';

  final _politicalOptions = ['', 'Либеральные', 'Консервативные', 'Социалистические', 'Анархистские', 'Другие'];
  final _armyOptions = ['', 'Служил', 'Не мужик', 'Табуретка'];
  final _religionOptions = ['', 'Православие', 'Католицизм', 'Протестантизм', 'Ислам', 'Иудаизм', 'Буддизм', 'Атеизм', 'Другое'];
  final _maritalOptions = ['', 'Не женат/Не замужем', 'Встречаюсь', 'Познакомикс', 'Женат/Замужем', 'В разводе', 'Инцел'];
  final _hierarchyOptions = ['', 'Омежка', 'Дельта', 'Гамма', 'Бетка', 'Альфач', 'Сигма'];

  @override
  void initState() {
    super.initState();
    _loadCurrentValues();
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _birthDateCtrl.dispose();
    _hometownCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentValues() async {
    try {
      final res = await ApiClient.get('$baseUrl/pages/profile/edit.php', widget.sessionCookie);
      if (res.statusCode == 200) {
        final doc = html_parser.parse(res.body);
        _currentAvatarUrl = fixUrl(doc.querySelector('.avatar-preview')?.attributes['src']);
        _canDeleteAvatar = doc.querySelector('button[name="delete_avatar"]') != null;
        _usernameCtrl.text = doc.querySelector('#username')?.attributes['value']?.trim() ?? '';
        _emailCtrl.text = doc.querySelector('#email')?.attributes['value']?.trim() ?? '';
        _birthDateCtrl.text = doc.querySelector('#birth_date')?.attributes['value']?.trim() ?? '';
        _hometownCtrl.text = doc.querySelector('#hometown')?.attributes['value']?.trim() ?? '';

        String getSelected(String selectId, List<String> allowed) {
          final sel = doc.querySelector('#$selectId option[selected]');
          final val = sel?.attributes['value']?.trim() ?? '';
          return allowed.contains(val) ? val : '';
        }

        _political = getSelected('political_views', _politicalOptions);
        _army = getSelected('army_attitude', _armyOptions);
        _religion = getSelected('religion', _religionOptions);
        _marital = getSelected('marital_status', _maritalOptions);
        _hierarchy = getSelected('hierarchy_position', _hierarchyOptions);
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _pickAvatar() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked != null) {
      setState(() => _newAvatarFile = File(picked.path));
    }
  }

  Future<void> _deleteAvatar() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocale.tr('Удалить аватар', 'Delete avatar')),
        content: Text(AppLocale.tr(
          'Сбросить текущий аватар на стандартный?',
          'Reset current avatar to default?',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLocale.tr('Отмена', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLocale.tr('Удалить', 'Delete'), style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _isSaving = true);
    try {
      final res = await ApiClient.post(
        '$baseUrl/pages/profile/edit.php',
        widget.sessionCookie,
        body: {'delete_avatar': '1'},
      );
      if (res.statusCode == 200 || res.statusCode == 302) {
        _hasChanges = true;
        _newAvatarFile = null;
        await _loadCurrentValues();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocale.tr('Аватар удалён', 'Avatar deleted'))),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Ошибка: $e', 'Error: $e'))),
        );
      }
    }
    if (mounted) setState(() => _isSaving = false);
  }

  Future<void> _saveProfile() async {
    setState(() => _isSaving = true);
    try {
      final res = await ApiClient.multipartPost(
        '$baseUrl/pages/profile/edit.php',
        widget.sessionCookie,
        fields: {
          'username': _usernameCtrl.text.trim(),
          'email': _emailCtrl.text.trim(),
          'birth_date': _birthDateCtrl.text.trim(),
          'hometown': _hometownCtrl.text.trim(),
          'political_views': _political,
          'army_attitude': _army,
          'religion': _religion,
          'marital_status': _marital,
          'hierarchy_position': _hierarchy,
        },
        files: [
          if (_newAvatarFile != null) MapEntry('avatar', _newAvatarFile!.path),
        ],
      );

      if (res.statusCode == 200 || res.statusCode == 302) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocale.tr('Профиль сохранён!', 'Profile saved!'))),
          );
          Navigator.pop(context, true);
        }
        return;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Ошибка: $e', 'Error: $e'))),
        );
      }
    }
    if (mounted) setState(() => _isSaving = false);
  }

  Future<void> _deleteAccount() async {
    final prefs = await SharedPreferences.getInstance();
    final savedEmail = (prefs.getString('saved_email') ?? '').trim();
    final email = savedEmail.isNotEmpty ? savedEmail : _emailCtrl.text.trim();
    final savedPass = prefs.getString('saved_password') ?? '';

    if (!mounted) return;
    final passCtrl = TextEditingController(text: savedPass);
    final emailCtrl = TextEditingController(text: email);
    bool obscure = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(AppLocale.tr('Удалить аккаунт?', 'Delete account?')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppLocale.tr(
                  'Действие необратимо. Введите пароль для подтверждения:',
                  'This action cannot be undone. Enter your password to confirm:',
                ),
              ),
              if (email.isEmpty) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: AppLocale.tr('Email или логин', 'Email or login'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: passCtrl,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: AppLocale.tr('Пароль', 'Password'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: IconButton(
                    icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setDlgState(() => obscure = !obscure),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(AppLocale.tr('Отмена', 'Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                AppLocale.tr('Удалить навсегда', 'Delete forever'),
                style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );

    final loginEmail = emailCtrl.text.trim();
    final password = passCtrl.text;
    passCtrl.dispose();
    emailCtrl.dispose();

    if (confirmed != true) return;
    if (loginEmail.isEmpty || password.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocale.tr('Укажите email и пароль', 'Enter email and password'),
            ),
          ),
        );
      }
      return;
    }

    setState(() => _isSaving = true);
    try {
      final loginRes = await http.post(
        Uri.parse('$baseUrl/pages/api/v1/auth/login.php'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': loginEmail, 'password': password}),
      );

      final loginJson = jsonDecode(loginRes.body);
      final token = (loginJson['token'] ??
              loginJson['access_token'] ??
              loginJson['auth_token'] ??
              (loginJson['data'] is Map ? loginJson['data']['token'] : null))
          ?.toString();

      if (loginRes.statusCode != 200 || token == null || token.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                loginJson['error']?.toString() ??
                    AppLocale.tr('Неверный пароль или ошибка входа', 'Wrong password or login error'),
              ),
            ),
          );
        }
        if (mounted) setState(() => _isSaving = false);
        return;
      }

      final delRes = await http.post(
        Uri.parse('$baseUrl/pages/api/v1/profile/delete.php'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'password': password}),
      );

      final delJson = jsonDecode(delRes.body);
      if (delRes.statusCode == 200 && delJson['ok'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                delJson['message']?.toString() ??
                    AppLocale.tr('Аккаунт удалён', 'Account deleted'),
              ),
            ),
          );
          Navigator.pop(context, 'deleted');
        }
        return;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              delJson['error']?.toString() ??
                  AppLocale.tr('Не удалось удалить аккаунт', 'Failed to delete account'),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Ошибка: $e', 'Error: $e'))),
        );
      }
    }
    if (mounted) setState(() => _isSaving = false);
  }

  String _optionLabel(String raw) {
    if (raw.isEmpty) return AppLocale.tr('Не указано', 'Not specified');
    const enMap = {
      'Либеральные': 'Liberal',
      'Консервативные': 'Conservative',
      'Социалистические': 'Socialist',
      'Анархистские': 'Anarchist',
      'Другие': 'Other',
      'Служил': 'Served',
      'Не мужик': 'Not a real man',
      'Табуретка': 'Stool',
      'Православие': 'Orthodoxy',
      'Католицизм': 'Catholicism',
      'Протестантизм': 'Protestantism',
      'Ислам': 'Islam',
      'Иудаизм': 'Judaism',
      'Буддизм': 'Buddhism',
      'Атеизм': 'Atheism',
      'Другое': 'Other',
      'Не женат/Не замужем': 'Single',
      'Встречаюсь': 'In a relationship',
      'Познакомикс': 'Looking around',
      'Женат/Замужем': 'Married',
      'В разводе': 'Divorced',
      'Инцел': 'Incel',
      'Омежка': 'Omega',
      'Дельта': 'Delta',
      'Гамма': 'Gamma',
      'Бетка': 'Beta',
      'Альфач': 'Alpha',
      'Сигма': 'Sigma',
    };
    return AppLocale.tr(raw, enMap[raw] ?? raw);
  }

  Widget _buildDropdown(String label, String value, List<String> items, ValueChanged<String?> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        initialValue: value,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        items: items
            .map((e) => DropdownMenuItem(value: e, child: Text(_optionLabel(e))))
            .toList(),
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([AppLocale.langNotifier, AppLocale.brailleNotifier]),
      builder: (context, _) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) Navigator.pop(context, _hasChanges);
        },
        child: Scaffold(
          appBar: AppBar(title: Text(AppLocale.tr('Редактирование профиля', 'Edit profile'))),
          body: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Center(
                      child: GestureDetector(
                        onTap: _newAvatarFile == null
                            ? () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ImageViewerScreen(
                                      imageUrl: userAvatarUrl(_currentAvatarUrl),
                                      sessionCookie: widget.sessionCookie,
                                    ),
                                  ),
                                )
                            : null,
                        child: _newAvatarFile != null
                            ? CircleAvatar(
                                radius: 48,
                                backgroundImage: FileImage(_newAvatarFile!),
                              )
                            : UserAvatar(
                                rawUrl: _currentAvatarUrl,
                                sessionCookie: widget.sessionCookie,
                                radius: 48,
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _isSaving ? null : _pickAvatar,
                      icon: const Icon(Icons.photo),
                      label: Text(_newAvatarFile != null
                          ? AppLocale.tr('Фото выбрано', 'Photo selected')
                          : AppLocale.tr('Выбрать новый аватар', 'Choose new avatar')),
                    ),
                    if (_canDeleteAvatar && _newAvatarFile == null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          side: const BorderSide(color: Colors.red),
                        ),
                        onPressed: _isSaving ? null : _deleteAvatar,
                        icon: const Icon(Icons.delete_outline),
                        label: Text(AppLocale.tr('Удалить аватар', 'Delete avatar')),
                      ),
                    ],
                    const SizedBox(height: 14),
                    TextField(
                      controller: _usernameCtrl,
                      decoration: InputDecoration(
                        labelText: AppLocale.tr('Имя пользователя', 'Username'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _emailCtrl,
                      decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _birthDateCtrl,
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: AppLocale.tr('Дата рождения (ГГГГ-ММ-ДД)', 'Birth date (YYYY-MM-DD)'),
                        border: const OutlineInputBorder(),
                        suffixIcon: const Icon(Icons.calendar_today),
                      ),
                      onTap: () async {
                        final initial = DateTime.tryParse(_birthDateCtrl.text.trim()) ??
                            DateTime(2000, 1, 1);
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: initial,
                          firstDate: DateTime(1920),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          final mm = picked.month.toString().padLeft(2, '0');
                          final dd = picked.day.toString().padLeft(2, '0');
                          _birthDateCtrl.text = '${picked.year}-$mm-$dd';
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _hometownCtrl,
                      decoration: InputDecoration(
                        labelText: AppLocale.tr('Родной город', 'Hometown'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildDropdown(AppLocale.tr('Политические взгляды', 'Political views'), _political, _politicalOptions, (v) => setState(() => _political = v ?? '')),
                    _buildDropdown(AppLocale.tr('Отношение к армии', 'Military service'), _army, _armyOptions, (v) => setState(() => _army = v ?? '')),
                    _buildDropdown(AppLocale.tr('Религия', 'Religion'), _religion, _religionOptions, (v) => setState(() => _religion = v ?? '')),
                    _buildDropdown(AppLocale.tr('Семейное положение', 'Relationship status'), _marital, _maritalOptions, (v) => setState(() => _marital = v ?? '')),
                    _buildDropdown(AppLocale.tr('Иерархия', 'Hierarchy'), _hierarchy, _hierarchyOptions, (v) => setState(() => _hierarchy = v ?? '')),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isSaving ? null : _saveProfile,
                        child: _isSaving
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Theme.of(context).colorScheme.onPrimary,
                                ),
                              )
                            : Text(AppLocale.tr('Сохранить изменения', 'Save changes')),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 46,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          backgroundColor: Colors.red.withValues(alpha: 0.08),
                          side: BorderSide(color: Colors.red.withValues(alpha: 0.45)),
                        ),
                        onPressed: _isSaving ? null : _deleteAccount,
                        icon: const Icon(Icons.delete_forever_outlined, color: Colors.red),
                        label: Text(
                          AppLocale.tr('Удалить аккаунт', 'Delete account'),
                          style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}