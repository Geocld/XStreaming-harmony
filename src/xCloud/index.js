import axios from 'axios';
import {getSettings} from '../store/settingStore';
import {debugFactory} from '../utils/debug';
import {Address6} from 'ip-address';

const log = debugFactory('xCloud/index.js');

export default class XcloudApi {
  constructor(host, gsToken, type, authentication) {
    this.sessionId = '';
    this.host = host;
    this.gsToken = gsToken;
    this.type = type; // home | cloud
    this.authContext =
      typeof authentication === 'function' ? null : authentication ?? null;
    this.authentication = this.authContext;
    this.isStoped = false;
    this.keepAlivePulseInSeconds = 20;
    this.refreshGsTokenPromise = null;
  }

  requireAuthContext() {
    if (!this.authContext) {
      throw new Error('Authentication context is required for this operation');
    }
    return this.authContext;
  }

  getAuthHeaders(config = {}) {
    return {
      ...config,
      headers: {
        ...(config.headers || {}),
        Authorization: 'Bearer ' + this.gsToken,
      },
    };
  }

  isAuthError(error) {
    if (!axios.isAxiosError(error)) {
      return false;
    }
    const status = error.response?.status;
    return status === 401 || status === 403;
  }

  async refreshStreamingToken() {
    if (this.refreshGsTokenPromise) {
      return this.refreshGsTokenPromise;
    }

    this.refreshGsTokenPromise = (async () => {
      const auth = this.requireAuthContext();
      auth._tokenStore.load();

      let streamingTokens;
      const authMethod = auth._tokenStore.getAuthenticationMethod();
      if (authMethod === 'msal' && auth._msal) {
        streamingTokens = await auth._msal.getStreamingTokens();
      } else if (auth._xal) {
        streamingTokens = await auth._xal.getStreamingToken(auth._tokenStore);
      } else if (auth._msal) {
        streamingTokens = await auth._msal.getStreamingTokens();
      } else {
        throw new Error('Authentication provider is missing');
      }

      const nextGsToken =
        this.type === 'cloud'
          ? streamingTokens?.xCloudToken?.data?.gsToken
          : streamingTokens?.xHomeToken?.data?.gsToken;

      if (!nextGsToken) {
        throw new Error(`[refreshStreamingToken] ${this.type} gsToken missing`);
      }

      this.gsToken = nextGsToken;
      log.info('[refreshStreamingToken] streaming token refreshed');
    })().finally(() => {
      this.refreshGsTokenPromise = null;
    });

    return this.refreshGsTokenPromise;
  }

  async requestWithAuthRetry(requestFn) {
    try {
      return await requestFn();
    } catch (error) {
      if (!this.authContext || !this.isAuthError(error)) {
        throw error;
      }

      log.info('[requestWithAuthRetry] auth failed, refreshing gsToken');
      await this.refreshStreamingToken();
      return await requestFn();
    }
  }

  authedGet(url, config = {}) {
    return this.requestWithAuthRetry(() =>
      axios.get(url, this.getAuthHeaders(config)),
    );
  }

  authedPost(url, data, config = {}) {
    return this.requestWithAuthRetry(() =>
      axios.post(url, data, this.getAuthHeaders(config)),
    );
  }

  authedDelete(url, config = {}) {
    return this.requestWithAuthRetry(() =>
      axios.delete(url, this.getAuthHeaders(config)),
    );
  }

  getKeepaliveIntervalMs() {
    const pulse = Number(this.keepAlivePulseInSeconds);
    if (!Number.isFinite(pulse) || pulse <= 0) {
      return 20 * 1000;
    }
    return Math.max(pulse, 5) * 1000;
  }

  startSession(consoleId, resolution) {
    console.log('xstreamingLog [startSession] consoleId:', consoleId);
    this.isStoped = false;
    let osName = 'android';

    if (resolution === 1080) {
      osName = 'windows';
    } else if (resolution === 1081) {
      // 1080p-HQ
      osName = 'tizen';
    } else {
      osName = 'android';
    }
    return new Promise((resolve, reject) => {
      const _settings = getSettings();
      const deviceInfo = JSON.stringify({
        appInfo: {
          env: {
            // clientAppId: 'Microsoft.GamingApp',
            // clientAppType: 'native',
            // clientAppVersion: '2203.1001.4.0',
            // clientSdkVersion: '8.5.2',
            // httpEnvironment: 'prod',
            // sdkInstallId: '',
            clientAppId: 'www.xbox.com',
            clientAppType: 'browser',
            clientAppVersion: '29.9.35',
            clientSdkVersion: '10.6.8',
            httpEnvironment: 'prod',
            sdkInstallId: '',
          },
        },
        dev: {
          hw: {
            make: 'Microsoft',
            model: 'unknown',
            platformType: 'desktop',
            sdktype: 'web',
          },
          os: {
            // name: 'android', // 720P
            // name: 'windows', // 1080P
            // name: 'tizen', // 1080P(HQ) or 1440P
            // For console streaming
            name: osName,
            ver: '22631.2715',
            platform: 'desktop',
          },
          displayInfo: {
            dimensions: {
              widthInPixels: 4096,
              heightInPixels: 2160,
            },
            pixelDensity: {
              dpiX: 1,
              dpiY: 1,
            },
          },
          browser: {
            browserName: 'edge',
            browserVersion: '140.0.3485.66',
          },
        },
      });

      const body = JSON.stringify({
        clientSessionId: '',
        titleId: this.type === 'cloud' ? consoleId : '',
        systemUpdateGroup: '',
        settings: {
          nanoVersion: 'V3;WebrtcTransport.dll',
          enableTextToSpeech: false,
          highContrast: 0,
          locale: _settings.preferred_game_language
            ? _settings.preferred_game_language
            : 'en-US',
          useIceConnection: false,
          timezoneOffsetMinutes: 120,
          sdkType: 'web',
          // For xCloud streaming
          // osName: resolution === 720 ? 'android' : 'windows',
          osName,
        },
        serverId: this.type === 'home' ? consoleId : '',
        fallbackRegionNames: [],
      });

      this.authedPost(`${this.host}/v5/sessions/${this.type}/play`, body, {
        headers: {
          'Content-Type': 'application/json',
          'X-MS-Device-Info': deviceInfo,
        },
      })
        .then(res => {
          if (res.status === 200 || res.status === 202) {
            console.log(
              `xstreamingLog [startSession] ${this.host}/v5/sessions/${this.type}/play res:`,
              res.data,
            );
            const sessionId = res.data.sessionPath.split('/')[3];
            this.sessionId = sessionId;

            this.waitState()
              .then(() => {
                this.authedGet(
                  `${this.host}/v5/sessions/${this.type}/${this.sessionId}/configuration`,
                  {
                    headers: {
                      'Content-Type': 'application/json',
                    },
                  },
                ).then(result => {
                  console.log(
                    'xstreamingLog [startSession] /configuration res:',
                    JSON.stringify(result.data),
                  );
                  const keepAlivePulseInSeconds = Number(
                    result.data?.keepAlivePulseInSeconds,
                  );
                  if (
                    Number.isFinite(keepAlivePulseInSeconds) &&
                    keepAlivePulseInSeconds > 0
                  ) {
                    this.keepAlivePulseInSeconds = keepAlivePulseInSeconds;
                  }
                  resolve(result.data);
                });
              })
              .catch(error => {
                reject(error);
              });
          }
        })
        .catch(e => {
          console.log('xstreamingLog [startSession] error:', e);
          reject(e);
        });
    });
  }

  // Check host streaming status is ready or not
  waitState() {
    return new Promise((resolve, reject) => {
      this.authedGet(
        `${this.host}/v5/sessions/${this.type}/${this.sessionId}/state`,
        {
          headers: {
            'Content-Type': 'application/json',
          },
        },
      )
        .then(res => {
          console.log('xstreamingLog [waitState] res:', res.data);
          const _state = res.data;
          switch (_state.state) {
            // Streaming ready
            case 'Provisioned':
              resolve(_state);
              break;
            // Connecting
            case 'WaitingForResources':
            case 'Provisioning':
              if (this.isStoped) {
                // Canceled
                // reject('Streaming canceled');
                reject('');
              } else {
                setTimeout(() => {
                  // Continue
                  this.waitState()
                    .then(state => {
                      resolve(state);
                    })
                    .catch(error => {
                      reject(error);
                    });
                }, 1000);
              }
              break;
            case 'ReadyToConnect':
              // Do MSAL Auth
              const auth = this.requireAuthContext();
              auth._tokenStore.load();
              const authMethod = auth._tokenStore.getAuthenticationMethod();
              let tokenPromise;
              if (authMethod === 'msal' && auth._msal) {
                tokenPromise = auth._msal.getMsalToken();
              } else if (auth._xal) {
                tokenPromise = auth._xal.getMsalToken(auth._tokenStore);
              } else {
                reject(new Error('Authentication provider is missing'));
                return;
              }

              tokenPromise.then(msalToken => {
                this.sendMSALAuth(msalToken.data.lpt).then(() => {
                  this.waitState()
                    .then(state => {
                      resolve(state);
                    })
                    .catch(error => {
                      reject(error);
                    });
                });
              });
              break;
            case 'Failed':
              reject('Streaming failed: ' + _state.errorDetails.message);
              break;
            default:
              console.log('xstreamingLog unknown state:', _state);
              reject('Streaming failed');
              break;
          }
        })
        .catch(e => {
          console.log('xstreamingLog [waitState] error:', e);
          reject(e);
        });
    });
  }

  // sendSDPOffer
  sendSDPOffer(sdpOffer) {
    console.log('xstreamingLog [sendSDPOffer] sdpOffer:', sdpOffer);
    return new Promise((resolve, reject) => {
      const body = JSON.stringify({
        messageType: 'offer',
        sdp: sdpOffer.sdp,
        configuration: {
          chatConfiguration: {
            bytesPerSample: 2,
            expectedClipDurationMs: 20,
            format: {
              codec: 'opus',
              container: 'webm',
            },
            numChannels: 1,
            sampleFrequencyHz: 24000,
          },
          chat: {
            minVersion: 1,
            maxVersion: 1,
          },
          control: {
            minVersion: 1,
            maxVersion: 3,
          },
          input: {
            minVersion: 1,
            maxVersion: 8,
          },
          message: {
            minVersion: 1,
            maxVersion: 1,
          },
        },
      });
      this.authedPost(
        `${this.host}/v5/sessions/${this.type}/${this.sessionId}/sdp`,
        body,
        {
          headers: {
            Accept: 'application/json',
            'Content-Type': 'application/json',
          },
        },
      ).then(() => {
        // The first post for SDP did not return, so a GET request for SDP response needs to be initiated.
        this.authedGet(
          `${this.host}/v5/sessions/${this.type}/${this.sessionId}/sdp`,
          {
            headers: {
              'Content-Type': 'application/json',
            },
          },
        ).then(res => {
          console.log('xstreamingLog [sendSDPOffer] res.data:', res.data);
          if (res.data && res.data.exchangeResponse) {
            console.log(
              'xstreamingLog [sendSDPOffer] sdp:',
              res.data.exchangeResponse,
            );
            resolve(res.data);
          } else {
            const checkInterval = setInterval(() => {
              if (this.isStoped) {
                clearInterval(checkInterval);
                return;
              }
              console.log('xstreamingLog [sendSDPOffer] retry get sdp');
              this.authedGet(
                `${this.host}/v5/sessions/${this.type}/${this.sessionId}/sdp`,
                {
                  headers: {
                    'Content-Type': 'application/json',
                  },
                },
              )
                .then(res2 => {
                  console.log(
                    'xstreamingLog [sendSDPOffer] 重试sdp result:',
                    res2.data,
                  );
                  if (res2.data && res2.data.exchangeResponse) {
                    resolve(res2.data);
                    clearInterval(checkInterval);
                  }
                })
                .catch(e => {
                  console.log('xstreamingLog [sendSDPOffer] error:', e);
                  reject(e);
                  clearInterval(checkInterval);
                });
            }, 1000);
          }
          // resolve(sdpResponse.exchangeResponse);
        });
      });
    });
  }

  // sendChatSdpOffer
  sendChatSdp(sdpOffer) {
    return new Promise((resolve, reject) => {
      const body = JSON.stringify({
        messageType: 'offer',
        sdp: sdpOffer.sdp,
        configuration: {
          isMediaStreamsChatRenegotiation: true,
        },
      });
      this.authedPost(
        `${this.host}/v5/sessions/${this.type}/${this.sessionId}/sdp`,
        body,
        {
          headers: {
            Accept: 'application/json',
            'Content-Type': 'application/json',
          },
        },
      ).then(() => {
        // The first post for SDP did not return, so a GET request for SDP response needs to be initiated.
        this.authedGet(
          `${this.host}/v5/sessions/${this.type}/${this.sessionId}/sdp`,
          {
            headers: {
              'Content-Type': 'application/json',
            },
          },
        ).then(res => {
          console.log('xstreamingLog [sendSChatSdp] res.data:', res.data);
          if (res.data && res.data.exchangeResponse) {
            resolve(res.data);
          } else {
            const checkInterval = setInterval(() => {
              if (this.isStoped) {
                clearInterval(checkInterval);
                return;
              }
              this.authedGet(
                `${this.host}/v5/sessions/${this.type}/${this.sessionId}/sdp`,
                {
                  headers: {
                    'Content-Type': 'application/json',
                  },
                },
              )
                .then(res2 => {
                  if (res2.data && res2.data.exchangeResponse) {
                    resolve(res2.data);
                    clearInterval(checkInterval);
                  }
                })
                .catch(e => {
                  console.log('xstreamingLog [sendChatSdp] error:', e);
                  reject(e);
                  clearInterval(checkInterval);
                });
            }, 1000);
          }
          // resolve(sdpResponse.exchangeResponse);
        });
      });
    });
  }

  checkIceResponse() {
    return new Promise((resolve, reject) => {
      this.authedGet(
        `${this.host}/v5/sessions/${this.type}/${this.sessionId}/ice`,
        {
          headers: {
            'Content-Type': 'application/json',
          },
        },
      )
        .then(iceResponse => {
          const iceResult = iceResponse.data;
          console.log('xstreamingLog [checkIceResponse] res:', iceResult);

          if (iceResult === '' || iceResult === null) {
            // 没有查到，继续查
            setTimeout(() => {
              // Continue check
              this.checkIceResponse()
                .then(state => {
                  resolve(state);
                })
                .catch(error => {
                  reject(error);
                });
            }, 1000);
          } else {
            const exchangeIce = JSON.parse(iceResult.exchangeResponse);
            const computedCandidates = [];

            // Find Teredo Address and extract remote ip
            for (const candidate in exchangeIce) {
              const candidateAddress =
                exchangeIce[candidate].candidate.split(' ');
              if (
                candidateAddress.length > 4 &&
                candidateAddress[4].substr(0, 4) === '2001'
              ) {
                const address = new Address6(candidateAddress[4]);
                const teredo = address.inspectTeredo();

                computedCandidates.push({
                  candidate:
                    'a=candidate:10 1 UDP 1 ' +
                    teredo.client4 +
                    ' 9002 typ host ',
                  messageType: 'iceCandidate',
                  sdpMLineIndex: '0',
                  sdpMid: '0',
                });
                computedCandidates.push({
                  candidate:
                    'a=candidate:11 1 UDP 1 ' +
                    teredo.client4 +
                    ' ' +
                    teredo.udpPort +
                    ' typ host ',
                  messageType: 'iceCandidate',
                  sdpMLineIndex: '0',
                  sdpMid: '0',
                });
              }

              computedCandidates.push(exchangeIce[candidate]);
            }

            const pattern = new RegExp(
              // eslint-disable-next-line prettier/prettier
              /^(?:a=)?candidate:(?<foundation>\d+) (?<component>\d+) (?<protocol>\w+) (?<priority>\d+) (?<ip>[^\s]+) (?<port>\d+) (?<the_rest>.*)/,
            );

            const lst = [];
            for (let item of computedCandidates) {
              if (item.candidate === 'a=end-of-candidates') {
                continue;
              }

              const pats = pattern.exec(item.candidate);
              if (pats && pats.groups) {
                const groups = pats.groups;
                lst.push(groups);
              }
            }

            // PerferIPV6
            const _settings = getSettings();
            if (_settings.ipv6) {
              lst.sort((a, b) => {
                const firstIp = a.ip;
                const secondIp = b.ip;

                return !firstIp.includes(':') && secondIp.includes(':')
                  ? 1
                  : -1;
              });
            }

            const newCandidates = [];
            let foundation = 1;

            const newCandidate = candidate => {
              return {
                candidate: candidate,
                messageType: 'iceCandidate',
                sdpMLineIndex: '0',
                sdpMid: '0',
              };
            };

            lst.forEach(item => {
              item.foundation = foundation;
              item.priority = foundation === 1 ? 2130706431 : 1;

              newCandidates.push(
                newCandidate(
                  `a=candidate:${item.foundation} 1 UDP ${item.priority} ${item.ip} ${item.port} ${item.the_rest}`,
                ),
              );
              ++foundation;
            });

            newCandidates.push(newCandidate('a=end-of-candidates'));

            resolve(newCandidates);
          }
        })
        .catch(e => {
          console.log('xstreamingLog [checkIceResponse] error:', e);
          reject(e);
        });
    });
  }

  sendICECandidates(iceCandidates) {
    console.log(
      'xstreamingLog [sendICECandidates] iceCandidates:',
      JSON.stringify(iceCandidates),
    );
    return new Promise((resolve, reject) => {
      const postData = {
        messageType: 'iceCandidate',
        candidate: iceCandidates,
      };
      this.authedPost(
        `${this.host}/v5/sessions/${this.type}/${this.sessionId}/ice`,
        JSON.stringify(postData),
        {
          headers: {
            'Content-Type': 'application/json',
          },
        },
      )
        .then(() => {
          // Check ICE result
          this.checkIceResponse()
            .then(candidates => {
              resolve(candidates);
            })
            .catch(error => {
              reject(error);
            });
        })
        .catch(error => {
          console.log('xstreamingLog [sendICECandidates] error:', error);
          reject(error);
        });
    });
  }

  sendMSALAuth(userToken) {
    return new Promise((resolve, reject) => {
      this.authedPost(
        `${this.host}/v5/sessions/${this.type}/${this.sessionId}/connect`,
        {
          userToken,
        },
        {
          headers: {
            'Content-Type': 'application/json',
          },
        },
      )
        .then(res => {
          resolve();
        })
        .catch(error => {
          reject(error);
        });
    });
  }

  sendKeepalive() {
    return new Promise((resolve, reject) => {
      this.authedPost(
        `${this.host}/v5/sessions/${this.type}/${this.sessionId}/keepalive`,
        {},
        {
          headers: {
            'Content-Type': 'application/json',
          },
        },
      )
        .then(res => {
          resolve(res.data);
        })
        .catch(e => {
          reject('[sendKeepalive] error:', e);
        });
    });
  }

  stopStream() {
    return new Promise((resolve, reject) => {
      this.isStoped = true;
      if (!this.sessionId) {
        resolve();
        return;
      }
      this.authedDelete(
        `${this.host}/v5/sessions/${this.type}/${this.sessionId}`,
        {
          headers: {
            'Content-Type': 'application/json',
          },
        },
      )
        .then(res => {
          console.log('xstreamingLog Stream stop:', res);
          resolve(res.data);
        })
        .catch(e => {
          reject(e);
        });
    });
  }

  getActiveSessions() {
    return new Promise((resolve, reject) => {
      this.authedGet(`${this.host}/v5/sessions/${this.type}/active`, {
        headers: {
          'Content-Type': 'application/json',
        },
      })
        .then(res => {
          resolve(res.data);
        })
        .catch(e => {
          console.log('xstreamingLog getActiveSessions error: ', e);
          resolve([]);
        });
    });
  }

  getOfficialTitles() {
    return new Promise(resolve => {
      let officialTitles = [];
      axios
        .get('https://cdn.jsdelivr.net/gh/Geocld/xstreaming@main/titles.json', {
          timeout: 30 * 1000,
        })
        .then(res => {
          if (res.status === 200) {
            officialTitles = res.data.Products;
            // console.log('officialTitles:', officialTitles);
          }
          resolve(officialTitles);
        })
        .catch(e => {
          resolve([]);
        });
    });
  }

  getGamePassProducts(titles) {
    return new Promise((resolve, reject) => {
      const productIdQueue = [];
      const v2TitleMap = {};
      if (!Array.isArray(titles)) {
        console.log(
          'xstreamingLog [getGamePassProducts] error titles is not a array:',
          titles,
        );
        resolve([]);
      }
      titles.forEach(title => {
        if (title.details && title.details.productId) {
          productIdQueue.push(title.details.productId);
          v2TitleMap[title.details.productId] = title;
        }
      });

      // Get officialTitles
      this.getOfficialTitles().then(officialTitles => {
        // Fix: v2/titles API can not get full games
        this.getCatalogGames(productIdQueue, v2TitleMap).then(titles1 => {
          this.getCatalogGames(officialTitles, v2TitleMap).then(titles2 => {
            let mergedTitles = [...titles1, ...titles2];
            mergedTitles.sort((a, b) =>
              a.ProductTitle.localeCompare(b.ProductTitle),
            );
            mergedTitles = mergedTitles.reduce((acc, current) => {
              const exists = acc.find(
                item => item.ProductTitle === current.ProductTitle,
              );
              if (!exists) {
                acc.push(current);
              }
              return acc;
            }, []);
            resolve(mergedTitles);
          });
        });
      });
    });
  }

  getCatalogGames(prods = [], v2TitleMap = {}) {
    const _settings = getSettings();
    const lang =
      _settings.preferred_game_language.indexOf('zh') > -1 ? 'zh-TW' : 'en-US';
    return new Promise(resolve => {
      axios
        .post(
          `https://catalog.gamepass.com/v3/products?market=US&language=${lang}&hydration=RemoteLowJade0`,
          {
            Products: [...prods],
          },
          {
            headers: {
              Accept: 'application/json',
              'Content-Type': 'application/json',
              'ms-cv': 0,
              'calling-app-name': 'Xbox Cloud Gaming Web',
              'calling-app-version': '24.17.63',
            },
          },
        )
        .then(res => {
          console.log(
            'xstreamingLog POST catalog.gamepass.com/v3/products success',
          );
          if (res.data && res.data.Products) {
            const products = res.data.Products;
            let mergedTitles = [];
            for (const key in products) {
              if (v2TitleMap[key]) {
                mergedTitles.push({
                  productId: key,
                  ...products[key],
                  ...v2TitleMap[key],
                });
              } else {
                mergedTitles.push({
                  productId: key,
                  ...products[key],
                });
              }
            }
            mergedTitles.sort((a, b) =>
              a.ProductTitle.localeCompare(b.ProductTitle),
            );
            mergedTitles = mergedTitles.filter(item => {
              return item.titleId || item.XCloudTitleId;
            });
            resolve(mergedTitles);
          } else {
            resolve([]);
          }
        })
        .catch(e => {
          console.log('xstreamingLog getGamePassProducts error:', e);
          // reject(e);
          resolve([]);
        });
    });
  }

  // Get all games of XGPU
  getTitles() {
    return new Promise((resolve, reject) => {
      axios
        .get(`${this.host}/v2/titles`, {
          headers: {
            'Content-Type': 'application/json',
            Authorization: 'Bearer ' + this.gsToken,
          },
        })
        .then(res => {
          resolve(res.data);
        })
        .catch(e => {
          console.log('getTitles error: ', e);
          resolve([]);
        });
    });
  }

  // Get recently add games of XGPU
  getNewTitles() {
    return new Promise((resolve, reject) => {
      axios
        .get(
          'https://catalog.gamepass.com/sigls/v2?id=f13cf6b4-57e6-4459-89df-6aec18cf0538&market=US&language=en-US',
        )
        .then(res => {
          resolve(res.data);
        })
        .catch(e => {
          resolve([]);
        });
    });
  }

  // Get recently play games of user
  getRecentTitles() {
    return new Promise((resolve, reject) => {
      axios
        .get(`${this.host}/v2/titles/mru?mr=25`, {
          headers: {
            'Content-Type': 'application/json',
            Authorization: 'Bearer ' + this.gsToken,
          },
        })
        .then(res => {
          // console.log('getRecentTitles res:', res.data);
          resolve(res.data);
        })
        .catch(e => {
          resolve([]);
        });
    });
  }

  // Get alternate ids
  getAlternateIds(id) {
    return new Promise(resolve => {
      axios
        .post(
          `${this.host}/v2/titles`,
          {
            alternateIdType: 'productId',
            alternateIds: [id],
          },
          {
            headers: {
              'Content-Type': 'application/json',
              Authorization: 'Bearer ' + this.gsToken,
            },
          },
        )
        .then(res => {
          console.log('res.data:', res.data);
          resolve(res.data || []);
        })
        .catch(e => {
          resolve([]);
        });
    });
  }

  getConsoles() {
    return new Promise((resolve, reject) => {
      const deviceInfo = JSON.stringify({
        appInfo: {
          env: {
            // clientAppId: 'Microsoft.GamingApp',
            // clientAppType: 'native',
            // clientAppVersion: '2203.1001.4.0',
            // clientSdkVersion: '8.5.2',
            // httpEnvironment: 'prod',
            // sdkInstallId: '',
            clientAppId: 'www.xbox.com',
            clientAppType: 'browser',
            clientAppVersion: '26.1.97',
            clientSdkVersion: '10.3.7',
            httpEnvironment: 'prod',
            sdkInstallId: '',
          },
        },
        dev: {
          hw: {
            make: 'Microsoft',
            // 'model': 'Surface Pro',
            model: 'unknown',
            // 'sdktype': 'native',
            sdktype: 'web',
          },
          os: {
            name: 'windows',
            ver: '22631.2715',
            platform: 'desktop',
          },
          displayInfo: {
            dimensions: {
              widthInPixels: 1920,
              heightInPixels: 1080,
            },
            pixelDensity: {
              dpiX: 1,
              dpiY: 1,
            },
          },
          browser: {
            browserName: 'chrome',
            browserVersion: '130.0',
          },
        },
      });
      axios
        .get(`${this.host}/v6/servers/home?mr=50`, {
          headers: {
            'Content-Type': 'application/json',
            'X-MS-Device-Info': deviceInfo,
            Authorization: 'Bearer ' + this.gsToken,
          },
        })
        .then(res => {
          console.log('getConsoles res:', res.data);
          if (res.data && res.data.results) {
            resolve(res.data.results);
          } else {
            resolve([]);
          }
        })
        .catch(e => {
          console.log('xcloudapi getConsoles err:', e);
          resolve([]);
        });
    });
  }
}
