import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app.dart';
import '../data/models.dart';
import '../state/app_state.dart';

/// Pick a user, type the PIN on the keypad (or a hardware keyboard).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  AppUser? _selected;
  String _pin = '';
  String? _error;
  bool _busy = false;
  int _fails = 0;
  DateTime? _lockedUntil;
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  bool get _locked => _lockedUntil != null && DateTime.now().isBefore(_lockedUntil!);

  void _digit(String d) {
    if (_busy || _locked || _pin.length >= 6) return;
    setState(() {
      _pin += d;
      _error = null;
    });
  }

  void _back() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _submit() async {
    final u = _selected;
    if (u == null || _pin.length < 4 || _busy || _locked) return;
    setState(() => _busy = true);
    final ok = await context.read<AppState>().login(u, _pin);
    if (!mounted || ok) return;
    _fails++;
    setState(() {
      _busy = false;
      _pin = '';
      _error = 'PIN salah';
      if (_fails >= 5) {
        _fails = 0;
        _lockedUntil = DateTime.now().add(const Duration(seconds: 30));
        _error = 'Terlalu banyak percobaan. Tunggu 30 detik.';
        _ticker?.cancel();
        _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
          if (!_locked) {
            t.cancel();
            if (mounted) setState(() => _error = null);
          }
        });
      }
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final ch = e.character;
    if (ch != null && RegExp(r'^\d$').hasMatch(ch)) {
      _digit(ch);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.backspace) {
      _back();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) {
      _submit();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final users = st.users.where((u) => u.active).toList();
    _selected ??= users.isNotEmpty ? users.first : null;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 56,
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: brandGreen, borderRadius: BorderRadius.circular(16)),
                        child: const Text('KL',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 20)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(st.outlet?.name ?? 'KasirLokal',
                        textAlign: TextAlign.center, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 24),
                    Text('Masuk sebagai', style: t.labelLarge?.copyWith(color: Colors.black54)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final u in users)
                          ChoiceChip(
                            label: Text('${u.name} · ${u.role.label}'),
                            selected: _selected?.id == u.id,
                            onSelected: (_) => setState(() {
                              _selected = u;
                              _pin = '';
                              _error = null;
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _PinDots(length: _pin.length),
                    SizedBox(
                      height: 32,
                      child: Center(
                        child: Text(_error ?? '', style: const TextStyle(color: warnColor, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    _PinPad(
                      onDigit: _digit,
                      onBack: _back,
                      onOk: _pin.length >= 4 && !_busy && !_locked ? _submit : null,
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
}

class _PinDots extends StatelessWidget {
  const _PinDots({required this.length});
  final int length;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$length angka PIN dimasukkan',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < 6; i++)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 6),
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < length ? brandGreen : Colors.transparent,
                border: Border.all(color: i < length ? brandGreen : Colors.black26, width: 2),
              ),
            ),
        ],
      ),
    );
  }
}

class _PinPad extends StatelessWidget {
  const _PinPad({required this.onDigit, required this.onBack, required this.onOk});
  final ValueChanged<String> onDigit;
  final VoidCallback onBack;
  final VoidCallback? onOk;

  @override
  Widget build(BuildContext context) {
    Widget key(Widget child, VoidCallback? onTap, {String? label, bool primary = false}) {
      final style = primary
          ? FilledButton.styleFrom(minimumSize: const Size.fromHeight(64))
          : FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(64),
              backgroundColor: Colors.white,
              foregroundColor: inkColor,
              side: const BorderSide(color: lineColor),
            );
      return Padding(
        padding: const EdgeInsets.all(6),
        child: Semantics(
          label: label,
          button: true,
          child: FilledButton(onPressed: onTap, style: style, child: child),
        ),
      );
    }

    Widget digit(String d) => key(Text(d, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        () => onDigit(d));

    return Column(children: [
      for (final row in const [
        ['1', '2', '3'],
        ['4', '5', '6'],
        ['7', '8', '9'],
      ])
        Row(children: [for (final d in row) Expanded(child: digit(d))]),
      Row(children: [
        Expanded(child: key(const Icon(Icons.backspace_outlined), onBack, label: 'Hapus')),
        Expanded(child: digit('0')),
        Expanded(child: key(const Icon(Icons.check), onOk, label: 'Masuk', primary: true)),
      ]),
    ]);
  }
}
