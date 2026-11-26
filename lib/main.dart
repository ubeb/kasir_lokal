import 'package:flutter/foundation.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app.dart';
import 'data/db.dart';
import 'data/repo.dart';
import 'state/app_state.dart';
import 'sync/cloud_sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');

  if (kIsWeb) {
    runApp(const _Unsupported());
    return;
  }
  // Android, iOS and macOS use the built-in sqflite plugin.
  // Windows and Linux need the FFI build of SQLite.
  if (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.linux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  final state = AppState(Repo(await AppDb.open()));
  await state.init();
  final cloud = CloudSync(state);
  await cloud.init(); // never blocks offline use; just reads Firebase config + saved login
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: state),
      ChangeNotifierProvider.value(value: cloud),
    ],
    child: const KasirApp(),
  ));
}

class _Unsupported extends StatelessWidget {
  const _Unsupported();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: Scaffold(
        body: Center(child: Text('KasirLokal berjalan di Android, iOS, Windows, macOS dan Linux.')),
      ),
    );
  }
}
