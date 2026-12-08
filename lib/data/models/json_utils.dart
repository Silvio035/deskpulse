/// Tolerant readers for JSON maps. Payloads come from another program, so
/// numbers may arrive as strings and optional fields may be missing.
library;

class PayloadException implements Exception {
  PayloadException(this.message);
  final String message;
  @override
  String toString() => 'PayloadException: $message';
}

typedef Json = Map<String, dynamic>;

Json asJson(Object? v, String what) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.map((k, val) => MapEntry(k.toString(), val));
  throw PayloadException('$what is not an object');
}

double? optDouble(Json j, String key) {
  final v = j[key];
  if (v == null) return null;
  if (v is num) return v.isFinite ? v.toDouble() : null;
  if (v is String) return double.tryParse(v);
  return null;
}

double reqDouble(Json j, String key) =>
    optDouble(j, key) ?? (throw PayloadException('missing number "$key"'));

int? optInt(Json j, String key) => optDouble(j, key)?.round();

int reqInt(Json j, String key) => optInt(j, key) ?? 0;

String? optString(Json j, String key) {
  final v = j[key];
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

/// Accepts milliseconds since epoch, seconds since epoch or an ISO-8601 string.
DateTime? optTime(Json j, String key) {
  final v = j[key];
  if (v == null) return null;
  if (v is num) {
    final ms = v > 1e11 ? v.toInt() : (v * 1000).toInt();
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }
  if (v is String) {
    final n = num.tryParse(v);
    if (n != null) return optTime({key: n}, key);
    return DateTime.tryParse(v)?.toLocal();
  }
  return null;
}

double clampPercent(double v) => v.clamp(0, 100).toDouble();
