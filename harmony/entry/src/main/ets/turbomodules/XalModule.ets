import { AnyThreadTurboModule } from '@rnoh/react-native-openharmony/ts';
import { TM } from '@rnoh/react-native-openharmony/generated/ts';
import {window } from '@kit.ArkUI';
import { XalManager } from 'libxal_oh_rs.so'

export class XalModule extends AnyThreadTurboModule implements TM.RTNXal.Spec {

  private signModule: XalManager | null = null;
  private readonly TAG = 'XalModule';

  add(a: number, b: number): Promise<number> {
    return Promise.resolve(a + b);
  }

  /**
   * 初始化 RequestSignerNapi 实例
   */
  init(): void {
    console.log(this.TAG, 'init');
  }

  randomState(): Promise<string> {
    try {
      if (!this.signModule) return Promise.resolve("");

      const state: string = this.signModule.getRandomState();
      return Promise.resolve(state);
    } catch (error) {
      console.error(this.TAG, 'randomState failed:', error);
      return Promise.reject(error);
    }
  }

  getCodeChallange(): Promise<string> {
    try {
      if (!this.signModule) return Promise.resolve("");

      const challenge: string = this.signModule.getCodeChallenge();
      return Promise.resolve(challenge);
    } catch (error) {
      console.error(this.TAG, 'generateCodeChallenge failed:', error);
      return Promise.reject(error);
    }
  }

  nextUUID(): Promise<string> {
    try {
      // if (!this.signModule) return Promise.resolve("");
      //
      // console.log(this.TAG, 'this.signModule:', this.signModule);
      //
      // const challenge: string = this.signModule.getCodeChallenge();
      // console.log(this.TAG, 'this.signModule challenge:', challenge);
      //
      // const uuid: string = this.signModule.nextUuid();
      // return Promise.resolve(uuid);
      return Promise.resolve("");
    } catch (error) {
      console.error(this.TAG, 'nextUUID failed111:', error);
      return Promise.reject(error);
    }
  }

  getKeyX(): Promise<string> {
    if (!this.signModule) return Promise.resolve("");

    try {
      const keyX = this.signModule.getKeyX() as string;
      console.log(this.TAG, 'keyX:', keyX);
      return Promise.resolve(keyX);
    } catch (error) {
      console.error(this.TAG, 'getKeyX failed:', error);
      return Promise.reject(error);
    }
  }

  /**
   * 获取 keyY
   */
  getKeyY(): Promise<string> {
    if (!this.signModule) return Promise.resolve("");

    try {
      const keyY = this.signModule.getKeyY() as string;
      console.log(this.TAG, 'keyY:', keyY);
      return Promise.resolve(keyY);
    } catch (error) {
      console.error(this.TAG, 'getKeyY failed:', error);
      return Promise.reject(error);
    }
  }

  /**
   * 签名 POST 请求
   * @param url 请求 URL
   * @param authorization 授权头（可为空字符串）
   * @param body 请求体（JSON 字符串）
   */
  sign(url: string, authorization: string, body: string): Promise<string> {
    if (!this.signModule) return Promise.resolve("");

    try {
      const signature = this.signModule.sign(url, authorization, body) as string;
      console.log(this.TAG, 'sign result:', signature);
      return Promise.resolve(signature);
    } catch (error) {
      console.error(this.TAG, 'signPostB64 failed:', error);
      return Promise.reject(error);
    }
  }
}
