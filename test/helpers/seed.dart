import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumina_finances/security/security_bootstrap.dart';
import 'package:lumina_finances/security/user_data_repository.dart';

/// Semeia as preferências no formato antigo (texto puro) e roda o mesmo
/// bootstrap do app (DEK + migração), deixando os dados cifrados como no
/// aparelho real.
Future<void> seedLegacyPrefs(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  FlutterSecureStorage.setMockInitialValues({});
  UserDataRepository.resetForTests();
  await SecurityBootstrap.run();
  // Nova instância (mesma DEK no armazenamento falso): o Future da DEK é
  // recriado na zona de quem usar, e não na do runAsync dos testes de widget.
  UserDataRepository.resetForTests();
}
