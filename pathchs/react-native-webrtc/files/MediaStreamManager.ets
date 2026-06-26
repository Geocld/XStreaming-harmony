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
import { TurboModuleContext } from '@rnoh/react-native-openharmony';
import { MediaDevices } from './MediaDevices';
import { PeerConnectionManager } from './PeerConnection';
import Logger from './Logger';

export class MediaStreamManager {
  private static instance: MediaStreamManager | null = null;
  private localStreams: Map<string, webrtc.MediaStream> = new Map();
  private localTracks: Map<string, webrtc.MediaStreamTrack> = new Map();
  private audioSources: Map<string, webrtc.AudioSource> = new Map();
  private pcManager: PeerConnectionManager | null = null;
  private releasedTrackIds: Set<string> = new Set();
  private mediaDevices: MediaDevices | null = null;
  private ctx: TurboModuleContext | null = null;

  public static getInstance(): MediaStreamManager {
    if (!MediaStreamManager.instance) {
      MediaStreamManager.instance = new MediaStreamManager();
    }
    return MediaStreamManager.instance;
  }

  public static destroyInstance(): void {
    if (MediaStreamManager.instance) {
      MediaStreamManager.instance.localStreams.clear();
      MediaStreamManager.instance.localTracks.clear();
      MediaStreamManager.instance.releasedTrackIds.clear();
      MediaStreamManager.instance = null;
    }
  }

  private constructor() {
  }

  public getLocalTracks(): Map<string, webrtc.MediaStreamTrack> {
    return this.localTracks;
  }

  public setMediaDevices(mediaDevices: MediaDevices): void {
    this.mediaDevices = mediaDevices;
  }

  public setPcManager(manager: PeerConnectionManager): void {
    this.pcManager = manager;
  }

  public setContext(ctx: TurboModuleContext): void {
    this.ctx = ctx;
  }

  private resolveTrack(pcId: number, trackId: string): webrtc.MediaStreamTrack | undefined {
    if (pcId === -1) {
      return this.localTracks.get(trackId);
    }

    if (!this.pcManager) {
      return undefined;
    }

    const observer = this.pcManager.getPeerConnectionObserver(pcId);
    return observer?.remoteTracks.get(trackId);
  }

  private sendEvent(eventName: string, params: object): void {
    if (this.ctx) {
      this.ctx.rnInstance.emitDeviceEvent(eventName, params);
    } else {
      Logger.error(`TurboModuleContext is null, cannot send event: ${eventName}`);
    }
  }


  public addLocalTrack(trackId: string, track: webrtc.MediaStreamTrack): void {
    this.localTracks.set(trackId, track);
    this.releasedTrackIds.delete(trackId);
    if (track.kind === 'audio') {
      const audioTrack = track as webrtc.AudioTrack;
      const source = audioTrack.getSource();
      if (source) {
        this.audioSources.set(trackId, source as webrtc.AudioSource);
      }
    }
  }

  async mediaStreamCreate(id: string): Promise<void> {
    try {
      if (!id) {
        Logger.error('mediaStreamCreate - streamId is empty');
        throw new Error('streamId 不能为空');
      }
      const mediaStream: webrtc.MediaStream = new webrtc.MediaStream();
      this.localStreams.set(id, mediaStream);
      if (this.mediaDevices) {
        this.mediaDevices.streams.set(id, mediaStream);
      }
      Logger.debug(`mediaStreamCreate success, streamId=${id}`);
    } catch (error) {
      Logger.error(`mediaStreamCreate failed: ${error}`);
    }
  }

  async mediaStreamAddTrack(streamId: string, pcId: number, trackId: string): Promise<void> {
    if (!streamId || !trackId) {
      Logger.error('mediaStreamAddTrack - params is empty');
      return;
    }
    const mediaStream: webrtc.MediaStream | undefined = this.localStreams.get(streamId);
    if (!mediaStream) {
      Logger.error(`mediaStreamAddTrack - stream not found, streamId=${streamId}`);
      return;
    }

    const mediaTrack: webrtc.MediaStreamTrack | undefined = this.resolveTrack(pcId, trackId);
    if (!mediaTrack) {
      Logger.error(`mediaStreamAddTrack - track not found, pcId=${pcId}, trackId=${trackId}`);
      return;
    }

    try {
      mediaStream.addTrack(mediaTrack);
      if (this.mediaDevices) {
        this.mediaDevices.notifyStreamChange(streamId);
      }
      Logger.info(`mediaStreamAddTrack success, streamId=${streamId}, pcId=${pcId}, kind=${mediaTrack.kind}, trackId=${trackId}`);
    } catch (error) {
      Logger.error(`mediaStreamAddTrack failed: ${error}`);
    }
  }

  async mediaStreamRemoveTrack(streamId: string, pcId: number, trackId: string): Promise<void> {
    if (!streamId || !trackId) {
      Logger.error('mediaStreamRemoveTrack - params is empty');
      return;
    }
    const mediaStream: webrtc.MediaStream | undefined = this.localStreams.get(streamId);
    if (!mediaStream) {
      Logger.error(`mediaStreamRemoveTrack - stream not found, streamId=${streamId}`);
      return;
    }

    const mediaTrack: webrtc.MediaStreamTrack | undefined = this.resolveTrack(pcId, trackId);
    if (!mediaTrack) {
      Logger.error(`mediaStreamRemoveTrack - track not found, pcId=${pcId}, trackId=${trackId}`);
      return;
    }
    try {
      mediaStream.removeTrack(mediaTrack);
      Logger.debug(`mediaStreamRemoveTrack success, kind=${mediaTrack.kind}`);
      if (this.mediaDevices) {
        this.mediaDevices.notifyStreamChange(streamId);
      }
    } catch (error) {
      Logger.error(`mediaStreamRemoveTrack failed: ${JSON.stringify(error)}`);
    }
  }

  async mediaStreamRelease(streamId: string): Promise<void> {
    if (!streamId) {
      Logger.error('mediaStreamRelease - streamId is empty');
      return;
    }

    const mediaStream: webrtc.MediaStream | undefined = this.localStreams.get(streamId);
    if (!mediaStream) {
      Logger.warn(`mediaStreamRelease - stream not found, streamId=${streamId}`);
      return;
    }

    this.localStreams.delete(streamId);

    if (this.mediaDevices) {
      this.mediaDevices.streams.delete(streamId);
    }
    Logger.debug(`mediaStreamRelease success, streamId=${streamId}`);
  }

  async mediaStreamTrackSetEnabled(pcId: number, trackId: string, enabled: boolean): Promise<void> {
    if (!trackId) {
      Logger.warn('mediaStreamTrackSetEnabled - trackId is empty');
      return;
    }

    const track = this.resolveTrack(pcId, trackId);

    if (!track) {
      Logger.warn(`mediaStreamTrackSetEnabled - track not found, trackId=${trackId}`);
      return;
    }

    track.enabled = enabled;
    Logger.debug(`mediaStreamTrackSetEnabled, trackId=${trackId}, enabled=${enabled}`);
  }

  async mediaStreamTrackSetVolume(pcId: number, trackId: string, volume: number): Promise<void> {
    if (!trackId || trackId === '') {
      Logger.warn('mediaStreamTrackSetVolume - trackId is empty');
      return;
    }

    if (!Number.isFinite(volume)) {
      Logger.warn(`mediaStreamTrackSetVolume - invalid volume=${volume}`);
      return;
    }

    const track = this.resolveTrack(pcId, trackId);
    if (!track) {
      Logger.warn(`mediaStreamTrackSetVolume - track not found, pcId=${pcId}, trackId=${trackId}`);
      return;
    }

    if (track.kind !== 'audio') {
      Logger.warn(`mediaStreamTrackSetVolume - not an audio track, kind=${track.kind}`);
      return;
    }

    // Reliable fallback for local tracks: treat volume<=0 as mute and >0 as unmute.
    // Some @ohos/webrtc versions may not reflect AudioSource.setVolume in uplink level.
    if (pcId === -1) {
      const shouldEnable: boolean = volume > 0;
      if (track.enabled !== shouldEnable) {
        track.enabled = shouldEnable;
        Logger.debug(`mediaStreamTrackSetVolume local fallback, trackId=${trackId}, enabled=${shouldEnable}`);
      }
    }

    const cachedSource = this.audioSources.get(trackId);
    if (cachedSource && typeof cachedSource.setVolume === 'function') {
      cachedSource.setVolume(volume);
      Logger.debug(`mediaStreamTrackSetVolume, pcId=${pcId}, trackId=${trackId}, volume=${volume}`);
      return;
    }

    const audioTrack = track as webrtc.AudioTrack;
    const audioTrackObj = audioTrack as Object as Record<string, Object>;
    if (typeof audioTrackObj['setVolume'] === 'function') {
      interface AudioTrackWithVolume {
        setVolume(volume: number): void;
      }
      (audioTrack as Object as AudioTrackWithVolume).setVolume(volume);
      Logger.debug(`mediaStreamTrackSetVolume, pcId=${pcId}, trackId=${trackId}, volume=${volume} on audioTrack`);
      return;
    }

    const source = audioTrack.getSource();
    if (!source) {
      Logger.warn(`mediaStreamTrackSetVolume - audioSource is null, pcId=${pcId}, trackId=${trackId}`);
      return;
    }

    const audioSource = source as webrtc.AudioSource;
    this.audioSources.set(trackId, audioSource);
    if (typeof audioSource.setVolume === 'function') {
      audioSource.setVolume(volume);
      Logger.debug(`mediaStreamTrackSetVolume, pcId=${pcId}, trackId=${trackId}, volume=${volume}`);
    } else {
      Logger.warn(`mediaStreamTrackSetVolume - setVolume unsupported for source, pcId=${pcId}, trackId=${trackId}`);
    }
  }

  async mediaStreamTrackRelease(trackId: string): Promise<void> {
    if (!trackId || trackId === '') {
      Logger.warn('mediaStreamTrackRelease - trackId is empty');
      return;
    }

    if (!this.localTracks) {
      Logger.warn('mediaStreamTrackRelease - localTracks is null');
      return;
    }

    const track = this.localTracks.get(trackId);
    if (!track) {
      Logger.warn(`mediaStreamTrackRelease - track not found, trackId=${trackId}`);
      return;
    }

    if (this.pcManager) {
      await this.pcManager.replaceLocalTrackOnAllSenders(trackId, null);
    }

    this.localStreams.forEach((stream: webrtc.MediaStream, streamId: string) => {
      const localTrack = stream.getTrackById(trackId);
      if (!localTrack) {
        return;
      }
      try {
        stream.removeTrack(localTrack);
        if (this.mediaDevices) {
          this.mediaDevices.notifyStreamChange(streamId);
        }
      } catch (error) {
        Logger.warn(`mediaStreamTrackRelease removeTrack failed, streamId=${streamId}, trackId=${trackId}, error=${JSON.stringify(error)}`);
      }
    });

    track.enabled = false;
    if (track.stop) {
      track.stop();
    }
    this.localTracks.delete(trackId);
    this.audioSources.delete(trackId);
    Logger.debug(`mediaStreamTrackRelease success, trackId=${trackId}`);
  }
}
