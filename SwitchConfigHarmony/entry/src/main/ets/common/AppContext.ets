import { common } from '@kit.AbilityKit';

let appContext: common.UIAbilityContext | null = null;

export function setAppContext(context: common.UIAbilityContext): void {
  appContext = context;
}

export function getAppContext(): common.UIAbilityContext {
  if (appContext === null) {
    throw new Error('App context is not ready');
  }
  return appContext;
}
