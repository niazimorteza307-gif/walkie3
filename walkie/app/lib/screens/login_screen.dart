import 'package:flutter/material.dart';
import '../store.dart';
import '../strings.dart';
import '../widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _register = false, _busy = false, _hide = true;

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      final u = _user.text.trim();
      if (_register) {
        await Accounts.register(u, _pass.text);
      } else {
        await Accounts.login(u, _pass.text);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: IconButton(
                      icon: const Icon(Icons.settings),
                      onPressed: () => showSettingsSheet(context, allowLogout: false),
                    ),
                  ),
                  Container(
                    width: 96,
                    height: 96,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: cs.primaryContainer),
                    child: Icon(Icons.settings_input_antenna, size: 52, color: cs.onPrimaryContainer),
                  ),
                  const SizedBox(height: 16),
                  Text(tr('app'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 24),
                  const DateBadge(),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _user,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: tr('username'), prefixIcon: const Icon(Icons.person)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pass,
                    obscureText: _hide,
                    textDirection: TextDirection.ltr,
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: tr('password'),
                      prefixIcon: const Icon(Icons.lock),
                      suffixIcon: IconButton(
                        icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setState(() => _hide = !_hide),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_register ? tr('register') : tr('login')),
                  ),
                  Text(tr('local_note'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall),
                  TextButton(
                    onPressed: () => setState(() => _register = !_register),
                    child: Text(_register ? tr('have_account') : tr('no_account')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
