/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'announcement_models.dart';

const String _authorName = '告白';
const String _authorAvatar = 'https://avatars.githubusercontent.com/u/97783266?v=4';
const String _publishDate = '2026-12-18T00:00:00+08:00';

const AnnouncementPublisher _publisher = AnnouncementPublisher(
  name: _authorName,
  avatarUrl: _authorAvatar,
);

/// iOS 版内置公告列表（2026-12-18）。
const List<Announcement> localAnnouncements = [
  Announcement(
    id: 'ios_support_qr_20261218',
    title: '赞赏码（有效）',
    summary: '以下赞赏码可正常使用，您的支持是持续维护与更新的动力',
    content: '''
以下赞赏码可正常使用

**您的支持，是持续维护与更新的动力**

感谢大家的支持！点击下方图片可放大查看，也可以在「设置 → 支持开发者」中一键保存到相册。
''',
    coverImage: 'asset:assets/support/like_qr.jpg',
    images: ['asset:assets/support/like_qr.jpg'],
    publishAt: _publishDate,
    author: _authorName,
    viewCount: 1,
    publisher: _publisher,
    isPinned: true,
    pinnedAt: _publishDate,
    pinExpireAt: null,
    sortOrder: 0,
    createdAt: _publishDate,
    updatedAt: _publishDate,
  ),
  Announcement(
    id: 'ios_official_pinned_20261218',
    title: '【必看】YunX iOS 版官方置顶公告',
    summary: 'YunX iOS 版完全免费、开源，无广告、不采集隐私数据。',
    content: '''
## 置顶公告

**YunX iOS 版是一款完全免费、开源的软件。**

- 不收费、无广告、不采集隐私数据
- 开源仓库：[github.com/cfbrgb/yunx-ios](https://github.com/cfbrgb/yunx-ios)
- 下载的文件默认保存在系统 **「文件」App → 我的 iPhone → 云析 → Downloads**
- 受 iOS 系统后台策略限制，下载大文件时建议保持应用在前台运行

> 本项目基于 GNU AGPL-3.0 协议开源，iOS 版由 告白 基于上游开源工程移植维护。
''',
    coverImage: null,
    images: [],
    publishAt: _publishDate,
    author: _authorName,
    viewCount: 1,
    publisher: _publisher,
    isPinned: true,
    pinnedAt: _publishDate,
    pinExpireAt: null,
    sortOrder: 1,
    createdAt: _publishDate,
    updatedAt: _publishDate,
  ),
];
