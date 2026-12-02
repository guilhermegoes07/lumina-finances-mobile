import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

import '../security/key_manager.dart';
import '../security/security_keys.dart';
import '../security/user_data_repository.dart';
import 'auth_service.dart';
import 'export_import_service.dart';

/// Configurações > Privacidade > "Excluir conta e dados".
///
/// Apaga do aparelho: dados cifrados do usuário (enc.*_<email>),
/// preferências pref_<email>_*, registro em `users`, PIN/tentativas/
/// biometria no armazenamento seguro e PDFs/extratos do app. Se era o último
/// usuário, também a DEK (troca por outra) e o banco SQLite. Arquivos já
/// exportados ou compartilhados ficam fora do alcance do app.
///
/// Depois disso a tela chama SessionService.logout e volta para o Welcome.
class AccountDeletionService {
  final FlutterSecureStorage storage;
  final Future<void> Function() _deleteDatabase;
  final Future<void> Function() _deleteFiles;

  AccountDeletionService({
    this.storage = secureStorage,
    Future<void> Function()? deleteDatabase,
    Future<void> Function()? deleteFiles,
  })  : _deleteDatabase = deleteDatabase ?? _deleteSqlite,
        _deleteFiles = deleteFiles ?? ExportImportService.cleanupOldExports;

  static Future<void> _deleteSqlite() async {
    final dir = await sqflite.getDatabasesPath();
    await sqflite.deleteDatabase(p.join(dir, 'lumina_finances.db'));
  }

  Future<void> deleteCurrentAccount() async {
    final repo = UserDataRepository.instance;
    final email = await repo.currentEmail();
    if (email == null) return;

    await repo.removeAllForUser(email);

    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys().toList()) {
      if (k.startsWith('pref_${email}_') ||
          k == SecurityKeys.pinResetNotice(email)) {
        await prefs.remove(k);
      }
    }
    for (final k in SecurityKeys.allSecureFor(email)) {
      await storage.delete(key: k);
    }

    final remaining = await AuthService.removeUser(email);
    await _deleteFiles();

    if (remaining == 0) {
      await repo.rotateKey();
      await _deleteDatabase();
    }
  }
}
