import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';

export function navigateBackFromMainApp(uiContext: UIContext): void {
  const router = uiContext.getRouter();
  let index = 0;
  try {
    index = router.getState().index;
  } catch (_error) {
    index = 0;
  }
  if (index > 1) {
    router.back();
    return;
  }
  try {
    const abilityContext = uiContext.getHostContext() as common.UIAbilityContext;
    abilityContext.terminateSelf().catch(() => {
      // Keep the current page when the system rejects termination.
    });
  } catch (_error) {
    // Keep the current page if the ability context is unavailable.
  }
}
