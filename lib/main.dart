import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  });

  final String title;
  final String description;
  final DateTime date;
  final String? photoBase64;
  final String? petId;

  Map<String, dynamic> toJson() => {
        'title': title,
        'description': description,
        'date': date.toIso8601String(),
        'photoBase64': photoBase64,
        'petId': petId,
      };

  factory DiaryEntry.fromJson(Map<String, dynamic> json) {
    return DiaryEntry(
      title: json['title'] as String,
      description: json['description'] as String,
      date: DateTime.parse(json['date'] as String),
      photoBase64: json['photoBase64'] as String?,
      petId: json['petId'] as String?,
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

class _CareTask {
  _CareTask({required this.title, required this.dueAt, this.done = false});

  final String title;
  final DateTime dueAt;
  bool done;

  Map<String, dynamic> toJson() => {
        'title': title,
        'dueAt': dueAt.toIso8601String(),
        'done': done,
      };

  factory _CareTask.fromJson(Map<String, dynamic> json) => _CareTask(
        title: json['title'] as String,
        dueAt: DateTime.parse(json['dueAt'] as String),
        done: json['done'] as bool? ?? false,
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

  Future<void> _addCareTask() async {
    final titleController = TextEditingController();
    var dueAt = DateTime.now().add(const Duration(days: 1));
    final task = await showDialog<_CareTask>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('新增照護提醒'),
          content: Column(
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
                  '${dueAt.month}/${dueAt.day}  ${dueAt.hour.toString().padLeft(2, '0')}:${dueAt.minute.toString().padLeft(2, '0')}',
                ),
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
                  _CareTask(title: title, dueAt: dueAt),
                );
              },
              child: const Text('新增'),
            ),
          ],
        ),
      ),
    );
    titleController.dispose();
    if (task == null || !mounted) return;
    setState(() => _careTasks.add(task));
    await _saveCareTasks();
  }

  Future<void> _toggleCareTask(_CareTask task, bool? checked) async {
    setState(() => task.done = checked ?? false);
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

  Future<void> _addPet() async {
    final nameController = TextEditingController();
    final breedController = TextEditingController();
    final ageController = TextEditingController();
    Uint8List? photoBytes;

    final pet = await showDialog<PetProfile>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('新增毛孩'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '名字 *',
                hintText: '例如：小白',
              ),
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
              if (name.isEmpty) return;
              Navigator.pop(
                dialogContext,
                PetProfile(
                  id: DateTime.now().microsecondsSinceEpoch.toString(),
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
      ),
    );

    nameController.dispose();
    breedController.dispose();
    ageController.dispose();

    if (pet == null || !mounted) return;
    setState(() => _pets.add(pet));
    try {
      await _savePets();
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

    final entry = await showDialog<DiaryEntry>(
      context: context,
      builder: (dialogContext) {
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
              TextField(
                controller: descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: '日記內容',
                  hintText: '記下今天和毛孩的小故事',
                  alignLabelWithHint: true,
                ),
              ),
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
              const SizedBox(height: 16),
              _DiaryPhotoPicker(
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
                final title = titleController.text.trim();
                if (title.isEmpty) return;

                Navigator.pop(
                  dialogContext,
                  DiaryEntry(
                    title: title,
                    description: descriptionController.text.trim(),
                    date: DateTime.now(),
                    photoBase64:
                        photoBytes == null ? null : base64Encode(photoBytes!),
                    petId: selectedPetId,
                  ),
                );
              },
              child: const Text('儲存'),
            ),
          ],
        );
      },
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

    final updatedEntry = await showDialog<DiaryEntry>(
      context: context,
      builder: (dialogContext) {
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
              TextField(
                controller: descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: '日記內容',
                  hintText: '記下今天和毛孩的小故事',
                  alignLabelWithHint: true,
                ),
              ),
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
              const SizedBox(height: 16),
              _DiaryPhotoPicker(
                initialBytes: photoBytes,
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
                final title = titleController.text.trim();
                if (title.isEmpty) return;

                Navigator.pop(
                  dialogContext,
                  DiaryEntry(
                    title: title,
                    description: descriptionController.text.trim(),
                    date: entry.date,
                    photoBase64:
                        photoBytes == null ? null : base64Encode(photoBytes!),
                    petId: selectedPetId,
                  ),
                );
              },
              child: const Text('儲存'),
            ),
          ],
        );
      },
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
    try {
      return base64Decode(photoBase64);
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

  Widget _diaryCard(int index) {
    final entry = _entries[index];
    return Card(
      color: Colors.white,
      child: ListTile(
        leading: _entryLeading(entry),
        onTap: () => _editDiary(index),
        title: Text(entry.title),
        subtitle: Text(
          '${entry.date.month}/${entry.date.day}  ${entry.description}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: PopupMenuButton<String>(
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
      ..sort((a, b) => b.value.date.compareTo(a.value.date));

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          '${pet.name}的日記',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text('記錄這位毛孩的幸福時光和照片。'),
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
    final datedEntries = _entries.asMap().entries.toList()
      ..sort((a, b) => b.value.date.compareTo(a.value.date));

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          '日記時間軸',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text('依日期回顧你和毛孩一起度過的時光。'),
        const SizedBox(height: 18),
        if (datedEntries.isEmpty)
          _emptyDiaryCard()
        else
          ...datedEntries.map((item) => _diaryCard(item.key)),
      ],
    );
  }

  Widget _buildCareTasksPage() {
    final sortedTasks = [..._careTasks]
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
          ...sortedTasks.map((task) {
            final isOverdue = !task.done && task.dueAt.isBefore(DateTime.now());
            final dateText =
                '${task.dueAt.month}/${task.dueAt.day} ${task.dueAt.hour.toString().padLeft(2, '0')}:${task.dueAt.minute.toString().padLeft(2, '0')}';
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
                subtitle: Text(
                  isOverdue ? '$dateText · 已逾期' : dateText,
                  style: TextStyle(
                    color: isOverdue ? Theme.of(context).colorScheme.error : null,
                  ),
                ),
                trailing: IconButton(
                  tooltip: '刪除提醒',
                  onPressed: () => _deleteCareTask(task),
                  icon: const Icon(Icons.delete_outline),
                ),
              ),
            );
          }),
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
              setState(() {
                _poisonSpecies = species;
                _poisonCategory = null;
              });
            }
          },
        ),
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
        if (_poisonCategory == null)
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
        if (_poisonCategory != null)
        ...hazards.where((h) => categoryFor(h.$1) == _poisonCategory).map(
          (hazard) => Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(hazard.$3, color: const Color(0xFF9B563E)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(hazard.$1, style: const TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(hazard.$2),
                      ],
                    ),
                  ),
                ],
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
                  : IndexedStack(
                      index: _selectedIndex,
                      children: [
                        _buildHomePage(),
                        _buildTimelinePage(),
                        _buildCareTasksPage(),
                        _buildPoisonInfoPage(),
                        _buildPetProfilePage(),
                      ],
                    ),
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

class _DiaryPhotoPicker extends StatefulWidget {
  const _DiaryPhotoPicker({
    required this.onChanged,
    this.initialBytes,
  });

  final ValueChanged<Uint8List?> onChanged;
  final Uint8List? initialBytes;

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
      crossAxisAlignment: CrossAxisAlignment.start,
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
