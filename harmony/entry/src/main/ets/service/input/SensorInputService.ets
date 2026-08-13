import { sensor } from '@kit.SensorServiceKit';
import { AnyThreadRNInstance } from '@rnoh/react-native-openharmony/ts';

const SENSOR_INTERVAL_NS: number = 4000000;
const SENSOR_AXIS_MAX: number = 32767;
const SENSOR_NATIVE_SCALE: number = 1 << 8;
const SENSOR_UNSET_VALUE: number = 1.7976931348623157e308;
const SENSOR_LOG_INTERVAL_MS: number = 2000;
const EVENT_NAME: string = 'SensorData';

class SensorInputService {
  private active: boolean = false;
  private gyroscopeActive: boolean = false;
  private rnInstance: AnyThreadRNInstance | undefined = undefined;
  private sensitivityX: number = 15000;
  private sensitivityY: number = 15000;
  private sampleCount: number = 0;
  private lastSampleLogAt: number = 0;
  private residualX: number = 0;
  private residualY: number = 0;
  private lastGyroX: number = SENSOR_UNSET_VALUE;
  private lastGyroY: number = SENSOR_UNSET_VALUE;
  private lastGyroZ: number = SENSOR_UNSET_VALUE;

  start(rnInstance: AnyThreadRNInstance, sensitivityX: number, sensitivityY: number): void {
    this.stop();
    this.rnInstance = rnInstance;
    this.active = true;
    this.sensitivityX = Number.isFinite(sensitivityX) ? sensitivityX : 15000;
    this.sensitivityY = Number.isFinite(sensitivityY) ? sensitivityY : 15000;
    this.sampleCount = 0;
    this.lastSampleLogAt = 0;
    this.residualX = 0;
    this.residualY = 0;
    this.lastGyroX = SENSOR_UNSET_VALUE;
    this.lastGyroY = SENSOR_UNSET_VALUE;
    this.lastGyroZ = SENSOR_UNSET_VALUE;
    console.info(
      `[XStreaming][SensorInput] start sensitivityX=${sensitivityX}, sensitivityY=${sensitivityY}, intervalNs=${SENSOR_INTERVAL_NS}`
    );
    this.subscribeGyroscope();
  }

  stop(): void {
    const wasActive = this.active || this.gyroscopeActive;
    if (this.gyroscopeActive) {
      try {
        sensor.off(sensor.SensorId.GYROSCOPE);
      } catch (error) {
        console.warn(`[XStreaming][SensorInput] gyroscope off failed: ${error}`);
      }
      this.gyroscopeActive = false;
    }
    this.active = false;
    this.rnInstance = undefined;
    if (wasActive) {
      console.info(`[XStreaming][SensorInput] stopped sampleCount=${this.sampleCount}`);
    }
    this.sampleCount = 0;
    this.lastSampleLogAt = 0;
    this.residualX = 0;
    this.residualY = 0;
    this.lastGyroX = SENSOR_UNSET_VALUE;
    this.lastGyroY = SENSOR_UNSET_VALUE;
    this.lastGyroZ = SENSOR_UNSET_VALUE;
  }

  private clampAxis(value: number): number {
    if (value > SENSOR_AXIS_MAX) {
      return SENSOR_AXIS_MAX;
    }
    if (value < -SENSOR_AXIS_MAX) {
      return -SENSOR_AXIS_MAX;
    }
    return value;
  }

  private subscribeGyroscope(): void {
    try {
      sensor.on(sensor.SensorId.GYROSCOPE, (data: sensor.GyroscopeResponse) => {
        if (!this.active || this.rnInstance === undefined) {
          return;
        }
        if (data.x === this.lastGyroX && data.y === this.lastGyroY && data.z === this.lastGyroZ) {
          return;
        }
        this.lastGyroX = data.x;
        this.lastGyroY = data.y;
        this.lastGyroZ = data.z;
        this.sampleCount += 1;
        const scaleX = SENSOR_NATIVE_SCALE * this.sensitivityX / 100;
        const scaleY = SENSOR_NATIVE_SCALE * this.sensitivityY / 100;
        const nowX = scaleX * data.x + this.residualX;
        const nowY = scaleY * -data.y + this.residualY;
        const emitX = this.clampAxis(Math.round(nowX));
        const emitY = this.clampAxis(Math.round(nowY));
        this.residualX = nowX - emitX;
        this.residualY = nowY - emitY;
        const now = Date.now();
        if (this.sampleCount === 1 || now - this.lastSampleLogAt >= SENSOR_LOG_INTERVAL_MS) {
          this.lastSampleLogAt = now;
          console.info(
            `[XStreaming][SensorInput] gyroscope sample count=${this.sampleCount}, raw=(${data.x},${data.y},${data.z}), landscape=(${data.x},${-data.y}), emit=(${emitX},${emitY})`
          );
        }
        this.rnInstance.emitDeviceEvent(EVENT_NAME, {
          params: {
            x: emitX,
            y: emitY
          }
        });
      }, { interval: SENSOR_INTERVAL_NS });
      this.gyroscopeActive = true;
      console.info('[XStreaming][SensorInput] gyroscope subscribed');
    } catch (error) {
      console.warn(`[XStreaming][SensorInput] gyroscope unavailable: ${error}`);
      this.gyroscopeActive = false;
      this.active = false;
    }
  }
}

export const sensorInputService = new SensorInputService();
