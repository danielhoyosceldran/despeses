import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Whether the Analytics section button sits on the left. The user moves it by
/// dragging it across; remembered between launches in a small file, as it is a
/// matter of this phone and not part of the data.
class SectionFabOnLeft extends Notifier<bool> {
  bool _moved = false;

  Future<File> _file() async => File(p.join((await getApplicationDocumentsDirectory()).path, 'layout.json'));

  @override
  bool build() {
    _load();
    return false;
  }

  Future<void> _load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return;
      final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      if (!_moved) state = saved['sectionFabOnLeft'] == true;
    } catch (e) {
      developer.log('side not loaded', name: 'SectionFab', error: e);
    }
  }

  Future<void> set(bool onLeft) async {
    _moved = true;
    state = onLeft;
    try {
      await (await _file()).writeAsString(jsonEncode({'sectionFabOnLeft': onLeft}), flush: true);
    } catch (e) {
      developer.log('side not saved', name: 'SectionFab', error: e);
    }
  }
}

final sectionFabOnLeftProvider = NotifierProvider<SectionFabOnLeft, bool>(SectionFabOnLeft.new);
