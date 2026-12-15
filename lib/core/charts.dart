import 'dart:math' as math;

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
      final local = [asDouble(point['income']), asDouble(point['expense'])].where((value) => value.isFinite).fold<double>(0, (a, b) => a > b ? a : b);
      return local > max ? local : max;
    });
    final step = maxValue * 1.2 / 4;
    return BarChart(BarChartData(
      maxY: maxValue * 1.2,
      minY: 0,
      gridData: FlGridData(drawVerticalLine: false, horizontalInterval: step),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 42, interval: step, getTitlesWidget: (value, _) => Text(_short(value), style: const TextStyle(fontSize: 10)))),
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
    final spots = _spots(points);
    final ceiling = _ceiling(spots);
    final projectedSpots = _spots(projected, ceiling: ceiling);
    final all = [...spots, ...projectedSpots];
    if (all.isEmpty) return const Center(child: Text('No balance history yet.'));
    var minY = all.map((spot) => spot.y).reduce(math.min);
    var maxY = all.map((spot) => spot.y).reduce(math.max);
    if (minY > 0) minY = 0;
    if (maxY <= minY) maxY = minY + 1;
    final step = (maxY - minY) / 4;
    final length = math.max(spots.length, projectedSpots.length);
    return LineChart(LineChartData(
      minX: 0,
      maxX: math.max(1, length - 1).toDouble(),
      minY: minY,
      maxY: maxY + step * 0.1,
      gridData: FlGridData(drawVerticalLine: false, horizontalInterval: step),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 52, interval: step, getTitlesWidget: (value, _) => Text(_short(value), style: const TextStyle(fontSize: 10)))),
      ),
      lineBarsData: [
        if (spots.isNotEmpty)
          LineChartBarData(spots: spots, isCurved: false, color: AppColors.orange, barWidth: 3, dotData: const FlDotData(show: false)),
        if (projectedSpots.isNotEmpty)
          LineChartBarData(spots: projectedSpots, isCurved: false, color: AppColors.blue, barWidth: 2, dashArray: [6, 4], dotData: const FlDotData(show: false)),
      ],
    ));
  }

  List<FlSpot> _spots(List<Map<String, dynamic>> source, {double? ceiling}) {
    final result = <FlSpot>[];
    for (var i = 0; i < source.length && i < 400; i++) {
      final value = asDouble(source[i]['balance']);
      if (!value.isFinite) continue;
      if (ceiling != null && value > ceiling) break;
      result.add(FlSpot(i.toDouble(), value));
    }
    return result;
  }

  double _ceiling(List<FlSpot> actual) {
    final top = actual.isEmpty ? 0.0 : actual.map((spot) => spot.y).reduce(math.max);
    return math.max(top * 20, 1000000);
  }
}

String _short(double value) {
  if (value.abs() >= 1000000000) return '${(value / 1000000000).toStringAsFixed(1)}b';
  if (value.abs() >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}m';
  if (value.abs() >= 1000) return '${(value / 1000).toStringAsFixed(0)}k';
  return value.toStringAsFixed(0);
}
