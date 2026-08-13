import i18next from '../../i18n';

const {t} = i18next;

const bases = [
  {
    name: 'theme',
    type: 'radio',
    title: t('Theme'),
    description: t('Set the app theme to take effect on the next launch'),
    data: [
      {value: 'auto', text: t('Auto')},
      {value: 'light', text: t('Light')},
      {value: 'dark', text: t('Dark')},
    ],
  },
  {
    name: 'render_engine',
    type: 'radio',
    title: t('renderEngineTitle'),
    description: t('renderEngineDesc'),
    data: [
      {value: 'native', text: t('Native')},
      {value: 'web', text: t('Webview')},
    ],
  },
  {
    name: 'use_msal_login',
    type: 'radio',
    title: t('useMsalLoginTitle'),
    description: t('useMsalLoginDesc'),
    data: [
      {value: false, text: t('Disable')},
      {value: true, text: t('Enable')},
    ],
  },
];

export default bases;
