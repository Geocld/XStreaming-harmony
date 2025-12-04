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
import { WebView, WEB_VIEW } from "@react-native-oh-tpl/react-native-webview"
import { RNCSlider, SLIDER_TYPE } from "@react-native-oh-tpl/slider"
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { createRNPackages } from '../RNPackagesFactory';

// import { RequestSignerNapi } from 'libxal_oh_rs.so'

const TAG = 'xstreaming'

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
}

const wrappedCustomRNComponentBuilder = wrapBuilder(buildCustomRNComponent)

@Entry
@Component
struct Index {
  @StorageLink('RNOHCoreContext') private rnohCoreContext: RNOHCoreContext | undefined = undefined
  @State shouldShow: boolean = false
  private logger!: RNOHLogger

  private context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
  private windowClass = this.context.windowStage.getMainWindowSync();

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
              SLIDER_TYPE
            ]
          },
          initialProps: { "foo": "bar" } as Record<string, string>,
          appKey: "xstreamingOh", // 需要与RN工程中AppRegistry.registerComponent注册的appName保持一致，否则会导致白屏
          wrappedCustomRNComponentBuilder: wrappedCustomRNComponentBuilder,
          onSetUp: (rnInstance) => {
            rnInstance.enableFeatureFlag("ENABLE_RN_INSTANCE_CLEAN_UP")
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
      }
    }
    .height('100%')
    .width('100%')
  }
}