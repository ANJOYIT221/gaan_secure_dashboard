import 'package:intl/intl.dart';

/// Les horodatages arrivent en UTC ; l'appareil est supposé réglé sur Europe/Paris.
DateTime? parseTs(Object? v) {
  if (v == null || v is! String || v.isEmpty) return null;
  return DateTime.tryParse(v)?.toLocal();
}

String fmtTime(Object? v) {
  final d = v is DateTime ? v : parseTs(v);
  return d == null ? '—' : DateFormat('HH:mm').format(d);
}

String fmtDateTime(Object? v) {
  final d = v is DateTime ? v : parseTs(v);
  if (d == null) return '—';
  return DateFormat('dd/MM/yyyy HH:mm').format(d);
}

/// Champ « date seule » (`2026-12-10T00:00:00.000Z`) : on prend les 10
/// premiers caractères, sans conversion de fuseau.
String dateOnly(Object? v) {
  if (v == null) return '';
  final s = '$v';
  return s.length >= 10 ? s.substring(0, 10) : s;
}

String fmtDateOnly(Object? v) {
  final s = dateOnly(v);
  if (s.length != 10) return '—';
  return '${s.substring(8, 10)}/${s.substring(5, 7)}/${s.substring(0, 4)}';
}

String isoDay(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

String initials(String? first, String? last) {
  String c(String? s) => (s == null || s.trim().isEmpty) ? '' : s.trim()[0].toUpperCase();
  final r = '${c(first)}${c(last)}';
  return r.isEmpty ? '?' : r;
}

String fullName(Object? first, Object? last) =>
    [first, last].where((e) => e != null && '$e'.trim().isNotEmpty).join(' ');
