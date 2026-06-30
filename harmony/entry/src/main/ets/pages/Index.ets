import {
  AnyJSBundleProvider,
  ComponentBuilderContext,
  FileJSBundleProvider,
  MetroJSBundleProvider,
  ResourceJSBundleProvider,
  RNApp,
  RNOHErrorDialog,
  RNOHLogger,
  TraceJSBundleProviderDecorator,
  RNOHCoreContext
} from '@rnoh/react-native-openharmony';
import { AnyThreadRNInstance } from '@rnoh/react-native-openharmony/ts';
import { WebView, WEB_VIEW } from "@react-native-oh-tpl/react-native-webview"
import { RNCSlider, SLIDER_TYPE } from "@react-native-oh-tpl/slider"
import { RTCVideoView } from '@react-native-ohos/react-native-webrtc';
import { NativeVirtualGamepadView } from '../components/NativeVirtualGamepadView';
import { common } from '@kit.AbilityKit';
import { createRNPackages } from '../RNPackagesFactory';
import { GamepadInputListener, GamepadState, MoonlightButton, gamepadManager } from '../service/input/GamepadManager';
import { ColorMetrics, LengthMetrics } from '@kit.ArkUI';

// import { RequestSignerNapi } from 'libxal_oh_rs.so'

const TAG = 'xstreamingLog'

@Builder
export function buildCustomRNComponent(ctx: ComponentBuilderContext) {
  if (ctx.componentName === WEB_VIEW) {
     WebView({
         ctx: ctx.rnComponentContext,
        tag: ctx.tag
     })
   }
  if (ctx.componentName === SLIDER_TYPE) {
    RNCSlider({
       ctx: ctx.rnComponentContext,
       tag: ctx.tag,
     })
   }
  if (ctx.componentName === RTCVideoView.NAME) {
     RTCVideoView({
         ctx: ctx.rnComponentContext,
         tag: ctx.tag
     })
  }
  if (ctx.componentName === NativeVirtualGamepadView.NAME) {
    NativeVirtualGamepadView({
      ctx: ctx.rnComponentContext,
      tag: ctx.tag
    })
  }
}

const wrappedCustomRNComponentBuilder = wrapBuilder(buildCustomRNComponent)

interface PhysicalGamepadReportData {
  GamepadIndex: number;
  IsUsb: boolean;
  A: number;
  B: number;
  X: number;
  Y: number;
  LeftShoulder: number;
  RightShoulder: number;
  LeftTrigger: number;
  RightTrigger: number;
  View: number;
  Menu: number;
  LeftThumb: number;
  RightThumb: number;
  DPadUp: number;
  DPadDown: number;
  DPadLeft: number;
  DPadRight: number;
  Nexus: number;
  LeftThumbXAxis: number;
  LeftThumbYAxis: number;
  RightThumbXAxis: number;
  RightThumbYAxis: number;
}

interface LegacyGamepadReportData {
  IsUsb: boolean;
  buttonFlags: number;
  leftTrigger: number;
  rightTrigger: number;
  leftStickX: number;
  leftStickY: number;
  rightStickX: number;
  rightStickY: number;
}

@Entry
@Component
struct Index {
  @StorageLink('RNOHCoreContext') private rnohCoreContext: RNOHCoreContext | undefined = undefined
  @State shouldShow: boolean = false
  private logger!: RNOHLogger

  private context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
  private windowClass = this.context.windowStage.getMainWindowSync();
  private rnInstance: AnyThreadRNInstance | undefined = undefined;
  private gamepadListenerReady: boolean = false;

  aboutToAppear() {
    this.logger = this.rnohCoreContext!.logger.clone("Index")
    const stopTracing = this.logger.clone("aboutToAppear").startTracing();

    this.shouldShow = true

    console.log(TAG, 'appear')
    setTimeout(() => {
      this.windowClass.setWindowSystemBarEnable([]);
    }, 1000);

    stopTracing();
  }

  onBackPress(): boolean | undefined {
    // NOTE: this is required since `Ability`'s `onBackPressed` function always
    // terminates or puts the app in the background, but we want Ark to ignore it completely
    // when handled by RN`
    this.rnohCoreContext!.dispatchBackPress()
    return true
  }

  // onWindowStageCreate(windowStage: window.WindowStage): void {
  //   windowStage.getMainWindowSync().setWindowSystemBarEnable(['status', 'navigation'])
  // }

  build() {
    Column() {
      if (this.rnohCoreContext && this.shouldShow) {
        if (this.rnohCoreContext?.isDebugModeEnabled) {
          RNOHErrorDialog({ ctx: this.rnohCoreContext })
        }
        RNApp({
          rnInstanceConfig: {
            createRNPackages,
            enableNDKTextMeasuring: true, // 该项必须为true，用于开启NDK文本测算
            enableBackgroundExecutor: false,
            enableCAPIArchitecture: true, // 该项必须为true，用于开启CAPI
            arkTsComponentNames: [
              WEB_VIEW,
              SLIDER_TYPE,
              NativeVirtualGamepadView.NAME
            ]
          },
          initialProps: { "foo": "bar" } as Record<string, string>,
          appKey: "xstreamingOh", // 需要与RN工程中AppRegistry.registerComponent注册的appName保持一致，否则会导致白屏
          wrappedCustomRNComponentBuilder: wrappedCustomRNComponentBuilder,
          onSetUp: (rnInstance) => {
            this.rnInstance = rnInstance;
            rnInstance.enableFeatureFlag("ENABLE_RN_INSTANCE_CLEAN_UP")
            this.setupGamepadManager()
          },
          jsBundleProvider: new TraceJSBundleProviderDecorator(
            new AnyJSBundleProvider([
              new MetroJSBundleProvider(),
              // NOTE: to load the bundle from file, place it in
              // `/data/app/el2/100/base/com.rnoh.tester/files/bundle.harmony.js`
              // on your device. The path mismatch is due to app sandboxing on OpenHarmony
              new FileJSBundleProvider('/data/storage/el2/base/files/bundle.harmony.js'),
              new ResourceJSBundleProvider(this.rnohCoreContext.uiAbilityContext.resourceManager, 'hermes_bundle.hbc'),
              new ResourceJSBundleProvider(this.rnohCoreContext.uiAbilityContext.resourceManager, 'bundle.harmony.js')
            ]),
            this.rnohCoreContext.logger),
        })

        Button('controller')
          .key('controller')
          .id('controller')
          .width(0)
          .height(0)
          .backgroundColor(Color.Transparent)
          .focusBox({
            margin: LengthMetrics.px(0),
            strokeColor: ColorMetrics.rgba(0, 0, 0, 0),
            strokeWidth: LengthMetrics.px(0)
          })
          .defaultFocus(true)
          .onKeyEvent((event: KeyEvent) => {
            return this.handleRootKeyEvent(event)
          })
          .onFocusAxisEvent((event: FocusAxisEvent) => {
            this.handleRootAxisEvent(event)
          })
      }
    }
    .height('100%')
    .width('100%')
    .focusable(true)
    .defaultFocus(true)
    .onKeyEvent((event: KeyEvent) => {
      return this.handleRootKeyEvent(event)
    })
    .onFocusAxisEvent((event: FocusAxisEvent) => {
      this.handleRootAxisEvent(event)
    })
  }

  private setupGamepadManager(): void {
    if (this.gamepadListenerReady) {
      return
    }
    this.gamepadListenerReady = true
    const listener: GamepadInputListener = {
      onGamepadConnected: (deviceId: number, name: string, controllerType: number) => {
        console.info(TAG, `Physical gamepad connected: slot=${deviceId}, type=${controllerType}, name=${name}`)
      },
      onGamepadDisconnected: (deviceId: number) => {
        console.info(TAG, `Physical gamepad disconnected: slot=${deviceId}`)
        this.emitGamepadInput(deviceId, this.createEmptyGamepadState())
      },
      onGamepadInput: (deviceId: number, state: GamepadState) => {
        this.emitGamepadInput(deviceId, state)
      }
    }
    gamepadManager.setListener(listener)
  }

  private emitGamepadInput(deviceId: number, state: GamepadState): void {
    const params: PhysicalGamepadReportData = this.createPhysicalReport(deviceId, state)
    const isUsb = gamepadManager.isUsbSlot(deviceId)
    if (
      params.A === 1 ||
      params.B === 1 ||
      params.X === 1 ||
      params.Y === 1 ||
      params.LeftTrigger > 0 ||
      params.RightTrigger > 0
    ) {
      console.info(
        TAG,
        `HID_INPUT_TRACE emit physical slot=${deviceId}, buttons=${state.buttons}, ` +
          `A=${params.A},B=${params.B},X=${params.X},Y=${params.Y},LT=${params.LeftTrigger},RT=${params.RightTrigger}`
      )
    }
    this.rnInstance?.emitDeviceEvent("PhysicalGamepadReport", { params })

    const legacyParams: LegacyGamepadReportData = {
      IsUsb: isUsb,
      buttonFlags: state.buttons,
      leftTrigger: state.leftTrigger,
      rightTrigger: state.rightTrigger,
      leftStickX: state.leftStickX,
      leftStickY: state.leftStickY,
      rightStickX: state.rightStickX,
      rightStickY: state.rightStickY
    }
    this.rnInstance?.emitDeviceEvent("HidGamepadReport", { params: legacyParams })
  }

  private createPhysicalReport(deviceId: number, state: GamepadState): PhysicalGamepadReportData {
    const isUsb = gamepadManager.isUsbSlot(deviceId)
    return {
      GamepadIndex: deviceId,
      IsUsb: isUsb,
      A: this.isPressed(state.buttons, MoonlightButton.A),
      B: this.isPressed(state.buttons, MoonlightButton.B),
      X: this.isPressed(state.buttons, MoonlightButton.X),
      Y: this.isPressed(state.buttons, MoonlightButton.Y),
      LeftShoulder: this.isPressed(state.buttons, MoonlightButton.LB),
      RightShoulder: this.isPressed(state.buttons, MoonlightButton.RB),
      LeftTrigger: state.leftTrigger,
      RightTrigger: state.rightTrigger,
      View: this.isPressed(state.buttons, MoonlightButton.BACK),
      Menu: this.isPressed(state.buttons, MoonlightButton.START),
      LeftThumb: this.isPressed(state.buttons, MoonlightButton.LS),
      RightThumb: this.isPressed(state.buttons, MoonlightButton.RS),
      DPadUp: this.isPressed(state.buttons, MoonlightButton.UP),
      DPadDown: this.isPressed(state.buttons, MoonlightButton.DOWN),
      DPadLeft: this.isPressed(state.buttons, MoonlightButton.LEFT),
      DPadRight: this.isPressed(state.buttons, MoonlightButton.RIGHT),
      Nexus: this.isPressed(state.buttons, MoonlightButton.SPECIAL),
      LeftThumbXAxis: state.leftStickX,
      LeftThumbYAxis: state.leftStickY,
      RightThumbXAxis: state.rightStickX,
      RightThumbYAxis: state.rightStickY
    }
  }

  private createEmptyGamepadState(): GamepadState {
    return {
      buttons: 0,
      leftStickX: 0,
      leftStickY: 0,
      rightStickX: 0,
      rightStickY: 0,
      leftTrigger: 0,
      rightTrigger: 0
    }
  }

  private isPressed(buttons: number, flag: number): number {
    return (buttons & flag) === flag ? 1 : 0
  }

  private handleRootKeyEvent(event: KeyEvent): boolean {
    const keyCode = event.keyCode
    if (!this.isGamepadKeyCode(keyCode)) {
      return false
    }
    const deviceId = event.deviceId ?? 0
    if (
      (keyCode >= 96 && keyCode <= 110) ||
      (keyCode >= 2300 && keyCode <= 2320)
    ) {
      console.info(
        TAG,
        `HID_INPUT_TRACE root key deviceId=${deviceId}, keyCode=${keyCode}, ` +
          `type=${event.type}, source=${event.keySource}`
      )
    }
    gamepadManager.handleKeyEvent(deviceId, keyCode, event.type === KeyType.Down)
    return true
  }

  private handleRootAxisEvent(event: FocusAxisEvent): void {
    const deviceId = event.deviceId ?? 0
    const gas = event.axisMap.get(AxisModel.ABS_GAS)
    const brake = event.axisMap.get(AxisModel.ABS_BRAKE)
    if (gas !== undefined || brake !== undefined) {
      console.info(TAG, `HID_INPUT_TRACE root axis deviceId=${deviceId}, gas=${gas}, brake=${brake}`)
    }
    this.forwardAxisValue(deviceId, 0, event.axisMap.get(AxisModel.ABS_X))
    this.forwardAxisValue(deviceId, 1, event.axisMap.get(AxisModel.ABS_Y))
    this.forwardAxisValue(deviceId, 2, event.axisMap.get(AxisModel.ABS_Z))
    this.forwardAxisValue(deviceId, 5, event.axisMap.get(AxisModel.ABS_RZ))
    this.forwardAxisValue(deviceId, 9, event.axisMap.get(AxisModel.ABS_GAS))
    this.forwardAxisValue(deviceId, 10, event.axisMap.get(AxisModel.ABS_BRAKE))
    this.forwardAxisValue(deviceId, 17, event.axisMap.get(AxisModel.ABS_HAT0X))
    this.forwardAxisValue(deviceId, 18, event.axisMap.get(AxisModel.ABS_HAT0Y))
  }

  private forwardAxisValue(deviceId: number, axisCode: number, value: number | undefined): void {
    if (value === undefined) {
      return
    }
    gamepadManager.handleAxisEvent(deviceId, axisCode, value)
  }

  private isGamepadKeyCode(keyCode: number): boolean {
    return (
      (keyCode >= 19 && keyCode <= 22) ||
      (keyCode >= 96 && keyCode <= 110) ||
      (keyCode >= 2012 && keyCode <= 2015) ||
      (keyCode >= 2300 && keyCode <= 2320)
    )
  }
}
