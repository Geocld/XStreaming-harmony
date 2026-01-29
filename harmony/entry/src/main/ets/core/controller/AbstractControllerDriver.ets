import { hilog } from "@kit.PerformanceAnalysisKit";

enum ControllerTypes {
  Unknown   = 0x00,
  Xbox      = 0x01,
  PS        = 0x02,
  Nintendo  = 0x03,
}

export default abstract class AbstractControllerDriver {

  protected readonly id: string;
  protected readonly name: string;
  protected callbacks: Map<string, (param: Map<string, string>) => Promise<void>>;

  protected constructor(id: string, name: string) {
    this.id = id;
    this.name = name;
    this.callbacks = new Map();
  }

  getId() : string {
    return this.id;
  }

  getName() : string {
    return this.name;
  }

  async init() : Promise<void> {
  }

  async shutdown() : Promise<void> {
    await this.clearEvents();
  }

  async clearEvents() : Promise<void> {
    this.callbacks.clear();
  }

  async triggerEvent(type: string, param: Map<string, string>) : Promise<void> {
    let cb = this.callbacks.get(type);
    hilog.debug(0x0, 'AbstractControllerDriver', 'triggerEvent type:' + type)
    if (cb === undefined) {
      hilog.debug(0x0, 'AbstractControllerDriver', `event ${type} does not have associated callback, ignored: param ${JSON.stringify(Array.from(param.entries()))}`);
      return;
    }
    await cb(param);
  }

  async onEvent(type: string, cb: (param: Map<string, string>) => Promise<void>) {
    hilog.debug(0x0, 'AbstractControllerDriver', 'triggerEvent onEvent:' + type)
    this.callbacks.set(type, cb);
  }

  /**
   *
   * @param lowFreqMotor ranging [0,0xff00]
   * @param highFreqMotor ranging [0,0xff00]
   * @returns
   */
  async rumble(lowFreqMotor: number, highFreqMotor: number) : Promise<void> {
  }

  async rumbleTriggers(leftTriggerMotion: number, rightTriggerMotion: number) {
  }

  /* controller capability report */

  getType() : number {
    return ControllerTypes.Unknown;
  }

  getSupportedButtonFlags() : number {
    return 0;
  }

  getCapabilities() : number {
    return 0;
  }

}