import { InputMethodExtensionAbility } from '@kit.IMEKit';
import type Want from '@ohos.app.ability.Want';
import { ImeController } from './ImeController';

export default class InputMethodService extends InputMethodExtensionAbility {
  private controller: ImeController | null = null;

  onCreate(_want: Want): void {
    this.controller = new ImeController(this.context);
    this.controller.onCreate();
  }

  onDestroy(): void {
    if (this.controller !== null) {
      this.controller.onDestroy();
      this.controller = null;
    }
  }
}

