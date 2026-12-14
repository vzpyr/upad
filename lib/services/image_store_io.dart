import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

const _fileName = 'backdrop.bin';
const _tempFileName = 'backdrop.bin.tmp';

Directory? _overrideDirectory;

void setImageStoreDirectoryForTest(Directory? directory) {
  _overrideDirectory = directory;
}

Future<File?> _backdropFile(String name) async {
  try {
    final dir = _overrideDirectory ?? await getApplicationSupportDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}${Platform.pathSeparator}$name');
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

Future<Uint8List?> loadBackgroundImage() async {
  try {
    final file = await _backdropFile(_fileName);
    if (file == null || !await file.exists()) {
      return null;
    }
    final bytes = await file.readAsBytes();
    return bytes.isEmpty ? null : bytes;
  } on FileSystemException {
    return null;
  }
}

Future<void> saveBackgroundImage(Uint8List? bytes) async {
  try {
    final target = await _backdropFile(_fileName);
    if (target == null) {
      return;
    }
    if (bytes == null || bytes.isEmpty) {
      if (await target.exists()) {
        await target.delete();
      }
      return;
    }
    final temp = await _backdropFile(_tempFileName);
    if (temp == null) {
      return;
    }
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(target.path);
  } on FileSystemException {
    return;
  }
}
