import 'package:supabase_flutter/supabase_flutter.dart';

/// Acesso às categorias no Supabase (tabela `lumina_categories`).
///
/// As categorias padrão são criadas automaticamente no cadastro do usuário
/// (trigger `lumina_on_auth_user_created` no banco). O RLS garante que cada
/// usuário só enxergue as próprias categorias, então não é preciso filtrar por
/// user_id manualmente nas leituras.
class DatabaseService {
  static SupabaseClient get _client => Supabase.instance.client;

  static const String _table = 'lumina_categories';

  /// Retorna as categorias de um tipo ('income' ou 'expense').
  /// Cada item tem as chaves: name, type, icon, color.
  static Future<List<Map<String, dynamic>>> getCategories(String type) async {
    final data = await _client
        .from(_table)
        .select('id, name, type, icon, color')
        .eq('type', type)
        .order('name');
    return List<Map<String, dynamic>>.from(data);
  }

  static Future<void> addCategory(Map<String, dynamic> category) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client.from(_table).insert({
      ...category,
      'user_id': userId,
    });
  }

  static Future<void> deleteCategory(String id) async {
    await _client.from(_table).delete().eq('id', id);
  }
}
