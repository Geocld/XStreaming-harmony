import type {TurboModule} from 'react-native/Libraries/TurboModule/RCTExport';
import {TurboModuleRegistry} from 'react-native';

export interface Spec extends TurboModule {
  initBle(): void;
  focus(): void;
  startUsb(): void;
  setNativeGamepadMode(enabled: boolean): void;
  stopUsb(): void;
  sendCommand(
    lowFreqMotor: number,
    highFreqMotor: number,
    leftTriggerMotor: number,
    rightTriggerMotor: number,
  ): void;
  initXal(): void;
  nextUuid(): Promise<string>;
  getKeyX(): Promise<string>;
  getKeyY(): Promise<string>;
  sign(
    url: string,
    authorizationToken: string,
    postData: string,
  ): Promise<string>;
  getCodeChallenge(): Promise<any>;
  getRandomState(): Promise<string>;
}

export default TurboModuleRegistry.get<Spec>('RTNXal') as Spec | null;
