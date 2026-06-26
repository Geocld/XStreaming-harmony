import {
  Descriptor, ViewBaseProps, RNComponentContext, RNViewBase,
} from '@rnoh/react-native-openharmony';

const EVENT_NAME: string = 'NativeVirtualGamepadReport';
const GAMEPAD_INDEX: number = 0;
const STICK_RADIUS: number = 150;
const LEFT_VISUAL_STICK_RADIUS: number = 58;
const RIGHT_VISUAL_STICK_RADIUS: number = 66;
const LEFT_VISUAL_HANDLE_RADIUS: number = 28;
const RIGHT_VISUAL_HANDLE_RADIUS: number = 34;
const FACE_BUTTON_SIZE: number = 48;
const DPAD_BUTTON_SIZE: number = 48;
const CONTROL_PRIMARY: string = '#22FFFFFF';
const CONTROL_PRESSED: string = '#88FFFFFF';
const CONTROL_BORDER: string = '#66FFFFFF';
const CONTROL_TEXT: string = '#F7FAFF';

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
    this.opacityValue =
      typeof descriptor.props.opacityValue === 'number' ? descriptor.props.opacityValue : 0.7;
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
    return [
      new ButtonZone('LeftTrigger', 30, 40, 60, 60),
      new ButtonZone('RightTrigger', width - 90, 30, 60, 60),
      new ButtonZone('LeftShoulder', 30, 110, 50, 50),
      new ButtonZone('RightShoulder', width - 80, 100, 50, 50),
      new ButtonZone('DPadUp', 86, height - 169, DPAD_BUTTON_SIZE, DPAD_BUTTON_SIZE),
      new ButtonZone('DPadDown', 86, height - 79, DPAD_BUTTON_SIZE, DPAD_BUTTON_SIZE),
      new ButtonZone('DPadLeft', 38, height - 124, DPAD_BUTTON_SIZE, DPAD_BUTTON_SIZE),
      new ButtonZone('DPadRight', 134, height - 124, DPAD_BUTTON_SIZE, DPAD_BUTTON_SIZE),
      new ButtonZone('A', width - 124, height - 79, FACE_BUTTON_SIZE, FACE_BUTTON_SIZE),
      new ButtonZone('B', width - 79, height - 124, FACE_BUTTON_SIZE, FACE_BUTTON_SIZE),
      new ButtonZone('X', width - 164, height - 124, FACE_BUTTON_SIZE, FACE_BUTTON_SIZE),
      new ButtonZone('Y', width - 124, height - 169, FACE_BUTTON_SIZE, FACE_BUTTON_SIZE),
      new ButtonZone('LeftThumb', 225, height - (freeJoystick ? 80 : 130), 50, 50),
      new ButtonZone('RightThumb', width - (freeJoystick ? 275 : 285), height - (freeJoystick ? 80 : 90), 50, 50),
      new ButtonZone('View', center - 100, height - 55, 50, 50),
      new ButtonZone('Nexus', center - 25, height - 55, 50, 50),
      new ButtonZone('Menu', center + 60, height - 55, 50, 50),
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

  private getStickFrame(point: TouchPoint, origin: StickOrigin): StickFrame {
    const dx = point.x - origin.x;
    const dy = point.y - origin.y;
    const length = Math.sqrt(dx * dx + dy * dy);
    if (length <= 0) {
      return new StickFrame(0, 0, 0, 0);
    }

    const strength = length > STICK_RADIUS ? 1 : length / STICK_RADIUS;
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
    if (this.joystickMode === 1) {
      const dx = point.x - origin.x;
      const dy = point.y - origin.y;
      const length = Math.sqrt(dx * dx + dy * dy);
      if (length > STICK_RADIUS) {
        origin.x = point.x - (dx / length) * STICK_RADIUS;
        origin.y = point.y - (dy / length) * STICK_RADIUS;
        this.stickOrigins.set(id, origin);
      }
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

  private neutralFill(name: string): string {
    if (this.isPressed(name)) {
      return `rgba(255, 255, 255, ${Math.max(0.42, this.opacityValue * 0.86)})`;
    }
    return `rgba(255, 255, 255, ${Math.max(0.13, this.opacityValue * 0.28)})`;
  }

  private neutralTextColor(name: string): string {
    return this.isPressed(name) ? '#1B2430' : CONTROL_TEXT;
  }

  @Builder
  private gamepadButton(name: string, label: string, x: number, y: number, width: number, height: number, accentColor: string) {
    Text(label)
      .fontSize(label.length > 4 ? 10 : (label.length > 2 ? 11 : 18))
      .fontWeight(FontWeight.Bold)
      .fontColor(accentColor === '' ? this.neutralTextColor(name) : CONTROL_TEXT)
      .textAlign(TextAlign.Center)
      .width(width)
      .height(height)
      .borderRadius(Math.min(width, height) / 2)
      .backgroundColor(accentColor === '' ? this.neutralFill(name) : accentColor)
      .opacity(accentColor === '' ? 1 : Math.max(0.45, this.isPressed(name) ? this.opacityValue : this.opacityValue * 0.82))
      .border({ width: this.isPressed(name) ? 2 : 1, color: this.isPressed(name) ? CONTROL_TEXT : CONTROL_BORDER })
      .position({ x, y })
  }

  @Builder
  private stickVisual(
    originX: number,
    originY: number,
    handleX: number,
    handleY: number,
    visualRadius: number,
    handleRadius: number,
  ) {
    Circle()
      .width(visualRadius * 2)
      .height(visualRadius * 2)
      .fill(CONTROL_PRIMARY)
      .opacity(Math.max(0.7, this.opacityValue))
      .stroke(`rgba(255, 255, 255, ${Math.max(0.12, this.opacityValue * 0.28)})`)
      .position({ x: originX - visualRadius, y: originY - visualRadius })
    Circle()
      .width(handleRadius * 2)
      .height(handleRadius * 2)
      .fill(CONTROL_PRESSED)
      .opacity(Math.max(0.7, this.opacityValue))
      .stroke(`rgba(255, 255, 255, ${Math.max(0.36, this.opacityValue)})`)
      .position({ x: originX + handleX - handleRadius, y: originY + handleY - handleRadius })
  }

  @Builder
  private idleStickHint(centerX: number, centerY: number, size: number) {
    Circle()
      .width(size)
      .height(size)
      .fill(CONTROL_PRIMARY)
      .opacity(Math.max(0.7, this.opacityValue))
      .stroke(`rgba(255, 255, 255, ${Math.max(0.12, this.opacityValue * 0.28)})`)
      .position({ x: centerX - size / 2, y: centerY - size / 2 })
    Circle()
      .width(size * 0.42)
      .height(size * 0.42)
      .fill(CONTROL_PRESSED)
      .opacity(Math.max(0.7, this.opacityValue))
      .position({ x: centerX - size * 0.21, y: centerY - size * 0.21 })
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
            this.stickVisual(
              this.leftStickOriginX,
              this.leftStickOriginY,
              (this.leftStickHandleX / STICK_RADIUS) * LEFT_VISUAL_STICK_RADIUS,
              (this.leftStickHandleY / STICK_RADIUS) * LEFT_VISUAL_STICK_RADIUS,
              LEFT_VISUAL_STICK_RADIUS,
              LEFT_VISUAL_HANDLE_RADIUS,
            )
          }
          if (this.rightStickVisible) {
            this.stickVisual(
              this.rightStickOriginX,
              this.rightStickOriginY,
              (this.rightStickHandleX / STICK_RADIUS) * RIGHT_VISUAL_STICK_RADIUS,
              (this.rightStickHandleY / STICK_RADIUS) * RIGHT_VISUAL_STICK_RADIUS,
              RIGHT_VISUAL_STICK_RADIUS,
              RIGHT_VISUAL_HANDLE_RADIUS,
            )
          }
          this.gamepadButton('LeftTrigger', 'LT', 30, 40, 60, 60, '')
          this.gamepadButton('RightTrigger', 'RT', this.viewWidth - 90, 30, 60, 60, '')
          this.gamepadButton('LeftShoulder', 'LB', 30, 110, 50, 50, '')
          this.gamepadButton('RightShoulder', 'RB', this.viewWidth - 80, 100, 50, 50, '')
          this.gamepadButton('DPadUp', '^', 86, this.viewHeight - 169, DPAD_BUTTON_SIZE, DPAD_BUTTON_SIZE, '')
          this.gamepadButton('DPadDown', 'v', 86, this.viewHeight - 79, DPAD_BUTTON_SIZE, DPAD_BUTTON_SIZE, '')
          this.gamepadButton('DPadLeft', '<', 38, this.viewHeight - 124, DPAD_BUTTON_SIZE, DPAD_BUTTON_SIZE, '')
          this.gamepadButton('DPadRight', '>', 134, this.viewHeight - 124, DPAD_BUTTON_SIZE, DPAD_BUTTON_SIZE, '')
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
          this.gamepadButton('View', 'View', this.viewWidth * 0.5 - 100, this.viewHeight - 55, 50, 50, '')
          this.gamepadButton('Nexus', 'Xbox', this.viewWidth * 0.5 - 25, this.viewHeight - 55, 50, 50, '')
          this.gamepadButton('Menu', 'Menu', this.viewWidth * 0.5 + 60, this.viewHeight - 55, 50, 50, '')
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
