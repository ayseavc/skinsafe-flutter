import 'dart:convert';

/// Encodes a list of strings as a JSON array string for SQLite TEXT columns.
String encodeStringList(List<String> values) => jsonEncode(values);

/// Decodes a JSON-encoded TEXT column (or pre-decoded list) into an
/// unmodifiable list of strings.
List<String> decodeStringList(Object? raw, {required String fieldName}) {
  final Object? decoded = raw is String ? jsonDecode(raw) : raw;

  if (decoded is! List) {
    throw FormatException(
      'Expected a JSON list for "$fieldName", got ${raw.runtimeType}.',
    );
  }

  final items = <String>[];
  for (final element in decoded) {
    if (element is! String) {
      throw FormatException(
        'Expected String element in "$fieldName", got ${element.runtimeType}.',
      );
    }
    items.add(element);
  }
  return List<String>.unmodifiable(items);
}

/// Parses a required ISO 8601 date string into a [DateTime].
DateTime parseIsoDateTime(Object? raw, {required String fieldName}) {
  if (raw is DateTime) {
    return raw;
  }
  if (raw is String) {
    return DateTime.parse(raw);
  }
  throw FormatException(
    'Expected ISO 8601 String for "$fieldName", got ${raw.runtimeType}.',
  );
}

/// Parses a nullable ISO 8601 date string into a [DateTime?].
DateTime? parseNullableIsoDateTime(Object? raw, {required String fieldName}) {
  if (raw == null) {
    return null;
  }
  return parseIsoDateTime(raw, fieldName: fieldName);
}

/// Reads a required [String] field from a database map.
String readRequiredString(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value is String) {
    return value;
  }
  throw FormatException(
    'Expected String for "$key", got ${value.runtimeType}.',
  );
}

/// Reads a required [int] field from a database map.
int readRequiredInt(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value is int) {
    return value;
  }
  throw FormatException('Expected int for "$key", got ${value.runtimeType}.');
}

/// Reads an optional [int] field from a database map.
int? readOptionalInt(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value == null || value is int) {
    return value as int?;
  }
  throw FormatException('Expected int? for "$key", got ${value.runtimeType}.');
}

/// Checks element-wise equality between two string lists.
bool stringListsEqual(List<String> a, List<String> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}
