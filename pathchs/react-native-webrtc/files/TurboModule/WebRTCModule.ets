/*
 * Copyright (C) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the 'License');
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an 'AS IS' BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import { mediaDevicesManager } from '../MediaDevices';
import { TurboModuleContext, UITurboModule } from '@rnoh/react-native-openharmony';
import webrtc from '@ohos/webrtc';
import {
  AddTrackOptions,
  AddTransceiverOptions,
  DisplayMediaResult,
  RTCDataChannelInfo,
  RTCRtpCapabilitiesInfo,
} from '../Type';
import { PeerConnectionManager } from '../PeerConnection';
import { Transceivers } from '../Transceivers';
import { SenderReceiverManager } from '../SenderReceiverManager';
import { DataChannelManager } from '../DataChannel';
import { MediaStreamManager } from '../MediaStreamManager';
import Logger from '../Logger';
import { pipManager } from '../PiPManager';
import { PiPWindow } from '@kit.ArkUI';
import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { audio } from '@kit.AudioKit';

class NativeErrorResult {
  error: string;

  constructor(message: string) {
    this.error = message;
  }
}

export class WebrtcModule extends UITurboModule {
  private readonly pcManager: PeerConnectionManager = PeerConnectionManager.getInstance(this.ctx);
  private readonly mediaDevices = mediaDevicesManager;
  private readonly transceivers: Transceivers;
  private readonly senderReceiverManager: SenderReceiverManager = new SenderReceiverManager();
  private readonly dataChannelManager: DataChannelManager = new DataChannelManager();
  private readonly mediaStreamManager: MediaStreamManager = MediaStreamManager.getInstance();
  private readonly localTracks: Map<string, webrtc.MediaStreamTrack> = this.mediaStreamManager.getLocalTracks();
  private readonly localStreams: Map<string, webrtc.MediaStream> = new Map();

  private toErrorResult(message: string): Object {
    return new NativeErrorResult(message) as Object;
  }

  constructor(ctx: TurboModuleContext) {
    super(ctx);
    this.dataChannelManager.setContext(ctx);
    this.pcManager.setDataChannelManager(this.dataChannelManager);
    this.transceivers = new Transceivers(this.pcManager);
    this.mediaStreamManager.setPcManager(this.pcManager);
    this.senderReceiverManager.setGetPeerConnectionFn((pcId: number) => this.pcManager.getPeerConnection(pcId));
    this.senderReceiverManager.setGetLocalTrackFn((trackId: string) => this.localTracks.get(trackId));
    this.mediaStreamManager.setMediaDevices(this.mediaDevices);
    this.mediaStreamManager.setContext(ctx);
    pipManager.setStateChangeCallback((state: PiPWindow.PiPState, reason: string, tag: number, isActive: boolean) => {
      this.ctx.rnInstance.emitDeviceEvent('pipStateChange', { state: state, reason: reason, tag: tag, isActive: isActive });
    });
    pipManager.setControlEventCallback((event: PiPWindow.PiPActionEventType) => {
      this.ctx.rnInstance.emitDeviceEvent('pipControlEvent', { event: event });
    });
    this.mediaDevices.setDeviceChangeCallback(() => {
      this.ctx.rnInstance.emitDeviceEvent('mediaDevicesChanged', {});
    });

    try {
      const audioManager = audio.getAudioManager();
      const audioRoutingManager = audioManager.getRoutingManager();
      audioRoutingManager.on('deviceChange', audio.DeviceFlag.ALL_DEVICES_FLAG, () => {
        this.ctx.rnInstance.emitDeviceEvent('mediaDevicesChanged', {});
      });
    } catch(e) {
      Logger.error(`audioRoutingManager on deviceChange failed: ${(e as Error).message}`);
    }
  }

  public addListener(eventName: string): void {
    Logger.debug(`addListener called for event: ${eventName}`);
  }

  public removeListeners(count: number): void {
    Logger.debug(`removeListeners called, count: ${count}`);
  }

  public enumerateDevices(callback: (devices: Object[]) => void): void {
    this.mediaDevices.enumerateDevices()
      .then((devices: webrtc.MediaDeviceInfo[]) => {
        const deviceObjects = devices.map(device => ({
          deviceId: device.deviceId,
          kind: device.kind,
          label: device.label,
          groupId: device.groupId
        }) as webrtc.MediaDeviceInfo);
        callback(deviceObjects);
      })
      .catch((error: Error) => {
        Logger.error(`enumerateDevices failed: ${error.message}`);
        callback([]);
      });
  }

  public getDisplayMedia(): Promise<DisplayMediaResult> {
    return this.mediaDevices.getDisplayMedia()
      .then((result: DisplayMediaResult) => {
        const stream = this.mediaDevices.streams.get(result.streamId);
        if (stream) {
          this.localStreams.set(result.streamId, stream);
          const tracks = stream.getTracks();
          for (let i = 0; i < tracks.length; i++) {
            const track = tracks[i];
            this.mediaStreamManager.addLocalTrack(track.id, track);
          }
        }
        return result;
      });
  }

  public getUserMedia(
    constraints: Object,
    success: (streamId: string, tracks: Object[]) => void,
    failure: (type: string, message: string) => void
  ): void {
    this.mediaDevices.getUserMedia(constraints,
      (streamId: string, tracks: Object[]) => {
        const stream = this.mediaDevices.streams.get(streamId);
        if (stream) {
          this.localStreams.set(streamId, stream);
          const nativeTracks = stream.getTracks();
          for (let i = 0; i < nativeTracks.length; i++) {
            const track = nativeTracks[i];
            this.mediaStreamManager.addLocalTrack(track.id, track);
          }
        }
        success(streamId, tracks);
      },
      failure
    );
  }

  public peerConnectionInit(configuration: Object, pcId: number): boolean {
    const rtcConfig = configuration as webrtc.RTCConfiguration;
    return this.pcManager.peerConnectionInit(rtcConfig, pcId);
  }

  public async peerConnectionCreateOffer(pcId: number, options: Object): Promise<Object> {
    try {
      const result = await this.pcManager.peerConnectionCreateOffer(pcId, options);
      return result as Object;
    } catch (e) {
      const message: string = (e as Error).message;
      Logger.error(`[pcId:${pcId}] createOffer failed: ${message}`);
      return this.toErrorResult(message);
    }
  }

  public async peerConnectionCreateAnswer(pcId: number, options: Object): Promise<Object> {
    try {
      const result = await this.pcManager.peerConnectionCreateAnswer(pcId, options);
      return result as Object;
    } catch (e) {
      const message: string = (e as Error).message;
      Logger.error(`[pcId:${pcId}] createAnswer failed: ${message}`);
      return this.toErrorResult(message);
    }
  }

  public async peerConnectionSetLocalDescription(pcId: number, desc: Object | null): Promise<Object> {
    try {
      const result = await this.pcManager.peerConnectionSetLocalDescription(pcId, desc);
      return result as Object;
    } catch (e) {
      const message: string = (e as Error).message;
      Logger.error(`[pcId:${pcId}] setLocalDescription failed: ${message}`);
      return this.toErrorResult(message);
    }
  }

  public async peerConnectionSetRemoteDescription(pcId: number, desc: Object): Promise<Object> {
    try {
      const result = await this.pcManager.peerConnectionSetRemoteDescription(pcId, desc);
      return result as Object;
    } catch (e) {
      const message: string = (e as Error).message;
      Logger.error(`[pcId:${pcId}] setRemoteDescription failed: ${message}`);
      return this.toErrorResult(message);
    }
  }

  public async peerConnectionAddICECandidate(pcId: number, candidate: Object): Promise<Object> {
    try {
      const result = await this.pcManager.peerConnectionAddICECandidate(pcId, candidate);
      return result as Object;
    } catch (e) {
      const message: string = (e as Error).message;
      Logger.error(`[pcId:${pcId}] addIceCandidate failed: ${message}`);
      return this.toErrorResult(message);
    }
  }

  public peerConnectionRestartIce(pcId: number): void {
    this.pcManager.peerConnectionRestartIce(pcId);
  }

  public peerConnectionAddTrack(pcId: number, trackId: string, options: Object): Object | null {
    const track: webrtc.MediaStreamTrack | undefined = this.localTracks.get(trackId);
    if (!track) {
      Logger.error(`[pcId:${pcId}] Track not found: ${trackId}`);
      return null;
    }
    const addTrackOptions: AddTrackOptions = options as AddTrackOptions;
    const streamIds: string[] = addTrackOptions.streamIds || [];
    const streams: webrtc.MediaStream[] = [];
    for (let i: number = 0; i < streamIds.length; i++) {
      const stream: webrtc.MediaStream | undefined = this.localStreams.get(streamIds[i]);
      if (stream) {
        streams.push(stream);
      }
    }
    return this.pcManager.peerConnectionAddTrack(pcId, track, streams);
  }

  public peerConnectionRemoveTrack(pcId: number, senderId: string): void {
    this.pcManager.peerConnectionRemoveTrack(pcId, senderId);
  }

  public peerConnectionAddTransceiver(pcId: number, options: Object): Object | null {
    const transceiverOptions = options as AddTransceiverOptions;
    let track: webrtc.MediaStreamTrack | null = null;
    if (transceiverOptions.trackId) {
      track = this.localTracks.get(transceiverOptions.trackId) || null;
    }
    return this.pcManager.peerConnectionAddTransceiver(pcId, transceiverOptions, track);
  }

  public async peerConnectionGetStats(pcId: number): Promise<string> {
    try {
      const stats: string = await this.pcManager.peerConnectionGetStats(pcId);
      return stats;
    } catch (e) {
      Logger.error(`[pcId:${pcId}] peerConnectionGetStats failed: ${(e as Error).message}`);
      return "[]";
    }
  }

  public peerConnectionSetConfiguration(configuration: Object, pcId: number): void {
    try {
      const rtcConfig: webrtc.RTCConfiguration = this.parseRTCConfiguration(configuration);
      this.pcManager.peerConnectionSetConfiguration(pcId, rtcConfig);
    } catch (e) {
      Logger.error(`[pcId:${pcId}] peerConnectionSetConfiguration failed: ${(e as Error).message}`);
    }
  }

  public peerConnectionClose(pcId: number): void {
    this.pcManager.peerConnectionClose(pcId);
  }

  public peerConnectionDispose(pcId: number): void {
    this.pcManager.peerConnectionDispose(pcId);
  }

  public async transceiverSetDirection(pcId: number, senderId: string, direction: string): Promise<boolean> {
    try {
      return await this.transceivers.transceiverSetDirection(pcId, senderId, direction);
    } catch (e) {
      Logger.error(`[pcId:${pcId}, senderId:${senderId}] transceiverSetDirection failed: ${(e as Error).message}`);
      return Promise.reject(new Error((e as Error).message));
    }
  }

  public async transceiverStop(pcId: number, senderId: string): Promise<boolean> {
    try {
      return await this.transceivers.transceiverStop(pcId, senderId);
    } catch (e) {
      Logger.error(`[pcId:${pcId}, senderId:${senderId}] transceiverStop failed: ${(e as Error).message}`);
      return Promise.reject(new Error((e as Error).message));
    }
  }

  public async transceiverSetCodecPreferences(pcId: number, senderId: string,
    codecPreferences: webrtc.RTCRtpCodec[]): Promise<void> {
    try {
      await this.transceivers.transceiverSetCodecPreferences(pcId, senderId, codecPreferences);
    } catch (e) {
      Logger.error(`[pcId:${pcId}, senderId:${senderId}] transceiverSetCodecPreferences failed: ${(e as Error).message}`);
      return Promise.reject(new Error((e as Error).message));
    }
  }

  public async receiverGetStats(pcId: number, receiverId: string): Promise<string> {
    try {
      const stats: string = await this.senderReceiverManager.receiverGetStats(pcId, receiverId);
      return stats;
    } catch (e) {
      Logger.error(`[pcId:${pcId}, receiverId:${receiverId}] receiverGetStats failed: ${(e as Error).message}`);
      return "[]";
    }
  }

  public async senderReplaceTrack(pcId: number, senderId: string, trackId: string): Promise<void> {
    try {
      await this.senderReceiverManager.senderReplaceTrack(pcId, senderId, trackId);
    } catch (e) {
      Logger.error(`[pcId:${pcId}, senderId:${senderId}] senderReplaceTrack failed: ${(e as Error).message}`);
      return Promise.reject(e as Error);
    }
  }

  public senderGetCapabilities(kind: string): object {
    try {
      const result: RTCRtpCapabilitiesInfo = this.senderReceiverManager.senderGetCapabilities(kind);
      return result;
    } catch (e) {
      Logger.error(`senderGetCapabilities failed: ${(e as Error).message}`);
      const emptyResult: RTCRtpCapabilitiesInfo = { codecs: [] };
      return emptyResult;
    }
  }

  public receiverGetCapabilities(kind: string): object {
    try {
      const result: RTCRtpCapabilitiesInfo = this.senderReceiverManager.receiverGetCapabilities(kind);
      return result;
    } catch (e) {
      Logger.error(`receiverGetCapabilities failed: ${(e as Error).message}`);
      const emptyResult: RTCRtpCapabilitiesInfo = { codecs: [] };
      return emptyResult;
    }
  }

  public async senderSetParameters(pcId: number, senderId: string, options: Object): Promise<Object> {
    try {
      const optionsRecord: Record<string, Object> = options as Record<string, Object>;
      const result: Object = await this.senderReceiverManager.senderSetParameters(pcId, senderId, optionsRecord);
      return result;
    } catch (e) {
      const message: string = (e as Error).message;
      Logger.error(`[pcId:${pcId}, senderId:${senderId}] senderSetParameters failed: ${message}`);
      return this.toErrorResult(message);
    }
  }

  public async senderGetStats(pcId: number, senderId: string): Promise<string> {
    try {
      const stats: string = await this.senderReceiverManager.senderGetStats(pcId, senderId);
      return stats;
    } catch (e) {
      Logger.error(`[pcId:${pcId}, senderId:${senderId}] senderGetStats failed: ${(e as Error).message}`);
      return "[]";
    }
  }

  public createDataChannel(pcId: number, label: string, config: Object): RTCDataChannelInfo | null {
    try {
      const pc = this.pcManager.getPeerConnection(pcId);
      if (!pc) {
        Logger.error(`[pcId:${pcId}] PeerConnection not found for createDataChannel`);
        return null;
      }
      const dataChannelDict: webrtc.RTCDataChannelInit = config as webrtc.RTCDataChannelInit;
      const info: RTCDataChannelInfo | null =
        this.dataChannelManager.createDataChannel(pc, pcId, label, dataChannelDict);
      return info;
    } catch (e) {
      Logger.error(`[pcId:${pcId}] createDataChannel failed: ${(e as Error).message}`);
      return null;
    }
  }

  public dataChannelSend(pcId: number, reactTag: string, data: string, type: string): void {
    try {
      this.dataChannelManager.dataChannelSend(reactTag, data, type);
    } catch (e) {
      Logger.error(`[reactTag:${reactTag}] dataChannelSend failed: ${(e as Error).message}`);
    }
  }

  public dataChannelClose(pcId: number, reactTag: string): void {
    try {
      this.dataChannelManager.dataChannelClose(reactTag);
    } catch (e) {
      Logger.error(`[reactTag:${reactTag}] dataChannelClose failed: ${(e as Error).message}`);
    }
  }

  public dataChannelDispose(pcId: number, reactTag: string): void {
    try {
      this.dataChannelManager.dataChannelDispose(reactTag);
    } catch (e) {
      Logger.error(`[reactTag:${reactTag}] dataChannelDispose failed: ${(e as Error).message}`);
    }
  }

  public async mediaStreamCreate(streamId: string): Promise<void> {
    try {
      await this.mediaStreamManager.mediaStreamCreate(streamId);
    } catch (e) {
      Logger.error(`mediaStreamCreate failed: ${(e as Error).message}`);
    }
  }

  public async mediaStreamAddTrack(streamId: string, pcId: number, trackId: string): Promise<void> {
    try {
      await this.mediaStreamManager.mediaStreamAddTrack(streamId, pcId, trackId);
    } catch (e) {
      Logger.error(`mediaStreamAddTrack failed: ${(e as Error).message}`);
    }
  }

  public async mediaStreamRemoveTrack(streamId: string, pcId: number, trackId: string): Promise<void> {
    try {
      await this.mediaStreamManager.mediaStreamRemoveTrack(streamId, pcId, trackId);
    } catch (e) {
      Logger.error(`mediaStreamRemoveTrack failed: ${(e as Error).message}`);
    }
  }

  public async mediaStreamRelease(streamId: string): Promise<void> {
    try {
      this.localStreams.delete(streamId);
      await this.mediaStreamManager.mediaStreamRelease(streamId);
    } catch (e) {
      Logger.error(`mediaStreamRelease failed: ${(e as Error).message}`);
    }
  }

  public async mediaStreamTrackSetEnabled(pcId: number, trackId: string, enabled: boolean): Promise<void> {
    await this.mediaStreamManager.mediaStreamTrackSetEnabled(pcId, trackId, enabled);
  }

  public async mediaStreamTrackSetVolume(pcId: number, trackId: string, volume: number): Promise<void> {
    await this.mediaStreamManager.mediaStreamTrackSetVolume(pcId, trackId, volume);
  }

  public async mediaStreamTrackRelease(trackId: string): Promise<void> {
    await this.mediaStreamManager.mediaStreamTrackRelease(trackId);
  }

  public async mediaStreamTrackApplyConstraints(trackId: string, constraints: Object): Promise<Object> {
    Logger.warn(`mediaStreamTrackApplyConstraints not implemented, trackId=${trackId}`);
    return constraints;
  }

  public mediaStreamTrackSetVideoEffects(trackId: string, effects: string[]): void {
    Logger.warn(`mediaStreamTrackSetVideoEffects not implemented, trackId=${trackId}, effects=${JSON.stringify(effects)}`);
  }

  public audioSessionDidActivate(): void {
    Logger.warn('audioSessionDidActivate not implemented (iOS only)');
  }

  public audioSessionDidDeactivate(): void {
    Logger.warn('audioSessionDidDeactivate not implemented (iOS only)');
  }

  public async startPiP(viewTag: number): Promise<boolean> {
    try {
      const result = await pipManager.startPiP(viewTag);
      return result;
    } catch (e) {
      Logger.error(`startPiP failed: ${(e as Error).message}`);
      return false;
    }
  }

  public async stopPiP(viewTag: number): Promise<boolean> {
    try {
      const result = await pipManager.stopPiP(viewTag);
      return result;
    } catch (e) {
      Logger.error(`stopPiP failed: ${(e as Error).message}`);
      return false;
    }
  }

  public async checkPermission(permission: string): Promise<string> {
    const permissionName = this.mapPermissionName(permission);
    let atManager = abilityAccessCtrl.createAtManager();

    try {
      const bundleInfo = await bundleManager.getBundleInfoForSelf(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION
      );
      const tokenId = bundleInfo.appInfo.accessTokenId;
      const grantStatus = await atManager.checkAccessToken(tokenId, permissionName);

      if (grantStatus === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
        return 'granted';
      }
      if (grantStatus === abilityAccessCtrl.GrantStatus.PERMISSION_DENIED) {
        return 'denied';
      }
      return 'prompt';
    } catch (error) {
      return 'prompt';
    }
  }

  public async requestPermission(permission: string): Promise<boolean> {
    const permissionName = this.mapPermissionName(permission);
    let atManager = abilityAccessCtrl.createAtManager();

    try {
      const context = this.ctx.uiAbilityContext;
      if (!context) {
        Logger.error(`requestPermission ${permission}: context is null`);
        return false;
      }
      
      const result = await atManager.requestPermissionsFromUser(context, [permissionName]);
      if (result && result.authResults && result.authResults.length > 0) {
        Logger.debug(`requestPermission ${permission} result: ${result.authResults[0]}`);
        return result.authResults[0] === 0;
      }
      return false;
    } catch (error) {
      Logger.error(`requestPermission ${permission} error: ${JSON.stringify(error)}`);
      return false;
    }
  }

  private parseRTCConfiguration(map: Object): webrtc.RTCConfiguration {
    const configMap = map as Record<string, ESObject>;
    const config: webrtc.RTCConfiguration = {};
    if (configMap['iceServers']) {
      const iceServersArray = configMap['iceServers'] as Array<Record<string, ESObject>>;
      config.iceServers = [];

      for (const serverMap of iceServersArray) {
        const server: Record<string, ESObject> = {};

        if (serverMap['urls']) {
          const urls: ESObject = serverMap['urls'];
          if (typeof urls === 'string') {
            server['urls'] = urls;
          } else if (Array.isArray(urls)) {
            server['urls'] = urls as string[];
          }
        }

        if (serverMap['username']) {
          server['username'] = serverMap['username'] as string;
        }
        if (serverMap['credential']) {
          server['credential'] = serverMap['credential'] as string;
        }

        config.iceServers.push(server as webrtc.RTCIceServer);
      }
    }
    if (configMap['iceTransportPolicy']) {
      const policy = configMap['iceTransportPolicy'] as string;
      (config as Record<string, ESObject>)['iceTransportPolicy'] = policy;
    }
    if (configMap['bundlePolicy']) {
      const policy = configMap['bundlePolicy'] as string;
      (config as Record<string, ESObject>)['bundlePolicy'] = policy;
    }
    if (configMap['rtcpMuxPolicy']) {
      const policy = configMap['rtcpMuxPolicy'] as string;
      (config as Record<string, ESObject>)['rtcpMuxPolicy'] = policy;
    }
    if (configMap['iceCandidatePoolSize']) {
      const size = configMap['iceCandidatePoolSize'] as number;
      if (size > 0) {
        config.iceCandidatePoolSize = size;
      }
    }

    return config;
  }

  private mapPermissionName(permission: string): Permissions {
    if (permission === 'camera') {
      return 'ohos.permission.CAMERA';
    } else if (permission === 'microphone') {
      return 'ohos.permission.MICROPHONE';
    }
    return 'ohos.permission.CAMERA';
  }
}
