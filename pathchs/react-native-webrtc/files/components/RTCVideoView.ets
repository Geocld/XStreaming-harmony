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

import webrtc, { ScalingMode, VideoRenderController } from '@ohos/webrtc';
import {
  Descriptor, ViewBaseProps, RNComponentContext, RNViewBase,
} from '@rnoh/react-native-openharmony';
import { common } from '@kit.AbilityKit';
import { mediaDevicesManager } from '../MediaDevices';
import { pipManager } from '../PiPManager';
import Logger from '../Logger';

class RTCVideoRenderController extends VideoRenderController {
  private dimensionCallback: ((width: number, height: number) => void) | null = null;
  private cachedVideoTrack: webrtc.MediaStreamTrack | null = null;
  private cachedMirror: boolean = false;
  private cachedScalingMode: ScalingMode = ScalingMode.AspectFill;

  setDimensionCallback(cb: (width: number, height: number) => void): void {
    this.dimensionCallback = cb;
  }

  setVideoTrack(track: webrtc.MediaStreamTrack | null): void {
    this.cachedVideoTrack = track;
    super.setVideoTrack(track);
  }

  setMirror(mirror: boolean): void {
    this.cachedMirror = mirror;
    super.setMirror(mirror);
  }

  setScalingMode(mode: ScalingMode): void {
    this.cachedScalingMode = mode;
    super.setScalingMode(mode);
  }

  onSurfaceCreated(surfaceId: string): void {
    super.onSurfaceCreated(surfaceId);
    // Restore cached settings when surface is recreated
    if (this.cachedVideoTrack) {
      super.setVideoTrack(this.cachedVideoTrack);
    }
    super.setMirror(this.cachedMirror);
    super.setScalingMode(this.cachedScalingMode);
    Logger.debug(`RTCVideoView RenderController restore cached state: mirror=${this.cachedMirror}, mode=${this.cachedScalingMode}`);
  }

  onSurfaceChanged(surfaceId: string, rect: SurfaceRect): void {
    super.onSurfaceChanged(surfaceId, rect);
    if (this.dimensionCallback) {
      this.dimensionCallback(rect.surfaceWidth, rect.surfaceHeight);
    }
  }

  onSurfaceDestroyed(surfaceId: string): void {
    super.onSurfaceDestroyed(surfaceId);
  }
}

export interface PIPOptions {
  enabled?: boolean;
  preferredSize?: preferredSize;
  startAutomatically?: boolean;
  stopAutomatically?: boolean;
}

export interface preferredSize {
  width: number;
  height: number;
}

export interface RTCVideoViewProps extends ViewBaseProps {
  streamURL: string;
  objectFit: string;
  mirror: boolean;
  zOrder: number;
  onDimensionsChange?: boolean;
  iosPIP?: PIPOptions;
}

export type RTCVideoViewDescriptor = Descriptor<"RTCVideoView", RTCVideoViewProps>;

@Component
export struct RTCVideoView {
  public static readonly NAME: string = "RTCVideoView";
  public ctx: RNComponentContext = Object() as RNComponentContext;
  public tag: number = 0;
  private mXComponentController: RTCVideoRenderController = new RTCVideoRenderController();
  @State streamURL: string = '';
  @State mirror: boolean = false;
  @State objectFit: string = '';
  @State zOrder: number = 0;
  private localVideoTrack?: webrtc.MediaStreamTrack;
  private localAudioTrack?: webrtc.MediaStreamTrack;
  private mediaDevices = mediaDevicesManager;
  private currentTrackId: string = '';
  private onDimensionsChangeEnabled: boolean = false;
  private pipOptions?: PIPOptions = undefined;
  private contentWidth: number = 720;
  private contentHeight: number = 1280;
  private isPiPRegistered: boolean = false;
  private streamChangeCallback: (() => void) | null = null;

  private getEffectivePiPSize(): preferredSize {
    const width = this.pipOptions?.preferredSize?.width;
    const height = this.pipOptions?.preferredSize?.height;
    if (width && height && width > 0 && height > 0) {
      return { width, height };
    }
    return { width: this.contentWidth, height: this.contentHeight };
  }

  InitXComponent() {
    const descriptor: RTCVideoViewDescriptor =
      this.ctx.descriptorRegistry.getDescriptor<RTCVideoViewDescriptor>(this.tag);
    if (descriptor && descriptor.props) {
      this.streamURL = descriptor.props.streamURL || '';
      this.mirror = descriptor.props.mirror || false;
      this.objectFit = descriptor.props.objectFit || '';
      this.zOrder = descriptor.props.zOrder || 0;
      Logger.info(`RTCVideoView[${this.tag}] init streamURL=${this.streamURL}, objectFit=${this.objectFit}, zOrder=${this.zOrder}`);
      this.onDimensionsChangeEnabled = descriptor.props.onDimensionsChange || false;
      this.pipOptions = descriptor.props.iosPIP;

      if (this.pipOptions?.enabled) {
        this.registerPiP();
      }
    }

    this.mXComponentController.setDimensionCallback((width: number, height: number): void => {
      this.contentWidth = width;
      this.contentHeight = height;
      this.emitDimensionsChange(width, height);
      if (this.isPiPRegistered) {
        const pipSize = this.getEffectivePiPSize();
        pipManager.updateViewSize(this.tag, pipSize.width, pipSize.height);
      }
    });

    this.ctx.descriptorRegistry.subscribeToDescriptorChanges(this.tag, (newDescriptor) => {
      const desc: RTCVideoViewDescriptor = newDescriptor as RTCVideoViewDescriptor;
      if (desc && desc.props) {
        const newStreamURL = desc.props.streamURL || '';
        const newMirror = desc.props.mirror || false;
        const newObjectFit = desc.props.objectFit || '';
        const newZOrder = desc.props.zOrder || 0;
        const newPipOptions = desc.props.iosPIP;
        this.onDimensionsChangeEnabled = desc.props.onDimensionsChange || false;
        if (this.streamURL !== newStreamURL) {
          Logger.info(`RTCVideoView[${this.tag}] streamURL: ${this.streamURL} -> ${newStreamURL}`);
          if (this.streamURL && this.streamChangeCallback) {
            this.mediaDevices.unsubscribeStreamChange(this.streamURL, this.streamChangeCallback);
          }
          if (newStreamURL) {
            this.streamChangeCallback = () => this.setupVideoTrack();
            this.mediaDevices.subscribeStreamChange(newStreamURL, this.streamChangeCallback);
          }
        }
        if (this.zOrder !== newZOrder) {
          Logger.debug(`RTCVideoView[${this.tag}] zOrder: ${this.zOrder} -> ${newZOrder}`);
        } else {
          Logger.debug(`RTCVideoView[${this.tag}] zOrder unchanged=${newZOrder}`);
        }
        this.zOrder = newZOrder;
        this.streamURL = newStreamURL;
        this.mirror = newMirror;
        this.objectFit = newObjectFit;
        this.pipOptions = newPipOptions;
        if (newPipOptions?.enabled && !this.isPiPRegistered) {
          this.registerPiP();
        } else if (newPipOptions?.enabled && this.isPiPRegistered) {
          const preferredWidth = newPipOptions.preferredSize?.width || this.contentWidth;
          const preferredHeight = newPipOptions.preferredSize?.height || this.contentHeight;
          pipManager.updateViewSize(this.tag, preferredWidth, preferredHeight);
          pipManager.updateViewConfig(this.tag, {
            startAutomatically: newPipOptions.startAutomatically,
            stopAutomatically: newPipOptions.stopAutomatically,
            contentWidth: preferredWidth,
            contentHeight: preferredHeight,
          });
          Logger.debug(`RTCVideoView[${this.tag}] iosPIP update startAutomatically=${newPipOptions.startAutomatically}, stopAutomatically=${newPipOptions.stopAutomatically}`);
        } else if (!newPipOptions?.enabled && this.isPiPRegistered) {
          this.unregisterPiP();
        }
      }
      this.setupVideoTrack();
    });
    if (this.streamURL) {
      this.streamChangeCallback = () => this.setupVideoTrack();
      this.mediaDevices.subscribeStreamChange(this.streamURL, this.streamChangeCallback);
    }
    this.setupVideoTrack();
  }

  private registerPiP(): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const pipSize = this.getEffectivePiPSize();
      pipManager.registerView({
        tag: this.tag,
        controller: this.mXComponentController,
        context: context,
        contentWidth: pipSize.width,
        contentHeight: pipSize.height,
        startAutomatically: this.pipOptions?.startAutomatically,
        stopAutomatically: this.pipOptions?.stopAutomatically,
      });
      this.isPiPRegistered = true;
      Logger.debug(`RTCVideoView[${this.tag}] PiP registered`);
    } catch (error) {
      Logger.error(`RTCVideoView[${this.tag}] Failed to register PiP: ${JSON.stringify(error)}`);
    }
  }

  private unregisterPiP(): void {
    pipManager.unregisterView(this.tag);
    this.isPiPRegistered = false;
    Logger.debug(`RTCVideoView[${this.tag}] PiP unregistered`);
  }

  private setupVideoTrack(): void {
    if (!this.streamURL) {
      if (this.currentTrackId) {
        Logger.debug(`RTCVideoView[${this.tag}] clear videoTrack (no streamURL)`);
        this.currentTrackId = '';
        this.localVideoTrack = undefined;
        this.mXComponentController.setVideoTrack(null);
      }
      return;
    }
    const stream = this.mediaDevices.stream(this.streamURL);
    if (!stream) {
      Logger.info(`RTCVideoView[${this.tag}] setupVideoTrack no stream, streamURL=${this.streamURL}`);
      if (this.currentTrackId) {
        Logger.debug(`RTCVideoView[${this.tag}] clear videoTrack (no stream)`);
        this.currentTrackId = '';
        this.localVideoTrack = undefined;
        this.mXComponentController.setVideoTrack(null);
      }
      return;
    }
    const videoTrack = stream.getVideoTracks()[0];
    if (!videoTrack) {
      Logger.info(`RTCVideoView[${this.tag}] setupVideoTrack no video track, streamURL=${this.streamURL}`);
      if (this.currentTrackId) {
        Logger.debug(`RTCVideoView[${this.tag}] clear videoTrack (track removed)`);
        this.currentTrackId = '';
        this.localVideoTrack = undefined;
        this.mXComponentController.setVideoTrack(null);
      }
      return;
    }
    const isTrackUnavailable: boolean = videoTrack.readyState === 'ended';
    if (isTrackUnavailable) {
      Logger.warn(`RTCVideoView[${this.tag}] setupVideoTrack track ended, streamURL=${this.streamURL}, trackId=${videoTrack.id}`);
      if (this.currentTrackId) {
        Logger.debug(`RTCVideoView[${this.tag}] clear videoTrack (track ended)`);
        this.currentTrackId = '';
        this.localVideoTrack = undefined;
        this.mXComponentController.setVideoTrack(null);
      }
      return;
    }
    if (this.currentTrackId !== videoTrack.id) {
      Logger.info(`RTCVideoView[${this.tag}] setVideoTrack, streamURL=${this.streamURL}, trackId=${videoTrack.id}, readyState=${videoTrack.readyState}`);
      this.currentTrackId = videoTrack.id;
      this.localVideoTrack = videoTrack;
      this.mXComponentController.setVideoTrack(videoTrack);
      if (this.pipOptions?.enabled && !this.isPiPRegistered) {
        this.registerPiP();
      }
    }
    this.mXComponentController.setMirror(this.mirror);
    this.mXComponentController.setScalingMode(convertObjectFitToScalingMode(this.objectFit));
  }

  private emitDimensionsChange(width: number, height: number): void {
    this.ctx.rnInstance.emitComponentEvent(
      this.tag,
      'dimensionsChange',
      { width: width, height: height }
    );
  }

  aboutToDisappear(): void {
    if (this.isPiPRegistered) {
      this.unregisterPiP();
    }
    if (this.streamURL && this.streamChangeCallback) {
      this.mediaDevices.unsubscribeStreamChange(this.streamURL, this.streamChangeCallback);
    }
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Stack() {
        ContentSlot(this.ctx.getContentForTag(this.tag))
        XComponent({
          id: `rtc_video_${this.tag}`,
          type: XComponentType.SURFACE,
          controller: this.mXComponentController
        })
          .onLoad(() => {
            this.InitXComponent();
          })
          .width('100%')
          .height('100%')
      }
      .zIndex(this.zOrder)
      .width('100%')
      .height('100%')
    }
  }
}

function convertObjectFitToScalingMode(objectFit: string): ScalingMode {
  if (objectFit === 'fill') {
    return ScalingMode.Fill;
  }
  if (objectFit === 'contain') {
    return ScalingMode.AspectFit;
  }
  return ScalingMode.AspectFill;
}
