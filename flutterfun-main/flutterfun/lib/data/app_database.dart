import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:flutter/material.dart';

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();
  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final dbPath = p.join(await getDatabasesPath(), 'catatuang.db');
    _database = await openDatabase(
      dbPath,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE transactions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            category TEXT NOT NULL,
            amount INTEGER NOT NULL,
            date TEXT NOT NULL,
            icon_code INTEGER NOT NULL,
            receipt_path TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE categories (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            is_income INTEGER NOT NULL,
            color_value INTEGER NOT NULL,
            icon_code INTEGER NOT NULL,
            UNIQUE(name, is_income)
          )
        ''');
        await db.execute('''
          CREATE TABLE accounts (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            full_name TEXT NOT NULL,
            phone TEXT NOT NULL,
            nickname TEXT NOT NULL,
            gender TEXT,
            pin_record TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE budgets (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            category TEXT NOT NULL,
            amount INTEGER NOT NULL,
            month INTEGER NOT NULL,
            year INTEGER NOT NULL,
            UNIQUE(category, month, year)
          )
        ''');
        await _seedCategories(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE transactions ADD COLUMN receipt_path TEXT');
          await db.execute('''
            CREATE TABLE accounts (
              id INTEGER PRIMARY KEY CHECK (id = 1),
              full_name TEXT NOT NULL,
              phone TEXT NOT NULL,
              nickname TEXT NOT NULL,
              gender TEXT,
              pin_record TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE budgets (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              category TEXT NOT NULL,
              amount INTEGER NOT NULL,
              month INTEGER NOT NULL,
              year INTEGER NOT NULL,
              UNIQUE(category, month, year)
            )
          ''');
          await _removeSeedTransactions(db);
        }
      },
    );
    return _database!;
  }

  Future<void> _seedCategories(DatabaseExecutor db) async {
    final categories = <Map<String, Object>>[
      {
        'name': 'Freelance',
        'is_income': 1,
        'color_value': 0xFFD4EFEC,
        'icon_code': Icons.account_balance_wallet_outlined.codePoint,
      },
      {
        'name': 'Gaji',
        'is_income': 1,
        'color_value': 0xFFD4EFEC,
        'icon_code': Icons.account_balance_wallet_outlined.codePoint,
      },
      {
        'name': 'Bonus',
        'is_income': 1,
        'color_value': 0xFF93F48F,
        'icon_code': Icons.attach_money.codePoint,
      },
      {
        'name': 'Investasi',
        'is_income': 1,
        'color_value': 0xFFF2D7F6,
        'icon_code': Icons.trending_up.codePoint,
      },
      {
        'name': 'Makanan & Minuman',
        'is_income': 0,
        'color_value': 0xFFD4EFEC,
        'icon_code': Icons.restaurant.codePoint,
      },
      {
        'name': 'Transportasi',
        'is_income': 0,
        'color_value': 0xFFD4E7F7,
        'icon_code': Icons.directions_bus.codePoint,
      },
      {
        'name': 'Belanja',
        'is_income': 0,
        'color_value': 0xFFF7D9DF,
        'icon_code': Icons.shopping_cart.codePoint,
      },
      {
        'name': 'Tagihan Listrik',
        'is_income': 0,
        'color_value': 0xFFF7D9DF,
        'icon_code': Icons.electric_bolt.codePoint,
      },
      {
        'name': 'Kesehatan',
        'is_income': 0,
        'color_value': 0xFF43A6DD,
        'icon_code': Icons.medical_services.codePoint,
      },
    ];
    for (final category in categories) {
      await db.insert(
        'categories',
        category,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  Future<void> _removeSeedTransactions(DatabaseExecutor db) async {
    final seedRows = <(String, String, int, int, int)>[
      (
        'Gaji Bulanan',
        'Pendapatan',
        5000000,
        Icons.receipt_long.codePoint,
        1,
      ),
      ('Belanja', 'Kebutuhan', -350000, Icons.shopping_cart.codePoint, 2),
      (
        'Tagihan Listrik',
        'Utilitas',
        -210000,
        Icons.electric_bolt.codePoint,
        3,
      ),
      (
        'Freelance',
        'Pendapatan',
        1500000,
        Icons.receipt_long.codePoint,
        4,
      ),
    ];
    final rows = await db.query('transactions');
    for (final row in rows) {
      final date = DateTime.tryParse(row['date'] as String);
      final isSeed = seedRows.any(
        (seed) =>
            seed.$1 == row['title'] &&
            seed.$2 == row['category'] &&
            seed.$3 == row['amount'] &&
            seed.$4 == row['icon_code'] &&
            seed.$5 == date?.day,
      );
      if (isSeed) {
        await db.delete(
          'transactions',
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      }
    }
  }

  Future<Map<String, Object?>?> getAccount() async {
    final db = await database;
    final rows = await db.query('accounts', where: 'id = 1', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> createAccount(Map<String, Object?> values) async {
    final db = await database;
    await db.insert('accounts', {'id': 1, ...values});
  }

  Future<int> updateAccount(Map<String, Object?> values) async {
    final db = await database;
    return db.update('accounts', values, where: 'id = 1');
  }

  Future<void> clearAccountData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('budgets');
      await txn.delete('categories');
      await txn.delete('accounts');
      await _seedCategories(txn);
    });
  }

  Future<List<Map<String, Object?>>> getTransactions() async {
    final db = await database;
    return db.query('transactions', orderBy: 'date DESC, id DESC');
  }

  Future<int> insertTransaction(Map<String, Object?> values) async {
    final db = await database;
    return db.insert('transactions', values);
  }

  Future<int> updateTransaction(int id, Map<String, Object?> values) async {
    final db = await database;
    return db.update('transactions', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteTransaction(int id) async {
    final db = await database;
    return db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, Object?>>> getCategories({
    required bool income,
  }) async {
    final db = await database;
    return db.query(
      'categories',
      where: 'is_income = ?',
      whereArgs: [income ? 1 : 0],
      orderBy: 'id',
    );
  }

  Future<int> insertCategory(Map<String, Object?> values) async {
    final db = await database;
    return db.insert('categories', values);
  }

  Future<int> updateCategory(
    int id,
    String oldName,
    Map<String, Object?> values,
  ) async {
    final db = await database;
    return db.transaction((txn) async {
      final changed = await txn.update(
        'categories',
        values,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (values['name'] case final String newName when newName != oldName) {
        await txn.update(
          'transactions',
          {'category': newName},
          where: 'category = ?',
          whereArgs: [oldName],
        );
        await txn.update(
          'budgets',
          {'category': newName},
          where: 'category = ?',
          whereArgs: [oldName],
        );
      }
      return changed;
    });
  }

  Future<int> deleteCategory(int id) async {
    final db = await database;
    return db.delete('categories', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, Object?>>> getBudgets({
    required int month,
    required int year,
  }) async {
    final db = await database;
    return db.query(
      'budgets',
      where: 'month = ? AND year = ?',
      whereArgs: [month, year],
      orderBy: 'category COLLATE NOCASE',
    );
  }

  Future<int> insertBudget(Map<String, Object?> values) async {
    final db = await database;
    return db.insert('budgets', values);
  }

  Future<int> updateBudget(int id, Map<String, Object?> values) async {
    final db = await database;
    return db.update('budgets', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteBudget(int id) async {
    final db = await database;
    return db.delete('budgets', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> close() async {
    final db = _database;
    if (db == null) return;
    await db.close();
    _database = null;
  }
}
