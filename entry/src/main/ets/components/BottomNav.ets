import { curves } from '@kit.ArkUI';
import { Theme, winWidth } from '../utils/Theme';
import { DEFAULT_ACCENT } from '../utils/CoverColor';

/** 底部导航的五个入口 */
export type NavTab = 'home' | 'songs' | 'playlists' | 'starred' | 'settings';

/** 导航条高度（外部算底部留白时会用到） */
export const NAV_H: number = 58;

const ICON: number = 22;
const PILL: number = 40;
/** 收起态圆钮直径 */
const DISC: number = 46;
/** 开始播放后多久自动收起 */
const COLLAPSE_AFTER_PLAY: number = 4000;
/** 用户操作过导航后无操作，多久自动收起 */
const COLLAPSE_AFTER_IDLE: number = 7000;

interface NavItem {
  key: string;
  icon: Resource;
  iconD: Resource;
  iconW: Resource;
}

/**
 * 悬浮底部导航，双形态（与迷你播放栏同一套交互）：
 *  - 展开态：毛玻璃胶囊，五个图标等分，选中项套品牌色实心圆；
 *  - 收起态：右下角一枚品牌色小圆钮，只显示当前选中图标，点击展开。
 * 开始播放后自动收起，操作过后 7 秒无动作再收起；暂停时恢复展开。
 */
@Component
export struct BottomNav {
  @StorageProp('isDark') private isDark: boolean = true;
  /** 封面主色：导航选中态跟着当前歌曲走，没有封面时回落品牌色 */
  @StorageProp('coverAccent') private coverAccent: string = DEFAULT_ACCENT;
  /** 智感握姿：'left' 时收起态圆钮靠左，'right' 靠右 */
  @StorageProp('gripHand') private gripHand: string = 'right';
  @StorageLink('playerPlaying') @Watch('onPlayingChanged') private playing: boolean = false;
  @StorageProp('winWidth') private winW: number = 0;
  @Prop cur: string;
  // 必须 public：private 成员无法从组件构造函数初始化
  onSelect: (t: string) => void = () => {};

  @State private collapsed: boolean = false;
  private timerId: number = -1;

  aboutToDisappear(): void {
    this.clearTimer();
  }

  private clearTimer(): void {
    if (this.timerId !== -1) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
  }

  private armCollapse(ms: number): void {
    this.clearTimer();
    this.timerId = setTimeout(() => {
      this.timerId = -1;
      this.collapsed = true;
    }, ms);
  }

  /** 播放态变化：开播计时收起，暂停立即展开 */
  private onPlayingChanged(): void {
    if (this.playing) {
      this.armCollapse(COLLAPSE_AFTER_PLAY);
    } else {
      this.clearTimer();
      this.collapsed = false;
    }
  }

  /** 点了某个 tab：算一次用户操作，重置收起计时 */
  private onUserAction(): void {
    if (this.playing) {
      this.armCollapse(COLLAPSE_AFTER_IDLE);
    } else {
      this.clearTimer();
    }
  }

  private expand(): void {
    this.collapsed = false;
    if (this.playing) {
      this.armCollapse(COLLAPSE_AFTER_IDLE);
    }
  }

  private collapse(): void {
    this.clearTimer();
    this.collapsed = true;
  }

  private items(): NavItem[] {
    const list: NavItem[] = [
      {
        key: 'home',
        icon: $r('app.media.ic_home'), iconD: $r('app.media.ic_home_d'),
        iconW: $r('app.media.ic_home_w')
      },
      {
        key: 'songs',
        icon: $r('app.media.ic_note'), iconD: $r('app.media.ic_note_d'),
        iconW: $r('app.media.ic_note_w')
      },
      {
        key: 'playlists',
        icon: $r('app.media.ic_list'), iconD: $r('app.media.ic_list_d'),
        iconW: $r('app.media.ic_list_w')
      },
      {
        key: 'starred',
        icon: $r('app.media.ic_heart'), iconD: $r('app.media.ic_heart_d'),
        iconW: $r('app.media.ic_heart_w')
      },
      {
        key: 'settings',
        icon: $r('app.media.ic_settings'), iconD: $r('app.media.ic_settings_d'),
        iconW: $r('app.media.ic_settings_w')
      }
    ];
    return list;
  }

  /** 选中态强调色：优先封面主色，空值时退回品牌红 */
  private navAccent(): string {
    return this.coverAccent.length > 0 ? this.coverAccent : Theme.accent(this.isDark);
  }

  private iconOf(it: NavItem, active: boolean): Resource {
    if (active) {
      return it.iconW;
    }
    return this.isDark ? it.icon : it.iconD;
  }

  /** 当前选中项（收起态圆钮里显示它的白色图标） */
  private selectedIcon(): Resource {
    const cur: NavItem | undefined = this.items().find((it: NavItem) => it.key === this.cur);
    if (cur === undefined) {
      return this.items()[0].iconW;
    }
    return cur.iconW;
  }

  /** 展开态导航条的宽度（vp）：按窗口算死，理由同 MiniPlayer.pillW() */
  private barW(): number {
    const w: number = this.winW > 0 ? this.winW : winWidth();
    return w - 32;
  }

  build() {
    // 外层只负责左右留边：width 100% 再叠 margin 会向右溢出屏幕
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        if (this.collapsed) {
          // 收起态：品牌色圆钮 + 当前选中图标
          Column()
            .width(DISC).height(DISC)
            .borderRadius(DISC / 2)
            .backgroundColor(this.navAccent())

          Image(this.selectedIcon())
            .width(20).height(20)
        } else {
          Row() {
            ForEach(this.items(), (it: NavItem) => {
              Stack({ alignContent: Alignment.Center }) {
                // 选中态底圆：固定尺寸，只切 scale + opacity（都是合成层属性，不触发布局）。
                //
                // 关键：动画必须短。之前用 springMotion(0.2, 0.7)，回弹本身要 ~200ms——
                // 内容早已换完，用户却盯着底部圆点还在慢慢挪，这就是「导航栏切换慢」的真凶。
                // 改成 70ms 固定缓动：2 帧到位，跟内容几乎同时落定；保留一点 scale 缩放，
                // 不至于像硬开关那样生硬，但绝不再拖 200ms。
                Column()
                  .width(PILL).height(PILL)
                  .borderRadius(PILL / 2)
                  .backgroundColor(this.navAccent())
                  .opacity(this.cur === it.key ? 1 : 0)
                  .scale({
                    x: this.cur === it.key ? 1 : 0.4,
                    y: this.cur === it.key ? 1 : 0.4
                  })
                  .animation({ duration: 70, curve: Curve.FastOutSlowIn })

                Image(this.iconOf(it, this.cur === it.key))
                  .width(ICON).height(ICON)
                  .opacity(this.cur === it.key ? 1 : 0.55)
                  .animation({ duration: 70, curve: Curve.FastOutSlowIn })
              }
              .layoutWeight(1)
              .height(NAV_H)
              .onClick(() => {
                if (this.cur !== it.key) {
                  this.onSelect(it.key);
                }
                this.onUserAction();
              })
            }, (it: NavItem) => it.key)
          }
          .width(this.barW())
          .height(NAV_H)
          .padding({ left: 4, right: 4 })
        }
      }
      .width(this.collapsed ? DISC : this.barW())
      .height(this.collapsed ? DISC : NAV_H)
      .borderRadius(this.collapsed ? DISC / 2 : NAV_H / 2)
      .clip(true)
      // 强磨砂玻璃：半透明底色 + 容器级 backdropBlur（和 mini 条同款安全做法）。
      // 底色压到 ~30%（原来是 55%）+ 模糊降到 14/13（原来是 30/26），
      // 让下方内容的颜色真正透上来、磨砂但不糊——对齐视频里那种通透质感。
      // backdropBlur 必须挂在胶囊容器自身，不能挂子层，否则采样不到页面会重影。
      .backgroundColor(this.collapsed
        ? this.navAccent()
        : (this.isDark ? '#4D232330' : '#52FFFFFF'))
      .backdropBlur(this.collapsed ? 0 : (this.isDark ? 14 : 13))
      .border({
        width: this.collapsed ? 0 : 0.8,
        // 更亮的高光细边，强化玻璃"片"的立体感
        color: this.collapsed ? '#00000000' : (this.isDark ? '#33FFFFFF' : '#FFFFFF')
      })
      .shadow({
        radius: 16,
        color: this.isDark ? '#66000000' : '#1A000000',
        offsetY: 4
      })
      // 展开/收起的形变也交给 spring：
      // 这个动画同时改 width、height、borderRadius 三个几何量，
      // 固定缓动下三者是同一节奏线性插值，形状看着像被「压扁」；
      // 弹簧的减速曲线让半径和尺寸同步收，视觉上更像真的缩成一个圆。
      .animation({ curve: curves.springMotion(0.38, 0.86) })
      .onClick(() => {
        if (this.collapsed) {
          this.expand();
        }
      })
      .gesture(
        LongPressGesture({ repeat: false, duration: 420 })
          .onAction(() => {
            this.collapse();
          })
      )
    }
    .width(this.barW() + 32)
    .padding({ left: 16, right: 16 })
    // 智感握姿：左手握持时收起的圆钮移到左下角，右手时右下角
    .justifyContent(this.gripHand === 'left' ? FlexAlign.Start : FlexAlign.End)
  }
}
