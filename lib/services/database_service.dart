import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseService {
  static Database? _database;

  static Future<Database> get database async {
    if (_database != null) return _database!;
    
    _database = await initDatabase();
    return _database!;
  }

  static Future<Database> initDatabase() async {
    final databasesPath = await getDatabasesPath();
    final path = join(databasesPath, 'lumina_finances.db');
    
    return openDatabase(
      path,
      version: 3,
      onCreate: _createDatabase,
      onUpgrade: _upgradeDatabase,
    );
  }

  static Future<void> _createDatabase(Database db, int version) async {
    // Tabela de transações
    await db.execute('''
      CREATE TABLE transactions(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT,
        amount REAL,
        date TEXT,
        category TEXT,
        type TEXT,
        isRecurring INTEGER,
        recurrenceFrequency TEXT,
        description TEXT
      )
    ''');

    // Tabela de objetivos financeiros
    await db.execute('''
      CREATE TABLE goals(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT,
        targetAmount REAL,
        currentAmount REAL,
        startDate TEXT,
        targetDate TEXT,
        icon TEXT,
        description TEXT
      )
    ''');

    // Tabela de categorias
    await db.execute('''
      CREATE TABLE categories(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        type TEXT,
        icon TEXT,
        color INTEGER
      )
    ''');

    // Inserir categorias padrão
    await _insertDefaultCategories(db);
  }

  static const Map<String, dynamic> _outrosDespesa = {
    'name': 'Outros',
    'type': 'expense',
    'icon': 'more_horiz',
    'color': 0xFF9E9E9E,
  };

  /// Categorias de saída adicionadas depois da primeira versão.
  static const List<Map<String, dynamic>> _novasDespesas = [
    {'name': 'Cartão de crédito', 'type': 'expense', 'icon': 'credit_card', 'color': 0xFF4338CA},
    {'name': 'Assinaturas', 'type': 'expense', 'icon': 'subscriptions', 'color': 0xFF854D0E},
  ];

  /// Categorias padrão que faltam numa instalação existente (por nome e
  /// tipo), para a migração não duplicar nem mexer nas que já existem.
  static List<Map<String, dynamic>> missingDefaultCategories(
      List<Map<String, dynamic>> existing) {
    final tem = {for (final c in existing) '${c['type']}|${c['name']}'};
    return [
      for (final c in [_outrosDespesa, ..._novasDespesas])
        if (!tem.contains('${c['type']}|${c['name']}')) c,
    ];
  }

  /// "Outros" sempre por último; o resto na ordem de criação.
  static List<Map<String, dynamic>> sortCategories(
      List<Map<String, dynamic>> list) {
    final r = List<Map<String, dynamic>>.of(list);
    final outros = r.where((c) => c['name'] == 'Outros').toList();
    r.removeWhere((c) => c['name'] == 'Outros');
    return [...r, ...outros];
  }

  /// v2: "Outros" nas saídas; v3: Cartão de crédito e Assinaturas.
  /// Só acrescenta: nenhuma categoria existente é alterada ou apagada.
  static Future<void> _upgradeDatabase(
      Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 3) {
      final existentes = await db.query('categories');
      final batch = db.batch();
      for (final c in missingDefaultCategories(existentes)) {
        batch.insert('categories', c);
      }
      await batch.commit(noResult: true);
    }
  }

  static Future<void> _insertDefaultCategories(Database db) async {
    List<Map<String, dynamic>> expenseCategories = [
      {'name': 'Alimentação', 'type': 'expense', 'icon': 'restaurant', 'color': 0xFFFF5252},
      {'name': 'Transporte', 'type': 'expense', 'icon': 'directions_car', 'color': 0xFF448AFF},
      {'name': 'Moradia', 'type': 'expense', 'icon': 'home', 'color': 0xFF9C27B0},
      {'name': 'Lazer', 'type': 'expense', 'icon': 'movie', 'color': 0xFF4CAF50},
      {'name': 'Saúde', 'type': 'expense', 'icon': 'favorite', 'color': 0xFFFF9800},
      {'name': 'Educação', 'type': 'expense', 'icon': 'school', 'color': 0xFF795548},
      {'name': 'Compras', 'type': 'expense', 'icon': 'shopping_cart', 'color': 0xFFE91E63},
      ..._novasDespesas,
      _outrosDespesa,
    ];

    List<Map<String, dynamic>> incomeCategories = [
      {'name': 'Salário', 'type': 'income', 'icon': 'account_balance_wallet', 'color': 0xFF00C853},
      {'name': 'Investimentos', 'type': 'income', 'icon': 'trending_up', 'color': 0xFF00BCD4},
      {'name': 'Freelance', 'type': 'income', 'icon': 'work', 'color': 0xFFAB47BC},
      {'name': 'Outros', 'type': 'income', 'icon': 'attach_money', 'color': 0xFF8BC34A},
    ];

    final batch = db.batch();
    
    for (var category in [...expenseCategories, ...incomeCategories]) {
      batch.insert('categories', category);
    }
    
    await batch.commit();
  }

  // Métodos auxiliares para gerenciar categorias
  static Future<List<Map<String, dynamic>>> getCategories(String type) async {
    final db = await database;
    return sortCategories(await db.query(
      'categories',
      where: 'type = ?',
      whereArgs: [type],
    ));
  }

  static Future<void> addCategory(Map<String, dynamic> category) async {
    final db = await database;
    await db.insert('categories', category);
  }

  static Future<void> deleteCategory(int id) async {
    final db = await database;
    await db.delete(
      'categories',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
} 