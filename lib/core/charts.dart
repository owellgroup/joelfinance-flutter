import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'format.dart';
import 'forms.dart';
import 'theme.dart';

class ChartCard extends StatelessWidget {
  const ChartCard({super.key, required this.title, required this.child, this.height = 240});
  final String title;
  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            SizedBox(height: height, child: child),
          ],
        ),
      ),
    );
  }
}

class CashBars extends StatelessWidget {
  const CashBars({super.key, required this.points});
  final List<Map<String, dynamic>> points;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const Center(child: Text('No cash-flow history for this range.'));
    final maxValue = points.fold<double>(1, (max, point) {
      final local = [asDouble(point['income']), asDouble(point['expense'])].reduce((a, b) => a > b ? a : b);
      return local > max ? local : max;
    });
    return BarChart(BarChartData(
      maxY: maxValue * 1.2,
      minY: 0,
      gridData: const FlGridData(drawVerticalLine: false),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 42, getTitlesWidget: (value, _) => Text(_short(value), style: const TextStyle(fontSize: 10)))),
        bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, getTitlesWidget: (value, _) {
          final index = value.toInt();
          if (index < 0 || index >= points.length) return const SizedBox.shrink();
          return Padding(padding: const EdgeInsets.only(top: 6), child: Text(points[index]['label']?.toString() ?? '', style: const TextStyle(fontSize: 10)));
        })),
      ),
      barGroups: [
        for (var i = 0; i < points.length; i++)
          BarChartGroupData(x: i, barsSpace: 4, barRods: [
            BarChartRodData(toY: asDouble(points[i]['income']), color: AppColors.green, width: 10, borderRadius: BorderRadius.circular(4)),
            BarChartRodData(toY: asDouble(points[i]['expense']), color: AppColors.red, width: 10, borderRadius: BorderRadius.circular(4)),
          ]),
      ],
    ));
  }
}

class NamedPie extends StatelessWidget {
  const NamedPie({super.key, required this.slices});
  final List<Map<String, dynamic>> slices;

  @override
  Widget build(BuildContext context) {
    final visible = slices.where((item) => asDouble(item['amount']) > 0).toList();
    if (visible.isEmpty) return const Center(child: Text('No category totals for this range.'));
    return Row(
      children: [
        Expanded(
          child: PieChart(PieChartData(
            sectionsSpace: 2,
            centerSpaceRadius: 28,
            sections: [
              for (var i = 0; i < visible.length; i++)
                PieChartSectionData(
                  value: asDouble(visible[i]['amount']),
                  color: colorOf(visible[i]['color'], palette[i % palette.length]),
                  radius: 48,
                  title: '',
                ),
            ],
          )),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ListView(
            children: [
              for (var i = 0; i < visible.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: colorOf(visible[i]['color'], palette[i % palette.length]), shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Expanded(child: Text(visible[i]['name']?.toString() ?? '', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class BalanceLine extends StatelessWidget {
  const BalanceLine({super.key, required this.points, this.projected = const []});
  final List<Map<String, dynamic>> points;
  final List<Map<String, dynamic>> projected;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty && projected.isEmpty) return const Center(child: Text('No balance history yet.'));
    final spots = [
      for (var i = 0; i < points.length; i++) FlSpot(i.toDouble(), asDouble(points[i]['balance'])),
    ];
    final projectedSpots = [
      for (var i = 0; i < projected.length; i++) FlSpot(i.toDouble(), asDouble(projected[i]['balance'])),
    ];
    return LineChart(LineChartData(
      gridData: const FlGridData(drawVerticalLine: false),
      borderData: FlBorderData(show: false),
      titlesData: const FlTitlesData(
        topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
        bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 46)),
      ),
      lineBarsData: [
        if (spots.isNotEmpty)
          LineChartBarData(spots: spots, isCurved: true, color: AppColors.orange, barWidth: 3, dotData: const FlDotData(show: false)),
        if (projectedSpots.isNotEmpty)
          LineChartBarData(spots: projectedSpots, isCurved: true, color: AppColors.blue, barWidth: 2, dashArray: [6, 4], dotData: const FlDotData(show: false)),
      ],
    ));
  }
}

String _short(double value) {
  if (value.abs() >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}m';
  if (value.abs() >= 1000) return '${(value / 1000).toStringAsFixed(0)}k';
  return value.toStringAsFixed(0);
}
