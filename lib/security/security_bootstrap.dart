import 'package:shared_preferences/shared_preferences.dart';

import 'migration_v1.dart';
import 'user_data_repository.dart';

/// Tudo que precisa acontecer antes do runApp: DEK carregada (ou criada),
/// migração dos dados em claro e limpeza.
class SecurityBootstrap {
  static Future<void> run() async {
    final prefs = await SharedPreferences.getInstance();
    final store = await UserDataRepository.instance.store;
    await MigrationV1.run(prefs: prefs, store: store);
  }
}
