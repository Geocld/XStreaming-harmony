import axios from 'axios';
import UserToken from '../tokens/usertoken';
import MsalToken from '../tokens/msaltoken';
import XstsToken from '../tokens/xststoken';
import StreamingToken from '../tokens/streamingtoken';
import {getSettings} from '../store/settingStore';

class TokenRefreshError extends Error {
  constructor(message, error) {
    super(message);
    this.name = 'TokenRefreshError';
    this.error = error;
  }
}

export default class Msal {
  constructor(tokenStore) {
    this._tokenStore = tokenStore;
    this._clientId = '1f907974-e22b-4810-a9de-d9647380c97e';
    this._xstsToken = undefined;
    this._gssvToken = undefined;
  }

  getForceIp() {
    const settings = getSettings();
    return settings.force_region_ip.trim();
  }

  getFormHeaders() {
    const forceIp = this.getForceIp();
    const headers = {
      'Content-Type': 'application/x-www-form-urlencoded',
    };
    if (forceIp.length > 0) {
      headers['X-Forwarded-For'] = forceIp;
    }
    return headers;
  }

  doDeviceCodeAuth() {
    const data = new URLSearchParams();
    data.append('client_id', this._clientId);
    data.append('scope', 'xboxlive.signin openid profile offline_access');

    return axios
      .post(
        'https://login.microsoftonline.com/consumers/oauth2/v2.0/devicecode',
        data.toString(),
        {
          headers: this.getFormHeaders(),
        },
      )
      .then(response => response.data)
      .catch(error => {
        throw new Error(`Error during device code auth: ${error.message}`);
      });
  }

  async doPollForDeviceCodeAuth(
    deviceCode,
    timeout = 900000,
    startTime = Date.now(),
  ) {
    const data = new URLSearchParams();
    data.append('grant_type', 'urn:ietf:params:oauth:grant-type:device_code');
    data.append('client_id', this._clientId);
    data.append('device_code', deviceCode);

    try {
      const response = await axios.post(
        'https://login.microsoftonline.com/consumers/oauth2/v2.0/token',
        data.toString(),
        {
          headers: this.getFormHeaders(),
        },
      );

      const userToken = new UserToken(response.data);
      this._tokenStore.clear();
      this._tokenStore.setUserToken(userToken);
      this._tokenStore.save();

      return response.data;
    } catch (error) {
      if (Date.now() - startTime >= timeout) {
        throw new Error('doPollForDeviceCodeAuth timeout');
      }

      await new Promise(resolve => setTimeout(resolve, 1000));
      return this.doPollForDeviceCodeAuth(deviceCode, timeout, startTime);
    }
  }

  async getMsalToken() {
    await this.getOrRefreshUserToken();

    const refreshToken = this._tokenStore.getUserToken()?.data.refresh_token;
    if (!refreshToken) {
      throw new Error('No refresh token found. Please authenticate first.');
    }

    const data = new URLSearchParams();
    data.append('client_id', this._clientId);
    data.append(
      'scope',
      'service::http://Passport.NET/purpose::PURPOSE_XBOX_CLOUD_CONSOLE_TRANSFER_TOKEN',
    );
    data.append('grant_type', 'refresh_token');
    data.append('refresh_token', refreshToken);

    const response = await axios.post(
      'https://login.live.com/oauth20_token.srf',
      data.toString(),
      {
        headers: this.getFormHeaders(),
      },
    );

    return new MsalToken({
      lpt: response.data.access_token,
      refresh_token: response.data.refresh_token,
      user_id: response.data.user_id,
    });
  }

  async doXstsAuthorization(userToken, relyingParty) {
    const payload = {
      Properties: {
        SandboxId: 'RETAIL',
        UserTokens: [userToken],
      },
      RelyingParty: relyingParty,
      TokenType: 'JWT',
    };

    const headers = {
      'x-xbl-contract-version': '1',
      'Cache-Control': 'no-cache',
      'Content-Type': 'application/json',
      Origin: 'https://www.xbox.com',
      Referer: 'https://www.xbox.com/',
      Accept: '*/*',
      'ms-cv': '0',
      'User-Agent':
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    };

    const forceIp = this.getForceIp();
    if (forceIp.length > 0) {
      headers['X-Forwarded-For'] = forceIp;
    }

    const response = await axios.post(
      'https://xsts.auth.xboxlive.com/xsts/authorize',
      payload,
      {headers},
    );
    return new XstsToken(response.data);
  }

  async refreshUserToken() {
    const refreshToken = this._tokenStore.getUserToken()?.data.refresh_token;
    if (!refreshToken) {
      throw new Error('No refresh token found. Please authenticate first.');
    }

    const payload = {
      client_id: this._clientId,
      grant_type: 'refresh_token',
      refresh_token: refreshToken,
      scope: 'xboxlive.signin openid profile offline_access',
    };

    try {
      const response = await axios.post(
        'https://login.microsoftonline.com/consumers/oauth2/v2.0/token',
        new URLSearchParams(payload).toString(),
        {
          headers: {
            ...this.getFormHeaders(),
            'Cache-Control': 'no-store, must-revalidate, no-cache',
          },
        },
      );

      const userToken = new UserToken(response.data);
      this._tokenStore.setUserToken(userToken);
      this._tokenStore.save();

      return userToken;
    } catch (error) {
      if (error.response?.status === 400) {
        throw new TokenRefreshError('Failed to refresh tokens', error);
      }
      throw error;
    }
  }

  async getOrRefreshUserToken() {
    const userToken = this._tokenStore.getUserToken();
    if (userToken === undefined || userToken.getSecondsValid() <= 60) {
      return (await this.refreshUserToken()).data.access_token ?? '';
    }

    return userToken.data.access_token ?? '';
  }

  async doXstsAuthentication() {
    const userToken = await this.getOrRefreshUserToken();
    if (!userToken) {
      throw new Error('No user token found. Please authenticate first.');
    }

    const payload = {
      Properties: {
        AuthMethod: 'RPS',
        RpsTicket: 'd=' + userToken,
        SiteName: 'user.auth.xboxlive.com',
      },
      RelyingParty: 'http://auth.xboxlive.com',
      TokenType: 'JWT',
    };

    const headers = {
      'x-xbl-contract-version': '1',
      'Cache-Control': 'no-cache',
      'Content-Type': 'application/json',
      Origin: 'https://www.xbox.com',
      Referer: 'https://www.xbox.com/',
    };

    const forceIp = this.getForceIp();
    if (forceIp.length > 0) {
      headers['X-Forwarded-For'] = forceIp;
    }

    const response = await axios.post(
      'https://user.auth.xboxlive.com/user/authenticate',
      payload,
      {headers},
    );

    this._xstsToken = new XstsToken(response.data);
    return this._xstsToken;
  }

  async getWebToken() {
    if (
      this._xstsToken === undefined ||
      this._xstsToken.getSecondsValid() <= 60
    ) {
      await this.doXstsAuthentication();
    }

    const userToken = this._xstsToken?.data.Token;
    if (userToken === undefined) {
      throw new Error('No user token found. Please authenticate first.');
    }

    return this.doXstsAuthorization(userToken, 'http://xboxlive.com');
  }

  async getGssvToken() {
    if (
      this._xstsToken === undefined ||
      this._xstsToken.getSecondsValid() <= 60
    ) {
      await this.doXstsAuthentication();
    }

    const userToken = this._xstsToken?.data.Token;
    if (userToken === undefined) {
      throw new Error('No user token found. Please authenticate first.');
    }

    if (
      this._gssvToken === undefined ||
      this._gssvToken.getSecondsValid() <= 60
    ) {
      this._gssvToken = await this.doXstsAuthorization(
        userToken,
        'http://gssv.xboxlive.com/',
      );
    }

    if (!this._gssvToken) {
      throw new Error('No gssv token found. Please authenticate first.');
    }

    return this._gssvToken;
  }

  async getStreamingTokens() {
    const gssvToken = await this.getGssvToken();
    if (gssvToken === undefined) {
      throw new Error('No gssv token found. Please authenticate first.');
    }

    const xHomeToken = await this.getStreamToken(gssvToken.data.Token, 'xhome');

    let xCloudToken;
    try {
      xCloudToken = await this.getStreamToken(gssvToken.data.Token, 'xgpuweb');
    } catch (error) {
      try {
        xCloudToken = await this.getStreamToken(
          gssvToken.data.Token,
          'xgpuwebf2p',
        );
      } catch (err) {
        console.log(
          'Failed to get xcloud streaming token, probably a non-supported country. Error:',
          err,
        );
      }
    }

    return {xHomeToken, xCloudToken};
  }

  async getStreamToken(userToken, offering) {
    const payload = {
      token: userToken,
      offeringId: offering,
    };

    const headers = {
      'Content-Type': 'application/json',
      'Cache-Control': 'no-store, must-revalidate, no-cache',
      'x-gssv-client': 'XboxComBrowser',
    };

    const forceIp = this.getForceIp();
    if (forceIp.length > 0) {
      headers['X-Forwarded-For'] = forceIp;
    }

    const response = await axios.post(
      `https://${offering}.gssv-play-prod.xboxlive.com/v2/login/user`,
      payload,
      {headers},
    );

    return new StreamingToken(response.data);
  }
}
