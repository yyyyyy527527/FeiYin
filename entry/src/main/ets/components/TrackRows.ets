import { curves } from '@kit.ArkUI';
import { Track, Album } from '../model/Models';
import { APP_FONT } from '../utils/Fonts';
import { Theme, Fmt } from '../utils/Theme';

/**
 * 收藏红心（带动效）。
 *
 * 收藏瞬间：图标先瞬时缩到 0.55，再用过冲弹簧弹回 1（pop 手感），
 * 同时一圈红色涟漪从心形向外扩散淡出；取消收藏只做轻微回缩。
 * 列表行与播放页共用，保证两处手感一致。
 *
 * 涟漪/pop 都用 animateTo 显式驱动而不是 .animation 隐式动画：
 * pop 需要「先瞬时缩小、再弹簧弹回」两段节奏，隐式动画做不到。
 */
@Component
export struct FavHeart {
  @StorageProp('isDark') private isDark: boolean = true;
  /** 收藏态：@Watch 捕获变化驱动动画 */
  @Prop @Watch('onLikedChange') liked: boolean = false;
  /** 图标边长（vp）；命中区固定为边长的 2 倍，缝隙也好点 */
  @Prop iconSize: number = 20;
  /** true=用主题双色图标（列表），false=单色图标 + fillColor（播放页） */
  @Prop themeIcons: boolean = true;
  /** themeIcons=false 时的着色：收藏/未收藏 */
  @Prop fillLiked: string = '#E8606E';
  @Prop fillUnliked: string = '#CBD7E7';
  onToggle: () => void = () => {};

  @State private popScale: number = 1;
  @State private ripScale: number = 0.4;
  @State private ripOpacity: number = 0;
  private popTimer: number = -1;
  private ripTimer: number = -1;

  aboutToDisappear(): void {
    if (this.popTimer !== -1) {
      clearTimeout(this.popTimer);
      this.popTimer = -1;
    }
    if (this.ripTimer !== -1) {
      clearTimeout(this.ripTimer);
      this.ripTimer = -1;
    }
  }

  private onLikedChange(): void {
    // 动画中途快速连点：先作废上一轮的延时回调，避免两次动画叠在一起
    if (this.popTimer !== -1) {
      clearTimeout(this.popTimer);
      this.popTimer = -1;
    }
    if (this.ripTimer !== -1) {
      clearTimeout(this.ripTimer);
      this.ripTimer = -1;
    }
    if (this.liked) {
      // 第一段：瞬时缩小（不进 animateTo，下一帧直接落位）
      this.popScale = 0.55;
      // 第二段：过冲弹簧弹回，多余动能让它先冲过 1 再回落，就是「pop」
      this.popTimer = setTimeout(() => {
        this.popTimer = -1;
        this.getUIContext().animateTo({
          duration: 420,
          curve: curves.springMotion(0.30, 1.45)
        }, () => {
          this.popScale = 1;
        });
      }, 16);
      // 涟漪：瞬时出现在 0.4 倍，再 0.6s 扩散到 1.9 倍同时淡出
      this.ripScale = 0.4;
      this.ripOpacity = 0.75;
      this.ripTimer = setTimeout(() => {
        this.ripTimer = -1;
        this.getUIContext().animateTo({
          duration: 600,
          curve: Curve.EaseOut
        }, () => {
          this.ripScale = 1.9;
          this.ripOpacity = 0;
        });
      }, 16);
    } else {
      // 取消收藏：轻微回缩一下就回位，不抢戏
      this.getUIContext().animateTo({ duration: 140, curve: Curve.Friction }, () => {
        this.popScale = 0.88;
      });
      this.popTimer = setTimeout(() => {
        this.popTimer = -1;
        this.getUIContext().animateTo({ duration: 160, curve: Curve.Friction }, () => {
          this.popScale = 1;
        });
      }, 140);
    }
  }

  build() {
    Stack() {
      // 涟漪圈：只做视觉，不参与命中
      Column()
        .width(this.iconSize * 2.2)
        .height(this.iconSize * 2.2)
        .borderRadius(999)
        .border({ width: 1.6, color: '#E8606E' })
        .scale({ x: this.ripScale, y: this.ripScale })
        .opacity(this.ripOpacity)
        .hitTestBehavior(HitTestMode.None)

      if (this.themeIcons) {
        // 主题双色图标自带颜色，不能套 fillColor（会盖掉资源本身的配色）
        Image(this.liked
          ? (this.isDark ? $r('app.media.ic_heart_f') : $r('app.media.ic_heart_f_d'))
          : (this.isDark ? $r('app.media.ic_heart') : $r('app.media.ic_heart_d')))
          .width(this.iconSize).height(this.iconSize)
          .scale({ x: this.popScale, y: this.popScale })
      } else {
        // 单色模板图标：播放页用，颜色由调用方指定
        Image(this.liked ? $r('app.media.ic_heart_f') : $r('app.media.ic_heart'))
          .width(this.iconSize).height(this.iconSize)
          .fillColor(this.liked ? this.fillLiked : this.fillUnliked)
          .scale({ x: this.popScale, y: this.popScale })
      }
    }
    .width(this.iconSize * 2)
    .height(this.iconSize * 2)
    .alignContent(Alignment.Center)
    .onClick(() => { this.onToggle(); })
  }
}

/**
 * 列表行的三种展示形态（专辑格、歌曲行、首页网格歌曲格）。
 *
 * 单独拆出来的原因：SubsonicLibrary.ets 已经三千多行，
 * 这三个是纯叶子组件——只读 props 和主题，不碰页面状态，
 * 放在页面文件里只是占地方，拆出来也不影响任何调用方。
 */

@Component
export struct AlbumCell {
  @StorageProp('isDark') private isDark: boolean = true;
  @Prop album: Album;
  @Prop coverUrl: string;
  /** 紧凑模式：四列小封面用，字号与圆角同步收一档 */
  @Prop compact: boolean = false;
  /** 按下态：封面格轻微缩放回弹（2.6.35） */
  @State private pressed: boolean = false;

  build() {
    Column() {
      if (this.coverUrl.length > 0) {
        Image(this.coverUrl)
          .width('100%')
          .aspectRatio(1)
          .borderRadius(this.compact ? 7 : 10)
          .objectFit(ImageFit.Cover)
          .shadow(Theme.cardShadow(this.isDark))
      } else {
        Column() {
          Image($r('app.media.app_icon')).width(32).height(32)
        }
        .width('100%')
        .aspectRatio(1)
        .borderRadius(this.compact ? 7 : 10)
        .backgroundColor(Theme.surfaceAlt(this.isDark))
        .justifyContent(FlexAlign.Center)
        .shadow(Theme.cardShadow(this.isDark))
      }
      Text(this.album.name)
        .fontSize(this.compact ? 11 : 12).fontFamily(APP_FONT).fontColor(Theme.text(this.isDark))
        .maxLines(this.compact ? 1 : 2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: this.compact ? 5 : 6 })
        .width('100%')
      Text(this.album.artist)
        .fontSize(this.compact ? 9.5 : 11).fontFamily(APP_FONT).fontColor(Theme.textTertiary(this.isDark))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 2 })
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    // 2.6.35：专辑格按下缩放回弹（没有底色反馈的格子，缩放就是唯一的按压反馈）
    .scale({ x: this.pressed ? 0.95 : 1, y: this.pressed ? 0.95 : 1 })
    .animation(this.pressed
      ? { duration: 0 }
      : { curve: curves.springMotion(0.28, 0.9) })
    .onTouch((e: TouchEvent) => {
      if (e.type === TouchType.Down) {
        this.pressed = true;
      } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
  }
}

@Component
export struct SongRow {
  @StorageProp('isDark') private isDark: boolean = true;
  @Prop track: Track;
  @Prop index: number;
  @Prop coverUrl: string;
  /** 是否在行尾显示收藏爱心（「喜爱的歌」列表用，随时可取消） */
  @Prop showLike: boolean = false;
  @Prop liked: boolean = false;
  onToggleLike: () => void = () => {};
  @StorageLink('playerTitle') private currentTitle: string = '';
  /** 按下态：手指压住时整行轻微压暗，松手回弹。没有这个，点击像「没反应」 */
  @State private pressed: boolean = false;

  build() {
    Row() {
      if (this.coverUrl.length > 0) {
        Image(this.coverUrl)
          .width(44).height(44).borderRadius(8).objectFit(ImageFit.Cover)
      } else {
        Column() {
          Text(String(this.index + 1))
            .fontSize(12).fontFamily(APP_FONT).fontColor(Theme.textTertiary(this.isDark))
        }
        .width(44).height(44).borderRadius(8)
        .backgroundColor(Theme.surfaceAlt(this.isDark))
        .justifyContent(FlexAlign.Center)
      }

      Column() {
        Text(this.track.title)
          .fontSize(14).fontFamily(APP_FONT)
          .fontColor(this.currentTitle === this.track.title ? Theme.accent(this.isDark) : Theme.text(this.isDark))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Row() {
          Text(this.track.artist)
            .fontSize(12).fontFamily(APP_FONT).fontColor(Theme.textSecondary(this.isDark))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          if (this.track.bitRate > 0) {
            Text(this.track.suffix.toUpperCase() + ' ' + this.track.bitRate)
              .fontSize(10).fontFamily(APP_FONT).fontColor(Theme.textTertiary(this.isDark))
              .margin({ left: 6 })
          }
        }
        .width('100%')
        .margin({ top: 2 })
      }
      .layoutWeight(1)
      .margin({ left: 12 })
      .alignItems(HorizontalAlign.Start)

      if (this.track.duration > 0) {
        Text(Fmt.time(this.track.duration))
          .fontSize(12).fontFamily(APP_FONT).fontColor(Theme.textTertiary(this.isDark))
      }

      if (this.showLike) {
        // 图标只有 20，组件自身命中区是 40，避免点在缝隙里没反应
        FavHeart({
          liked: this.liked,
          iconSize: 20,
          onToggle: () => { this.onToggleLike(); }
        })
        .margin({ left: 12 })
      }
    }
    .width('100%')
    .height(60)
    .padding({ left: 20, right: 20 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.pressed
      ? (this.isDark ? '#14FFFFFF' : '#0D000000')
      : '#00000000')
    // 2.6.35：按压时整行缩到 96.5%（缩放要挂在 animation 之前才会被它接管）
    .scale({ x: this.pressed ? 0.965 : 1, y: this.pressed ? 0.965 : 1 })
    // 按下用 0 时长瞬时生效（要跟手指同步，慢了会觉得迟滞），
    // 松手用 spring 柔和退回，避免「啪」一下跳回去。
    .animation(this.pressed
      ? { duration: 0 }
      : { curve: curves.springMotion(0.28, 0.9) })
    .onTouch((e: TouchEvent) => {
      if (e.type === TouchType.Down) {
        this.pressed = true;
      } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
  }
}

/**
 * 首页 2×2 网格里的歌曲单元格：小方封面 + 歌名 + 歌手 + 简写音质 + 右侧红心。
 * 单元格只有半屏宽，所以音质行用「格式 · 时长」简写，完整参数留给播放页。
 */
@Component
export struct HomeSongRow {
  @StorageProp('isDark') private isDark: boolean = true;
  @StorageLink('playerTitle') private currentTitle: string = '';
  @Prop track: Track;
  @Prop coverUrl: string;
  @Prop liked: boolean;
  onToggle: () => void = () => {};
  /** 按下态：整格轻微缩放回弹（2.6.35） */
  @State private pressed2: boolean = false;

  /** 音质行简写：FLAC · 02:49 */
  private qualityText(): string {
    const parts: string[] = [];
    const ext: string = this.track.suffix.toUpperCase();
    if (ext.length > 0) {
      parts.push(ext);
    }
    if (this.track.duration > 0) {
      const total: number = Math.floor(this.track.duration / 1000);
      const min: number = Math.floor(total / 60);
      const sec: number = total % 60;
      parts.push((min < 10 ? '0' + min.toString() : min.toString()) + ':' +
        (sec < 10 ? '0' + sec.toString() : sec.toString()));
    }
    return parts.join(' · ');
  }

  build() {
    Row() {
      if (this.coverUrl.length > 0) {
        Image(this.coverUrl)
          .width(42).height(42).borderRadius(8).objectFit(ImageFit.Cover)
      } else {
        Column() {
          Image($r('app.media.app_icon')).width(20).height(20)
        }
        .width(42).height(42).borderRadius(8)
        .backgroundColor(Theme.surfaceAlt(this.isDark))
        .justifyContent(FlexAlign.Center)
      }

      Column() {
        Text(this.track.title)
          .fontSize(13).fontFamily(APP_FONT)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.currentTitle === this.track.title ? Theme.accent(this.isDark) : Theme.text(this.isDark))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.track.artist)
          .fontSize(10.5).fontFamily(APP_FONT).fontColor(Theme.textSecondary(this.isDark))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 3 }).width('100%')
        Text(this.qualityText())
          .fontSize(9.5).fontFamily(APP_FONT).fontColor(Theme.textTertiary(this.isDark))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 3 }).width('100%')
      }
      .layoutWeight(1)
      .margin({ left: 10 })
      .alignItems(HorizontalAlign.Start)

      // 图标 16 + 组件命中区 32，够点了
      FavHeart({
        liked: this.liked,
        iconSize: 16,
        onToggle: () => { this.onToggle(); }
      })
      .margin({ left: 8 })
    }
    .width('100%')
    .height(58)
    .alignItems(VerticalAlign.Center)
    // 2.6.35：首页网格格按下轻微缩放回弹
    .scale({ x: this.pressed2 ? 0.96 : 1, y: this.pressed2 ? 0.96 : 1 })
    .animation(this.pressed2
      ? { duration: 0 }
      : { curve: curves.springMotion(0.28, 0.9) })
    .onTouch((e: TouchEvent) => {
      if (e.type === TouchType.Down) {
        this.pressed2 = true;
      } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
        this.pressed2 = false;
      }
    })
  }
}

/** 多人合唱取主歌手：「阿吉太组合、DJ沈念」→「阿吉太组合」 */
