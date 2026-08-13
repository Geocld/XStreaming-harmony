# react-native-webrtc Harmony native patch

这个目录保存 `@react-native-ohos/react-native-webrtc` 的 Harmony 原生层修复文件。

背景：`harmony/oh_modules` 不是标准 npm 包目录，路径里包含 ohpm 生成的 hash，无法稳定使用
`package-patch`。依赖重新安装或 DevEco sync 后，需要把这里的文件覆盖回实际依赖目录。

## 修复内容

- `MediaStreamManager.mediaStreamAddTrack` 使用 `pcId` 解析远端 track，不再只从 `localTracks` 查找。
- `WebRTCModule.mediaStreamAddTrack` 正确透传 `pcId`。
- `mediaStreamAddTrack` 成功后通知 `RTCVideoView` 重新绑定 stream。
- `RTCVideoView` 初始化时立即尝试 `setupVideoTrack`，并增加关键 native 日志：
  - `setupVideoTrack no stream`
  - `setupVideoTrack no video track`
  - `setVideoTrack`
- `RTCVideoView` 支持 `objectFit="fill"` 映射到 `ScalingMode.Fill`，用于 NativeStream 的 Stretch 和自定义画面比例。
- `PeerConnectionManager` 创建自定义 `AudioDeviceModule`：
  - `rendererUsage` 从 `@ohos/webrtc` 默认的 `STREAM_USAGE_VOICE_COMMUNICATION` 改为 `STREAM_USAGE_GAME`，避免 NativeStream 音频走通话/听筒链路。
  - 开启 `useLowLatency` 并使用 48kHz 立体声输出，降低串流音频延迟。

这些修改用于修复 NativeStream WebRTC 已连接但黑屏、以及 native 渲染音频走听筒/通话音量的问题。

## 覆盖方式

在项目根目录执行。

1. 覆盖根目录 `node_modules` 源码副本：

```bash
cp pathchs/react-native-webrtc/files/MediaStreamManager.ets \
  node_modules/@react-native-ohos/react-native-webrtc/harmony/webrtc/src/main/ets/MediaStreamManager.ets

cp pathchs/react-native-webrtc/files/TurboModule/WebRTCModule.ets \
  node_modules/@react-native-ohos/react-native-webrtc/harmony/webrtc/src/main/ets/TurboModule/WebRTCModule.ets

cp pathchs/react-native-webrtc/files/components/RTCVideoView.ets \
  node_modules/@react-native-ohos/react-native-webrtc/harmony/webrtc/src/main/ets/components/RTCVideoView.ets

cp pathchs/react-native-webrtc/files/PeerConnection.ets \
  node_modules/@react-native-ohos/react-native-webrtc/harmony/webrtc/src/main/ets/PeerConnection.ets
```

2. 覆盖 `harmony/node_modules` 源码副本：

```bash
cp pathchs/react-native-webrtc/files/MediaStreamManager.ets \
  harmony/node_modules/@react-native-ohos/react-native-webrtc/harmony/webrtc/src/main/ets/MediaStreamManager.ets

cp pathchs/react-native-webrtc/files/TurboModule/WebRTCModule.ets \
  harmony/node_modules/@react-native-ohos/react-native-webrtc/harmony/webrtc/src/main/ets/TurboModule/WebRTCModule.ets

cp pathchs/react-native-webrtc/files/components/RTCVideoView.ets \
  harmony/node_modules/@react-native-ohos/react-native-webrtc/harmony/webrtc/src/main/ets/components/RTCVideoView.ets

cp pathchs/react-native-webrtc/files/PeerConnection.ets \
  harmony/node_modules/@react-native-ohos/react-native-webrtc/harmony/webrtc/src/main/ets/PeerConnection.ets
```

3. 覆盖 `harmony/oh_modules` 实际构建副本：

```bash
WEBRTC_OHPM_DIR=$(find harmony/oh_modules/.ohpm -path '*/oh_modules/@react-native-ohos/react-native-webrtc' -type d | head -n 1)

cp pathchs/react-native-webrtc/files/MediaStreamManager.ets \
  "$WEBRTC_OHPM_DIR/src/main/ets/MediaStreamManager.ets"

cp pathchs/react-native-webrtc/files/TurboModule/WebRTCModule.ets \
  "$WEBRTC_OHPM_DIR/src/main/ets/TurboModule/WebRTCModule.ets"

cp pathchs/react-native-webrtc/files/components/RTCVideoView.ets \
  "$WEBRTC_OHPM_DIR/src/main/ets/components/RTCVideoView.ets"

cp pathchs/react-native-webrtc/files/PeerConnection.ets \
  "$WEBRTC_OHPM_DIR/src/main/ets/PeerConnection.ets"
```

4. 用 DevEco Studio 重新 sync/build。

## 回归日志

修复生效后，NativeStream 连接时应能看到类似日志：

```text
mediaStreamAddTrack success, streamId=..., pcId=..., kind=video, trackId=...
RTCVideoView[...] setVideoTrack, streamURL=..., trackId=..., readyState=live
PeerConnectionManager audio output configured, rendererUsage=11, useLowLatency=true, useStereoOutput=true
```
