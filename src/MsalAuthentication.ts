import Msal from './xal/msal';
import TokenStore from './xal/tokenstore';
import {debugFactory} from './utils/debug';
import {clearStreamToken} from './store/streamTokenStore';
import {clearWebToken} from './store/webTokenStore';

const log = debugFactory('MsalAuthentication.ts');

export default class MsalAuthentication {
  _msal: Msal;
  _tokenStore: TokenStore;
  _isAuthenticating: boolean = false;
  _authenticationCompleted: any;
  _authenticationFailed: any;

  constructor(authenticationCompleted: any, authenticationFailed: any) {
    this._tokenStore = new TokenStore();
    this._msal = new Msal(this._tokenStore);
    this._authenticationCompleted = authenticationCompleted;
    this._authenticationFailed = authenticationFailed;
  }

  checkAuthentication() {
    return new Promise(resolve => {
      this._tokenStore.load();
      log.info('[checkAuthentication()] Starting token check...');
      const userToken = this._tokenStore.getUserToken();
      if (userToken) {
        this.startSilentFlow();
        resolve(true);
      } else {
        log.info('[checkAuthentication()] No tokens are present.');
        resolve(false);
      }
    });
  }

  startSilentFlow() {
    log.info('[startSilentFlow()] Starting silent flow...');
    this.getTokens();
  }

  getTokens() {
    this.getStreamingToken()
      .then(streamingTokens => {
        this._msal
          .getWebToken()
          .then(webToken => {
            this._authenticationCompleted(streamingTokens, webToken);
          })
          .catch(error => {
            clearStreamToken();
            clearWebToken();
            this._tokenStore.clear();
            this._authenticationFailed(
              '[MSAL getTokens()] Failed to retrieve web token:' +
                error.message,
            );
          });
      })
      .catch(error => {
        clearStreamToken();
        clearWebToken();
        this._tokenStore.clear();
        this._authenticationFailed(
          '[MSAL getTokens()] Failed to retrieve streaming tokens:' +
            error.message,
        );
      });
  }

  async getStreamingToken() {
    const userToken = this._tokenStore.getUserToken();
    if (!userToken) {
      throw new Error('sisuTokenIsMissing');
    }

    const streamingTokens = await this._msal.getStreamingTokens();
    return {
      xHomeToken: streamingTokens.xHomeToken,
      xCloudToken: streamingTokens.xCloudToken,
    };
  }

  getMsalDeviceCode() {
    return this._msal.doDeviceCodeAuth();
  }

  doPollForDeviceCodeAuth(deviceCode: any) {
    this._msal
      .doPollForDeviceCodeAuth(deviceCode)
      .then(() => {
        this.getTokens();
      })
      .catch((error: any) => {
        clearStreamToken();
        clearWebToken();
        this._tokenStore.clear();
        this._authenticationFailed(
          '[MSAL doPollForDeviceCodeAuth()] Failed to retrieve device code token:' +
            error.message,
        );
      });
  }
}
