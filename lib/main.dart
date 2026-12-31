import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _weekdayLabel(DateTime date) {
  const names = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
  return names[date.weekday - 1];
}

void main() {
  runApp(const PetDiaryApp());
}

class PetDiaryApp extends StatelessWidget {
  const PetDiaryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '寵物幸福日記',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFD98268),
        ),
        scaffoldBackgroundColor: const Color(0xFFFFFAF6),
      ),
      home: const HomePage(),
    );
  }
}

class DiaryEntry {
  const DiaryEntry({
    required this.title,
    required this.description,
    required this.date,
    this.photoBase64,
    this.petId,
    this.healthTags = const [],
    this.category = '未分類',
  });

  final String title;
  final String description;
  final DateTime date;
  final String? photoBase64;
  final String? petId;
  final List<String> healthTags;
  final String category;

  Map<String, dynamic> toJson() => {
        'title': title,
        'description': description,
        'date': date.toIso8601String(),
        'photoBase64': photoBase64,
        'petId': petId,
        'healthTags': healthTags,
        'category': category,
      };

  factory DiaryEntry.fromJson(Map<String, dynamic> json) {
    return DiaryEntry(
      title: json['title'] as String,
      description: json['description'] as String,
      date: DateTime.parse(json['date'] as String),
      photoBase64: json['photoBase64'] as String?,
      petId: json['petId'] as String?,
      healthTags: (json['healthTags'] as List<dynamic>?)?.whereType<String>().toList() ?? const [],
      category: json['category'] as String? ?? '未分類',
    );
  }
}

class PetProfile {
  const PetProfile({
    required this.id,
    required this.name,
    required this.breed,
    required this.age,
    this.photoBase64,
  });

  final String id;
  final String name;
  final String breed;
  final String age;
  final String? photoBase64;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'breed': breed,
        'age': age,
        'photoBase64': photoBase64,
      };

  factory PetProfile.fromJson(
    Map<String, dynamic> json, {
    required String fallbackId,
  }) => PetProfile(
        id: json['id'] as String? ?? fallbackId,
        name: json['name'] as String,
        breed: json['breed'] as String? ?? '',
        age: json['age'] as String? ?? '',
        photoBase64: json['photoBase64'] as String?,
      );
}

class _CareNumberField extends StatelessWidget {
  const _CareNumberField({required this.label, required this.initial,
    required this.max, required this.onChanged});

  final String label;
  final int initial;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: ValueKey(label),
    initialValue: initial.toString(),
    keyboardType: TextInputType.number,
    decoration: InputDecoration(labelText: label),
    validator: (text) {
      final value = int.tryParse(text ?? '');
      return value == null || value < 1 || value > max ? '請輸入 1 至 $max 的整數' : null;
    },
    onChanged: (text) {
      final value = int.tryParse(text);
      if (value != null && value >= 1 && value <= max) onChanged(value);
    },
  );
}

class _CareTask {
  _CareTask({required this.title, required this.dueAt, this.done = false,
    this.seriesId, this.repeatUnit = 'none', this.repeatInterval = 1,
    this.timesPerDay = 1, this.spacingHours = 8, this.anchorAt,
    this.occurrence = 0, this.petId});

  final String title;
  final DateTime dueAt;
  bool done;
  final String? seriesId;
  final String repeatUnit;
  final int repeatInterval;
  final int timesPerDay;
  final int spacingHours;
  final DateTime? anchorAt;
  final int occurrence;
  final String? petId;

  _CareTask? nextOccurrence() {
    if (repeatUnit == 'none' || seriesId == null) return null;
    final anchor = anchorAt ?? dueAt;
    final next = occurrence + 1;
    DateTime nextDate;
    if (repeatUnit == 'hours') {
      nextDate = anchor.add(Duration(hours: next * repeatInterval));
    } else {
      final count = timesPerDay.clamp(1, 24).toInt();
      final cycle = next ~/ count;
      final slot = next % count;
      final days = cycle * repeatInterval * (repeatUnit == 'weeks' ? 7 : 1);
      nextDate = DateTime(anchor.year, anchor.month, anchor.day + days,
          anchor.hour + slot * spacingHours, anchor.minute);
    }
    return _CareTask(title: title, dueAt: nextDate, seriesId: seriesId,
      repeatUnit: repeatUnit, repeatInterval: repeatInterval,
      timesPerDay: timesPerDay, spacingHours: spacingHours,
      anchorAt: anchor, occurrence: next, petId: petId);
  }

  String get repeatLabel {
    if (repeatUnit == 'none') return '不重複';
    if (repeatUnit == 'hours') return '每 $repeatInterval 小時';
    final unit = repeatUnit == 'weeks' ? '週' : '天';
    return '每 $repeatInterval $unit，排程日 $timesPerDay 次'
        '${timesPerDay > 1 ? '，間隔 $spacingHours 小時' : ''}';
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'dueAt': dueAt.toIso8601String(),
        'done': done,
        'seriesId': seriesId,
        'repeatUnit': repeatUnit,
        'repeatInterval': repeatInterval,
        'timesPerDay': timesPerDay,
        'spacingHours': spacingHours,
        'anchorAt': anchorAt?.toIso8601String(),
        'occurrence': occurrence,
        'petId': petId,
      };

  factory _CareTask.fromJson(Map<String, dynamic> json) => _CareTask(
        title: json['title'] as String,
        dueAt: DateTime.parse(json['dueAt'] as String),
        done: json['done'] as bool? ?? false,
        seriesId: json['seriesId'] as String?,
        repeatUnit: json['repeatUnit'] as String? ?? 'none',
        repeatInterval: json['repeatInterval'] as int? ?? 1,
        timesPerDay: json['timesPerDay'] as int? ?? 1,
        spacingHours: json['spacingHours'] as int? ?? 8,
        anchorAt: DateTime.tryParse(json['anchorAt'] as String? ?? ''),
        occurrence: json['occurrence'] as int? ?? 0,
        petId: json['petId'] as String?,
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final List<DiaryEntry> _entries = [];
  final List<PetProfile> _pets = [];
  final List<_CareTask> _careTasks = [];
  final SharedPreferencesAsync _prefs = SharedPreferencesAsync();
  final PageController _petPageController =
      PageController(viewportFraction: 0.96);
  bool _isLoading = true;
  String? _loadError;
  int _selectedIndex = 0;
  String _poisonSpecies = '狗';
  String? _poisonCategory;
  String _poisonQuery = '';
  Timer? _timelineSearchTimer;
  Timer? _poisonSearchTimer;
  final Map<String, Uint8List> _photoCache = {};
  String _timelineQuery = '';
  String? _timelinePet;
  String? _carePetFilter;
  String? _timelineCategory;
  String? _timelineHealth;
  DateTime? _timelineDate;
  static const _diaryCategories = [
    '未分類', '吃飯', '散步', '玩耍', '睡眠', '洗澡', '看診', '成長紀錄', '其他',
  ];
  int _currentPetPage = 0;
  String? _activePetId;

  PetProfile? get _activePet {
    final activePetId = _activePetId;
    if (activePetId == null) return null;
    for (final pet in _pets) {
      if (pet.id == activePetId) return pet;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  @override
  void dispose() {
    _timelineSearchTimer?.cancel();
    _poisonSearchTimer?.cancel();
    _photoCache.clear();
    _petPageController.dispose();
    super.dispose();
  }

  Future<void> _loadEntries() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final savedData = await _prefs.getString('diary_entries');
      final loadedEntries = <DiaryEntry>[];
      final savedPets = await _prefs.getString('pet_profiles');
      final loadedPets = <PetProfile>[];
      final savedCareTasks = await _prefs.getString('care_tasks');
      final loadedCareTasks = <_CareTask>[];

      if (savedData != null) {
        final decoded = jsonDecode(savedData) as List<dynamic>;
        loadedEntries.addAll(
          decoded.map(
            (item) => DiaryEntry.fromJson(item as Map<String, dynamic>),
          ),
        );
      }

      if (savedPets != null) {
        final decodedPets = jsonDecode(savedPets) as List<dynamic>;
        loadedPets.addAll(
          decodedPets.asMap().entries.map(
            (item) => PetProfile.fromJson(
              item.value as Map<String, dynamic>,
              fallbackId: 'pet-${item.key}',
            ),
          ),
        );
      }

      if (savedCareTasks != null) {
        final decodedTasks = jsonDecode(savedCareTasks) as List<dynamic>;
        loadedCareTasks.addAll(
          decodedTasks.map(
            (item) => _CareTask.fromJson(item as Map<String, dynamic>),
          ),
        );
      }

      if (!mounted) return;
      setState(() {
        _entries
          ..clear()
          ..addAll(loadedEntries);
        _pets
          ..clear()
          ..addAll(loadedPets);
        _careTasks
          ..clear()
          ..addAll(loadedCareTasks);
        _isLoading = false;
      });
    } catch (error) {
      debugPrint('讀取日記失敗：$error');
      if (mounted) {
        setState(() {
          _loadError = '日記載入失敗，請確認儲存資料後重試。';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _saveEntries() async {
    final data = jsonEncode(
      _entries.map((entry) => entry.toJson()).toList(),
    );
    await _prefs.setString('diary_entries', data);
  }

  Future<void> _savePets() async {
    final data = jsonEncode(_pets.map((pet) => pet.toJson()).toList());
    await _prefs.setString('pet_profiles', data);
  }

  Future<void> _saveCareTasks() async {
    final data = jsonEncode(_careTasks.map((task) => task.toJson()).toList());
    await _prefs.setString('care_tasks', data);
  }

  Future<void> _addCareTask() => _showCareTaskEditor();

  Future<void> _showCareTaskEditor({_CareTask? existing}) async {
    final titleController = TextEditingController(text: existing?.title ?? '');
    var dueAt = existing?.dueAt ?? DateTime.now().add(const Duration(days: 1));
    var repeatUnit = existing?.repeatUnit ?? 'none';
    var repeatInterval = existing?.repeatInterval ?? 1;
    var timesPerDay = existing?.timesPerDay ?? 1;
    var spacingHours = existing?.spacingHours ?? 8;
    String? selectedPetId = existing?.petId;
    String? scheduleError;
    final scheduleFormKey = GlobalKey<FormState>();
    final task = await showDialog<_CareTask>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          title: Text(existing == null ? '新增照護提醒' : '編輯照護提醒'),
          content: Form(
            key: scheduleFormKey,
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '待辦事項',
                  hintText: '例如：餵藥、梳毛、回診',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: selectedPetId ?? '',
                decoration: const InputDecoration(labelText: '所屬毛孩'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('未指定毛孩')),
                  ..._pets.map((pet) => DropdownMenuItem(value: pet.id, child: Text(pet.name))),
                ],
                onChanged: (value) => setDialogState(() => selectedPetId = value == '' ? null : value),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final date = await showDatePicker(
                    context: dialogContext,
                    initialDate: dueAt,
                    firstDate: DateTime.now().subtract(
                      const Duration(days: 365),
                    ),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                  );
                  if (date == null || !dialogContext.mounted) return;
                  final time = await showTimePicker(
                    context: dialogContext,
                    initialTime: TimeOfDay.fromDateTime(dueAt),
                  );
                  if (time == null) return;
                  setDialogState(() {
                    dueAt = DateTime(
                      date.year,
                      date.month,
                      date.day,
                      time.hour,
                      time.minute,
                    );
                  });
                },
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text(
                  '${dueAt.year}/${dueAt.month}/${dueAt.day} ${_weekdayLabel(dueAt)}  ${dueAt.hour.toString().padLeft(2, '0')}:${dueAt.minute.toString().padLeft(2, '0')}',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: repeatUnit,
                decoration: const InputDecoration(labelText: '重複週期'),
                items: const [
                  DropdownMenuItem(value: 'none', child: Text('不重複')),
                  DropdownMenuItem(value: 'days', child: Text('按天')),
                  DropdownMenuItem(value: 'weeks', child: Text('按週（依起始星期）')),
                  DropdownMenuItem(value: 'hours', child: Text('每隔幾小時')),
                ],
                onChanged: (value) => setDialogState(() {
                  repeatUnit = value ?? 'none';
                  scheduleError = null;
                }),
              ),
              if (repeatUnit != 'none') ...[
                const SizedBox(height: 10),
                _CareNumberField(
                  label: repeatUnit == 'hours' ? '間隔小時' : repeatUnit == 'weeks' ? '間隔週數' : '間隔天數',
                  initial: repeatInterval, max: repeatUnit == 'hours' ? 8760 : 365,
                  onChanged: (value) => repeatInterval = value,
                ),
                if (repeatUnit != 'hours') ...[
                  const SizedBox(height: 10),
                  _CareNumberField(label: '每個排程日幾次', initial: timesPerDay, max: 24,
                  onChanged: (value) => setDialogState(() {
                    timesPerDay = value;
                    scheduleError = null;
                  })),
                  if (timesPerDay > 1) ...[
                    const SizedBox(height: 10),
                    _CareNumberField(label: '每次間隔小時', initial: spacingHours, max: 23,
                      onChanged: (value) => spacingHours = value),
                  ],
                  const SizedBox(height: 6),
                  const Text('以選擇的日期時間為第一次，之後依間隔安排。', style: TextStyle(fontSize: 12)),
                ],
                if (scheduleError != null) Text(scheduleError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ],
          ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final title = titleController.text.trim();
                if (title.isEmpty) return;
                if (!(scheduleFormKey.currentState?.validate() ?? false)) return;
                if (repeatUnit != 'none' && repeatUnit != 'hours' &&
                    dueAt.hour + (timesPerDay - 1) * spacingHours >= 24) {
                  setDialogState(() => scheduleError = '每日次數與間隔須在當天午夜前完成。');
                  return;
                }
                Navigator.pop(
                  dialogContext,
                  _CareTask(title: title, dueAt: dueAt,
                    seriesId: repeatUnit == 'none' ? null : DateTime.now().microsecondsSinceEpoch.toString(),
                    repeatUnit: repeatUnit, repeatInterval: repeatInterval,
                    timesPerDay: timesPerDay, spacingHours: spacingHours, anchorAt: dueAt,
                    petId: selectedPetId, done: existing?.done ?? false),
                );
              },
              child: Text(existing == null ? '新增' : '儲存'),
            ),
          ],
        ),
      ),
    );
    titleController.dispose();
    if (task == null || !mounted) return;
    setState(() {
      if (existing == null) {
        _careTasks.add(task);
      } else {
        final index = _careTasks.indexOf(existing);
        if (index < 0) return;
        // Keep completed history and replace any pending next occurrence.
        if (existing.seriesId != null && !existing.done) {
          _careTasks.removeWhere((item) => item != existing && !item.done &&
              item.seriesId == existing.seriesId && item.occurrence > existing.occurrence);
        }
        final currentIndex = _careTasks.indexOf(existing);
        _careTasks[currentIndex] = task;
      }
    });
    await _saveCareTasks();
  }

  Future<void> _toggleCareTask(_CareTask task, bool? checked) async {
    setState(() {
      task.done = checked ?? false;
      if (task.done) {
        final next = task.nextOccurrence();
        if (next != null && !_careTasks.any((item) =>
            item.seriesId == next.seriesId && item.occurrence == next.occurrence)) {
          _careTasks.add(next);
        }
      }
    });
    try {
      await _saveCareTasks();
    } catch (error) {
      debugPrint('儲存照護待辦失敗：$error');
    }
  }

  Future<void> _deleteCareTask(_CareTask task) async {
    setState(() => _careTasks.remove(task));
    try {
      await _saveCareTasks();
    } catch (error) {
      debugPrint('刪除照護待辦失敗：$error');
    }
  }

  Future<void> _addPet() => _showPetEditor();

  Future<void> _showPetEditor({PetProfile? existing}) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final breedController = TextEditingController(text: existing?.breed ?? '');
    final ageController = TextEditingController(text: existing?.age ?? '');
    final initialPhoto = _decodePhoto(existing?.photoBase64);
    Uint8List? photoBytes = initialPhoto;
    bool nameMissing = false;

    final pet = await showDialog<PetProfile>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
        scrollable: true,
        title: Text(existing == null ? '新增毛孩' : '編輯毛孩資料'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: InputDecoration(
                labelText: '名字 *',
                hintText: '例如：小白',
                errorText: nameMissing ? '請輸入毛孩名字' : null,
              ),
              onChanged: (_) {
                if (nameMissing) setDialogState(() => nameMissing = false);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: breedController,
              decoration: const InputDecoration(
                labelText: '品種',
                hintText: '例如：米克斯',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ageController,
              decoration: const InputDecoration(
                labelText: '年齡',
                hintText: '例如：3歲',
              ),
            ),
            const SizedBox(height: 14),
            _DiaryPhotoPicker(
              initialBytes: initialPhoto,
              onChanged: (bytes) => photoBytes = bytes,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final name = nameController.text.trim();
              if (name.isEmpty) {
                setDialogState(() => nameMissing = true);
                return;
              }
              Navigator.pop(
                dialogContext,
                PetProfile(
                  id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
                  name: name,
                  breed: breedController.text.trim(),
                  age: ageController.text.trim(),
                  photoBase64:
                      photoBytes == null ? null : base64Encode(photoBytes!),
                ),
              );
            },
            child: const Text('儲存'),
          ),
        ],
      )),
    );

    nameController.dispose();
    breedController.dispose();
    ageController.dispose();

    if (pet == null || !mounted) return;
    try {
      final index = _pets.indexWhere((item) => item.id == pet.id);
      final previous = index < 0 ? null : _pets[index];
      setState(() {
        if (index < 0) {
          _pets.add(pet);
        } else {
          _pets[index] = pet;
        }
      });
      try {
      await _savePets();
      } catch (_) {
        if (mounted) {
          setState(() {
            if (index < 0) {
              _pets.removeWhere((item) => item.id == pet.id);
            } else if (previous != null) {
              _pets[index] = previous;
            }
          });
        }
        rethrow;
      }
      if (mounted && existing != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('毛孩資料已更新。')),
        );
      }
    } catch (error) {
      debugPrint('儲存毛孩資料失敗：$error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('毛孩資料尚未保存到裝置。')),
        );
      }
    }
  }

  Future<void> _addDiary({PetProfile? pet}) async {
    final titleController = TextEditingController();
    final descriptionController = TextEditingController();
    Uint8List? photoBytes;
    String? selectedPetId = pet?.id;
    final healthTags = <String>{};
    var category = '未分類';
    var diaryDate = DateTime.now();

    final entry = await showDialog<DiaryEntry>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) {
        return AlertDialog(
          scrollable: true,
          title: Text(pet == null ? '新增日記' : '新增${pet.name}的日記'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(
                  labelText: '日記標題',
                  hintText: '例如：今天去散步',
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: 560,
                child: TextField(
                controller: descriptionController,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                minLines: 3,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: '日記內容',
                  hintText: '記下今天和毛孩的小故事',
                  alignLabelWithHint: true,
                ),
              )),
              _DiaryDraftButton(controller: descriptionController),
              if (pet == null && _pets.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  value: selectedPetId,
                  decoration: const InputDecoration(labelText: '毛孩'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('未指定'),
                    ),
                    ..._pets.map(
                      (item) => DropdownMenuItem<String?>(
                        value: item.id,
                        child: Text(item.name),
                      ),
                    ),
                  ],
                  onChanged: (value) => selectedPetId = value,
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: category,
                decoration: const InputDecoration(labelText: '生活分類'),
                items: _diaryCategories.map((item) => DropdownMenuItem(
                  value: item, child: Text(item),
                )).toList(),
                onChanged: (value) {
                  if (value != null) setDialogState(() => category = value);
                },
              ),
              const SizedBox(height: 16),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text('日記日期 ${diaryDate.year}/${diaryDate.month}/${diaryDate.day} ${_weekdayLabel(diaryDate)}'),
                onPressed: () async {
                  final date = await showDatePicker(
                    context: dialogContext,
                    initialDate: diaryDate,
                    firstDate: DateTime(1900),
                    lastDate: DateTime.now(),
                  );
                  if (date != null && dialogContext.mounted) {
                    setDialogState(() => diaryDate = date);
                  }
                },
              ),
              const SizedBox(height: 8),
              _DiaryPhotoPicker(
                centered: true,
                onChanged: (bytes) => photoBytes = bytes,
              ),
                ],
              ),
              const SizedBox(height: 16),
              _HealthTagPicker(
                selected: healthTags,
                onChanged: (tags) {
                  healthTags..clear()..addAll(tags);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final title = titleController.text.trim();
                if (title.isEmpty) return;

                Navigator.pop(
                  dialogContext,
                  DiaryEntry(
                    title: title,
                    description: descriptionController.text.trim(),
                    date: diaryDate,
                    photoBase64:
                        photoBytes == null ? null : base64Encode(photoBytes!),
                    petId: selectedPetId,
                    healthTags: healthTags.toList(),
                    category: category,
                  ),
                );
              },
              child: const Text('儲存'),
            ),
          ],
        );
      }),
    );

    titleController.dispose();
    descriptionController.dispose();

    if (entry != null) {
      setState(() {
        _entries.insert(0, entry);
      });

      try {
        await _saveEntries();
      } catch (error) {
        debugPrint('儲存日記失敗：$error');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('日記尚未保存到裝置。'),
              action: SnackBarAction(
                label: '重試',
                onPressed: _retrySave,
              ),
            ),
          );
        }
      }
    }
  }

  Future<void> _editDiary(int index) async {
    final entry = _entries[index];
    final titleController = TextEditingController(text: entry.title);
    final descriptionController = TextEditingController(
      text: entry.description,
    );
    Uint8List? photoBytes = _decodePhoto(entry.photoBase64);
    String? selectedPetId = entry.petId;
    final healthTags = entry.healthTags.toSet();
    var category = entry.category;
    var diaryDate = entry.date;

    final updatedEntry = await showDialog<DiaryEntry>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) {
        return AlertDialog(
          scrollable: true,
          title: const Text('編輯日記'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '日記標題',
                  hintText: '例如：今天去散步',
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: 560,
                child: TextField(
                controller: descriptionController,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                minLines: 3,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: '日記內容',
                  hintText: '記下今天和毛孩的小故事',
                  alignLabelWithHint: true,
                ),
              )),
              _DiaryDraftButton(controller: descriptionController),
              if (_pets.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  value: selectedPetId,
                  decoration: const InputDecoration(labelText: '所屬毛孩'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('未指定'),
                    ),
                    ..._pets.map(
                      (pet) => DropdownMenuItem<String?>(
                        value: pet.id,
                        child: Text(pet.name),
                      ),
                    ),
                  ],
                  onChanged: (value) => selectedPetId = value,
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _diaryCategories.contains(category) ? category : '未分類',
                decoration: const InputDecoration(labelText: '生活分類'),
                items: _diaryCategories.map((item) => DropdownMenuItem(
                  value: item, child: Text(item),
                )).toList(),
                onChanged: (value) {
                  if (value != null) setDialogState(() => category = value);
                },
              ),
              const SizedBox(height: 16),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text('日記日期 ${diaryDate.year}/${diaryDate.month}/${diaryDate.day} ${_weekdayLabel(diaryDate)}'),
                onPressed: () async {
                  final date = await showDatePicker(
                    context: dialogContext,
                    initialDate: diaryDate.isAfter(DateTime.now()) ? DateTime.now() : diaryDate,
                    firstDate: DateTime(1900),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                  );
                  if (date != null && dialogContext.mounted) {
                    setDialogState(() => diaryDate = date);
                  }
                },
              ),
              const SizedBox(height: 8),
              _DiaryPhotoPicker(
                centered: true,
                initialBytes: photoBytes,
                onChanged: (bytes) => photoBytes = bytes,
              ),
                ],
              ),
              const SizedBox(height: 16),
              _HealthTagPicker(
                selected: healthTags,
                onChanged: (tags) {
                  healthTags..clear()..addAll(tags);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final title = titleController.text.trim();
                if (title.isEmpty) return;

                Navigator.pop(
                  dialogContext,
                  DiaryEntry(
                    title: title,
                    description: descriptionController.text.trim(),
                    date: diaryDate,
                    photoBase64:
                        photoBytes == null ? null : base64Encode(photoBytes!),
                    petId: selectedPetId,
                    healthTags: healthTags.toList(),
                    category: category,
                  ),
                );
              },
              child: const Text('儲存'),
            ),
          ],
        );
      }),
    );

    titleController.dispose();
    descriptionController.dispose();

    if (updatedEntry == null || !mounted) return;

    setState(() {
      _entries[index] = updatedEntry;
    });
    await _saveAfterChange();
  }

  Future<void> _deleteDiary(int index) async {
    final entry = _entries[index];
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('刪除日記？'),
        content: Text('確定要刪除「${entry.title}」嗎？刪除後無法復原。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('刪除'),
          ),
        ],
      ),
    );

    if (shouldDelete != true || !mounted) return;

    setState(() {
      _entries.removeAt(index);
    });
    await _saveAfterChange();
  }

  Future<void> _saveAfterChange() async {
    try {
      await _saveEntries();
    } catch (error) {
      debugPrint('儲存日記變更失敗：$error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('變更尚未保存到裝置。'),
            action: SnackBarAction(
              label: '重試',
              onPressed: _retrySave,
            ),
          ),
        );
      }
    }
  }

  Future<void> _retrySave() async {
    try {
      await _saveEntries();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('日記已保存。')),
        );
      }
    } catch (error) {
      debugPrint('重試保存日記失敗：$error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('保存仍然失敗，請稍後再試。')),
        );
      }
    }
  }

  Uint8List? _decodePhoto(String? photoBase64) {
    if (photoBase64 == null) return null;
    final cached = _photoCache.remove(photoBase64);
    if (cached != null) {
      _photoCache[photoBase64] = cached;
      return cached;
    }
    try {
      final bytes = base64Decode(photoBase64);
      if (_photoCache.length >= 24) _photoCache.remove(_photoCache.keys.first);
      _photoCache[photoBase64] = bytes;
      return bytes;
    } on FormatException {
      return null;
    }
  }

  Widget _entryLeading(DiaryEntry entry) {
    final photoBytes = _decodePhoto(entry.photoBase64);
    if (photoBytes == null) {
      return const CircleAvatar(child: Icon(Icons.edit_note));
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.memory(
        photoBytes,
        width: 56,
        height: 56,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) =>
            const CircleAvatar(child: Icon(Icons.edit_note)),
      ),
    );
  }

  String _entryPetName(DiaryEntry entry) {
    for (final pet in _pets) {
      if (pet.id == entry.petId) return pet.name;
    }
    return '未指定毛孩';
  }

  Widget _diaryCard(int index, {bool showPetName = false}) {
    final entry = _entries[index];
    return Card(
      color: Colors.white,
      child: InkWell(
        onTap: () => _editDiary(index),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (showPetName) ...[
                    Container(
                      constraints: const BoxConstraints(maxWidth: 90),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE3EAE0),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.pets, size: 14, color: Color(0xFF526951)),
                          const SizedBox(width: 4),
                          Flexible(child: Text(_entryPetName(entry),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                              color: Color(0xFF526951)))),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  _entryLeading(entry),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(entry.title, style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontSize: 18, fontWeight: FontWeight.bold,
            )),
            Text(
              '${entry.date.month}/${entry.date.day} ${_weekdayLabel(entry.date)}  ${entry.description}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (entry.healthTags.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  children: entry.healthTags.map((tag) => Chip(
                    label: Text(tag, style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                  )).toList(),
                ),
              ),
          ],
              )),
              PopupMenuButton<String>(
          tooltip: '日記選項',
          onSelected: (action) {
            if (action == 'edit') {
              _editDiary(index);
            } else if (action == 'delete') {
              _deleteDiary(index);
            }
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'edit', child: Text('編輯')),
            PopupMenuItem(value: 'delete', child: Text('刪除')),
          ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _petCard(PetProfile pet, {VoidCallback? onTap}) {
    final photoBytes = _decodePhoto(pet.photoBase64);
    final breed = pet.breed.isEmpty ? '品種尚未填寫' : pet.breed;
    final age = pet.age.isEmpty ? '年齡尚未填寫' : pet.age;
    return Card(
      color: Colors.white,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        leading: CircleAvatar(
          radius: 34,
          backgroundColor: const Color(0xFFFFE8DC),
          backgroundImage: photoBytes == null ? null : MemoryImage(photoBytes),
          child: photoBytes == null ? const Icon(Icons.pets, size: 30) : null,
        ),
        title: Text(
          pet.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('$breed\n$age'),
        ),
        trailing: onTap == null ? null : const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  Widget _petPhotoCard(PetProfile pet) {
    final photoBytes = _decodePhoto(pet.photoBase64);
    final diaryCount = _entries.where((entry) => entry.petId == pet.id).length;
    final details = [
      if (pet.breed.isNotEmpty) pet.breed,
      if (pet.age.isNotEmpty) pet.age,
    ].join(' · ');

    return Card(
      clipBehavior: Clip.antiAlias,
      color: Colors.white,
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: InkWell(
        onTap: () => setState(() => _activePetId = pet.id),
        child: Column(
          children: [
            Container(
              height: 8,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFFFC267), Color(0xFFE9825D)],
                ),
              ),
            ),
            const SizedBox(height: 22),
            CircleAvatar(
              radius: 60,
              backgroundColor: const Color(0xFFFFE8DC),
              backgroundImage:
                  photoBytes == null ? null : MemoryImage(photoBytes),
              child: photoBytes == null
                  ? const Icon(Icons.pets, size: 44, color: Color(0xFF9B563E))
                  : null,
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Text(
                pet.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF3B2A24),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              details.isEmpty ? '我的毛孩' : details,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 14,
              ),
            ),
            const Spacer(),
            const Divider(height: 1, indent: 18, endIndent: 18),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Row(
                children: [
                  const Icon(
                    Icons.menu_book_outlined,
                    color: Color(0xFF9B563E),
                    size: 19,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    '$diaryCount 篇日記',
                    style: const TextStyle(
                      color: Color(0xFF6F5142),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    '查看日記',
                    style: TextStyle(
                      color: Color(0xFF9B563E),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Icon(
                    Icons.arrow_forward,
                    color: Color(0xFF9B563E),
                    size: 18,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _petCarouselArrow({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.96),
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: const Color(0xFF9B563E)),
      ),
    );
  }

  Widget _emptyDiaryCard() {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 18),
        child: Column(
          children: [
            Icon(
              Icons.photo_camera_back_outlined,
              size: 46,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 12),
            const Text(
              '還沒有日記',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text('記下今天的小事，留住和毛孩的回憶。'),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _addDiary,
              icon: const Icon(Icons.add),
              label: const Text('寫下第一篇日記'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHomePage() {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final carouselWidth = screenWidth < 700 ? screenWidth - 24 : 620.0;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFBE63), Color(0xFFFFA653), Color(0xFFFFF6EC)],
          stops: [0, 0.43, 0.43],
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
        children: [
          const Text(
            '每一天，都有牠陪伴',
            style: TextStyle(
              color: Colors.white,
              fontSize: 28,
              height: 1.15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '把毛孩的可愛瞬間，收藏成照片日記。',
            style: TextStyle(color: Colors.white, fontSize: 15),
          ),
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '我的毛孩',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
              ),
              TextButton.icon(
                onPressed: _addPet,
                icon: const Icon(Icons.add),
                label: const Text('新增'),
              ),
            ],
          ),
          if (_pets.length > 1)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                '左右滑動卡片切換毛孩',
                style: TextStyle(color: Color(0xFF6F5142), fontSize: 13),
              ),
            ),
          if (_pets.isEmpty)
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
                child: Column(
                  children: [
                    const Icon(Icons.pets_outlined, size: 48),
                    const SizedBox(height: 12),
                    const Text('新增毛孩後，牠的專屬卡片會出現在這裡。'),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _addPet,
                      icon: const Icon(Icons.add),
                      label: const Text('新增第一隻毛孩'),
                    ),
                  ],
                ),
              ),
            )
          else
            Align(
              child: SizedBox(
                width: carouselWidth,
                height: 380,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    ScrollConfiguration(
                      behavior: const MaterialScrollBehavior().copyWith(
                        dragDevices: {
                          PointerDeviceKind.touch,
                          PointerDeviceKind.mouse,
                        },
                      ),
                      child: PageView.builder(
                        controller: _petPageController,
                        itemCount: _pets.length,
                        onPageChanged: (index) {
                          setState(() => _currentPetPage = index);
                        },
                        itemBuilder: (context, index) => Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          child: Align(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 540),
                              child: _petPhotoCard(_pets[index]),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_pets.length > 1)
                      Positioned(
                        left: 0,
                        child: _petCarouselArrow(
                          icon: Icons.chevron_left,
                          tooltip: '上一隻毛孩',
                          onPressed: _currentPetPage == 0
                              ? null
                              : () => _petPageController.previousPage(
                                    duration: const Duration(milliseconds: 280),
                                    curve: Curves.easeOut,
                                  ),
                        ),
                      ),
                    if (_pets.length > 1)
                      Positioned(
                        right: 0,
                        child: _petCarouselArrow(
                          icon: Icons.chevron_right,
                          tooltip: '下一隻毛孩',
                          onPressed: _currentPetPage >= _pets.length - 1
                              ? null
                              : () => _petPageController.nextPage(
                                    duration: const Duration(milliseconds: 280),
                                    curve: Curves.easeOut,
                                  ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (_pets.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _pets.length,
                  (index) => AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: _currentPetPage == index ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _currentPetPage == index
                          ? const Color(0xFF8B503C)
                          : const Color(0xFF8B503C).withValues(alpha: 0.32),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPetDiaryPage(PetProfile pet) {
    final petEntries = _entries.asMap().entries
        .where((item) => item.value.petId == pet.id)
        .toList()
      ..sort((a, b) {
        final byDate = b.value.date.compareTo(a.value.date);
        return byDate != 0 ? byDate : b.key.compareTo(a.key);
      });

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          '${pet.name}的日記',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text('記錄這位毛孩的幸福時光和照片。'),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _showPetEditor(existing: pet),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('編輯毛孩資料'),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _addDiary(pet: pet),
          icon: const Icon(Icons.add_a_photo_outlined),
          label: const Text('新增照片日記'),
        ),
        const SizedBox(height: 18),
        if (petEntries.isEmpty)
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(Icons.photo_library_outlined, size: 44),
                  const SizedBox(height: 10),
                  Text('還沒有${pet.name}的日記'),
                  const SizedBox(height: 8),
                  const Text('按上方按鈕，新增第一篇照片日記。'),
                ],
              ),
            ),
          )
        else
          ...petEntries.map((item) => _diaryCard(item.key)),
      ],
    );
  }

  Widget _buildTimelinePage() {
    final query = _timelineQuery.trim().toLowerCase();
    final datedEntries = _entries.asMap().entries.where((item) {
      final entry = item.value;
      final date = _timelineDate;
      return (_timelinePet == null || entry.petId == _timelinePet) &&
          (_timelineCategory == null || entry.category == _timelineCategory) &&
          (_timelineHealth == null || entry.healthTags.any((tag) => tag.startsWith(_timelineHealth!))) &&
          (date == null || (entry.date.year == date.year && entry.date.month == date.month && entry.date.day == date.day)) &&
          (query.isEmpty || '${entry.title} ${entry.description} ${entry.category} ${entry.healthTags.join(' ')}'.toLowerCase().contains(query));
    }).toList()
      ..sort((a, b) {
        final byDate = b.value.date.compareTo(a.value.date);
        return byDate != 0 ? byDate : b.key.compareTo(a.key);
      });

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          '日記時間軸',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text('依日期回顧你和毛孩一起度過的時光。'),
        const SizedBox(height: 8),
        FilledButton.icon(
          icon: const Icon(Icons.medical_services_outlined),
          label: const Text('產生期間摘要'),
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => _VisitSummaryPage(
                pets: List.of(_pets),
                entries: List.of(_entries),
                initialPetId: _timelinePet,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        TextFormField(
          initialValue: _timelineQuery,
          decoration: const InputDecoration(
            labelText: '搜尋日記',
            prefixIcon: Icon(Icons.search),
            border: OutlineInputBorder(),
          ),
          onChanged: (value) {
            _timelineSearchTimer?.cancel();
            _timelineSearchTimer = Timer(const Duration(milliseconds: 300), () {
              if (mounted) setState(() => _timelineQuery = value);
            });
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _timelinePet ?? '',
          decoration: const InputDecoration(labelText: '毛孩'),
          items: [
            const DropdownMenuItem(value: '', child: Text('全部毛孩')),
            ..._pets.map((pet) => DropdownMenuItem(value: pet.id, child: Text(pet.name))),
          ],
          onChanged: (value) => setState(() => _timelinePet = value == '' ? null : value),
        ),
        DropdownButtonFormField<String>(
          value: _timelineCategory ?? '',
          decoration: const InputDecoration(labelText: '生活分類'),
          items: [
            const DropdownMenuItem(value: '', child: Text('全部分類')),
            ..._diaryCategories.map((category) => DropdownMenuItem(value: category, child: Text(category))),
          ],
          onChanged: (value) => setState(() => _timelineCategory = value == '' ? null : value),
        ),
        DropdownButtonFormField<String>(
          value: _timelineHealth ?? '',
          decoration: const InputDecoration(labelText: '健康觀察'),
          items: [
            const DropdownMenuItem(value: '', child: Text('全部狀況')),
            ...['精神', '食慾', '飲水', '排泄', '活動量', '情緒', '皮膚', '眼睛', '耳朵', '步態']
                .map((tag) => DropdownMenuItem(value: tag, child: Text(tag))),
          ],
          onChanged: (value) => setState(() => _timelineHealth = value == '' ? null : value),
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text(_timelineDate == null ? '選擇日期' : '${_timelineDate!.year}/${_timelineDate!.month}/${_timelineDate!.day}'),
          onPressed: () async {
            final date = await showDatePicker(
              context: context,
              initialDate: _timelineDate ?? DateTime.now(),
              firstDate: DateTime(1900),
              lastDate: DateTime.now().add(const Duration(days: 3650)),
            );
            if (date != null && mounted) setState(() => _timelineDate = date);
          },
        ),
        if (_timelineDate != null)
          TextButton(onPressed: () => setState(() => _timelineDate = null), child: const Text('清除日期')),
        const SizedBox(height: 12),
        if (datedEntries.isEmpty)
          _entries.isEmpty ? _emptyDiaryCard() : const Text('沒有符合條件的日記。')
        else
          for (var i = 0; i < datedEntries.length; i++) ...[
            if (i == 0 || !DateUtils.isSameDay(
              datedEntries[i - 1].value.date, datedEntries[i].value.date,
            ))
              _TimelineDateDivider(date: datedEntries[i].value.date),
            _diaryCard(datedEntries[i].key, showPetName: _timelinePet == null),
          ],
      ],
    );
  }

  Widget _buildCareTasksPage() {
    final sortedTasks = _careTasks.where((task) =>
        _carePetFilter == null || task.petId == _carePetFilter).toList()
      ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '照護待辦與提醒',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            IconButton.filledTonal(
              tooltip: '新增提醒',
              onPressed: _addCareTask,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        const Text('安排餵藥、梳毛、回診等照護事項。'),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _carePetFilter ?? '',
          decoration: const InputDecoration(labelText: '篩選毛孩'),
          items: [
            const DropdownMenuItem(value: '', child: Text('全部毛孩')),
            ..._pets.map((pet) => DropdownMenuItem(value: pet.id, child: Text(pet.name))),
          ],
          onChanged: (value) => setState(() => _carePetFilter = value == '' ? null : value),
        ),
        const SizedBox(height: 16),
        if (sortedTasks.isEmpty)
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(Icons.notifications_none, size: 42),
                  const SizedBox(height: 10),
                  const Text('目前沒有待辦提醒'),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _addCareTask,
                    icon: const Icon(Icons.add),
                    label: const Text('新增照護提醒'),
                  ),
                ],
              ),
            ),
          )
        else
          for (var i = 0; i < sortedTasks.length; i++) ...[
            if (i == 0 || _careDateGroup(sortedTasks[i - 1].dueAt) != _careDateGroup(sortedTasks[i].dueAt))
              _TimelineDateDivider(date: sortedTasks[i].dueAt,
                label: _careDateGroup(sortedTasks[i].dueAt) == 'upcoming' ? '即將到來' : null),
            Builder(builder: (context) {
            final task = sortedTasks[i];
            final isOverdue = !task.done && task.dueAt.isBefore(DateTime.now());
            final dateText =
                '${task.dueAt.year}/${task.dueAt.month}/${task.dueAt.day} ${_weekdayLabel(task.dueAt)} ${task.dueAt.hour.toString().padLeft(2, '0')}:${task.dueAt.minute.toString().padLeft(2, '0')}';
            return Card(
              color: Colors.white,
              child: ListTile(
                leading: Checkbox(
                  value: task.done,
                  onChanged: (value) => _toggleCareTask(task, value),
                ),
                title: Text(
                  task.title,
                  style: TextStyle(
                    decoration: task.done ? TextDecoration.lineThrough : null,
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('毛孩：${_pets.where((pet) => pet.id == task.petId).map((pet) => pet.name).firstOrNull ?? '未指定毛孩'}'),
                    Text(isOverdue ? '$dateText · 已逾期' : dateText,
                      style: TextStyle(color: isOverdue ? Theme.of(context).colorScheme.error : null)),
                    if (task.repeatUnit != 'none') Text(task.repeatLabel),
                  ],
                ),
                trailing: PopupMenuButton<String>(
                  tooltip: '待辦選項',
                  onSelected: (action) {
                    if (action == 'edit') _showCareTaskEditor(existing: task);
                    if (action == 'delete') _deleteCareTask(task);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('編輯')),
                    PopupMenuItem(value: 'delete', child: Text('刪除')),
                  ],
                ),
              ),
            );
            }),
          ],
      ],
    );
  }

  Widget _buildPoisonInfoPage() {
    const bySpecies = <String, List<(String, String, IconData)>>{
      '狗': [
        ('巧克力', '可影響心臟與神經系統，烘焙用巧克力及可可粉尤其需要注意。', Icons.no_food_outlined),
        ('葡萄／葡萄乾', '可能造成急性腎損傷，誤食後應立即聯絡獸醫。', Icons.grass_outlined),
        ('木糖醇', '無糖口香糖等可能含木糖醇，會造成低血糖等嚴重問題。', Icons.cookie_outlined),
        ('蘇鐵', '種子等部位有毒，可能造成嚴重肝損傷。', Icons.local_florist_outlined),
        ('清潔用品', '濃縮清潔劑可能刺激或灼傷口腔。收好產品並避免舔食。', Icons.cleaning_services_outlined),
        ('人用止痛藥', '布洛芬等人用藥可能傷害狗，僅依獸醫指示用藥。', Icons.medication_outlined),
      ],
      '貓': [
        ('百合', '真百合與萱草的花粉、葉片及花瓶水都可能造成腎損傷。', Icons.local_florist_outlined),
        ('乙醯胺酚', '常見人用止痛藥對貓可能致命，勿自行餵藥。', Icons.medication_outlined),
        ('犬用除蚤藥', '部分含百滅寧的犬用產品對貓非常危險。', Icons.cleaning_services_outlined),
        ('洋蔥／大蒜', '可能損傷紅血球；生熟及粉末都應避免。', Icons.no_food_outlined),
        ('清潔用品', '濃縮清潔劑可能造成刺激或灼傷，避免接觸與舔食。', Icons.cleaning_services_outlined),
        ('精油', '部分精油可能傷害貓，避免讓貓接觸或舔食。', Icons.cleaning_services_outlined),
      ],
      '兔子': [
        ('酪梨', '可能引起腸胃及心肺問題，避免餵食。', Icons.no_food_outlined),
        ('巧克力', '可能造成嚴重腸胃問題。', Icons.cookie_outlined),
        ('有毒植物', '鈴蘭等植物可能有毒；不明植物先隔離。', Icons.local_florist_outlined),
      ],
      '鳥類': [
        ('酪梨', '鳥類對酪梨毒性敏感，可能發生心肺問題。', Icons.no_food_outlined),
        ('巧克力／咖啡因', '可能傷害鳥類，避免餵食。', Icons.cookie_outlined),
        ('清潔用品', '清潔劑與揮發性產品可能危害鳥類，避免接觸與吸入。', Icons.cleaning_services_outlined),
      ],
      '天竺鼠': [
        ('酪梨', '可能造成中毒及心肺問題，避免餵食。', Icons.no_food_outlined),
        ('有毒盆栽', '天竺鼠可能啃咬植物，請隔離不明或有毒植物。', Icons.local_florist_outlined),
        ('藥品', '部分抗生素可能嚴重擾亂腸道，僅依獸醫指示用藥。', Icons.medication_outlined),
      ],
      '其他／爬蟲': [
        ('藥品與清潔劑', '避免接觸人用藥與清潔產品；爬蟲的風險須依物種向特殊寵物獸醫確認。', Icons.cleaning_services_outlined),
        ('不明植物與食物', '不同物種飲食需求差異很大，請先確認植物與食物適合該物種。', Icons.local_florist_outlined),
      ],
    };
    final hazards = bySpecies[_poisonSpecies]!;
    const categories = <String, IconData>{
      '植物類': Icons.local_florist_outlined,
      '食物類': Icons.no_food_outlined,
      '環境類': Icons.cleaning_services_outlined,
      '藥物類': Icons.medication_outlined,
    };
    const hazardCategories = <String, String>{
      '巧克力': '食物類',
      '葡萄／葡萄乾': '食物類',
      '木糖醇': '食物類',
      '蘇鐵': '植物類',
      '百合': '植物類',
      '乙醯胺酚': '藥物類',
      '犬用除蚤藥': '藥物類',
      '洋蔥／大蒜': '食物類',
      '酪梨': '食物類',
      '有毒植物': '植物類',
      '巧克力／咖啡因': '食物類',
      '清潔用品': '環境類',
      '精油': '環境類',
      '人用止痛藥': '藥物類',
      '有毒盆栽': '植物類',
      '藥品': '藥物類',
      '藥品與清潔劑': '藥物類',
      '不明植物與食物': '植物類',
    };
    String? categoryFor(String name) => hazardCategories[name];
    final query = _poisonQuery.trim().toLowerCase();
    final searchResults = hazards.where((hazard) =>
        hazard.$1.toLowerCase().contains(query) ||
        hazard.$2.toLowerCase().contains(query)).toList();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          '毒物資訊',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text('常見居家風險速查；實際危險程度依物種、種類與攝取量而異。'),
        const Text('目前依物種分類；同一物種的不同品種仍需依個體情況諮詢獸醫。'),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          value: _poisonSpecies,
          decoration: const InputDecoration(
            labelText: '選擇寵物種類',
            border: OutlineInputBorder(),
          ),
          items: bySpecies.keys.map((species) => DropdownMenuItem(
            value: species,
            child: Text(species),
          )).toList(),
          onChanged: (species) {
            if (species != null) {
              _poisonSearchTimer?.cancel();
              setState(() {
                _poisonSpecies = species;
                _poisonCategory = null;
                _poisonQuery = '';
              });
            }
          },
        ),
        if (_poisonCategory == null) ...[
          const SizedBox(height: 12),
          TextFormField(
            key: ValueKey('poison-search-$_poisonSpecies'),
            initialValue: _poisonQuery,
            decoration: const InputDecoration(
              labelText: '搜尋毒物',
              hintText: '例如：巧克力、百合',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (value) {
              _poisonSearchTimer?.cancel();
              _poisonSearchTimer = Timer(const Duration(milliseconds: 300), () {
                if (mounted) setState(() => _poisonQuery = value);
              });
            },
          ),
        ],
        const SizedBox(height: 16),
        Card(
          color: const Color(0xFFFFE8DC),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.warning_amber_rounded, color: Color(0xFF9B563E)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '若懷疑誤食，請立刻聯絡獸醫或動物急診，並保留物品包裝或植物照片。未經獸醫指示，不要自行催吐或餵偏方。',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_poisonCategory == null && query.isEmpty)
          ...categories.entries.map((category) => Card(
                color: Colors.white,
                child: ListTile(
                  leading: Icon(category.value, color: const Color(0xFF9B563E)),
                  title: Text(category.key),
                  subtitle: Text('${hazards.where((h) => categoryFor(h.$1) == category.key).length} 項資訊'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => setState(() => _poisonCategory = category.key),
                ),
              )),
        if (_poisonCategory != null) ...[
          TextButton.icon(
            onPressed: () => setState(() => _poisonCategory = null),
            icon: const Icon(Icons.arrow_back),
            label: const Text('返回分類'),
          ),
          Text('$_poisonSpecies · $_poisonCategory',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          if (!hazards.any((h) => categoryFor(h.$1) == _poisonCategory))
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('此分類目前沒有收錄資料。若有疑慮請諮詢獸醫。'),
            ),
        ],
        if (query.isNotEmpty && _poisonCategory == null) ...[
          Text('搜尋結果 ${searchResults.length} 項',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          if (searchResults.isEmpty) const Text('找不到符合的毒物，請換個關鍵字。'),
        ],
        if (_poisonCategory != null || query.isNotEmpty)
        ...( _poisonCategory == null
            ? searchResults
            : hazards.where((h) => categoryFor(h.$1) == _poisonCategory)).map(
          (hazard) => Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(hazard.$3, color: const Color(0xFF9B563E)),
              title: Text(hazard.$1, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('點選查看風險與處理提醒'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => _PoisonDetailPage(
                    species: _poisonSpecies,
                    category: categoryFor(hazard.$1) ?? '其他',
                    name: hazard.$1,
                    risk: hazard.$2,
                    icon: hazard.$3,
                  ),
                ),
              ),
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            '資料參考：美國 FDA「Potentially Dangerous Items for Your Pet」及 ASPCA 毒物控制中心。此頁不能取代獸醫診斷。',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ),
      ],
    );
  }

  Widget _buildPetProfilePage() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '毛孩',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            TextButton.icon(
              onPressed: _addPet,
              icon: const Icon(Icons.add),
              label: const Text('新增'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text('記錄每一位毛孩的基本資料和照片。'),
        const SizedBox(height: 18),
        if (_pets.isEmpty)
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
              child: Column(
                children: [
                  Icon(
                    Icons.pets_outlined,
                    size: 46,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '還沒有毛孩資料',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  const Text('新增毛孩後，這裡會顯示照片、名字、品種和年齡。'),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _addPet,
                    icon: const Icon(Icons.add),
                    label: const Text('新增毛孩'),
                  ),
                ],
              ),
            ),
          )
        else
          ..._pets.map(
            (pet) => _petCard(
              pet,
              onTap: () => setState(() => _activePetId = pet.id),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: _activePet == null
            ? null
            : IconButton(
                tooltip: '返回毛孩列表',
                onPressed: () => setState(() => _activePetId = null),
                icon: const Icon(Icons.arrow_back),
              ),
        title: Text(
          _activePet == null ? '寵物幸福日記' : '${_activePet!.name}的日記',
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_loadError!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _loadEntries,
                          icon: const Icon(Icons.refresh),
                          label: const Text('重新載入'),
                        ),
                      ],
                    ),
                  ),
                )
              : _activePet != null
                  ? _buildPetDiaryPage(_activePet!)
                  : switch (_selectedIndex) {
                      0 => _buildHomePage(),
                      1 => _buildTimelinePage(),
                      2 => _buildCareTasksPage(),
                      3 => _buildPoisonInfoPage(),
                      _ => _buildPetProfilePage(),
                    },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            _selectedIndex = index;
            _activePetId = null;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: '首頁',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: '時間軸',
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_outlined),
            selectedIcon: Icon(Icons.notifications),
            label: '照護提醒',
          ),
          NavigationDestination(
            icon: Icon(Icons.warning_amber_outlined),
            selectedIcon: Icon(Icons.warning_amber),
            label: '毒物資訊',
          ),
          NavigationDestination(
            icon: Icon(Icons.pets_outlined),
            selectedIcon: Icon(Icons.pets),
            label: '毛孩',
          ),
        ],
      ),
    );
  }
}

String _careDateGroup(DateTime date) {
  final today = DateUtils.dateOnly(DateTime.now());
  final day = DateUtils.dateOnly(date);
  final end = DateTime(today.year, today.month, today.day + 5);
  if (!day.isBefore(today) && day.isBefore(end)) return 'upcoming';
  return '${day.year}/${day.month}/${day.day}';
}

class _TimelineDateDivider extends StatelessWidget {
  const _TimelineDateDivider({required this.date, this.label});

  final DateTime date;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.outline;
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: Row(
        children: [
          Text(label ?? '${date.year}/${date.month}/${date.day} ${_weekdayLabel(date)}',
              style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          const SizedBox(width: 10),
          Expanded(child: SizedBox(height: 1, child: CustomPaint(
            painter: _DateDashPainter(color)))),
        ],
      ),
    );
  }
}

class _DateDashPainter extends CustomPainter {
  const _DateDashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color.withValues(alpha: 0.55)..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 10) {
      canvas.drawLine(Offset(x, 0), Offset((x + 5).clamp(0.0, size.width).toDouble(), 0), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DateDashPainter oldDelegate) => color != oldDelegate.color;
}

class _VisitSummaryPage extends StatefulWidget {
  const _VisitSummaryPage({
    required this.pets,
    required this.entries,
    this.initialPetId,
  });

  final List<PetProfile> pets;
  final List<DiaryEntry> entries;
  final String? initialPetId;

  @override
  State<_VisitSummaryPage> createState() => _VisitSummaryPageState();
}

class _VisitSummaryPageState extends State<_VisitSummaryPage> {
  late String? petId = widget.pets.any((pet) => pet.id == widget.initialPetId)
      ? widget.initialPetId
      : null;
  DateTimeRange range = DateTimeRange(
    start: DateTime.now().subtract(const Duration(days: 6)),
    end: DateTime.now(),
  );
  String? editedSummary;

  String formatDate(DateTime date) => '${date.year}/${date.month}/${date.day}';

  String get petName {
    for (final pet in widget.pets) {
      if (pet.id == petId) return pet.name;
    }
    return '未指定毛孩';
  }

  List<DiaryEntry> get records {
    final start = DateTime(range.start.year, range.start.month, range.start.day);
    final end = DateTime(range.end.year, range.end.month, range.end.day + 1);
    return widget.entries.where((entry) =>
        petId != null && entry.petId == petId &&
        !entry.date.isBefore(start) && entry.date.isBefore(end)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  String get summary {
    final lines = <String>[
      '就醫紀錄摘要',
      '毛孩：$petName',
      '期間：${formatDate(range.start)} 至 ${formatDate(range.end)}',
      '',
      for (final entry in records) ...[
        '${formatDate(entry.date)}　${entry.title}',
        '分類：${entry.category}',
        if (entry.description.isNotEmpty) '觀察描述：${entry.description}',
        if (entry.healthTags.isNotEmpty) '健康狀況：${entry.healthTags.join('、')}',
        '',
      ],
      '以上為飼主已記錄的觀察，供獸醫參考。',
    ];
    return lines.join('\n');
  }

  Future<void> chooseRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      initialDateRange: range,
    );
    if (picked != null && mounted) {
      setState(() {
        range = picked;
        editedSummary = null;
      });
    }
  }

  Future<void> editSummary() async {
    final controller = TextEditingController(text: editedSummary ?? summary);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('編輯期間摘要'),
        content: TextField(
          controller: controller,
          minLines: 6,
          maxLines: 14,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('套用修改'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result != null && result.isNotEmpty && mounted) {
      setState(() => editedSummary = result);
    }
  }

  Future<void> copySummary() async {
    await Clipboard.setData(ClipboardData(text: editedSummary ?? summary));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('期間摘要已複製。')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final matches = records;
    return Scaffold(
      appBar: AppBar(title: const Text('期間摘要')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('選擇毛孩與日期範圍，整理已記錄的日記與健康觀察。'),
          const SizedBox(height: 16),
          if (widget.pets.isNotEmpty)
          DropdownButtonFormField<String>(
            value: petId,
            decoration: const InputDecoration(
              labelText: '毛孩',
              border: OutlineInputBorder(),
            ),
            items: widget.pets.map((pet) => DropdownMenuItem(
              value: pet.id,
              child: Text(pet.name),
            )).toList(),
            onChanged: (value) => setState(() {
              petId = value;
              editedSummary = null;
            }),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: chooseRange,
            icon: const Icon(Icons.date_range),
            label: Text('${formatDate(range.start)} 至 ${formatDate(range.end)}'),
          ),
          const SizedBox(height: 20),
          Text('摘要預覽 · ${matches.length} 筆紀錄',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (widget.pets.isEmpty)
            const Text('請先新增毛孩資料。')
          else if (petId == null)
            const Text('請選擇要整理的毛孩。')
          else if (matches.isEmpty)
            const Text('此期間沒有該毛孩的日記，請調整日期範圍。')
          else ...[
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SelectableText(editedSummary ?? summary, style: const TextStyle(height: 1.5)),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: editSummary,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('編輯摘要'),
            ),
            FilledButton.icon(
              onPressed: copySummary,
              icon: const Icon(Icons.copy),
              label: const Text('複製摘要'),
            ),
          ],
          const SizedBox(height: 12),
          const Text('摘要整理所選期間的日記與健康觀察。',
              style: TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}

class _DiaryDraftButton extends StatelessWidget {
  const _DiaryDraftButton({required this.controller});

  final TextEditingController controller;

  String _organize(String input) {
    final parts = input.trim().split(RegExp(r'[\n。！？!?；;]+'))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    return parts.map((part) => '$part。').join('\n');
  }

  Future<void> _preview(BuildContext context) async {
    final original = controller.text.trim();
    if (original.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('請先輸入日記內容。')),
      );
      return;
    }
    final draft = TextEditingController(text: _organize(original));
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('確認整理草稿'),
        content: TextField(
          controller: draft,
          minLines: 4,
          maxLines: 8,
          decoration: const InputDecoration(
            labelText: '可直接修改草稿',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, draft.text.trim()),
            child: const Text('套用草稿'),
          ),
        ],
      ),
    );
    draft.dispose();
    if (result != null && context.mounted) {
      controller.text = result;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        onPressed: () => _preview(context),
        icon: const Icon(Icons.auto_fix_high_outlined),
        label: const Text('整理文字草稿'),
      ),
    );
  }
}

class _HealthTagPicker extends StatefulWidget {
  const _HealthTagPicker({required this.selected, required this.onChanged});

  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  @override
  State<_HealthTagPicker> createState() => _HealthTagPickerState();
}

class _HealthTagPickerState extends State<_HealthTagPicker> {
  static const conditions = <String, List<String>>{
    '精神': ['良好', '普通', '不佳', '嗜睡'],
    '食慾': ['良好', '普通', '減少', '不吃'],
    '飲水': ['正常', '增加', '減少', '不喝'],
    '排泄': ['正常', '軟便', '腹瀉', '便祕', '排尿異常'],
    '活動量': ['正常', '增加', '減少'],
    '情緒': ['愉快', '平靜', '焦躁', '退縮'],
    '皮膚': ['正常', '搔癢', '紅腫', '掉毛'],
    '眼睛': ['正常', '流淚', '分泌物增加'],
    '耳朵': ['正常', '搔抓', '異味'],
    '步態': ['正常', '跛行', '活動困難'],
  };

  String? currentValue(String condition) {
    for (final tag in widget.selected) {
      if (tag.startsWith('$condition：')) return tag.substring(condition.length + 1);
    }
    return null;
  }

  void selectCondition(String condition, String value) {
    final next = Set<String>.of(widget.selected)
      ..removeWhere((tag) => tag.startsWith('$condition：') || tag == condition);
    if (currentValue(condition) != value) next.add('$condition：$value');
    widget.onChanged(next);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('健康狀況紀錄', style: TextStyle(fontWeight: FontWeight.bold)),
        const Text('依今天的觀察選擇狀況，可略過未觀察的項目。',
            style: TextStyle(fontSize: 12)),
        for (final condition in conditions.entries) ...[
          const SizedBox(height: 10),
          Text(condition.key, style: const TextStyle(fontWeight: FontWeight.w600)),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: condition.value.map((value) => ChoiceChip(
              label: Text(value),
              selected: currentValue(condition.key) == value,
              onSelected: (_) => selectCondition(condition.key, value),
            )).toList(),
          ),
        ],
      ],
    );
  }
}

class _PoisonDetailPage extends StatelessWidget {
  const _PoisonDetailPage({
    required this.species,
    required this.category,
    required this.name,
    required this.risk,
    required this.icon,
  });

  final String species;
  final String category;
  final String name;
  final String risk;
  final IconData icon;

  String get prevention => switch (category) {
        '植物類' => '確認植物名稱，將植物與花瓶水放在寵物接觸不到的地方。',
        '食物類' => '將食物與零食收好，避免寵物翻找或誤食。',
        '環境類' => '依產品標示使用並妥善收納，避免寵物接觸或吸入。',
        '藥物類' => '將藥品收好，只依獸醫指示使用適合該寵物的藥品。',
        _ => '避免寵物再次接觸可疑物品。',
      };

  Widget section(String title, String body, IconData sectionIcon) {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(sectionIcon, color: const Color(0xFF9B563E)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(body, style: const TextStyle(height: 1.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('毒物詳細資訊')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(icon, size: 48, color: const Color(0xFF9B563E)),
          const SizedBox(height: 8),
          Text(name, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
          Text('$species · $category', style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 16),
          section('可能風險', risk, Icons.warning_amber_rounded),
          section('預防方式', prevention, Icons.shield_outlined),
          section(
            '疑似接觸時',
            '立即聯絡獸醫或動物急診。記下接觸時間、可能的量、寵物體重及症狀，並保留包裝或照片。未經獸醫指示請勿自行催吐或餵藥。',
            Icons.local_hospital_outlined,
          ),
          const SizedBox(height: 12),
          const Text('資料參考', style: TextStyle(fontWeight: FontWeight.bold)),
          const SelectableText(
            'FDA 寵物危險物品清單\nhttps://www.fda.gov/animal-veterinary/animal-health-literacy/potentially-dangerous-items-your-pet\n\nASPCA 疑似中毒處理建議\nhttps://www.aspca.org/news/what-do-if-your-pet-poisoned',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 8),
          const Text('此資訊供一般參考，實際風險由獸醫評估。', style: TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}

class _DiaryPhotoPicker extends StatefulWidget {
  const _DiaryPhotoPicker({
    required this.onChanged,
    this.initialBytes,
    this.centered = false,
  });

  final ValueChanged<Uint8List?> onChanged;
  final Uint8List? initialBytes;
  final bool centered;

  @override
  State<_DiaryPhotoPicker> createState() => _DiaryPhotoPickerState();
}

class _DiaryPhotoPickerState extends State<_DiaryPhotoPicker> {
  final ImagePicker _picker = ImagePicker();
  late Uint8List? _photoBytes = widget.initialBytes;
  String? _errorMessage;

  Future<void> _choosePhoto() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 70,
      );
      if (file == null) return;

      final bytes = await file.readAsBytes();
      if (bytes.length > 1024 * 1024) {
        if (mounted) {
          setState(() => _errorMessage = '照片檔案較大，請選擇 1 MB 以下的照片。');
        }
        return;
      }

      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
        _errorMessage = null;
      });
      widget.onChanged(bytes);
    } catch (error) {
      debugPrint('選擇日記照片失敗：$error');
      if (mounted) {
        setState(() => _errorMessage = '無法讀取照片，請換一張再試。');
      }
    }
  }

  void _removePhoto() {
    setState(() => _photoBytes = null);
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: widget.centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        if (_photoBytes != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              _photoBytes!,
              width: 220,
              height: 132,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                width: 220,
                height: 132,
                alignment: Alignment.center,
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: const Text('無法顯示這張照片'),
              ),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            children: [
              TextButton.icon(
                onPressed: _choosePhoto,
                icon: const Icon(Icons.change_circle_outlined),
                label: const Text('更換'),
              ),
              TextButton.icon(
                onPressed: _removePhoto,
                icon: const Icon(Icons.delete_outline),
                label: const Text('移除'),
              ),
            ],
          ),
        ] else
          OutlinedButton.icon(
            onPressed: _choosePhoto,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('從裝置選擇照片'),
          ),
        const Text(
          '照片需小於 1 MB，會保存在目前使用的裝置中。',
          style: TextStyle(fontSize: 12),
        ),
        if (_errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _errorMessage!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}
