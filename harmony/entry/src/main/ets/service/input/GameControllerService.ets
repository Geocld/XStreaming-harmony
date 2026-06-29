import nativeLib from 'libxstreaming_gamepad.so';

export interface GameControllerDeviceInfo {
  deviceId: string;
  name: string;
  product: number;
  deviceType: number;
  isConnected: boolean;
  physicalAddress?: string;
}

export type DeviceCallback = (deviceId: string, isConnected: boolean, info: GameControllerDeviceInfo) => void;
export type ButtonCallback = (deviceId: string, buttonCode: number, isPressed: boolean) => void;
export type AxisCallback = (deviceId: string, axisType: number, x: number, y: number) => void;

interface NativeGameController {
  isAvailable(): boolean;
  init(): number;
  uninit(): void;
  startMonitor(): number;
  stopMonitor(): void;
  pauseInputMonitor(): void;
  resumeInputMonitor(): void;
  setDeviceCallback(callback: DeviceCallback | null): void;
  setButtonCallback(callback: ButtonCallback | null): void;
  setAxisCallback(callback: AxisCallback | null): void;
  getDeviceCount(): number;
  getDeviceInfo(index: number): GameControllerDeviceInfo | null;
  heartbeatCheck(): number;
  refreshDevices(): number;
}

interface NativeLibModule {
  GameController?: NativeGameController;
}

const native: NativeGameController | undefined = (nativeLib as NativeLibModule).GameController;

export class GameControllerService {
  private static instance: GameControllerService | undefined = undefined;
  private initialized: boolean = false;
  private monitoring: boolean = false;

  static getInstance(): GameControllerService {
    if (!GameControllerService.instance) {
      GameControllerService.instance = new GameControllerService();
    }
    return GameControllerService.instance;
  }

  isAvailable(): boolean {
    if (!native) {
      console.warn('[GameController] native module is unavailable');
      return false;
    }
    return native.isAvailable();
  }

  init(): boolean {
    if (!native) {
      console.error('[GameController] native module is unavailable');
      return false;
    }
    if (this.initialized) {
      return true;
    }
    const result = native.init();
    this.initialized = result === 0;
    console.info(`[GameController] init result=${result}`);
    return this.initialized;
  }

  startMonitor(): boolean {
    if (!native || !this.initialized) {
      return false;
    }
    const result = native.startMonitor();
    this.monitoring = result === 0;
    console.info(`[GameController] startMonitor result=${result}`);
    return this.monitoring;
  }

  stopMonitor(): void {
    if (!native || !this.monitoring) {
      return;
    }
    native.stopMonitor();
    this.monitoring = false;
  }

  uninit(): void {
    if (!native || !this.initialized) {
      return;
    }
    this.stopMonitor();
    native.uninit();
    this.initialized = false;
  }

  setDeviceCallback(callback: DeviceCallback | null): void {
    native?.setDeviceCallback(callback);
  }

  setButtonCallback(callback: ButtonCallback | null): void {
    native?.setButtonCallback(callback);
  }

  setAxisCallback(callback: AxisCallback | null): void {
    native?.setAxisCallback(callback);
  }

  getAllDevices(): GameControllerDeviceInfo[] {
    const devices: GameControllerDeviceInfo[] = [];
    if (!native) {
      return devices;
    }
    const count = native.getDeviceCount();
    for (let index = 0; index < count; index += 1) {
      const info = native.getDeviceInfo(index);
      if (info) {
        devices.push(info);
      }
    }
    return devices;
  }

  refreshDeviceCache(): number {
    if (!native || !this.initialized) {
      return -1;
    }
    return native.refreshDevices();
  }

  heartbeatCheck(): number {
    if (!native || !this.initialized || !this.monitoring) {
      return 0;
    }
    return native.heartbeatCheck();
  }
}

export const gameControllerService: GameControllerService = GameControllerService.getInstance();
