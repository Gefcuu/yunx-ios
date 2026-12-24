/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../data/auth/account_repository.dart';
import '../../data/settings/app_settings.dart';
import '../../data/sync/webdav_sync_service.dart';
import '../../ui/section_label.dart';

class WebDavSyncPage extends StatefulWidget {
  const WebDavSyncPage({
    super.key,
    required this.repository,
    required this.settings,
    this.onSynced,
    this.onClose,
  });

  final AccountRepository repository;
  final AppSettings settings;
  final VoidCallback? onSynced;
  final VoidCallback? onClose;

  @override
  State<WebDavSyncPage> createState() => _WebDavSyncPageState();
}

class _WebDavSyncPageState extends State<WebDavSyncPage> {
  final _urlController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _syncPasswordController = TextEditingController();

  bool _autoSync = false;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _urlController.text = widget.settings.webdavUrl;
    _usernameController.text = widget.settings.webdavUsername;
    _passwordController.text = widget.settings.webdavPassword;
    _syncPasswordController.text = widget.settings.webdavSyncPassword;
    _autoSync = widget.settings.webdavSyncEnabled;
  }

  @override
  void dispose() {
    _urlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _syncPasswordController.dispose();
    super.dispose();
  }

  String _normalizeUrl(String raw) {
    final uri = Uri.parse(raw.trim());
    var path = uri.path;
    if (!path.endsWith('/')) path = '$path/';
    return uri.replace(path: path, query: '', fragment: '').toString();
  }

  Future<void> _saveAndSync() async {
    final rawUrl = _urlController.text.trim();
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      setState(() => _message = 'WebDAV 地址需要是有效的 https:// 地址');
      return;
    }
    final syncPassword = _syncPasswordController.text;
    if (syncPassword.length < 8) {
      setState(() => _message = '同步密码至少需要 8 位');
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.settings.setWebDavUrl(_normalizeUrl(rawUrl));
      await widget.settings.setWebDavUsername(_usernameController.text);
      await widget.settings.setWebDavPassword(_passwordController.text);
      await widget.settings.setWebDavSyncPassword(syncPassword);
      await widget.settings.setWebDavSyncEnabled(_autoSync);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = '配置已保存，开始同步…';
      });
      await _syncNow();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = '保存失败：$error';
      });
    }
  }

  Future<void> _syncNow() async {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await WebDavSyncService(
        repository: widget.repository,
        settings: widget.settings,
      ).syncNow();
      if (!mounted) return;
      widget.onSynced?.call();
      setState(() {
        _busy = false;
        _message = result.imported > 0
            ? '同步完成：从远程恢复 ${result.imported} 个账号，并上传当前账号'
            : '同步完成';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = '同步失败：${_errorMessage(error)}';
      });
    }
  }

  String _errorMessage(Object error) {
    if (error is WebDavSyncException) return error.message;
    return error.toString();
  }

  String _formatTime(int millisecondsSinceEpoch) {
    final time = DateTime.fromMillisecondsSinceEpoch(millisecondsSinceEpoch);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final editable = !_busy;
    return Scaffold(
      appBar: AppBar(
        title: const Text('WebDAV 同步'),
        leading: BackButton(
          onPressed: widget.onClose ?? () => Navigator.maybePop(context),
        ),
      ),
      body: AnimatedBuilder(
        animation: settings,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const Text(
              '用 WebDAV 在两台设备间同步全部网盘/视频平台凭证。上传到云端的只有用同步密码加密后的认证备份，WebDAV 服务器看不到明文。',
            ),
            const SectionLabel('WebDAV 服务器'),
            TextField(
              controller: _urlController,
              enabled: editable,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: '目录地址',
                hintText: 'https://dav.example.com/dav/YunX/',
                helperText: '必须是已存在的 https WebDAV 目录，末尾保留 /',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _usernameController,
              enabled: editable,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'WebDAV 用户名',
                hintText: '没有账号可留空',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordController,
              enabled: editable,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'WebDAV 密码',
                hintText: '坚果云等网盘可使用应用密码',
              ),
            ),
            const SectionLabel('认证备份加密'),
            TextField(
              controller: _syncPasswordController,
              enabled: editable,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: '同步密码',
                hintText: '至少 8 位；两台设备必须相同',
                helperText: '忘记同步密码将无法解密远程备份，也无法找回',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('自动同步'),
              subtitle: const Text('应用启动、回到前台和账号变化后自动拉取并上传'),
              value: _autoSync,
              onChanged: _busy ? null : (value) => setState(() => _autoSync = value),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: editable ? _saveAndSync : null,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync),
              label: Text(_busy ? '同步中…' : '保存并立即同步'),
            ),
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(
                _message!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (settings.webdavLastSyncAt > 0) ...[
              const SizedBox(height: 12),
              Text(
                '上次同步：${_formatTime(settings.webdavLastSyncAt)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (settings.webdavLastError.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '上次失败：${settings.webdavLastError}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Text(
              '两台设备填写同一个 WebDAV 目录和同一个同步密码即可。账号按修改时间合并；在某一台设备删除账号不会自动删除另一台设备上的账号。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
