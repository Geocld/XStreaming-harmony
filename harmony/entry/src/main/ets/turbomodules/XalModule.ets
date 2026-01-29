import { AnyThreadTurboModule, AnyThreadTurboModuleContext } from '@rnoh/react-native-openharmony/ts';
import { TM } from '@rnoh/react-native-openharmony/generated/ts';
import { promptAction } from '@kit.ArkUI';

import BleControllerManager from '../core/controller/BleControllerManager';
import { usbManager } from '@kit.BasicServicesKit';
import { Limelight } from '../core/LimelightConstants';

import { XalManager, createXalManager } from 'libxal_oh_rs.so';

interface UsbReportData {
  buttonFlags: number;
  leftTrigger: number;
  rightTrigger: number;
  leftStickX: number;
  leftStickY: number;
  rightStickX: number;
  rightStickY: number;
}

export class XalModule extends AnyThreadTurboModule implements TM.RTNXal.Spec {

  private readonly TAG = 'XalModule';

  private xalManager: XalManager

  private deviceUsb: usbManager.USBDevice | null = null;
  private devicePipe: usbManager.USBDevicePipe | null = null;
  private usbDeviceGameType: number = -1;
  private interface: usbManager.USBInterface | null = null;
  private usbEndpointOut: usbManager.USBEndpoint | null = null;
  private usbEndpointIn: usbManager.USBEndpoint | null = null;
  private initUsbSuccess: boolean = false;
  private stopped: boolean = true;
  private seqNum: number = 0;

  // 传输到RN的数据
  private buttonFlags: number = 0;
  private leftTrigger: number = 0;
  private rightTrigger: number = 0;
  private leftStickX: number = 0;
  private leftStickY: number = 0;
  private rightStickX: number = 0;
  private rightStickY: number = 0;

  private SUPPORTED_VENDORS = [
    // xbox 360
    0x0079, // GPD Win 2
    0x044f, // Thrustmaster
    0x045e, // Microsoft
    0x046d, // Logitech
    0x056e, // Elecom
    0x06a3, // Saitek
    0x0738, // Mad Catz
    0x07ff, // Mad Catz
    0x0e6f, // Unknown
    0x0f0d, // Hori
    0x1038, // SteelSeries
    0x11c9, // Nacon
    0x1209, // Ardwiino
    0x12ab, // Unknown
    0x1430, // RedOctane
    0x146b, // BigBen
    0x1532, // Razer Sabertooth
    0x15e4, // Numark
    0x162e, // Joytech
    0x1689, // Razer Onza
    0x1949, // Lab126 (Amazon Luna)
    0x1bad, // Harmonix
    0x20d6, // PowerA
    0x24c6, // PowerA
    0x2f24, // GameSir
    0x2dc8, // 8BitDo
    0x413d, // GameSir（old）、墨将彩虹
    0x3537, // GameSir

    // xbox one
    0x045e, // Microsoft
    0x0738, // Mad Catz
    0x0e6f, // PDP
    0x0f0d, // Hori
    0x1532, // Razer Wildcat
    0x20d6, // BDA
    0x24c6, // PowerA
    0x2e24, // Hyperkin
    0x044f, // Thrustmaster
    0x10f5, // Turtle Beach
    0x3285, // Nacon
    0x2dc8, // 8BitDo
    0x2e95, // SCUF
    0x294b, // Snakebyte
    0x2c16,  // Priferential
    0x0b05, // ASUS
  ]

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
    this.usbStart(true);
  }

  private async usbStart(usbGamepadPass: boolean) : Promise<void> {
    let devicesList: Array<usbManager.USBDevice> = usbManager.getDevices();
    if (!devicesList || devicesList.length == 0) {
      console.log(this.TAG, `device list is empty`);
      promptAction.showToast({ message: '未找到USB设备' })
      return;
    }
    this.deviceUsb= devicesList[0];
    if(!usbGamepadPass){
      if(!this.SUPPORTED_VENDORS.includes(this.deviceUsb.vendorId)){
        promptAction.showToast({ message: '该设备不支持USB驱动' });
        return
      }
    }
    let right: boolean = usbManager.hasRight(this.deviceUsb.name);
    if (right) {
      const ok = await this.usbInit();
      if (ok) {
        this.initUsbSuccess=true
        console.info(this.TAG, '进入USB驱动模式');
        promptAction.showToast({ message: '进入USB驱动模式' });
      } else {
        this.initUsbSuccess=false
        console.error(this.TAG, 'USB 控制器初始化失败');
      }
      return
    }

    // 请求权限
    usbManager.requestRight(this.deviceUsb.name).then(async ret => {
      console.log(`requestRight = ${ret}`);
      if(!ret){
        return
      }
      const ok = await this.usbInit();
      if (ok) {
        console.info(this.TAG, 'USB 初始化完成');
        this.initUsbSuccess=true
        promptAction.showToast({ message: '进入USB驱动模式' });
      } else {
        this.initUsbSuccess=false
        console.error(this.TAG, 'USB 初始化失败');
      }
    })
  }

  private async usbInit(): Promise<boolean> {
    try {
      // 1. 连接设备
      this.devicePipe = usbManager.connectDevice(this.deviceUsb);
      // 2. 基本能力检查
      const intf0 = this.deviceUsb?.configs?.[0]?.interfaces?.[0];
      if(intf0 === undefined) {
        return false
      }
      // 目前只支持xbx控制器
      // xbox360
      if (intf0.subClass === 93 && intf0.clazz === 255 && intf0.protocol === 1) {
        this.usbDeviceGameType = 0;
      }
      // XboxOne
      if (intf0.subClass === 71 && intf0.clazz === 255 && intf0.protocol === 208) {
        this.usbDeviceGameType = 1;
      }
      // const vid = this.deviceUsb?.vendorId;
      // const pid = this.deviceUsb?.productId;
      //ds4
      // if (vid === 1356 && (pid === 2508 || pid === 1476)) {
      //   this.usbDeviceGameType = 2;
      // }
      // //ds5
      // if (vid === 1356 && (pid === 3302 || pid === 3570)) {
      //   this.usbDeviceGameType = 3;
      // }
      // //ds5 雷蛇v3pro 4133是pc有线 4134是无线ps 4132是有线ps
      // if (vid === 5426 && (pid === 4132 || pid === 4134)) {
      //   this.usbDeviceGameType = 3;
      // }

      if (this.usbDeviceGameType == -1) {
        promptAction.showToast({ message: '该设备不支持USB驱动' });
        return false;
      }

      // 3. 接管所有接口
      for (const config of this.deviceUsb!.configs) {
        for (const intf of config.interfaces) {
          console.info(this.TAG, '接口 ID:', intf.id, '类型:', intf.subClass);
          // this.deviceInfo = `接口 ID:${intf.id} 类型:${intf.subClass}`;
          const res = usbManager.claimInterface(this.devicePipe, intf, true);

          if (res !== 0) {
            promptAction.showToast({ message: '驱动接管失败！' + res });
            return false;
          }
        }
      }
      // 4. 查找输入/输出端点
      if(!this.interface){
        this.interface = this.deviceUsb!.configs[0].interfaces[0];
      }
      for (const endpt of this.interface.endpoints) {
        if (endpt.direction === usbManager.USBRequestDirection.USB_REQUEST_DIR_TO_DEVICE) {
          if (!this.usbEndpointOut) this.usbEndpointOut = endpt;
        } else if (endpt.direction === usbManager.USBRequestDirection.USB_REQUEST_DIR_FROM_DEVICE) {
          if (!this.usbEndpointIn) this.usbEndpointIn = endpt;
        }
      }
      if (!this.usbEndpointIn || !this.usbEndpointOut) {
        promptAction.showToast({ message: '没找到输入/输出端口！' });
        return false;
      }

      this.stopped = false
      this.startReadLoop()
      return true;
    } catch (err) {
      console.error(this.TAG, `usbInit 出错: ${err}`);
      promptAction.showToast({ message: 'USB 初始化异常' });
      return false;
    }
  }

  private setButtonFlag(buttonFlag: number, a: number) {
    if (a !== 0) {
      this.buttonFlags |= buttonFlag;
    } else {
      this.buttonFlags &= ~buttonFlag;
    }
  }

  // 持续读取usb设备数据
  private async startReadLoop() {
    const buffer = new Uint8Array(64);
    while (!this.stopped) {
      const start = Date.now();
      let res = await usbManager.bulkTransfer(
        this.devicePipe,
        this.usbEndpointIn,
        buffer,
        3000
      );
      if (res == 0) {
        res = -1;
      }
      if (res == -1 && Date.now() - start < 1000) {
        console.warn('Detected device I/O error');
        this.stopUsb();
        console.info(this.TAG, 'Usb:stop');
        return
      }
      // console.log(this.TAG, 'usb->data:' + JSON.stringify(buffer.subarray(0, res)))

      // 以下是one协议
      if (this.usbDeviceGameType === 1) {
        const b0 = buffer[4];
        const b1 = buffer[5];

        // const A = (b0 & 0x10) !== 0;
        // const B = (b0 & 0x20) !== 0;
        // const X = (b0 & 0x40) !== 0;
        // const Y = (b0 & 0x80) !== 0;
        //
        //
        // const Select = (b0 & 0x08) !== 0;
        // const Start = (b0 & 0x04) !== 0;
        //
        // const LB = (b1 & 0x10) !== 0;
        // const RB = (b1 & 0x20) !== 0;
        //
        // const L3 = (b1 & 0x40) !== 0;
        // const R3 = (b1 & 0x80) !== 0;
        //
        // const Up = (b1 & 0x01) !== 0;
        // const Down = (b1 & 0x02) !== 0;
        // const Left = (b1 & 0x04) !== 0;
        // const Right = (b1 & 0x08) !== 0;

        this.setButtonFlag(Limelight.ButtonFlags.A, b0 & 0x10);
        this.setButtonFlag(Limelight.ButtonFlags.B, b0 & 0x20);
        this.setButtonFlag(Limelight.ButtonFlags.X, b0 & 0x40);
        this.setButtonFlag(Limelight.ButtonFlags.Y, b0 & 0x80);
        this.setButtonFlag(Limelight.ButtonFlags.Back, b0 & 0x08);
        this.setButtonFlag(Limelight.ButtonFlags.Play, b0 & 0x04);
        this.setButtonFlag(Limelight.ButtonFlags.LB, b1 & 0x10);
        this.setButtonFlag(Limelight.ButtonFlags.RB, b1 & 0x20);
        this.setButtonFlag(Limelight.ButtonFlags.LS, b1 & 0x40);
        this.setButtonFlag(Limelight.ButtonFlags.RS, b1 & 0x80);
        this.setButtonFlag(Limelight.ButtonFlags.Up, b1 & 0x01);
        this.setButtonFlag(Limelight.ButtonFlags.Down, b1 & 0x02);
        this.setButtonFlag(Limelight.ButtonFlags.Left, b1 & 0x04);
        this.setButtonFlag(Limelight.ButtonFlags.Right, b1 & 0x08);

        // console.log(this.TAG, `Buttons: A=${A} B=${B} X=${X} Y=${Y} LB=${LB} RB=${RB} Select=${Select} Start=${Start} L3=${L3} R3=${R3} UP=${Up} DOWN=${Down} LEFT=${Left} RIGHT=${Right}`);

        const dataView = new DataView(buffer.buffer, buffer.byteOffset, buffer.byteLength);
        const leftTriggerRaw = dataView.getUint16(6, true);  // 读取第6和7字节，true为小端字节序
        const rightTriggerRaw = dataView.getUint16(8, true);

        const leftTrigger = leftTriggerRaw / 1023;
        const rightTrigger = rightTriggerRaw / 1023;

        this.leftTrigger = leftTrigger;
        this.rightTrigger = rightTrigger;

        // console.log(this.TAG, `leftTrigger=${leftTrigger}, rightTrigger=${rightTrigger}`);

        const leftStickXraw = dataView.getInt16(10, true);
        const leftStickYraw = dataView.getInt16(12, true);

        const rightStickXraw = dataView.getInt16(14, true);
        const rightStickYraw = dataView.getInt16(16, true);

        const leftStickX = leftStickXraw / 32767;
        const leftStickY = -leftStickYraw / 32767;

        const rightStickX = rightStickXraw / 32767;
        const rightStickY = -rightStickYraw / 32767;

        // console.log(this.TAG, `leftStickX=${leftStickX}, leftStickY=${leftStickY}`);
        // console.log(this.TAG, `rightStickX=${rightStickX}, rightStickY=${rightStickY}`);
        this.leftStickX = leftStickX;
        this.leftStickY = leftStickY;
        this.rightStickX = rightStickX;
        this.rightStickY = rightStickY;

        const params: UsbReportData = {
          buttonFlags: this.buttonFlags,
          leftTrigger: this.leftTrigger,
          rightTrigger: this.rightTrigger,
          leftStickX: this.leftStickX,
          leftStickY: this.leftStickY,
          rightStickX: this.rightStickX,
          rightStickY: this.rightStickY
        }

        this.ctx.rnInstance.emitDeviceEvent("UsbGamepadReport", { params })
      }

      // 360
      if (this.usbDeviceGameType === 0) {
        const b0 = buffer[2];
        const b1 = buffer[3];

        // const L3 = (b0 & 0x40) !== 0;
        // const R3 = (b0 & 0x80) !== 0;
        //
        // const Select = (b0 & 0x20) !== 0;
        // const Start = (b0 & 0x10) !== 0;
        //
        // const Up = (b0 & 0x01) !== 0;
        // const Down = (b0 & 0x02) !== 0;
        // const Left = (b0 & 0x04) !== 0;
        // const Right = (b0 & 0x08) !== 0;
        //
        // const A = (b1 & 0x10) !== 0;
        // const B = (b1 & 0x20) !== 0;
        // const X = (b1 & 0x40) !== 0;
        // const Y = (b1 & 0x80) !== 0;
        //
        // const LB = (b1 & 0x01) !== 0;
        // const RB = (b1 & 0x02) !== 0;

        // console.log(this.TAG, `Buttons: A=${A} B=${B} X=${X} Y=${Y} LB=${LB} RB=${RB} Select=${Select} Start=${Start} L3=${L3} R3=${R3} UP=${Up} DOWN=${Down} LEFT=${Left} RIGHT=${Right}`);
        this.setButtonFlag(Limelight.ButtonFlags.A, b1 & 0x10);
        this.setButtonFlag(Limelight.ButtonFlags.B, b1 & 0x20);
        this.setButtonFlag(Limelight.ButtonFlags.X, b1 & 0x40);
        this.setButtonFlag(Limelight.ButtonFlags.Y, b1 & 0x80);
        this.setButtonFlag(Limelight.ButtonFlags.Back, b0 & 0x20);
        this.setButtonFlag(Limelight.ButtonFlags.Play, b0 & 0x10);
        this.setButtonFlag(Limelight.ButtonFlags.LB, b1 & 0x01);
        this.setButtonFlag(Limelight.ButtonFlags.RB, b1 & 0x02);
        this.setButtonFlag(Limelight.ButtonFlags.LS, b0 & 0x40);
        this.setButtonFlag(Limelight.ButtonFlags.RS, b0 & 0x80);
        this.setButtonFlag(Limelight.ButtonFlags.Up, b0 & 0x01);
        this.setButtonFlag(Limelight.ButtonFlags.Down, b0 & 0x02);
        this.setButtonFlag(Limelight.ButtonFlags.Left, b0 & 0x04);
        this.setButtonFlag(Limelight.ButtonFlags.Right, b0 & 0x08);

        const b2 = buffer[4];
        const b3 = buffer[5];

        const leftTrigger = b2 / 255;
        const rightTrigger = b3 / 255;

        this.leftTrigger = leftTrigger;
        this.rightTrigger = rightTrigger;

        // console.log(this.TAG, `leftTrigger=${leftTrigger}, rightTrigger=${rightTrigger}`);
        const dataView = new DataView(buffer.buffer, buffer.byteOffset, buffer.byteLength);
        const leftStickXraw = dataView.getInt16(6, true);
        const leftStickYraw = dataView.getInt16(8, true);

        const rightStickXraw = dataView.getInt16(10, true);
        const rightStickYraw = dataView.getInt16(12, true);

        const leftStickX = leftStickXraw / 32767;
        const leftStickY = -(leftStickYraw + 1) / 32767;

        const rightStickX = rightStickXraw / 32767;
        const rightStickY = -(rightStickYraw + 1) / 32767;

        // console.log(this.TAG, `leftStickX=${leftStickX}, leftStickY=${leftStickY}`);
        // console.log(this.TAG, `rightStickX=${rightStickX}, rightStickY=${rightStickY}`);

        this.leftStickX = leftStickX;
        this.leftStickY = leftStickY;
        this.rightStickX = rightStickX;
        this.rightStickY = rightStickY;

        const params: UsbReportData = {
          buttonFlags: this.buttonFlags,
          leftTrigger: this.leftTrigger,
          rightTrigger: this.rightTrigger,
          leftStickX: this.leftStickX,
          leftStickY: this.leftStickY,
          rightStickX: this.rightStickX,
          rightStickY: this.rightStickY
        }

        this.ctx.rnInstance.emitDeviceEvent("UsbGamepadReport", { params })

      }

    }
  }

  stopUsb() {
    // 释放接口
    try {
      if (this.devicePipe) {
        usbManager.releaseInterface(this.devicePipe, this.interface);
        usbManager.closePipe(this.devicePipe);
      }

      this.stopped = true;
      this.usbDeviceGameType = -1;
    } catch {}
  }

  // USB发送指令
  async sendCommand(
    lowFreqMotor: number,
    highFreqMotor: number,
    leftTriggerMotor: number,
    rightTriggerMotor: number,
  ): Promise<void> {

    let data = new Uint8Array([]);
    if (this.usbDeviceGameType === 0) {
      // 360 protocol
      data = new Uint8Array([
        0x00,
        0x08,
        0x00,
        (lowFreqMotor >> 8) & 0xFF,
        (highFreqMotor >> 8) & 0xFF,
        0x00,
        0x00,
        0x00
      ]);
    } else if (this.usbDeviceGameType === 1) {
      data = new Uint8Array([
        0x09, 0x00, this.seqNum & 0xFF, 0x09, 0x00,
        0x0F,
        (leftTriggerMotor >> 9) & 0xFF,
        (rightTriggerMotor >> 9) & 0xFF,
        (lowFreqMotor >> 9) & 0xFF,
        (highFreqMotor >> 9) & 0xFF,
        0xFF, 0x00, 0xFF
      ]);
      this.seqNum = (this.seqNum + 1) & 0xFF;
    }

    try {
      const dataLength: number = await usbManager.bulkTransfer(
        this.devicePipe,
        this.usbEndpointOut,
        data,
        15000
      );
      if (dataLength >= 0) {
        console.info(this.TAG, `usb write result length: ${dataLength}`);
      } else {
        console.error(this.TAG, 'usb write failed');
      }
    } catch (err) {
      console.error(this.TAG, `usb write error: ${err}`);
    }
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
