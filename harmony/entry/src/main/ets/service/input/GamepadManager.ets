import { inputDevice } from '@kit.InputKit';
import { gameControllerService, GameControllerDeviceInfo } from './GameControllerService';
import { GamepadVibrationService } from './GamepadVibrationService';
import { AbstractController, UsbDriverListener, UsbDriverService } from '../usbdriver/index';
import {
  AxisType,
  DeviceBusType,
  GAMEPAD_NAME_KEYWORDS,
  GamepadInfo,
  GamepadInputListener,
  GamepadState,
  MoonlightButton,
  MoonlightControllerType,
  MoonlightControllerTypeResolver,
  ProductId,
  SPECIAL_KEYCODE_MAX,
  SPECIAL_KEYCODE_MIN,
  VendorId,
  buttonMap,
  gcButtonMap,
  isNonGamepadByName,
} from './GamepadTypes';

export { GamepadInputListener, GamepadState, MoonlightButton } from './GamepadTypes';

export class GamepadManager implements UsbDriverListener {
  private static instance: GamepadManager | undefined = undefined;
  private static readonly MAX_CONTROLLERS: number = 4;
  private static readonly DEVICE_REMOVAL_DEBOUNCE_MS: number = 600;

  private listener: GamepadInputListener | null = null;
  private initialized: boolean = false;
  private useGameControllerKit: boolean = false;
  private inputKitInitialized: boolean = false;
  private usbDriverStarted: boolean = false;
  private readonly usbDriverService: UsbDriverService = UsbDriverService.getInstance();
  private gcDeviceIdToSlot: Map<string, number> = new Map<string, number>();
  private gcDeviceStates: Map<string, GamepadState> = new Map<string, GamepadState>();
  private gcDeviceInfoCache: Map<string, GameControllerDeviceInfo> = new Map<string, GameControllerDeviceInfo>();
  private gcPhysicalAddressToDeviceId: Map<string, string> = new Map<string, string>();
  private connectedDevices: Map<number, string> = new Map<number, string>();
  private deviceStates: Map<number, GamepadState> = new Map<number, GamepadState>();
  private deviceInfoMap: Map<number, GamepadInfo> = new Map<number, GamepadInfo>();
  private deviceKeyToSlot: Map<string, number> = new Map<string, number>();
  private readonly vibrationService: GamepadVibrationService = new GamepadVibrationService(this.usbDriverService, this.deviceKeyToSlot);
  private controllerIdToDeviceKey: Map<number, string> = new Map<number, string>();
  private usbDeviceKeyToId: Map<string, number> = new Map<string, number>();
  private pendingUsbRemovalTimers: Map<string, number> = new Map<string, number>();
  private slotOccupied: boolean[] = [false, false, false, false];
  private nativeUsbInputMode: boolean = false;
  private gcDpadAxisActive: Set<string> = new Set<string>();
  private dpadAxisActive: Set<number> = new Set<number>();
  private gcAxisFlushPending: Set<string> = new Set<string>();
  private gcAxisFlushTimerId: number = -1;
  private triggerAxisSignedMode: Map<string, boolean> = new Map<string, boolean>();

  static getInstance(): GamepadManager {
    if (!GamepadManager.instance) {
      GamepadManager.instance = new GamepadManager();
    }
    return GamepadManager.instance;
  }

  setListener(listener: GamepadInputListener | null): void {
    this.listener = listener;
    if (listener) {
      this.start();
      this.notifyExistingDevices();
    }
  }

  start(): boolean {
    if (this.initialized) {
      return true;
    }
    if (!gameControllerService.isAvailable()) {
      console.warn('[GamepadManager] Game Controller Kit is unavailable');
      this.startInputKitFallback();
      return this.initialized;
    }
    if (!gameControllerService.init()) {
      console.warn('[GamepadManager] Game Controller Kit init failed');
      this.startInputKitFallback();
      return this.initialized;
    }
    gameControllerService.setDeviceCallback((deviceId: string, isConnected: boolean, info: GameControllerDeviceInfo) => {
      this.handleGCDeviceChange(deviceId, isConnected, info);
    });
    gameControllerService.setButtonCallback((deviceId: string, buttonCode: number, isPressed: boolean) => {
      this.handleGCButtonEvent(deviceId, buttonCode, isPressed);
    });
    gameControllerService.setAxisCallback((deviceId: string, axisType: number, x: number, y: number) => {
      this.handleGCAxisEvent(deviceId, axisType, x, y);
    });
    this.initialized = gameControllerService.startMonitor();
    if (this.initialized) {
      this.useGameControllerKit = true;
      gameControllerService.refreshDeviceCache();
    } else {
      this.startInputKitFallback();
    }
    return this.initialized;
  }

  stop(): void {
    if (!this.initialized) {
      this.stopUsbDriver();
      return;
    }
    if (this.useGameControllerKit) {
      gameControllerService.setDeviceCallback(null);
      gameControllerService.setButtonCallback(null);
      gameControllerService.setAxisCallback(null);
      gameControllerService.stopMonitor();
      this.useGameControllerKit = false;
    }
    if (this.inputKitInitialized) {
      inputDevice.off('change');
      this.inputKitInitialized = false;
    }
    this.stopUsbDriver();
    this.initialized = false;
  }

  hasActiveGcGamepad(): boolean {
    return this.useGameControllerKit && this.gcDeviceIdToSlot.size > 0;
  }

  isUsbSlot(slot: number): boolean {
    const controllerIds = Array.from(this.deviceInfoMap.keys());
    for (let index = 0; index < controllerIds.length; index += 1) {
      const controllerId = controllerIds[index];
      const info = this.deviceInfoMap.get(controllerId);
      if (info?.isUsb && this.getControllerSlot(controllerId) === slot) {
        return true;
      }
    }
    return false;
  }

  setNativeUsbInputMode(enabled: boolean): void {
    if (this.nativeUsbInputMode === enabled) {
      return;
    }
    this.nativeUsbInputMode = enabled;
    console.info(`[GamepadManager] native USB input mode=${enabled}`);
    if (this.usbDriverStarted) {
      this.refreshUsbDevices();
    }
  }

  startUsbDriver(): void {
    if (this.usbDriverStarted) {
      this.refreshUsbDevices();
      return;
    }
    this.usbDriverStarted = true;
    this.usbDriverService.setListener(this);
    this.usbDriverService.start().catch((error: Error) => {
      console.error('[GamepadManager] USB driver start failed', error);
    });
  }

  stopUsbDriver(): void {
    if (!this.usbDriverStarted) {
      return;
    }
    this.vibrationService.stopAll();
    this.usbDriverStarted = false;
    this.clearUsbInputDevices();
    this.usbDriverService.setListener(null);
    this.usbDriverService.stop();
    this.clearPendingUsbRemovalTimers();
    this.usbDeviceKeyToId.clear();
  }

  refreshUsbDevices(): void {
    if (!this.usbDriverStarted) {
      return;
    }
    this.usbDriverService.refreshDevices().catch((error: Error) => {
      console.error('[GamepadManager] USB driver refresh failed', error);
    });
  }

  setVibrationSettings(enabled: boolean, strength: number, mode: string): void {
    this.vibrationService.setSettings(enabled, strength, mode);
  }

  handleRumble(controllerNumber: number, lowFreqMotor: number, highFreqMotor: number): void {
    this.vibrationService.handleRumble(controllerNumber, lowFreqMotor, highFreqMotor);
  }

  handleRumbleTriggers(controllerNumber: number, leftTrigger: number, rightTrigger: number): void {
    this.vibrationService.handleRumbleTriggers(controllerNumber, leftTrigger, rightTrigger);
  }

  stopAllVibration(): void {
    this.vibrationService.stopAll();
  }

  private startInputKitFallback(): void {
    if (this.inputKitInitialized) {
      this.initialized = true;
      return;
    }
    this.useGameControllerKit = false;
    this.inputKitInitialized = true;
    this.initialized = true;
    inputDevice.on('change', (data) => {
      console.info(`[GamepadManager] InputKit device changed: type=${data.type}, deviceId=${data.deviceId}`);
      if (data.type === 'add') {
        this.handleInputKitDeviceAdded(data.deviceId);
      } else if (data.type === 'remove') {
        this.handleInputKitDeviceRemoved(data.deviceId);
      }
    });
    this.scanInputKitDevices();
  }

  private async scanInputKitDevices(): Promise<void> {
    try {
      const deviceIds = await inputDevice.getDeviceIds();
      for (const deviceId of deviceIds) {
        await this.checkAndRegisterInputKitDevice(deviceId);
      }
      console.info(`[GamepadManager] InputKit scan completed, gamepads=${this.connectedDevices.size}`);
    } catch (error) {
      console.error('[GamepadManager] InputKit scan failed', error);
    }
  }

  private handleInputKitDeviceAdded(deviceId: number): void {
    this.checkAndRegisterInputKitDevice(deviceId);
  }

  private handleInputKitDeviceRemoved(deviceId: number): void {
    if (!this.connectedDevices.has(deviceId)) {
      return;
    }
    const slot = this.getInputKitSlot(deviceId);
    const name = this.connectedDevices.get(deviceId) || 'Game Controller';
    this.connectedDevices.delete(deviceId);
    this.deviceStates.delete(deviceId);
    this.deviceInfoMap.delete(deviceId);
    this.dpadAxisActive.delete(deviceId);
    this.triggerAxisSignedMode.delete(`input:${deviceId}:9`);
    this.triggerAxisSignedMode.delete(`input:${deviceId}:10`);
    const deviceKey = this.controllerIdToDeviceKey.get(deviceId);
    if (deviceKey) {
      this.releaseSlotForDevice(deviceKey);
      this.controllerIdToDeviceKey.delete(deviceId);
    }
    console.info(`[GamepadManager] InputKit disconnected slot=${slot}, deviceId=${deviceId}, name=${name}`);
    this.listener?.onGamepadInput(slot, this.createEmptyState());
    this.listener?.onGamepadDisconnected(slot);
  }

  private async checkAndRegisterInputKitDevice(deviceId: number): Promise<void> {
    if (this.connectedDevices.has(deviceId)) {
      return;
    }
    try {
      const deviceInfo = await inputDevice.getDeviceInfo(deviceId);
      const deviceNameLower = deviceInfo.name.toLowerCase();
      if (this.isNonGamepadDevice(deviceNameLower, deviceInfo.sources)) {
        return;
      }

      const hasJoystickSource = deviceInfo.sources.some((source: inputDevice.SourceType) => source === 'joystick');
      const nameIndicatesGamepad = GAMEPAD_NAME_KEYWORDS.some((keyword: string) => deviceNameLower.includes(keyword));
      if (!hasJoystickSource && !nameIndicatesGamepad) {
        return;
      }

      this.registerInputKitGamepad(deviceId, deviceInfo);
    } catch (error) {
      console.error(`[GamepadManager] get InputKit device info failed deviceId=${deviceId}`, error);
    }
  }

  private isNonGamepadDevice(nameLower: string, sources: inputDevice.SourceType[]): boolean {
    const hasGamepadKeyword = GAMEPAD_NAME_KEYWORDS.some((keyword: string) => nameLower.includes(keyword));
    if (hasGamepadKeyword) {
      return false;
    }
    if (isNonGamepadByName(nameLower)) {
      return true;
    }
    return sources.includes('keyboard' as inputDevice.SourceType) || sources.includes('mouse' as inputDevice.SourceType);
  }

  private registerInputKitGamepad(deviceId: number, deviceInfo: inputDevice.InputDeviceData): void {
    const deviceKey = `inputkit_${deviceId}`;
    const slot = this.allocateSlotForDevice(deviceKey);
    if (slot < 0) {
      return;
    }

    const bus = deviceInfo.bus || 0;
    const vendor = deviceInfo.vendor || 0;
    const product = deviceInfo.product || 0;
    const isUsb = bus === DeviceBusType.BUS_USB;
    const isBluetooth = bus === DeviceBusType.BUS_BLUETOOTH;
    this.connectedDevices.set(deviceId, deviceInfo.name);
    this.deviceStates.set(deviceId, this.createEmptyState());
    this.deviceInfoMap.set(deviceId, {
      id: deviceId,
      name: deviceInfo.name,
      bus,
      vendor,
      product,
      isUsb,
      isBluetooth,
    });
    this.controllerIdToDeviceKey.set(deviceId, deviceKey);

    const controllerType =
      vendor !== 0
        ? MoonlightControllerTypeResolver.fromVendorProduct(vendor, product)
        : MoonlightControllerType.fromDeviceName(deviceInfo.name);
    console.info(`[GamepadManager] InputKit connected slot=${slot}, deviceId=${deviceId}, name=${deviceInfo.name}`);
    this.listener?.onGamepadConnected(slot, deviceInfo.name || 'Game Controller', controllerType);
    this.emitInputKitInput(deviceId);
  }

  handleKeyEvent(deviceId: number, keyCode: number, isPressed: boolean): void {
    if (!this.initialized) {
      return;
    }

    if (this.useGameControllerKit && this.isKnownGCKeyDevice(deviceId)) {
      if (keyCode >= 2300 && keyCode <= 2320) {
        const firstDeviceId = this.firstGCDeviceId();
        if (firstDeviceId.length > 0) {
          const state = this.gcDeviceStates.get(firstDeviceId);
          if (state && this.updateTriggerButtonState(state, keyCode, isPressed)) {
            console.info(
              `[GamepadManager] HID_INPUT_TRACE gck key trigger key=${keyCode}, pressed=${isPressed}, deviceId=${deviceId}`
            );
            this.emitGCInput(firstDeviceId);
            return;
          }
          const button = gcButtonMap.get(keyCode);
          if (state && button !== undefined) {
            console.info(
              `[GamepadManager] HID_INPUT_TRACE gck key mapped key=${keyCode}, button=${button}, pressed=${isPressed}, deviceId=${deviceId}`
            );
            this.updateButtonState(state, button, isPressed);
            this.emitGCInput(firstDeviceId);
            return;
          }
        }
      }
      if ((keyCode >= 2012 && keyCode <= 2015) || (keyCode >= 2300 && keyCode <= 2320)) {
        console.info(`[GamepadManager] HID_INPUT_TRACE gck key ignored key=${keyCode}, pressed=${isPressed}, deviceId=${deviceId}`);
        return;
      }
    }

    const resolvedDeviceId = this.resolveInputKitDeviceId(deviceId, keyCode);
    if (resolvedDeviceId < 0) {
      return;
    }
    const state = this.deviceStates.get(resolvedDeviceId);
    const button = buttonMap.get(keyCode);
    if (!state) {
      return;
    }
    if (this.updateTriggerButtonState(state, keyCode, isPressed)) {
      console.info(
        `[GamepadManager] HID_INPUT_TRACE input key trigger key=${keyCode}, pressed=${isPressed}, deviceId=${deviceId}, resolved=${resolvedDeviceId}`
      );
      this.emitInputKitInput(resolvedDeviceId);
      return;
    }
    if (button === undefined) {
      console.info(`[GamepadManager] HID_INPUT_TRACE input key unmapped key=${keyCode}, pressed=${isPressed}, deviceId=${deviceId}`);
      return;
    }
    if ((button & MoonlightButton.DPAD_MASK) !== 0 && this.dpadAxisActive.has(resolvedDeviceId)) {
      return;
    }
    console.info(
      `[GamepadManager] HID_INPUT_TRACE input key mapped key=${keyCode}, button=${button}, pressed=${isPressed}, deviceId=${deviceId}, resolved=${resolvedDeviceId}`
    );
    this.updateButtonState(state, button, isPressed);
    this.emitInputKitInput(resolvedDeviceId);
  }

  handleAxisEvent(deviceId: number, axisCode: number, value: number): void {
    if (!this.initialized || this.isKnownGCKeyDevice(deviceId)) {
      return;
    }
    const resolvedDeviceId = this.resolveInputKitDeviceIdForAxis(deviceId, axisCode);
    if (resolvedDeviceId < 0) {
      return;
    }
    const state = this.deviceStates.get(resolvedDeviceId);
    if (!state) {
      return;
    }

    switch (axisCode) {
      case 0:
        state.leftStickX = this.clampAxis(value);
        break;
      case 1:
        state.leftStickY = this.clampAxis(value);
        break;
      case 2:
        state.rightStickX = this.clampAxis(value);
        break;
      case 5:
        state.rightStickY = this.clampAxis(value);
        break;
      case 9:
        state.rightTrigger = this.normalizeTriggerAxis(value, `input:${resolvedDeviceId}:9`);
        break;
      case 10:
        state.leftTrigger = this.normalizeTriggerAxis(value, `input:${resolvedDeviceId}:10`);
        break;
      case 17:
        this.dpadAxisActive.add(resolvedDeviceId);
        this.updateDpadHorizontal(state, value);
        break;
      case 18:
        this.dpadAxisActive.add(resolvedDeviceId);
        this.updateDpadVertical(state, value);
        break;
      default:
        return;
    }
    this.emitInputKitInput(resolvedDeviceId);
  }

  reportControllerState(
    controllerId: number,
    buttonFlags: number,
    leftStickX: number,
    leftStickY: number,
    rightStickX: number,
    rightStickY: number,
    leftTrigger: number,
    rightTrigger: number
  ): void {
    if (this.hasActiveGcGamepad() && !this.nativeUsbInputMode) {
      return;
    }
    let state = this.deviceStates.get(controllerId);
    if (!state) {
      state = this.createEmptyState();
      this.deviceStates.set(controllerId, state);
    }
    state.buttons = buttonFlags;
    state.leftStickX = this.clampAxis(leftStickX);
    state.leftStickY = this.clampAxis(-leftStickY);
    state.rightStickX = this.clampAxis(rightStickX);
    state.rightStickY = this.clampAxis(-rightStickY);
    state.leftTrigger = this.clampTrigger(leftTrigger);
    state.rightTrigger = this.clampTrigger(rightTrigger);
    this.notifyStateChange(controllerId, state);
  }

  reportControllerMotion(
    _controllerId: number,
    _motionType: number,
    _x: number,
    _y: number,
    _z: number
  ): void {
  }

  reportTouchpadInput(
    _controllerId: number,
    _active: boolean,
    _x: number,
    _y: number
  ): void {
  }

  deviceRemoved(controller: AbstractController): void {
    const controllerId = controller.getControllerId();
    const deviceKey = controller.getDeviceKey();
    console.info(`[GamepadManager] USB removed controllerId=${controllerId}, key=${deviceKey}`);

    if (this.hasActiveGcGamepad() && !this.nativeUsbInputMode) {
      this.usbDeviceKeyToId.delete(deviceKey);
      this.controllerIdToDeviceKey.delete(controllerId);
      return;
    }

    if (!this.connectedDevices.has(controllerId)) {
      return;
    }

    const existingTimer = this.pendingUsbRemovalTimers.get(deviceKey);
    if (existingTimer !== undefined) {
      clearTimeout(existingTimer);
    }

    const timerId = setTimeout(() => {
      this.pendingUsbRemovalTimers.delete(deviceKey);
      if (!this.connectedDevices.has(controllerId)) {
        return;
      }
      const slot = this.getControllerSlot(controllerId);
      this.connectedDevices.delete(controllerId);
      this.deviceStates.delete(controllerId);
      this.deviceInfoMap.delete(controllerId);
      this.usbDeviceKeyToId.delete(deviceKey);
      this.controllerIdToDeviceKey.delete(controllerId);
      this.releaseSlotForDevice(deviceKey);
      this.dpadAxisActive.delete(controllerId);
      this.listener?.onGamepadInput(slot, this.createEmptyState());
      this.listener?.onGamepadDisconnected(slot);
    }, GamepadManager.DEVICE_REMOVAL_DEBOUNCE_MS);
    this.pendingUsbRemovalTimers.set(deviceKey, timerId);
  }

  deviceAdded(controller: AbstractController): void {
    const controllerId = controller.getControllerId();
    const vendorId = controller.getVendorId();
    const productId = controller.getProductId();
    const deviceKey = controller.getDeviceKey();

    if (this.hasActiveGcGamepad() && !this.nativeUsbInputMode) {
      this.usbDeviceKeyToId.set(deviceKey, controllerId);
      this.controllerIdToDeviceKey.set(controllerId, deviceKey);
      console.info(`[GamepadManager] USB hybrid route ready controllerId=${controllerId}, key=${deviceKey}`);
      return;
    }

    let silentReconnect = false;
    const pendingTimer = this.pendingUsbRemovalTimers.get(deviceKey);
    if (pendingTimer !== undefined) {
      clearTimeout(pendingTimer);
      this.pendingUsbRemovalTimers.delete(deviceKey);
      silentReconnect = true;
    }

    if (this.connectedDevices.has(controllerId)) {
      return;
    }

    this.handleUsbDeviceReconnect(deviceKey, controllerId);
    const name = this.getControllerFriendlyName(vendorId, productId);
    const slot = this.allocateSlotForDevice(deviceKey);
    if (slot < 0) {
      console.warn(`[GamepadManager] no free slot for USB controller ${name}`);
      return;
    }

    this.registerUsbDevice(controllerId, deviceKey, name, vendorId, productId);
    const ddkTag = controller.isDdkPolling() ? ' [DDK]' : '';
    if (!silentReconnect) {
      this.listener?.onGamepadConnected(
        slot,
        `${name}${ddkTag}`,
        MoonlightControllerTypeResolver.fromVendorProduct(vendorId, productId)
      );
    }
    this.notifyStateChange(controllerId, this.createEmptyState());
  }

  private handleGCDeviceChange(deviceId: string, isConnected: boolean, info: GameControllerDeviceInfo): void {
    if (isConnected) {
      this.registerGCDevice(deviceId, info);
    } else {
      this.unregisterGCDevice(deviceId);
    }
  }

  private registerGCDevice(deviceId: string, info: GameControllerDeviceInfo): void {
    this.gcDeviceInfoCache.set(deviceId, info);
    const physicalKey = this.getPhysicalKey(deviceId, info);
    const primaryDeviceId = this.gcPhysicalAddressToDeviceId.get(physicalKey);
    if (primaryDeviceId && primaryDeviceId !== deviceId) {
      console.info(`[GamepadManager] ignore duplicated GCK interface deviceId=${deviceId}, primary=${primaryDeviceId}`);
      return;
    }
    this.gcPhysicalAddressToDeviceId.set(physicalKey, deviceId);

    if (this.gcDeviceIdToSlot.has(deviceId)) {
      return;
    }
    const slot = this.allocateSlot();
    if (slot < 0) {
      console.warn('[GamepadManager] no free controller slot');
      return;
    }
    this.gcDeviceIdToSlot.set(deviceId, slot);
    this.gcDeviceStates.set(deviceId, this.createEmptyState());
    const controllerType = MoonlightControllerType.fromDeviceName(info.name || '');
    console.info(`[GamepadManager] GCK connected slot=${slot}, deviceId=${deviceId}, name=${info.name}`);
    this.listener?.onGamepadConnected(slot, info.name || 'Game Controller', controllerType);
    this.emitGCInput(deviceId);
  }

  private unregisterGCDevice(deviceId: string): void {
    const slot = this.gcDeviceIdToSlot.get(deviceId);
    const info = this.gcDeviceInfoCache.get(deviceId);
    if (info) {
      this.gcPhysicalAddressToDeviceId.delete(this.getPhysicalKey(deviceId, info));
    }
    this.gcDeviceInfoCache.delete(deviceId);
    this.gcDeviceStates.delete(deviceId);
    this.gcDpadAxisActive.delete(deviceId);
    this.gcAxisFlushPending.delete(deviceId);
    this.triggerAxisSignedMode.delete(`gc:${deviceId}:${AxisType.LEFT_TRIGGER}`);
    this.triggerAxisSignedMode.delete(`gc:${deviceId}:${AxisType.RIGHT_TRIGGER}`);
    if (slot === undefined) {
      return;
    }
    this.gcDeviceIdToSlot.delete(deviceId);
    this.slotOccupied[slot] = false;
    console.info(`[GamepadManager] GCK disconnected slot=${slot}, deviceId=${deviceId}`);
    this.listener?.onGamepadInput(slot, this.createEmptyState());
    this.listener?.onGamepadDisconnected(slot);
  }

  private handleGCButtonEvent(deviceId: string, buttonCode: number, isPressed: boolean): void {
    const state = this.ensureGCDeviceState(deviceId);
    if (!state) {
      return;
    }
    const button = gcButtonMap.get(buttonCode);
    if (this.updateTriggerButtonState(state, buttonCode, isPressed)) {
      this.emitGCInput(deviceId);
      return;
    }
    if (button === undefined) {
      return;
    }
    if ((button & MoonlightButton.DPAD_MASK) !== 0 && this.gcDpadAxisActive.has(deviceId)) {
      return;
    }
    this.updateButtonState(state, button, isPressed);
    this.emitGCInput(deviceId);
  }

  private handleGCAxisEvent(deviceId: string, axisType: number, x: number, y: number): void {
    const state = this.ensureGCDeviceState(deviceId);
    if (!state) {
      return;
    }
    switch (axisType) {
      case AxisType.LEFT_THUMBSTICK:
        state.leftStickX = this.clampAxis(x);
        state.leftStickY = this.clampAxis(y);
        break;
      case AxisType.RIGHT_THUMBSTICK:
        state.rightStickX = this.clampAxis(x);
        state.rightStickY = this.clampAxis(y);
        break;
      case AxisType.DPAD:
        this.applyDpadAxis(deviceId, state, x, y);
        break;
      case AxisType.LEFT_TRIGGER:
        state.leftTrigger = this.normalizeTriggerAxis(x, `gc:${deviceId}:${axisType}`);
        break;
      case AxisType.RIGHT_TRIGGER:
        state.rightTrigger = this.normalizeTriggerAxis(x, `gc:${deviceId}:${axisType}`);
        break;
      default:
        return;
    }
    this.scheduleAxisFlush(deviceId);
  }

  private applyDpadAxis(deviceId: string, state: GamepadState, x: number, y: number): void {
    const dpadX = this.clampAxis(x);
    const dpadY = this.clampAxis(y);
    state.buttons &= ~MoonlightButton.DPAD_MASK;
    if (dpadX > 0.5) {
      state.buttons |= MoonlightButton.RIGHT;
    } else if (dpadX < -0.5) {
      state.buttons |= MoonlightButton.LEFT;
    }
    if (dpadY > 0.5) {
      state.buttons |= MoonlightButton.DOWN;
    } else if (dpadY < -0.5) {
      state.buttons |= MoonlightButton.UP;
    }
    if (dpadX !== 0 || dpadY !== 0) {
      this.gcDpadAxisActive.add(deviceId);
    }
  }

  private scheduleAxisFlush(deviceId: string): void {
    this.gcAxisFlushPending.add(deviceId);
    if (this.gcAxisFlushTimerId !== -1) {
      return;
    }
    this.gcAxisFlushTimerId = setTimeout(() => {
      this.gcAxisFlushTimerId = -1;
      const pendingIds: string[] = Array.from(this.gcAxisFlushPending);
      this.gcAxisFlushPending.clear();
      pendingIds.forEach((id: string) => this.emitGCInput(id));
    }, 0);
  }

  private emitGCInput(deviceId: string): void {
    const slot = this.gcDeviceIdToSlot.get(deviceId);
    const state = this.gcDeviceStates.get(deviceId);
    if (slot === undefined || !state) {
      return;
    }
    this.listener?.onGamepadInput(slot, this.copyState(state));
  }

  private ensureGCDeviceState(deviceId: string): GamepadState | null {
    let state = this.gcDeviceStates.get(deviceId);
    if (state) {
      return state;
    }
    const cachedInfo = this.gcDeviceInfoCache.get(deviceId);
    if (cachedInfo) {
      this.registerGCDevice(deviceId, cachedInfo);
      state = this.gcDeviceStates.get(deviceId);
      return state || null;
    }
    return null;
  }

  private notifyExistingDevices(): void {
    if (!this.initialized || !this.useGameControllerKit) {
      return;
    }
    const devices = gameControllerService.getAllDevices();
    devices.forEach((info: GameControllerDeviceInfo) => {
      this.registerGCDevice(info.deviceId, info);
    });
  }

  private allocateSlot(): number {
    for (let index = 0; index < GamepadManager.MAX_CONTROLLERS; index += 1) {
      if (!this.slotOccupied[index]) {
        this.slotOccupied[index] = true;
        return index;
      }
    }
    return -1;
  }

  private allocateSlotForDevice(deviceKey: string): number {
    const existingSlot = this.deviceKeyToSlot.get(deviceKey);
    if (existingSlot !== undefined) {
      return existingSlot;
    }
    const slot = this.allocateSlot();
    if (slot >= 0) {
      this.deviceKeyToSlot.set(deviceKey, slot);
    }
    return slot;
  }

  private releaseSlotForDevice(deviceKey: string): void {
    const slot = this.deviceKeyToSlot.get(deviceKey);
    if (slot === undefined) {
      return;
    }
    this.slotOccupied[slot] = false;
    this.deviceKeyToSlot.delete(deviceKey);
  }

  private getInputKitSlot(deviceId: number): number {
    const deviceKey = this.controllerIdToDeviceKey.get(deviceId);
    if (!deviceKey) {
      return 0;
    }
    return this.deviceKeyToSlot.get(deviceKey) ?? 0;
  }

  private getControllerSlot(controllerId: number): number {
    const deviceKey = this.controllerIdToDeviceKey.get(controllerId);
    if (!deviceKey) {
      return 0;
    }
    return this.deviceKeyToSlot.get(deviceKey) ?? 0;
  }

  private handleUsbDeviceReconnect(deviceKey: string, newControllerId: number): void {
    const existingControllerId = this.usbDeviceKeyToId.get(deviceKey);
    if (existingControllerId !== undefined && existingControllerId !== newControllerId) {
      this.connectedDevices.delete(existingControllerId);
      this.deviceStates.delete(existingControllerId);
      this.deviceInfoMap.delete(existingControllerId);
      this.controllerIdToDeviceKey.delete(existingControllerId);
    }
  }

  private getControllerFriendlyName(vendorId: number, productId: number): string {
    if (vendorId === VendorId.MICROSOFT) {
      return 'Xbox Controller';
    }
    if (vendorId === VendorId.SONY) {
      if (productId === ProductId.DUALSENSE || productId === ProductId.DUALSENSE_EDGE) {
        return 'DualSense Controller';
      }
      return 'DualShock 4 Controller';
    }
    if (vendorId === VendorId.NINTENDO) {
      if (productId === ProductId.SWITCH_PRO) {
        return 'Switch Pro Controller';
      }
      return 'Nintendo Controller';
    }
    return `USB Controller (VID:0x${vendorId.toString(16)}, PID:0x${productId.toString(16)})`;
  }

  private registerUsbDevice(
    controllerId: number,
    deviceKey: string,
    name: string,
    vendorId: number,
    productId: number
  ): void {
    this.connectedDevices.set(controllerId, name);
    this.deviceStates.set(controllerId, this.createEmptyState());
    this.usbDeviceKeyToId.set(deviceKey, controllerId);
    this.controllerIdToDeviceKey.set(controllerId, deviceKey);
    this.deviceInfoMap.set(controllerId, {
      id: controllerId,
      name,
      bus: DeviceBusType.BUS_USB,
      vendor: vendorId,
      product: productId,
      isUsb: true,
      isBluetooth: false,
    });
  }

  private notifyStateChange(deviceId: number, state: GamepadState): void {
    this.listener?.onGamepadInput(this.getControllerSlot(deviceId), this.copyState(state));
  }

  private resolveInputKitDeviceId(deviceId: number, keyCode: number): number {
    if (this.connectedDevices.has(deviceId)) {
      return deviceId;
    }
    if (this.isSpecialKeyCode(keyCode)) {
      const existingDeviceIds = Array.from(this.connectedDevices.keys());
      return existingDeviceIds.length > 0 ? existingDeviceIds[0] : -1;
    }
    const deviceKey = `inputkit_${deviceId}`;
    const slot = this.allocateSlotForDevice(deviceKey);
    if (slot < 0) {
      return -1;
    }
    this.connectedDevices.set(deviceId, `Controller ${slot}`);
    this.deviceStates.set(deviceId, this.createEmptyState());
    this.controllerIdToDeviceKey.set(deviceId, deviceKey);
    this.listener?.onGamepadConnected(slot, `Controller ${slot}`, MoonlightControllerType.XBOX);
    return deviceId;
  }

  private resolveInputKitDeviceIdForAxis(deviceId: number, axisCode: number): number {
    if (this.connectedDevices.has(deviceId)) {
      return deviceId;
    }
    if (!this.isGamepadAxisCode(axisCode) || deviceId <= 0) {
      return -1;
    }
    const deviceKey = `inputkit_${deviceId}`;
    const slot = this.allocateSlotForDevice(deviceKey);
    if (slot < 0) {
      return -1;
    }
    this.connectedDevices.set(deviceId, `Controller ${slot}`);
    this.deviceStates.set(deviceId, this.createEmptyState());
    this.controllerIdToDeviceKey.set(deviceId, deviceKey);
    this.listener?.onGamepadConnected(slot, `Controller ${slot}`, MoonlightControllerType.XBOX);
    return deviceId;
  }

  private isKnownGCKeyDevice(deviceId: number): boolean {
    if (!this.useGameControllerKit || !this.hasActiveGcGamepad()) {
      return false;
    }
    if (this.connectedDevices.has(deviceId)) {
      return false;
    }
    return deviceId === 0;
  }

  private isSpecialKeyCode(keyCode: number): boolean {
    return keyCode >= SPECIAL_KEYCODE_MIN && keyCode <= SPECIAL_KEYCODE_MAX;
  }

  private isGamepadAxisCode(axisCode: number): boolean {
    return (
      axisCode === 0 ||
      axisCode === 1 ||
      axisCode === 2 ||
      axisCode === 5 ||
      axisCode === 9 ||
      axisCode === 10 ||
      axisCode === 17 ||
      axisCode === 18
    );
  }

  private clearPendingUsbRemovalTimers(): void {
    this.pendingUsbRemovalTimers.forEach((timerId: number) => {
      clearTimeout(timerId);
    });
    this.pendingUsbRemovalTimers.clear();
  }

  private clearUsbInputDevices(): void {
    const controllerIds = Array.from(this.deviceInfoMap.keys());
    controllerIds.forEach((controllerId: number) => {
      const info = this.deviceInfoMap.get(controllerId);
      if (!info || !info.isUsb) {
        return;
      }

      const slot = this.getControllerSlot(controllerId);
      const deviceKey = this.controllerIdToDeviceKey.get(controllerId);
      this.connectedDevices.delete(controllerId);
      this.deviceStates.delete(controllerId);
      this.deviceInfoMap.delete(controllerId);
      this.dpadAxisActive.delete(controllerId);

      if (deviceKey) {
        this.usbDeviceKeyToId.delete(deviceKey);
        this.controllerIdToDeviceKey.delete(controllerId);
        this.releaseSlotForDevice(deviceKey);
      }

      this.listener?.onGamepadInput(slot, this.createEmptyState());
      this.listener?.onGamepadDisconnected(slot);
    });
  }

  private firstGCDeviceId(): string {
    const iterator = this.gcDeviceStates.keys().next();
    return iterator.done ? '' : iterator.value;
  }

  private updateButtonState(state: GamepadState, buttonFlag: number, isPressed: boolean): void {
    if (isPressed) {
      state.buttons |= buttonFlag;
    } else {
      state.buttons &= ~buttonFlag;
    }
  }

  private updateTriggerButtonState(state: GamepadState, keyCode: number, isPressed: boolean): boolean {
    if (keyCode === 104 || keyCode === 2309) {
      state.leftTrigger = isPressed ? 1 : 0;
      return true;
    }
    if (keyCode === 105 || keyCode === 2310) {
      state.rightTrigger = isPressed ? 1 : 0;
      return true;
    }
    return false;
  }

  private emitInputKitInput(deviceId: number): void {
    const state = this.deviceStates.get(deviceId);
    if (!state) {
      return;
    }
    this.listener?.onGamepadInput(this.getInputKitSlot(deviceId), this.copyState(state));
  }

  private updateDpadHorizontal(state: GamepadState, value: number): void {
    if (value < 0) {
      state.buttons |= MoonlightButton.LEFT;
      state.buttons &= ~MoonlightButton.RIGHT;
    } else if (value > 0) {
      state.buttons |= MoonlightButton.RIGHT;
      state.buttons &= ~MoonlightButton.LEFT;
    } else {
      state.buttons &= ~(MoonlightButton.LEFT | MoonlightButton.RIGHT);
    }
  }

  private updateDpadVertical(state: GamepadState, value: number): void {
    if (value < 0) {
      state.buttons |= MoonlightButton.UP;
      state.buttons &= ~MoonlightButton.DOWN;
    } else if (value > 0) {
      state.buttons |= MoonlightButton.DOWN;
      state.buttons &= ~MoonlightButton.UP;
    } else {
      state.buttons &= ~(MoonlightButton.UP | MoonlightButton.DOWN);
    }
  }

  private copyState(state: GamepadState): GamepadState {
    return {
      buttons: state.buttons,
      leftStickX: state.leftStickX,
      leftStickY: state.leftStickY,
      rightStickX: state.rightStickX,
      rightStickY: state.rightStickY,
      leftTrigger: state.leftTrigger,
      rightTrigger: state.rightTrigger,
    };
  }

  private getPhysicalKey(deviceId: string, info: GameControllerDeviceInfo): string {
    if (info.physicalAddress && info.physicalAddress.length > 0) {
      return `pa:${info.physicalAddress}`;
    }
    if (info.name && info.product !== 0) {
      return `np:${info.name}:${info.product}`;
    }
    return `id:${deviceId}`;
  }

  private createEmptyState(): GamepadState {
    return {
      buttons: 0,
      leftStickX: 0,
      leftStickY: 0,
      rightStickX: 0,
      rightStickY: 0,
      leftTrigger: 0,
      rightTrigger: 0,
    };
  }

  private clampAxis(value: number): number {
    if (value > 1) {
      return 1;
    }
    if (value < -1) {
      return -1;
    }
    return Math.abs(value) < 0.0001 ? 0 : value;
  }

  private clampTrigger(value: number): number {
    if (value > 1) {
      return 1;
    }
    if (value < 0) {
      return 0;
    }
    return Math.abs(value) < 0.0001 ? 0 : value;
  }

  private normalizeTriggerAxis(value: number, key: string): number {
    if (value < 0) {
      this.triggerAxisSignedMode.set(key, true);
    }
    if (this.triggerAxisSignedMode.get(key)) {
      return this.clampTrigger((value + 1) / 2);
    }
    return this.clampTrigger(value);
  }
}

export const gamepadManager: GamepadManager = GamepadManager.getInstance();
