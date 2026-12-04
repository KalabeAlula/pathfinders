import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'thread_file_store.dart';

ThreadFileStore createThreadFileStore(
  SharedPreferences preferences, {
  required String namespace,
  required String id,
}) => _IoThreadFileStore(namespace: namespace, id: id);

Future<void> clearAllThreadFiles(SharedPreferences preferences) async {
  try {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}thread_cache');
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  } on Object {
    // Ignore cleanup errors on shutdown/sign-out.
  }
}

class _IoThreadFileStore implements ThreadFileStore {
  _IoThreadFileStore({required this.namespace, required this.id});

  final String namespace;
  final String id;

  Future<File> _file() async {
    final base = await getApplicationSupportDirectory();
    final safeId = id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final dir = Directory('${base.path}${Platform.pathSeparator}thread_cache');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}${Platform.pathSeparator}${namespace}_$safeId.json');
  }

  @override
  Future<String?> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      return await file.readAsString();
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String content) async {
    try {
      final file = await _file();
      await file.writeAsString(content, flush: false);
    } on Object {
      // Caching is best-effort; never crash on disk write failure.
    }
  }

  @override
  Future<void> clear() async {
    try {
      final file = await _file();
      if (await file.exists()) {
        await file.delete();
      }
    } on Object {
      // Ignore cleanup errors.
    }
  }
}
