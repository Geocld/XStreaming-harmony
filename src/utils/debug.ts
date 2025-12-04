import {logger, consoleTransport} from 'react-native-logs';

export const debugFactory = (namespace: string) => {
  const config = {
    transport: consoleTransport,
    transportOptions: {
      colors: {
        debug: 'blueBright',
        info: 'greenBright',
        warn: 'yellowBright',
        error: 'redBright',
      },
    },
    enabledExtensions: [namespace],
  };
  const rootLog = logger.createLogger(config);
  const originalLog = rootLog.extend(namespace);
  const prefix = 'XStreaming';

  return {
    debug: (message: any, ...args: any[]) =>
      originalLog.debug(`${prefix}${message}`, ...args),
    info: (message: any, ...args: any[]) =>
      originalLog.info(`${prefix}${message}`, ...args),
    warn: (message: any, ...args: any[]) =>
      originalLog.warn(`${prefix}${message}`, ...args),
    error: (message: any, ...args: any[]) =>
      originalLog.error(`${prefix}${message}`, ...args),
    log: (message: any, ...args: any[]) =>
      originalLog.log(`${prefix}${message}`, ...args),
  };
  // return log;
};
