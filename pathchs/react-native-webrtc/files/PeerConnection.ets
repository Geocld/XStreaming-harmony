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

import webrtc from '@ohos/webrtc';
import {
  AddTrackResult,
  AddTransceiverOptions,
  AddTransceiverResult,
  CreateAnswerResult,
  CreateOfferResult,
  NewTransceiverInfo,
  RTCDataChannelInfo,
  RTCRtcpParameters,
  RTCRtpParameters,
  RTCRtpReceiverState,
  RTCRtpSenderState,
  RTCRtpSendParameters,
  RTCRtpTransceiverState,
  SDPInfo,
  SetLocalDescriptionResult,
  SetRemoteDescriptionResult,
  TrackInfo,
  CandidateInfo,
  CandidateParams,
  ConnectionStateInfo,
  IceConnectionInfo,
  IceGatheringInfo,
  NegotiatedNeedInfo,
  SignalingInfo,
  OnTrackParams,
  StreamInfo,
  DataChannelOpenParams,
  PeerConnectionOnRemoveTrack,
} from './Type';
import { TurboModuleContext, UITurboModule } from '@rnoh/react-native-openharmony';
import { WebRTCEvent } from './WebRTCEvent';
import { util } from '@kit.ArkTS';
import { audio } from '@kit.AudioKit';
import { mediaDevicesManager } from './MediaDevices';
import { DataChannelManager } from './DataChannel';
import Logger from './Logger';

export class PeerConnectionObserver {
  private readonly pcId: number;
  private peerConnection: webrtc.RTCPeerConnection | null = null;
  private ctx: TurboModuleContext | null = null;
  private transceiverNextId: number = 0;
  public readonly remoteStreamIds: Map<string, string> = new Map();
  public readonly remoteStreams: Map<string, webrtc.MediaStream> = new Map();
  public readonly remoteTracks: Map<string, webrtc.MediaStreamTrack> = new Map();

  constructor(pcId: number) {
    this.pcId = pcId;
  }

  public setContext(ctx: TurboModuleContext): void {
    this.ctx = ctx;
  }

  public getPcId(): number {
    return this.pcId;
  }

  public getPeerConnection(): webrtc.RTCPeerConnection | null {
    return this.peerConnection;
  }

  public setPeerConnection(pc: webrtc.RTCPeerConnection): void {
    this.peerConnection = pc;
  }

  public getNextTransceiverId(): number {
    return this.transceiverNextId++;
  }

  public close(): void {
    if (this.peerConnection) {
      this.peerConnection.close();
      Logger.debug(`[pcId:${this.pcId}] PeerConnection closed`);
    }
  }

  public dispose(): void {
    this.remoteStreamIds.forEach((streamReactTag: string) => {
      mediaDevicesManager.removeStream(streamReactTag);
    });
    this.remoteStreamIds.clear();
    this.remoteStreams.clear();
    this.remoteTracks.clear();
    if (this.peerConnection) {
      this.peerConnection.close();
      this.peerConnection = null;
    }
    Logger.debug(`[pcId:${this.pcId}] PeerConnection disposed`);
  }
}

export class PeerConnectionManager extends UITurboModule {
  private static instance: PeerConnectionManager | null = null;
  private readonly audioDeviceModule: webrtc.AudioDeviceModule = new webrtc.AudioDeviceModule({
    rendererUsage: audio.StreamUsage.STREAM_USAGE_GAME,
    outputSampleRate: 48000,
    useStereoOutput: true,
    useLowLatency: true
  });
  private factory: webrtc.PeerConnectionFactory = new webrtc.PeerConnectionFactory({
    adm: this.audioDeviceModule
  });
  private peerConnectionObservers: Map<number, PeerConnectionObserver> = new Map();
  private transceiverOrderCounter: number = 1;
  private webRTCEvent = new WebRTCEvent(this.ctx);
  private dataChannelManager: DataChannelManager | null = null;
  private beforeReceiverTracks: Map<string, string> = new Map();

  private normalizeIceConnectionState(state: string | undefined): string {
    if (state === 'completed') {
      return 'connected';
    }
    return state ?? 'new';
  }

  public static getInstance(ctx?: TurboModuleContext): PeerConnectionManager {
    if (!PeerConnectionManager.instance) {
      if (!ctx) {
        throw new Error('PeerConnectionManager requires ctx for first initialization');
      }
      PeerConnectionManager.instance = new PeerConnectionManager(ctx);
    }
    return PeerConnectionManager.instance;
  }

  public static hasInstance(): boolean {
    return PeerConnectionManager.instance !== null;
  }

  public static destroyInstance(): void {
    if (PeerConnectionManager.instance) {
      PeerConnectionManager.instance = null;
    }
  }

  private constructor(ctx: TurboModuleContext) {
    super(ctx);
    this.webRTCEvent = new WebRTCEvent(ctx);
    Logger.info(
      `PeerConnectionManager audio output configured, rendererUsage=${audio.StreamUsage.STREAM_USAGE_GAME}, ` +
        'useLowLatency=true, useStereoOutput=true'
    );
  }

  public getPC(pcId: number): webrtc.RTCPeerConnection | null {
    const observer = this.peerConnectionObservers.get(pcId);
    if (!observer) {
      Logger.error(`[pcId:${pcId}] Observer not found`);
      return null;
    }
    return observer.getPeerConnection();
  }

  private getObserver(pcId: number): PeerConnectionObserver | undefined {
    return this.peerConnectionObservers.get(pcId);
  }

  async peerConnectionCreateOffer(pcId: number, options: Object): Promise<Object> {
    const pc: webrtc.RTCPeerConnection | null = this.getPC(pcId);
    if (!pc) {
      return Promise.reject(new Error(`PeerConnection not found for pcId: ${pcId}`));
    }
    const initialMids: (string | null)[] = [];
    const initialTransceivers: webrtc.RTCRtpTransceiver[] = pc.getTransceivers();
    for (let i: number = 0; i < initialTransceivers.length; i++) {
      const t: webrtc.RTCRtpTransceiver = initialTransceivers[i];
      initialMids.push(t.mid);
    }
    try {
      const offerOptions: webrtc.RTCOfferOptions = options as webrtc.RTCOfferOptions;
      const sessionDesc: webrtc.RTCSessionDescription =
        await pc.createOffer(offerOptions) as webrtc.RTCSessionDescription;
      Logger.debug(`[pcId:${pcId}] createOffer success, type=${sessionDesc.type}`);
      const sdpInfo: SDPInfo = {
        sdp: sessionDesc.sdp,
        type: sessionDesc.type
      };
      const transceiversInfo: RTCRtpTransceiverState[] = this.collectTransceiversState(pc, pcId);
        const newTransceivers: NewTransceiverInfo[] = [];
        const currentTransceivers: webrtc.RTCRtpTransceiver[] = pc.getTransceivers();
        const newTransceiversCount: number = currentTransceivers.length - initialTransceivers.length;
        if (newTransceiversCount > 0) {
          for (let i: number = initialTransceivers.length; i < currentTransceivers.length; i++) {
            newTransceivers.push({
              transceiverOrder: ++this.transceiverOrderCounter,
              transceiver: transceiversInfo[i]
            });
          }
        }

        const result: CreateOfferResult = {
        sdpInfo: sdpInfo,
        newTransceivers: newTransceivers,
        transceiversInfo: transceiversInfo
      };
      return result as Object;

    } catch (e) {
      Logger.error(`[pcId:${pcId}] createOffer failed: ${(e as Error).message}`);
      return Promise.reject(new Error((e as Error).message));
    }
  }

  async peerConnectionCreateAnswer(pcId: number, options: Object): Promise<Object> {
    const pc: webrtc.RTCPeerConnection | null = this.getPC(pcId);
    if (!pc) {
      return Promise.reject(new Error(`PeerConnection not found for pcId: ${pcId}`));
    }

    try {
      const answerOptions: webrtc.RTCOfferOptions = options as webrtc.RTCOfferOptions;
      const sessionDesc: webrtc.RTCSessionDescription =
        await pc.createAnswer(answerOptions) as webrtc.RTCSessionDescription;

      Logger.debug(`[pcId:${pcId}] createAnswer success, type=${sessionDesc.type}`);

      const sdpInfo: SDPInfo = {
        sdp: sessionDesc.sdp,
        type: sessionDesc.type
      };

      const transceiversInfo: RTCRtpTransceiverState[] = this.collectTransceiversState(pc, pcId);

      const result: CreateAnswerResult = {
        sdpInfo: sdpInfo,
        transceiversInfo: transceiversInfo
      };

      return result as Object;

    } catch (e) {
      Logger.error(`[pcId:${pcId}] createAnswer failed: ${(e as Error).message}`);
      return Promise.reject(new Error((e as Error).message));
    }
  }

  async peerConnectionSetLocalDescription(pcId: number, desc: Object | null): Promise<Object> {
    const pc: webrtc.RTCPeerConnection | null = this.getPC(pcId);
    if (!pc) {
      return Promise.reject(new Error(`PeerConnection not found for pcId: ${pcId}`));
    }

    try {
      let sessionDesc: webrtc.RTCSessionDescription | undefined = undefined;
      if (desc !== null) {
        const descObj = desc as webrtc.RTCSessionDescription;
        sessionDesc = {
          type: descObj.type,
          sdp: descObj.sdp
        } as webrtc.RTCSessionDescription;
      }

      await pc.setLocalDescription(sessionDesc);
      Logger.debug(`[pcId:${pcId}] setLocalDescription success`);

      const localDesc: webrtc.RTCSessionDescription = pc.localDescription as webrtc.RTCSessionDescription;
      const sdpInfo: SDPInfo = {
        sdp: localDesc ? localDesc.sdp : '',
        type: localDesc ? localDesc.type : ''
      };

      const transceiversInfo: RTCRtpTransceiverState[] = this.collectTransceiversState(pc, pcId);

      const result: SetLocalDescriptionResult = {
        sdpInfo: sdpInfo,
        transceiversInfo: transceiversInfo
      };

      return result as Object;

    } catch (e) {
      Logger.error(`[pcId:${pcId}] setLocalDescription failed: ${(e as Error).message}`);
      return Promise.reject(new Error((e as Error).message));
    }
  }

  async peerConnectionSetRemoteDescription(pcId: number, desc: Object): Promise<Object> {

    const pc: webrtc.RTCPeerConnection | null = this.getPC(pcId);
    if (!pc) {
      return Promise.reject(new Error(`PeerConnection not found for pcId: ${pcId}`));
    }

    const initialMids: (string | null)[] = [];
    const initialTransceivers: webrtc.RTCRtpTransceiver[] = pc.getTransceivers();
    for (let i: number = 0; i < initialTransceivers.length; i++) {
      initialMids.push(initialTransceivers[i].mid);
      const receiver: webrtc.RTCRtpReceiver = initialTransceivers[i].receiver;
      if (receiver.track) {
        this.beforeReceiverTracks.set(receiver.track.id, receiver.track.id);
      }
    }

    try {
      const descObj = desc as webrtc.RTCSessionDescription;
      const sessionDesc = {
        type: descObj.type,
        sdp: descObj.sdp
      } as webrtc.RTCSessionDescription;

      await pc.setRemoteDescription(sessionDesc);
      this.checkRemovedTracks(pcId, pc, this.beforeReceiverTracks);
      Logger.debug(`[pcId:${pcId}] setRemoteDescription success`);

      const remoteDesc: webrtc.RTCSessionDescription | null = pc.remoteDescription as webrtc.RTCSessionDescription;
      const sdpInfo: SDPInfo = {
        sdp: remoteDesc ? remoteDesc.sdp : '',
        type: remoteDesc ? remoteDesc.type : ''
      };

      const transceiversInfo: RTCRtpTransceiverState[] = this.collectTransceiversState(pc, pcId);
      const newTransceivers: NewTransceiverInfo[] = [];
      const currentTransceivers: webrtc.RTCRtpTransceiver[] = pc.getTransceivers();
      const newTransceiversCount: number = currentTransceivers.length - initialTransceivers.length;
      if (newTransceiversCount > 0) {
        for (let i: number = initialTransceivers.length; i < currentTransceivers.length; i++) {
          newTransceivers.push({
            transceiverOrder: ++this.transceiverOrderCounter,
            transceiver: transceiversInfo[i]
          });
        }
      }

      const result: SetRemoteDescriptionResult = {
        sdpInfo: sdpInfo,
        newTransceivers: newTransceivers,
        transceiversInfo: transceiversInfo
      };

      return result as Object;

    } catch (e) {
      Logger.error(`[pcId:${pcId}] setRemoteDescription failed: ${(e as Error).message}`);
      return Promise.reject(new Error((e as Error).message));
    }
  }

  async peerConnectionAddICECandidate(pcId: number, candidate: Object): Promise<Object> {
    const pc: webrtc.RTCPeerConnection | null = this.getPC(pcId);
    if (!pc) {
      return Promise.reject(new Error(`PeerConnection not found for pcId: ${pcId}`));
    }

    try {
      const candidateObj: webrtc.RTCIceCandidate = candidate as webrtc.RTCIceCandidate;
      const isEndOfCandidates: boolean = candidateObj.candidate === ''
        && (candidateObj.sdpMid === null || candidateObj.sdpMid === undefined)
        && (candidateObj.sdpMLineIndex === null || candidateObj.sdpMLineIndex === undefined);

      if (isEndOfCandidates) {
        Logger.debug(`[pcId:${pcId}] skip native addIceCandidate for end-of-candidates marker`);
      } else {
        if (!candidateObj.candidate || candidateObj.candidate.length === 0) {
          Logger.warn(`[pcId:${pcId}] skip addIceCandidate: empty candidate`);
        } else {
        const iceCandidate = {
          candidate: candidateObj.candidate,
          sdpMid: candidateObj.sdpMid,
          sdpMLineIndex: candidateObj.sdpMLineIndex
        } as webrtc.RTCIceCandidate;

        await pc.addIceCandidate(iceCandidate);
        }
      }

      const remoteDesc: webrtc.RTCSessionDescription | null = pc.remoteDescription as webrtc.RTCSessionDescription;
      const sdpInfo: SDPInfo = {
        sdp: remoteDesc ? remoteDesc.sdp : '',
        type: remoteDesc ? remoteDesc.type : ''
      };

      return sdpInfo as Object;

    } catch (e) {
      Logger.error(`[pcId:${pcId}] addIceCandidate failed: ${(e as Error).message}`);
      return Promise.reject(new Error((e as Error).message));
    }
  }

  peerConnectionRestartIce(pcId: number): void {
    const pc: webrtc.RTCPeerConnection | null = this.getPC(pcId);
    if (!pc) {
      return;
    }

    try {
      pc.restartIce();
      Logger.debug(`[pcId:${pcId}] restartIce success`);
    } catch (e) {
      Logger.error(`[pcId:${pcId}] restartIce failed: ${(e as Error).message}`);
    }
  }

  peerConnectionAddTrack(pcId: number, track: webrtc.MediaStreamTrack, streams: webrtc.MediaStream[]): Object | null {
    const pc: webrtc.RTCPeerConnection | null = this.getPC(pcId);
    if (!pc) {
      return null;
    }

    try {
      const sender: webrtc.RTCRtpSender = pc.addTrack(track, ...streams);
      Logger.debug(`[pcId:${pcId}] addTrack success, trackId=${track.id}`);

      const transceivers: webrtc.RTCRtpTransceiver[] = pc.getTransceivers();
      let matchedTransceiver: webrtc.RTCRtpTransceiver | null = null;

      for (let i: number = 0; i < transceivers.length; i++) {
        const t: webrtc.RTCRtpTransceiver = transceivers[i];
        const senderTrack: webrtc.MediaStreamTrack | null = t.sender.track;
        if (t.sender === sender || (senderTrack !== null && senderTrack.id === track.id)) {
          matchedTransceiver = t;
          break;
        }
      }

      if (matchedTransceiver === null) {
        matchedTransceiver = transceivers[transceivers.length - 1];
      }

      const transceiverState: RTCRtpTransceiverState = this.buildTransceiverState(pcId, matchedTransceiver);
      const senderId: string = matchedTransceiver.mid as string;

      const result: AddTrackResult = {
        transceiverOrder: ++this.transceiverOrderCounter,
        transceiver: transceiverState,
        sender: { id: senderId }
      };

      return result;
    } catch (e) {
      Logger.error(`[pcId:${pcId}] addTrack failed: ${(e as Error).message}`);
      return null;
    }
  }

  peerConnectionRemoveTrack(pcId: number, senderId: string): void {
    const pc: webrtc.RTCPeerConnection | null = this.getPC(pcId);
    if (!pc) {
      return;
    }

    try {
      const transceivers: webrtc.RTCRtpTransceiver[] = pc.getTransceivers();
      let targetSender: webrtc.RTCRtpSender | null = null;
      for (let i: number = 0; i < transceivers.length; i++) {
        const sender = transceivers[i].sender;
        if (sender && sender.track && sender.track.id === senderId) {
          targetSender = sender;
          break;
        }
      }

      if (targetSender) {
        pc.removeTrack(targetSender);
        Logger.debug(`[pcId:${pcId}] removeTrack success, senderId=${senderId}`);
      } else {
        Logger.warn(`[pcId:${pcId}] removeTrack - sender not found, senderId=${senderId}`);
      }

    } catch (e) {
      Logger.error(`[pcId:${pcId}] removeTrack failed: ${(e as Error).message}`);
    }
  }

  peerConnectionAddTransceiver(pcId: number, options: AddTransceiverOptions,
    track: webrtc.MediaStreamTrack | null): Object | null {
    const pc: webrtc.RTCPeerConnection | null = this.getPC(pcId);
    if (!pc) {
      return null;
    }
    try {
      let transceiver: webrtc.RTCRtpTransceiver;
      const init = options.init as webrtc.RTCRtpTransceiverInit;
      if (track) {
        transceiver = pc.addTransceiver(track, init);
      } else if (options.type) {
        transceiver = pc.addTransceiver(options.type, init);
      } else {
        throw new Error('Neither track nor type provided for addTransceiver');
      }
      const transceiverState: RTCRtpTransceiverState = this.buildTransceiverState(pcId, transceiver);

      const result: AddTransceiverResult = {
        transceiverOrder: ++this.transceiverOrderCounter,
        transceiver: transceiverState
      };

      return result as Object;

    } catch (e) {
      Logger.error(`[pcId:${pcId}] addTransceiver failed: ${(e as Error).message}`);
      return null;
    }
  }

  async peerConnectionGetStats(pcId: number): Promise<string> {
    const pc = this.getPC(pcId);
    if (!pc) {
      return "[]";
    }
    try {
      const report: webrtc.RTCStatsReport = await pc.getStats();
      return this.statsToJSON(report);
    } catch (e) {
      return "[]";
    }
  }

  peerConnectionSetConfiguration(pcId: number, configuration: webrtc.RTCConfiguration): void {
    const pc = this.getPC(pcId);
    if (!pc) {
      return;
    }
    try {
      pc.setConfiguration(configuration);
      Logger.debug(`[pcId:${pcId}] setConfiguration success`);
    } catch (e) {
      Logger.error(`[pcId:${pcId}] setConfiguration failed: ${(e as Error).message}`);
    }
  }

  private statsToJSON(report: webrtc.RTCStatsReport): string {
    let entries: Array<Array<string | object>> = [];
    if (report && report.stats) {
      report.stats.forEach((value: object, key: string) => {
        let pair: Array<string | object> = [key, value];
        entries.push(pair);
      });
    }
    return JSON.stringify(entries);
  }

  private buildTransceiverState(pcId: number, transceiver: webrtc.RTCRtpTransceiver): RTCRtpTransceiverState {
    const senderParams: webrtc.RTCRtpSendParameters = transceiver.sender.getParameters();
    const receiverParams: webrtc.RTCRtpParameters = transceiver.receiver.getParameters();
    const senderTrack: webrtc.MediaStreamTrack | null = transceiver.sender.track;
    const receiverTrack: webrtc.MediaStreamTrack | null = transceiver.receiver.track;

    let stableId: string = '';
    if (senderTrack !== null) {
      stableId = senderTrack.id;
    }

    let senderTrackInfo: TrackInfo | null = null;
    if (senderTrack !== null) {
      senderTrackInfo = {
        enabled: senderTrack.enabled,
        id: senderTrack.id,
        kind: senderTrack.kind,
        readyState: senderTrack.readyState,
        remote: false,
        peerConnectionId: -1
      };
    }

    const senderRtcpInfo: RTCRtcpParameters = { cname: '', reducedSize: false };
    if (senderParams.rtcp !== undefined && senderParams.rtcp !== null) {
      senderRtcpInfo.cname = senderParams.rtcp.cname !== undefined ? senderParams.rtcp.cname : '';
      senderRtcpInfo.reducedSize = senderParams.rtcp.reducedSize !== undefined ? senderParams.rtcp.reducedSize : false;
    }

    const senderRtpParams: RTCRtpSendParameters = {
      codecs: senderParams.codecs !== undefined ? senderParams.codecs : [],
      headerExtensions: senderParams.headerExtensions !== undefined ? senderParams.headerExtensions : [],
      rtcp: senderRtcpInfo,
      transactionId: '',
      encodings: senderParams.encodings !== undefined ? senderParams.encodings : []
    };

    const senderState: RTCRtpSenderState = {
      peerConnectionId: pcId,
      id: stableId,
      track: senderTrackInfo,
      rtpParameters: senderRtpParams
    };

    let receiverTrackInfo: TrackInfo | null = null;
    if (receiverTrack !== null) {
      receiverTrackInfo = {
        enabled: receiverTrack.enabled,
        id: receiverTrack.id,
        kind: receiverTrack.kind,
        readyState: receiverTrack.readyState,
        remote: true,
        peerConnectionId: pcId
      };
    }

    const receiverRtcpInfo: RTCRtcpParameters = { cname: '', reducedSize: false };
    if (receiverParams.rtcp !== undefined && receiverParams.rtcp !== null) {
      receiverRtcpInfo.cname = receiverParams.rtcp.cname !== undefined ? receiverParams.rtcp.cname : '';
      receiverRtcpInfo.reducedSize =
        receiverParams.rtcp.reducedSize !== undefined ? receiverParams.rtcp.reducedSize : false;
    }

    const receiverRtpParams: RTCRtpParameters = {
      codecs: receiverParams.codecs !== undefined ? receiverParams.codecs : [],
      headerExtensions: receiverParams.headerExtensions !== undefined ? receiverParams.headerExtensions : [],
      rtcp: receiverRtcpInfo
    };

    const receiverState: RTCRtpReceiverState = {
      peerConnectionId: pcId,
      id: receiverTrack !== null ? receiverTrack.id : '',
      track: receiverTrackInfo,
      rtpParameters: receiverRtpParams
    };

    return {
      peerConnectionId: pcId,
      transceiverId: stableId,
      mid: transceiver.mid,
      direction: transceiver.direction,
      currentDirection: transceiver.currentDirection,
      isStopped: transceiver.direction === 'stopped' ? true : false,
      sender: senderState,
      receiver: receiverState,
      senderRtpParameters: senderRtpParams,
      receiverRtpParameters: receiverRtpParams
    };
  }

  private collectTransceiversState(pc: webrtc.RTCPeerConnection, pcId: number): RTCRtpTransceiverState[] {
    const result: RTCRtpTransceiverState[] = [];
    const transceivers: webrtc.RTCRtpTransceiver[] = pc.getTransceivers();
    for (let i: number = 0; i < transceivers.length; i++) {
      result.push(this.buildTransceiverState(pcId, transceivers[i]));
    }
    return result;
  }

  checkRemovedTracks(pcId: number, pc: webrtc.RTCPeerConnection, beforeTracks: Map<string, string>): void {
    const transceivers: webrtc.RTCRtpTransceiver[] = pc.getTransceivers();
    const afterTrackIds: Set<string> = new Set();
    for (let i: number = 0; i < transceivers.length; i++) {
      const receiver: webrtc.RTCRtpReceiver = transceivers[i].receiver;
      if (receiver.track && receiver.track.readyState !== 'ended') {
        afterTrackIds.add(receiver.track.id);
      }
    }
    beforeTracks.forEach((trackId: string, receiverId: string) => {
      if (!afterTrackIds.has(trackId)) {
        const params: PeerConnectionOnRemoveTrack = {
          pcId: pcId,
          receiverId: receiverId
        };
        this.webRTCEvent.sendEvent('peerConnectionOnRemoveTrack', params);
        const observer: PeerConnectionObserver | undefined = this.getObserver(pcId);
        if (observer) {
          observer.remoteTracks.delete(trackId);
        }
      }
    });
  }

  peerConnectionInit(configuration: Object, pcId: number): boolean {
    Logger.debug(`peerConnectionInit called for pcId: ${pcId}`);
    try {
      const rtcConfig = configuration as webrtc.RTCConfiguration;
      const observer = new PeerConnectionObserver(pcId);
      const pc = this.factory.createPeerConnection(rtcConfig);

      if (pc === null) {
        Logger.error(`[pcId:${pcId}] createPeerConnection returned null`);
        return false;
      }

      observer.setPeerConnection(pc);
      this.peerConnectionObservers.set(pcId, observer);
      Logger.debug(`[pcId:${pcId}] PeerConnection initialized`);
      pc.onsignalingstatechange = (event) => {
        const signalingState = pc.signalingState as string;
        const params: SignalingInfo = {
          pcId: pcId,
          signalingState: signalingState
        };
        this.webRTCEvent.sendEvent('peerConnectionSignalingStateChanged', params);
      };

      pc.onconnectionstatechange = (event) => {
        const params: ConnectionStateInfo = {
          pcId: pcId,
          connectionState: pc?.connectionState
        };
        this.webRTCEvent.sendEvent('peerConnectionStateChanged', params);
      };

      pc.onnegotiationneeded = (event) => {
        const params: NegotiatedNeedInfo = {
          pcId: pcId,
        };
        this.webRTCEvent.sendEvent('peerConnectionOnRenegotiationNeeded', params);
      };

      pc.oniceconnectionstatechange = (event) => {
        const params: IceConnectionInfo = {
          pcId: pcId,
          iceConnectionState: this.normalizeIceConnectionState(pc?.iceConnectionState)
        };
        this.webRTCEvent.sendEvent('peerConnectionIceConnectionChanged', params);
      };
      pc.onicegatheringstatechange = (event) => {
        let newSdp: SDPInfo = { type: '', sdp: '' };
        if (pc.localDescription) {
          newSdp.type = pc.localDescription.type;
          newSdp.sdp = pc.localDescription.sdp;
        }
        const params: IceGatheringInfo = {
          pcId: pcId,
          iceGatheringState: pc?.iceGatheringState,
          sdp: newSdp
        };
        this.webRTCEvent.sendEvent('peerConnectionIceGatheringChanged', params);
      };

      pc.onicecandidate = (event) => {
        let iceSdp: SDPInfo = { type: '', sdp: '' };
        if (pc.localDescription) {
          iceSdp.type = pc.localDescription.type;
          iceSdp.sdp = pc.localDescription.sdp;
        }
        if (event.candidate) {
          const candidateInfo: CandidateInfo = {
            sdpMLineIndex: event.candidate.sdpMLineIndex ?? -1,
            sdpMid: event.candidate.sdpMid ?? '',
            candidate: event.candidate.candidate
          };
          const params: CandidateParams = {
            pcId: pcId,
            candidate: candidateInfo,
            sdp: iceSdp
          };
          this.webRTCEvent.sendEvent('peerConnectionGotICECandidate', params);
        }
      };

      pc.ontrack = (event: webrtc.RTCTrackEvent) => {
        const receiver: webrtc.RTCRtpReceiver = event.receiver;
        const track: webrtc.MediaStreamTrack | null = receiver.track ?? event.track;
        if (!track) {
          return;
        }

        Logger.debug(`[pcId:${pcId}] ontrack, kind=${track.kind}, id=${track.id}`);

        let transceiver: webrtc.RTCRtpTransceiver | null = event.transceiver ?? null;
        const transceivers: webrtc.RTCRtpTransceiver[] = pc.getTransceivers();
        if (!transceiver) {
          for (let i: number = 0; i < transceivers.length; i++) {
            const t: webrtc.RTCRtpTransceiver = transceivers[i];
            if ((t.receiver && t.receiver === receiver)
              || (t.receiver.track && t.receiver.track.id === track.id)) {
              transceiver = t;
              break;
            }
          }
        }

        if (!transceiver) {
          Logger.warn(`[pcId:${pcId}] ontrack - transceiver not found`);
          return;
        }

        const observer: PeerConnectionObserver | undefined = this.getObserver(pcId);
        if (!observer) {
          Logger.error(`[pcId:${pcId}] ontrack - observer not found`);
          return;
        }

        if (!observer.remoteTracks.has(track.id)) {
          observer.remoteTracks.set(track.id, track);
        }
        const streams: StreamInfo[] = [];
        if (event.streams) {
          for (let i: number = 0; i < event.streams.length; i++) {
            const stream: webrtc.MediaStream = event.streams[i];
            let streamReactTag: string | undefined = observer.remoteStreamIds.get(stream.id);
            if (!streamReactTag) {
              streamReactTag = stream.id;
              observer.remoteStreamIds.set(stream.id, streamReactTag);
            }
            observer.remoteStreams.set(streamReactTag, stream);
            streams.push({ streamId: stream.id, streamReactTag: streamReactTag });
            mediaDevicesManager.streams.set(streamReactTag, stream);
            mediaDevicesManager.notifyStreamChange(streamReactTag);
          }
        }

        const params: OnTrackParams = {
          pcId: pcId,
          streams: streams,
          receiver: this.buildTransceiverState(pcId, transceiver).receiver,
          transceiverOrder: observer.getNextTransceiverId(),
          transceiver: this.buildTransceiverState(pcId, transceiver)
        };
        this.webRTCEvent.sendEvent('peerConnectionOnTrack', params);
      };

      pc.ondatachannel = (event: webrtc.RTCDataChannelEvent) => {
        Logger.debug(`[pcId:${pcId}] ondatachannel received`);
        const channel: webrtc.RTCDataChannel = event.channel;
        const reactTag: string = util.generateRandomUUID(true);
        const pcIdValue: number = pcId;
        if (this.dataChannelManager) {
          this.dataChannelManager.registerRemoteDataChannel(channel, reactTag, pcIdValue);
        }

        const dataChannelInfo: RTCDataChannelInfo = {
          peerConnectionId: pcIdValue,
          reactTag: reactTag,
          label: channel.label,
          id: channel.id ?? -1,
          ordered: channel.ordered,
          maxPacketLifeTime: channel.maxPacketLifeTime,
          maxRetransmits: channel.maxRetransmits,
          protocol: channel.protocol,
          negotiated: channel.negotiated,
          readyState: channel.readyState
        };

        const openParams: DataChannelOpenParams = {
          pcId: pcIdValue,
          dataChannel: dataChannelInfo
        };
        this.webRTCEvent.sendEvent('peerConnectionDidOpenDataChannel', openParams);
      };
      return true;
    } catch (error) {
      Logger.error(`[pcId:${pcId}] peerConnectionInit error: ${error.message}`);
      return false;
    }
  }

  peerConnectionClose(pcId: number): void {
    if (this.dataChannelManager) {
      this.dataChannelManager.disposeByPeerConnection(pcId);
    }
    const observer = this.peerConnectionObservers.get(pcId);
    if (observer) {
      observer.close();
      // Ensure remote resources are cleared locally even before dispose.
      observer.remoteStreams.clear();
      observer.remoteTracks.clear();
      observer.remoteStreamIds.clear();
    }
  }

  peerConnectionDispose(pcId: number): void {
    const observer = this.peerConnectionObservers.get(pcId);
    if (observer) {
      observer.dispose();
      this.peerConnectionObservers.delete(pcId);
    }
  }

  public setDataChannelManager(manager: DataChannelManager): void {
    this.dataChannelManager = manager;
  }

  public getPeerConnection(pcId: number): webrtc.RTCPeerConnection | undefined {
    const observer = this.peerConnectionObservers.get(pcId);
    return observer?.getPeerConnection() ?? undefined;
  }

  public async replaceLocalTrackOnAllSenders(trackId: string, nextTrack: webrtc.MediaStreamTrack | null): Promise<void> {
    if (!trackId) {
      return;
    }

    const observers = Array.from(this.peerConnectionObservers.entries());
    for (let i = 0; i < observers.length; i++) {
      const entry = observers[i];
      const pcId = entry[0] as number;
      const observer = entry[1] as PeerConnectionObserver;
      const pc = observer.getPeerConnection();
      if (!pc) {
        continue;
      }

      const senders = pc.getSenders();
      for (let j = 0; j < senders.length; j++) {
        const sender = senders[j];
        if (sender.track?.id !== trackId) {
          continue;
        }

        try {
          await sender.replaceTrack(nextTrack);
          Logger.debug(`[pcId:${pcId}] replaceLocalTrackOnAllSenders success, trackId=${trackId}, nextTrack=${nextTrack?.id ?? 'null'}`);
        } catch (e) {
          Logger.error(`[pcId:${pcId}] replaceLocalTrackOnAllSenders failed: ${(e as Error).message}`);
        }
      }
    }
  }

  public getPeerConnectionObserver(pcId: number): PeerConnectionObserver | undefined {
    return this.peerConnectionObservers.get(pcId);
  }
}

