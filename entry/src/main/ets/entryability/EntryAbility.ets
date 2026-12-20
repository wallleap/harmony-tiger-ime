import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { checkImeSetup } from '../inputmethod/ImeSetup';

export default class EntryAbility extends UIAbility {
  onCreate(_want: Want, _launchParam: AbilityConstant.LaunchParam): void {
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.enableImmersiveWindow(windowStage);
    this.loadEntryPage(windowStage);
  }

  private async loadEntryPage(windowStage: window.WindowStage): Promise<void> {
    let page = 'pages/Onboarding';
    try {
      const state = await checkImeSetup(this.context.abilityInfo.bundleName);
      if (state.ready) {
        page = 'pages/Settings';
      }
    } catch (_error) {
      // Fall back to the onboarding guide if the system state cannot be read.
    }
    windowStage.loadContent(page);
  }

  private async enableImmersiveWindow(windowStage: window.WindowStage): Promise<void> {
    try {
      const mainWindow = windowStage.getMainWindowSync();
      await mainWindow.setWindowLayoutFullScreen(true);
      await mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000'
      });
    } catch (_error) {
      // Keep the default non-immersive layout if the window manager rejects the request.
    }
  }
}

