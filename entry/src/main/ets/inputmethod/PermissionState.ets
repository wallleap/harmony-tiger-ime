import { abilityAccessCtrl, bundleManager, Permissions } from '@kit.AbilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';

export function hasPermissionGranted(permission: Permissions): boolean {
  const manager = abilityAccessCtrl.createAtManager();
  if (deviceInfo.sdkApiVersion >= 20) {
    try {
      return manager.getSelfPermissionStatus(permission) === abilityAccessCtrl.PermissionStatus.GRANTED;
    } catch (_error) {
      // Fall back to the older permission APIs if the system service is unavailable.
    }
  }

  try {
    const info = bundleManager.getBundleInfoForSelfSync(
      bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION |
      bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_REQUESTED_PERMISSION);
    let bundleGranted = false;
    for (let index = 0; index < info.reqPermissionDetails.length; index++) {
      if (info.reqPermissionDetails[index].name === permission) {
        bundleGranted = index < info.permissionGrantStates.length &&
          info.permissionGrantStates[index] === bundleManager.PermissionGrantState.PERMISSION_GRANTED;
        break;
      }
    }
    const tokenGranted = manager.checkAccessTokenSync(
      info.appInfo.accessTokenId,
      permission
    ) === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    return bundleGranted || tokenGranted;
  } catch (_error) {
    return false;
  }
}
