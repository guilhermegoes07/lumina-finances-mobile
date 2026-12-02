import '../models/transaction.dart';
import '../models/financial_goal.dart';
import '../models/investment.dart';
import '../models/user_profile.dart';
import 'auth_service.dart';

/// Centraliza o que acontece com os dados em memória ao entrar e sair da conta,
/// para que nada do usuário anterior fique visível para o próximo.
class SessionService {
  static Future<void> logout({
    required TransactionModel transactions,
    required FinancialGoalModel goals,
    required InvestmentModel investments,
    required UserProfile profile,
  }) async {
    await AuthService.logout();
    // Sem usuário logado, os loads esvaziam cada model.
    await reloadAll(
      transactions: transactions,
      goals: goals,
      investments: investments,
    );
    profile.updateProfile(
        name: '', email: '', profileType: 'Pessoal', avatarUrl: '');
  }

  /// Recarrega todos os dados do usuário logado (ou esvazia, se não houver).
  static Future<void> reloadAll({
    required TransactionModel transactions,
    required FinancialGoalModel goals,
    required InvestmentModel investments,
  }) async {
    await Future.wait([
      transactions.loadTransactions(),
      goals.loadGoals(),
      investments.loadUserInvestments(),
    ]);
  }
}
