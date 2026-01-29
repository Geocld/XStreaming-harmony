import util from '@ohos.util';
import { http, mdns } from '@kit.NetworkKit';


export function arrayBufferToString(ab: ArrayBuffer) {
  const decoder = new util.TextDecoder();
  const respStr = decoder.decodeWithStream(new Uint8Array(ab));
  return respStr;
}

export function extractResponseString(doc: http.HttpResponse) : string {
  if (typeof doc.result === 'string') {
    return doc.result;
  } else if (doc.result instanceof ArrayBuffer) {
    return arrayBufferToString(doc.result);
  } else {
    return JSON.stringify(doc.result);
  }
}

export function stringToUint8Array(s: string) : Uint8Array {
  return new util.TextEncoder().encodeInto(s);
}

export function uint8ArrayToHex(arr: Uint8Array) : string {
  let hex = '';
  for (let b of arr) {
    hex += b.toString(16).padStart(2, '0');
  }
  return hex;
}

export function encodeToHex(str: string) : string {
  return uint8ArrayToHex(stringToUint8Array(str));
}

export function decodeFromHex(hex: string) : string {
  let str = '';
  for (let i = 0; i < hex.length; i += 2) {
    const hexval = hex.substring(i, i+2);
    const code = parseInt(hexval, 16);
    str += String.fromCharCode(code);
  }
  return str;
}

export function hexToUint8Array(hex: string) : Uint8Array {
  let blob = new Uint8Array(hex.length / 2);
  for (let i = 0; i < hex.length; i += 2) {
    const hexval = hex.substring(i, i+2);
    const code = parseInt(hexval, 16);
    blob[i/2] = code;
  }
  return blob;
}

export function uint8ArrayEquals(lhs: Uint8Array, rhs: Uint8Array) : boolean {
  return lhs.toString() === rhs.toString();
}

export function arrayBufferToBase64(bin: ArrayBuffer) : string {
  const u8arr = new Uint8Array(bin);
  const b64Helper = new util.Base64Helper();
  return b64Helper.encodeToStringSync(u8arr);
}

export function localServiceInfoToExternalAddr(info: mdns.LocalServiceInfo) : string {
  switch (info.host?.family) {
    case 1: return `${info.host.address}:${info.host.port}`;
    case 2: return `[${info.host.address}]:${info.host.port}`;
  }
  throw new Error(`Illegal service info: ${JSON.stringify(info)}`);
}

export function makeArrayBuffer(values: Array<number>) : ArrayBuffer {
  const ab = new ArrayBuffer(values.length);
  const u8arr = new Uint8Array(ab);
  u8arr.set(values);
  return ab;
}

export function clampInt(x: number, min: number, max: number) : number {
  x = Math.round(x);
  if (x >= max) {
    return max;
  }
  if (x <= min) {
    return min;
  }
  return x;
}