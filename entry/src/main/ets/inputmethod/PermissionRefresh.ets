import { abilityAccessCtrl, Permissions } from '@kit.AbilityKit';
import { Callback, deviceInfo } from '@kit.BasicServicesKit';
import { READ_PASTEBOARD_PERMISSION } from './ClipboardPermission';
import { MICROPHONE_PERMISSION } from './VoicePermission';

export const STORAGE_PERMISSION_REVISION: string = 'appPermissionRevision';

const PERMISSION_STATE_CHANGE_MIN_API: number = 18;
const WATCHED_PERMISSIONS: Array<Permissions> = [
  READ_PASTEBOARD_PERMISSION,
  MICROPHONE_PERMISSION
];

let permissionManager: abilityAccessCtrl.AtManager | undefined = undefined;
let permissionStateCallback:
  Callback<abilityAccessCtrl.PermissionStateChangeInfo> | undefined = undefined;

export function notifyPermissionStateChanged(): void {
  const revision = AppStorage.get<number>(STORAGE_PERMISSION_REVISION) ?? 0;
  AppStorage.setOrCreate(STORAGE_PERMISSION_REVISION, revision + 1);
}

export function startPermissionStateMonitoring(): void {
  if (deviceInfo.sdkApiVersion < PERMISSION_STATE_CHANGE_MIN_API || permissionManager !== undefined) {
    return;
  }
  try {
    const manager = abilityAccessCtrl.createAtManager();
    const callback: Callback<abilityAccessCtrl.PermissionStateChangeInfo> = (
      _info: abilityAccessCtrl.PermissionStateChangeInfo
    ): void => {
      notifyPermissionStateChanged();
    };
    manager.on('selfPermissionStateChange', WATCHED_PERMISSIONS, callback);
    permissionManager = manager;
    permissionStateCallback = callback;
  } catch (_error) {
    permissionManager = undefined;
    permissionStateCallback = undefined;
  }
}

export function stopPermissionStateMonitoring(): void {
  if (permissionManager === undefined) {
    permissionStateCallback = undefined;
    return;
  }
  try {
    permissionManager.off(
      'selfPermissionStateChange',
      WATCHED_PERMISSIONS,
      permissionStateCallback
    );
  } catch (_error) {
    // Ignore listener cleanup failures while the ability is being destroyed.
  }
  permissionManager = undefined;
  permissionStateCallback = undefined;
}
