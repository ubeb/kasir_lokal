import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app.dart';
import '../core/format.dart';
import '../core/layout.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../state/app_state.dart';
import '../sync/cloud_sync.dart';
import 'widgets/common.dart';

class SetelanScreen extends StatelessWidget {
  const SetelanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ResponsiveGrid(minItemWidth: 360, maxColumns: 3, children: [
          const _ShopCard(),
          const _UsersCard(),
          if (st.isOwner) const _BackupCard(),
          if (st.isOwner) const _CloudCard(),
          const _DeviceCard(),
        ]),
      ],
    );
  }
}

// ------------------------------------------------------------------ toko

class _ShopCard extends StatelessWidget {
  const _ShopCard();

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final o = st.outlet!;
    return SectionCard(
      title: 'Toko',
      trailing: st.isOwner
          ? TextButton(
              onPressed: () => showAdaptiveSheet<void>(context, builder: (_) => const _ShopForm()),
              child: const Text('Ubah'),
            )
          : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(o.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        if (o.address.isNotEmpty) Text(o.address, style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 8),
        Text('Catatan struk: ${o.receiptFooter.isEmpty ? '-' : o.receiptFooter}',
            style: const TextStyle(color: Colors.black54)),
      ]),
    );
  }
}

class _ShopForm extends StatefulWidget {
  const _ShopForm();

  @override
  State<_ShopForm> createState() => _ShopFormState();
}

class _ShopFormState extends State<_ShopForm> {
  late final Outlet _o = context.read<AppState>().outlet!;
  late final _name = TextEditingController(text: _o.name);
  late final _address = TextEditingController(text: _o.address);
  late final _footer = TextEditingController(text: _o.receiptFooter);

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _footer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const SheetHeader('Data toko'),
        const SizedBox(height: 16),
        TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nama toko')),
        const SizedBox(height: 12),
        TextField(controller: _address, decoration: const InputDecoration(labelText: 'Alamat (tampil di struk)')),
        const SizedBox(height: 12),
        TextField(controller: _footer, decoration: const InputDecoration(labelText: 'Catatan bawah struk')),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () async {
            if (_name.text.trim().isEmpty) return;
            final ok = await runGuarded(
              context,
              () => context
                  .read<AppState>()
                  .updateOutlet(name: _name.text, address: _address.text, footer: _footer.text),
            );
            if (ok && context.mounted) Navigator.pop(context);
          },
          child: const Text('Simpan'),
        ),
      ]),
    );
  }
}

// ----------------------------------------------------------------- akun

class _UsersCard extends StatelessWidget {
  const _UsersCard();

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final me = st.user!;
    final list = st.isOwner ? st.users : st.users.where((u) => u.id == me.id).toList();
    return SectionCard(
      title: st.isOwner ? 'Akun pengguna' : 'Akun saya',
      padding: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final u in list)
          ListTile(
            leading: CircleAvatar(child: Text(u.name.isEmpty ? '?' : u.name[0].toUpperCase())),
            title: Text(u.id == me.id ? '${u.name} (saya)' : u.name),
            subtitle: Text(u.active ? u.role.label : '${u.role.label} · nonaktif'),
            trailing: st.isOwner && u.id != me.id
                ? Switch(
                    value: u.active,
                    onChanged: (v) => runGuarded(context, () => st.setUserActive(u, v)),
                  )
                : null,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () => showAdaptiveSheet<void>(context, builder: (_) => const _ChangePinForm()),
              icon: const Icon(Icons.lock_outline),
              label: const Text('Ganti PIN saya'),
            ),
            if (st.isOwner)
              FilledButton.icon(
                onPressed: () => showAdaptiveSheet<void>(context, builder: (_) => const _AddUserForm()),
                icon: const Icon(Icons.person_add_alt),
                label: const Text('Tambah pengguna'),
              ),
          ]),
        ),
      ]),
    );
  }
}

List<TextInputFormatter> get _pinFormat =>
    [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)];

class _AddUserForm extends StatefulWidget {
  const _AddUserForm();

  @override
  State<_AddUserForm> createState() => _AddUserFormState();
}

class _AddUserFormState extends State<_AddUserForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _pin = TextEditingController();
  Role _role = Role.kasir;

  @override
  void dispose() {
    _name.dispose();
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const SheetHeader('Tambah pengguna'),
          const SizedBox(height: 16),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nama'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Isi nama' : null,
          ),
          const SizedBox(height: 12),
          SegmentedButton<Role>(
            segments: [for (final r in Role.values) ButtonSegment(value: r, label: Text(r.label))],
            selected: {_role},
            onSelectionChanged: (s) => setState(() => _role = s.first),
          ),
          const SizedBox(height: 4),
          Text(
            _role == Role.kasir
                ? 'Kasir bisa jualan, catat kasbon, lihat stok. Tidak bisa lihat laporan atau ubah data.'
                : 'Pemilik bisa semua: laporan, stok, pengguna, backup.',
            style: const TextStyle(color: Colors.black54, fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _pin,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: _pinFormat,
            decoration: const InputDecoration(labelText: 'PIN (4–6 angka)'),
            validator: (v) => (v ?? '').length < 4 ? 'PIN minimal 4 angka' : null,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () async {
              if (!_form.currentState!.validate()) return;
              final ok = await runGuarded(
                context,
                () => context.read<AppState>().addUser(_name.text, _role, _pin.text),
                success: '${_name.text.trim()} ditambahkan',
              );
              if (ok && context.mounted) Navigator.pop(context);
            },
            child: const Text('Simpan'),
          ),
        ]),
      ),
    );
  }
}

class _ChangePinForm extends StatefulWidget {
  const _ChangePinForm();

  @override
  State<_ChangePinForm> createState() => _ChangePinFormState();
}

class _ChangePinFormState extends State<_ChangePinForm> {
  final _form = GlobalKey<FormState>();
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _new2 = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _new2.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration d(String l) => InputDecoration(labelText: l);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const SheetHeader('Ganti PIN'),
          const SizedBox(height: 16),
          TextFormField(
              controller: _old, obscureText: true, keyboardType: TextInputType.number,
              inputFormatters: _pinFormat, decoration: d('PIN lama')),
          const SizedBox(height: 12),
          TextFormField(
            controller: _new, obscureText: true, keyboardType: TextInputType.number,
            inputFormatters: _pinFormat, decoration: d('PIN baru'),
            validator: (v) => (v ?? '').length < 4 ? 'PIN minimal 4 angka' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _new2, obscureText: true, keyboardType: TextInputType.number,
            inputFormatters: _pinFormat, decoration: d('Ulangi PIN baru'),
            validator: (v) => v != _new.text ? 'PIN tidak sama' : null,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: warnColor, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () async {
              if (!_form.currentState!.validate()) return;
              final ok = await context.read<AppState>().changeMyPin(_old.text, _new.text);
              if (!context.mounted) return;
              if (ok) {
                Navigator.pop(context);
                showSnack(context, 'PIN diganti');
              } else {
                setState(() => _error = 'PIN lama salah');
              }
            },
            child: const Text('Simpan'),
          ),
        ]),
      ),
    );
  }
}

// --------------------------------------------------------------- backup

class _BackupCard extends StatelessWidget {
  const _BackupCard();

  Future<void> _backup(BuildContext context) async {
    final st = context.read<AppState>();
    await runGuarded(context, () async {
      final data = await st.exportBackup();
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').substring(0, 16);
      final file = File(p.join(dir.path, 'kasirlokal_backup_$stamp.json'));
      await file.writeAsString(jsonEncode(data));
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: 'Backup KasirLokal ${st.outlet!.name}',
      ));
    });
  }

  Future<void> _restore(BuildContext context) async {
    final st = context.read<AppState>();
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    final file = picked?.files.single;
    if (file == null || !context.mounted) return;
    final yes = await confirmDialog(
      context,
      title: 'Pulihkan dari backup?',
      message: 'Semua data di perangkat ini akan diganti dengan isi file "${file.name}". '
          'Setelah itu kamu perlu masuk lagi.',
      ok: 'Ganti data',
      danger: true,
    );
    if (!yes || !context.mounted) return;
    await runGuarded(context, () async {
      final bytes = file.bytes ?? (file.path != null ? await File(file.path!).readAsBytes() : null);
      if (bytes == null) throw UserError('File tidak bisa dibaca');
      final raw = jsonDecode(utf8.decode(bytes));
      if (raw is! Map<String, Object?>) throw UserError('File ini bukan backup KasirLokal');
      await st.restoreBackup(raw);
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final last = st.lastBackup == null ? null : DateTime.tryParse(st.lastBackup!);
    return SectionCard(
      title: 'Backup data',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text(
          'Simpan file backup ke Google Drive, WhatsApp, atau flashdisk milik kamu. '
          'Kami tidak menyimpan data kamu di server.',
          style: TextStyle(color: Colors.black54),
        ),
        const SizedBox(height: 8),
        Text('Backup terakhir: ${last == null ? 'belum pernah' : dateTime(last)}',
            style: TextStyle(fontWeight: FontWeight.w600, color: last == null ? warnColor : inkColor)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            onPressed: () => _backup(context),
            icon: const Icon(Icons.backup_outlined),
            label: const Text('Backup sekarang'),
          ),
          OutlinedButton.icon(
            onPressed: () => _restore(context),
            icon: const Icon(Icons.restore),
            label: const Text('Pulihkan'),
          ),
        ]),
      ]),
    );
  }
}

// --------------------------------------------------------------- device

class _DeviceCard extends StatelessWidget {
  const _DeviceCard();

  @override
  Widget build(BuildContext context) {
    final st = context.read<AppState>();
    Widget row(String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 110, child: Text(a, style: const TextStyle(color: Colors.black54))),
            Expanded(child: SelectableText(b)),
          ]),
        );
    return SectionCard(
      title: 'Perangkat & lisensi',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        row('ID perangkat', st.deviceId.substring(0, 8).toUpperCase()),
        row('ID outlet', st.outlet!.id.substring(0, 8).toUpperCase()),
        row('Lisensi', 'Aktivasi lisensi menyusul'),
        row('Versi', '1.0.0'),
      ]),
    );
  }
}

// ---------------------------------------------------------------- cloud

class _CloudCard extends StatelessWidget {
  const _CloudCard();

  @override
  Widget build(BuildContext context) {
    final cloud = context.watch<CloudSync>();
    const muted = TextStyle(color: Colors.black54);
    final Widget body;
    switch (cloud.status) {
      case CloudStatus.unavailable:
        body = const Text('Sinkron cloud belum tersedia di platform ini. Pakai backup file.', style: muted);
      case CloudStatus.notConfigured:
        body = const Text(
          'Firebase belum diatur di aplikasi ini. Jalankan "flutterfire configure" '
          '(panduan di CLOUD_SETUP.md), lalu buka aplikasi lagi.',
          style: muted,
        );
      case CloudStatus.signedOut:
        body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text(
            'Opsional. Kirim penjualan ke cloud supaya pemilik bisa melihat laporan gabungan '
            'semua outlet. Kasir tetap jalan tanpa internet.',
            style: muted,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => showAdaptiveSheet<void>(context, builder: (_) => const _CloudSignInForm()),
            icon: const Icon(Icons.cloud_outlined),
            label: const Text('Hubungkan akun cloud'),
          ),
        ]);
      case CloudStatus.idle:
      case CloudStatus.syncing:
      case CloudStatus.error:
        final syncing = cloud.status == CloudStatus.syncing;
        body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Akun: ${cloud.email ?? '-'}', style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            syncing
                ? 'Sedang sinkron…'
                : 'Terakhir sinkron: ${cloud.lastSync == null ? 'belum pernah' : dateTime(cloud.lastSync!)}',
            style: muted,
          ),
          if (cloud.message != null) ...[
            const SizedBox(height: 8),
            Text(cloud.message!,
                style: TextStyle(
                  color: cloud.status == CloudStatus.error ? warnColor : brandGreen,
                  fontWeight: FontWeight.w600,
                )),
          ],
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: syncing ? null : () => cloud.syncNow(manual: true),
              icon: const Icon(Icons.sync),
              label: const Text('Sinkron sekarang'),
            ),
            OutlinedButton(
              onPressed: syncing
                  ? null
                  : () async {
                      final yes = await confirmDialog(
                        context,
                        title: 'Putuskan cloud?',
                        message: 'Data di perangkat tetap aman. Penjualan baru tidak dikirim sampai kamu masuk lagi.',
                        ok: 'Putuskan',
                      );
                      if (yes) await cloud.signOut();
                    },
              child: const Text('Putuskan'),
            ),
          ]),
        ]);
    }
    return SectionCard(title: 'Sinkron cloud', child: body);
  }
}

class _CloudSignInForm extends StatefulWidget {
  const _CloudSignInForm();

  @override
  State<_CloudSignInForm> createState() => _CloudSignInFormState();
}

class _CloudSignInFormState extends State<_CloudSignInForm> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _create = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await context.read<CloudSync>().signIn(_email.text, _password.text, createAccount: _create);
    if (!mounted) return;
    if (err == null) {
      Navigator.pop(context);
      showSnack(context, 'Terhubung. Data sedang dikirim ke cloud.');
    } else {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const SheetHeader('Akun cloud pemilik'),
          const SizedBox(height: 4),
          const Text(
            'Pakai akun yang sama di semua perangkat dan outlet milik kamu.',
            style: TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Masuk')),
              ButtonSegment(value: true, label: Text('Akun baru')),
            ],
            selected: {_create},
            onSelectionChanged: (v) => setState(() => _create = v.first),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(labelText: 'Email'),
            validator: (v) => (v ?? '').contains('@') ? null : 'Isi email yang benar',
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _password,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            decoration: const InputDecoration(labelText: 'Password'),
            validator: (v) => (v ?? '').length < 6 ? 'Minimal 6 karakter' : null,
            onFieldSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: warnColor, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Menghubungkan…' : (_create ? 'Buat akun & hubungkan' : 'Masuk & hubungkan')),
          ),
        ]),
      ),
    );
  }
}
