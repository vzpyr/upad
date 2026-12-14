import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

const _dbName = 'upad_storage';
const _storeName = 'backdrop';
const _recordKey = 'image';

Future<web.IDBDatabase?> _openDb() async {
  final factory = web.window.indexedDB;
  final completer = Completer<web.IDBDatabase?>();
  final request = factory.open(_dbName, 1);

  request.onupgradeneeded = (web.Event _) {
    final db = request.result as web.IDBDatabase;
    if (!db.objectStoreNames.contains(_storeName)) {
      db.createObjectStore(_storeName);
    }
  }.toJS;

  request.onsuccess = (web.Event _) {
    completer.complete(request.result as web.IDBDatabase);
  }.toJS;

  request.onerror = (web.Event _) {
    completer.complete(null);
  }.toJS;

  return completer.future;
}

Future<Uint8List?> loadBackgroundImage() async {
  final db = await _openDb();
  if (db == null) {
    return null;
  }
  try {
    final tx = db.transaction(_storeName.toJS, 'readonly');
    final store = tx.objectStore(_storeName);
    final req = store.get(_recordKey.toJS);
    final completer = Completer<Uint8List?>();
    req.onsuccess = (web.Event _) {
      final result = req.result;
      if (result.isA<JSString>()) {
        try {
          completer.complete(base64Decode((result as JSString).toDart));
        } catch (_) {
          completer.complete(null);
        }
      } else {
        completer.complete(null);
      }
    }.toJS;
    req.onerror = (web.Event _) {
      completer.complete(null);
    }.toJS;
    return await completer.future;
  } finally {
    db.close();
  }
}

Future<void> saveBackgroundImage(Uint8List? bytes) async {
  final db = await _openDb();
  if (db == null) {
    return;
  }
  try {
    final tx = db.transaction(_storeName.toJS, 'readwrite');
    final store = tx.objectStore(_storeName);
    final req = bytes == null || bytes.isEmpty
        ? store.delete(_recordKey.toJS)
        : store.put(base64Encode(bytes).toJS, _recordKey.toJS);
    final completer = Completer<void>();
    req.onsuccess = (web.Event _) {
      completer.complete();
    }.toJS;
    req.onerror = (web.Event _) {
      completer.complete();
    }.toJS;
    await completer.future;
  } finally {
    db.close();
  }
}
