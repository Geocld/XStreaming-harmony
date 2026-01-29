import { AnyThreadRNInstance } from '@rnoh/react-native-openharmony/ts';
import AbstractControllerDriver from './AbstractControllerDriver';
import { abilityAccessCtrl } from '@kit.AbilityKit';
import { ble, constant, hid } from '@kit.ConnectivityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { XboxOneBleDriver } from './XboxOneBleDriver';
import { SDL } from './sdl';

export default class BleControllerManager {

  private static readonly controllers: Map<string, AbstractControllerDriver> = new Map();
  /** @debug only kept for troubleshooting and inspection purposes, the clients are already managed with drivers */
  private static readonly clients: Map<string, ble.GattClientDevice> = new Map();

  private static rnInstance: AnyThreadRNInstance | undefined = undefined;

  static listControllers() : Array<[string, AbstractControllerDriver]> {
    // TODO support configure stable mapping for multiple controllers
    return Array.from(BleControllerManager.controllers.entries())
      .sort((lhs, rhs) => lhs[0].localeCompare(rhs[0]));
  }

  private static pollNewControllerTimerId: number | undefined = undefined;

  static async start(ctx: Context) : Promise<void> {
    let at = abilityAccessCtrl.createAtManager();
    await at.requestPermissionsFromUser(ctx, ['ohos.permission.ACCESS_BLUETOOTH']);
    await BleControllerManager.pollNewController();
    // 轮询手柄连接
    BleControllerManager.pollNewControllerTimerId = setInterval(async () => await BleControllerManager.pollNewController(), 5000);
  }

  static async stop() : Promise<void> {
    if (BleControllerManager.pollNewControllerTimerId !== undefined) {
      clearInterval(BleControllerManager.pollNewControllerTimerId);
      BleControllerManager.pollNewControllerTimerId = undefined;
    }
    for (let driver of BleControllerManager.controllers.values()) {
      await driver.shutdown();
    }
    BleControllerManager.controllers.clear();
    BleControllerManager.clients.clear();
  }

  private static pollingBleClients: boolean = false;

  static async attachGameStreamContext(rnInstance: AnyThreadRNInstance) : Promise<void> {
    BleControllerManager.rnInstance = rnInstance;

    for (let driver of BleControllerManager.controllers.values()) {
      await BleControllerManager.attachGameStreamContextTo(driver);
    }
  }

  private static async attachGameStreamContextTo(driver: AbstractControllerDriver) : Promise<void> {
    hilog.debug(0x0, 'BleControllerManager', `attaching ${driver.getId()} ${driver.getName()} to xcomp`);
    // 监听回调
    await driver.onEvent('SendControllerEvent', async param => {
      hilog.debug(0x0, 'BleControllerManager', `receive SendControllerEvent params: ${JSON.stringify(Array.from(param.entries()))}`);

      const params = JSON.stringify(Array.from(param.entries()));
      BleControllerManager.rnInstance?.emitDeviceEvent("BleGamepadReport", { params })
    });
  }

  private static readonly blacklistDeviceIds = new Set<string>();

  private static async pollNewController() : Promise<void> {
    hilog.debug(0x0, 'BleControllerManager', 'pollNewController');
    try {
      if (BleControllerManager.pollingBleClients) {
        return;
      }
      BleControllerManager.pollingBleClients = true;
      const hidProf = hid.createHidHostProfile();
      hilog.debug(0x0, 'BleControllerManager', 'getConnectedDevices num' + hidProf.getConnectedDevices().length);
      for (let did of hidProf.getConnectedDevices()) {
        hilog.debug(0x0, 'BleControllerManager', 'getConnectedDevices did' + did);
        if (BleControllerManager.controllers.has(did)) {
          continue;
        }
        if (BleControllerManager.blacklistDeviceIds.has(did)) {
          continue;
        }
        let client = ble.createGattClientDevice(did);
        client.on('BLEConnectionStateChange', async connState => {
          hilog.debug(0x0, 'BleControllerManager', `connect state: ${connState.state}`);
          switch (connState.state) {
            case constant.ProfileConnectionState.STATE_CONNECTED: {
              hilog.debug(0x0, 'BleControllerManager', `ble client ${did} has connected`);
              BleControllerManager.clients.set(did, client);
              let driver: AbstractControllerDriver | undefined;
              try {
                // 尝试连接蓝牙控制器
                driver = await BleControllerManager.tryGetDriver(did, client);
              } catch (e) {
                const err = e as Error;
                hilog.debug(0x0, 'BleControllerManager', `Failed to get deduce driver for ${did} ${err.name}: ${err.message}\nstack trace:\n${err.stack}`);
              }
              if (driver === undefined) {
                hilog.debug(0x0, 'BleControllerManager', `Cannot derive driver for ${did}, adding ${did} to blacklist`);
                BleControllerManager.blacklistDeviceIds.add(did);
                client.disconnect();
                client.close();
                return;
              }
              const driverSendable = driver;
              driver.init()
                .then(() => {
                  BleControllerManager.controllers.set(did, driverSendable);
                })
                .catch((err: Error) => {
                  hilog.debug(0x0, 'BleControllerManager', `Failed to setup xbox gatt client ${err.name}: ${err.message}\nstack trace:\n${err.stack}`);
                  BleControllerManager.controllers.delete(did);
                });
              break;
            }
            case constant.ProfileConnectionState.STATE_CONNECTED: {
              hilog.debug(0x0, 'BleControllerManager', `disconnecting ble client ${did}`);
              let driver = BleControllerManager.controllers.get(did);
              if (driver !== undefined) {
                await driver.shutdown();
              }
              BleControllerManager.controllers.delete(did);
              BleControllerManager.clients.delete(did);
              break;
            }
            default: {
              hilog.debug(0x0, 'BleControllerManager', `connecting ble client ${did}`);
            }
          }
        });
        client.connect();
      }
    } catch (e) {
      const err = e as Error;
      hilog.debug(0x0, 'BleControllerManager', `Failed to poll ble clients ${err.name}: ${err.message}\nstack trace:\n${err.stack}`);
    } finally {
      BleControllerManager.pollingBleClients = false;
    }
  }

  private static async tryGetDriver(did: string, client: ble.GattClientDevice)
        : Promise<AbstractControllerDriver | undefined> {
    let pnpChara = await (async () => {
      let services = await client.getServices();
      let deviceInfoSvc = services.find((svc: ble.GattService, idx, obj) => svc.serviceUuid === '0000180A-0000-1000-8000-00805F9B34FB');
      let pnpChara = deviceInfoSvc?.characteristics.find((chara: ble.BLECharacteristic, idx, obj) => chara.characteristicUuid === '00002A50-0000-1000-8000-00805F9B34FB');
      return pnpChara;
    })();
    if (pnpChara === undefined) {
      return undefined;
    }
    hilog.debug(0x0, 'BleControllerManager', `pnp characteristic ${JSON.stringify(pnpChara)} value len ${pnpChara.characteristicValue.byteLength} ${new Uint8Array(pnpChara?.characteristicValue)}`);
    // HACK somehow i can only retrieve value with chara returned from client, reading with a constructed chara will
    // always throw invalid param
    pnpChara = await client.readCharacteristicValue(pnpChara);
    const pnpId = new Uint8Array(pnpChara.characteristicValue);
    const vendorId = pnpId[1] | (pnpId[2] << 8);
    const productId = pnpId[3] | (pnpId[4] << 8);
    const desc = SDL.controllerList.get(SDL.makeControllerId(vendorId, productId));

    if (desc === undefined) {
      return undefined;
    }
    hilog.debug(0x0, 'BleControllerManager', 'desc:' + desc.controllerType)
    switch (desc.controllerType) {
      case SDL.ControllerType.XBoxOneController: {
        return new XboxOneBleDriver(did, await client.getDeviceName(), client);
      }
    }
  }

  static async rumble(controllerNumber: number, lowFreqMotor: number, highFreqMotor: number) : Promise<void> {
    if (BleControllerManager.controllers.size === 0) {
      hilog.debug(0x0, 'BleControllerManager', `rumbling controller no${controllerNumber} not found`);
      return;
    }
    const controllers = BleControllerManager.listControllers().map(kv => kv[1]);
    await controllers[0].rumble(lowFreqMotor, highFreqMotor);
  }

  static async rumbleTriggers(controllerNumber: number, leftTriggerMotion: number, rightTriggerMotion: number) : Promise<void> {
    if (BleControllerManager.controllers.size === 0) {
      hilog.debug(0x0, 'BleControllerManager', `rumbling controller no${controllerNumber} not found`);
      return;
    }
    const controllers = BleControllerManager.listControllers().map(kv => kv[1]);
    await controllers[0].rumbleTriggers(leftTriggerMotion, rightTriggerMotion);
  }

}