import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'data/app_database.dart';
import 'login_gate.dart';

const _blue = Color(0xFF45A7DF);
const _paleBlue = Color(0xFFBADDFC);
const _softBlue = Color(0xFFD4E7F7);
const _green = Color(0xFF078A28);
const _red = Color(0xFFF44355);

IconData _iconFromCode(int code) {
  const icons = <IconData>[
    Icons.receipt_long,
    Icons.directions_bus,
    Icons.trending_up,
    Icons.account_balance_wallet_outlined,
    Icons.restaurant,
    Icons.attach_money,
    Icons.electric_bolt,
    Icons.medical_services,
    Icons.shopping_cart,
    Icons.category_outlined,
  ];
  return icons.firstWhere(
    (icon) => icon.codePoint == code,
    orElse: () => Icons.category_outlined,
  );
}

class CatatUangApp extends StatelessWidget {
  const CatatUangApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'CatatUang',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.white,
      colorScheme: ColorScheme.fromSeed(seedColor: _blue),
      fontFamily: 'Roboto',
    ),
    builder: (context, child) => ColoredBox(
      color: const Color(0xFFEFEFEF),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 400),
          child: child!,
        ),
      ),
    ),
    home: LoginGate(
      homeBuilder: (enabled, onChanged, onLock, onLogout, onDeleteAccount) =>
          CatatUangHome(
            loginEnabled: enabled,
            onLoginSettingChanged: onChanged,
            onLockNow: onLock,
            onLogout: onLogout,
            onDeleteAccount: onDeleteAccount,
          ),
    ),
  );
}

class CatatUangHome extends StatefulWidget {
  const CatatUangHome({
    super.key,
    this.loginEnabled = false,
    this.onLoginSettingChanged,
    this.onLockNow,
    required this.onLogout,
    required this.onDeleteAccount,
  });

  final bool loginEnabled;
  final ValueChanged<bool>? onLoginSettingChanged;
  final VoidCallback? onLockNow;
  final VoidCallback onLogout;
  final Future<void> Function() onDeleteAccount;

  @override
  State<CatatUangHome> createState() => _CatatUangHomeState();
}

class _CatatUangHomeState extends State<CatatUangHome> {
  int _tab = 0;
  String _transactionQuery = '';
  int? _transactionMonth = DateTime.now().month;
  int _transactionYear = DateTime.now().year;
  final List<_Transaction> _items = [];
  Map<String, Object?>? _profile;
  bool _loading = true;

  int get _incomeTotal => _items
      .where((item) => item.amount > 0)
      .fold(0, (sum, item) => sum + item.amount);
  int get _expenseTotal => _items
      .where((item) => item.amount < 0)
      .fold(0, (sum, item) => sum + item.amount.abs());

  String _rupiah(int amount) => 'Rp ${amount.abs()}'.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );

  String _dateLabel(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'][date.month - 1]}';

  String _monthName(int month) => const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ][month - 1];

  @override
  void initState() {
    super.initState();
    _loadTransactions();
  }

  Future<void> _loadTransactions() async {
    try {
      final rows = await AppDatabase.instance.getTransactions();
      final profile = await AppDatabase.instance.getAccount();
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(rows.map(_Transaction.fromMap));
        _profile = profile;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Database tidak dapat dibuka: $error')),
      );
    }
  }

  Future<void> _addTransaction({
    required bool income,
    _Transaction? edit,
  }) async {
    final result = await Navigator.push<_Transaction>(
      context,
      MaterialPageRoute(
        builder: (_) => _TransactionPage(income: income, initial: edit),
      ),
    );
    if (result == null || !mounted) return;
    try {
      if (result.id == null) {
        await AppDatabase.instance.insertTransaction(result.toMap());
      } else {
        await AppDatabase.instance.updateTransaction(
          result.id!,
          result.toMap(),
        );
      }
      if (!mounted) return;
      await _loadTransactions();
    } catch (error) {
      if (!mounted) return;
      _showMessage('Transaksi tidak dapat disimpan: $error');
    }
  }

  Future<bool> _confirmDelete(_Transaction item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus transaksi?'),
        content: Text('Transaksi “${item.title}” akan dihapus.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _deleteTransaction(
    _Transaction item, {
    bool confirmed = false,
  }) async {
    final id = item.id;
    if (id == null) return;
    if (!confirmed && !await _confirmDelete(item)) return;
    if (!mounted) return;
    try {
      await AppDatabase.instance.deleteTransaction(id);
      if (!mounted) return;
      await _loadTransactions();
    } catch (error) {
      if (!mounted) return;
      _showMessage('Transaksi tidak dapat dihapus: $error');
    }
  }

  Widget _swipeableTransaction(_Transaction item) => Dismissible(
    key: ValueKey(item.id),
    direction: DismissDirection.horizontal,
    background: Container(
      color: const Color(0xFFD4EFEC),
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: const Icon(Icons.edit_outlined),
    ),
    secondaryBackground: Container(
      color: const Color(0xFFF7D9DE),
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: const Icon(Icons.delete_outline),
    ),
    confirmDismiss: (direction) async {
      if (direction == DismissDirection.startToEnd) {
        await _addTransaction(income: item.amount > 0, edit: item);
        return false;
      }
      return _confirmDelete(item);
    },
    onDismissed: (_) => _deleteTransaction(item, confirmed: true),
    child: _TransactionTile(
      item: item,
      onEdit: () => _addTransaction(income: item.amount > 0, edit: item),
      onDelete: () => _deleteTransaction(item),
    ),
  );

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _updateProfile(String field, String value) async {
    try {
      await AppDatabase.instance.updateAccount({field: value});
      final profile = await AppDatabase.instance.getAccount();
      if (!mounted) return;
      setState(() => _profile = profile);
    } catch (error) {
      if (!mounted) return;
      _showMessage('Profil tidak dapat disimpan: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final pages = [
      _dashboard,
      _transactions,
      _ReportPage(items: _items),
      _ProfilePage(
        profile: _profile ?? const {},
        loginEnabled: widget.loginEnabled,
        onLoginSettingChanged: widget.onLoginSettingChanged,
        onLockNow: widget.onLockNow,
        onLogout: () {
          if (widget.loginEnabled) {
            widget.onLogout();
          } else {
            setState(() => _tab = 0);
          }
        },
        onProfileChanged: _updateProfile,
        onDeleteAccount: widget.onDeleteAccount,
      ),
    ];
    return Scaffold(
      body: SafeArea(child: pages[_tab]),
      bottomNavigationBar: NavigationBar(
        height: _tab == 1 ? 121 : 101,
        backgroundColor: Colors.white,
        indicatorColor: Colors.transparent,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            color: states.contains(WidgetState.selected)
                ? Colors.black
                : const Color(0xFF555555),
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.normal,
          ),
        ),
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined, color: Color(0xFF555555)),
            selectedIcon: Icon(Icons.home, color: Colors.black),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined, color: Color(0xFF555555)),
            selectedIcon: Icon(Icons.receipt_long, color: Colors.black),
            label: 'Transaksi',
          ),
          NavigationDestination(
            icon: Icon(Icons.donut_large_outlined, color: Color(0xFF555555)),
            selectedIcon: Icon(Icons.donut_large, color: Colors.black),
            label: 'Laporan',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline, color: Color(0xFF555555)),
            selectedIcon: Icon(Icons.person, color: Colors.black),
            label: 'Profil',
          ),
        ],
      ),
      floatingActionButton: _tab == 1
          ? FloatingActionButton(
              backgroundColor: _paleBlue,
              foregroundColor: Colors.black,
              onPressed: () => _addTransaction(income: false),
              child: const Icon(Icons.add),
            )
          : null,
    );
  }

  Widget get _dashboard => ListView(
    padding: const EdgeInsets.only(bottom: 20),
    children: [
      const SizedBox(height: 67),
      Container(
        color: _paleBlue,
        height: 253,
        padding: const EdgeInsets.fromLTRB(17, 39, 17, 38),
        child: Container(
          height: 176,
          padding: const EdgeInsets.fromLTRB(23, 23, 23, 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Saldo Saat Ini', style: TextStyle(fontSize: 13)),
              const SizedBox(height: 3),
              Text(
                _rupiah(_incomeTotal - _expenseTotal),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 15),
              Row(
                children: [
                  Expanded(
                    child: _Balance(
                      label: 'Pemasukan',
                      amount: _rupiah(_incomeTotal),
                      color: _green,
                      icon: Icons.trending_up,
                    ),
                  ),
                  Container(height: 38, width: 1, color: Colors.grey),
                  Expanded(
                    child: _Balance(
                      label: 'Pengeluaran',
                      amount: _rupiah(_expenseTotal),
                      color: _red,
                      icon: Icons.trending_down,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 17, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Aksi Cepat',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 17),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _QuickAction(
                  icon: Icons.north_east,
                  label: 'Pemasukan',
                  color: const Color(0xFFD4EFEC),
                  onTap: () => _addTransaction(income: true),
                ),
                _QuickAction(
                  icon: Icons.south_east,
                  label: 'Pengeluaran',
                  color: const Color(0xFFF7D9DF),
                  onTap: () => _addTransaction(income: false),
                ),
                _QuickAction(
                  icon: Icons.donut_large,
                  label: 'Laporan',
                  color: _softBlue,
                  onTap: () => setState(() => _tab = 2),
                ),
                _QuickAction(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'Anggaran',
                  color: const Color(0xFFE4DBFB),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const _BudgetPage()),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.fromLTRB(29, 21, 24, 9),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Transaksi Terakhir',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            TextButton(
              onPressed: () => setState(() => _tab = 1),
              child: const Text(
                'Lihat Semua',
                style: TextStyle(
                  color: Colors.black,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ),
      ),
      ..._items
          .take(4)
          .map(
            (e) => _TransactionTile(
              item: e,
              onEdit: () => _addTransaction(income: e.amount > 0, edit: e),
              onDelete: () => _deleteTransaction(e),
            ),
          ),
      const SizedBox(height: 8),
    ],
  );

  Widget get _transactions {
    final visible = _items.where((item) {
      final matchesText = '${item.title} ${item.category}'
          .toLowerCase()
          .contains(_transactionQuery.toLowerCase());
      final matchesMonth =
          _transactionMonth == null ||
          (item.date.month == _transactionMonth &&
              item.date.year == _transactionYear);
      return matchesText && matchesMonth;
    }).toList();
    final groups = <DateTime, List<_Transaction>>{};
    for (final item in visible) {
      final day = DateTime(item.date.year, item.date.month, item.date.day);
      groups.putIfAbsent(day, () => []).add(item);
    }
    return Column(
      children: [
        Container(
          height: 216,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          decoration: const BoxDecoration(color: _paleBlue),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 3),
              const Text(
                'Riwayat Transaksi',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 22),
              SizedBox(
                height: 44,
                child: TextField(
                  onChanged: (value) =>
                      setState(() => _transactionQuery = value),
                  decoration: InputDecoration(
                    hintText: 'Cari transaksi...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(5),
                      borderSide: const BorderSide(
                        color: Color(0xFF171717),
                        width: 1.5,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(5),
                      borderSide: const BorderSide(
                        color: Color(0xFF171717),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: DropdownButton<int?>(
                      isExpanded: true,
                      value: _transactionMonth,
                      underline: const SizedBox.shrink(),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Semua bulan'),
                        ),
                        for (var month = 1; month <= 12; month++)
                          DropdownMenuItem<int?>(
                            value: month,
                            child: Text(_monthName(month)),
                          ),
                      ],
                      onChanged: (month) =>
                          setState(() => _transactionMonth = month),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButton<int>(
                      isExpanded: true,
                      value: _transactionYear,
                      underline: const SizedBox.shrink(),
                      items: [
                        for (
                          var year = DateTime.now().year;
                          year >= DateTime.now().year - 10;
                          year--
                        )
                          DropdownMenuItem<int>(
                            value: year,
                            child: Text(year.toString()),
                          ),
                      ],
                      onChanged: _transactionMonth == null
                          ? null
                          : (year) {
                              if (year != null) {
                                setState(() => _transactionYear = year);
                              }
                            },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            children: [
              for (final group in groups.entries)
                Container(
                  margin: const EdgeInsets.only(bottom: 20),
                  padding: const EdgeInsets.fromLTRB(0, 8, 0, 20),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: Colors.black)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '${_dateLabel(group.key)} ${group.key.year}',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      for (final item in group.value)
                        _swipeableTransaction(item),
                    ],
                  ),
                ),
              if (visible.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 28),
                  child: Center(child: Text('Tidak ada transaksi')),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Balance extends StatelessWidget {
  const _Balance({
    required this.label,
    required this.amount,
    required this.color,
    required this.icon,
  });
  final String label, amount;
  final Color color;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(color: Colors.black54, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          amount,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ],
    ),
  );
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Column(
      children: [
        Container(
          width: 57,
          height: 60,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: 22, color: Colors.black),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    ),
  );
}

class _Transaction {
  _Transaction({
    this.id,
    required this.title,
    required this.category,
    required this.amount,
    required this.date,
    required this.icon,
    this.receiptPath,
  });

  final int? id;
  final String title, category;
  final DateTime date;
  final int amount;
  final IconData icon;
  final String? receiptPath;

  Map<String, Object?> toMap() => {
    'title': title,
    'category': category,
    'amount': amount,
    'date':
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
    'icon_code': icon.codePoint,
    'receipt_path': receiptPath,
  };

  factory _Transaction.fromMap(Map<String, Object?> row) => _Transaction(
    id: row['id'] as int,
    title: row['title'] as String,
    category: row['category'] as String,
    amount: row['amount'] as int,
    date: DateTime.parse(row['date'] as String),
    icon: _iconFromCode(row['icon_code'] as int),
    receiptPath: row['receipt_path'] as String?,
  );
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({
    required this.item,
    required this.onEdit,
    required this.onDelete,
  });
  final _Transaction item;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) {
    final income = item.amount > 0;
    final value = item.amount.abs().toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFF0F0F0))),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            margin: const EdgeInsets.only(right: 12),
            decoration: BoxDecoration(
              color: income ? const Color(0xFFD4EFEC) : const Color(0xFFF7D9DE),
              shape: BoxShape.circle,
            ),
            child: Icon(item.icon, size: 19, color: Colors.black),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  item.title.isEmpty ? item.category : item.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.category,
                  style: const TextStyle(fontSize: 13, color: Colors.black54),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${income ? '+' : '-'}Rp $value',
                style: TextStyle(
                  color: income
                      ? const Color(0xFF16833A)
                      : const Color(0xFFFF0004),
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              Text(
                _formatTransactionDate(item.date),
                style: const TextStyle(fontSize: 11, color: Colors.black54),
              ),
            ],
          ),
          PopupMenuButton<String>(
            tooltip: 'Aksi transaksi',
            onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'edit', child: Text('Ubah')),
              PopupMenuItem(value: 'delete', child: Text('Hapus')),
            ],
          ),
        ],
      ),
    );
  }
}

String _formatTransactionDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'][date.month - 1]}';

class _TopTitle extends StatelessWidget {
  const _TopTitle(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 62,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        Positioned(
          left: 8,
          child: IconButton(
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.chevron_left),
          ),
        ),
      ],
    ),
  );
}

class _TransactionPage extends StatefulWidget {
  const _TransactionPage({required this.income, this.initial});
  final bool income;
  final _Transaction? initial;
  @override
  State<_TransactionPage> createState() => _TransactionPageState();
}

class _TransactionPageState extends State<_TransactionPage> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  late bool _income = widget.initial == null
      ? widget.income
      : widget.initial!.amount > 0;
  late String _category = widget.initial?.category ?? '';
  late IconData _categoryIcon = widget.initial?.icon ?? Icons.receipt_long;
  late DateTime _date = widget.initial?.date ?? DateTime.now();
  String? _receiptPath;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _name.text = widget.initial?.title ?? '';
    if (widget.initial case final initial?) {
      _amount.text = _formatAmount(initial.amount.abs());
      _receiptPath = initial.receiptPath;
    }
  }

  String _formatAmount(int amount) => amount.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );

  void _setIncome(bool income) {
    if (_income == income) return;
    setState(() {
      _income = income;
      _category = '';
      _categoryIcon = Icons.receipt_long;
    });
  }

  Future<void> _pickReceipt() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1800,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      final root = await getDatabasesPath();
      final directory = Directory(p.join(root, 'receipts'));
      await directory.create(recursive: true);
      final extension = p.extension(picked.path);
      final target = p.join(
        directory.path,
        'receipt_${DateTime.now().microsecondsSinceEpoch}$extension',
      );
      final saved = await File(picked.path).copy(target);
      if (!mounted) return;
      setState(() => _receiptPath = saved.path);
    } catch (error) {
      if (!mounted) return;
      _showMessage('Foto struk tidak dapat dipilih atau disimpan: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Container(
            height: 70,
            width: double.infinity,
            color: _paleBlue,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  widget.initial == null
                      ? 'Tambah Transaksi'
                      : 'Edit Transaksi',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Positioned(
                  left: 20,
                  child: InkWell(
                    onTap: () => Navigator.maybePop(context),
                    customBorder: const CircleBorder(),
                    child: const CircleAvatar(
                      radius: 19,
                      backgroundColor: Colors.white,
                      child: Icon(
                        Icons.chevron_left,
                        color: Colors.black,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _CategoryTab(
                      label: 'Pemasukan',
                      active: _income,
                      onTap: () => _setIncome(true),
                    ),
                    _CategoryTab(
                      label: 'Pengeluaran',
                      active: !_income,
                      onTap: () => _setIncome(false),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Text(
                  'NOMINAL',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 59,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    border: Border.all(color: _blue, width: 2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    children: [
                      const Text('Rp'),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _amount,
                          keyboardType: TextInputType.number,
                          inputFormatters: [_ThousandsSeparatorFormatter()],
                          decoration: const InputDecoration(
                            hintText: 'Masukkan Nominal',
                            hintStyle: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.normal,
                              color: Colors.black54,
                            ),
                            border: InputBorder.none,
                            errorText: null,
                          ),
                          style: const TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'KATEGORI',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    final selected = await Navigator.push<_NewCategory>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => _CategoryPage(isIncome: _income),
                      ),
                    );
                    if (selected != null && mounted) {
                      setState(() {
                        _category = selected.entry.name;
                        _categoryIcon = selected.entry.icon;
                        _income = selected.isIncome;
                        _formError = null;
                      });
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.black,
                    side: const BorderSide(color: _blue, width: 2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 13,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          if (_category.isNotEmpty) ...[
                            Icon(_categoryIcon, size: 18),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            _category.isEmpty ? 'Pilih kategori' : _category,
                          ),
                        ],
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
                if (_formError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _formError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                const Text(
                  'TANGGAL',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: context,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100),
                      initialDate: _date,
                    );
                    if (date != null && mounted) setState(() => _date = date);
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.black,
                    side: const BorderSide(color: _blue, width: 2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 13,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_date.day.toString().padLeft(2, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.year}',
                      ),
                      const Icon(Icons.calendar_today_outlined, size: 18),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'DESKRIPSI',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 84,
                  child: TextField(
                    controller: _name,
                    maxLines: null,
                    expands: true,
                    decoration: InputDecoration(
                      hintText: 'Tambahkan catatan...',
                      contentPadding: const EdgeInsets.all(12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(4),
                        borderSide: const BorderSide(color: _blue, width: 2),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(4),
                        borderSide: const BorderSide(color: _blue, width: 2),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'FOTO STRUK',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (_receiptPath case final receiptPath?) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(receiptPath),
                      height: 130,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox(
                        height: 58,
                        child: Center(child: Text('Foto tidak tersedia')),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          p.basename(receiptPath),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => setState(() => _receiptPath = null),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Hapus foto'),
                      ),
                    ],
                  ),
                ],
                SizedBox(
                  height: 56,
                  child: OutlinedButton.icon(
                    onPressed: _pickReceipt,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(
                      _receiptPath == null ? 'Tambah Foto' : 'Ganti Foto',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.black,
                      backgroundColor: const Color(0xFFF2F5F7),
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _save,
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  padding: const EdgeInsets.all(15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                child: const Text(
                  'Simpan Transaksi',
                  style: TextStyle(fontSize: 19),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  void _save() {
    final n = int.tryParse(_amount.text.replaceAll(RegExp(r'\D'), '')) ?? 0;
    if (n <= 0 || _category.isEmpty) {
      setState(() {
        _formError = _category.isEmpty
            ? 'Kategori wajib dipilih.'
            : 'Nominal harus lebih dari nol.';
      });
      return;
    }
    Navigator.pop(
      context,
      _Transaction(
        id: widget.initial?.id,
        title: _name.text.trim(),
        category: _category,
        amount: _income ? n : -n,
        date: _date,
        icon: _categoryIcon,
        receiptPath: _receiptPath,
      ),
    );
  }
}

class _ThousandsSeparatorFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final formatted = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return newValue.copyWith(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class _CategoryEntry {
  _CategoryEntry(this.name, this.icon, this.color, {this.id});
  final int? id;
  final String name;
  final IconData icon;
  final Color color;

  factory _CategoryEntry.fromMap(Map<String, Object?> row) => _CategoryEntry(
    row['name'] as String,
    _iconFromCode(row['icon_code'] as int),
    Color(row['color_value'] as int),
    id: row['id'] as int,
  );

  Map<String, Object?> toMap(bool income) => {
    'name': name,
    'is_income': income ? 1 : 0,
    'color_value': color.toARGB32(),
    'icon_code': icon.codePoint,
  };
}

class _NewCategory {
  const _NewCategory(this.entry, this.isIncome);
  final _CategoryEntry entry;
  final bool isIncome;
}

class _CategoryPage extends StatefulWidget {
  const _CategoryPage({this.isIncome = false});

  final bool isIncome;

  @override
  State<_CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<_CategoryPage> {
  late bool _isIncome = widget.isIncome;
  final _incomeCategories = <_CategoryEntry>[];
  final _expenseCategories = <_CategoryEntry>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    try {
      final income = await AppDatabase.instance.getCategories(income: true);
      final expense = await AppDatabase.instance.getCategories(income: false);
      if (!mounted) return;
      setState(() {
        _incomeCategories
          ..clear()
          ..addAll(income.map(_CategoryEntry.fromMap));
        _expenseCategories
          ..clear()
          ..addAll(expense.map(_CategoryEntry.fromMap));
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Kategori tidak dapat dimuat: $error';
      });
    }
  }

  List<_CategoryEntry> get _categories =>
      _isIncome ? _incomeCategories : _expenseCategories;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              height: 67,
              width: double.infinity,
              color: _paleBlue,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Text(
                    'Pilih kategori',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  Positioned(
                    left: 12,
                    child: CircleAvatar(
                      radius: 19,
                      backgroundColor: Colors.white,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        iconSize: 26,
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(
                          Icons.chevron_left,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 38),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _CategoryTab(
                  label: 'Pemasukan',
                  active: _isIncome,
                  onTap: () => setState(() => _isIncome = true),
                ),
                _CategoryTab(
                  label: 'Pengeluaran',
                  active: !_isIncome,
                  onTap: () => setState(() => _isIncome = false),
                ),
              ],
            ),
            const SizedBox(height: 63),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text(error, textAlign: TextAlign.center),
                    TextButton(
                      onPressed: () {
                        setState(() => _loading = true);
                        _loadCategories();
                      },
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            if (!_loading && _error == null && _categories.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Belum ada kategori. Tambahkan kategori baru.'),
              ),
            if (!_loading && _error == null)
              for (final category in _categories)
                SizedBox(
                  height: 74,
                  child: InkWell(
                    onTap: () => Navigator.pop(
                      context,
                      _NewCategory(category, _isIncome),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: category.color,
                            child: Icon(
                              category.icon,
                              color: Colors.black,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              category.name,
                              style: const TextStyle(fontSize: 20),
                            ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Aksi kategori',
                            onSelected: (value) => value == 'edit'
                                ? _edit(category)
                                : _delete(category),
                            itemBuilder: (context) => const [
                              PopupMenuItem(value: 'edit', child: Text('Ubah')),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Hapus'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.fromLTRB(43, 0, 43, 30),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _add,
                  icon: const Icon(Icons.add),
                  label: const Text('Tambah Kategori'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _paleBlue,
                    foregroundColor: Colors.black,
                    minimumSize: const Size(313, 50),
                    padding: const EdgeInsets.all(15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _add() async {
    final result = await Navigator.push<_NewCategory>(
      context,
      MaterialPageRoute(builder: (_) => _AddCategoryPage(isIncome: _isIncome)),
    );
    if (result == null || !mounted) return;
    try {
      await AppDatabase.instance.insertCategory(
        result.entry.toMap(result.isIncome),
      );
      if (!mounted) return;
      setState(() => _isIncome = result.isIncome);
      await _loadCategories();
    } catch (error) {
      if (!mounted) return;
      _showMessage('Kategori tidak dapat disimpan: $error');
    }
  }

  Future<void> _edit(_CategoryEntry category) async {
    final result = await Navigator.push<_NewCategory>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            _AddCategoryPage(isIncome: _isIncome, initial: category),
      ),
    );
    if (result == null || !mounted || category.id == null) return;
    try {
      await AppDatabase.instance.updateCategory(
        category.id!,
        category.name,
        result.entry.toMap(result.isIncome),
      );
      if (!mounted) return;
      setState(() => _isIncome = result.isIncome);
      await _loadCategories();
    } catch (error) {
      if (!mounted) return;
      _showMessage('Kategori tidak dapat diubah: $error');
    }
  }

  Future<void> _delete(_CategoryEntry category) async {
    final id = category.id;
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus kategori?'),
        content: Text('Kategori “${category.name}” akan dihapus dari daftar.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await AppDatabase.instance.deleteCategory(id);
      if (!mounted) return;
      await _loadCategories();
    } catch (error) {
      if (!mounted) return;
      _showMessage('Kategori tidak dapat dihapus: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _CategoryTab extends StatelessWidget {
  const _CategoryTab({
    required this.label,
    required this.active,
    required this.onTap,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: Colors.black,
              fontWeight: active ? FontWeight.w500 : FontWeight.normal,
            ),
          ),
          const SizedBox(height: 5),
          Container(
            height: 2,
            width: 96,
            color: active ? _blue : Colors.transparent,
          ),
        ],
      ),
    ),
  );
}

class _AddCategoryPage extends StatefulWidget {
  const _AddCategoryPage({required this.isIncome, this.initial});
  final bool isIncome;
  final _CategoryEntry? initial;
  @override
  State<_AddCategoryPage> createState() => _AddCategoryPageState();
}

class _AddCategoryPageState extends State<_AddCategoryPage> {
  final _nameController = TextEditingController();
  late bool _isIncome = widget.isIncome;
  final _colors = const [
    Color(0xFFD4EFEC),
    Color(0xFFFE5B70),
    Color(0xFF8F6464),
    Color(0xFFFF913D),
    Color(0xFFFFDEC5),
    Color(0xFFFFE990),
    Color(0xFFDFBA43),
    Color(0xFF43A6DD),
    Color(0xFFDCAEF9),
    Color(0xFFE72226),
    Color(0xFFF7DADE),
  ];
  final _icons = const [
    Icons.receipt_long,
    Icons.directions_bus,
    Icons.trending_up,
    Icons.account_balance_wallet_outlined,
    Icons.restaurant,
  ];
  int _selectedColor = 7;
  int _selectedIcon = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial == null) return;
    _nameController.text = initial.name;
    _selectedColor = _colors.indexWhere(
      (value) => value.toARGB32() == initial.color.toARGB32(),
    );
    if (_selectedColor < 0) _selectedColor = 7;
    _selectedIcon = _icons.indexWhere(
      (value) => value.codePoint == initial.icon.codePoint,
    );
    if (_selectedIcon < 0) _selectedIcon = 0;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Container(
            height: 88,
            color: _paleBlue,
            child: Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'Batalkan',
                    style: TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Expanded(
                  child: Center(
                    child: Text(
                      'Tambahkan Kategori',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _save,
                  icon: const Icon(Icons.check, color: Colors.black, size: 27),
                ),
              ],
            ),
          ),
          const SizedBox(height: 72),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _CategoryTab(
                label: 'Pemasukan',
                active: _isIncome,
                onTap: () => setState(() => _isIncome = true),
              ),
              const SizedBox(width: 24),
              _CategoryTab(
                label: 'Pengeluaran',
                active: !_isIncome,
                onTap: () => setState(() => _isIncome = false),
              ),
            ],
          ),
          const SizedBox(height: 36),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: _colors[_selectedColor],
                  foregroundColor: Colors.black,
                  radius: 20,
                  child: Icon(_icons[_selectedIcon], size: 18),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: TextField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      hintText: 'Silakan masukkan nama kategori',
                      filled: true,
                      fillColor: _softBlue,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 51, 20, 4),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _colors.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 5,
                mainAxisSpacing: 18,
                crossAxisSpacing: 20,
                mainAxisExtent: 40,
              ),
              itemBuilder: (context, index) => InkWell(
                onTap: () => setState(() => _selectedColor = index),
                customBorder: const CircleBorder(),
                child: Center(
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _colors[index],
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: _selectedColor == index ? .65 : .18,
                          ),
                          blurRadius: 0,
                          spreadRadius: _selectedColor == index ? 1 : .5,
                        ),
                      ],
                    ),
                    child: _selectedColor == index
                        ? const Icon(Icons.check, color: Colors.white, size: 18)
                        : null,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 112),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              _icons.length,
              (index) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: InkWell(
                  onTap: () => setState(() => _selectedIcon = index),
                  customBorder: const CircleBorder(),
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: _selectedIcon == index
                        ? _softBlue
                        : const Color(0xFFD9D9D9),
                    child: Icon(_icons[index], size: 17, color: Colors.black),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(
      context,
      _NewCategory(
        _CategoryEntry(
          name,
          _icons[_selectedIcon],
          _colors[_selectedColor],
          id: widget.initial?.id,
        ),
        _isIncome,
      ),
    );
  }
}

class _BudgetPage extends StatefulWidget {
  const _BudgetPage();

  @override
  State<_BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<_BudgetPage> {
  int _month = DateTime.now().month;
  int _year = DateTime.now().year;
  List<Map<String, Object?>> _budgets = [];
  List<Map<String, Object?>> _categories = [];
  List<_Transaction> _transactions = [];
  bool _loading = true;
  String? _error;

  int get _budgetTotal =>
      _budgets.fold(0, (total, row) => total + (row['amount'] as int));

  int get _spentTotal => _transactions
      .where(
        (item) =>
            item.amount < 0 &&
            item.date.month == _month &&
            item.date.year == _year,
      )
      .fold(0, (total, item) => total + item.amount.abs());

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        AppDatabase.instance.getBudgets(month: _month, year: _year),
        AppDatabase.instance.getCategories(income: false),
        AppDatabase.instance.getTransactions(),
      ]);
      if (!mounted) return;
      setState(() {
        _budgets = results[0];
        _categories = results[1];
        _transactions = results[2].map(_Transaction.fromMap).toList();
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Data anggaran tidak dapat dimuat: $error';
      });
    }
  }

  int _spentFor(String category) => _transactions
      .where(
        (item) =>
            item.amount < 0 &&
            item.category == category &&
            item.date.month == _month &&
            item.date.year == _year,
      )
      .fold(0, (total, item) => total + item.amount.abs());

  Future<void> _editBudget([Map<String, Object?>? budget]) async {
    final result = await showDialog<_BudgetInput>(
      context: context,
      builder: (_) => _AddBudgetDialog(
        categories: _categories.map((row) => row['name'] as String).toList(),
        initial: budget,
      ),
    );
    if (result == null || !mounted) return;
    try {
      if (budget == null) {
        await AppDatabase.instance.insertBudget({
          'category': result.category,
          'amount': result.amount,
          'month': _month,
          'year': _year,
        });
      } else {
        await AppDatabase.instance.updateBudget(budget['id'] as int, {
          'category': result.category,
          'amount': result.amount,
        });
      }
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      _message('Anggaran tidak dapat disimpan: $error');
    }
  }

  Future<void> _deleteBudget(Map<String, Object?> budget) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus anggaran?'),
        content: Text('Anggaran ${budget['category']} akan dihapus.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await AppDatabase.instance.deleteBudget(budget['id'] as int);
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      _message('Anggaran tidak dapat dihapus: $error');
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          const _TopTitle('Anggaran'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButton<int>(
                    isExpanded: true,
                    value: _month,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (var month = 1; month <= 12; month++)
                        DropdownMenuItem(
                          value: month,
                          child: Text(_fullMonthName(month)),
                        ),
                    ],
                    onChanged: (month) {
                      if (month == null) return;
                      setState(() {
                        _month = month;
                        _loading = true;
                      });
                      _load();
                    },
                  ),
                ),
                const SizedBox(width: 14),
                DropdownButton<int>(
                  value: _year,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (
                      var year = DateTime.now().year - 5;
                      year <= DateTime.now().year + 1;
                      year++
                    )
                      DropdownMenuItem(value: year, child: Text('$year')),
                  ],
                  onChanged: (year) {
                    if (year == null) return;
                    setState(() {
                      _year = year;
                      _loading = true;
                    });
                    _load();
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          TextButton(
                            onPressed: () {
                              setState(() => _loading = true);
                              _load();
                            },
                            child: const Text('Coba lagi'),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(19, 10, 19, 24),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: _paleBlue,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Total Anggaran'),
                            const SizedBox(height: 7),
                            Text(
                              _rupiah(_budgetTotal),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 15),
                            LinearProgressIndicator(
                              value: _budgetTotal == 0
                                  ? 0
                                  : (_spentTotal / _budgetTotal).clamp(
                                      0.0,
                                      1.0,
                                    ),
                              minHeight: 9,
                              borderRadius: const BorderRadius.all(
                                Radius.circular(8),
                              ),
                              color: _blue,
                              backgroundColor: Colors.white,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _budgetTotal == 0
                                      ? 'Belum ada anggaran'
                                      : '${_rupiah((_budgetTotal - _spentTotal).clamp(0, _budgetTotal))} tersisa',
                                  style: const TextStyle(
                                    color: Color(0xFF287FB2),
                                    fontSize: 11,
                                  ),
                                ),
                                Text(
                                  _budgetTotal == 0
                                      ? '0%'
                                      : '${(_spentTotal * 100 / _budgetTotal).round()}%',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(0, 22, 0, 8),
                        child: Text(
                          'Kategori Anggaran',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (_budgets.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 22),
                          child: Text(
                            'Belum ada anggaran untuk bulan ini.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      for (final budget in _budgets)
                        _BudgetCategory(
                          title: budget['category'] as String,
                          budget: budget['amount'] as int,
                          spent: _spentFor(budget['category'] as String),
                          icon: _iconForCategory(budget['category'] as String),
                          onEdit: () => _editBudget(budget),
                          onDelete: () => _deleteBudget(budget),
                        ),
                      const SizedBox(height: 22),
                      Center(
                        child: FilledButton.icon(
                          onPressed: _categories.isEmpty ? null : _editBudget,
                          icon: const Icon(Icons.add),
                          label: const Text('Tambah Anggaran'),
                          style: FilledButton.styleFrom(
                            backgroundColor: _paleBlue,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 28,
                              vertical: 14,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    ),
  );

  String _rupiah(int amount) => 'Rp ${amount.abs()}'.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );

  IconData _iconForCategory(String name) {
    final category = _categories.where((row) => row['name'] == name);
    if (category.isEmpty) return Icons.category_outlined;
    return _iconFromCode(category.first['icon_code'] as int);
  }
}

String _fullMonthName(int month) => const [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
][month - 1];

class _BudgetCategory extends StatelessWidget {
  const _BudgetCategory({
    required this.title,
    required this.budget,
    required this.spent,
    required this.icon,
    required this.onEdit,
    required this.onDelete,
  });

  final String title;
  final int budget;
  final int spent;
  final IconData icon;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  String _rupiah(int amount) => 'Rp ${amount.abs()}'.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );

  @override
  Widget build(BuildContext context) {
    final progress = budget == 0 ? 0.0 : (spent / budget).clamp(0.0, 1.0);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: _paleBlue,
        child: Icon(icon, color: Colors.black, size: 18),
      ),
      title: Text(title, style: const TextStyle(fontSize: 12)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_rupiah(spent)} / ${_rupiah(budget)}',
            style: const TextStyle(fontSize: 10, color: Colors.black54),
          ),
          LinearProgressIndicator(
            value: progress,
            minHeight: 4,
            borderRadius: const BorderRadius.all(Radius.circular(4)),
            color: _blue,
            backgroundColor: Colors.blueGrey.shade100,
          ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${budget == 0 ? 0 : (spent * 100 / budget).round()}%',
            style: const TextStyle(fontSize: 10),
          ),
          PopupMenuButton<String>(
            tooltip: 'Aksi anggaran',
            onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'edit', child: Text('Ubah')),
              PopupMenuItem(value: 'delete', child: Text('Hapus')),
            ],
          ),
        ],
      ),
    );
  }
}

class _BudgetInput {
  const _BudgetInput(this.category, this.amount);

  final String category;
  final int amount;
}

class _AddBudgetDialog extends StatefulWidget {
  const _AddBudgetDialog({required this.categories, this.initial});

  final List<String> categories;
  final Map<String, Object?>? initial;

  @override
  State<_AddBudgetDialog> createState() => _AddBudgetDialogState();
}

class _AddBudgetDialogState extends State<_AddBudgetDialog> {
  final _amount = TextEditingController();
  String? _category;
  String? _error;

  @override
  void initState() {
    super.initState();
    _category =
        widget.initial?['category'] as String? ??
        (widget.categories.isEmpty ? null : widget.categories.first);
    final amount = widget.initial?['amount'] as int?;
    if (amount != null) {
      _amount.text = amount.toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => '.',
      );
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final amount = int.tryParse(_amount.text.replaceAll(RegExp(r'\D'), ''));
    if (_category == null || amount == null || amount <= 0) {
      setState(() => _error = 'Pilih kategori dan isi anggaran yang valid.');
      return;
    }
    Navigator.pop(context, _BudgetInput(_category!, amount));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.initial == null ? 'Tambah Anggaran' : 'Edit Anggaran'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField<String>(
          initialValue: _category,
          decoration: const InputDecoration(labelText: 'Kategori'),
          items: [
            for (final category in widget.categories)
              DropdownMenuItem(value: category, child: Text(category)),
          ],
          onChanged: (value) => setState(() => _category = value),
        ),
        TextField(
          controller: _amount,
          keyboardType: TextInputType.number,
          inputFormatters: [_ThousandsSeparatorFormatter()],
          decoration: const InputDecoration(labelText: 'Batas anggaran (Rp)'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(onPressed: _save, child: const Text('Simpan')),
    ],
  );
}

class _ReportPage extends StatefulWidget {
  const _ReportPage({required this.items});
  final List<_Transaction> items;

  @override
  State<_ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<_ReportPage> {
  int _range = 0;

  DateTime get _now => DateTime.now();

  List<_Transaction> get _filteredItems => widget.items.where((item) {
    if (_range == 0) {
      return item.date.month == _now.month && item.date.year == _now.year;
    }
    if (_range == 1) {
      final start = DateTime(_now.year, _now.month - 2);
      final end = DateTime(_now.year, _now.month + 1);
      return !item.date.isBefore(start) && item.date.isBefore(end);
    }
    return item.date.year == _now.year;
  }).toList();

  int get _income => _filteredItems
      .where((item) => item.amount > 0)
      .fold(0, (sum, item) => sum + item.amount);
  int get _expense => _filteredItems
      .where((item) => item.amount < 0)
      .fold(0, (sum, item) => sum + item.amount.abs());

  Map<String, int> get _expensesByCategory {
    final categories = <String, int>{};
    for (final item in _filteredItems.where((item) => item.amount < 0)) {
      categories.update(
        item.category,
        (value) => value + item.amount.abs(),
        ifAbsent: () => item.amount.abs(),
      );
    }
    return categories;
  }

  List<_ChartBucket> get _chartBuckets {
    final buckets = <_ChartBucket>[];
    if (_range == 0) {
      final totals = List<int>.filled(5, 0);
      for (final item in _filteredItems.where((item) => item.amount < 0)) {
        totals[(item.date.day - 1) ~/ 7] += item.amount.abs();
      }
      const labels = ['1–7', '8–14', '15–21', '22–28', '29–31'];
      return [
        for (var index = 0; index < totals.length; index++)
          _ChartBucket(labels[index], totals[index]),
      ];
    }
    final count = _range == 1 ? 3 : 12;
    for (var index = 0; index < count; index++) {
      final month = _range == 1
          ? DateTime(_now.year, _now.month - 2 + index)
          : DateTime(_now.year, index + 1);
      final amount = _filteredItems
          .where(
            (item) =>
                item.amount < 0 &&
                item.date.month == month.month &&
                item.date.year == month.year,
          )
          .fold(0, (sum, item) => sum + item.amount.abs());
      buckets.add(_ChartBucket(_shortMonthName(month.month), amount));
    }
    return buckets;
  }

  String _money(int value) => 'Rp ${value.abs()}'.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );

  String get _periodLabel => switch (_range) {
    0 => '${_fullMonthName(_now.month)} ${_now.year}',
    1 =>
      '${_shortMonthName(DateTime(_now.year, _now.month - 2).month)} – ${_shortMonthName(_now.month)} ${_now.year}',
    _ => 'Tahun ${_now.year}',
  };

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
    children: [
      Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 27),
        color: _paleBlue,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Laporan Keuangan',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              _periodLabel,
              style: const TextStyle(color: Colors.black54, fontSize: 13),
            ),
            const SizedBox(height: 15),
            Row(
              children: [
                for (var index = 0; index < 3; index++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: index == 2 ? 0 : 7),
                      child: _ReportRange(
                        label: ['Bulan', '3 Bulan', 'Tahun'][index],
                        active: _range == index,
                        onTap: () => setState(() => _range = index),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _ReportCard(
                    label: 'Pemasukan',
                    value: _money(_income),
                    color: _green,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ReportCard(
                    label: 'Pengeluaran',
                    value: _money(_expense),
                    color: _red,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 0),
        child: Text(
          'Grafik Pengeluaran',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
      if (_filteredItems.isEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Text(
            'Belum ada transaksi pada periode ini.',
            textAlign: TextAlign.center,
          ),
        )
      else
        _ReportBarChart(buckets: _chartBuckets),
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 14),
        child: Text(
          'Per Kategori',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
      for (final entry
          in _expensesByCategory.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value)))
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _ReportLine(
            label: entry.key,
            value: _money(entry.value),
            color: const [
              Color(0xFFD4E7F7),
              Color(0xFFD4EFEC),
              Color(0xFFFAE6D8),
              Color(0xFFF2D7F6),
              Color(0xFFE1E5EC),
            ][_expensesByCategory.keys.toList().indexOf(entry.key) % 5],
          ),
        ),
      if (_expensesByCategory.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: _ReportLine(
            label: 'Belum ada pengeluaran',
            value: 'Rp 0',
            color: Color(0xFFE1E5EC),
          ),
        ),
    ],
  );
}

class _ReportRange extends StatelessWidget {
  const _ReportRange({
    required this.label,
    required this.active,
    required this.onTap,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      height: 31,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active ? _blue : Colors.white,
        border: Border.all(color: active ? _blue : const Color(0xFFA8B9C6)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          color: active ? Colors.white : Colors.black,
        ),
      ),
    ),
  );
}

class _ChartBucket {
  const _ChartBucket(this.label, this.amount);

  final String label;
  final int amount;
}

class _ReportBarChart extends StatelessWidget {
  const _ReportBarChart({required this.buckets});

  final List<_ChartBucket> buckets;

  @override
  Widget build(BuildContext context) {
    final maximum = buckets.fold<int>(
      0,
      (value, bucket) => math.max(value, bucket.amount),
    );
    return SizedBox(
      height: 165,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var index = 0; index < buckets.length; index++)
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      height: maximum == 0
                          ? 2
                          : math.max(2, buckets[index].amount / maximum * 108),
                      width: 20,
                      decoration: BoxDecoration(
                        color: index.isEven ? _paleBlue : _blue,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      buckets[index].label,
                      style: const TextStyle(fontSize: 9),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _shortMonthName(int month) => const [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
][month - 1];

class _ReportLine extends StatelessWidget {
  const _ReportLine({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Container(width: 8, height: 34, color: color),
        const SizedBox(width: 12),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
        Text(value, style: const TextStyle(fontSize: 13)),
      ],
    ),
  );
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    color: Colors.white,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 8),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ],
    ),
  );
}

class _ProfilePage extends StatefulWidget {
  const _ProfilePage({
    required this.profile,
    required this.loginEnabled,
    required this.onLoginSettingChanged,
    required this.onLockNow,
    required this.onLogout,
    required this.onProfileChanged,
    required this.onDeleteAccount,
  });

  final Map<String, Object?> profile;
  final bool loginEnabled;
  final ValueChanged<bool>? onLoginSettingChanged;
  final VoidCallback? onLockNow;
  final VoidCallback onLogout;
  final Future<void> Function(String field, String value) onProfileChanged;
  final Future<void> Function() onDeleteAccount;

  @override
  State<_ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<_ProfilePage> {
  Future<void> _editProfile(String field, String label, String value) async {
    final edited = field == 'gender'
        ? await showDialog<String>(
            context: context,
            builder: (dialogContext) => SimpleDialog(
              title: Text(label),
              children: [
                for (final option in [
                  'Pria',
                  'Wanita',
                  'Tidak ingin menyebutkan',
                ])
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(dialogContext, option),
                    child: Text(option),
                  ),
              ],
            ),
          )
        : await showDialog<String>(
            context: context,
            builder: (_) => _ProfileEditDialog(value: value),
          );
    if (edited == null || !mounted) return;
    await widget.onProfileChanged(field, edited);
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus akun CatatUang?'),
        content: const Text(
          'Semua transaksi, anggaran, kategori, dan foto struk akan dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus Akun'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await widget.onDeleteAccount();
  }

  @override
  Widget build(BuildContext context) {
    final nickname =
        widget.profile['nickname'] as String? ??
        widget.profile['full_name'] as String? ??
        '';
    final gender = widget.profile['gender'] as String? ?? '';
    final phone = widget.profile['phone'] as String? ?? '';
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const _TopTitle('Profil'),
        const SizedBox(height: 28),
        Center(
          child: Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.black),
            ),
            child: const Icon(Icons.person_outline, size: 46),
          ),
        ),
        const SizedBox(height: 28),
        _profileRow('Nama panggilan', nickname, field: 'nickname'),
        _profileRow(
          'Jenis kelamin',
          gender.isEmpty ? 'Belum diisi' : gender,
          field: 'gender',
        ),
        _profileRow('Nomor HP', phone, editable: false),
        const SizedBox(height: 12),
        SwitchListTile.adaptive(
          value: widget.loginEnabled,
          onChanged: widget.onLoginSettingChanged,
          title: const Text('Aktifkan fitur login'),
          subtitle: Text(
            widget.loginEnabled
                ? 'PIN diminta saat aplikasi dibuka.'
                : 'Aplikasi langsung terbuka tanpa PIN.',
          ),
          secondary: Icon(
            widget.loginEnabled ? Icons.lock : Icons.lock_open,
            color: _blue,
          ),
        ),
        if (widget.loginEnabled)
          ListTile(
            title: const Text('Kunci aplikasi sekarang'),
            leading: const Icon(Icons.lock_outline),
            onTap: widget.onLockNow,
          ),
        const SizedBox(height: 12),
        _profileAction('Keluar', widget.onLogout),
        const SizedBox(height: 5),
        _profileAction('Hapus Akun', _confirmDelete),
      ],
    );
  }

  Widget _profileRow(
    String label,
    String value, {
    String? field,
    bool editable = true,
  }) => ListTile(
    tileColor: _paleBlue,
    dense: true,
    minTileHeight: 45,
    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
    title: Text(label, style: const TextStyle(fontSize: 13)),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: const TextStyle(fontSize: 13)),
        if (editable) const Icon(Icons.chevron_right, size: 18),
      ],
    ),
    onTap: field == null ? null : () => _editProfile(field, label, value),
  );

  Widget _profileAction(String label, VoidCallback action) => ListTile(
    tileColor: _paleBlue,
    dense: true,
    minTileHeight: 43,
    contentPadding: EdgeInsets.zero,
    title: Text(
      label,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 13),
    ),
    onTap: action,
  );
}

class _ProfileEditDialog extends StatefulWidget {
  const _ProfileEditDialog({required this.value});

  final String value;

  @override
  State<_ProfileEditDialog> createState() => _ProfileEditDialogState();
}

class _ProfileEditDialogState extends State<_ProfileEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nama panggilan'),
    content: Form(
      key: _formKey,
      child: TextFormField(
        controller: _controller,
        textCapitalization: TextCapitalization.words,
        validator: (value) => value == null || value.trim().isEmpty
            ? 'Nama panggilan wajib diisi.'
            : null,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () {
          if (_formKey.currentState!.validate()) {
            Navigator.pop(context, _controller.text.trim());
          }
        },
        child: const Text('Simpan'),
      ),
    ],
  );
}
