/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'developer_models.dart';

/// 接口不可用时展示的内置开发者列表。
///
/// 最后同步：2026-12-07，来源：
/// http://yunx.cyqawa.os.kg/api/v1/developers
/// 接口恢复后仍以在线数据为准；这里只在首次请求失败且没有任何缓存时兜底。
const List<Developer> developerFallback = [
  Developer(
    id: 'dev_gaobai_ios',
    name: '告白',
    bio: '云析 iOS 端开发者与维护者（GitHub: cfbrgb）',
    avatarUrl: 'https://avatars.githubusercontent.com/u/97783266?v=4',
    qrImage: 'asset:assets/support/like_qr.jpg',
    sortOrder: 0,
  ),
];
