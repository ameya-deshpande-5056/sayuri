import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// A picked cover image (structurally the same record the tag editor uses).
typedef OverrideArtwork = ({Uint8List bytes, String name});

/// Copies a picked cover into app storage and returns its path, so an album,
/// artist or playlist override survives the temporary file the picker hands
/// back (G37).
Future<String?> saveArtworkOverrideFile(
  OverrideArtwork picked,
  String stem,
) async {
  if (picked.bytes.isEmpty) return null;
  final support = await getApplicationSupportDirectory();
  final folder = Directory(p.join(support.path, 'overrides'));
  await folder.create(recursive: true);
  final dot = picked.name.lastIndexOf('.');
  final extension = dot >= 0 ? picked.name.substring(dot) : '.jpg';
  final file = File(p.join(folder.path, '$stem$extension'));
  await file.writeAsBytes(picked.bytes, flush: true);
  return file.path;
}
