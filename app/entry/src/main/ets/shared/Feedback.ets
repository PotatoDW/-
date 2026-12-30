import { Palette } from './Palette';

@Component
export struct Feedback {
  @Prop loading: boolean = false;
  @Prop errorText: string = '';
  @Prop emptyText: string = '暂无记录';
  retry: () => void = () => {};

  build() {
    Column({ space: 14 }) {
      if (this.loading) {
        LoadingProgress().width(34).height(34).color(Palette.teal)
        Text('正在获取最新数据').fontSize(15).fontColor(Palette.muted)
      } else {
        Text(this.errorText || this.emptyText).fontColor(Palette.ink).fontSize(16).textAlign(TextAlign.Center)
        Button(this.errorText ? '重试' : '刷新').fontSize(15).height(44).width(112)
          .fontColor(Palette.teal).backgroundColor(Palette.soft).onClick(() => this.retry())
      }
    }.padding(28).backgroundColor(Color.White).width('100%').borderRadius(20)
  }
}
