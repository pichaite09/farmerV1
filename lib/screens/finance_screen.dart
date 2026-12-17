import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../utils/thai_date.dart';
import '../models/api_models.dart';
import '../services/api_session.dart';
import '../services/offline_queue.dart' show OfflineQueuedException;
import '../services/quick_draft.dart';
import '../providers/active_cycle.dart';
import '../widgets/farmer_ui.dart';
import '../widgets/quick_form.dart';

String _day(DateTime d) => d.toIso8601String().split('T').first;
final _thousands = NumberFormat('#,##0.##', 'en');
String _money(dynamic v) {
  final n = v is num ? v : num.tryParse('${v ?? ''}');
  return n == null ? '${v ?? 0}' : _thousands.format(n);
}

Future<bool> _confirm(BuildContext c, String m) => showDialog<bool>(
  context: c,
  builder: (x) => AlertDialog(
    title: const Text('ยืนยันการลบ'),
    content: Text(m),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(x, false),
        child: const Text('ยกเลิก'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(x, true),
        child: const Text('ลบ'),
      ),
    ],
  ),
).then((v) => v ?? false);

Future<bool?> showNewTransactionDialog(
  BuildContext context, {
  String? initialCycleId,
  String? prefillItem,
  String? initialType,
}) async {
  final api = context.read<ApiSession>().api;
  final cycles = await api.cycles();
  final cats = await api.categories();
  if (!context.mounted) return false;
  final activeId =
      initialCycleId ?? maybeRead<ActiveCycleController>(context)?.active?.id;
  final res = await showQuickPage<bool>(
    context,
    _TxDialog(
      cycles: cycles,
      income: cats.incomeCategories,
      expense: cats.expenseCategories,
      initialCycleId: activeId,
      prefillItem: prefillItem,
      initialType: initialType,
    ),
  );
  return res ?? false;
}

class FinanceScreen extends StatelessWidget {
  const FinanceScreen({super.key});
  @override
  Widget build(BuildContext c) => DefaultTabController(
    length: 2,
    child: Column(
      children: [
        const FarmerTabBar(
          tabs: [
            Tab(
              height: 36,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.list_alt, size: 16),
                  SizedBox(width: 6),
                  Text('รายการ'),
                ],
              ),
            ),
            Tab(
              height: 36,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.insights, size: 16),
                  SizedBox(width: 6),
                  Text('สรุปผล'),
                ],
              ),
            ),
          ],
        ),
        Expanded(
          child: const TabBarView(
            children: [TransactionsScreen(), SummaryScreen()],
          ),
        ),
      ],
    ),
  );
}

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});
  @override
  State<TransactionsScreen> createState() => _TransactionsState();
}

class _TransactionsState extends State<TransactionsScreen> {
  late Future<List<FarmerTransaction>> f;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => f = context.read<ApiSession>().api.transactions();
  void _refresh() => setState(_load);
  Future<void> _form({FarmerTransaction? item}) async {
    final a = context.read<ApiSession>().api;
    final cs = await a.cycles();
    final cats = await a.categories();
    if (!mounted) return;
    final activeId = item == null
        ? maybeRead<ActiveCycleController>(context)?.active?.id
        : null;
    final ok = await showQuickPage<bool>(
      context,
      _TxDialog(
        transaction: item,
        cycles: cs,
        income: cats.incomeCategories,
        expense: cats.expenseCategories,
        initialCycleId: activeId,
      ),
    );
    if (ok == true) _refresh();
  }

  @override
  Widget build(BuildContext c) => FutureBuilder<List<FarmerTransaction>>(
    future: f,
    builder: (c, s) {
      if (s.hasError) return Center(child: Text('โหลดไม่สำเร็จ: ${s.error}'));
      if (!s.hasData) return const Center(child: CircularProgressIndicator());
      final xs = s.data!;
      return Scaffold(
        floatingActionButton: FloatingActionButton(
          onPressed: () => _form(),
          child: const Icon(Icons.add),
        ),
        body: xs.isEmpty
            ? FarmerEmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'ยังไม่มีรายการ',
                subtitle: 'กดปุ่ม + เพื่อเพิ่มรายการการเงิน',
                actionLabel: 'เพิ่มรายการ',
                onAction: () => _form(),
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                itemCount: xs.length,
                itemBuilder: (_, i) {
                  final x = xs[i];
                  final inc = x.type == 'income';
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: FarmerSquareIcon(
                        icon: inc
                            ? Icons.arrow_downward_rounded
                            : Icons.arrow_upward_rounded,
                        bg: inc ? kGreenSoft : kRedSoft,
                        fg: inc ? const Color(0xFF0F7C51) : kRed,
                      ),
                      title: Text(x.item),
                      subtitle: Text(
                        '${x.category} • ${ThaiDate.format(x.date)}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${inc ? '+' : '-'}${_money(x.amount)} บาท',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: inc ? const Color(0xFF0F7C51) : kRed,
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (v) async {
                              if (v == 'edit') _form(item: x);
                              if (v == 'delete' &&
                                  await _confirm(c, 'ลบรายการ ${x.item}?')) {
                                try {
                                  await c.read<ApiSession>().api.delete(
                                    '/transactions/${x.id}',
                                  );
                                  _refresh();
                                } catch (e) {
                                  if (mounted)
                                    ScaffoldMessenger.of(c).showSnackBar(
                                      SnackBar(
                                        content: Text('ลบไม่สำเร็จ: $e'),
                                      ),
                                    );
                                }
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Text('แก้ไข'),
                              ),
                              PopupMenuItem(value: 'delete', child: Text('ลบ')),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      );
    },
  );
}

class _TxDialog extends StatefulWidget {
  final FarmerTransaction? transaction;
  final List<ProductionCycle> cycles;
  final List<String> income, expense;
  final String? initialCycleId;
  final String? prefillItem;
  final String? initialType;
  const _TxDialog({
    this.transaction,
    required this.cycles,
    required this.income,
    required this.expense,
    this.initialCycleId,
    this.prefillItem,
    this.initialType,
  });
  @override
  State<_TxDialog> createState() => _TxDialogState();
}

class _TxDialogState extends State<_TxDialog> {
  static const _draftKey = 'money';
  late TextEditingController item, amount;
  late final DraftWriter _draft;
  late String type;
  String? category, cycle;
  late DateTime date;
  bool saving = false;
  bool _draftRestored = false;
  bool _savedAny = false;
  String? _itemError, _amountError, _categoryError;

  @override
  void initState() {
    super.initState();
    final t = widget.transaction;
    final initType = widget.initialType;
    type =
        t?.type ??
        ((initType == 'income' || initType == 'expense')
            ? initType!
            : 'expense');
    item = TextEditingController(text: t?.item ?? widget.prefillItem ?? '');
    amount = TextEditingController(text: t == null ? '' : t.amount.toString());
    date = t?.date ?? DateTime.now();
    final preferredCycle = t?.cycleId ?? widget.initialCycleId;
    cycle =
        (preferredCycle != null &&
            widget.cycles.any((c) => c.id == preferredCycle))
        ? preferredCycle
        : (t == null && widget.initialCycleId == null ? null : t?.cycleId);
    final xs = type == 'income' ? widget.income : widget.expense;
    category = xs.contains(t?.category)
        ? t!.category
        : (xs.isEmpty ? null : xs.first);
    _draft = DraftWriter(_draftKey);
    if (t == null) {
      item.addListener(_touchDraft);
      amount.addListener(_touchDraft);
      _restoreDraft();
    }
  }

  Future<void> _restoreDraft() async {
    if (widget.prefillItem != null) {
      // Prefill from a completed task wins over a stale draft.
      _draft.enabled = true;
      return;
    }
    final d = await QuickDraft.load(_draftKey);
    if (!mounted) return;
    if (d != null) {
      final savedType = d['type'];
      if (savedType == 'income' || savedType == 'expense') {
        type = savedType as String;
      }
      final savedCat = d['category'];
      final xs = type == 'income' ? widget.income : widget.expense;
      category = xs.contains(savedCat) ? savedCat as String : category;
      item.text = (d['item'] as String?) ?? '';
      amount.text = (d['amount'] as String?) ?? '';
      final savedCycle = d['cycleId'];
      cycle =
          (savedCycle is String && widget.cycles.any((c) => c.id == savedCycle))
          ? savedCycle
          : cycle;
      date = DateTime.tryParse((d['date'] as String?) ?? '') ?? date;
      _draftRestored = true;
    }
    _draft.enabled = true;
  }

  @override
  void dispose() {
    if (widget.transaction == null) {
      item.removeListener(_touchDraft);
      amount.removeListener(_touchDraft);
      _draft.dispose();
    }
    item.dispose();
    amount.dispose();
    super.dispose();
  }

  Map<String, dynamic> _draftMap() => {
    'type': type,
    'item': item.text,
    'amount': amount.text,
    'category': category,
    'cycleId': cycle,
    'date': date.toIso8601String(),
  };

  void _touchDraft() => _draft.schedule(_draftMap);

  Future<void> _pickCycle() async {
    final v = await pickCycleId(
      context,
      cycles: widget.cycles,
      selectedId: cycle,
      allowNone: true,
    );
    if (v == null) return;
    setState(() => cycle = v.isEmpty ? null : v);
    _touchDraft();
  }

  Future<void> _resetForm({bool removeDraft = true}) async {
    if (removeDraft) await _draft.clear();
    _draft.reset();
    _draft.enabled = widget.transaction == null;
    if (!mounted) return;
    setState(() {
      item.clear();
      amount.clear();
      _itemError = null;
      _amountError = null;
      _categoryError = null;
      _draftRestored = false;
    });
  }

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final itemText = item.text.trim();
    final n = double.tryParse(amount.text.trim());
    setState(() {
      _itemError = itemText.isEmpty ? 'กรอกชื่อรายการ' : null;
      _amountError = (n == null || n <= 0) ? 'กรอกจำนวนเงินมากกว่า 0' : null;
      _categoryError = category == null ? 'เลือกหมวดหมู่' : null;
    });
    if (_itemError != null || _amountError != null || _categoryError != null) {
      return;
    }
    setState(() => saving = true);
    final b = {
      'type': type,
      'category': category,
      'item': itemText,
      'amount': n,
      'date': _day(date),
      'cycleId': cycle,
    };
    final messenger = ScaffoldMessenger.of(context);
    try {
      final a = context.read<ApiSession>().api;
      if (widget.transaction == null) {
        await a.createTransaction(b);
      } else {
        await a.updateTransaction(widget.transaction!.id, b);
      }
      await _draft.clear();
      _savedAny = true;
      if (!mounted) return;
      setState(() => saving = false);
      final cyc = widget.cycles.where((c) => c.id == cycle).firstOrNull;
      final action = await showQuickSavedSheet(
        context,
        title: widget.transaction == null
            ? 'บันทึกรายการแล้ว'
            : 'อัปเดตรายการแล้ว',
        subtitle:
            '${type == 'income' ? 'รายรับ' : 'รายจ่าย'} • ${_money(n)} บาท\n${category ?? ''}${cyc == null ? ' • ไม่ระบุรอบ' : ' • ${cyc.plotName} • ${cyc.name}'} • ${ThaiDate.format(date)}',
        canContinue: widget.transaction == null,
      );
      if (!mounted) return;
      if (action == QuickSavedAction.again && widget.transaction == null) {
        await _resetForm(removeDraft: false);
      } else {
        Navigator.pop(context, true);
      }
    } on OfflineQueuedException {
      await _draft.clear();
      _savedAny = true;
      if (!mounted) return;
      Navigator.pop(context, true);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('ออฟไลน์: บันทึกรายการเข้าคิวแล้ว จะซิงค์เมื่อออนไลน์'),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        messenger.showSnackBar(SnackBar(content: Text('บันทึกไม่สำเร็จ: $e')));
      }
      return;
    } finally {
      if (mounted && saving) setState(() => saving = false);
    }
  }

  Widget _typeSwitch() {
    Widget seg(String v, String label, Color fg) {
      final sel = type == v;
      return Expanded(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(11),
            onTap: () {
              if (type == v) return;
              setState(() {
                type = v;
                final cs = type == 'income' ? widget.income : widget.expense;
                if (!cs.contains(category)) {
                  category = cs.isEmpty ? null : cs.first;
                }
                _categoryError = null;
              });
              _touchDraft();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: sel ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
                boxShadow: sel
                    ? const [
                        BoxShadow(
                          color: Color(0x14093F25),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                  color: sel ? fg : kMuted,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: kGreen25,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kLine),
      ),
      child: Row(
        children: [
          seg('expense', 'รายจ่าย', kRed),
          const SizedBox(width: 4),
          seg('income', 'รายรับ', kGreen800),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final xs = type == 'income' ? widget.income : widget.expense;
    final cyc = widget.cycles.where((x) => x.id == cycle).firstOrNull;
    final isEdit = widget.transaction != null;
    return PopScope(
      canPop: !_savedAny,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.pop(c, true);
      },
      child: QuickFormFrame(
        title: isEdit ? 'แก้ไขรายการ' : 'บันทึกรายรับ–รายจ่าย',
        contextIcon: Icons.link_rounded,
        contextLabel: 'เกี่ยวข้องกับรอบการผลิต',
        contextValue: cyc == null
            ? 'ไม่ระบุรอบ (ทั่วไป)'
            : '${cyc.plotName} • ${cyc.name}',
        onContextTap: _pickCycle,
        submitLabel: isEdit ? 'บันทึกการแก้ไข' : 'บันทึกรายการ',
        footerCaption: isEdit
            ? null
            : 'ผูกกับรอบปัจจุบันอัตโนมัติ · แตะแถบด้านบนเพื่อเปลี่ยน',
        saving: saving,
        onSubmit: _save,
        onBack: () => Navigator.pop(c, _savedAny ? true : null),
        children: [
          if (_draftRestored) QuickDraftBanner(onClear: () => _resetForm()),
          QuickSection(label: 'ประเภทรายการ', child: _typeSwitch()),
          QuickSection(
            label: 'ชื่อรายการ',
            hint: 'จำเป็น',
            child: TextFormField(
              controller: item,
              textInputAction: TextInputAction.next,
              maxLength: 80,
              decoration: InputDecoration(
                hintText: type == 'income'
                    ? 'เช่น ขายข้าวเปลือก'
                    : 'เช่น ปุ๋ยยูเรีย 46-0-0',
                counterText: '',
                errorText: _itemError,
              ),
              onChanged: (_) {
                if (_itemError != null) setState(() => _itemError = null);
              },
            ),
          ),
          QuickSection(
            label: 'จำนวนเงิน',
            child: QuickAmountField(
              controller: amount,
              errorText: _amountError,
              label: 'จำนวนเงิน (บาท)',
            ),
          ),
          QuickSection(
            label: 'หมวดหมู่',
            hint: '${xs.length} หมวด',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (xs.isEmpty)
                  const Text(
                    'ยังไม่มีหมวดหมู่ในระบบ',
                    style: TextStyle(fontSize: 12.5, color: kMuted),
                  )
                else
                  QuickChips(
                    options: xs,
                    value: category,
                    onChanged: (v) {
                      setState(() {
                        category = v;
                        _categoryError = null;
                      });
                      _touchDraft();
                    },
                  ),
                if (_categoryError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _categoryError!,
                      style: const TextStyle(
                        fontSize: 11.6,
                        color: kRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          QuickSection(
            label: 'วันที่',
            child: QuickDateChips(
              value: date,
              onChanged: (d) {
                setState(() => date = d);
                _touchDraft();
              },
            ),
          ),
        ],
      ),
    );
  }
}

class SummaryScreen extends StatefulWidget {
  const SummaryScreen({super.key});
  @override
  State<SummaryScreen> createState() => _SummaryState();
}

double _num(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

class _SummaryState extends State<SummaryScreen> {
  String period = 'month';
  DateTime date = DateTime.now();
  late Future<Map<String, dynamic>> f;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final from = period == 'day'
        ? _day(date)
        : period == 'month'
        ? '${date.year}-${date.month.toString().padLeft(2, '0')}-01'
        : '${date.year}-01-01';
    final to = period == 'day'
        ? _day(date)
        : period == 'month'
        ? '${date.year}-${date.month.toString().padLeft(2, '0')}-${DateTime(date.year, date.month + 1, 0).day}'
        : '${date.year}-12-31';
    f = context.read<ApiSession>().api.report(
      'finance',
      query: {'from': from, 'to': to},
    );
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d != null) {
      setState(() {
        date = d;
        _load();
      });
    }
  }

  @override
  Widget build(BuildContext c) => FutureBuilder<Map<String, dynamic>>(
    future: f,
    builder: (c, s) {
      if (s.hasError) {
        return FarmerEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'โหลดสรุปไม่สำเร็จ',
          subtitle: '${s.error}',
          actionLabel: 'ลองใหม่',
          actionIcon: Icons.refresh,
          onAction: () => setState(_load),
        );
      }
      if (!s.hasData) return const Center(child: CircularProgressIndicator());
      final x = s.data!;
      final income = _num(x['income']);
      final expense = _num(x['expense']);
      final profit = _num(x['profit']);
      final cats = x['byCategory'] is List
          ? (x['byCategory'] as List)
          : const [];
      final total = cats.fold<double>(
        0,
        (a, e) => a + (e is Map ? _num(e['amount']) : 0),
      );
      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          FarmerCard(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: period,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'ช่วงเวลา',
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(value: 'day', child: Text('รายวัน')),
                      DropdownMenuItem(value: 'month', child: Text('รายเดือน')),
                      DropdownMenuItem(value: 'year', child: Text('รายปี')),
                    ],
                    onChanged: (v) {
                      if (v != null)
                        setState(() {
                          period = v;
                          _load();
                        });
                    },
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(ThaiDate.format(date)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FarmerStatTile(
                  label: 'รายรับ',
                  value: _money(income),
                  unit: 'บาท',
                  icon: Icons.arrow_downward_rounded,
                  iconColor: const Color(0xFF0F7C51),
                  valueColor: const Color(0xFF0F7C51),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FarmerStatTile(
                  label: 'รายจ่าย',
                  value: _money(expense),
                  unit: 'บาท',
                  icon: Icons.arrow_upward_rounded,
                  iconColor: kRed,
                  valueColor: kRed,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FarmerStatTile(
            label: 'กำไรสุทธิ',
            value: _money(profit),
            unit: 'บาท',
            icon: Icons.account_balance_wallet_outlined,
            note: 'รายรับ − รายจ่ายในช่วงที่เลือก',
            valueColor: profit >= 0 ? const Color(0xFF0F7C51) : kRed,
          ),
          const SizedBox(height: 12),
          FarmerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'ยอดรวมตามหมวดหมู่',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                  ),
                ),
                if (cats.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      'ยังไม่มียอดตามหมวดหมู่ในช่วงนี้',
                      style: TextStyle(fontSize: 12.5, color: kMuted),
                    ),
                  )
                else
                  for (final e in cats) _catRow(e is Map ? e : const {}, total),
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _catRow(Map<dynamic, dynamic> e, double total) {
    final label = (e['category'] ?? '').toString();
    final amount = _num(e['amount']);
    final pct = total > 0 ? amount / total : 0.0;
    final pctText = (pct * 100).round();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label.isEmpty ? 'อื่น ๆ' : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: kText,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${_money(amount)} บาท · $pctText%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: kMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          FarmerBar(value: pct),
        ],
      ),
    );
  }
}
