import 'package:intl/intl.dart';

String isoDate(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

DateTime? parseDate(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}

String prettyDate(dynamic value) {
  final date = parseDate(value);
  if (date == null) return value?.toString() ?? '';
  return DateFormat('dd MMM yyyy').format(date);
}

double asDouble(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? 0;
}

String money(dynamic value, {String currency = 'NAD'}) {
  final amount = asDouble(value);
  final formatted = NumberFormat('#,##0.00').format(amount);
  if (currency.toUpperCase() == 'NAD') return 'N\$ $formatted';
  return '$currency $formatted';
}

String percent(dynamic value) => '${asDouble(value).toStringAsFixed(1)}%';

Map<String, dynamic> asMap(dynamic value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return {};
}

List<Map<String, dynamic>> asList(dynamic value) {
  if (value is List) {
    return value.map((item) => asMap(item)).toList();
  }
  return [];
}
