import type {TurboModule} from 'react-native/Libraries/TurboModule/RCTExport';
import {TurboModuleRegistry} from 'react-native';

export interface Spec extends TurboModule {
  add(a: number, b: number): Promise<number>;
  init(): void;
  nextUUID(): Promise<string>;
  getKeyX(): Promise<string>;
  getKeyY(): Promise<string>;
  sign(url: string, authorization: string, body: string): Promise<string>;
  getCodeChallange(): Promise<string>;
  randomState(): Promise<string>;
}

export default TurboModuleRegistry.get<Spec>('RTNXal') as Spec | null;
