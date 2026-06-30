export interface GamepadState {
  buttons: number;
  leftStickX: number;
  leftStickY: number;
  rightStickX: number;
  rightStickY: number;
  leftTrigger: number;
  rightTrigger: number;
}

export const AXIS_MAX: number = 32767;
export const TRIGGER_MAX: number = 255;
export const RUMBLE_MAX: number = 65535;

export function toSigned16(value: number): number {
  return value > 32767 ? value - 65536 : value;
}

export function readShortLE(buffer: Uint8Array, offset: number): number {
  const value = buffer[offset] | (buffer[offset + 1] << 8);
  return toSigned16(value);
}

export interface GamepadInputListener {
  onGamepadConnected: (deviceId: number, name: string, controllerType: number) => void;
  onGamepadDisconnected: (deviceId: number) => void;
  onGamepadInput: (deviceId: number, state: GamepadState) => void;
}

export interface GamepadInfo {
  id: number;
  name: string;
  bus: number;
  vendor: number;
  product: number;
  isUsb: boolean;
  isBluetooth: boolean;
}

export class DeviceBusType {
  static readonly BUS_USB: number = 0x03;
  static readonly BUS_BLUETOOTH: number = 0x05;
}

export class MoonlightButton {
  static readonly UP: number = 0x0001;
  static readonly DOWN: number = 0x0002;
  static readonly LEFT: number = 0x0004;
  static readonly RIGHT: number = 0x0008;
  static readonly START: number = 0x0010;
  static readonly BACK: number = 0x0020;
  static readonly LS: number = 0x0040;
  static readonly RS: number = 0x0080;
  static readonly LB: number = 0x0100;
  static readonly RB: number = 0x0200;
  static readonly SPECIAL: number = 0x0400;
  static readonly A: number = 0x1000;
  static readonly B: number = 0x2000;
  static readonly X: number = 0x4000;
  static readonly Y: number = 0x8000;
  static readonly DPAD_MASK: number =
    MoonlightButton.UP | MoonlightButton.DOWN | MoonlightButton.LEFT | MoonlightButton.RIGHT;
}

export class MoonlightControllerType {
  static readonly UNKNOWN: number = 0;
  static readonly XBOX: number = 1;
  static readonly PS: number = 2;
  static readonly NINTENDO: number = 3;

  static fromDeviceName(name: string): number {
    const lower = name.toLowerCase();
    if (
      lower.includes('dualsense') ||
      lower.includes('dualshock') ||
      lower.includes('playstation') ||
      lower.includes('ps5') ||
      lower.includes('ps4')
    ) {
      return MoonlightControllerType.PS;
    }
    if (
      lower.includes('switch') ||
      lower.includes('nintendo') ||
      lower.includes('joy-con') ||
      lower.includes('joycon') ||
      lower.includes('pro controller')
    ) {
      return MoonlightControllerType.NINTENDO;
    }
    return MoonlightControllerType.XBOX;
  }

  static fromVendorProduct(vendorId: number, productId: number): number {
    return MoonlightControllerTypeResolver.fromVendorProduct(vendorId, productId);
  }
}

export class VendorId {
  static readonly MICROSOFT: number = 0x045e;
  static readonly SONY: number = 0x054c;
  static readonly NINTENDO: number = 0x057e;
}

export class ProductId {
  static readonly DUALSENSE: number = 0x0ce6;
  static readonly DUALSENSE_EDGE: number = 0x0df2;
  static readonly SWITCH_PRO: number = 0x2009;
}

export class MoonlightControllerTypeResolver {
  static fromVendorProduct(vendorId: number, _productId: number): number {
    switch (vendorId) {
      case VendorId.MICROSOFT:
        return MoonlightControllerType.XBOX;
      case VendorId.SONY:
        return MoonlightControllerType.PS;
      case VendorId.NINTENDO:
        return MoonlightControllerType.NINTENDO;
      default:
        return MoonlightControllerType.fromDeviceName('');
    }
  }
}

export class AxisType {
  static readonly LEFT_THUMBSTICK: number = 0;
  static readonly RIGHT_THUMBSTICK: number = 1;
  static readonly DPAD: number = 2;
  static readonly LEFT_TRIGGER: number = 3;
  static readonly RIGHT_TRIGGER: number = 4;
}

export const SPECIAL_KEYCODE_MIN: number = 2311;
export const SPECIAL_KEYCODE_MAX: number = 2315;

export const buttonMap: Map<number, number> = new Map<number, number>([
  [19, MoonlightButton.UP],
  [20, MoonlightButton.DOWN],
  [21, MoonlightButton.LEFT],
  [22, MoonlightButton.RIGHT],
  [2012, MoonlightButton.UP],
  [2013, MoonlightButton.DOWN],
  [2014, MoonlightButton.LEFT],
  [2015, MoonlightButton.RIGHT],
  [96, MoonlightButton.A],
  [97, MoonlightButton.B],
  [99, MoonlightButton.X],
  [100, MoonlightButton.Y],
  [102, MoonlightButton.LB],
  [103, MoonlightButton.RB],
  [106, MoonlightButton.LS],
  [107, MoonlightButton.RS],
  [108, MoonlightButton.START],
  [109, MoonlightButton.BACK],
  [110, MoonlightButton.SPECIAL],
  [2301, MoonlightButton.A],
  [2302, MoonlightButton.B],
  [2303, MoonlightButton.BACK],
  [2304, MoonlightButton.X],
  [2305, MoonlightButton.Y],
  [2307, MoonlightButton.LB],
  [2308, MoonlightButton.RB],
  [2311, MoonlightButton.BACK],
  [2312, MoonlightButton.START],
  [2313, MoonlightButton.SPECIAL],
  [2314, MoonlightButton.LS],
  [2315, MoonlightButton.RS],
]);

export const gcButtonMap: Map<number, number> = new Map<number, number>([
  [2301, MoonlightButton.A],
  [2302, MoonlightButton.B],
  [2303, MoonlightButton.BACK],
  [2304, MoonlightButton.X],
  [2305, MoonlightButton.Y],
  [2307, MoonlightButton.LB],
  [2308, MoonlightButton.RB],
  [2311, MoonlightButton.BACK],
  [2312, MoonlightButton.START],
  [2313, MoonlightButton.SPECIAL],
  [2314, MoonlightButton.LS],
  [2315, MoonlightButton.RS],
  [2012, MoonlightButton.UP],
  [2013, MoonlightButton.DOWN],
  [2014, MoonlightButton.LEFT],
  [2015, MoonlightButton.RIGHT],
]);

export const GAMEPAD_NAME_KEYWORDS: string[] = [
  'controller',
  'gamepad',
  'joystick',
  'joypad',
  'fightstick',
  'fight stick',
  'arcade stick',
  'xbox',
  'playstation',
  'dualshock',
  'dualsense',
  'switch',
  'pro controller',
  'joycon',
  'joy-con',
  'gamesir',
  'razer',
  '8bitdo',
  'steelseries',
  'logitech',
  'hori',
  'powera',
  'nacon',
  'gulikit',
  'betop',
  'beitong',
  '北通',
  'flydigi',
  '飞智',
  'pxn',
  'ipega',
  'easysmx',
  'bigbigwon',
  '小鸡',
  '盖世小鸡',
];

export const NON_GAMEPAD_KEYWORDS: string[] = [
  'keyboard',
  '键盘',
  'mouse',
  '鼠标',
  'touchpad',
  'trackpad',
  '触摸板',
  'watch',
  '手表',
  'wearable',
  'band',
  '手环',
  'smartwatch',
  'fitness',
];

export function isNonGamepadByName(nameLower: string): boolean {
  const hasNonGamepadKeyword = NON_GAMEPAD_KEYWORDS.some((keyword: string) => nameLower.includes(keyword));
  if (!hasNonGamepadKeyword) {
    return false;
  }
  const hasGamepadKeyword = GAMEPAD_NAME_KEYWORDS.some((keyword: string) => nameLower.includes(keyword));
  return !hasGamepadKeyword;
}
