import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:catatuang_app/data/app_database.dart';
import 'package:catatuang_app/security/password_hash.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory databaseDirectory;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    databaseDirectory = await Directory.systemTemp.createTemp(
      'catatuang-database-test-',
    );
    await databaseFactory.setDatabasesPath(databaseDirectory.path);
  });

  setUp(() async {
    await AppDatabase.instance.close();
    await databaseFactory.deleteDatabase(
      p.join(databaseDirectory.path, 'catatuang.db'),
    );
  });

  tearDownAll(() async {
    await AppDatabase.instance.close();
    await databaseDirectory.delete(recursive: true);
  });

  test(
    'database starts with default categories and no sample transactions',
    () async {
      expect(await AppDatabase.instance.getTransactions(), isEmpty);
      expect(await AppDatabase.instance.getAccount(), isNull);
      expect(
        await AppDatabase.instance.getCategories(income: true),
        isNotEmpty,
      );
      expect(
        await AppDatabase.instance.getCategories(income: false),
        isNotEmpty,
      );
    },
  );

  test(
    'migration removes legacy samples but preserves user transactions',
    () async {
      final path = p.join(databaseDirectory.path, 'catatuang.db');
      final legacy = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
            CREATE TABLE transactions (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              title TEXT NOT NULL,
              category TEXT NOT NULL,
              amount INTEGER NOT NULL,
              date TEXT NOT NULL,
              icon_code INTEGER NOT NULL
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
            const samples = [
              ('Gaji Bulanan', 'Pendapatan', 5000000, Icons.receipt_long, 1),
              ('Belanja', 'Kebutuhan', -350000, Icons.shopping_cart, 2),
              ('Tagihan Listrik', 'Utilitas', -210000, Icons.electric_bolt, 3),
              ('Freelance', 'Pendapatan', 1500000, Icons.receipt_long, 4),
            ];
            for (final (title, category, amount, icon, day) in samples) {
              await db.insert('transactions', {
                'title': title,
                'category': category,
                'amount': amount,
                'date': '2026-01-${day.toString().padLeft(2, '0')}',
                'icon_code': icon.codePoint,
              });
            }
            await db.insert('transactions', {
              'title': 'Catatan saya',
              'category': 'Belanja',
              'amount': -42000,
              'date': '2026-01-05',
              'icon_code': 1,
            }, conflictAlgorithm: ConflictAlgorithm.abort);
          },
        ),
      );
      await legacy.close();

      final transactions = await AppDatabase.instance.getTransactions();
      expect(transactions, hasLength(1));
      expect(transactions.any((row) => row['title'] == 'Catatan saya'), isTrue);
    },
  );

  test(
    'account data can be saved and cleared while categories are restored',
    () async {
      await AppDatabase.instance.createAccount({
        'full_name': 'Dina',
        'phone': '08123456789',
        'nickname': 'Dina',
        'gender': null,
        'pin_record': 'salt:hash',
      });
      expect((await AppDatabase.instance.getAccount())?['full_name'], 'Dina');
      await AppDatabase.instance.updateAccount({
        'nickname': 'Dina A.',
        'gender': 'Wanita',
      });
      final profile = await AppDatabase.instance.getAccount();
      expect(profile?['nickname'], 'Dina A.');
      expect(profile?['gender'], 'Wanita');
      await AppDatabase.instance.insertCategory({
        'name': 'Kopi',
        'is_income': 0,
        'color_value': 0xFF45A7DF,
        'icon_code': Icons.coffee.codePoint,
      });
      await AppDatabase.instance.insertTransaction({
        'title': 'Kopi',
        'category': 'Kopi',
        'amount': -18000,
        'date': '2026-03-12',
        'icon_code': Icons.coffee.codePoint,
        'receipt_path': null,
      });
      await AppDatabase.instance.insertBudget({
        'category': 'Kopi',
        'amount': 100000,
        'month': 3,
        'year': 2026,
      });

      await AppDatabase.instance.clearAccountData();

      expect(await AppDatabase.instance.getAccount(), isNull);
      expect(await AppDatabase.instance.getTransactions(), isEmpty);
      expect(
        await AppDatabase.instance.getBudgets(month: 3, year: 2026),
        isEmpty,
      );
      expect(
        (await AppDatabase.instance.getCategories(income: false))
            .any((row) => row['name'] == 'Kopi'),
        isFalse,
      );
      expect(
        await AppDatabase.instance.getCategories(income: false),
        isNotEmpty,
      );
    },
  );

  test(
    'transaction amount, date, and local receipt path persist in SQLite',
    () async {
      final id = await AppDatabase.instance.insertTransaction({
        'title': 'Makan siang',
        'category': 'Makanan & Minuman',
        'amount': -25000,
        'date': '2026-03-12',
        'icon_code': Icons.restaurant.codePoint,
        'receipt_path': r'C:\CatatUang\receipts\makan.jpg',
      });

      var rows = await AppDatabase.instance.getTransactions();
      expect(rows.single['amount'], -25000);
      expect(rows.single['receipt_path'], r'C:\CatatUang\receipts\makan.jpg');

      await AppDatabase.instance.updateTransaction(id, {'amount': -30000});
      rows = await AppDatabase.instance.getTransactions();
      expect(rows.single['amount'], -30000);

      await AppDatabase.instance.deleteTransaction(id);
      expect(await AppDatabase.instance.getTransactions(), isEmpty);
    },
  );

  test('categories can be persisted by transaction type', () async {
    await AppDatabase.instance.insertCategory({
      'name': 'Hadiah',
      'is_income': 1,
      'color_value': 0xFF45A7DF,
      'icon_code': Icons.card_giftcard.codePoint,
    });

    final incomeCategories = await AppDatabase.instance.getCategories(
      income: true,
    );
    final expenseCategories = await AppDatabase.instance.getCategories(
      income: false,
    );
    expect(incomeCategories.any((row) => row['name'] == 'Hadiah'), isTrue);
    expect(expenseCategories.any((row) => row['name'] == 'Hadiah'), isFalse);
  });

  test('budgets are scoped to a calendar month and year', () async {
    final id = await AppDatabase.instance.insertBudget({
      'category': 'Makanan & Minuman',
      'amount': 750000,
      'month': 3,
      'year': 2026,
    });

    expect(
      (await AppDatabase.instance.getBudgets(month: 3, year: 2026)).single,
      containsPair('amount', 750000),
    );
    expect(
      await AppDatabase.instance.getBudgets(month: 3, year: 2025),
      isEmpty,
    );

    await AppDatabase.instance.updateBudget(id, {'amount': 900000});
    expect(
      (await AppDatabase.instance.getBudgets(
        month: 3,
        year: 2026,
      )).single['amount'],
      900000,
    );
    await AppDatabase.instance.deleteBudget(id);
    expect(
      await AppDatabase.instance.getBudgets(month: 3, year: 2026),
      isEmpty,
    );
  });

  test('PIN record is salted and verifies only the matching PIN', () async {
    final first = await PasswordHash.create('123456');
    final second = await PasswordHash.create('123456');

    expect(first, isNot(second));
    expect(await PasswordHash.verify('123456', first), isTrue);
    expect(await PasswordHash.verify('654321', first), isFalse);
    expect(first.contains('123456'), isFalse);
  });
}
