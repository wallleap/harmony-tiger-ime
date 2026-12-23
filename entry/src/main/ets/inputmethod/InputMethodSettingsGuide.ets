import { common, Want } from '@kit.AbilityKit';
import { InputMethodExtensionContext } from '@kit.IMEKit';
import { deviceInfo, settings } from '@kit.BasicServicesKit';

export function inputMethodSettingPath(): string {
  return deviceInfo.deviceType === '2in1'
    ? '设置 > 键盘 > 输入法 > 寅虎输入法 > 完整体验模式'
    : '设置 > 系统 > 输入法 > 寅虎输入法 > 完整体验模式';
}

export async function openInputMethodSettings(
  context: common.UIAbilityContext | InputMethodExtensionContext): Promise<boolean> {
  const isPcDevice = deviceInfo.deviceType === '2in1';
  if (deviceInfo.sdkApiVersion >= 23 && !isPcDevice) {
    try {
      settings.openInputMethodSettings(context);
      return true;
    } catch (_error) {
      // Fall through to the explicit Settings ability.
    }
  }
  const want: Want = {
    bundleName: 'com.huawei.hmos.settings',
    abilityName: 'com.huawei.hmos.settings.MainAbility',
    uri: isPcDevice ? 'pc_keyboard' : 'set_input'
  };
  try {
    await context.startAbility(want);
    return true;
  } catch (_error) {
    return false;
  }
}
