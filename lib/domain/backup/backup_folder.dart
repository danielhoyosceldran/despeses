import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef PickedFolder = ({String uri, String name});
typedef FolderFile = ({String id, String name});

/// A folder outside the app's own storage, picked by the user. Its files
/// survive an uninstall. Every method throws if the folder is not reachable
/// (deleted, permission revoked...).
abstract interface class BackupFolder {
  bool get isSupported;

  /// Opens the system folder picker; null if the user cancels.
  Future<PickedFolder?> pick();

  Future<List<FolderFile>> list(String folder);

  /// Copies [source] into the folder as [name]; returns the new file's id.
  Future<String> write(String folder, File source, String name);

  /// Copies the file [id] of the folder to [target].
  Future<void> read(String folder, String id, File target);

  Future<void> delete(String folder, String id);

  /// Gives up the access that [pick] obtained.
  Future<void> release(String folder);
}

/// Android's Storage Access Framework, see `BackupFolderChannel.kt`.
class AndroidBackupFolder implements BackupFolder {
  const AndroidBackupFolder();

  static const _channel = MethodChannel('com.dceldran.despeses/backup_folder');

  @override
  bool get isSupported => defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<PickedFolder?> pick() async {
    final picked = await _channel.invokeMapMethod<String, String>('pick');
    return picked == null ? null : (uri: picked['uri']!, name: picked['name']!);
  }

  @override
  Future<List<FolderFile>> list(String folder) async {
    final files = await _channel.invokeListMethod<Map<Object?, Object?>>('list', {'folder': folder});
    return [for (final f in files!) (id: f['id']! as String, name: f['name']! as String)];
  }

  @override
  Future<String> write(String folder, File source, String name) async =>
      (await _channel.invokeMethod<String>('write', {'folder': folder, 'source': source.path, 'name': name}))!;

  @override
  Future<void> read(String folder, String id, File target) =>
      _channel.invokeMethod('read', {'folder': folder, 'id': id, 'target': target.path});

  @override
  Future<void> delete(String folder, String id) => _channel.invokeMethod('delete', {'folder': folder, 'id': id});

  @override
  Future<void> release(String folder) => _channel.invokeMethod('release', {'folder': folder});
}
