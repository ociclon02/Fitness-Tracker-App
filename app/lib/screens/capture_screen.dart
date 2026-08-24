import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/meal.dart';
import '../services/app_state.dart';
import '../theme.dart';

/// Photograph the food, say what it is, done.
///
/// The whole screen is built around being fast enough to use before eating, in front of
/// other people. Camera opens on arrival, the description is optional, and Save never
/// waits on the network.
class CaptureScreen extends StatefulWidget {
  final AppState state;
  const CaptureScreen({super.key, required this.state});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  final _picker = ImagePicker();
  final _description = TextEditingController();
  final List<String> _photos = [];

  late MealSlot _slot;
  DateTime _capturedAt = DateTime.now();
  bool _saving = false;
  bool _openedCamera = false;

  @override
  void initState() {
    super.initState();
    _slot = slotForTime(_capturedAt);
    // Open the camera straight away — he tapped "Add meal", not "Add meal, then choose
    // how". If he backs out of the camera the rest of the screen is still there.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_openedCamera) {
        _openedCamera = true;
        _addPhoto(ImageSource.camera);
      }
    });
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _addPhoto(ImageSource source) async {
    try {
      final shot = await _picker.pickImage(
        source: source,
        // The hub downscales to 1568px anyway; sending less over WiFi is faster and
        // the estimate is identical.
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 88,
      );
      if (shot == null) return;
      final kept = await widget.state.keepPhoto(File(shot.path));
      if (mounted) setState(() => _photos.add(kept));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not add photo: $e')),
        );
      }
    }
  }

  Future<void> _save() async {
    final text = _description.text.trim();
    if (_photos.isEmpty && text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add a photo or describe the meal')),
      );
      return;
    }

    setState(() => _saving = true);
    await widget.state.addMeal(
      photoPaths: _photos,
      description: text,
      slot: _slot,
      capturedAt: _capturedAt,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add meal')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _photoStrip(),
          const SizedBox(height: 20),
          const Text('What is it?',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          const Text(
            'Name the dish, list the ingredients, or give weights. '
            'A weight you have actually measured is used exactly as given.',
            style: TextStyle(fontSize: 12, color: AppTheme.textDim),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _description,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'chicken thighs about 200g with rice, fried in the pan',
            ),
          ),
          const SizedBox(height: 20),
          const Text('Meal',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SegmentedButton<MealSlot>(
            segments: const [
              ButtonSegment(value: MealSlot.breakfast, label: Text('Breakfast')),
              ButtonSegment(value: MealSlot.lunch, label: Text('Lunch')),
              ButtonSegment(value: MealSlot.dinner, label: Text('Dinner')),
              ButtonSegment(value: MealSlot.snack, label: Text('Snack')),
            ],
            selected: {_slot},
            onSelectionChanged: (s) => setState(() => _slot = s.first),
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12)),
            ),
          ),
          const SizedBox(height: 16),
          _timeRow(),
          const SizedBox(height: 28),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.check_rounded),
            label: Text(_saving ? 'Saving' : 'Save meal'),
          ),
          const SizedBox(height: 10),
          const Center(
            child: Text(
              'Saved on the phone immediately. The estimate arrives when\n'
              'the laptop next runs the pipeline.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: AppTheme.textDim),
            ),
          ),
        ],
      ),
    );
  }

  Widget _timeRow() => Row(
        children: [
          const Icon(Icons.schedule, size: 16, color: AppTheme.textDim),
          const SizedBox(width: 8),
          Text(
            '${_capturedAt.hour.toString().padLeft(2, '0')}:'
            '${_capturedAt.minute.toString().padLeft(2, '0')}',
            style: const TextStyle(fontSize: 13),
          ),
          const Spacer(),
          TextButton(
            onPressed: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: TimeOfDay.fromDateTime(_capturedAt),
              );
              if (picked != null) {
                setState(() {
                  _capturedAt = DateTime(
                    _capturedAt.year,
                    _capturedAt.month,
                    _capturedAt.day,
                    picked.hour,
                    picked.minute,
                  );
                  _slot = slotForTime(_capturedAt);
                });
              }
            },
            child: const Text('Change'),
          ),
        ],
      );

  Widget _photoStrip() => SizedBox(
        height: 116,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            ..._photos.asMap().entries.map((e) => Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          File(e.value),
                          width: 116,
                          height: 116,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: GestureDetector(
                          onTap: () => setState(() => _photos.removeAt(e.key)),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.close,
                                size: 14, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
            _addTile(
              icon: Icons.photo_camera_rounded,
              label: 'Camera',
              onTap: () => _addPhoto(ImageSource.camera),
            ),
            const SizedBox(width: 10),
            _addTile(
              icon: Icons.photo_library_outlined,
              label: 'Gallery',
              onTap: () => _addPhoto(ImageSource.gallery),
            ),
          ],
        ),
      );

  Widget _addTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          width: 116,
          height: 116,
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 26, color: AppTheme.textDim),
              const SizedBox(height: 6),
              Text(label,
                  style: const TextStyle(fontSize: 11.5, color: AppTheme.textDim)),
            ],
          ),
        ),
      );
}
