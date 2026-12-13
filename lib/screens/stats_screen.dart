import 'package:flutter/material.dart';
import '../models/flow_task.dart';
import '../theme/masar_theme.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({
    super.key,
    required this.records,
    required this.onClearHistory,
  });

  final List<SessionRecord> records;
  final VoidCallback onClearHistory;

  @override
  Widget build(BuildContext context) {
    final stats = FocusStats.fromRecords(records);
    final recent = records.reversed.take(25).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
      children: [
        Text('إنجازك وتقدمك',
            style: TextStyle(
                fontSize: 22, fontWeight: FontWeight.w800, color: ink)),
        const SizedBox(height: 4),
        Text('قياس فعلي لساعات التركيز واستمرارية العمل دون تشتت',
            style: TextStyle(fontSize: 13, color: muted)),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: MediaQuery.sizeOf(context).width < 360 ? 1 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio:
              MediaQuery.textScalerOf(context).scale(12) >= 18 ? 1.15 : 1.55,
          children: [
            _kpiCard(
              icon: Icons.today_rounded,
              label: 'تركيز اليوم',
              value: '${stats.todayMinutes} د',
              sub: 'دقائق منجزة اليوم',
              highlight: true,
            ),
            _kpiCard(
              icon: Icons.date_range_rounded,
              label: 'آخر 7 أيام',
              value: '${stats.weekMinutes} د',
              sub: '${(stats.weekMinutes / 60).toStringAsFixed(1)} ساعة',
            ),
            _kpiCard(
              icon: Icons.local_fire_department_rounded,
              label: 'سلسلة الأيام',
              value: '${stats.streakDays}',
              sub: stats.streakDays == 1 ? 'يوم متواصل' : 'أيام متواصلة',
            ),
            _kpiCard(
              icon: Icons.verified_rounded,
              label: 'معدل الإكمال',
              value: '${(stats.completionRate * 100).round()}%',
              sub:
                  '${stats.completedSessions}/${stats.totalSessions} جلسة · ${stats.totalInterruptions} مقاطعة',
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('سجل الجلسات الأخيرة',
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800, color: ink)),
            if (records.isNotEmpty)
              TextButton.icon(
                onPressed: onClearHistory,
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('مسح السجل'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (recent.isEmpty)
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: outlineColor.withAlpha(55)),
            ),
            child: Column(
              children: [
                Icon(Icons.insights_rounded, size: 36, color: muted),
                const SizedBox(height: 8),
                Text('لا توجد جلسات مسجلة بعد',
                    style: TextStyle(
                        color: ink, fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 4),
                Text(
                  'ابدأ جلستك الأولى من تبويب «التركيز» وسيظهر تقدمك هنا تلقائياً.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ],
            ),
          )
        else
          ...recent.map((r) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: outlineColor.withAlpha(55)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: r.completed
                            ? selectedSurfaceColor
                            : subtleSurfaceColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        r.completed
                            ? Icons.check_circle_rounded
                            : Icons.timelapse_rounded,
                        color: r.completed ? selectedOutlineColor : muted,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.task.isEmpty ? 'جلسة تركيز' : r.task,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: ink,
                                fontWeight: FontWeight.w700,
                                fontSize: 14),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${r.actualMinutes} من ${r.plannedMinutes} د'
                            '${r.interruptions > 0 ? ' · ${r.interruptions} مقاطعة' : ''}',
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      _formatDate(r.dateTime),
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              )),
      ],
    );
  }

  Widget _kpiCard({
    required IconData icon,
    required String label,
    required String value,
    required String sub,
    bool highlight = false,
  }) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: highlight ? selectedSurfaceColor : surfaceColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: highlight
                  ? selectedOutlineColor.withAlpha(120)
                  : outlineColor.withAlpha(55)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: highlight ? ink : muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            Text(value,
                style: TextStyle(
                    color: ink, fontSize: 24, fontWeight: FontWeight.w900)),
            Text(sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: muted, fontSize: 11)),
          ],
        ),
      );

  String _formatDate(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.day}/${dt.month} $h:$m';
  }
}
