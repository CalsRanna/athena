/// 协议 JSON 读写辅助。
///
/// 协议字段名与 Kettu `src/shared` 保持一致（camelCase），解码时对缺失或类型不符的
/// 必有字段抛出 [FormatException]，并在消息中带上字段路径。
library;

/// 协议里表示 JSON 对象的类型。
typedef JsonMap = Map<String, Object?>;

Never _fail(String path, Object? value, String expected) =>
    throw FormatException(
      '$path: expected $expected, got ${value.runtimeType}',
    );

T _expect<T>(Object? value, String path) {
  if (value is T) return value;
  _fail(path, value, '$T');
}

T _expectNonNull<T>(JsonMap json, String key, String path) =>
    _expect<T>(json[key], '$path.$key');

String jsonString(JsonMap json, String key, {String? path}) =>
    _expectNonNull<String>(json, key, path ?? r'$');

String? jsonStringOrNull(JsonMap json, String key, {String? path}) {
  final value = json[key];
  if (value == null) return null;
  return _expect<String>(value, '${path ?? r'$'}.$key');
}

int jsonInt(JsonMap json, String key, {String? path}) =>
    _expectNonNull<int>(json, key, path ?? r'$');

int? jsonIntOrNull(JsonMap json, String key, {String? path}) {
  final value = json[key];
  if (value == null) return null;
  return _expect<int>(value, '${path ?? r'$'}.$key');
}

double jsonDouble(JsonMap json, String key, {String? path}) =>
    _expectNonNull<num>(json, key, path ?? r'$').toDouble();

double? jsonDoubleOrNull(JsonMap json, String key, {String? path}) {
  final value = json[key];
  if (value == null) return null;
  return _expect<num>(value, '${path ?? r'$'}.$key').toDouble();
}

bool jsonBool(JsonMap json, String key, {String? path}) =>
    _expectNonNull<bool>(json, key, path ?? r'$');

bool? jsonBoolOrNull(JsonMap json, String key, {String? path}) {
  final value = json[key];
  if (value == null) return null;
  return _expect<bool>(value, '${path ?? r'$'}.$key');
}

JsonMap jsonMap(JsonMap json, String key, {String? path}) =>
    jsonValueMap(json[key], '${path ?? r'$'}.$key');

JsonMap? jsonMapOrNull(JsonMap json, String key, {String? path}) {
  final value = json[key];
  if (value == null) return null;
  return jsonValueMap(value, '${path ?? r'$'}.$key');
}

/// 把 JSON 对象值转成 [JsonMap]。
JsonMap jsonValueMap(Object? value, String path) {
  if (value is Map) return value.cast<String, Object?>();
  _fail(path, value, 'object');
}

List<Object?> jsonList(JsonMap json, String key, {String? path}) =>
    jsonValueList(json[key], '${path ?? r'$'}.$key');

List<Object?>? jsonListOrNull(JsonMap json, String key, {String? path}) {
  final value = json[key];
  if (value == null) return null;
  return jsonValueList(value, '${path ?? r'$'}.$key');
}

/// 把 JSON 数组值转成 `List<Object?>`。
List<Object?> jsonValueList(Object? value, String path) {
  if (value is List) return value;
  _fail(path, value, 'array');
}

/// 解码 [JsonMap] 中的字符串数组。
List<String> jsonStringList(JsonMap json, String key, {String? path}) {
  final fieldPath = '${path ?? r'$'}.$key';
  return [
    for (final (index, item) in jsonList(json, key, path: path).indexed)
      _expect<String>(item, '$fieldPath[$index]'),
  ];
}

List<String>? jsonStringListOrNull(JsonMap json, String key, {String? path}) {
  if (json[key] == null) return null;
  return jsonStringList(json, key, path: path);
}

/// 解码可空的数字数组。
List<int>? jsonIntListOrNull(JsonMap json, String key, {String? path}) {
  if (json[key] == null) return null;
  return jsonIntList(json, key, path: path);
}

/// 解码 [JsonMap] 中的数字数组。
List<int> jsonIntList(JsonMap json, String key, {String? path}) {
  final fieldPath = '${path ?? r'$'}.$key';
  return [
    for (final (index, item) in jsonList(json, key, path: path).indexed)
      _expect<int>(item, '$fieldPath[$index]'),
  ];
}

/// 把可空的 [JsonMap] 编码进结果，值为 null 时省略该字段。
///
/// Kettu 的 TypeScript 协议用 `undefined` 表示缺省，JSON 序列化时会省略字段；
/// 这里遵循同一约定，避免发送多余的 `null`。
JsonMap withOptional(JsonMap json, String key, Object? value) {
  if (value != null) json[key] = value;
  return json;
}
