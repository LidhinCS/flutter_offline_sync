/// Deep equality for JSON-like values (maps, lists, scalars).
bool mergeDeepEquals(dynamic a, dynamic b) {
  if (identical(a, b)) return true;
  if (a == b) return true;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!mergeDeepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !mergeDeepEquals(a[key], b[key])) {
        return false;
      }
    }
    return true;
  }
  return false;
}

/// Deep copy of JSON-like values so merge outputs never alias inputs.
dynamic mergeDeepCopy(dynamic value) {
  if (value is Map) {
    return <String, dynamic>{
      for (final e in value.entries) e.key.toString(): mergeDeepCopy(e.value),
    };
  }
  if (value is List) {
    return value.map(mergeDeepCopy).toList(growable: false);
  }
  return value;
}

Map<String, dynamic> mergeDeepCopyMap(Map<String, dynamic> source) =>
    Map<String, dynamic>.from(mergeDeepCopy(source) as Map);
