part of 'api_server.dart';

/// Normalizes Arabic/Persian numerals and common international phone prefixes.
String normalizePhone(String input) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  final buffer = StringBuffer();
  for (final character in input.split('')) {
    final arabicIndex = arabic.indexOf(character);
    final persianIndex = persian.indexOf(character);
    if (arabicIndex >= 0) {
      buffer.write(arabicIndex);
    } else if (persianIndex >= 0) {
      buffer.write(persianIndex);
    } else if (RegExp(r'[0-9]').hasMatch(character)) {
      buffer.write(character);
    }
  }
  var digits = buffer.toString();
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.startsWith('966') && digits.length == 12) {
    digits = '0${digits.substring(3)}';
  } else if (digits.startsWith('20') && digits.length == 12) {
    digits = '0${digits.substring(2)}';
  } else if (digits.length == 9 && digits.startsWith('5')) {
    digits = '0$digits';
  }
  return digits;
}

extension _SharedServerValidators on AbdulmalikErpServer {
  String _localDayStartUtc([int addDays = 0]) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + addDays).toUtc().toIso8601String();
  }

  int _cents(Object? raw, String label) {
    final value = raw is int ? raw : (raw is double ? raw.round() : int.tryParse('$raw'));
    if (value == null || value < 0) throw ApiError(400, '$label غير صحيح');
    if (value > 100000000000) throw ApiError(400, '$label كبير جداً');
    return value;
  }

  String _money(int cents) {
    final amount = cents / 100;
    return '${amount == amount.roundToDouble() ? amount.toStringAsFixed(0) : amount.toStringAsFixed(2)} ر.س';
  }

  String? _validDate(Object? raw) {
    if (raw == null || raw == '') return null;
    final date = DateTime.tryParse('$raw');
    if (date == null) throw ApiError(400, 'التاريخ غير صحيح');
    return date.toUtc().toIso8601String();
  }
}
