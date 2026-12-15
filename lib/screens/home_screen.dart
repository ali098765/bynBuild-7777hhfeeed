import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import '../models/api_key_item.dart';
import '../services/native_bridge.dart';
import '../services/settings_storage.dart';

class HomeScreen extends StatefulWidget {
  final SettingsStorage storage;
  const HomeScreen({super.key, required this.storage});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _tabIndex = 0;
  bool _isRunning = false;
  String _statusText = 'متوقف';
  String? _errorBanner;

  late List<ApiKeyItem> _apiKeys;
  late String _selectedKeyId;
  late String _targetDialect;
  late double _dubbingVolume;
  late double _originalVolume;
  late bool _dubbingMuted;
  late bool _originalMuted;
  late bool _whisperBoost;
  late bool _genderMatch;
  late bool _showText;
  late bool _overlayLocked;
  late double _fontSize;
  late double _bgOpacity;
  late String _textColor;
  late String _bgColor;
  late int _maxLines;
  late List<TranscriptEntry> _transcripts;

  StreamSubscription? _eventSub;

  final List<String> _dialects = [
    'اللهجة العراقية',
    'العربية الفصحى',
    'اللهجة المصرية',
    'اللهجة الخليجية (السعودية)',
    'اللهجة الشامية (السورية / اللبنانية)',
    'اللهجة المغربية / الجزائرية',
    'الإنجليزية (English)',
    'التركية (Türkçe)',
    'الكورية (한국어)',
    'اليابانية (日本語)',
    'الإسبانية (Español)',
    'الفرنسية (Français)',
    'الألمانية (Deutsch)',
    'الروسية (Русский)',
    'الفارسية (فارسی)',
  ];

  final List<String> _geminiModels = [
    'gemini-2.0-flash-exp',
    'gemini-2.0-flash',
    'gemini-2.5-flash',
    'gemini-1.5-pro',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAllSettings();
    _listenNativeEvents();
  }

  void _loadAllSettings() {
    _apiKeys = widget.storage.getApiKeys();
    _selectedKeyId = widget.storage.getSelectedKeyId();
    if (_selectedKeyId.isEmpty && _apiKeys.isNotEmpty) {
      _selectedKeyId = _apiKeys.first.id;
    }
    _targetDialect = widget.storage.getTargetDialect();
    _dubbingVolume = widget.storage.getDubbingVolume();
    _originalVolume = widget.storage.getOriginalVolume();
    _dubbingMuted = widget.storage.getDubbingMuted();
    _originalMuted = widget.storage.getOriginalMuted();
    _whisperBoost = widget.storage.getWhisperBoost();
    _genderMatch = widget.storage.getGenderMatch();
    _showText = widget.storage.getShowText();
    _overlayLocked = widget.storage.getOverlayLocked();
    _fontSize = widget.storage.getFontSize();
    _bgOpacity = widget.storage.getBgOpacity();
    _textColor = widget.storage.getTextColor();
    _bgColor = widget.storage.getBgColor();
    _maxLines = widget.storage.getMaxLines();
    _transcripts = widget.storage.getTranscripts();
  }

  Future<void> _persistSettings() async {
    await widget.storage.saveApiKeys(_apiKeys);
    await widget.storage.setSelectedKeyId(_selectedKeyId);
    await widget.storage.setTargetDialect(_targetDialect);
    await widget.storage.setDubbingVolume(_dubbingVolume);
    await widget.storage.setOriginalVolume(_originalVolume);
    await widget.storage.setDubbingMuted(_dubbingMuted);
    await widget.storage.setOriginalMuted(_originalMuted);
    await widget.storage.setWhisperBoost(_whisperBoost);
    await widget.storage.setGenderMatch(_genderMatch);
    await widget.storage.setShowText(_showText);
    await widget.storage.setOverlayLocked(_overlayLocked);
    await widget.storage.setFontSize(_fontSize);
    await widget.storage.setBgOpacity(_bgOpacity);
    await widget.storage.setTextColor(_textColor);
    await widget.storage.setBgColor(_bgColor);
    await widget.storage.setMaxLines(_maxLines);

    if (_isRunning) {
      await NativeBridge.updateSettings(_buildConfigMap());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _persistSettings();
    }
  }

  void _listenNativeEvents() {
    _eventSub = NativeBridge.eventStream.listen((event) {
      final type = event['type']?.toString() ?? '';
      final data = event['data']?.toString() ?? '';
      if (!mounted) return;
      setState(() {
        if (type == 'status') {
          if (data == 'connected') {
            _isRunning = true;
            _statusText = 'متصل • يبث الآن';
            _errorBanner = null;
          } else if (data == 'stopped') {
            _isRunning = false;
            _statusText = 'متوقف';
          } else if (data == 'disconnected') {
            _statusText = 'إعادة الاتصال...';
          }
        } else if (type == 'error') {
          _errorBanner = data;
        } else if (type == 'transcript' && data.isNotEmpty) {
          final timeStr = DateFormat('HH:mm:ss').format(DateTime.now());
          _transcripts.insert(0, TranscriptEntry(time: timeStr, text: data));
          if (_transcripts.length > 300) {
            _transcripts.removeLast();
          }
          widget.storage.saveTranscripts(_transcripts);
        }
      });
    });
  }

  Map<String, dynamic> _buildConfigMap() {
    final activeKey = _apiKeys.firstWhere(
      (k) => k.id == _selectedKeyId,
      orElse: () => _apiKeys.isNotEmpty
          ? _apiKeys.first
          : ApiKeyItem(id: '', label: '', key: '', model: 'gemini-2.0-flash-exp'),
    );
    return {
      'apiKey': activeKey.key,
      'model': activeKey.model,
      'targetDialect': _targetDialect,
      'whisperBoost': _whisperBoost,
      'genderMatch': _genderMatch,
      'dubbingVolume': _dubbingVolume,
      'originalVolume': _originalVolume,
      'dubbingMuted': _dubbingMuted,
      'originalMuted': _originalMuted,
      'fontSize': _fontSize,
      'bgOpacity': _bgOpacity,
      'textColor': _textColor,
      'bgColor': _bgColor,
      'maxLines': _maxLines,
      'overlayLocked': _overlayLocked,
      'showText': _showText,
    };
  }

  Future<void> _toggleSession() async {
    if (_isRunning) {
      await NativeBridge.stopSession();
      setState(() {
        _isRunning = false;
        _statusText = 'متوقف';
      });
      return;
    }

    if (_apiKeys.isEmpty) {
      setState(() {
        _errorBanner = 'أضف مفتاح Gemini API أولاً من تبويب المفاتيح';
        _tabIndex = 2;
      });
      return;
    }

    await Permission.microphone.request();
    await Permission.notification.request();

    final hasOverlay = await NativeBridge.checkOverlayPermission();
    if (!hasOverlay) {
      await NativeBridge.requestOverlayPermission();
      setState(() {
        _errorBanner = 'فعّل صلاحية الظهور فوق التطبيقات ثم اضغط تشغيل مجدداً';
      });
      return;
    }

    await _persistSettings();

    try {
      final started = await NativeBridge.startSession(_buildConfigMap());
      if (started) {
        setState(() {
          _isRunning = true;
          _statusText = 'جاري الاتصال بـ Gemini...';
          _errorBanner = null;
        });
      }
    } on PlatformException catch (e) {
      setState(() {
        _errorBanner = e.message ?? 'تعذّر بدء التقاط الصوت الداخلي';
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _eventSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildControlTab(),
      _buildOverlayTab(),
      _buildApiKeysTab(),
      _buildTranscriptTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B1120),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF0EA5E9).withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.graphic_eq, color: Color(0xFF38BDF8)),
            ),
            const SizedBox(width: 10),
            const Text('Fayrooz', style: TextStyle(fontWeight: FontWeight.bold)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _isRunning
                    ? Colors.green.withOpacity(0.2)
                    : Colors.white.withOpacity(0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _statusText,
                style: TextStyle(
                  fontSize: 12,
                  color: _isRunning ? Colors.greenAccent : Colors.white70,
                ),
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_errorBanner != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.redAccent.withOpacity(0.18),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.redAccent.withOpacity(0.5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Colors.redAccent),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_errorBanner!, style: const TextStyle(fontSize: 13))),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _errorBanner = null),
                  ),
                ],
              ),
            ),
          Expanded(child: pages[_tabIndex]),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        backgroundColor: const Color(0xFF131C31),
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.tune), label: 'التحكم'),
          NavigationDestination(icon: Icon(Icons.picture_in_picture_alt), label: 'الودجت'),
          NavigationDestination(icon: Icon(Icons.vpn_key), label: 'المفاتيح'),
          NavigationDestination(icon: Icon(Icons.history), label: 'السجل'),
        ],
      ),
    );
  }

  Widget _buildControlTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        GestureDetector(
          onTap: _toggleSession,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: _isRunning
                    ? [const Color(0xFFDC2626), const Color(0xFF991B1B)]
                    : [const Color(0xFF0284C7), const Color(0xFF0369A1)],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(_isRunning ? Icons.stop_circle : Icons.play_circle_fill,
                    size: 32, color: Colors.white),
                const SizedBox(width: 12),
                Text(
                  _isRunning ? 'إيقاف الدبلجة الفورية' : 'بدء دبلجة الصوت الداخلي',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('اللهجة أو اللغة المستهدفة (تعرّف تلقائي للمصدر)',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _dialects.contains(_targetDialect) ? _targetDialect : _dialects.first,
                  dropdownColor: const Color(0xFF1E293B),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.black26,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: _dialects
                      .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _targetDialect = val);
                      _persistSettings();
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('التحكم المستقل بالصوت', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    IconButton(
                      icon: Icon(_dubbingMuted ? Icons.volume_off : Icons.record_voice_over,
                          color: _dubbingMuted ? Colors.redAccent : const Color(0xFF38BDF8)),
                      onPressed: () {
                        setState(() => _dubbingMuted = !_dubbingMuted);
                        _persistSettings();
                      },
                    ),
                    const Text('صوت الدبلجة'),
                    Expanded(
                      child: Slider(
                        value: _dubbingVolume,
                        onChanged: (v) {
                          setState(() => _dubbingVolume = v);
                          _persistSettings();
                        },
                      ),
                    ),
                    Text('${(_dubbingVolume * 100).round()}%'),
                  ],
                ),
                Row(
                  children: [
                    IconButton(
                      icon: Icon(_originalMuted ? Icons.volume_off : Icons.volume_up,
                          color: _originalMuted ? Colors.redAccent : Colors.amber),
                      onPressed: () {
                        setState(() => _originalMuted = !_originalMuted);
                        _persistSettings();
                      },
                    ),
                    const Text('الصوت الأصلي'),
                    Expanded(
                      child: Slider(
                        value: _originalVolume,
                        onChanged: (v) {
                          setState(() => _originalVolume = v);
                          _persistSettings();
                        },
                      ),
                    ),
                    Text('${(_originalVolume * 100).round()}%'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: const Text('التقاط الهمس والأصوات الخافتة والضوضاء'),
                subtitle: const Text('تضخيم ذكي للكلام المنخفض دون حذف حرفي'),
                value: _whisperBoost,
                onChanged: (v) {
                  setState(() => _whisperBoost = v);
                  _persistSettings();
                },
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('كشف جنس المتحدث وتكييف الصوت'),
                subtitle: const Text('مطابقة نبرة الدبلجة مع المتحدث الذكر أو الأنثى'),
                value: _genderMatch,
                onChanged: (v) {
                  setState(() => _genderMatch = v);
                  _persistSettings();
                },
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('إظهار الترجمة النصية في الودجت'),
                value: _showText,
                onChanged: (v) {
                  setState(() => _showText = v);
                  _persistSettings();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOverlayTab() {
    final textColors = ['#FFFFFF', '#38BDF8', '#FACC15', '#4ADE80'];
    final bgColors = ['#111827', '#000000', '#1E1B4B', '#064E3B'];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('معاينة مربع الترجمة العائم',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _parseHex(_bgColor).withOpacity(_bgOpacity),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF38BDF8)),
                  ),
                  child: Text(
                    'هذا نموذج لشكل الخط واللون والشفافية داخل مربع الترجمة الفورية أثناء المشاهدة.',
                    maxLines: _maxLines,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: _fontSize,
                      color: _parseHex(_textColor),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('قفل موضع المربع على الشاشة'),
                  subtitle: const Text('منع تحريك المربع بالخطأ أثناء اللمس'),
                  value: _overlayLocked,
                  onChanged: (v) {
                    setState(() => _overlayLocked = v);
                    _persistSettings();
                  },
                ),
                const SizedBox(height: 8),
                Text('حجم الخط: ${_fontSize.round()}'),
                Slider(
                  min: 12,
                  max: 32,
                  value: _fontSize,
                  onChanged: (v) {
                    setState(() => _fontSize = v);
                    _persistSettings();
                  },
                ),
                Text('شفافية الخلفية: ${(_bgOpacity * 100).round()}%'),
                Slider(
                  min: 0.15,
                  max: 1.0,
                  value: _bgOpacity,
                  onChanged: (v) {
                    setState(() => _bgOpacity = v);
                    _persistSettings();
                  },
                ),
                Text('عدد الأسطر المعروضة: $_maxLines'),
                Slider(
                  min: 1,
                  max: 8,
                  divisions: 7,
                  value: _maxLines.toDouble(),
                  onChanged: (v) {
                    setState(() => _maxLines = v.round());
                    _persistSettings();
                  },
                ),
                const SizedBox(height: 8),
                const Text('لون النص'),
                const SizedBox(height: 8),
                Row(
                  children: textColors.map((hex) {
                    return GestureDetector(
                      onTap: () {
                        setState(() => _textColor = hex);
                        _persistSettings();
                      },
                      child: Container(
                        margin: const EdgeInsets.only(left: 12),
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: _parseHex(hex),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _textColor == hex ? Colors.cyanAccent : Colors.white24,
                            width: 3,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                const Text('لون الخلفية'),
                const SizedBox(height: 8),
                Row(
                  children: bgColors.map((hex) {
                    return GestureDetector(
                      onTap: () {
                        setState(() => _bgColor = hex);
                        _persistSettings();
                      },
                      child: Container(
                        margin: const EdgeInsets.only(left: 12),
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: _parseHex(hex),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _bgColor == hex ? Colors.cyanAccent : Colors.white24,
                            width: 3,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            await widget.storage.resetDefaults();
            setState(() => _loadAllSettings());
            _persistSettings();
          },
          icon: const Icon(Icons.restore),
          label: const Text('إعادة ضبط إعدادات العرض والصوت للافتراضي'),
        ),
      ],
    );
  }

  Widget _buildApiKeysTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ElevatedButton.icon(
          onPressed: _showAddKeyDialog,
          icon: const Icon(Icons.add),
          label: const Text('إضافة مفتاح Google Gemini API جديد'),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
            backgroundColor: const Color(0xFF0284C7),
            foregroundColor: Colors.white,
          ),
        ),
        const SizedBox(height: 14),
        if (_apiKeys.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'لا توجد مفاتيح مضافة بعد. أضف مفتاح Gemini API الخاص بك واختر النموذج المناسب.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ..._apiKeys.map((item) {
          return Card(
            child: ListTile(
              leading: Radio<String>(
                value: item.id,
                groupValue: _selectedKeyId,
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedKeyId = val);
                    _persistSettings();
                  }
                },
              ),
              title: Text(item.label, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('${item.model} • ••••${item.key.length > 4 ? item.key.substring(item.key.length - 4) : ''}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.check_circle_outline, color: Colors.greenAccent),
                    tooltip: 'اختبار المفتاح',
                    onPressed: () async {
                      final err = await NativeBridge.testGeminiApiKey(item.key);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(err ?? 'المفتاح يعمل بنجاح ✅'),
                          backgroundColor: err == null ? Colors.green : Colors.redAccent,
                        ),
                      );
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                    onPressed: () {
                      setState(() {
                        _apiKeys.removeWhere((k) => k.id == item.id);
                        if (_selectedKeyId == item.id && _apiKeys.isNotEmpty) {
                          _selectedKeyId = _apiKeys.first.id;
                        }
                      });
                      _persistSettings();
                    },
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  void _showAddKeyDialog() {
    final labelCtrl = TextEditingController(text: 'مفتاح Gemini ${_apiKeys.length + 1}');
    final keyCtrl = TextEditingController();
    String selectedModel = _geminiModels.first;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF131C31),
          title: const Text('إضافة مفتاح Gemini API'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: 'اسم تعريفي للمفتاح'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: keyCtrl,
                decoration: const InputDecoration(labelText: 'مفتاح API (AIza...)'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: selectedModel,
                dropdownColor: const Color(0xFF1E293B),
                decoration: const InputDecoration(labelText: 'نموذج Gemini'),
                items: _geminiModels
                    .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedModel = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () {
                final k = keyCtrl.text.trim();
                if (k.isEmpty) return;
                final newItem = ApiKeyItem(
                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                  label: labelCtrl.text.trim().isEmpty ? 'Gemini Key' : labelCtrl.text.trim(),
                  key: k,
                  model: selectedModel,
                );
                setState(() {
                  _apiKeys.add(newItem);
                  _selectedKeyId = newItem.id;
                });
                _persistSettings();
                Navigator.pop(ctx);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTranscriptTab() {
    final fullText = _transcripts.map((e) => '[${e.time}] ${e.text}').join('\n');
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              ElevatedButton.icon(
                onPressed: _transcripts.isEmpty
                    ? null
                    : () {
                        Clipboard.setData(ClipboardData(text: fullText));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم نسخ السجل بالكامل')),
                        );
                      },
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('نسخ'),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: _transcripts.isEmpty
                    ? null
                    : () async {
                        final dir = await getTemporaryDirectory();
                        final file = File('${dir.path}/Fayrooz_Transcript.txt');
                        await file.writeAsString(fullText);
                        await Share.shareXFiles([XFile(file.path)], text: 'سجل ترجمة Fayrooz');
                      },
                icon: const Icon(Icons.ios_share, size: 18),
                label: const Text('تصدير TXT'),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.delete_sweep, color: Colors.redAccent),
                onPressed: _transcripts.isEmpty
                    ? null
                    : () {
                        setState(() => _transcripts.clear());
                        widget.storage.saveTranscripts(_transcripts);
                      },
              ),
            ],
          ),
        ),
        Expanded(
          child: _transcripts.isEmpty
              ? const Center(child: Text('لا يوجد سجل ترجمة حتى الآن'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _transcripts.length,
                  itemBuilder: (_, i) {
                    final item = _transcripts[i];
                    return Card(
                      child: ListTile(
                        title: Text(item.text),
                        subtitle: Text(item.time, style: const TextStyle(fontSize: 11)),
                        trailing: IconButton(
                          icon: const Icon(Icons.copy, size: 18),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: item.text));
                          },
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Color _parseHex(String hex) {
    final clean = hex.replaceAll('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }
}
