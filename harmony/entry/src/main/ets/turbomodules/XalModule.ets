import { AnyThreadTurboModule, AnyThreadTurboModuleContext } from '@rnoh/react-native-openharmony/ts';
import { TM } from '@rnoh/react-native-openharmony/generated/ts';
import { batteryInfo } from '@kit.BasicServicesKit';

import BleControllerManager from '../core/controller/BleControllerManager';
import { gamepadManager } from '../service/input/GamepadManager';
import { sensorInputService } from '../service/input/SensorInputService';

import { XalManager, createXalManager } from 'libxal_oh_rs.so';

export class XalModule extends AnyThreadTurboModule implements TM.RTNXal.Spec {

  private readonly TAG = 'XalModule';

  private xalManager: XalManager

  constructor(ctx: AnyThreadTurboModuleContext) {
    super(ctx);
  }

  // add(a: number, b: number): Promise<number> {
  //   this.ctx.rnInstance.emitDeviceEvent("clickMarqueeEvent", { params: { age: 18 } })
  //   return Promise.resolve(a + b);
  // }

  private static pollNewControllerTimerId: number | undefined = undefined;

  async initBle(): Promise<void> {
    console.log(this.TAG, 'initBle');
    BleControllerManager.start(this.ctx.uiAbilityContext);

    setTimeout(() => {
      BleControllerManager.attachGameStreamContext(this.ctx.rnInstance);
    }, 3000);
  }

  // 控制器获得焦点
  focus() {
    focusControl.requestFocus("controller")
  }

  startUsb() {
    gamepadManager.startUsbDriver();
  }

  setNativeGamepadMode(enabled: boolean) {
    gamepadManager.setNativeUsbInputMode(enabled);
  }

  setKeepScreenOn(enabled: boolean) {
    try {
      const windowClass = this.ctx.uiAbilityContext.windowStage.getMainWindowSync();
      windowClass.setWindowKeepScreenOn(enabled)
        .then(() => {
          console.log(this.TAG, `setKeepScreenOn success enabled=${enabled}`);
        })
        .catch((error: Error) => {
          console.error(this.TAG, `setKeepScreenOn failed enabled=${enabled}`, error);
        });
    } catch (error) {
      console.error(this.TAG, `setKeepScreenOn exception enabled=${enabled}`, error);
    }
  }

  getBatteryLevel(): Promise<number> {
    const batteryLevel = Number(batteryInfo.batterySOC);
    console.log(this.TAG, `getBatteryLevel batterySOC=${batteryInfo.batterySOC}, parsed=${batteryLevel}`);
    if (!Number.isFinite(batteryLevel)) {
      return Promise.resolve(-1);
    }
    return Promise.resolve(Math.max(0, Math.min(100, Math.round(batteryLevel))));
  }

  stopUsb() {
    gamepadManager.stopAllVibration();
    gamepadManager.stopUsbDriver();
  }

  startSensor(sensitivityX: number, sensitivityY: number) {
    sensorInputService.start(this.ctx.rnInstance, sensitivityX, sensitivityY);
  }

  stopSensor() {
    sensorInputService.stop();
  }

  // USB发送指令
  async sendCommand(
    lowFreqMotor: number,
    highFreqMotor: number,
    leftTriggerMotor: number,
    rightTriggerMotor: number,
  ): Promise<void> {
    const low = this.scaleRumbleValue(lowFreqMotor);
    const high = this.scaleRumbleValue(highFreqMotor);
    const leftTrigger = this.scaleRumbleValue(leftTriggerMotor);
    const rightTrigger = this.scaleRumbleValue(rightTriggerMotor);
    gamepadManager.handleRumble(0, low, high);
    gamepadManager.handleRumbleTriggers(0, leftTrigger, rightTrigger);
  }

  private scaleRumbleValue(value: number): number {
    if (!Number.isFinite(value) || value <= 0) {
      return 0;
    }
    return Math.max(0, Math.min(65535, Math.floor(value * 2)));
  }

  initXal(): void {
    this.xalManager = createXalManager();
  }

  nextUuid(): Promise<string> {
    if (!this.xalManager) return Promise.resolve("");

    const uuid: string = this.xalManager.nextUuid();
    return Promise.resolve(uuid);
  }

  getKeyX(): Promise<string> {
    console.log(this.TAG, "getKeyX1111:", this.xalManager);
    if (!this.xalManager) return Promise.resolve("");

    const keyX: string = this.xalManager.getKeyX();
    console.log(this.TAG, "getKeyX:", keyX);

    return Promise.resolve(keyX);
  }

  getKeyY(): Promise<string> {
    if (!this.xalManager) return Promise.resolve("");

    const keyY: string = this.xalManager.getKeyY();
    return Promise.resolve(keyY);
  }

  sign(url: string, authorization: string, body: string): Promise<string> {
    if (!this.xalManager) return Promise.resolve("");

    const signature: string = this.xalManager.sign(url, authorization, body);
    return Promise.resolve(signature);
  }

  getCodeChallenge(): Promise<string> {
    if (!this.xalManager) return Promise.resolve("");

    console.log(this.TAG, "getCodeChallenge000:", this.xalManager.getCodeChallenge)
    const challenge: string = this.xalManager.getCodeChallenge();
    console.log(this.TAG, "getCodeChallenge:", challenge)
    return Promise.resolve(challenge);
  }

  getRandomState(): Promise<string> {
    if (!this.xalManager) return Promise.resolve("");

    const state: string = this.xalManager.getRandomState();
    return Promise.resolve(state);
  }
}
