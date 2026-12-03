T? asT<T>(dynamic value) {
  if (value is T) {
    return value;
  }
  return null;
}

/// 平台接口可能用 bool、0/1 或 "true"/"1" 表示布尔值。
bool asBool(dynamic value, {bool fallback = false}) {
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0;
  }
  final text = value?.toString().trim().toLowerCase();
  if (text == null || text.isEmpty) {
    return fallback;
  }
  if (text == "true" || text == "1" || text == "yes" || text == "on") {
    return true;
  }
  if (text == "false" || text == "0" || text == "no" || text == "off") {
    return false;
  }
  return fallback;
}
