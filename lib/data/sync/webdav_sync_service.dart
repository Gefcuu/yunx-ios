/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import '../auth/account_repository.dart';
import '../backup/auth_backup_crypto.dart';
import '../backup/auth_backup_exception.dart';
import '../backup/auth_backup_service.dart';
import '../settings/app_settings.dart';

class WebDavSyncException implements Exception {
  const WebDavSyncException(this.message);

  final String message;

  @override
  String toString() => message;
}

class WebDavSyncResult {
  const WebDavSyncResult({required this.imported, required this.uploaded});

  final int imported;
  final bool uploaded;
}

/// 通过 WebDAV 同步认证备份。
///
/// 上传的内容始终是 [AuthBackupService] 产出的 `.yunx` 密文，WebDAV
/// 服务器只能看到密文。同步时先读取远程备份，按账号 `updatedAt` 合并，
/// 再把合并后的本地快照上传。
class WebDavSyncService {
  WebDavSyncService({
    required this.repository,
    required this.settings,
    AuthBackupService? backup,
  }) : _backup = backup ?? AuthBackupService(repository);

  final AccountRepository repository;
  final AppSettings settings;
  final AuthBackupService _backup;

  static const remoteFileName = 'yunx-auth-backup.yunx';

  static Future<void> _queue = Future<void>.value();

  Future<WebDavSyncResult> syncNow() {
    final completer = Completer<WebDavSyncResult>();
    final previous = _queue;
    _queue = () async {
      try {
        await previous;
      } catch (_) {
        // 前一次同步的失败不应阻塞后续任务。
      }
      try {
        completer.complete(await _syncNow());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    }();
    return completer.future;
  }

  Future<WebDavSyncResult> _syncNow() async {
    try {
      final url = settings.webdavUrl.trim();
      if (url.isEmpty) {
        throw const WebDavSyncException('还没有填写 WebDAV 地址');
      }
      final baseUri = _normalizeBaseUri(url);
      final webdavPassword = settings.webdavPassword;
      final syncPassword = settings.webdavSyncPassword;
      if (syncPassword.length < 8) {
        throw const WebDavSyncException('还没有设置同步密码（至少 8 位）');
      }

      final localBefore = await _backup.buildJson(loggedInOnly: false);
      final remote = await _download(
        baseUri,
        settings.webdavUsername,
        webdavPassword,
      );

      var imported = 0;
      if (remote != null && remote.trim().isNotEmpty) {
        final remotePlain = await _decryptRemote(remote, syncPassword);
        final toImport = _selectNewerRemoteAccounts(remotePlain, localBefore);
        if (toImport != null) {
          imported = await _backup.restore(content: toImport);
        }
      }

      final mergedJson = await _backup.buildJson(loggedInOnly: false);
      final encrypted = await const AuthBackupCrypto().encrypt(
        password: syncPassword,
        plainText: mergedJson,
      );
      await _upload(
        baseUri,
        settings.webdavUsername,
        webdavPassword,
        encrypted,
      );

      await settings.setWebDavLastSyncAt(
        DateTime.now().millisecondsSinceEpoch,
      );
      await settings.setWebDavLastError('');
      return WebDavSyncResult(imported: imported, uploaded: true);
    } catch (error) {
      await settings.setWebDavLastError(_errorMessage(error));
      rethrow;
    }
  }

  Future<String> _decryptRemote(String content, String password) async {
    final text = content.trim();
    if (!AuthBackupService.isEncrypted(text)) {
      throw const WebDavSyncException('远程备份未加密，已拒绝导入');
    }
    try {
      return await const AuthBackupCrypto().decrypt(
        password: password,
        base64Text: text,
      );
    } on AuthBackupException catch (error) {
      throw WebDavSyncException('远程备份解密失败：${error.message}');
    }
  }

  /// 返回只包含“远程比本地新或本地没有”的账号的备份 JSON；没有需要合并的
  /// 账号时返回 null。这样既不会在每次同步时重复写入同一批账号，也不会用
  /// 旧远程数据覆盖本地刚更新的登录态。
  String? _selectNewerRemoteAccounts(String remoteJson, String localJson) {
    final remoteAccounts = _accounts(remoteJson);
    final localAccounts = _accounts(localJson);
    if (remoteAccounts == null || localAccounts == null) {
      throw const WebDavSyncException('远程备份格式无效');
    }

    final localById = <String, Map<String, dynamic>>{};
    for (final account in localAccounts) {
      final id = '${account['id'] ?? ''}';
      if (id.isNotEmpty) localById[id] = account;
    }

    final selected = <Map<String, dynamic>>[];
    for (final remoteAccount in remoteAccounts) {
      final id = '${remoteAccount['id'] ?? ''}';
      final localAccount = localById[id];
      if (localAccount == null) {
        selected.add(remoteAccount);
        continue;
      }
      if (_canonicalAccount(remoteAccount) ==
          _canonicalAccount(localAccount)) {
        continue;
      }
      if (_updatedAt(remoteAccount) >= _updatedAt(localAccount)) {
        selected.add(remoteAccount);
      }
    }

    if (selected.isEmpty) return null;
    final decoded = jsonDecode(remoteJson);
    if (decoded is! Map) {
      throw const WebDavSyncException('远程备份格式无效');
    }
    final result = Map<String, dynamic>.from(decoded);
    result['accounts'] = selected;
    return jsonEncode(result);
  }

  static List<Map<String, dynamic>>? _accounts(String json) {
    try {
      final decoded = jsonDecode(json);
      if (decoded is! Map) return null;
      final list = decoded['accounts'];
      if (list is! List) return null;
      return list
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } catch (_) {
      return null;
    }
  }

  static String _canonicalAccount(Map<String, dynamic> account) {
    final sorted = SplayTreeMap<String, dynamic>();
    account.forEach((key, value) {
      if (key == 'updatedAt') return;
      sorted[key] = value;
    });
    return jsonEncode(sorted);
  }

  static int _updatedAt(Map<String, dynamic> account) {
    final value = account['updatedAt'];
    return value is num ? value.toInt() : 0;
  }

  Uri _normalizeBaseUri(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const WebDavSyncException(
        'WebDAV 地址必须是有效的 https:// 地址',
      );
    }
    var path = uri.path;
    if (!path.endsWith('/')) path = '$path/';
    return uri.replace(path: path, query: '', fragment: '');
  }

  Uri _remoteUri(Uri base) => base.resolve(remoteFileName);

  void _setAuthorization(
    HttpClientRequest request,
    String username,
    String password,
  ) {
    if (username.isEmpty && password.isEmpty) return;
    final token = base64Encode(utf8.encode('$username:$password'));
    request.headers.set(HttpHeaders.authorizationHeader, 'Basic $token');
  }

  HttpClient _newClient() {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 20);
    client.idleTimeout = const Duration(seconds: 5);
    return client;
  }

  Future<String?> _download(
    Uri base,
    String username,
    String password,
  ) async {
    final client = _newClient();
    try {
      final request = await client
          .getUrl(_remoteUri(base))
          .timeout(const Duration(seconds: 30));
      _setAuthorization(request, username, password);
      final response = await request
          .close()
          .timeout(const Duration(seconds: 30));
      final body = await utf8
          .decodeStream(response)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == HttpStatus.notFound) return null;
      if (response.statusCode != HttpStatus.ok) {
        throw WebDavSyncException(
          _httpError(response.statusCode, response.reasonPhrase),
        );
      }
      return body;
    } on WebDavSyncException {
      rethrow;
    } on SocketException catch (error) {
      throw WebDavSyncException('连接 WebDAV 失败：${error.message}');
    } on HandshakeException catch (error) {
      throw WebDavSyncException('TLS 握手失败：${error.message}');
    } on TimeoutException {
      throw const WebDavSyncException('连接 WebDAV 超时');
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _upload(
    Uri base,
    String username,
    String password,
    String content,
  ) async {
    final client = _newClient();
    try {
      final bytes = utf8.encode(content);
      final request = await client
          .openUrl('PUT', _remoteUri(base))
          .timeout(const Duration(seconds: 30));
      _setAuthorization(request, username, password);
      request.headers.contentType = ContentType(
        'application',
        'octet-stream',
      );
      request.contentLength = bytes.length;
      request.add(bytes);
      final response = await request
          .close()
          .timeout(const Duration(seconds: 30));
      await response.drain<void>().timeout(const Duration(seconds: 30));
      if (response.statusCode != HttpStatus.ok &&
          response.statusCode != HttpStatus.created &&
          response.statusCode != HttpStatus.noContent) {
        throw WebDavSyncException(
          _httpError(response.statusCode, response.reasonPhrase),
        );
      }
    } on WebDavSyncException {
      rethrow;
    } on SocketException catch (error) {
      throw WebDavSyncException('上传到 WebDAV 失败：${error.message}');
    } on HandshakeException catch (error) {
      throw WebDavSyncException('TLS 握手失败：${error.message}');
    } on TimeoutException {
      throw const WebDavSyncException('上传到 WebDAV 超时');
    } finally {
      client.close(force: true);
    }
  }

  String _httpError(int statusCode, String? reason) {
    if (statusCode == HttpStatus.unauthorized ||
        statusCode == HttpStatus.forbidden) {
      return 'WebDAV 认证失败（$statusCode）';
    }
    if (statusCode == HttpStatus.notFound) {
      return 'WebDAV 路径不存在';
    }
    final suffix = (reason == null || reason.isEmpty) ? '' : ' $reason';
    return 'WebDAV 服务器返回 $statusCode$suffix';
  }

  String _errorMessage(Object error) {
    if (error is WebDavSyncException) return error.message;
    if (error is AuthBackupException) return error.message;
    return error.toString();
  }
}
