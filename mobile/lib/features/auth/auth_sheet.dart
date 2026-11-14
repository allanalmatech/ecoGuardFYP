import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/tactile.dart';
import '../../providers.dart';

/// What the sheet is doing right now. One sheet covers the whole account
/// journey so the person never loses their place.
enum AuthStep { signIn, register, verify, forgot, reset }

/// The single sign-in for everyone: reporters, officers and administrators.
/// It is a sheet, not a gate: it only appears when the person asks for it.
/// Returns true when the person ends up signed in.
Future<bool> showAuthSheet(BuildContext context, {bool startWithRegister = false, AuthStep? step}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Eco.paper,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Eco.rLarge))),
    builder: (_) => _AuthSheet(initial: step ?? (startWithRegister ? AuthStep.register : AuthStep.signIn)),
  );
  return result ?? false;
}

class _AuthSheet extends ConsumerStatefulWidget {
  const _AuthSheet({required this.initial});

  final AuthStep initial;

  @override
  ConsumerState<_AuthSheet> createState() => _AuthSheetState();
}

class _AuthSheetState extends ConsumerState<_AuthSheet> {
  late AuthStep _step = widget.initial;
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  String? _sentTo;
  String? _devCode;

  @override
  void initState() {
    super.initState();
    // Opened straight on the code step (from Settings): send the code now.
    if (_step == AuthStep.verify) WidgetsBinding.instance.addPostFrameCallback((_) => _sendVerifyCode());
  }

  @override
  void dispose() {
    _name.dispose();
    _identifier.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  void _go(AuthStep step) => setState(() {
        _step = step;
        _error = null;
        _code.clear();
      });

  /// Runs [work] with the busy flag and shows any failure in the sheet.
  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) setState(() => _error = failureText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendVerifyCode() => _run(() async {
        final sent = await ref.read(sessionProvider).requestCode();
        if (!mounted) return;
        setState(() {
          _sentTo = sent.sentTo;
          _devCode = sent.devCode;
        });
      });

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final session = ref.read(sessionProvider);
    switch (_step) {
      case AuthStep.signIn:
      case AuthStep.register:
        await _run(() async {
          final claimed = _step == AuthStep.register
              ? await session.register(_name.text, _identifier.text, _password.text, ref.read(settingsProvider).language)
              : await session.signIn(_identifier.text, _password.text);
          if (!mounted) return;
          if (claimed > 0) showNote(context, context.t('auth_claimed', {'n': claimed}));
          final user = session.user;
          // Residents are asked to confirm their number once; they can skip it.
          if (user != null && !user.isStaff && !user.contactVerified) {
            _go(AuthStep.verify);
            await _sendVerifyCode();
          } else {
            Navigator.of(context).pop(true);
          }
        });
      case AuthStep.verify:
        await _run(() async {
          final claimed = await session.confirmCode(_code.text);
          if (!mounted) return;
          showNote(context, claimed > 0 ? context.t('auth_claimed', {'n': claimed}) : context.t('verify_done'));
          Navigator.of(context).pop(true);
        });
      case AuthStep.forgot:
        await _run(() async {
          final devCode = await session.forgotPassword(_identifier.text);
          if (!mounted) return;
          _password.clear();
          _go(AuthStep.reset);
          setState(() => _devCode = devCode);
        });
      case AuthStep.reset:
        await _run(() async {
          await session.resetPassword(_identifier.text, _code.text, _password.text);
          await session.signIn(_identifier.text, _password.text);
          if (!mounted) return;
          showNote(context, context.t('reset_done'));
          Navigator.of(context).pop(true);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final (String title, String body, String action) = switch (_step) {
      AuthStep.signIn => (t('auth_signin_title'), t('auth_signin_body'), t('auth_signin_action')),
      AuthStep.register => (t('auth_create_title'), t('auth_create_body'), t('auth_create_action')),
      AuthStep.verify => (t('verify_title'), _sentTo == null ? t('verify_sending') : t('verify_body', {'to': _sentTo}), t('verify_action')),
      AuthStep.forgot => (t('forgot_title'), t('forgot_body'), t('forgot_action')),
      AuthStep.reset => (t('reset_title'), t('reset_body'), t('reset_action')),
    };
    final showIdentifier = _step == AuthStep.signIn || _step == AuthStep.register || _step == AuthStep.forgot;
    final showPassword = _step == AuthStep.signIn || _step == AuthStep.register || _step == AuthStep.reset;
    final showCode = _step == AuthStep.verify || _step == AuthStep.reset;
    final newPassword = _step == AuthStep.register || _step == AuthStep.reset;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: Eco.lineStrong, borderRadius: BorderRadius.circular(3)))),
            const SizedBox(height: 16),
            Text(title, style: EcoText.title),
            const SizedBox(height: 6),
            Text(body, style: EcoText.soft),
            const SizedBox(height: 18),
            if (_error != null) ...[
              Semantics(
                liveRegion: true,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Eco.lateriteSoft, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    const Icon(Icons.error_rounded, color: Eco.lateriteEdge),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_error!, style: EcoText.soft.copyWith(color: Eco.lateriteEdge, fontWeight: FontWeight.w700))),
                  ]),
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (_step == AuthStep.register) ...[
              TextFormField(
                controller: _name,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                decoration: InputDecoration(labelText: t('auth_name'), prefixIcon: const Icon(Icons.person_rounded)),
                validator: (v) => (v ?? '').trim().length < 2 ? t('auth_name_error') : null,
              ),
              const SizedBox(height: 14),
            ],
            if (showIdentifier) ...[
              TextFormField(
                controller: _identifier,
                textInputAction: TextInputAction.next,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.username],
                decoration: InputDecoration(labelText: t('auth_identifier'), helperText: t('auth_identifier_hint'), prefixIcon: const Icon(Icons.phone_android_rounded)),
                validator: (v) => parseContact(v ?? '') == null ? t('contact_error') : null,
              ),
              const SizedBox(height: 14),
            ],
            if (showCode) ...[
              TextFormField(
                controller: _code,
                keyboardType: TextInputType.number,
                textInputAction: showPassword ? TextInputAction.next : TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                style: EcoText.title.copyWith(letterSpacing: 8),
                decoration: InputDecoration(
                  labelText: t('verify_code'),
                  // Shown only by a development server that has no SMS provider.
                  helperText: _devCode == null ? null : t('verify_dev_code', {'code': _devCode}),
                  prefixIcon: const Icon(Icons.pin_rounded),
                ),
                validator: (v) => (v ?? '').length < 6 ? t('verify_code_error') : null,
              ),
              const SizedBox(height: 14),
            ],
            if (showPassword) ...[
              TextFormField(
                controller: _password,
                obscureText: !_showPassword,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                autofillHints: [newPassword ? AutofillHints.newPassword : AutofillHints.password],
                decoration: InputDecoration(
                  labelText: t(_step == AuthStep.reset ? 'reset_new_password' : 'auth_password'),
                  helperText: newPassword ? t('auth_password_hint') : null,
                  prefixIcon: const Icon(Icons.lock_rounded),
                  suffixIcon: IconButton(
                    tooltip: t(_showPassword ? 'auth_hide_password' : 'auth_show_password'),
                    icon: Icon(_showPassword ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                    onPressed: () => setState(() => _showPassword = !_showPassword),
                  ),
                ),
                validator: (v) => (v ?? '').length < 6 ? t('auth_password_error') : null,
              ),
              const SizedBox(height: 6),
            ],
            const SizedBox(height: 14),
            TactileButton(label: action, busy: _busy, onPressed: _submit),
            const SizedBox(height: 6),
            Center(
              child: Wrap(alignment: WrapAlignment.center, children: [
                if (_step == AuthStep.signIn) ...[
                  _link(t('auth_need_account'), () => _go(AuthStep.register)),
                  _link(t('forgot_link'), () => _go(AuthStep.forgot)),
                ],
                if (_step == AuthStep.register) _link(t('auth_have_account'), () => _go(AuthStep.signIn)),
                if (_step == AuthStep.forgot || _step == AuthStep.reset) _link(t('auth_back_to_signin'), () => _go(AuthStep.signIn)),
                if (_step == AuthStep.verify) ...[
                  _link(t('verify_resend'), _sendVerifyCode),
                  // Already signed in at this point, so closing counts as success.
                  _link(t('verify_later'), () => Navigator.of(context).pop(true)),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _link(String label, VoidCallback onTap) => TextButton(
        style: TextButton.styleFrom(foregroundColor: Eco.green, minimumSize: const Size(48, 48)),
        onPressed: _busy ? null : onTap,
        child: Text(label, style: EcoText.label.copyWith(color: Eco.green)),
      );
}

/// Recognises a phone number or an e-mail address. Returns
/// (phone, null), (null, email) or null when it is neither.
({String? phone, String? email})? parseContact(String raw) {
  final text = raw.trim();
  if (RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)) return (phone: null, email: text.toLowerCase());
  final digits = text.replaceAll(RegExp(r'[\s\-()]'), '');
  if (RegExp(r'^\+?\d{9,15}$').hasMatch(digits)) return (phone: digits, email: null);
  return null;
}
