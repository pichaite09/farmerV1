import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────
// Farmer design tokens — ชุดเดียวกับหน้าแรก (Material 3, ธีมเขียว)
// ─────────────────────────────────────────────────────────────
const kGreen900 = Color(0xFF0E4D33);
const kGreen800 = Color(0xFF176B45);
const kGreen700 = Color(0xFF168251);
const kGreen50 = Color(0xFFEAF5EE);
const kGreen25 = Color(0xFFF3F9F5);
const kGreenSoft = Color(0xFFE7F4EC);
const kLine = Color(0xFFE3EEE7);
const kLineSoft = Color(0xFFEEF4EF);
const kInk = Color(0xFF182A21);
const kText = Color(0xFF2C4037);
const kMuted = Color(0xFF61776B);
const kSubtle = Color(0xFF93A69B);
const kRed = Color(0xFFB23B3B);
const kRedSoft = Color(0xFFFDECEC);
const kAmber = Color(0xFF8A5A12);
const kAmberSoft = Color(0xFFFFF3DC);
const kAmberInk = Color(0xFFA16C14);
const kBlue = Color(0xFF2D6FB8);
const kBlueSoft = Color(0xFFEAF1FA);
const kBarGreen = Color(0xFF3AA171);
const kHeroGradientStart = Color(0xFF0A7A4B);
const kHeroGradientEnd = Color(0xFF17995F);

const kHeroGradient = LinearGradient(
  colors: [kHeroGradientStart, kHeroGradientEnd],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

// ─────────────────────────────────────────────────────────────
// Shared widgets
// ─────────────────────────────────────────────────────────────

/// การ์ดขาวมุมมน 20px ขอบ #E3EEE7 — เหมือนการ์ดในหน้าแรก
class FarmerCard extends StatelessWidget {
  const FarmerCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin = EdgeInsets.zero,
    this.onTap,
    this.elevated = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final body = Padding(padding: padding, child: child);
    return Card(
      margin: margin,
      elevation: elevated ? 4 : 0,
      shadowColor: const Color(0x33093F25),
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: kLine),
      ),
      child: onTap == null ? body : InkWell(onTap: onTap, child: body),
    );
  }
}

/// ไอคอนสี่เหลี่ยมมน (32–34px) พื้นสีอ่อน — ใช้เป็น leading ของแถวรายการ
class FarmerSquareIcon extends StatelessWidget {
  const FarmerSquareIcon({
    super.key,
    required this.icon,
    this.bg = kGreenSoft,
    this.fg = kGreen800,
    this.size = 32,
    this.iconSize = 17,
  });

  final IconData icon;
  final Color bg;
  final Color fg;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(size * 0.31),
    ),
    child: Icon(icon, size: iconSize, color: fg),
  );
}

/// ป้าย pill เล็ก ๆ (badge / สถานะ / ช่วงเวลา)
class FarmerPill extends StatelessWidget {
  const FarmerPill({
    super.key,
    required this.text,
    this.bg = kGreen50,
    this.fg = kGreen800,
    this.fontSize = 11,
  });

  final String text;
  final Color bg;
  final Color fg;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w800,
        color: fg,
        height: 1.2,
      ),
    ),
  );
}

/// หัวข้อการ์ด: ไอคอน + title + subtitle + trailing
class FarmerSectionHeader extends StatelessWidget {
  const FarmerSectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.iconBg = kGreen50,
    this.iconFg = kGreen800,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Color iconBg;
  final Color iconFg;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      FarmerSquareIcon(
        icon: icon,
        bg: iconBg,
        fg: iconFg,
        size: 34,
        iconSize: 19,
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: kInk,
                height: 1.3,
                letterSpacing: -0.1,
              ),
            ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Text(
                  subtitle!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: kMuted,
                    height: 1.4,
                  ),
                ),
              ),
          ],
        ),
      ),
      if (trailing != null) ...[const SizedBox(width: 8), trailing!],
    ],
  );
}

/// สถานะว่าง / ข้อความกลางจอ (ไอคอนในการ์ดเขียว + หัวข้อ + คำอธิบาย + ปุ่ม)
class FarmerEmptyState extends StatelessWidget {
  const FarmerEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FarmerSquareIcon(
            icon: icon,
            size: 52,
            iconSize: 26,
            bg: kGreenSoft,
            fg: kGreen800,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: kInk,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                color: kMuted,
                height: 1.5,
              ),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onAction,
              icon: Icon(actionIcon ?? Icons.add, size: 18),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    ),
  );
}

/// ไทล์ตัวเลขแบบเดียวกับ KPI ในหน้าแรก (label + value + unit + note)
class FarmerStatTile extends StatelessWidget {
  const FarmerStatTile({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.note,
    this.icon,
    this.iconColor = kGreen700,
    this.valueColor = kInk,
    this.background = Colors.white,
    this.border = kLine,
  });

  final String label;
  final String value;
  final String? unit;
  final String? note;
  final IconData? icon;
  final Color iconColor;
  final Color valueColor;
  final Color background;
  final Color border;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
    decoration: BoxDecoration(
      color: background,
      border: Border.all(color: border),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: kMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    letterSpacing: -0.4,
                    color: valueColor,
                  ),
                ),
                if (unit != null)
                  TextSpan(
                    text: ' $unit',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: kMuted,
                    ),
                  ),
              ],
            ),
            maxLines: 1,
          ),
        ),
        if (note != null) ...[
          const SizedBox(height: 5),
          Text(
            note!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              color: kSubtle,
              height: 1.35,
            ),
          ),
        ],
      ],
    ),
  );
}

/// แถบความคืบหน้าแนวนอนแบบเดียวกับ "รายจ่ายตามหมวด" ในหน้าแรก
class FarmerBar extends StatelessWidget {
  const FarmerBar({super.key, required this.value, this.height = 6});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: LinearProgressIndicator(
      value: value > 1 ? 1 : (value < 0 ? 0 : value),
      minHeight: height,
      backgroundColor: kLineSoft,
      valueColor: const AlwaysStoppedAnimation<Color>(kBarGreen),
    ),
  );
}

/// AppBar ไล่สีเขียวเหมือน hero ของหน้าแรก (ใช้กับหน้าที่ push ขึ้นมา)
class FarmerAppBar extends StatelessWidget implements PreferredSizeWidget {
  const FarmerAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.actions,
    this.bottom,
  });

  final String title;
  final String? subtitle;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize => Size.fromHeight(
    56 + (subtitle == null ? 0 : 2) + (bottom?.preferredSize.height ?? 0),
  );

  @override
  Widget build(BuildContext context) => AppBar(
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    foregroundColor: Colors.white,
    centerTitle: false,
    flexibleSpace: const DecoratedBox(
      decoration: BoxDecoration(gradient: kHeroGradient),
      child: SizedBox.expand(),
    ),
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.1,
          ),
        ),
        if (subtitle != null)
          Text(
            subtitle!,
            style: const TextStyle(
              color: Color(0xD9FFFFFF),
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
      ],
    ),
    actions: actions,
    bottom: bottom,
  );
}

/// แถบแท็บแบบ chip rail — แท็บที่เลือกเป็นเม็ดสีเขียว ตัวอื่นอยู่ในรางขาวขอบบาง
class FarmerTabBar extends StatelessWidget {
  const FarmerTabBar({
    super.key,
    required this.tabs,
    this.scrollable = false,
    this.controller,
  });

  final List<Widget> tabs;
  final bool scrollable;
  final TabController? controller;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 2),
    child: Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: kLine),
        borderRadius: BorderRadius.circular(999),
      ),
      child: TabBar(
        controller: controller,
        isScrollable: scrollable,
        tabAlignment: scrollable ? TabAlignment.start : TabAlignment.fill,
        labelPadding: EdgeInsets.symmetric(horizontal: scrollable ? 12 : 4),
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: const BoxDecoration(
          color: kGreen800,
          borderRadius: BorderRadius.all(Radius.circular(999)),
        ),
        labelColor: Colors.white,
        unselectedLabelColor: kMuted,
        labelStyle: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        tabs: tabs,
      ),
    ),
  );
}
