import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

/// Lets the person choose photos with the picker of the phone, which needs no permission.
/// Returns copies, large enough for the screen and small enough for a backup.
Future<List<Uint8List>> pickPhotos() async => [
  for (final photo in await ImagePicker().pickMultiImage(
    maxWidth: 2048,
    maxHeight: 2048,
    imageQuality: 85,
  ))
    await photo.readAsBytes(),
];
