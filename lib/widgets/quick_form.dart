import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/api_models.dart';
import '../utils/thai_date.dart';
import 'farmer_ui.dart';

/// Action chosen on the post-save sheet.
enum QuickSavedAction { again, view }

/// Push a full-screen quick form route (used by all quick-entry forms).
Future<T?> showQuickPage<T>(BuildContext context, Widget page) => Navigator.of(
  context,
).push<T>(MaterialPageRoute<T>(builder: (_) => page, fullscreenDialog: true));

/// Full-screen quick form shell: gradient context header, scrollable body,
/// sticky submit footer above the keyboard.
class QuickFormFrame extends StatelessWidget {
  const QuickFormFrame({
    super.key,
    required this.title,
    required this.contextIcon,
    required this.contextLabel,
    required this.contextValue,
    required this.submitLabel,
    required this.onSubmit,
    required this.children,
    this.onContextTap,
    this.contextAccent = false,
    this.footerCaption,
    this.saving = false,
    this.onBack,
  });

  final String title;
  final IconData contextIcon;
  final String contextLabel;
  final String contextValue;
  final VoidCallback? onContextTap;
  final bool contextAccent;
  final List<Widget> children;
  final String submitLabel;
  final String? footerCaption;
  final bool saving;
  final VoidCallback onSubmit;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: contextAccent
              ? kAmberSoft.withValues(alpha: 0.85)
              : Colors.white.withValues(alpha: 0.16),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(contextIcon, size: 16, color: Colors.white),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  contextLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.80),
                    fontSize: 10.4,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
                Text(
                  contextValue,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: contextAccent
                        ? const Color(0xFFFFE2A8)
                        : Colors.white,
                    fontSize: 13.3,
                    fontWeight: FontWeight.w800,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          if (onContextTap != null)
            const Icon(
              Icons.expand_more_rounded,
              color: Colors.white,
              size: 21,
            ),
        ],
      ),
    );

    return PopScope(
      canPop: true,
      child: Scaffold(
        body: Column(
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: kHeroGradient,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(26),
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'ย้อนกลับ',
                            onPressed:
                                onBack ?? () => Navigator.maybePop(context),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 0, 0),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: onContextTap,
                            child: chip,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: kLineSoft)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (footerCaption != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: Text(
                            footerCaption!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11.4,
                              color: kMuted,
                              height: 1.4,
                            ),
                          ),
                        ),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton(
                          onPressed: saving ? null : onSubmit,
                          style: FilledButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          child: saving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  submitLabel,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Section label + optional hint + content.
class QuickSection extends StatelessWidget {
  const QuickSection({
    super.key,
    required this.label,
    required this.child,
    this.hint,
    this.trailing,
  });

  final String label;
  final String? hint;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 15),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: kText,
                  height: 1.35,
                ),
              ),
            ),
            if (trailing != null) trailing!,
            if (hint != null)
              Text(
                hint!,
                style: const TextStyle(
                  fontSize: 11.3,
                  color: kMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}

class QuickChipButton extends StatelessWidget {
  const QuickChipButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? kGreen800 : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? kGreen800 : kLine),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: selected ? Colors.white : kMuted),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? Colors.white : kText,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A wrapped row of single-select chips.
class QuickChips extends StatelessWidget {
  const QuickChips({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<String> options;
  final String? value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final o in options)
        QuickChipButton(
          label: o,
          selected: o == value,
          onTap: () => onChanged(o),
        ),
    ],
  );
}

/// Yesterday / Today / pick-date shortcut chips.
class QuickDateChips extends StatelessWidget {
  const QuickDateChips({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _pick(BuildContext context) async {
    final d = await showDatePicker(
      context: context,
      initialDate: value,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) onChanged(d);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final isToday = _sameDay(value, today);
    final isYesterday = _sameDay(value, yesterday);
    final isCustom = !isToday && !isYesterday;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        QuickChipButton(
          label: 'เมื่อวาน',
          selected: isYesterday,
          onTap: () => onChanged(yesterday),
        ),
        QuickChipButton(
          label: 'วันนี้',
          selected: isToday,
          onTap: () => onChanged(today),
        ),
        QuickChipButton(
          label: isCustom ? ThaiDate.format(value) : 'เลือกวันที่',
          icon: Icons.event_rounded,
          selected: isCustom,
          onTap: () => _pick(context),
        ),
      ],
    );
  }
}

/// Big money amount input.
class QuickAmountField extends StatelessWidget {
  const QuickAmountField({
    super.key,
    required this.controller,
    this.validator,
    this.label = 'จำนวนเงิน',
    this.errorText,
    this.onChanged,
  });

  final TextEditingController controller;
  final String? Function(String?)? validator;
  final String label;
  final String? errorText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
    validator: validator,
    onChanged: onChanged,
    style: const TextStyle(
      fontSize: 26,
      fontWeight: FontWeight.w800,
      color: kInk,
      letterSpacing: -0.3,
    ),
    decoration: InputDecoration(
      labelText: label,
      hintText: '0',
      errorText: errorText,
      suffixText: 'บาท',
      suffixStyle: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: kMuted,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
  );
}

/// Collapsible optional-details block inside a quick form.
class QuickExpander extends StatelessWidget {
  const QuickExpander({
    super.key,
    required this.title,
    required this.expanded,
    required this.onToggle,
    required this.child,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 15),
    child: Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
                child: Row(
                  children: [
                    Icon(
                      expanded
                          ? Icons.expand_less_rounded
                          : Icons.add_circle_outline_rounded,
                      size: 18,
                      color: kGreen700,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: kInk,
                              height: 1.3,
                            ),
                          ),
                          if (subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Text(
                                subtitle!,
                                style: const TextStyle(
                                  fontSize: 11.3,
                                  color: kMuted,
                                  height: 1.4,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: child,
            ),
        ],
      ),
    ),
  );
}

/// Thin amber banner shown when a draft was restored.
class QuickDraftBanner extends StatelessWidget {
  const QuickDraftBanner({super.key, required this.onClear});
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(11, 6, 6, 6),
    decoration: BoxDecoration(
      color: kAmberSoft,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        const Icon(Icons.history_rounded, size: 16, color: kAmberInk),
        const SizedBox(width: 7),
        const Expanded(
          child: Text(
            'กู้ฉบับร่างล่าสุดให้แล้ว',
            style: TextStyle(
              fontSize: 11.8,
              fontWeight: FontWeight.w600,
              color: kAmber,
              height: 1.35,
            ),
          ),
        ),
        TextButton(
          onPressed: onClear,
          style: TextButton.styleFrom(
            foregroundColor: kAmber,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text('เริ่มใหม่', style: TextStyle(fontSize: 11.5)),
        ),
      ],
    ),
  );
}

/// Post-save sheet: "บันทึกต่อ" / "ดูรายการ".
Future<QuickSavedAction> showQuickSavedSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  bool canContinue = true,
}) async {
  final res = await showModalBottomSheet<QuickSavedAction>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: kGreenSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: kGreen800,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: kInk,
                height: 1.35,
              ),
            ),
            if (subtitle != null && subtitle.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: kMuted,
                    height: 1.45,
                  ),
                ),
              ),
            const SizedBox(height: 18),
            if (canContinue) ...[
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: () => Navigator.pop(sheet, QuickSavedAction.again),
                  child: const Text(
                    'บันทึกต่อ',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(sheet, QuickSavedAction.view),
                child: Text(
                  canContinue ? 'ดูรายการ' : 'เรียบร้อย',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  return res ?? QuickSavedAction.view;
}

/// Cycle picker sheet. Returns a cycle id, `''` for "ไม่ระบุรอบ", or null if cancelled.
Future<String?> pickCycleId(
  BuildContext context, {
  required List<ProductionCycle> cycles,
  String? selectedId,
  bool allowNone = false,
  String title = 'เลือกรอบการผลิต',
}) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheet).size.height * 0.72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: kInk,
                ),
              ),
            ),
            if (allowNone)
              _cycleTile(
                sheet,
                value: '',
                icon: Icons.layers_clear_outlined,
                title: 'ไม่ระบุรอบ (ทั่วไป)',
                subtitle: 'บันทึกเป็นรายการส่วนกลางของฟาร์ม',
                selected: selectedId == null,
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final c in cycles)
                    _cycleTile(
                      sheet,
                      value: c.id,
                      icon: Icons.agriculture_outlined,
                      title: c.name,
                      subtitle:
                          '${c.plotName} • ${c.cropType}${c.status == 'active' ? ' • กำลังปลูก' : ''}',
                      selected: selectedId == c.id,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}

Widget _cycleTile(
  BuildContext sheet, {
  required String value,
  required IconData icon,
  required String title,
  required String subtitle,
  required bool selected,
}) => ListTile(
  onTap: () => Navigator.pop(sheet, value),
  leading: FarmerSquareIcon(
    icon: icon,
    bg: selected ? kGreen800 : kGreenSoft,
    fg: selected ? Colors.white : kGreen800,
  ),
  title: Text(
    title,
    style: TextStyle(
      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
      color: kInk,
    ),
  ),
  subtitle: Text(subtitle),
  trailing: selected
      ? const Icon(Icons.check_circle_rounded, color: kGreen800, size: 20)
      : null,
);

/// Convenience accessor for the optional [ActiveCycleController].
T? maybeRead<T>(BuildContext context) {
  try {
    return Provider.of<T>(context, listen: false);
  } catch (_) {
    return null;
  }
}
