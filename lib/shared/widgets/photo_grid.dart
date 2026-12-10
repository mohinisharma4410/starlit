import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class PickedPhoto {
  const PickedPhoto(this.bytes, this.contentType);
  final Uint8List bytes;
  final String contentType;
}

/// Opens the gallery. Resized and compressed on-device before upload.
/// Returns null if the user cancels.
Future<PickedPhoto?> pickPhoto() async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 1440,
    maxHeight: 1440,
    imageQuality: 85,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  final isPng = file.name.toLowerCase().endsWith('.png');
  return PickedPhoto(bytes, isPng ? 'image/png' : 'image/jpeg');
}

/// Up to [max] photo slots; the first photo is the main one.
class PhotoGrid extends StatelessWidget {
  const PhotoGrid({
    super.key,
    required this.photos,
    required this.imageFor,
    required this.onAdd,
    required this.onRemove,
    this.busy = false,
    this.max = 6,
  });

  final List<String> photos;
  final ImageProvider Function(String url) imageFor;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;
  final bool busy;
  final int max;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.8,
      children: [
        for (var i = 0; i < max; i++)
          if (i < photos.length)
            _PhotoTile(
              image: imageFor(photos[i]),
              isMain: i == 0,
              onRemove: () => onRemove(photos[i]),
            )
          else
            Material(
              color: scheme.secondaryContainer.withValues(alpha: i == photos.length ? 1 : 0.45),
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: (busy || i != photos.length) ? null : onAdd,
                child: Center(
                  child: busy && i == photos.length
                      ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                      : Icon(Icons.add_a_photo_outlined, color: scheme.tertiary),
                ),
              ),
            ),
      ],
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.image, required this.isMain, required this.onRemove});
  final ImageProvider image;
  final bool isMain;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image(image: image, fit: BoxFit.cover),
          if (isMain)
            Positioned(
              left: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                child: const Text('Main', style: TextStyle(color: Colors.white, fontSize: 11)),
              ),
            ),
          Positioned(
            right: 4,
            top: 4,
            child: IconButton.filledTonal(
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              tooltip: 'Remove photo',
              onPressed: onRemove,
              icon: const Icon(Icons.close),
            ),
          ),
        ],
      ),
    );
  }
}
