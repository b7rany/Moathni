import 'app_settings.dart';
import 'package:flutter/material.dart';
import 'arabic_format.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DhikrItem {
  final String id;
  final String text;
  final int targetCount;
  final String note;

  const DhikrItem({
    required this.id,
    required this.text,
    required this.targetCount,
    this.note = '',
  });
}

class AdhkarAndTasbihScreen extends StatefulWidget {
  const AdhkarAndTasbihScreen({super.key});

  @override
  State<AdhkarAndTasbihScreen> createState() => _AdhkarAndTasbihScreenState();
}

class _AdhkarAndTasbihScreenState extends State<AdhkarAndTasbihScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  final Map<String, int> _remainingMorning = {};
  final Map<String, int> _remainingEvening = {};

  int _tasbihCount = 0;
  int _tasbihTarget = 33;
  int _selectedTasbihPhraseIndex = 0;

  static const List<DhikrItem> _morningAdhkar = [
    DhikrItem(
      id: 'm_1',
      text:
          'أصبحنا وأصبح الملك لله، والحمد لله، لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير.',
      targetCount: 1,
    ),
    DhikrItem(
      id: 'm_2',
      text:
          'اللهم بك أصبحنا، وبك أمسينا، وبك نحيا، وبك نموت، وإليك النشور.',
      targetCount: 1,
    ),
    DhikrItem(
      id: 'm_3',
      text:
          'رضيت بالله رباً، وبالإسلام ديناً، وبمحمدٍ صلى الله عليه وسلم نبياً.',
      targetCount: 3,
    ),
    DhikrItem(
      id: 'm_4',
      text:
          'سبحان الله وبحمده: عدد خلقه، ورضا نفسه، وزنة عرشه، ومداد كلماته.',
      targetCount: 3,
    ),
    DhikrItem(
      id: 'm_5',
      text:
          'بسم الله الذي لا يضر مع اسمه شيء في الأرض ولا في السماء وهو السميع العليم.',
      targetCount: 3,
    ),
    DhikrItem(
      id: 'm_6',
      text: 'أستغفر الله وأتوب إليه.',
      targetCount: 100,
      note: 'يُستحب الإكثار منها في الصباح والمساء',
    ),
  ];

  static const List<DhikrItem> _eveningAdhkar = [
    DhikrItem(
      id: 'e_1',
      text:
          'أمسينا وأمسى الملك لله، والحمد لله، لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير.',
      targetCount: 1,
    ),
    DhikrItem(
      id: 'e_2',
      text:
          'اللهم بك أمسينا، وبك أصبحنا، وبك نحيا، وبك نموت، وإليك المصير.',
      targetCount: 1,
    ),
    DhikrItem(
      id: 'e_3',
      text:
          'رضيت بالله رباً، وبالإسلام ديناً، وبمحمدٍ صلى الله عليه وسلم نبياً.',
      targetCount: 3,
    ),
    DhikrItem(
      id: 'e_4',
      text: 'أعوذ بكلمات الله التامات من شر ما خلق.',
      targetCount: 3,
    ),
    DhikrItem(
      id: 'e_5',
      text:
          'بسم الله الذي لا يضر مع اسمه شيء في الأرض ولا في السماء وهو السميع العليم.',
      targetCount: 3,
    ),
    DhikrItem(
      id: 'e_6',
      text: 'سبحان الله وبحمده.',
      targetCount: 100,
    ),
  ];

  static const List<String> _tasbihPhrases = [
    'سبحان الله',
    'الحمد لله',
    'الله أكبر',
    'لا إله إلا الله',
    'أستغفر الله',
    'لا حول ولا قوة إلا بالله',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _initCounters();
    _loadSavedState();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _initCounters() {
    for (final item in _morningAdhkar) {
      _remainingMorning[item.id] = item.targetCount;
    }
    for (final item in _eveningAdhkar) {
      _remainingEvening[item.id] = item.targetCount;
    }
  }

  Future<void> _loadSavedState() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _tasbihCount = prefs.getInt('tasbih_count') ?? 0;
      _tasbihTarget = prefs.getInt('tasbih_target') ?? 33;
      _selectedTasbihPhraseIndex = (prefs.getInt('tasbih_phrase_idx') ?? 0)
          .clamp(0, _tasbihPhrases.length - 1);

      for (final item in _morningAdhkar) {
        _remainingMorning[item.id] =
            prefs.getInt('dhikr_${item.id}') ?? item.targetCount;
      }
      for (final item in _eveningAdhkar) {
        _remainingEvening[item.id] =
            prefs.getInt('dhikr_${item.id}') ?? item.targetCount;
      }
    });
  }

  void _showResetSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _decrementDhikr(DhikrItem item, bool isMorning) async {
    final map = isMorning ? _remainingMorning : _remainingEvening;
    final current = map[item.id] ?? item.targetCount;
    if (current <= 0) return;

    final nextVal = current - 1;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('dhikr_${item.id}', nextVal);

    if (nextVal == 0) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.selectionClick();
    }

    setState(() {
      map[item.id] = nextVal;
    });
  }

  Future<void> _resetSectionAdhkar(bool isMorning) async {
    final list = isMorning ? _morningAdhkar : _eveningAdhkar;
    final map = isMorning ? _remainingMorning : _remainingEvening;
    final prefs = await SharedPreferences.getInstance();

    for (final item in list) {
      await prefs.setInt('dhikr_${item.id}', item.targetCount);
      map[item.id] = item.targetCount;
    }

    HapticFeedback.selectionClick();
    setState(() {});
    _showResetSnackBar(
      isMorning ? tx('تم تصفير أذكار الصباح') : tx('تم تصفير أذكار المساء'),
    );
  }

  Future<void> _resetAllAdhkar() async {
    final prefs = await SharedPreferences.getInstance();

    for (final item in _morningAdhkar) {
      await prefs.setInt('dhikr_${item.id}', item.targetCount);
      _remainingMorning[item.id] = item.targetCount;
    }

    for (final item in _eveningAdhkar) {
      await prefs.setInt('dhikr_${item.id}', item.targetCount);
      _remainingEvening[item.id] = item.targetCount;
    }

    HapticFeedback.selectionClick();
    setState(() {});
    _showResetSnackBar(tx('تم تصفير جميع أذكار الصباح والمساء'));
  }

  Future<void> _incrementTasbih() async {
    final next = _tasbihCount + 1;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('tasbih_count', next);

    if (_tasbihTarget > 0 && next % _tasbihTarget == 0) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }

    setState(() {
      _tasbihCount = next;
    });
  }

  Future<void> _resetTasbih() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('tasbih_count', 0);

    HapticFeedback.selectionClick();
    setState(() {
      _tasbihCount = 0;
    });
    _showResetSnackBar(tx('تم تصفير عداد السبحة الإلكترونية'));
  }

  Future<void> _setTasbihTarget(int target) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('tasbih_target', target);
    setState(() {
      _tasbihTarget = target;
    });
  }

  Future<void> _setTasbihPhraseIndex(int idx) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('tasbih_phrase_idx', idx);
    setState(() {
      _selectedTasbihPhraseIndex = idx;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.surface,
          child: TabBar(
            controller: _tabController,
            labelColor: Theme.of(context).colorScheme.primary,
            indicatorColor: const Color(0xFFD4AF37),
            tabs: [
              Tab(icon: Icon(Icons.menu_book), text: tx('الصباح والمساء')),
              Tab(icon: Icon(Icons.fingerprint), text: tx('السبحة الإلكترونية')),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildAdhkarSubTab(),
              _buildTasbihSubTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAdhkarSubTab() {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const SizedBox(height: 8),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: const Color(0xFF0D3B2E).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: TabBar(
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              tabs: [
                Tab(text: tx('أذكار الصباح')),
                Tab(text: tx('أذكار المساء')),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildDhikrList(items: _morningAdhkar, isMorning: true),
                _buildDhikrList(items: _eveningAdhkar, isMorning: false),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDhikrList({
    required List<DhikrItem> items,
    required bool isMorning,
  }) {
    final map = isMorning ? _remainingMorning : _remainingEvening;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                isMorning
                    ? tx('يُستحب بعد الفجر وحتى الشروق')
                    : tx('يُستحب بعد العصر وحتى الليل'),
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
            TextButton.icon(
              onPressed: () => _resetSectionAdhkar(isMorning),
              icon: const Icon(Icons.refresh, size: 17),
              label: Text(tx('تصفير القسم')),
            ),
            TextButton.icon(
              onPressed: _resetAllAdhkar,
              icon: const Icon(Icons.clear_all, size: 17),
              label: Text(tx('تصفير الكل')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...items.map((item) {
          final rem = map[item.id] ?? item.targetCount;
          final done = rem == 0;

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            color: done
                ? const Color(0xFF1B7A43).withValues(alpha: 0.08)
                : null,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _decrementDhikr(item, isMorning),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.text,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.65,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (item.note.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        tx(item.note),
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${tr('التكرار المطلوب', 'Repeat')}: ${arabicDigits(item.targetCount)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: done
                                ? const Color(0xFF1B7A43)
                                : const Color(0xFF0D3B2E),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            done ? tx('اكتمل ✓') : '${tr('المتبقي', 'Left')}: ${arabicDigits(rem)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildTasbihSubTab() {
    final currentPhrase = _tasbihPhrases[_selectedTasbihPhraseIndex];
    final progress = (_tasbihTarget > 0)
        ? ((_tasbihCount % _tasbihTarget) / _tasbihTarget).clamp(0.0, 1.0)
        : 0.0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx('اختر الذكر'),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: _selectedTasbihPhraseIndex,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                  items: List.generate(
                    _tasbihPhrases.length,
                    (idx) => DropdownMenuItem<int>(
                      value: idx,
                      child: Text(_tasbihPhrases[idx]),
                    ),
                  ),
                  onChanged: (val) {
                    if (val != null) {
                      _setTasbihPhraseIndex(val);
                    }
                  },
                ),
                const SizedBox(height: 12),
                Text(
                  tx('هدف الدورة'),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [33, 100, 0].map((target) {
                    final label = target == 0 ? tx('مفتوح') : arabicDigits(target);
                    return ChoiceChip(
                      label: Text(label),
                      selected: _tasbihTarget == target,
                      onSelected: (_) => _setTasbihTarget(target),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
          decoration: BoxDecoration(
            color: const Color(0xFF0D3B2E),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              Text(
                currentPhrase,
                style: const TextStyle(
                  color: Color(0xFFD4AF37),
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: 150,
                height: 150,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (_tasbihTarget > 0)
                      SizedBox(
                        width: 150,
                        height: 150,
                        child: CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 8,
                          backgroundColor: Colors.white24,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFFD4AF37),
                          ),
                        ),
                      ),
                    Text(
                      arabicDigits(_tasbihCount),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 38,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              if (_tasbihTarget > 0) ...[
                const SizedBox(height: 10),
                Text(
                  '${tr('في الدورة الحالية', 'This cycle')}: ${arabicDigits(_tasbihCount % _tasbihTarget)} ${tr('من', 'of')} ${arabicDigits(_tasbihTarget)}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _incrementTasbih,
                      icon: const Icon(Icons.add_circle_outline, size: 24),
                      label: Text(
                        tx('سبّح الآن'),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 14,
                      ),
                    ),
                    onPressed: _resetTasbih,
                    icon: const Icon(Icons.restart_alt),
                    label: Text(tx('تصفير')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
