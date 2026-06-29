# 实体手柄输入重构方案

## 背景

当前项目的实体手柄输入集中在 `harmony/entry/src/main/ets/pages/Index.ets`，通过隐藏的
`Button('controller')`、`defaultFocus(true)`、`onKeyEvent` 和 `onFocusAxisEvent` 采集输入。
这套方案依赖 ArkUI 焦点，历史上还需要定时 `requestFocus` 才能稳定收到手柄输入，存在延迟、
焦点竞争、蓝牙/有线兼容性差等问题。

本次重构目标是参考 moonlight 鸿蒙版实现，彻底替换现有焦点驱动输入链路，并保证 WebView
串流模式和 Native 串流模式使用同一套实体手柄输入逻辑。

## 参考实现

moonlight 鸿蒙版关键参考文件：

- `/Users/lijiahao/Desktop/lijiahao/open-source/moonlight-harmony/entry/src/main/ets/service/input/GameControllerService.ets`
- `/Users/lijiahao/Desktop/lijiahao/open-source/moonlight-harmony/entry/src/main/ets/service/input/GamepadManager.ets`
- `/Users/lijiahao/Desktop/lijiahao/open-source/moonlight-harmony/entry/src/main/ets/service/input/GamepadTypes.ets`
- `/Users/lijiahao/Desktop/lijiahao/open-source/moonlight-harmony/entry/src/main/ets/service/input/GamepadVibrationService.ets`
- `/Users/lijiahao/Desktop/lijiahao/open-source/moonlight-harmony/nativelib/src/main/cpp/game_controller_native.cpp`
- `/Users/lijiahao/Desktop/lijiahao/open-source/moonlight-harmony/nativelib/src/main/cpp/game_controller_native.h`
- `/Users/lijiahao/Desktop/lijiahao/open-source/moonlight-harmony/nativelib/src/main/cpp/napi_init.cpp`

## 现状问题

- 手柄轴输入依赖 `onFocusAxisEvent`，组件失焦后会丢输入。
- 为了抢焦点使用定时 `requestFocus` 会引入输入延迟，并干扰页面正常焦点。
- 当前只在 `Index.ets` 粗略映射按键和轴，缺少设备去重、槽位分配、D-pad 双通道去重、死区和轴事件合并。
- WebView 模式监听 `HidGamepadReport`，Native 模式监听 `NativeVirtualGamepadReport`，实体/虚拟输入没有统一 adapter。
- 有线、蓝牙、多 HID 设备、多个同型号手柄等场景缺少系统化处理。
- 震动逻辑分散在 `Stream.jsx` WebView 消息分支、旧 `RTNXal`/BLE/USB 路径和 RN `Vibration` 后备里；Native 模式当前 `setRumbleHandler(() => {})`，没有真正处理远端 rumble。

## 目标架构

输入链路分三层：

1. Harmony 原生采集层
   - 优先使用 Game Controller Kit 采集 USB/蓝牙手柄设备、按键和轴事件。
   - 通过 NAPI 暴露给 ArkTS。
   - 使用 `dlopen("libohgame_controller.z.so")` 动态加载，避免不支持 GCK 的系统加载 native 模块失败。

2. ArkTS 手柄管理层
   - `GameControllerService` 封装 native GCK API。
   - `GamepadManager` 负责设备过滤、设备去重、槽位分配、状态合并、死区、D-pad 去重和事件上报。
   - InputKit 只作为 GCK 不可用时的回退路径，不再作为主路径。
   - USB DDK driver 作为后续补充路径，用于系统识别不完整或需要震动/高级能力的有线手柄。

3. RN 输入适配层
   - 新增统一 JS adapter，WebView 和 Native 串流都消费同一种实体手柄事件。
   - 实体手柄和虚拟手柄最终都转换为同一种 `InputFrame`。

4. 震动反馈层
   - 远端串流返回的 rumble / trigger rumble 统一进入 `GamepadManager`。
   - `GamepadManager` 委托 `GamepadVibrationService` 按设置路由到 USB 手柄、设备马达或两者。
   - WebView 和 Native 模式不再各自实现震动分支。

## 事件协议

建议新增统一实体手柄事件：

```ts
DeviceEventEmitter.emit('PhysicalGamepadReport', {
  params: {
    GamepadIndex: 0,
    A: 0,
    B: 0,
    X: 0,
    Y: 0,
    LeftShoulder: 0,
    RightShoulder: 0,
    LeftTrigger: 0,
    RightTrigger: 0,
    View: 0,
    Menu: 0,
    LeftThumb: 0,
    RightThumb: 0,
    DPadUp: 0,
    DPadDown: 0,
    DPadLeft: 0,
    DPadRight: 0,
    Nexus: 0,
    LeftThumbXAxis: 0,
    LeftThumbYAxis: 0,
    RightThumbXAxis: 0,
    RightThumbYAxis: 0,
  },
});
```

原因：

- Native 模式当前 `webRTCClient.setGamepadState()` 已可直接接收完整 `InputFrame`。
- WebView 模式只需把完整 `InputFrame` 转成现有 `postMessage('gamepad', state)` 数据。
- 比继续使用 `buttonFlags + axis` 更少分支，实体/虚拟输入更容易合流。

如果为了兼容已有日志或调试页，也可以短期保留 `HidGamepadReport`，但内部应统一转换到
`PhysicalGamepadReport` 或统一 adapter，不应继续维护两套串流侧逻辑。

## GamepadManager 对齐要点

必须保留 moonlight 的这些关键策略：

- 输入模式初始化完成前不通知设备，避免 GCK 和传统 InputKit 竞争产生重复手柄。
- 最多 4 个手柄槽位，不能直接使用系统 `deviceId` 作为 `GamepadIndex`。
- 使用 `physicalAddress` 去重同一物理设备的多个 HID 接口。
- 无物理地址时使用 `name + product` 作为后备去重，但要允许两个不同物理地址的同型号手柄共存。
- 通过设备名称和 InputKit source 排除键盘、鼠标、手表、手环等非手柄设备。
- D-pad 可能同时来自 Button 通道和 Axis/HAT 通道。Axis 通道活跃后，应丢弃 Button 通道 D-pad，避免抖动。
- GCK 轴事件同一 event loop tick 内合并，只上报一次完整状态。
- 摇杆使用径向死区，扳机使用独立死区。
- GCK 模式下 KeyEvent 大部分是冗余通道，除 2311/ButtonHome、2313/Home 等特殊按键外应避免重复处理。
- Start 长按、2311/ButtonHome 与 2313/Home 键自定义动作、被系统劫持按键拦截可分阶段补齐。

## 震动反馈链路

moonlight 将震动从输入管理器中解耦到 `GamepadVibrationService`，但所有入口仍通过
`GamepadManager`：

```ts
GamepadManager.getInstance().handleRumble(controllerNumber, lowFreqMotor, highFreqMotor);
GamepadManager.getInstance().handleRumbleTriggers(controllerNumber, leftTrigger, rightTrigger);
GamepadManager.getInstance().stopAllVibration();
```

本项目应采用同样边界。串流协议层只负责解析远端 rumble 数据，不能直接决定使用设备震动、
USB 手柄震动或旧 BLE/USB 命令。

### 震动输入来源

WebView 模式：

- 当前远端 rumble 从 WebView `postMessage` 的 `type === 'rumble'` 到达 `Stream.jsx`。
- 重构后 `Stream.jsx` 只负责把 WebView rumble payload 交给统一 adapter。
- adapter 将 `weakMagnitude/strongMagnitude/leftTrigger/rightTrigger/duration` 转成 manager 输入。

Native 模式：

- 当前 `src/webrtc/Channel/Input.ts` 已解析 `ReportTypes.Vibration` 并调用 `_client._rumbleHandler(rumbleData)`。
- 当前 `src/pages/NativeStream.jsx` 设置了空 `client.setRumbleHandler(() => {})`。
- 重构后 NativeStream 应设置真实 handler，将 `rumbleData` 交给统一 adapter，再进入 `GamepadManager`。

### 路由模式

对齐 moonlight 的路由策略，同时兼容本项目已有设置：

- `自动`：有 USB 手柄时优先手柄震动，否则使用设备马达。
- `仅手柄`：只向 USB 手柄发送震动，无 USB 手柄时不回退。
- `仅设备`：只使用设备马达。
- `同时`：USB 手柄和设备马达同时震动。

本项目当前设置值是：

- `vibration: boolean`
- `vibration_mode: 'Device' | 'Native'`
- `rumble_intensity: 1..5`
- `bind_usb_device: boolean`

第一阶段可做兼容映射：

- `vibration === false`：关闭全部震动，并调用 `stopAllVibration()`。
- `vibration_mode === 'Device'`：映射为 `仅设备`。
- `vibration_mode === 'Native'`：映射为 `仅手柄`。
- 后续设置页再扩展为 moonlight 的 `自动 / 仅手柄 / 仅设备 / 同时`。
- `rumble_intensity` 需要映射为统一强度系数，集中在 `GamepadVibrationService` 中处理，不要在页面里重复放大。

### GamepadVibrationService 对齐要点

必须保留这些策略：

- 使用 `@kit.SensorServiceKit` 的 `vibrator` 作为设备马达后备。
- module 权限补充 `ohos.permission.VIBRATE`。
- 支持普通双电机震动：`lowFreqMotor`、`highFreqMotor`，范围对齐 `RUMBLE_MAX = 65535`。
- 支持扳机震动：`leftTrigger`、`rightTrigger`，仅在具体 USB 控制器支持时发送。
- 根据 controller slot 查找对应 USB 控制器，不能总是发给第一个设备。
- 用户强度只在服务层统一应用，页面和协议层不再二次缩放。
- 对设备马达后备使用变化阈值，避免强度微小变化导致高频 stop/start。
- 支持高清振动时使用 continuous pattern，不支持时回退 time vibration。
- 非零震动启动 watchdog，长时间没有新回调时强制 stop，避免 USB 传输失败导致手柄持续震动。
- 发送 `0,0` 停止命令后延迟重发一次 stop confirm，降低 USB stop 丢包导致卡震动的概率。
- 串流结束、异常断开、页面退出时必须调用 `stopAllVibration()`。

### USB 手柄震动能力

GCK 主链路主要解决输入采集，不保证所有手柄都能通过系统 API 做精确震动。对齐 moonlight 的手柄震动需要
USB driver 层配合：

- `AbstractController.rumble(low, high)`
- `AbstractController.rumbleTriggers(left, right)`
- Xbox / DualShock / DualSense / Switch / Generic HID 等控制器分别实现 HID report。
- `GamepadVibrationService` 通过 slot 查找到具体 `AbstractController` 后调用。

因此第一阶段可以先打通设备马达后备和现有 USB 能力；真正完整的有线手柄震动对齐，应放到 USB DDK 补充阶段。

## 本项目代码改造点

### Harmony native 层

新增或迁移：

- `harmony/entry/src/main/cpp/game_controller_native.cpp`
- `harmony/entry/src/main/cpp/game_controller_native.h`

修改：

- `harmony/entry/src/main/cpp/CMakeLists.txt`
  - 将 GCK NAPI 源文件加入 `rnoh_app`。
  - 不硬链接 `libohgame_controller.z.so`，按 moonlight 方式运行时动态加载。
- `harmony/entry/src/main/cpp/PackageProvider.cpp` 或现有 NAPI 初始化入口
  - 确认 `GameController` NAPI 对 ArkTS 可见。

### Harmony ArkTS 层

新增：

- `harmony/entry/src/main/ets/service/input/GameControllerService.ets`
- `harmony/entry/src/main/ets/service/input/GamepadManager.ets`
- `harmony/entry/src/main/ets/service/input/GamepadTypes.ets`
- `harmony/entry/src/main/ets/service/input/GamepadVibrationService.ets`

修改：

- `harmony/entry/src/main/module.json5`
  - 增加 `ohos.permission.VIBRATE`。
- `harmony/entry/src/main/ets/pages/Index.ets`
  - 删除隐藏 `Button('controller')`。
  - 删除 `onFocusAxisEvent` 和焦点抢占逻辑。
  - 在 `RNApp onSetUp` 后挂载 `GamepadManager` listener。
  - listener 收到 `onGamepadInput(slot, state)` 后转换成完整 `InputFrame`，通过 `rnInstance.emitDeviceEvent('PhysicalGamepadReport', { params })` 上报。
  - listener 收到断开时，上报对应 slot 的空状态，避免远端按键卡住。
  - 暴露统一震动调用入口，供 RN adapter 将 WebView/Native rumble 转发到 `GamepadManager`。

### RN 层

新增：

- `src/input/gamepadInput.ts` 或同等 adapter。
- `src/input/gamepadRumble.ts` 或在同一 adapter 中实现 rumble 转发。

职责：

- 监听 `PhysicalGamepadReport`。
- 监听 `NativeVirtualGamepadReport`。
- 将实体和虚拟输入都归一化为完整 `InputFrame`。
- WebView 模式将 `InputFrame` 投递到 WebView。
- Native 模式调用 `webRTCClient.setGamepadState(frameOrFrames)`。
- 统一接收 WebView rumble payload 和 Native WebRTC rumble handler。
- 按设置映射震动模式和强度，调用 Harmony 侧 `GamepadManager.handleRumble/handleRumbleTriggers`。

修改：

- `src/pages/Stream.jsx`
  - 移除页面内独立 `HidGamepadReport`/`UsbGamepadReport` 分支处理。
  - 移除页面内 `type === 'rumble'` 的设备震动和 `RTNXal.sendCommand` 分支，改交给统一 rumble adapter。
  - 通过统一 adapter 接收完整 `InputFrame`。
- `src/pages/NativeStream.jsx`
  - 从只监听虚拟手柄，改为通过统一 adapter 同时接收实体手柄和虚拟手柄。
  - `client.setRumbleHandler(() => {})` 改为真实 handler，转发到统一 rumble adapter。

## 分阶段实施

第一阶段：GCK 主链路

- 移植 `game_controller_native.*`。
- 移植 `GameControllerService/GamepadManager/GamepadTypes` 的核心能力。
- Index.ets 删除焦点手柄逻辑。
- RN 新增统一 adapter。
- WebView 和 Native 都能收到同一实体手柄输入。
- Native 模式打通 WebRTC rumble handler 到 `GamepadVibrationService`。
- WebView 模式将 WebView rumble 消息迁移到同一 rumble adapter。
- 设备马达后备可用，串流退出时能可靠停止震动。

第二阶段：InputKit 回退

- 当 GCK 不可用时启用 InputKit 设备扫描、按键和轴事件处理。
- 仅作为兼容回退，不再依赖隐藏焦点组件。
- 保证 InputKit 回退路径也能通过同一 slot 路由震动停止和状态清理。

第三阶段：USB DDK 补充

- 参考 moonlight `service/usbdriver` 与 `gamepad_napi.cpp`。
- 用于系统不完整识别的有线手柄、手柄震动、扳机震动、LED 或高级能力。
- 移植 `GamepadVibrationService` 中 USB controller 查找和 stop confirm 机制。
- 这一步才可认为有线兼容性基本对齐 moonlight。

第四阶段：高级输入能力

- 2311/ButtonHome 与 2313/Home 键映射。
- Start 长按打开串流菜单。
- InputInterceptorService 处理系统劫持键。
- 触摸板鼠标、体感、音频震动、控制器 LED 按实际需求补齐。

## 验证清单

- 蓝牙 Xbox 手柄：连接、断开、ABXY、LB/RB、LT/RT、双摇杆、D-pad。
- 蓝牙 PlayStation 手柄：按键布局、触摸板键、Home/Guide 行为。
- 有线 Xbox/国产手柄：GCK 识别路径。
- GCK 不可用设备：InputKit 回退路径。
- 同一物理设备多个 HID 接口：只占一个 slot。
- 两个同型号蓝牙手柄：不同物理地址时占两个 slot。
- D-pad Axis 和 Button 双通道设备：无抖动、无双发。
- 手柄断开时远端状态清零，无按键卡住。
- WebView 串流与 Native 串流行为一致。
- 虚拟按键和实体手柄同时使用时不会互相覆盖异常。
- WebView 模式收到远端 rumble 后，`仅设备` 模式能触发设备马达并能停止。
- Native 模式收到 WebRTC `ReportTypes.Vibration` 后，能进入同一震动服务。
- `vibration=false` 或串流退出时，设备马达和 USB 手柄马达都停止。
- USB 手柄普通双电机震动：强度缩放、stop confirm、watchdog 生效。
- 支持扳机震动的手柄：`leftTrigger/rightTrigger` 能正确路由；不支持时不影响普通震动。
- 多手柄场景：远端 controller index 与本地 slot 对齐，震动不会总是发给第一个手柄。

## 风险和边界

- 只移植 GCK 主链路不能完全覆盖 moonlight 的有线手柄兼容性，USB DDK fallback 仍需要后续实施。
- `InputInterceptorService` 暂不接入时，Home/Guide/系统保留按键可能仍有漏报。
- WebView 当前 `gpState` 是单对象，多手柄需要改成数组或在第一阶段限制只使用 slot 0。
- GCK 主要负责输入采集，不等价于 USB HID 震动能力；完整手柄震动仍依赖 USB driver 层。
- 设备马达后备只能模拟合成强度和频率，无法表现真实双电机/扳机震动差异。
- 未补 `ohos.permission.VIBRATE` 时设备马达后备会失败。
- Native 层动态加载 GCK 后，要在真机验证不支持 GCK 的系统不会加载失败。
- ArkTS 构建需用 DevEco/Hvigor 实测，普通 `npm run dev` 不能验证 NAPI 和 ArkTS 编译。

## 第一阶段实现状态

已落地：

- 新增 `libxstreaming_gamepad.so`，移植 moonlight 的 `game_controller_native.cpp/.h`，通过运行时 `dlopen("libohgame_controller.z.so")` 使用 GCK。
- 新增 `GameControllerService.ets`、`GamepadManager.ets`、`GamepadTypes.ets`。
- `Index.ets` 删除隐藏 `Button('controller')` 主链路。
- `Index.ets` 通过 `GamepadManager` 监听 GCK 输入，统一发出 `PhysicalGamepadReport`。
- 短期保留 `HidGamepadReport` 兼容事件，便于旧调试页和日志继续工作，但串流主链路已改用 `PhysicalGamepadReport`。
- 新增 `src/input/gamepadInput.js`，WebView 和 Native 共同使用实体手柄 frame 归一化和 rumble handler。
- `Stream.jsx` 不再定时调用 `RTNXal.focus()` 抢焦点。
- `Stream.jsx` 改为消费 `PhysicalGamepadReport`，旧 `UsbGamepadReport` 后备已在第三阶段移除。
- `NativeStream.jsx` 同时消费 `PhysicalGamepadReport` 和 `NativeVirtualGamepadReport`。
- `NativeStream.jsx` 的 `client.setRumbleHandler(() => {})` 已替换为真实 handler。
- `module.json5` 已补充 `ohos.permission.VIBRATE`。

当前阶段保留的边界：

- 第一阶段只实现 GCK 主链路，没有移植 moonlight 的 USB DDK driver、触摸板/体感/系统按键拦截。
- 震动当前统一到 RN adapter，按现有 `vibration_mode` 走设备马达或旧 `RTNXal.sendCommand` 后备；完整的 slot 级 USB controller rumble 仍属于第三阶段 USB DDK 补充。
- WebView 仍使用单个 `gpState` 对象，多手柄 frame 已保留 `GamepadIndex`，但页面侧还没有扩展为多手柄数组。
- 需要 DevEco/Hvigor 真机编译验证 ArkTS 和 native NAPI；普通 JS lint 无法覆盖 GCK native 加载和 ArkTS 编译。

## 第二阶段实现状态

已落地：

- `GamepadTypes.ets` 补充 InputKit 传统按键映射、设备总线类型、手柄/非手柄名称过滤表。
- `GamepadManager.ets` 在 GCK 不可用或初始化失败时自动进入 InputKit fallback。
- InputKit fallback 使用 `inputDevice.getDeviceIds/getDeviceInfo` 扫描已连接设备，并通过 `inputDevice.on('change')` 处理热插拔。
- InputKit fallback 按设备分配 0-3 槽位，断开时释放槽位并发送清零状态。
- InputKit fallback 按 Moonlight/Xbox bitmask 映射 ABXY、LB/RB、LS/RS、Start/Back、Guide、D-pad。
- InputKit fallback 支持 ABS_X/Y、ABS_Z/RZ、ABS_GAS/BRAKE、ABS_HAT0X/Y 轴输入。
- D-pad 轴通道活跃后会丢弃 D-pad 按键通道，避免双发。
- GCK 模式下页面级 KeyEvent 只保留 2311/ButtonHome 与 2313/Home 特殊键补充路径，其余手柄按键仍由 GCK native callback 处理。
- `Index.ets` 根容器增加页面级 `onKeyEvent/onFocusAxisEvent` 转发到 `GamepadManager`，不再使用 0 尺寸隐藏按钮，也不再做定时抢焦点。

当前阶段保留的边界：

- InputKit 轴事件依赖页面根容器能收到 ArkUI `onFocusAxisEvent`；如果部分机型不触发，需要进入后续 InputInterceptor/native input 路径。
- 仍未接入 USB DDK driver，因此完整有线兼容性、手柄马达/扳机震动和 LED 仍属于第三阶段。
- 根容器使用 `focusable/defaultFocus` 接收页面级输入，但没有旧方案的隐藏按钮和 16ms `requestFocus` 轮询。

## 第三阶段实现状态

已落地：

- 移植 moonlight `service/usbdriver` 全量 ArkTS 驱动文件，包括 Xbox 360、Xbox One、DualShock 4、DualSense、Switch Pro、Generic/Native HID、DDK poller 封装和 USB 服务。
- 移植 moonlight native USB/HID 文件到 `libxstreaming_gamepad.so`：
  - `gamepad_napi.cpp/.h`
  - `usb_helper.cpp/.h`
  - `usb_ddk_poller.cpp/.h`
  - `sdl_gamecontrollerdb.cpp/.h`
  - `sdl_gamecontrollerdb_data.h`
- `gamepad_napi_init.cpp` 已同时导出 `Gamepad`、`GameController`、`UsbHelper`、`UsbDdkPoller` 四组 NAPI。
- `CMakeLists.txt` 已把 USB DDK/native HID 相关源文件加入 `xstreaming_gamepad`。
- USB ArkTS 驱动 import 已从 `libmoonlight_nativelib.so` 改为本项目 `libxstreaming_gamepad.so`。
- `UsbDriverService.ets` 去除 moonlight `SettingsService` 依赖，本阶段默认开启 DDK 高速轮询。
- `GamepadTypes.ets` 补齐 `AXIS_MAX`、`TRIGGER_MAX`、`RUMBLE_MAX`、`readShortLE`、`ProductId` 等 USB 驱动依赖。
- `GamepadManager.ets` 实现 `UsbDriverListener`，接入 USB 设备添加/移除、设备重连防抖、slot 分配、USB 状态上报和混合模式去重。
- 混合模式对齐 moonlight：GCK 可用时 GCK 负责通用输入，USB DDK 负责 USB 控制器路由和震动，避免同一手柄输入双发。
- GCK 不可用时，USB DDK 输入会进入统一 `PhysicalGamepadReport`，WebView 和 Native 串流共用同一事件。
- `GamepadVibrationService.ets` 已移植并适配本项目，支持 USB controller rumble、trigger rumble、设备马达后备、watchdog 和 stop confirm。
- 在未新增设置桥接前，USB 震动服务默认 `仅手柄`，本项目现有 `Device` 模式仍由 RN `Vibration` 路径处理。
- `RTNXal.startUsb/stopUsb/sendCommand` 已桥接到 `GamepadManager`，RN 不需要新增 TurboModule 或 npm 包。
- `Stream.jsx` 移除旧 `UsbGamepadReport` 监听，USB 输入统一由 `PhysicalGamepadReport` 进入。
- `NativeStream.jsx` 在 `bind_usb_device` 开启时启动 USB DDK，退出时停止震动并停止 USB DDK。

当前阶段保留的边界：

- DDK 高速轮询目前默认开启，后续可把它接入 RN 设置页做开关。
- 触摸板鼠标、IMU 体感向串流协议转发、LED/音频震动等上层功能还没有接到 RN/串流层，但底层 USB 驱动能力已保留。
- WebView 仍是单 `gpState` 对象，多手柄输入事件已有 slot，但页面侧还没扩展为多手柄数组。
- ArkTS/native 编译仍需用 DevEco/Hvigor 真机验证；本地 shell 当前没有 `hvigor/ohpm`。

## 第四阶段实现状态

已落地：

- `GamepadTypes.ets` 将 InputKit/GCK 的 `2311/ButtonHome` 与 `2313/Home` 都映射到 `MoonlightButton.SPECIAL`，RN 侧统一表现为 `Nexus`。
- `GamepadManager.ets` 在 GCK 模式下页面级 KeyEvent 补充处理 `2311` 和 `2313`，用于覆盖 GCK native callback 收不到的 Home/Guide 特殊键场景。
- `game_controller_native.cpp` 将 GCK native `ButtonHome` 回调从 `GC_BTN_BACK` 改为 `GC_BTN_HOME`。

当前阶段保留的边界：

- 本次只做 Home/Guide 映射，Start 长按菜单、系统劫持键拦截、触摸板鼠标、体感、LED/音频震动仍未进入实现。
