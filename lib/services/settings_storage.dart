import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/api_key_item.dart';

class SettingsStorage {
  late SharedPreferences _prefs;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  List<ApiKeyItem> getApiKeys() {
    final raw = _prefs.getString('fayrooz_api_keys') ?? '';
    return ApiKeyItem.decodeList(raw);
  }

  Future<void> saveApiKeys(List<ApiKeyItem> keys) async {
    await _prefs.setString('fayrooz_api_keys', ApiKeyItem.encodeList(keys));
  }

  String getSelectedKeyId() => _prefs.getString('fayrooz_selected_key_id') ?? '';
  Future<void> setSelectedKeyId(String id) => _prefs.setString('fayrooz_selected_key_id', id);

  String getTargetDialect() => _prefs.getString('fayrooz_dialect') ?? 'اللهجة العراقية';
  Future<void> setTargetDialect(String val) => _prefs.setString('fayrooz_dialect', val);

  double getDubbingVolume() => _prefs.getDouble('fayrooz_dub_vol') ?? 1.0;
  Future<void> setDubbingVolume(double val) => _prefs.setDouble('fayrooz_dub_vol', val);

  double getOriginalVolume() => _prefs.getDouble('fayrooz_orig_vol') ?? 0.3;
  Future<void> setOriginalVolume(double val) => _prefs.setDouble('fayrooz_orig_vol', val);

  bool getDubbingMuted() => _prefs.getBool('fayrooz_dub_mute') ?? false;
  Future<void> setDubbingMuted(bool val) => _prefs.setBool('fayrooz_dub_mute', val);

  bool getOriginalMuted() => _prefs.getBool('fayrooz_orig_mute') ?? false;
  Future<void> setOriginalMuted(bool val) => _prefs.setBool('fayrooz_orig_mute', val);

  bool getWhisperBoost() => _prefs.getBool('fayrooz_whisper') ?? true;
  Future<void> setWhisperBoost(bool val) => _prefs.setBool('fayrooz_whisper', val);

  bool getGenderMatch() => _prefs.getBool('fayrooz_gender') ?? true;
  Future<void> setGenderMatch(bool val) => _prefs.setBool('fayrooz_gender', val);

  bool getShowText() => _prefs.getBool('fayrooz_show_text') ?? true;
  Future<void> setShowText(bool val) => _prefs.setBool('fayrooz_show_text', val);

  bool getOverlayLocked() => _prefs.getBool('fayrooz_overlay_lock') ?? false;
  Future<void> setOverlayLocked(bool val) => _prefs.setBool('fayrooz_overlay_lock', val);

  double getFontSize() => _prefs.getDouble('fayrooz_font_size') ?? 18.0;
  Future<void> setFontSize(double val) => _prefs.setDouble('fayrooz_font_size', val);

  double getBgOpacity() => _prefs.getDouble('fayrooz_bg_opacity') ?? 0.85;
  Future<void> setBgOpacity(double val) => _prefs.setDouble('fayrooz_bg_opacity', val);

  String getTextColor() => _prefs.getString('fayrooz_text_color') ?? '#FFFFFF';
  Future<void> setTextColor(String val) => _prefs.setString('fayrooz_text_color', val);

  String getBgColor() => _prefs.getString('fayrooz_bg_color') ?? '#111827';
  Future<void> setBgColor(String val) => _prefs.setString('fayrooz_bg_color', val);

  int getMaxLines() => _prefs.getInt('fayrooz_max_lines') ?? 4;
  Future<void> setMaxLines(int val) => _prefs.setInt('fayrooz_max_lines', val);

  List<TranscriptEntry> getTranscripts() {
    final raw = _prefs.getString('fayrooz_transcripts') ?? '';
    if (raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => TranscriptEntry.fromMap(e as Map<String, dynamic>)).toList();
  }

  Future<void> saveTranscripts(List<TranscriptEntry> items) async {
    await _prefs.setString('fayrooz_transcripts', jsonEncode(items.map((e) => e.toMap()).toList()));
  }

  Future<void> resetDefaults() async {
    final keys = getApiKeys();
    final selId = getSelectedKeyId();
    await _prefs.clear();
    await saveApiKeys(keys);
    await setSelectedKeyId(selId);
  }
}
