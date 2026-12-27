<p align="center">
  <img src="assets/icon.png" width="108" height="108" alt="Lexis App Icon">
</p>

<h1 align="center">Lexis</h1>

<p align="center">
  极简纯黑白灰风格的 macOS 原生个人词典与单词笔记本。
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-111111?style=flat-square" alt="macOS 14+">
  <img src="https://img.shields.io/badge/swift-6.0-333333?style=flat-square" alt="Swift 6.0">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-555555?style=flat-square" alt="MIT License"></a>
</p>

<p align="center">
  <a href="README.md">English</a> · 简体中文
</p>

<p align="center">
  <img src="assets/screenshot.png" width="880" alt="Lexis Screenshot">
</p>

## 简介

**Lexis** 是一款专为积累个人词汇、词源与例句笔记而设计的 macOS 原生应用。延续了系统自带「词典」的双栏阅读体验，采用纯粹的黑白灰无干扰界面，让你专注于词语与笔记本身。

## 特性

- **黑白灰毛玻璃视觉** — 默认采用半透明毛玻璃黑白灰无干扰界面，支持一键切换实色模式（`⇧⌘T`）。
- **无跳动阅读与编辑** — 阅读态与编辑态共享一致的字号与排版结构（`⌘E`），切换自然且自动保存。
- **简化的 Markdown 语法** — 支持一级/二级标题（`#`、`##`）、`**粗体**`、`*斜体*`、`++下划线++`（或 `<u>`）、有序/无序列表及 `[链接](url)`，其余字符均按纯文本原样保留。
- **即时检索排序** — 按精确匹配、前缀匹配与包含匹配实时过滤词条（`⌘F`）。
- **全键盘操作流** — 支持快捷弹窗新建词条（`⌘N`）、浏览历史回退/前进（`⌘[` / `⌘]`）与字号无级缩放（`⌘+` / `⌘-`）。
- **原生本地存储** — 基于 SwiftUI 与 SwiftData 构建，零第三方依赖、完全离线运行；内置 **Graphite**（石墨黑）与 **Porcelain**（白瓷）两款应用图标（`⌘,`）。

## 快捷键

| 功能 | 快捷键 |
| :--- | :--- |
| 新建单词 | `⌘N` |
| 切换编辑 / 完成 | `⌘E` |
| 搜索词条 | `⌘F` |
| 浏览历史后退 / 前进 | `⌘[` / `⌘]` |
| 上一个 / 下一个词条 | `↑` / `↓` |
| 放大 / 缩小正文字号 | `⌘+` / `⌘-` |
| 切换半透明毛玻璃窗口 | `⇧⌘T` |
| 打开设置（切换图标） | `⌘,` |

## 安装与构建

### 下载安装

前往 [Releases](https://github.com/Chordrain/Lexis/releases) 页面下载最新版本，将 **Lexis.app** 拖入 `/Applications`（应用程序）即可使用。

### 源码构建

需要 **macOS 14.0 (Sonoma)** 及以上系统与 **Xcode 16.0** 及以上版本。

```bash
git clone https://github.com/Chordrain/Lexis.git
cd Lexis
open MyDictionary.xcodeproj
```

或使用命令行直接构建：

```bash
xcodebuild -project MyDictionary.xcodeproj -scheme MyDictionary -configuration Release build
```

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
