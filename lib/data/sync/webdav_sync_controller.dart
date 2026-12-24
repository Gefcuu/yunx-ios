/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import '../auth/account_repository.dart';
import '../settings/app_settings.dart';
import 'webdav_sync_service.dart';

/// 负责在账号变化、应用回到前台时触发 WebDAV 自动同步。
class WebDavSyncController {
  WebDavSyncController({
    required this.repository,
    required this.settings,
    this.onSynced,
  });

  final AccountRepository repository;
  final AppSettings settings;
  final void Function()? onSynced;

  StreamSubscription<List<Account>>? _subscription;
  Timer? _debounce;
  bool _started = false;
  bool _syncing = false;
  bool _pending = false;

  static const _debounceDelay = Duration(seconds: 4);

  void start() {
    if (_started) return;
    _started = true;
    _subscription = repository.watchAll().listen(
      (_) => _schedule(),
      onError: (_) {},
    );
    _schedule();
  }

  void onForeground() {
    _schedule(immediate: true);
  }

  void _schedule({bool immediate = false}) {
    if (!_started) return;
    if (!settings.loaded || !settings.webdavSyncEnabled) return;
    if (settings.webdavUrl.trim().isEmpty) return;
    if (_syncing) {
      _pending = true;
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(immediate ? Duration.zero : _debounceDelay, () {
      unawaited(_run());
    });
  }

  Future<void> _run() async {
    if (_syncing) {
      _pending = true;
      return;
    }
    if (!settings.webdavSyncEnabled) return;
    _syncing = true;
    try {
      await WebDavSyncService(
        repository: repository,
        settings: settings,
      ).syncNow();
      onSynced?.call();
    } catch (_) {
      // 错误会写入 AppSettings，WebDAV 设置页和下次同步会看到。
    } finally {
      _syncing = false;
      if (_pending) {
        _pending = false;
        _schedule();
      }
    }
  }

  void dispose() {
    _started = false;
    _debounce?.cancel();
    _subscription?.cancel();
    _subscription = null;
  }
}
