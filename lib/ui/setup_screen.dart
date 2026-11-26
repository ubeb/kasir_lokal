import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app.dart';
import '../state/app_state.dart';

/// First run: shop name, owner account and PIN. No default password.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _form = GlobalKey<FormState>();
  final _shop = TextEditingController();
  final _owner = TextEditingController();
  final _pin = TextEditingController();
  final _pin2 = TextEditingController();
  bool _sample = true;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_shop, _owner, _pin, _pin2]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    await context.read<AppState>().completeSetup(
          shopName: _shop.text,
          ownerName: _owner.text,
          pin: _pin.text,
          sampleData: _sample,
        );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final pinFormatters = [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)];
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _Logo(),
                        const SizedBox(height: 16),
                        Text('Siapkan toko kamu', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text('Sekali atur. Semua data tersimpan di perangkat ini.',
                            style: t.bodyMedium?.copyWith(color: Colors.black54)),
                        const SizedBox(height: 24),
                        TextFormField(
                          controller: _shop,
                          decoration: const InputDecoration(labelText: 'Nama toko'),
                          textInputAction: TextInputAction.next,
                          validator: (v) => (v ?? '').trim().isEmpty ? 'Isi nama toko' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _owner,
                          decoration: const InputDecoration(labelText: 'Nama pemilik'),
                          textInputAction: TextInputAction.next,
                          validator: (v) => (v ?? '').trim().isEmpty ? 'Isi nama pemilik' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _pin,
                          decoration: const InputDecoration(labelText: 'PIN pemilik (4–6 angka)'),
                          keyboardType: TextInputType.number,
                          obscureText: true,
                          inputFormatters: pinFormatters,
                          validator: (v) => (v ?? '').length < 4 ? 'PIN minimal 4 angka' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _pin2,
                          decoration: const InputDecoration(labelText: 'Ulangi PIN'),
                          keyboardType: TextInputType.number,
                          obscureText: true,
                          inputFormatters: pinFormatters,
                          validator: (v) => v != _pin.text ? 'PIN tidak sama' : null,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        const SizedBox(height: 8),
                        CheckboxListTile(
                          value: _sample,
                          onChanged: (v) => setState(() => _sample = v ?? false),
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: const Text('Isi contoh produk (bisa dihapus nanti)'),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: Text(_busy ? 'Menyiapkan…' : 'Mulai pakai'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: brandGreen, borderRadius: BorderRadius.circular(12)),
        child: const Text('KL', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
      ),
      const SizedBox(width: 12),
      const Text('KasirLokal', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
    ]);
  }
}
