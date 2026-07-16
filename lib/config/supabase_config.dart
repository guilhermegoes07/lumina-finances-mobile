/// Configuração de conexão com o Supabase.
///
/// A `anonKey` é pública por natureza (vai embutida no app) — a segurança dos
/// dados é garantida pelas políticas de RLS no banco, não pelo sigilo da chave.
/// NUNCA coloque a chave `service_role` aqui.
class SupabaseConfig {
  static const String url = 'https://cblmdfvqqkbgyaeajtzy.supabase.co';

  // Publishable key (padrão recomendado, rotacionável de forma independente).
  static const String anonKey = 'sb_publishable_dntYxD0p-lUsVOhfDlXt0w_OSBAPU5o';
}
