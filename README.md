# 阅读听书 App

一款 Android 阅读听书应用，支持导入本地书籍、文字转语音朗读，并实现朗读时文字同步高亮。仅本地，无服务器

## 功能特性

- 支持 **TXT / EPUB** 格式书籍导入
- **文字转语音（TTS）** 朗读，支持在线（讯飞）和离线引擎
- 朗读时**逐句高亮**，眼耳同步
- 书架管理，支持记录阅读进度
- 后台持续播放，支持通知栏控制

## 技术栈

- **框架**：Flutter（Android）
- **状态管理**：Riverpod
- **数据库**：SQLite（sqflite）
- **TTS**：flutter_tts / 讯飞在线 TTS / sherpa-onnx 离线模型
- **格式解析**：EPUB（archive + html + xml）、TXT

## 运行环境

- Flutter SDK >= 3.3.0
- Android 设备或模拟器

## 配置讯飞 API

在线 TTS 功能需要讯飞开放平台的 API 凭据。请前往 [讯飞开放平台](https://www.xfyun.cn/) 注册账号并创建应用，然后将以下三个字段填入 `lib/services/tts/xfy_tts_service.dart`：

```dart
static const _appId = 'YOUR_XUNFEI_APP_ID';
static const _apiKey = 'YOUR_XUNFEI_API_KEY';
static const _apiSecret = 'YOUR_XUNFEI_API_SECRET';
```

> 如不配置，在线 TTS 功能将无法使用，但离线 TTS 不受影响。

## 已知问题

- **网络卡顿后朗读卡死**：在线 TTS 遇到网络波动后，即使网络恢复，朗读也可能卡住无法继续，需要手动重启播放。
- **切换阅读源时 UI 响应延迟**（轻微）：在多个阅读源之间切换时，界面有时不能及时更新。临时解决方法：停止朗读再重新开始，即可恢复正常。

## 快速开始

```bash
# 克隆项目
git clone https://github.com/yqcrxh/reading-app.git
cd reading-app

# 安装依赖
flutter pub get

# 运行（需连接 Android 设备或启动模拟器）
flutter run
```

## 项目结构

```
lib/
├── main.dart         # 入口
├── models/           # 数据模型
├── providers/        # 状态管理
├── services/         # TTS、文件解析等服务
└── screens/          # 页面 UI
```
