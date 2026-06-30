import {DeviceEventEmitter, Vibration} from 'react-native';
import {BUTTON_FLAGS} from '../common/buttonFlags';

const BUTTON_KEYS = [
  'A',
  'B',
  'X',
  'Y',
  'LeftShoulder',
  'RightShoulder',
  'View',
  'Menu',
  'LeftThumb',
  'RightThumb',
  'DPadUp',
  'DPadDown',
  'DPadLeft',
  'DPadRight',
  'Nexus',
];

const VIRTUAL_GAMEPAD_FEEDBACK_BUTTONS = [
  ...BUTTON_KEYS,
  'LeftTrigger',
  'RightTrigger',
];

const VIRTUAL_GAMEPAD_FEEDBACK_MS = 18;

export const createEmptyGamepadState = (index = 0) => ({
  GamepadIndex: index,
  IsUsb: false,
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
});

const clamp = (value, min, max) =>
  Math.min(Math.max(Number(value) || 0, min), max);

export const normalizePhysicalGamepadFrame = frame => {
  const next = createEmptyGamepadState(frame?.GamepadIndex || 0);
  if (!frame) {
    return next;
  }
  BUTTON_KEYS.forEach(key => {
    next[key] = frame[key] ? 1 : 0;
  });
  next.IsUsb = frame.IsUsb === true;
  next.LeftTrigger = clamp(frame.LeftTrigger, 0, 1);
  next.RightTrigger = clamp(frame.RightTrigger, 0, 1);
  next.LeftThumbXAxis = clamp(frame.LeftThumbXAxis, -1, 1);
  next.LeftThumbYAxis = clamp(frame.LeftThumbYAxis, -1, 1);
  next.RightThumbXAxis = clamp(frame.RightThumbXAxis, -1, 1);
  next.RightThumbYAxis = clamp(frame.RightThumbYAxis, -1, 1);
  return next;
};

export const normalizeLegacyGamepadReport = report => {
  const next = createEmptyGamepadState();
  if (!report) {
    return next;
  }
  const flags = Number(report.buttonFlags) || 0;
  BUTTON_KEYS.forEach(key => {
    // eslint-disable-next-line no-bitwise
    next[key] = (flags & BUTTON_FLAGS[key]) === BUTTON_FLAGS[key] ? 1 : 0;
  });
  next.IsUsb = report.IsUsb === true || report.isUsb === true;
  next.LeftTrigger = clamp(report.leftTrigger, 0, 1);
  next.RightTrigger = clamp(report.rightTrigger, 0, 1);
  next.LeftThumbXAxis = clamp(report.leftStickX, -1, 1);
  next.LeftThumbYAxis = clamp(report.leftStickY, -1, 1);
  next.RightThumbXAxis = clamp(report.rightStickX, -1, 1);
  next.RightThumbYAxis = clamp(report.rightStickY, -1, 1);
  return next;
};

export const applyGamepadFrame = (
  target,
  frame,
  normaliseAxis = value => value,
) => {
  const next = normalizePhysicalGamepadFrame(frame);
  BUTTON_KEYS.forEach(key => {
    target[key] = next[key];
  });
  target.LeftTrigger = next.LeftTrigger;
  target.RightTrigger = next.RightTrigger;
  target.LeftThumbXAxis = normaliseAxis(next.LeftThumbXAxis);
  target.LeftThumbYAxis = normaliseAxis(next.LeftThumbYAxis);
  target.RightThumbXAxis = normaliseAxis(next.RightThumbXAxis);
  target.RightThumbYAxis = normaliseAxis(next.RightThumbYAxis);
};

export const subscribePhysicalGamepad = listener =>
  DeviceEventEmitter.addListener('PhysicalGamepadReport', event => {
    const state = normalizePhysicalGamepadFrame(event?.params);
    if (
      state.A ||
      state.B ||
      state.X ||
      state.Y ||
      state.DPadUp ||
      state.DPadDown ||
      state.DPadLeft ||
      state.DPadRight ||
      state.LeftTrigger ||
      state.RightTrigger
    ) {
      console.log('xstreamingLog HID_INPUT_TRACE JS physical frame:', state);
    }
    listener(state);
  });

export const subscribeLegacyGamepad = listener =>
  DeviceEventEmitter.addListener('HidGamepadReport', event => {
    const state = normalizeLegacyGamepadReport(event?.params);
    if (
      state.A ||
      state.B ||
      state.X ||
      state.Y ||
      state.DPadUp ||
      state.DPadDown ||
      state.DPadLeft ||
      state.DPadRight ||
      state.LeftTrigger ||
      state.RightTrigger
    ) {
      console.log('xstreamingLog HID_INPUT_TRACE JS legacy frame:', state);
    }
    listener(state);
  });

export const vibrateVirtualGamepadFeedback = () => {
  Vibration.vibrate(VIRTUAL_GAMEPAD_FEEDBACK_MS);
};

export const maybeVibrateVirtualGamepadPress = (previousState, nextState) => {
  if (!nextState) {
    return;
  }

  const hasNewPress = VIRTUAL_GAMEPAD_FEEDBACK_BUTTONS.some(key => {
    const previous = Number(previousState?.[key]) || 0;
    const next = Number(nextState?.[key]) || 0;
    return previous <= 0 && next > 0;
  });

  if (hasNewPress) {
    vibrateVirtualGamepadFeedback();
  }
};

export const createRumbleHandler = (settings, RTNXal) => {
  let stopTimer = null;

  return rumbleData => {
    if (!rumbleData || !settings?.vibration) {
      Vibration.cancel();
      RTNXal?.sendCommand?.(0, 0, 0, 0);
      return;
    }

    const weakMagnitude = clamp(
      rumbleData.weakMagnitude * 32767 * 100 * (settings.rumble_intensity || 1),
      0,
      32767,
    );
    const strongMagnitude = clamp(
      rumbleData.strongMagnitude *
        32767 *
        100 *
        (settings.rumble_intensity || 1),
      0,
      32767,
    );
    let leftTrigger = clamp(rumbleData.leftTrigger * 32767, 0, 32767);
    let rightTrigger = clamp(rumbleData.rightTrigger * 32767, 0, 32767);

    if (weakMagnitude === 0 && strongMagnitude === 0) {
      leftTrigger = 0;
      rightTrigger = 0;
    }

    if (settings.vibration_mode === 'Device') {
      if (strongMagnitude === 0 || weakMagnitude === 0) {
        Vibration.cancel();
      } else {
        Vibration.vibrate((rumbleData.duration || 0) / 10);
      }
      return;
    }

    RTNXal?.sendCommand?.(
      strongMagnitude,
      weakMagnitude,
      leftTrigger,
      rightTrigger,
    );

    if (strongMagnitude === 0 && weakMagnitude === 0) {
      if (stopTimer) {
        clearTimeout(stopTimer);
      }
      stopTimer = setTimeout(() => {
        RTNXal?.sendCommand?.(0, 0, 0, 0);
      }, 32);
    }

    if ((rumbleData.duration || 0) <= 20) {
      if (stopTimer) {
        clearTimeout(stopTimer);
      }
      stopTimer = setTimeout(() => {
        RTNXal?.sendCommand?.(0, 0, 0, 0);
      }, 300);
    }
  };
};
