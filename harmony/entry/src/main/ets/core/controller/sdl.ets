/**
 * @see https://github.com/libsdl-org/SDL/blob/main/src/joystick/controller_type.h
 * @see https://github.com/libsdl-org/SDL/blob/main/src/joystick/controller_list.h
 */

export namespace SDL {

  export enum ControllerType {
    // ...
    XBoxOneController   = 32,
    // ...
  }

  export function makeControllerId(vid: number, pid: number) : number {
    return (vid << 16) | pid;
  }

  export class ControllerDescription {
    readonly deviceId: number;
    readonly controllerType: ControllerType;
    readonly name: string;

    constructor(id: number, type: ControllerType, name: string) {
      this.deviceId = id;
      this.controllerType = type;
      this.name = name;
    }
  }

  function makeControllerListEntry(vid: number, pid: number, type: ControllerType, name: string)
        : [number, ControllerDescription] {
    const did = makeControllerId(vid, pid);
    return [did, new ControllerDescription(did, type, name)];
  }

  export const controllerList = new Map<number, ControllerDescription>([
    // ...
    makeControllerListEntry(0x045e, 0x0b20, ControllerType.XBoxOneController, 'Xbox One S Controller'),
    makeControllerListEntry(0x045e, 0x0b13, ControllerType.XBoxOneController, 'Xbox One S Controller'),
    // ...
  ]);

}