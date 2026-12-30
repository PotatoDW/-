import { hilog } from '@kit.PerformanceAnalysisKit';
import { UIAbility } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';

export default class EntryAbility extends UIAbility {
  onWindowStageCreate(stage: window.WindowStage): void {
    try {
      stage.loadContent('pages/Index', (err) => {
        if (err.code) {
          hilog.error(0x0000, 'DormLink', 'Page load error %{public}d', err.code);
        }
      });
    } catch {
      hilog.error(0x0000, 'DormLink', 'Unable to initialize window');
    }
  }
}
