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
import { Limelight } from '../core/LimelightConstants';
import { KeyCode } from '@kit.InputKit';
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

interface HidReportData {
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

  private buttonFlags: number = 0;
  private leftTrigger: number = 0;
  private rightTrigger: number = 0;
  private leftStickX: number = 0;
  private leftStickY: number = 0;
  private rightStickX: number = 0;
  private rightStickY: number = 0;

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

            // setInterval(() => {
            //   focusControl.requestFocus("controller")
            // }, 30)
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
            // 监听来自控制器的按键
            if (event.keySource !== KeySource.JOYSTICK) {
              return
            }
            switch (event.keyCode) {
              case KeyCode.KEYCODE_BUTTON_A:
                if (event.type === KeyType.Down) {
                  this.buttonFlags |= Limelight.ButtonFlags.A
                } else {
                  this.buttonFlags &= ~Limelight.ButtonFlags.A
                }
                break;

              case KeyCode.KEYCODE_BUTTON_B:
                if (event.type === KeyType.Down) {
                  this.buttonFlags |= Limelight.ButtonFlags.B
                } else {
                  this.buttonFlags &= ~Limelight.ButtonFlags.B
                }
                break;

              case KeyCode.KEYCODE_BUTTON_X:
                if (event.type === KeyType.Down) {
                  this.buttonFlags |= Limelight.ButtonFlags.X
                } else {
                  this.buttonFlags &= ~Limelight.ButtonFlags.X
                }
                break;

              case KeyCode.KEYCODE_BUTTON_Y:
                if (event.type === KeyType.Down) {
                  this.buttonFlags |= Limelight.ButtonFlags.Y
                } else {
                  this.buttonFlags &= ~Limelight.ButtonFlags.Y
                }
                break;

              case KeyCode.KEYCODE_BUTTON_L1:
                if (event.type === KeyType.Down) {
                  this.buttonFlags |= Limelight.ButtonFlags.LB
                } else {
                  this.buttonFlags &= ~Limelight.ButtonFlags.LB
                }
                break;

              case KeyCode.KEYCODE_BUTTON_R1:
                if (event.type === KeyType.Down) {
                  this.buttonFlags |= Limelight.ButtonFlags.RB
                } else {
                  this.buttonFlags &= ~Limelight.ButtonFlags.RB
                }
                break;

              case KeyCode.KEYCODE_BUTTON_SELECT:
                if (event.type === KeyType.Down) {
                  this.buttonFlags |= Limelight.ButtonFlags.Back
                } else {
                  this.buttonFlags &= ~Limelight.ButtonFlags.Back
                }
                break;

              case KeyCode.KEYCODE_BUTTON_START:
                if (event.type === KeyType.Down) {
                  this.buttonFlags |= Limelight.ButtonFlags.Play
                } else {
                  this.buttonFlags &= ~Limelight.ButtonFlags.Play
                }
                break;

              case KeyCode.KEYCODE_BUTTON_THUMBL:
                if (event.type === KeyType.Down) {
                  this.buttonFlags |= Limelight.ButtonFlags.LS
                } else {
                  this.buttonFlags &= ~Limelight.ButtonFlags.LS
                }
                break;

              case KeyCode.KEYCODE_BUTTON_THUMBR:
                if (event.type === KeyType.Down) {
                  this.buttonFlags |= Limelight.ButtonFlags.RS
                } else {
                  this.buttonFlags &= ~Limelight.ButtonFlags.RS
                }
                break;

              default:
                break;
            }

            if (
              event.keyCode === KeyCode.KEYCODE_DPAD_UP ||
                event.keyCode === KeyCode.KEYCODE_DPAD_DOWN ||
                event.keyCode === KeyCode.KEYCODE_DPAD_LEFT ||
                event.keyCode === KeyCode.KEYCODE_DPAD_RIGHT) {
              return
            }

            const params: HidReportData = {
              buttonFlags: this.buttonFlags,
              leftTrigger: this.leftTrigger,
              rightTrigger: this.rightTrigger,
              leftStickX: this.leftStickX,
              leftStickY: this.leftStickY,
              rightStickX: this.rightStickX,
              rightStickY: this.rightStickY
            }
            this.rnInstance?.emitDeviceEvent("HidGamepadReport", { params })
          })
          .onFocusAxisEvent((event: FocusAxisEvent) => {
            this.leftStickX = event.axisMap.get(AxisModel.ABS_X) || 0;
            this.leftStickY = event.axisMap.get(AxisModel.ABS_Y) || 0;
            this.rightStickX = event.axisMap.get(AxisModel.ABS_Z) || 0;
            this.rightStickY = event.axisMap.get(AxisModel.ABS_RZ) || 0;

            this.rightTrigger = event.axisMap.get(AxisModel.ABS_GAS) || 0; // 右扳机
            this.leftTrigger = event.axisMap.get(AxisModel.ABS_BRAKE) || 0; // 左扳机

            const dpadx = event.axisMap.get(AxisModel.ABS_HAT0X) || 0
            const dpady = event.axisMap.get(AxisModel.ABS_HAT0Y) || 0
            //
            console.info(TAG, `dpadx: ${dpadx}, dpady: ${dpady}`)

            if (dpadx > 0) {
              this.buttonFlags |= Limelight.ButtonFlags.Right
            } else if (dpadx < 0) {
              this.buttonFlags |= Limelight.ButtonFlags.Left
            } else {
              this.buttonFlags &= ~Limelight.ButtonFlags.Left
              this.buttonFlags &= ~Limelight.ButtonFlags.Right
            }

            if (dpady > 0) {
              this.buttonFlags |= Limelight.ButtonFlags.Down
            } else if (dpady < 0) {
              this.buttonFlags |= Limelight.ButtonFlags.Up
            } else {
              this.buttonFlags &= ~Limelight.ButtonFlags.Up
              this.buttonFlags &= ~Limelight.ButtonFlags.Down
            }

            // 处理操纵杆输入逻辑
            // console.info(TAG, `absX: ${absX}, absY: ${absY}, absZ: ${absZ}, absRZ: ${absRZ}, absGas: ${absGas}, absBrake: ${absBrake}`);

            const params: HidReportData = {
              buttonFlags: this.buttonFlags,
              leftTrigger: this.leftTrigger,
              rightTrigger: this.rightTrigger,
              leftStickX: this.leftStickX,
              leftStickY: this.leftStickY,
              rightStickX: this.rightStickX,
              rightStickY: this.rightStickY
            }
            console.info(TAG, `onFocusAxisEvent data: ${params}`)
            this.rnInstance?.emitDeviceEvent("HidGamepadReport", { params })
          })
      }
    }
    .height('100%')
    .width('100%')
  }
}
