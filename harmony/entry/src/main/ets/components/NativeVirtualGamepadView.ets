import {
  Descriptor, ViewBaseProps, RNComponentContext, RNViewBase,
} from '@rnoh/react-native-openharmony';

const EVENT_NAME: string = 'NativeVirtualGamepadReport';
const GAMEPAD_INDEX: number = 0;
const STICK_RADIUS: number = 150;
const STICK_INPUT_RADIUS: number = 42;
const LEFT_VISUAL_STICK_RADIUS: number = 58;
const RIGHT_VISUAL_STICK_RADIUS: number = 66;
const LEFT_VISUAL_HANDLE_RADIUS: number = 28;
const RIGHT_VISUAL_HANDLE_RADIUS: number = 34;
const FACE_BUTTON_SIZE: number = 48;
const DPAD_SIZE: number = 132;
const DPAD_CELL_SIZE: number = 44;
const SYSTEM_BUTTON_HEIGHT: number = 34;
const SYSTEM_SIDE_BUTTON_WIDTH: number = 66;
const SYSTEM_GUIDE_BUTTON_SIZE: number = 42;
const CONTROL_PRESSED: string = '#805090FF';
const CONTROL_SURFACE: string = 'rgba(0, 0, 0, 0.20)';
const CONTROL_BORDER: string = '#7AFFFFFF';
const CONTROL_ACCENT: string = '#5090FF';

interface NativeVirtualGamepadViewProps extends ViewBaseProps {
  opacityValue: number;
  joystickMode: number;
}

type NativeVirtualGamepadDescriptor = Descriptor<'NativeVirtualGamepadView', NativeVirtualGamepadViewProps>;

interface NativeGamepadReport {
  GamepadIndex: number;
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

class TouchPoint {
  id: number = 0;
  x: number = 0;
  y: number = 0;

  constructor(id: number, x: number, y: number) {
    this.id = id;
    this.x = x;
    this.y = y;
  }
}

class StickOrigin {
  x: number = 0;
  y: number = 0;

  constructor(x: number, y: number) {
    this.x = x;
    this.y = y;
  }
}

class StickFrame {
  axisX: number = 0;
  axisY: number = 0;
  handleX: number = 0;
  handleY: number = 0;

  constructor(axisX: number, axisY: number, handleX: number, handleY: number) {
    this.axisX = axisX;
    this.axisY = axisY;
    this.handleX = handleX;
    this.handleY = handleY;
  }
}

class ButtonZone {
  name: string = '';
  x: number = 0;
  y: number = 0;
  width: number = 0;
  height: number = 0;

  constructor(name: string, x: number, y: number, width: number, height: number) {
    this.name = name;
    this.x = x;
    this.y = y;
    this.width = width;
    this.height = height;
  }

  contains(x: number, y: number): boolean {
    return x >= this.x && x <= this.x + this.width && y >= this.y && y <= this.y + this.height;
  }
}

@Component
struct NativeStickVisual {
  @Prop originX: number = 0;
  @Prop originY: number = 0;
  @Prop handleX: number = 0;
  @Prop handleY: number = 0;
  @Prop visualRadius: number = LEFT_VISUAL_STICK_RADIUS;
  @Prop handleRadius: number = LEFT_VISUAL_HANDLE_RADIUS;
  @Prop opacityValue: number = 1;
  @Prop label: string = '';

  build() {
    Stack() {
      Ellipse()
        .width(this.visualRadius * 2)
        .height(this.visualRadius * 2)
        .fill('transparent')
        .stroke('rgba(255, 255, 255, 0.42)')
        .strokeWidth(1.5)
        .position({ x: 0, y: 0 })
      Ellipse()
        .width(this.visualRadius * 2 * 0.15)
        .height(this.visualRadius * 2 * 0.15)
        .fill('transparent')
        .stroke('rgba(255, 255, 255, 0.24)')
        .strokeWidth(0.5)
        .position({
          x: this.visualRadius - this.visualRadius * 0.15,
          y: this.visualRadius - this.visualRadius * 0.15,
        })
      Ellipse()
        .width(this.handleRadius * 2)
        .height(this.handleRadius * 2)
        .fill(CONTROL_PRESSED)
        .stroke(CONTROL_ACCENT)
        .strokeWidth(1.5)
        .strokeOpacity(0.72)
        .position({
          x: this.visualRadius - this.handleRadius,
          y: this.visualRadius - this.handleRadius,
        })
        .translate({ x: this.handleX, y: this.handleY })
      Text(this.label)
        .fontSize(11)
        .fontColor('rgba(255, 255, 255, 0.72)')
        .fontWeight(FontWeight.Medium)
        .textAlign(TextAlign.Center)
        .width(this.handleRadius * 2)
        .height(this.handleRadius * 2)
        .position({
          x: this.visualRadius - this.handleRadius,
          y: this.visualRadius - this.handleRadius,
        })
        .translate({ x: this.handleX, y: this.handleY })
    }
    .width(this.visualRadius * 2)
    .height(this.visualRadius * 2)
    .opacity(this.opacityValue)
    .clip(false)
    .position({ x: this.originX - this.visualRadius, y: this.originY - this.visualRadius })
  }
}

type StickMovementCallback = (isRightStick: boolean, x: number, y: number) => void;
type StickReleaseCallback = (isRightStick: boolean) => void;

@Component
struct NativeMoonlightJoystick {
  @Prop areaWidth: number = 200;
  @Prop areaHeight: number = 200;
  @Prop stickRadius: number = 58;
  @Prop innerRadius: number = 28;
  @Prop opacityValue: number = 0.7;
  @Prop isRightStick: boolean = false;
  @Prop freeMode: boolean = true;

  onMovement: StickMovementCallback = (_isRightStick: boolean, _x: number, _y: number): void => {};
  onRelease: StickReleaseCallback = (_isRightStick: boolean): void => {};

  @State private isPressed: boolean = false;
  @State private centerX: number = 0;
  @State private centerY: number = 0;
  @State private stickOffsetX: number = 0;
  @State private stickOffsetY: number = 0;

  private trackingTouchId: number = -1;
  private deadzone: number = 0.15;
  private touchDownTime: number = 0;
  private deadzoneActive: boolean = true;
  private static readonly DEADZONE_TIMEOUT_MS: number = 150;

  private getMaxTravel(): number {
    return Math.max(1, this.stickRadius - this.innerRadius);
  }

  private findTrackedTouch(touches: TouchObject[]): TouchObject | null {
    for (let i = 0; i < touches.length; i++) {
      if (touches[i].id === this.trackingTouchId) {
        return touches[i];
      }
    }
    return null;
  }

  private updateStickPosition(dx: number, dy: number): void {
    const maxTravel = this.getMaxTravel();
    let distance = Math.sqrt(dx * dx + dy * dy);
    const angle = Math.atan2(dy, dx);

    if (distance > maxTravel) {
      distance = maxTravel;
    }

    this.stickOffsetX = distance * Math.cos(angle);
    this.stickOffsetY = distance * Math.sin(angle);

    const normalizedX = this.stickOffsetX / maxTravel;
    const normalizedY = this.stickOffsetY / maxTravel;
    const magnitude = Math.sqrt(normalizedX * normalizedX + normalizedY * normalizedY);

    if (this.deadzoneActive && Date.now() - this.touchDownTime > NativeMoonlightJoystick.DEADZONE_TIMEOUT_MS) {
      this.deadzoneActive = false;
    }
    if (magnitude > this.deadzone) {
      this.deadzoneActive = false;
    }

    let outX = 0;
    let outY = 0;
    if (!(this.deadzoneActive && magnitude < this.deadzone) && magnitude > 0) {
      const effectiveDeadzone = this.deadzoneActive ? this.deadzone : 0;
      if (magnitude > effectiveDeadzone) {
        const remapScale = effectiveDeadzone > 0
          ? (magnitude - effectiveDeadzone) / (1 - effectiveDeadzone)
          : magnitude;
        const factor = remapScale / magnitude;
        outX = normalizedX * factor;
        outY = normalizedY * factor;
      }
    }

    this.onMovement(this.isRightStick, outX, outY);
  }

  private resetStick(): void {
    this.trackingTouchId = -1;
    this.isPressed = false;
    this.stickOffsetX = 0;
    this.stickOffsetY = 0;
    this.onMovement(this.isRightStick, 0, 0);
    this.onRelease(this.isRightStick);
  }

  private handleTouch(event: TouchEvent): void {
    event.stopPropagation();

    if (event.type === TouchType.Down) {
      const changed = event.changedTouches;
      if (changed.length === 0 || this.trackingTouchId >= 0) {
        return;
      }
      const touch = changed[0];
      this.trackingTouchId = touch.id;
      this.isPressed = true;
      this.centerX = this.freeMode ? touch.x : this.areaWidth / 2;
      this.centerY = this.freeMode ? touch.y : this.areaHeight / 2;
      this.touchDownTime = Date.now();
      this.deadzoneActive = true;
      this.updateStickPosition(touch.x - this.centerX, touch.y - this.centerY);
      return;
    }

    if (event.type === TouchType.Move) {
      if (this.trackingTouchId < 0) {
        return;
      }
      const touch = this.findTrackedTouch(event.touches);
      if (touch !== null) {
        this.updateStickPosition(touch.x - this.centerX, touch.y - this.centerY);
      }
      return;
    }

    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      const changed = event.changedTouches;
      for (let i = 0; i < changed.length; i++) {
        if (changed[i].id === this.trackingTouchId) {
          this.resetStick();
          return;
        }
      }
    }
  }

  @Builder
  private joystickVisual(centerX: number, centerY: number) {
    Stack() {
      Ellipse()
        .width(this.stickRadius * 2)
        .height(this.stickRadius * 2)
        .fill('transparent')
        .stroke('rgba(255, 255, 255, 0.42)')
        .strokeWidth(1.5)
        .position({ x: 0, y: 0 })
      Ellipse()
        .width(this.stickRadius * 2 * this.deadzone)
        .height(this.stickRadius * 2 * this.deadzone)
        .fill('transparent')
        .stroke('rgba(255, 255, 255, 0.24)')
        .strokeWidth(0.5)
        .position({
          x: this.stickRadius - this.stickRadius * this.deadzone,
          y: this.stickRadius - this.stickRadius * this.deadzone,
        })
      Ellipse()
        .width(this.innerRadius * 2)
        .height(this.innerRadius * 2)
        .fill(this.isPressed ? CONTROL_PRESSED : 'transparent')
        .stroke(this.isPressed ? CONTROL_ACCENT : 'rgba(255, 255, 255, 0.35)')
        .strokeWidth(1.5)
        .strokeOpacity(this.isPressed ? 0.72 : 0.35)
        .position({
          x: this.stickRadius - this.innerRadius + this.stickOffsetX,
          y: this.stickRadius - this.innerRadius + this.stickOffsetY,
        })
      Text(this.isRightStick ? 'R' : 'L')
        .fontSize(11)
        .fontColor('rgba(255, 255, 255, 0.72)')
        .fontWeight(FontWeight.Medium)
        .textAlign(TextAlign.Center)
        .width(this.innerRadius * 2)
        .height(this.innerRadius * 2)
        .position({
          x: this.stickRadius - this.innerRadius + this.stickOffsetX,
          y: this.stickRadius - this.innerRadius + this.stickOffsetY,
        })
    }
    .width(this.stickRadius * 2)
    .height(this.stickRadius * 2)
    .clip(false)
    .position({ x: centerX - this.stickRadius, y: centerY - this.stickRadius })
  }

  build() {
    Stack() {
      Rect()
        .width('100%')
        .height('100%')
        .fill('#01000000')

      if (this.freeMode) {
        if (this.isPressed) {
          this.joystickVisual(this.centerX, this.centerY)
        }
      } else {
        this.joystickVisual(this.areaWidth / 2, this.areaHeight / 2)
      }
    }
    .width(this.areaWidth)
    .height(this.areaHeight)
    .clip(false)
    .opacity(this.opacityValue)
    .hitTestBehavior(HitTestMode.Block)
    .onTouch((event: TouchEvent) => {
      this.handleTouch(event);
    })
  }
}

@Component
export struct NativeVirtualGamepadView {
  public static readonly NAME: string = 'NativeVirtualGamepadView';
  public ctx: RNComponentContext = Object() as RNComponentContext;
  public tag: number = 0;

  @State private opacityValue: number = 0.7;
  @State private joystickMode: number = 1;
  @State private viewWidth: number = 0;
  @State private viewHeight: number = 0;
  @State private pressedTargets: string = '';
  @State private leftStickVisible: boolean = false;
  @State private leftStickOriginX: number = 0;
  @State private leftStickOriginY: number = 0;
  @State private leftStickHandleX: number = 0;
  @State private leftStickHandleY: number = 0;
  @State private rightStickVisible: boolean = false;
  @State private rightStickOriginX: number = 0;
  @State private rightStickOriginY: number = 0;
  @State private rightStickHandleX: number = 0;
  @State private rightStickHandleY: number = 0;

  private activeTouches: Map<number, TouchPoint> = new Map();
  private activeTargets: Map<number, string> = new Map();
  private stickOrigins: Map<number, StickOrigin> = new Map();

  aboutToAppear(): void {
    const descriptor = this.ctx.descriptorRegistry.getDescriptor<NativeVirtualGamepadDescriptor>(this.tag);
    this.updateProps(descriptor);
    this.ctx.descriptorRegistry.subscribeToDescriptorChanges(this.tag, (newDescriptor) => {
      this.updateProps(newDescriptor as NativeVirtualGamepadDescriptor);
    });
  }

  private updateProps(descriptor: NativeVirtualGamepadDescriptor | undefined): void {
    if (!descriptor || !descriptor.props) {
      return;
    }
    this.opacityValue = this.normalizeOpacity(
      typeof descriptor.props.opacityValue === 'number' ? descriptor.props.opacityValue : 0.7,
    );
    this.joystickMode =
      typeof descriptor.props.joystickMode === 'number' ? descriptor.props.joystickMode : 1;
  }

  private createEmptyState(): NativeGamepadReport {
    return {
      GamepadIndex: GAMEPAD_INDEX,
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
    };
  }

  private getButtonZones(): ButtonZone[] {
    const width = this.viewWidth;
    const height = this.viewHeight;
    const center = width * 0.5;
    const freeJoystick = this.joystickMode === 1;
    const dpadX = this.getDpadX();
    const dpadY = this.getDpadY();
    return [
      new ButtonZone('LeftTrigger', 30, 40, 60, 60),
      new ButtonZone('RightTrigger', width - 90, 30, 60, 60),
      new ButtonZone('LeftShoulder', 30, 110, 50, 50),
      new ButtonZone('RightShoulder', width - 80, 100, 50, 50),
      new ButtonZone('DPad', dpadX, dpadY, DPAD_SIZE, DPAD_SIZE),
      new ButtonZone('A', width - 124, height - 79, FACE_BUTTON_SIZE, FACE_BUTTON_SIZE),
      new ButtonZone('B', width - 79, height - 124, FACE_BUTTON_SIZE, FACE_BUTTON_SIZE),
      new ButtonZone('X', width - 164, height - 124, FACE_BUTTON_SIZE, FACE_BUTTON_SIZE),
      new ButtonZone('Y', width - 124, height - 169, FACE_BUTTON_SIZE, FACE_BUTTON_SIZE),
      new ButtonZone('LeftThumb', 225, height - (freeJoystick ? 80 : 130), 50, 50),
      new ButtonZone('RightThumb', width - (freeJoystick ? 275 : 285), height - (freeJoystick ? 80 : 90), 50, 50),
      new ButtonZone('View', center - 111, height - 50, SYSTEM_SIDE_BUTTON_WIDTH, SYSTEM_BUTTON_HEIGHT),
      new ButtonZone('Nexus', center - 21, height - 54, SYSTEM_GUIDE_BUTTON_SIZE, SYSTEM_GUIDE_BUTTON_SIZE),
      new ButtonZone('Menu', center + 45, height - 50, SYSTEM_SIDE_BUTTON_WIDTH, SYSTEM_BUTTON_HEIGHT),
    ];
  }

  private resolveTarget(point: TouchPoint): string {
    const zones = this.getButtonZones();
    for (let i = 0; i < zones.length; i++) {
      if (zones[i].contains(point.x, point.y)) {
        return zones[i].name;
      }
    }

    if (this.joystickMode === 0) {
      const fixedSize = 180;
      const leftStick = new ButtonZone('LeftStick', 132, this.viewHeight - 284, fixedSize, fixedSize);
      const rightStick = new ButtonZone('RightStick', this.viewWidth - 312, this.viewHeight - 244, fixedSize, fixedSize);
      if (leftStick.contains(point.x, point.y)) {
        return 'LeftStick';
      }
      if (rightStick.contains(point.x, point.y)) {
        return 'RightStick';
      }
      return 'None';
    }

    return point.x < this.viewWidth * 0.5 ? 'LeftStick' : 'RightStick';
  }

  private setButton(state: NativeGamepadReport, name: string): void {
    switch (name) {
      case 'A':
        state.A = 1;
        break;
      case 'B':
        state.B = 1;
        break;
      case 'X':
        state.X = 1;
        break;
      case 'Y':
        state.Y = 1;
        break;
      case 'LeftShoulder':
        state.LeftShoulder = 1;
        break;
      case 'RightShoulder':
        state.RightShoulder = 1;
        break;
      case 'LeftTrigger':
        state.LeftTrigger = 1;
        break;
      case 'RightTrigger':
        state.RightTrigger = 1;
        break;
      case 'View':
        state.View = 1;
        break;
      case 'Menu':
        state.Menu = 1;
        break;
      case 'LeftThumb':
        state.LeftThumb = 1;
        break;
      case 'RightThumb':
        state.RightThumb = 1;
        break;
      case 'DPadUp':
        state.DPadUp = 1;
        break;
      case 'DPadDown':
        state.DPadDown = 1;
        break;
      case 'DPadLeft':
        state.DPadLeft = 1;
        break;
      case 'DPadRight':
        state.DPadRight = 1;
        break;
      case 'Nexus':
        state.Nexus = 1;
        break;
      default:
        break;
    }
  }

  private normalizeAxis(value: number): number {
    if (value > 1) {
      return 1;
    }
    if (value < -1) {
      return -1;
    }
    return Math.round(value * 100) / 100;
  }

  private getDpadX(): number {
    return 18;
  }

  private getDpadY(): number {
    return this.viewHeight - DPAD_SIZE - 18;
  }

  private appendDpadState(state: NativeGamepadReport, point: TouchPoint): string {
    const localX = point.x - this.getDpadX();
    const localY = point.y - this.getDpadY();
    const oneThird = DPAD_SIZE / 3;
    const twoThirds = oneThird * 2;
    let pressedTargets = '';

    if (localX < oneThird) {
      state.DPadLeft = 1;
      pressedTargets += 'DPadLeft|';
    }
    if (localX > twoThirds) {
      state.DPadRight = 1;
      pressedTargets += 'DPadRight|';
    }
    if (localY < oneThird) {
      state.DPadUp = 1;
      pressedTargets += 'DPadUp|';
    }
    if (localY > twoThirds) {
      state.DPadDown = 1;
      pressedTargets += 'DPadDown|';
    }

    return pressedTargets;
  }

  private getStickFrame(point: TouchPoint, origin: StickOrigin): StickFrame {
    const dx = point.x - origin.x;
    const dy = point.y - origin.y;
    const length = Math.sqrt(dx * dx + dy * dy);
    if (length <= 0) {
      return new StickFrame(0, 0, 0, 0);
    }

    const strength = length > STICK_INPUT_RADIUS ? 1 : length / STICK_INPUT_RADIUS;
    const normalizedX = dx / length;
    const normalizedY = dy / length;
    let axisX = 0;
    let axisY = 0;

    if (Math.abs(normalizedX) > Math.abs(normalizedY)) {
      axisX = normalizedX > 0 ? strength : -strength;
      axisY = (normalizedY / Math.abs(normalizedX)) * strength;
    } else {
      axisX = (normalizedX / Math.abs(normalizedY)) * strength;
      axisY = normalizedY > 0 ? strength : -strength;
    }

    return new StickFrame(
      this.normalizeAxis(axisX),
      this.normalizeAxis(axisY),
      normalizedX * strength * STICK_RADIUS,
      normalizedY * strength * STICK_RADIUS,
    );
  }

  private applyStick(state: NativeGamepadReport, id: number, point: TouchPoint, isRight: boolean): StickFrame {
    let origin = this.stickOrigins.get(id);
    if (!origin) {
      origin = new StickOrigin(point.x, point.y);
      this.stickOrigins.set(id, origin);
    }
    const frame = this.getStickFrame(point, origin);
    if (isRight) {
      state.RightThumbXAxis = frame.axisX;
      state.RightThumbYAxis = frame.axisY;
    } else {
      state.LeftThumbXAxis = frame.axisX;
      state.LeftThumbYAxis = frame.axisY;
    }
    return frame;
  }

  private recomputeState(): void {
    const state = this.createEmptyState();
    let nextPressedTargets = '|';
    let nextLeftVisible = false;
    let nextLeftOriginX = 0;
    let nextLeftOriginY = 0;
    let nextLeftHandleX = 0;
    let nextLeftHandleY = 0;
    let nextRightVisible = false;
    let nextRightOriginX = 0;
    let nextRightOriginY = 0;
    let nextRightHandleX = 0;
    let nextRightHandleY = 0;

    this.activeTouches.forEach((point: TouchPoint, id: number) => {
      let target = this.activeTargets.get(id);
      if (!target) {
        target = this.resolveTarget(point);
        this.activeTargets.set(id, target);
      }

      if (target === 'LeftStick' || target === 'RightStick') {
        const isRight = target === 'RightStick';
        const frame = this.applyStick(state, id, point, isRight);
        const origin = this.stickOrigins.get(id);
        if (origin) {
          if (isRight) {
            nextRightVisible = true;
            nextRightOriginX = origin.x;
            nextRightOriginY = origin.y;
            nextRightHandleX = frame.handleX;
            nextRightHandleY = frame.handleY;
          } else {
            nextLeftVisible = true;
            nextLeftOriginX = origin.x;
            nextLeftOriginY = origin.y;
            nextLeftHandleX = frame.handleX;
            nextLeftHandleY = frame.handleY;
          }
        }
      } else if (target === 'DPad') {
        nextPressedTargets += this.appendDpadState(state, point);
      } else {
        this.setButton(state, target);
        if (target !== 'None') {
          nextPressedTargets += `${target}|`;
        }
      }
    });

    this.pressedTargets = nextPressedTargets;
    this.leftStickVisible = nextLeftVisible;
    this.leftStickOriginX = nextLeftOriginX;
    this.leftStickOriginY = nextLeftOriginY;
    this.leftStickHandleX = nextLeftHandleX;
    this.leftStickHandleY = nextLeftHandleY;
    this.rightStickVisible = nextRightVisible;
    this.rightStickOriginX = nextRightOriginX;
    this.rightStickOriginY = nextRightOriginY;
    this.rightStickHandleX = nextRightHandleX;
    this.rightStickHandleY = nextRightHandleY;

    this.ctx.rnInstance.emitDeviceEvent(EVENT_NAME, { params: state });
  }

  private updateActiveTouches(event: TouchEvent): void {
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      for (let i = 0; i < event.changedTouches.length; i++) {
        const touch = event.changedTouches[i];
        this.activeTouches.delete(touch.id);
        this.activeTargets.delete(touch.id);
        this.stickOrigins.delete(touch.id);
      }
    } else {
      if (event.type === TouchType.Move && event.touches.length > 0) {
        const currentTouchIds: Set<number> = new Set<number>();
        for (let i = 0; i < event.touches.length; i++) {
          currentTouchIds.add(event.touches[i].id);
        }
        const staleTouchIds: Array<number> = new Array<number>();
        this.activeTouches.forEach((_point: TouchPoint, id: number) => {
          if (!currentTouchIds.has(id)) {
            staleTouchIds.push(id);
          }
        });
        for (let i = 0; i < staleTouchIds.length; i++) {
          const id = staleTouchIds[i];
          this.activeTouches.delete(id);
          this.activeTargets.delete(id);
          this.stickOrigins.delete(id);
        }
      }
      for (let i = 0; i < event.touches.length; i++) {
        const touch = event.touches[i];
        const point = new TouchPoint(touch.id, touch.x, touch.y);
        this.activeTouches.set(touch.id, point);
        if (event.type === TouchType.Down || !this.activeTargets.has(touch.id)) {
          const target = this.resolveTarget(point);
          this.activeTargets.set(touch.id, target);
          if (target === 'LeftStick' || target === 'RightStick') {
            this.stickOrigins.set(touch.id, new StickOrigin(point.x, point.y));
          }
        }
      }
    }
    this.recomputeState();
  }

  private isPressed(name: string): boolean {
    return this.pressedTargets.indexOf(`|${name}|`) >= 0;
  }

  private normalizeOpacity(value: number): number {
    if (value > 1) {
      return 1;
    }
    if (value < 0) {
      return 0;
    }
    return value;
  }

  private neutralFill(name: string): string {
    if (this.isPressed(name)) {
      return 'rgba(80, 144, 255, 0.52)';
    }
    return CONTROL_SURFACE;
  }

  private neutralTextColor(name: string): string {
    return this.isPressed(name) ? '#A8C9FF' : 'rgba(255, 255, 255, 0.82)';
  }

  private withAlpha(color: string, alpha: number): string {
    const hex = Math.round(alpha * 255).toString(16).padStart(2, '0');
    return `#${hex}${color.substring(1)}`;
  }

  private buttonBorderColor(name: string, accentColor: string): string {
    if (accentColor !== '') {
      return this.isPressed(name) ? accentColor : this.withAlpha(accentColor, 0.72);
    }
    return this.isPressed(name) ? 'rgba(80, 144, 255, 0.92)' : CONTROL_BORDER;
  }

  private buttonTextColor(name: string, accentColor: string): string {
    if (accentColor !== '') {
      return this.isPressed(name) ? accentColor : this.withAlpha(accentColor, 0.8);
    }
    return this.neutralTextColor(name);
  }

  private systemIconColor(name: string): string {
    return this.isPressed(name) ? '#A8C9FF' : 'rgba(255, 255, 255, 0.80)';
  }

  @Builder
  private gamepadButton(name: string, label: string, x: number, y: number, width: number, height: number, accentColor: string) {
    Text(label)
      .fontSize(label.length > 4 ? 10 : (label.length > 2 ? 11 : 18))
      .fontWeight(FontWeight.Bold)
      .fontColor(this.buttonTextColor(name, accentColor))
      .textAlign(TextAlign.Center)
      .width(width)
      .height(height)
      .borderRadius(Math.min(width, height) / 2)
      .backgroundColor(this.neutralFill(name))
      .opacity(this.opacityValue)
      .border({ width: this.isPressed(name) ? 1.5 : 1, color: this.buttonBorderColor(name, accentColor) })
      .position({ x, y })
  }

  @Builder
  private dpadCell(
    name: string,
    label: string,
    x: number,
    y: number,
    topLeft: number,
    topRight: number,
    bottomLeft: number,
    bottomRight: number,
  ) {
    Column() {
      Text(label)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.isPressed(name) ? '#A8C9FF' : 'rgba(255, 255, 255, 0.82)')
    }
    .width(DPAD_CELL_SIZE)
    .height(DPAD_CELL_SIZE)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.neutralFill(name))
    .borderRadius({
      topLeft: topLeft,
      topRight: topRight,
      bottomLeft: bottomLeft,
      bottomRight: bottomRight,
    })
    .border({
      width: this.isPressed(name) ? 1.5 : 1,
      color: this.isPressed(name) ? 'rgba(80, 144, 255, 0.92)' : 'rgba(255, 255, 255, 0.50)',
    })
    .position({ x, y })
  }

  @Builder
  private dpadVisual(x: number, y: number) {
    Stack() {
      Rect()
        .width(DPAD_SIZE)
        .height(DPAD_SIZE)
        .fill('#01000000')
        .borderRadius(14)
      this.dpadCell(
        'DPadUp',
        '▴',
        DPAD_CELL_SIZE,
        0,
        14,
        14,
        0,
        0,
      )
      this.dpadCell(
        'DPadLeft',
        '◂',
        0,
        DPAD_CELL_SIZE,
        14,
        0,
        14,
        0,
      )
      Circle()
        .width(8)
        .height(8)
        .fill('#FFFFFF')
        .fillOpacity(0.28)
        .position({ x: DPAD_CELL_SIZE + 18, y: DPAD_CELL_SIZE + 18 })
      this.dpadCell(
        'DPadRight',
        '▸',
        DPAD_CELL_SIZE * 2,
        DPAD_CELL_SIZE,
        0,
        14,
        0,
        14,
      )
      this.dpadCell(
        'DPadDown',
        '▾',
        DPAD_CELL_SIZE,
        DPAD_CELL_SIZE * 2,
        0,
        0,
        14,
        14,
      )
    }
    .width(DPAD_SIZE)
    .height(DPAD_SIZE)
    .opacity(this.opacityValue)
    .position({ x, y })
  }

  @Builder
  private systemSideButton(name: string, variant: string, x: number, y: number) {
    Column() {
      if (variant === 'view') {
        Stack() {
          Rect()
            .width(14)
            .height(10)
            .fill('transparent')
            .stroke(this.systemIconColor(name))
            .strokeWidth(1.5)
            .borderRadius(2)
            .position({ x: 2, y: 4 })
          Rect()
            .width(14)
            .height(10)
            .fill('transparent')
            .stroke(this.systemIconColor(name))
            .strokeWidth(1.5)
            .borderRadius(2)
            .position({ x: 8, y: 0 })
        }
        .width(24)
        .height(16)
      } else {
        Column({ space: 4 }) {
          Rect()
            .width(20)
            .height(2)
            .fill(this.systemIconColor(name))
            .borderRadius(1)
          Rect()
            .width(20)
            .height(2)
            .fill(this.systemIconColor(name))
            .borderRadius(1)
          Rect()
            .width(20)
            .height(2)
            .fill(this.systemIconColor(name))
            .borderRadius(1)
        }
        .width(24)
        .height(16)
        .justifyContent(FlexAlign.Center)
      }
    }
    .width(SYSTEM_SIDE_BUTTON_WIDTH)
    .height(SYSTEM_BUTTON_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.neutralFill(name))
    .borderRadius(SYSTEM_BUTTON_HEIGHT / 2)
    .border({
      width: this.isPressed(name) ? 1.5 : 1,
      color: this.isPressed(name) ? 'rgba(80, 144, 255, 0.92)' : 'rgba(255, 255, 255, 0.46)',
    })
    .opacity(this.opacityValue)
    .position({ x, y })
  }

  @Builder
  private guideButton(x: number, y: number) {
    Column() {
      Text('◉')
        .fontSize(18)
        .fontColor(this.isPressed('Nexus') ? '#A8C9FF' : 'rgba(166, 214, 255, 0.88)')
    }
    .width(SYSTEM_GUIDE_BUTTON_SIZE)
    .height(SYSTEM_GUIDE_BUTTON_SIZE)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.neutralFill('Nexus'))
    .borderRadius(SYSTEM_GUIDE_BUTTON_SIZE / 2)
    .border({
      width: this.isPressed('Nexus') ? 1.5 : 1.5,
      color: this.isPressed('Nexus') ? 'rgba(80, 144, 255, 0.92)' : 'rgba(126, 184, 224, 0.55)',
    })
    .opacity(this.opacityValue)
    .position({ x, y })
  }

  @Builder
  private idleStickHint(centerX: number, centerY: number, size: number) {
    Stack() {
      Ellipse()
        .width(size)
        .height(size)
        .fill('transparent')
        .stroke('rgba(255, 255, 255, 0.36)')
        .strokeWidth(1)
      Ellipse()
        .width(size * 0.42)
        .height(size * 0.42)
        .fill('transparent')
        .stroke('rgba(255, 255, 255, 0.70)')
        .strokeWidth(1.5)
    }
    .width(size)
    .height(size)
    .alignContent(Alignment.Center)
    .opacity(this.opacityValue)
    .position({ x: centerX - size / 2, y: centerY - size / 2 })
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Stack() {
        if (this.viewWidth > 0 && this.viewHeight > 0) {
          if (this.joystickMode === 0 && !this.leftStickVisible) {
            this.idleStickHint(222, this.viewHeight - 194, 132)
          }
          if (this.joystickMode === 0 && !this.rightStickVisible) {
            this.idleStickHint(this.viewWidth - 222, this.viewHeight - 154, 132)
          }
          if (this.leftStickVisible) {
            NativeStickVisual({
              originX: this.leftStickOriginX,
              originY: this.leftStickOriginY,
              handleX: (this.leftStickHandleX / STICK_RADIUS) * LEFT_VISUAL_STICK_RADIUS,
              handleY: (this.leftStickHandleY / STICK_RADIUS) * LEFT_VISUAL_STICK_RADIUS,
              visualRadius: LEFT_VISUAL_STICK_RADIUS,
              handleRadius: LEFT_VISUAL_HANDLE_RADIUS,
              opacityValue: this.opacityValue,
              label: 'L',
            })
          }
          if (this.rightStickVisible) {
            NativeStickVisual({
              originX: this.rightStickOriginX,
              originY: this.rightStickOriginY,
              handleX: (this.rightStickHandleX / STICK_RADIUS) * RIGHT_VISUAL_STICK_RADIUS,
              handleY: (this.rightStickHandleY / STICK_RADIUS) * RIGHT_VISUAL_STICK_RADIUS,
              visualRadius: RIGHT_VISUAL_STICK_RADIUS,
              handleRadius: RIGHT_VISUAL_HANDLE_RADIUS,
              opacityValue: this.opacityValue,
              label: 'R',
            })
          }
          this.gamepadButton('LeftTrigger', 'LT', 30, 40, 60, 60, '')
          this.gamepadButton('RightTrigger', 'RT', this.viewWidth - 90, 30, 60, 60, '')
          this.gamepadButton('LeftShoulder', 'LB', 30, 110, 50, 50, '')
          this.gamepadButton('RightShoulder', 'RB', this.viewWidth - 80, 100, 50, 50, '')
          this.dpadVisual(this.getDpadX(), this.getDpadY())
          this.gamepadButton('A', 'A', this.viewWidth - 124, this.viewHeight - 79, FACE_BUTTON_SIZE, FACE_BUTTON_SIZE, '#7DB700')
          this.gamepadButton('B', 'B', this.viewWidth - 79, this.viewHeight - 124, FACE_BUTTON_SIZE, FACE_BUTTON_SIZE, '#EF4E29')
          this.gamepadButton('X', 'X', this.viewWidth - 164, this.viewHeight - 124, FACE_BUTTON_SIZE, FACE_BUTTON_SIZE, '#009FEB')
          this.gamepadButton('Y', 'Y', this.viewWidth - 124, this.viewHeight - 169, FACE_BUTTON_SIZE, FACE_BUTTON_SIZE, '#FEB504')
          this.gamepadButton(
            'LeftThumb',
            'L3',
            225,
            this.viewHeight - (this.joystickMode === 1 ? 80 : 130),
            50,
            50,
            '',
          )
          this.gamepadButton(
            'RightThumb',
            'R3',
            this.viewWidth - (this.joystickMode === 1 ? 275 : 285),
            this.viewHeight - (this.joystickMode === 1 ? 80 : 90),
            50,
            50,
            '',
          )
          this.systemSideButton('View', 'view', this.viewWidth * 0.5 - 111, this.viewHeight - 50)
          this.guideButton(this.viewWidth * 0.5 - 21, this.viewHeight - 54)
          this.systemSideButton('Menu', 'menu', this.viewWidth * 0.5 + 45, this.viewHeight - 50)
        }
      }
      .width('100%')
      .height('100%')
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.viewWidth = Number(newArea.width);
        this.viewHeight = Number(newArea.height);
      })
      .onTouch((event: TouchEvent) => {
        this.updateActiveTouches(event);
      })
    }
  }
}
