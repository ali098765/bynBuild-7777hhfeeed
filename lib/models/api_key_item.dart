import 'dart:convert';

class ApiKeyItem {
  final String id;
  final String label;
  final String key;
  final String model;

  ApiKeyItem({
    required this.id,
    required this.label,
    required this.key,
    required this.model,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'label': label,
        'key': key,
        'model': model,
      };

  factory ApiKeyItem.fromMap(Map<String, dynamic> map) => ApiKeyItem(
        id: map['id'] ?? '',
        label: map['label'] ?? 'مفتاح Gemini',
        key: map['key'] ?? '',
        model: map['model'] ?? 'gemini-2.0-flash-exp',
      );

  static String encodeList(List<ApiKeyItem> items) =>
      jsonEncode(items.map((e) => e.toMap()).toList());

  static List<ApiKeyItem> decodeList(String raw) {
    if (raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => ApiKeyItem.fromMap(e as Map<String, dynamic>)).toList();
  }
}

class TranscriptEntry {
  final String time;
  final String text;

  TranscriptEntry({required this.time, required this.text});

  Map<String, dynamic> toMap() => {'time': time, 'text': text};

  factory TranscriptEntry.fromMap(Map<String, dynamic> map) =>
      TranscriptEntry(time: map['time'] ?? '', text: map['text'] ?? '');
}
