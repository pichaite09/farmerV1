import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/completeness_provider.dart';
import '../widgets/completeness_actions.dart';
import '../widgets/farmer_ui.dart';

class CompletenessScreen extends StatefulWidget {
  const CompletenessScreen({super.key});
  @override
  State<CompletenessScreen> createState() => _CompletenessScreenState();
}

class _CompletenessScreenState extends State<CompletenessScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final c = context.read<CompletenessController>();
      if (!c.loading) c.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<CompletenessController>();
    final res = c.result;
    return Scaffold(
      appBar: const FarmerAppBar(
        title: 'ศูนย์ความครบถ้วน',
        subtitle: 'จุดที่ข้อมูลยังขาด · แก้ได้จากตรงนี้',
      ),
      body: !c.loaded && c.loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: c.load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  FarmerCard(
                    child: Row(
                      children: [
                        CompletenessRing(
                          score: res.score,
                          size: 78,
                          stroke: 8,
                          labelSize: 16,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'ข้อมูลฟาร์มครบถ้วน',
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: kInk,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                res.gaps.isEmpty
                                    ? 'ข้อมูลสำคัญครบถ้วนแล้ว — ตัวเลขสรุปต่อรอบแม่นยำเต็มที่'
                                    : 'ยังขาดอีก ${res.gaps.length} จุด · แตะปุ่มในแต่ละแถวเพื่อเติมให้ครบ',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: kMuted,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (res.gaps.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.fromLTRB(4, 2, 4, 6),
                      child: Text(
                        'จุดที่ต้องเติม',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: kInk,
                        ),
                      ),
                    ),
                    FarmerCard(
                      padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
                      child: Column(
                        children: [
                          for (final g in res.gaps)
                            CompletenessGapRow(gap: g, controller: c),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  const Padding(
                    padding: EdgeInsets.fromLTRB(4, 2, 4, 6),
                    child: Text(
                      'องค์ประกอบคะแนน',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                      ),
                    ),
                  ),
                  for (final comp in res.components)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: FarmerCard(
                        padding: const EdgeInsets.fromLTRB(13, 10, 13, 11),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                FarmerSquareIcon(
                                  icon: completenessIcon(comp.key),
                                  size: 28,
                                  iconSize: 14,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    comp.label,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: kInk,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${comp.done}/${comp.total}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: kGreen800,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${comp.points}/${comp.weight} คะแนน',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: kMuted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: comp.ratio,
                                minHeight: 6,
                                backgroundColor: kLineSoft,
                                valueColor: const AlwaysStoppedAnimation(
                                  kGreen700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
