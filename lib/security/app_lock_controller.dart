import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import 'pin_service.dart';

/// Navigator e messenger do app (o LockGate fica acima deles).
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> appMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// O que a tela de bloqueio oferece agora.
class LockOptions {
  final bool pinUsable;
  final bool pinDisabledByAttempts;
  final bool biometricEnabled;
  const LockOptions({
    this.pinUsable = false,
    this.pinDisabledByAttempts = false,
    this.biometricEnabled = false,
  });
}

/// Contrato entre o controlador/tela de bloqueio e os serviços reais
/// (substituído por um falso nos testes).
abstract class LockAuthenticator {
  Future<bool> isLoggedIn();

  /// Usuário logado com PIN configurado (mesmo que desativado por
  /// tentativas) ou biometria ligada.
  Future<bool> lockRequired();
  Future<bool> consentRequired();
  Future<Duration> grace();
  Future<LockOptions> options();
  Future<PinCheck> verifyPin(String pin);
  Future<bool> verifyPassword(String password);
  Future<bool> authenticateBiometric();

  /// Grava o aceite da versão atual da Política de Privacidade.
  Future<void> acceptConsent();

  /// Avisos pendentes para mostrar uma única vez (já consumidos).
  Future<List<String>> takeNotices();
}

/// Estado do bloqueio do app e reação ao ciclo de vida.
///
/// - inactive: capa de privacidade (não bloqueia). No macOS inactive é só
///   perda de foco: sem capa; bloqueia se ficar 5 min assim.
/// - hidden/paused: marca o horário (se não houver autenticação nem
///   seletor/compartilhamento do próprio app em andamento).
/// - resumed: tira a capa e bloqueia se ficou fora por >= tolerância.
class AppLockController extends ChangeNotifier with WidgetsBindingObserver {
  static const macInactiveLimit = Duration(minutes: 5);

  /// Instância ativa (para [suspend] sem depender de Provider).
  static AppLockController? current;

  final LockAuthenticator auth;
  final DateTime Function() _now;
  final bool _isMacOS;

  AppLockController({
    required this.auth,
    DateTime Function()? clock,
    bool? isMacOS,
  })  : _now = clock ?? DateTime.now,
        _isMacOS = isMacOS ?? defaultTargetPlatform == TargetPlatform.macOS;

  bool _locked = false;
  bool _privacyCover = false;
  bool _lockConfigured = false;
  bool _consentRequired = false;
  bool _loggedIn = false;
  bool _attached = false;
  DateTime? lastBackgroundAt;
  bool authInProgress = false;
  int suspendDepth = 0;
  Duration grace = const Duration(seconds: 30);
  Timer? _inactiveTimer;
  int _lockGeneration = 0;
  final List<String> _notices = [];

  bool get locked => _locked;
  bool get privacyCover => _privacyCover;
  bool get lockConfigured => _lockConfigured;

  /// Consentimento pendente: só aparece depois de desbloqueado.
  bool get consentRequired => _consentRequired && !_locked;

  /// Muda a cada novo bloqueio (a tela usa para tentar a biometria 1x).
  int get lockGeneration => _lockGeneration;
  int _biometricTriedFor = -1;

  /// true só na primeira consulta de cada bloqueio: a biometria abre
  /// sozinha uma única vez; depois, só pelo botão.
  bool claimAutoBiometric() {
    if (_biometricTriedFor == _lockGeneration) return false;
    _biometricTriedFor = _lockGeneration;
    return true;
  }

  /// Avisos aguardando exibição (consumidos pelo LockGate).
  List<String> takePendingNotices() {
    final out = List<String>.of(_notices);
    _notices.clear();
    return out;
  }

  /// Chamado no main antes do runApp.
  Future<void> bootstrap() async {
    await refresh();
    _locked = _lockConfigured;
    if (_locked) _lockGeneration++;
    current = this;
    if (!_attached) {
      WidgetsBinding.instance.addObserver(this);
      AuthService.sessionEpoch.addListener(_onSessionChanged);
      _attached = true;
    }
    if (!_locked) await _collectNotices();
    notifyListeners();
  }

  /// Relê a política (após login, logout, mudança em Segurança).
  Future<void> refresh() async {
    _loggedIn = await auth.isLoggedIn();
    _lockConfigured = _loggedIn && await auth.lockRequired();
    _consentRequired = _loggedIn && await auth.consentRequired();
    grace = await auth.grace();
    notifyListeners();
  }

  Future<void> _collectNotices() async {
    _notices.addAll(await auth.takeNotices());
    if (_notices.isNotEmpty) notifyListeners();
  }

  void _onSessionChanged() {
    // Login acabou de autenticar; logout zera o bloqueio.
    _locked = false;
    lastBackgroundAt = null;
    _inactiveTimer?.cancel();
    unawaited(refresh().then((_) => _collectNotices()));
  }

  void lockNow() {
    if (!_lockConfigured) return;
    if (!_locked) _lockGeneration++;
    _locked = true;
    notifyListeners();
  }

  Future<void> unlock() async {
    _locked = false;
    lastBackgroundAt = null;
    notifyListeners();
    await refresh();
    await _collectNotices();
  }

  /// Envolve FilePicker, Share, launchUrl: sair do app para essas telas não
  /// conta como ir para segundo plano.
  Future<T> runUnlocked<T>(Future<T> Function() fn) async {
    suspendDepth++;
    try {
      return await fn();
    } finally {
      suspendDepth--;
    }
  }

  /// Envolve local_auth.authenticate (o prompt do sistema pausa o app).
  Future<T> runAuth<T>(Future<T> Function() fn) async {
    authInProgress = true;
    try {
      return await fn();
    } finally {
      authInProgress = false;
    }
  }

  static Future<T> suspend<T>(Future<T> Function() fn) {
    final c = current;
    return c == null ? fn() : c.runUnlocked(fn);
  }

  void _markBackground() {
    if (authInProgress || suspendDepth > 0) return;
    lastBackgroundAt ??= _now();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
        if (_isMacOS) {
          _inactiveTimer?.cancel();
          if (_lockConfigured && !_locked) {
            _inactiveTimer = Timer(macInactiveLimit, lockNow);
          }
        } else if (_loggedIn && !authInProgress && !_privacyCover) {
          _privacyCover = true;
          notifyListeners();
        }
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _markBackground();
        if (!_isMacOS && _loggedIn && !authInProgress && !_privacyCover) {
          _privacyCover = true;
          notifyListeners();
        }
      case AppLifecycleState.resumed:
        _inactiveTimer?.cancel();
        _inactiveTimer = null;
        final since = lastBackgroundAt;
        lastBackgroundAt = null;
        if (since != null &&
            _lockConfigured &&
            !_locked &&
            _now().difference(since) >= grace) {
          _lockGeneration++;
          _locked = true;
        }
        _privacyCover = false;
        notifyListeners();
      case AppLifecycleState.detached:
        break;
    }
  }

  /// Botão/gesto voltar não navega o app escondido atrás do bloqueio.
  @override
  Future<bool> didPopRoute() async => _locked || consentRequired;

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) => _locked || consentRequired;

  @override
  void dispose() {
    _inactiveTimer?.cancel();
    if (_attached) {
      WidgetsBinding.instance.removeObserver(this);
      AuthService.sessionEpoch.removeListener(_onSessionChanged);
    }
    if (identical(current, this)) current = null;
    super.dispose();
  }
}
