import { ble } from '@kit.ConnectivityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Limelight } from '../LimelightConstants';
import { clampInt, makeArrayBuffer, uint8ArrayToHex } from '../utils';
import AbstractControllerDriver from './AbstractControllerDriver';


export class XboxOneBleDriver extends AbstractControllerDriver {

  private readonly client: ble.GattClientDevice;

  private buttonFlags: number = 0;
  private leftTrigger: number = 0;
  private rightTrigger: number = 0;
  private leftStickX: number = 0;
  private leftStickY: number = 0;
  private rightStickX: number = 0;
  private rightStickY: number = 0;

  constructor(id: string, name: string, client: ble.GattClientDevice) {
    super(id, name);
    this.client = client;
  }

  override async init(): Promise<void> {
    await super.init();
    const services = await this.client.getServices();
    for (let s of services) {
      for (let c of s.characteristics) {
        if (c.properties === undefined) {
          continue;
        }
        if (c.properties.notify) {
          await this.client.setCharacteristicChangeNotification(c, true);
        }
      }
    }
    this.client.on('BLECharacteristicChange', char => {
      try {
        this.handleCharacteristicChange(char);
      } catch (e) {
        const err = e as Error;
        hilog.warn(0x0, 'XboxBleDriver', `Failed to handle char change ${err.name}: ${err.message}\nstack trace:\n${err.stack}`);
      }
    });
  }

  override async shutdown(): Promise<void> {
    await super.shutdown();
    try {
      this.client.disconnect();
      this.client.close();
    } catch (e) {
      const err = e as Error;
      hilog.warn(0x0, 'XboxBleDriver', `Failed to gracefully shutdown client ${err.name}: ${err.message}\nstack trace:\n${err.stack}`);
    }
  }

  private handleCharacteristicChange(char: ble.BLECharacteristic) {
    hilog.debug(0x0, 'XboxBleDriver', `got char change value ${uint8ArrayToHex(new Uint8Array(char.characteristicValue))} ${JSON.stringify(char)}`);
    this.handleHidReport(new Uint8Array(char.characteristicValue));
    // switch (char.characteristicUuid) {
    //   case '00002A4D-0000-1000-8000-00805F9B34FB': {
    //     /* hid report */
    //     this.handleHidReport(new Uint8Array(char.characteristicValue));
    //     break;
    //   }
    //   case '00002A19-0000-1000-8000-00805F9B34FB': {
    //     /* hid report */
    //     this.handleHidReport(new Uint8Array(char.characteristicValue));
    //     break;
    //   }
    //   default: {
    //     hilog.warn(0x0, 'XboxBleDriver', `uncovered characteristic change ${char.characteristicUuid}`);
    //     break;
    //   }
    // }
  }

  /**
   HID report map

   0x05, 0x01,        // Usage Page (Generic Desktop Ctrls)
   0x09, 0x05,        // Usage (Game Pad)
   0xA1, 0x01,        // Collection (Application)
   0x85, 0x01,        //   Report ID (1)
   0x09, 0x01,        //   Usage (Pointer)
   0xA1, 0x00,        //   Collection (Physical)
   0x09, 0x30,        //     Usage (X)
   0x09, 0x31,        //     Usage (Y)
   0x15, 0x00,        //     Logical Minimum (0)
   0x27, 0xFF, 0xFF, 0x00, 0x00,  //     Logical Maximum (65534)
   0x95, 0x02,        //     Report Count (2)
   0x75, 0x10,        //     Report Size (16)
   0x81, 0x02,        //     Input (Data,Var,Abs,No Wrap,Linear,Preferred State,No Null Position)
   0xC0,              //   End Collection
   0x09, 0x01,        //   Usage (Pointer)
   0xA1, 0x00,        //   Collection (Physical)
   0x09, 0x32,        //     Usage (Z)
   0x09, 0x35,        //     Usage (Rz)
   0x15, 0x00,        //     Logical Minimum (0)
   0x27, 0xFF, 0xFF, 0x00, 0x00,  //     Logical Maximum (65534)
   0x95, 0x02,        //     Report Count (2)
   0x75, 0x10,        //     Report Size (16)
   0x81, 0x02,        //     Input (Data,Var,Abs,No Wrap,Linear,Preferred State,No Null Position)
   0xC0,              //   End Collection
   0x05, 0x02,        //   Usage Page (Sim Ctrls)
   0x09, 0xC5,        //   Usage (Brake)
   0x15, 0x00,        //   Logical Minimum (0)
   0x26, 0xFF, 0x03,  //   Logical Maximum (1023)
   0x95, 0x01,        //   Report Count (1)
   0x75, 0x0A,        //   Report Size (10)
   0x81, 0x02,        //   Input (Data,Var,Abs,No Wrap,Linear,Preferred State,No Null Position)
   0x15, 0x00,        //   Logical Minimum (0)
   0x25, 0x00,        //   Logical Maximum (0)
   0x75, 0x06,        //   Report Size (6)
   0x95, 0x01,        //   Report Count (1)
   0x81, 0x03,        //   Input (Const,Var,Abs,No Wrap,Linear,Preferred State,No Null Position)
   0x05, 0x02,        //   Usage Page (Sim Ctrls)
   0x09, 0xC4,        //   Usage (Accelerator)
   0x15, 0x00,        //   Logical Minimum (0)
   0x26, 0xFF, 0x03,  //   Logical Maximum (1023)
   0x95, 0x01,        //   Report Count (1)
   0x75, 0x0A,        //   Report Size (10)
   0x81, 0x02,        //   Input (Data,Var,Abs,No Wrap,Linear,Preferred State,No Null Position)
   0x15, 0x00,        //   Logical Minimum (0)
   0x25, 0x00,        //   Logical Maximum (0)
   0x75, 0x06,        //   Report Size (6)
   0x95, 0x01,        //   Report Count (1)
   0x81, 0x03,        //   Input (Const,Var,Abs,No Wrap,Linear,Preferred State,No Null Position)
   0x05, 0x01,        //   Usage Page (Generic Desktop Ctrls)
   0x09, 0x39,        //   Usage (Hat switch)
   0x15, 0x01,        //   Logical Minimum (1)
   0x25, 0x08,        //   Logical Maximum (8)
   0x35, 0x00,        //   Physical Minimum (0)
   0x46, 0x3B, 0x01,  //   Physical Maximum (315)
   0x66, 0x14, 0x00,  //   Unit (System: English Rotation, Length: Centimeter)
   0x75, 0x04,        //   Report Size (4)
   0x95, 0x01,        //   Report Count (1)
   0x81, 0x42,        //   Input (Data,Var,Abs,No Wrap,Linear,Preferred State,Null State)
   0x75, 0x04,        //   Report Size (4)
   0x95, 0x01,        //   Report Count (1)
   0x15, 0x00,        //   Logical Minimum (0)
   0x25, 0x00,        //   Logical Maximum (0)
   0x35, 0x00,        //   Physical Minimum (0)
   0x45, 0x00,        //   Physical Maximum (0)
   0x65, 0x00,        //   Unit (None)
   0x81, 0x03,        //   Input (Const,Var,Abs,No Wrap,Linear,Preferred State,No Null Position)
   0x05, 0x09,        //   Usage Page (Button)
   0x19, 0x01,        //   Usage Minimum (0x01)
   0x29, 0x0F,        //   Usage Maximum (0x0F)
   0x15, 0x00,        //   Logical Minimum (0)
   0x25, 0x01,        //   Logical Maximum (1)
   0x75, 0x01,        //   Report Size (1)
   0x95, 0x0F,        //   Report Count (15)
   0x81, 0x02,        //   Input (Data,Var,Abs,No Wrap,Linear,Preferred State,No Null Position)
   0x15, 0x00,        //   Logical Minimum (0)
   0x25, 0x00,        //   Logical Maximum (0)
   0x75, 0x01,        //   Report Size (1)
   0x95, 0x01,        //   Report Count (1)
   0x81, 0x03,        //   Input (Const,Var,Abs,No Wrap,Linear,Preferred State,No Null Position)
   0x05, 0x0C,        //   Usage Page (Consumer)
   0x0A, 0xB2, 0x00,  //   Usage (Record)
   0x15, 0x00,        //   Logical Minimum (0)
   0x25, 0x01,        //   Logical Maximum (1)
   0x95, 0x01,        //   Report Count (1)
   0x75, 0x01,        //   Report Size (1)
   0x81, 0x02,        //   Input (Data,Var,Abs,No Wrap,Linear,Preferred State,No Null Position)
   0x15, 0x00,        //   Logical Minimum (0)
   0x25, 0x00,        //   Logical Maximum (0)
   0x75, 0x07,        //   Report Size (7)
   0x95, 0x01,        //   Report Count (1)
   0x81, 0x03,        //   Input (Const,Var,Abs,No Wrap,Linear,Preferred State,No Null Position)
   0x05, 0x0F,        //   Usage Page (PID Page)
   0x09, 0x21,        //   Usage (0x21)
   0x85, 0x03,        //   Report ID (3)
   0xA1, 0x02,        //   Collection (Logical)
   0x09, 0x97,        //     Usage (0x97)
   0x15, 0x00,        //     Logical Minimum (0)
   0x25, 0x01,        //     Logical Maximum (1)
   0x75, 0x04,        //     Report Size (4)
   0x95, 0x01,        //     Report Count (1)
   0x91, 0x02,        //     Output (Data,Var,Abs,No Wrap,Linear,Preferred State,No Null Position,Non-volatile)
   0x15, 0x00,        //     Logical Minimum (0)
   0x25, 0x00,        //     Logical Maximum (0)
   0x75, 0x04,        //     Report Size (4)
   0x95, 0x01,        //     Report Count (1)
   0x91, 0x03,        //     Output (Const,Var,Abs,No Wrap,Linear,Preferred State,No Null Position,Non-volatile)
   0x09, 0x70,        //     Usage (0x70)
   0x15, 0x00,        //     Logical Minimum (0)
   0x25, 0x64,        //     Logical Maximum (100)
   0x75, 0x08,        //     Report Size (8)
   0x95, 0x04,        //     Report Count (4)
   0x91, 0x02,        //     Output (Data,Var,Abs,No Wrap,Linear,Preferred State,No Null Position,Non-volatile)
   0x09, 0x50,        //     Usage (0x50)
   0x66, 0x01, 0x10,  //     Unit (System: SI Linear, Time: Seconds)
   0x55, 0x0E,        //     Unit Exponent (-2)
   0x15, 0x00,        //     Logical Minimum (0)
   0x26, 0xFF, 0x00,  //     Logical Maximum (255)
   0x75, 0x08,        //     Report Size (8)
   0x95, 0x01,        //     Report Count (1)
   0x91, 0x02,        //     Output (Data,Var,Abs,No Wrap,Linear,Preferred State,No Null Position,Non-volatile)
   0x09, 0xA7,        //     Usage (0xA7)
   0x15, 0x00,        //     Logical Minimum (0)
   0x26, 0xFF, 0x00,  //     Logical Maximum (255)
   0x75, 0x08,        //     Report Size (8)
   0x95, 0x01,        //     Report Count (1)
   0x91, 0x02,        //     Output (Data,Var,Abs,No Wrap,Linear,Preferred State,No Null Position,Non-volatile)
   0x65, 0x00,        //     Unit (None)
   0x55, 0x00,        //     Unit Exponent (0)
   0x09, 0x7C,        //     Usage (0x7C)
   0x15, 0x00,        //     Logical Minimum (0)
   0x26, 0xFF, 0x00,  //     Logical Maximum (255)
   0x75, 0x08,        //     Report Size (8)
   0x95, 0x01,        //     Report Count (1)
   0x91, 0x02,        //     Output (Data,Var,Abs,No Wrap,Linear,Preferred State,No Null Position,Non-volatile)
   0xC0,              //   End Collection
   0xC0,              // End Collection

   // 283 bytes
   */

  /**
   * Collection Application Input
   *    0       1       2       3       4       5       6       7
   *    +-------+-------+-------+-------+-------+-------+-------+-------+
   *    |  X 0-65534    |       Y       |       Z       |      Rz       |
   *    +-------+-------+-------+-------+-------+-------+-------+-------+
   *    8       9       10      11      12      13      14      15
   *    +-------+-------+-------+-------+-------+-------+-------+-------+
   *    | Break 0-1023  | Accel 0-1023  |Hat----|  Button  Record|------|
   *    +-------+-------+-------+-------+-------+-------+-------+-------+
   */

  /**
   * @see https://github.com/ricardoquesada/bluepad32/blob/main/src/components/bluepad32/parser/uni_hid_parser_xboxone.c
   *
   * Collection Logical Output
   *    0       1       2       3       4       5       6       7
   *    +-------+-------+-------+-------+-------+-------+-------+-------+
   *    |actu0000 maglt | magrt | magst | magwk |dur10ms|sta10ms| loop  |
   *    +-------+-------+-------+-------+-------+-------+-------+-------+
   *
   * * actu :: actuator mask of 4 bits
   *    lsb |> weak | strong | trigger right | trigger left <| msb
   * * magxx :: magnitude ranging [0,100]
   *    * lt :: left trigger
   *    * rt :: right trigger
   *    * st :: strong motor
   *    * wk :: weak motor
   * * dur10ms :: duration ranging [0,255] in 1e-2s
   * * sta10ms :: starting delay ranging [0,255] in 1e-2s
   * * loop :: loop count ranging [0,255]
   *
   * According to [bluepad32](https://github.com/ricardoquesada/bluepad32/blob/main/src/components/bluepad32/parser/uni_hid_parser_xboxone.c#L672)
   * we want dur10ms=255 loop=25 to rumble as long as the Xbox controller can correctly handle.
   */

  /**
   * @param value
   * @returns
   * @see https://github.com/asukiaaa/arduino-XboxControllerNotificationParser/blob/master/src/XboxControllerNotificationParser.cpp
   */
  private async handleHidReport(value: Uint8Array) : Promise<void> {
    hilog.debug(0x0, 'XboxBleDriver', 'handleHidReport')
    this.buttonFlags = 0;
    enum ButtonsIndex {
      Dpad    = 12,
      Main    = 13,
      Center  = 14,
      Share   = 15,
    };
    {
      enum DpadButtons {
        Up        = 0x01,
        UpRight   = 0x02,
        Right     = 0x03,
        DownRight = 0x04,
        Down      = 0x05,
        DownLeft  = 0x06,
        Left      = 0x07,
        UpLeft    = 0x08,
      };
      const dpad = value[ButtonsIndex.Dpad] as DpadButtons;
      if (dpad === DpadButtons.Up || dpad === DpadButtons.UpLeft || dpad === DpadButtons.UpRight) {
        this.buttonFlags |= Limelight.ButtonFlags.Up;
      }
      if (dpad === DpadButtons.Right || dpad === DpadButtons.UpRight || dpad === DpadButtons.DownRight) {
        this.buttonFlags |= Limelight.ButtonFlags.Right;
      }
      if (dpad === DpadButtons.Down || dpad === DpadButtons.DownLeft || dpad === DpadButtons.DownRight) {
        this.buttonFlags |= Limelight.ButtonFlags.Down;
      }
      if (dpad === DpadButtons.Left || dpad === DpadButtons.UpLeft || dpad === DpadButtons.DownLeft) {
        this.buttonFlags |= Limelight.ButtonFlags.Left;
      }
    }
    {
      const main = value[ButtonsIndex.Main];
      enum MainButtonsBitMask {
        A   = 0b00000001,
        B   = 0b00000010,
        X   = 0b00001000,
        Y   = 0b00010000,
        LB  = 0b01000000,
        RB  = 0b10000000,
      };
      if (main & MainButtonsBitMask.A) {
        this.buttonFlags |= Limelight.ButtonFlags.A;
      }
      if (main & MainButtonsBitMask.B) {
        this.buttonFlags |= Limelight.ButtonFlags.B;
      }
      if (main & MainButtonsBitMask.X) {
        this.buttonFlags |= Limelight.ButtonFlags.X;
      }
      if (main & MainButtonsBitMask.Y) {
        this.buttonFlags |= Limelight.ButtonFlags.Y;
      }
      if (main & MainButtonsBitMask.LB) {
        this.buttonFlags |= Limelight.ButtonFlags.LB;
      }
      if (main & MainButtonsBitMask.RB) {
        this.buttonFlags |= Limelight.ButtonFlags.RB;
      }
    }
    {
      const center = value[ButtonsIndex.Center];
      enum CenterButtonsBitMask {
        View  = 0b00000100,
        Menu  = 0b00001000,
        Xbox  = 0b00010000,
        LS    = 0b00100000,
        RS    = 0b01000000,
      };
      if (center & CenterButtonsBitMask.View) {
        this.buttonFlags |= Limelight.ButtonFlags.Back;
      }
      if (center & CenterButtonsBitMask.Menu) {
        this.buttonFlags |= Limelight.ButtonFlags.Play;
      }
      if (center & CenterButtonsBitMask.Xbox) {
        this.buttonFlags |= Limelight.ButtonFlags.Special;
      }
      if (center & CenterButtonsBitMask.LS) {
        this.buttonFlags |= Limelight.ButtonFlags.LS;
      }
      if (center & CenterButtonsBitMask.RS) {
        this.buttonFlags |= Limelight.ButtonFlags.RS;
      }
    }
    {
      const share = value[ButtonsIndex.Share];
      enum ShareButtonsBitMask {
        Share = 0b00000001,
      };
      if (share & ShareButtonsBitMask.Share) {
        this.buttonFlags |= Limelight.ButtonFlags.Mics;
      }
    }
    this.leftTrigger = value[8] | (value[9] << 8);    // [0,1023]
    this.rightTrigger = value[10] | (value[11] << 8);
    this.leftStickX = (value[0] | (value[1] << 8)) - (1 << 15);       // [-32768,32767]
    this.leftStickY = (1 << 15) - 1 - (value[2] | (value[3] << 8));
    this.rightStickX = (value[4] | (value[5] << 8)) - (1 << 15);
    this.rightStickY = (1 << 15) - 1 - (value[6] | (value[7] << 8));
    this.triggerEvent('SendControllerEvent', new Map([
      ['buttonFlags', this.buttonFlags.toString()],
      ['leftTrigger', this.leftTrigger.toString()],
      ['rightTrigger', this.rightTrigger.toString()],
      ['leftStickX', this.leftStickX.toString()],
      ['leftStickY', this.leftStickY.toString()],
      ['rightStickX', this.rightStickX.toString()],
      ['rightStickY', this.rightStickY.toString()],
    ]));
  }

  private lowFreqMotor: number = 0;
  private highFreqMotor: number = 0;
  private leftTriggerMotion: number = 0;
  private rightTriggerMotion: number = 0;

  private async reportRumble() : Promise<void> {
    try {
      const actu = (
        (this.lowFreqMotor > 0 ? 1 : 0)
          | (this.highFreqMotor > 0 ? 1 : 0) << 1
          | (this.rightTriggerMotion > 0 ? 1 : 0) << 2
          | (this.leftTriggerMotion > 0 ? 1 : 0) << 3
      );
      const maglt = clampInt(1. * this.leftTriggerMotion * 100 / 0xff00, 0, 100);
      const magrt = clampInt(1. * this.rightTriggerMotion * 100 / 0xff00, 0, 100);
      const magst = clampInt(1. * this.highFreqMotor * 100 / 0xff00, 0, 100);
      const magwk = clampInt(1. * this.lowFreqMotor * 100 / 0xff00, 0, 100);
      const value = makeArrayBuffer([
        actu, maglt, magrt, magst, magwk,
        /*dur10ms=*/(actu !== 0 ? 0xff : 0), /*sta10ms=*/0, /*loop=*/(actu !== 0 ? 25 : 0),
      ]);
      hilog.debug(0x0, 'XboxOneBleDriver', `outputting report ${uint8ArrayToHex(new Uint8Array(value))}`);
      for (let svc of await this.client.getServices()) {
        hilog.debug(0x0, 'XboxOneBleDriver', `service ${svc.serviceUuid}`);
        for (let chara of svc.characteristics) {
          hilog.debug(0x0, 'XboxOneBleDriver', `  chara ${chara.characteristicUuid} prop ${JSON.stringify(chara.properties)}`);
          for (let desc of chara.descriptors) {
            desc = await this.client.readDescriptorValue(desc);
            hilog.debug(0x0, 'XboxOneBleDriver', `    desc ${desc.descriptorUuid} value ${uint8ArrayToHex(new Uint8Array(desc.descriptorValue))}`);
          }
        }
      }
      await this.client.writeCharacteristicValue(
        {
          serviceUuid: '00001812-0000-1000-8000-00805F9B34FB',
          characteristicUuid: '00002A4D-0000-1000-8000-00805F9B34FB',
          characteristicValue: value,
          descriptors: [{
            /* specify output report reference */
            serviceUuid: '00001812-0000-1000-8000-00805F9B34FB',
            characteristicUuid: '00002A4D-0000-1000-8000-00805F9B34FB',
            descriptorUuid: '00002908-0000-1000-8000-00805F9B34FB',
            descriptorValue: makeArrayBuffer([
              /*reportId=*/3, /*reportType=output*/0x2,
            ]),
          }]
        },
        // await (async () => {
        //   let services = await this.client.getServices();
        //   let deviceInfoSvc = services.find((svc: ble.GattService, idx, obj) =>
        //       svc.serviceUuid === '00001812-0000-1000-8000-00805F9B34FB');
        //   let outRptChara = deviceInfoSvc?.characteristics.find((chara: ble.BLECharacteristic, idx, obj) =>
        //       chara.characteristicUuid === '00002A4D-0000-1000-8000-00805F9B34FB' && chara.properties?.write);
        //   if (outRptChara === undefined) {
        //     return undefined;
        //   }
        //   outRptChara.characteristicValue = value;
        //   outRptChara.descriptors[0].descriptorValue = makeArrayBuffer([/*reportId=*/3, /*reportType=output*/2]);
        //   // hilog.debug(0x0, 'XboxOneBleDriver', `output report chara ${JSON.stringify(outRptChara)} chara value ${uint8ArrayToHex(new Uint8Array(outRptChara.characteristicValue))} desc value ${uint8ArrayToHex(new Uint8Array(outRptChara.descriptors[0].descriptorValue))}`);
        //   return outRptChara;
        // })(),
        ble.GattWriteType.WRITE_NO_RESPONSE,
      );
    } catch (e) {
      const err = e as Error;
      hilog.warn(0x0, 'XboxOneBleDriver', `Failed to report rumble ${err.name} ${err.message}\nstack trace:\n${err.stack}`);
    }
  }

  override async rumble(lowFreqMotor: number, highFreqMotor: number) : Promise<void> {
    this.lowFreqMotor = clampInt(lowFreqMotor, 0, 0xff00);
    this.highFreqMotor = clampInt(highFreqMotor, 0, 0xff00);
    await this.reportRumble();
  }

  override async rumbleTriggers(leftTriggerMotion: number, rightTriggerMotion: number) : Promise<void> {
    this.leftTriggerMotion = clampInt(leftTriggerMotion, 0, 0xff00);
    this.rightTriggerMotion = clampInt(rightTriggerMotion, 0, 0xff00);
    await this.reportRumble();
  }

  override getType(): number {
    return Limelight.ControllerTypes.Xbox;
  }

  override getSupportedButtonFlags(): number {
    return (
      Limelight.ButtonFlags.A | Limelight.ButtonFlags.B | Limelight.ButtonFlags.X | Limelight.ButtonFlags.Y
        | Limelight.ButtonFlags.Up | Limelight.ButtonFlags.Right | Limelight.ButtonFlags.Down | Limelight.ButtonFlags.Left
        | Limelight.ButtonFlags.LS | Limelight.ButtonFlags.RS | Limelight.ButtonFlags.LB | Limelight.ButtonFlags.RB
        | Limelight.ButtonFlags.Play | Limelight.ButtonFlags.Back | Limelight.ButtonFlags.Special | Limelight.ButtonFlags.Mics
    );
  }

  override getCapabilities(): number {
    return (
      Limelight.ControllerCapabilities.AnalogTriggers | Limelight.ControllerCapabilities.Rumble
        | Limelight.ControllerCapabilities.TriggerRumble | Limelight.ControllerCapabilities.BatteryState
    );
  }

}