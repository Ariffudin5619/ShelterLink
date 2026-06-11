import 'dart:typed_data';

Uint8List? readFileBytesSync(String path) {
  // Web or non-IO platforms: cannot read local FS paths.
  return null;
}
