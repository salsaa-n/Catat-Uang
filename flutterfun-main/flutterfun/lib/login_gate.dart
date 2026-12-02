import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' show getDatabasesPath;

import 'data/app_database.dart';
import 'security/password_hash.dart';

typedef AppHomeBuilder = Widget Function(
  bool loginEnabled,
  ValueChanged<bool> onLoginSettingChanged,
  VoidCallback? onLockNow,
  VoidCallback onLogout,
  Future<void> Function() onDeleteAccount,
);

class LoginGate extends StatefulWidget {
  const LoginGate({super.key, required this.homeBuilder});

  final AppHomeBuilder homeBuilder;

  @override
  State<LoginGate> createState() => _LoginGateState();
}

class _LoginGateState extends State<LoginGate> with WidgetsBindingObserver {
  static const _storage = FlutterSecureStorage();
  static const _key = 'catatuang_app_password_hash';

  Map<String, Object?>? _account;
  String? _passwordRecord;
  bool _loading = true;
  bool _locked = false;
  bool _registration = false;
  String? _startupError;
  DateTime? _pausedAt;

  bool get _loginEnabled => _passwordRecord != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSetting();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _loadSetting() async {
    try {
      final account = await AppDatabase.instance.getAccount();
      final record = await _storage.read(key: _key);
      if (account == null && record != null) {
        await _storage.delete(key: _key);
      }
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted) return;
      setState(() {
        _account = account;
        _registration = account == null;
        _passwordRecord = account == null ? null : record;
        _locked = account != null && record != null;
        _startupError = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _startupError = 'Data aplikasi tidak dapat dibuka: $error';
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final pausedAt = _pausedAt;
      _pausedAt = null;
      if (_loginEnabled &&
          !_locked &&
          pausedAt != null &&
          DateTime.now().difference(pausedAt) >= const Duration(minutes: 1) &&
          mounted) {
        setState(() => _locked = true);
      }
    } else if (_loginEnabled && !_locked) {
      _pausedAt ??= DateTime.now();
    }
  }

  Future<void> _changeLoginSetting(bool enabled) async {
    if (enabled) {
      final account = _account;
      if (account == null) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => _PinConfirmationDialog(
          pinRecord: account['pin_record'] as String,
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        final record = account['pin_record'] as String;
        await _storage.write(key: _key, value: record);
        if (!mounted) return;
        setState(() {
          _passwordRecord = record;
          _locked = false;
        });
        _message('Login aktif. Password akan diminta saat aplikasi dibuka.');
      } catch (_) {
        _message('Password tidak dapat disimpan dengan aman.');
      }
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Nonaktifkan login?'),
        content: const Text('Aplikasi akan langsung terbuka tanpa password.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Nonaktifkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _storage.delete(key: _key);
      if (!mounted) return;
      setState(() {
        _passwordRecord = null;
        _locked = false;
      });
      _message('Login dinonaktifkan.');
    } catch (_) {
      _message('Pengaturan login tidak dapat diubah.');
    }
  }

  Future<bool> _tryUnlock(String password) async {
    final record = _account?['pin_record'] as String?;
    if (!_loginEnabled || record == null) return false;
    final valid = await PasswordHash.verify(password, record);
    if (!mounted) return false;
    if (valid) {
      setState(() {
        _locked = false;
        _pausedAt = null;
      });
    }
    return valid;
  }

  void _lockNow() {
    if (mounted) setState(() => _locked = true);
  }

  void _logout() {
    if (_loginEnabled) {
      _lockNow();
    } else {
      _message('Login tidak aktif. Aplikasi tetap berada di beranda.');
    }
  }

  Future<void> _deleteAccount() async {
    try {
      await AppDatabase.instance.clearAccountData();
    } catch (error) {
      _message('Akun tidak dapat dihapus: $error');
      return;
    }

    String? warning;
    try {
      await _storage.delete(key: _key);
    } catch (error) {
      warning = 'Status login aman tidak dapat dihapus: $error';
    }
    if (!mounted) return;
    setState(() {
      _account = null;
      _passwordRecord = null;
      _locked = false;
      _registration = true;
    });
    try {
      final receipts = Directory(
        p.join(await getDatabasesPath(), 'receipts'),
      );
      if (await receipts.exists()) await receipts.delete(recursive: true);
    } catch (error) {
      warning = 'Akun dihapus, tetapi foto struk tidak seluruhnya terhapus: $error';
    }
    if (warning != null) _message(warning);
  }

  Future<void> _register(Map<String, Object?> profile) async {
    final pin = profile.remove('pin');
    if (pin is! String) throw StateError('PIN pendaftaran tidak valid.');
    final pinRecord = await PasswordHash.create(pin);
    await AppDatabase.instance.createAccount({
      ...profile,
      'nickname': profile['full_name'],
      'pin_record': pinRecord,
    });
    if (!mounted) return;
    final account = await AppDatabase.instance.getAccount();
    if (!mounted) return;
    setState(() {
      _account = account;
      _registration = false;
      _loading = false;
    });
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const _SplashScreen();
    }
    if (_startupError != null) {
      return _StartupError(message: _startupError!, onRetry: _loadSetting);
    }
    if (_registration) {
      return _RegistrationPage(onRegister: _register);
    }
    if (_locked && _loginEnabled) {
      return _PinLoginPage(onSubmit: _tryUnlock);
    }
    return widget.homeBuilder(
      _loginEnabled,
      _changeLoginSetting,
      _loginEnabled ? _lockNow : null,
      _logout,
      _deleteAccount,
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: Color(0xFFBADDFC),
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _WalletLogo(size: 100),
          SizedBox(height: 18),
          Text(
            'CatatUang',
            style: TextStyle(
              color: Color(0xFF45A7DF),
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}

class _StartupError extends StatelessWidget {
  const _StartupError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
          ],
        ),
      ),
    ),
  );
}

class _PinConfirmationDialog extends StatefulWidget {
  const _PinConfirmationDialog({required this.pinRecord});

  final String pinRecord;

  @override
  State<_PinConfirmationDialog> createState() => _PinConfirmationDialogState();
}

class _PinConfirmationDialogState extends State<_PinConfirmationDialog> {
  final _pin = TextEditingController();
  bool _checking = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_pin.text.length != 6) {
      setState(() => _error = 'PIN harus terdiri dari 6 digit.');
      return;
    }
    setState(() => _checking = true);
    final valid = await PasswordHash.verify(_pin.text, widget.pinRecord);
    if (!mounted) return;
    if (valid) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _checking = false;
        _error = 'PIN salah. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Konfirmasi PIN'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Align(child: Text('Masukkan PIN untuk mengaktifkan login.')),
          const SizedBox(height: 16),
          TextField(
            controller: _pin,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _confirm(),
            decoration: const InputDecoration(
              labelText: 'PIN 6 digit',
              border: OutlineInputBorder(),
              counterText: '',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _checking ? null : () => Navigator.pop(context, false),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: _checking ? null : _confirm,
        child: const Text('Konfirmasi'),
      ),
    ],
  );
}

class _PinLoginPage extends StatefulWidget {
  const _PinLoginPage({required this.onSubmit});
  final Future<bool> Function(String) onSubmit;

  @override
  State<_PinLoginPage> createState() => _PinLoginPageState();
}

class _PinLoginPageState extends State<_PinLoginPage> {
  final _controller = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_controller.text.length != 6) {
      setState(() => _error = 'PIN harus terdiri dari 6 digit.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final valid = await widget.onSubmit(_controller.text);
    if (!mounted) return;
    if (!valid) {
      setState(() {
        _submitting = false;
        _controller.clear();
        _error = 'PIN salah. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: _WalletLogo(size: 88)),
                const SizedBox(height: 18),
                Text(
                  'CatatUang',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: const Color(0xFF45A7DF),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Masuk dengan PIN 6 digit Anda',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                _PinBoxes(controller: _controller, autofocus: true),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _submitting ? null : _login,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF45A7DF),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(_submitting ? 'Memeriksa…' : 'Masuk'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _RegistrationPage extends StatefulWidget {
  const _RegistrationPage({required this.onRegister});

  final Future<void> Function(Map<String, Object?>) onRegister;

  @override
  State<_RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<_RegistrationPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _pin = TextEditingController();
  final _confirmation = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _pin.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.onRegister({
        'full_name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'pin': _pin.text,
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Akun tidak dapat disimpan: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: _WalletLogo(size: 82)),
                  const SizedBox(height: 16),
                  Text(
                    'Buat Akun CatatUang',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Data Anda tersimpan di perangkat ini.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nama lengkap',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Nama lengkap wajib diisi.'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Nomor HP',
                      helperText: 'Hanya disimpan sebagai data profil.',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Nomor HP wajib diisi.'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _pin,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'PIN 6 digit',
                      counterText: '',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => (value?.length ?? 0) == 6
                        ? null
                        : 'PIN harus terdiri dari 6 digit.',
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _confirmation,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Konfirmasi PIN',
                      counterText: '',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => value == _pin.text
                        ? null
                        : 'Konfirmasi PIN tidak sama.',
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _submitting ? null : _register,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF45A7DF),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(_submitting ? 'Menyimpan…' : 'Daftar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _PinBoxes extends StatelessWidget {
  const _PinBoxes({required this.controller, this.autofocus = false});

  final TextEditingController controller;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'PIN enam digit',
    child: SizedBox(
      height: 54,
      child: Stack(
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: 0.015,
              child: TextField(
                controller: controller,
                autofocus: autofocus,
                obscureText: true,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  counterText: '',
                  border: InputBorder.none,
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: controller,
                builder: (context, _) => Row(
                  children: List.generate(
                    6,
                    (index) => Expanded(
                      child: Container(
                        height: 48,
                        margin: EdgeInsets.only(right: index == 5 ? 0 : 8),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: const Color(0xFF45A7DF),
                            width: 1.5,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          index < controller.text.length ? '•' : '',
                          style: const TextStyle(fontSize: 24, height: 1),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _WalletLogo extends StatelessWidget {
  const _WalletLogo({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: const Color(0xFF45A7DF),
      borderRadius: BorderRadius.circular(size * .2),
    ),
    child: Icon(
      Icons.account_balance_wallet_outlined,
      color: Colors.white,
      size: size * .5,
    ),
  );
}
