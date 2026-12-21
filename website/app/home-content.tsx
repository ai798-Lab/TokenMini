"use client";

import { useSyncExternalStore } from "react";
import { useLanguage, LanguageSwitcher } from "./language";
import Image from "next/image";
import Link from "next/link";
import { ArrowUpRight, ArrowDown, Cpu, MemoryStick, Zap, Activity, ShieldCheck, GitBranch, Download, ArrowRight } from "lucide-react";
import HeroMotion from "./hero-motion";
import KineticShell from "./kinetic-shell";
import { installers, preferredPlatform, publicBuild, publicVersion, sourceUrl, windowsChecksum } from "./brand-config";

const getFeatures = (t: ReturnType<typeof useLanguage>["t"]) => [
  { n: "01", icon: Activity, en: t("Token 用量分析"), title: t("每一枚，都有迹可循。"), copy: t("两端都能按产品和模型查看本地用量与预估费用。macOS 版目录收录 114 款产品，其中 11 项可读取本机记录。Windows 版支持 Claude Code、Codex CLI、Gemini CLI、Antigravity 和 Kimi Code。"), tags: ["CLAUDE CODE", "CODEX", t("本地优先")] },
  { n: "02", icon: Zap, en: t("额度感知"), title: t("尽兴投入，心中有数。"), copy: t("macOS 版可查看服务商报告的余额、剩余额度和重置时间。多个模型共用一个套餐时，工作台会标明共享额度。"), tags: [t("额度窗口"), t("重置倒计时"), t("按需提醒")] },
  { n: "03", icon: Cpu, en: t("系统脉搏"), title: t("电脑状态，一目了然。"), copy: t("在 macOS 菜单栏查看 CPU、内存、网络和磁盘状态。切换主题，选择适合自己的显示方式。"), tags: ["HUD", "LED", t("经典")] },
];

type Platform = keyof typeof installers;

// The browser's UA is constant during a visit. Keep the server's button order for hydration.
const subscribe = () => () => {};
const browserPlatform = () => preferredPlatform(navigator.userAgent);

function DownloadLinks({ placement, platform }: {
  placement: "nav" | "hero" | "footer";
  platform: Platform;
}) {
  const { t } = useLanguage();
  const primary = installers[platform];
  const secondary = installers[platform === "windows" ? "mac" : "windows"];
  const entry = `${placement}_download`;
  return (
    <div className={`downloads downloads-${placement}`}>
      <a className={`button ${placement === "hero" ? "hero" : "nav"}-download`} data-analytics-entry={entry} href={primary.url}>
        {placement === "footer" && <Download size={19} aria-hidden="true" />}
        {t("下载")} {primary.name}{placement !== "nav" && ` · ${primary.format}`}
        <ArrowUpRight size={placement === "hero" ? 22 : 18} aria-hidden="true" />
      </a>
      <a className="download-alt" data-analytics-entry={entry} href={secondary.url} aria-label={`${t("下载 TokenMini 安装包")} · ${secondary.name} (${secondary.format})`}>
        {secondary.name}{placement !== "nav" && ` · ${secondary.format}`}
      </a>
    </div>
  );
}

export default function Home({ initialPlatform }: { initialPlatform: Platform }) {
  const { t } = useLanguage();
  const platform = useSyncExternalStore(subscribe, browserPlatform, () => initialPlatform);
  const primary = installers[platform];
  return <KineticShell>
    <nav className="nav shell" aria-label={t("主导航")}>
      <Link href="/" className="brand" aria-label={t("TokenMini 首页")}><Image src="/brand/logo-horizontal-black.svg" width={160} height={42} alt="TokenMini" className="brand-lockup" unoptimized /></Link>
      <div className="nav-links"><a data-analytics-entry="nav_features" href="#features">{t("功能")}</a><Link data-analytics-entry="nav_rankings" href="/rankings">{t("社区排行")}</Link><a data-analytics-entry="nav_source" href={sourceUrl}>GitHub</a><Link data-analytics-entry="nav_privacy" href="/privacy">{t("隐私")}</Link></div>
      <DownloadLinks placement="nav" platform={platform} />
    <LanguageSwitcher /></nav>

    <header className="masthead shell">
      <div className="masthead-row"><p className="masthead-name" aria-label="TokenMini">TOKENMINI</p><p className="masthead-aside">SMALL APP.<br />BIG<br />CLARITY.<span /></p></div>
      <div className="masthead-caption"><span>macOS × WINDOWS</span><span>{t("让每一枚 Token，都心中有数。")}</span><span className="edition">FREE AI USAGE MONITOR</span></div>
    </header>

    <section className="brand-hero" aria-labelledby="hero-title">
      <HeroMotion />
      <div className="hero-content shell">
        <p className="hero-kicker">{t("免费 AI 用量监控工具 · macOS 与 Windows")}</p>
        <h1 id="hero-title">{t("让消耗，")}<br /><em>{t("看得见。")}</em></h1>
        <p className="hero-description">{t("从菜单栏或系统托盘查看用量与预估费用。")}</p>
        <DownloadLinks placement="hero" platform={platform} />
      </div>
    </section>

    <div className="signal-ribbon" aria-label={t("每一枚 Token，都看得见")}><div className="signal-track" aria-hidden="true">{Array.from({length: 4}, (_, i) => <span key={i}>EVERY TOKEN. IN VIEW. <ArrowUpRight /> KNOW YOUR LIMITS. <ArrowUpRight /></span>)}</div></div>
    <div className="compatibility shell"><p>macOS 14+ (Apple Silicon) <span>·</span> Windows x64 <span>·</span> {t("MIT 开源")}</p><a className="release-jump" href="#updates">{publicVersion} · {t("本版更新")} <span aria-hidden="true">↓</span></a><p>{t("用量明细保存在本机。")}</p></div>

    <section className="first-look shell" id="features" aria-label={t("功能总览")}>
      <div className="section-heading" data-reveal><p className="eyebrow">{t("01 / 一眼看清")}</p><h2>{t("大模型的消耗，")}<br /><span>{t("不再是黑箱。")}</span></h2><p>{t("一眼看清，放手去做。")}<br />{t("在 macOS 菜单栏或 Windows 系统托盘打开 TokenMini。")}</p></div>
      <div className="menubar-demo" data-reveal>
        <p className="demo-label">{t("macOS 菜单栏示意 · 示例数据")}</p>
        <div className="mac-menubar" aria-label={t("界面示意：CPU 18%，内存 62%，剩余额度 68%")}>
          <Image src="/brand/mark-white.svg" alt="" width={27} height={25} unoptimized />
          <b>TokenMini</b><span className="menu-metric"><Cpu size={21} aria-hidden="true" />18%</span><i />
          <span className="menu-metric"><MemoryStick size={21} aria-hidden="true" />62%</span><i />
          <span className="menu-metric"><Zap size={19} aria-hidden="true" />{t("余 68%")}</span><span className="menu-spacer" /><span className="demo-time">{t("周日&nbsp; 09:41")}</span>
        </div>
      </div>
      <div className="feature-rows">{getFeatures(t).map(({ n, icon: Icon, en, title, copy, tags }) => <article key={n} className="feature-row" data-reveal>
        <span className="feature-number">{n}</span><div className="feature-name"><p>{en}</p><h3>{title}</h3></div><div className="feature-copy"><p>{copy}</p><div>{tags.map(tag => <span key={tag}>{tag}</span>)}</div></div><Icon className="feature-icon" size={38} strokeWidth={1.4} aria-hidden="true" />
      </article>)}</div>
      <a className="explore" data-analytics-entry="explore_details" href="#details">{t("继续了解")} <ArrowDown size={20} aria-hidden="true" /></a>
    </section>

    <section className="limit-section" id="details">
      <div className="limit-engine" aria-hidden="true" />
      <div className="shell limit-content">
        <p className="eyebrow" data-reveal>{t("02 / 掌控消耗")}</p>
        <h2 data-reveal>{t("火力全开。")}<br /><span>{t("掌控消耗。")}</span></h2>
        <div className="limit-bottom" data-reveal><p>{t("让灵感继续，让用量清楚。")}<br />{t("从今天的消耗，到整月的趋势。")}</p><Link href="/rankings" data-analytics-entry="explore_rankings" className="circle-link" aria-label={t("探索社区排行")}><ArrowUpRight size={39} /></Link></div>
        <div className="limit-caption"><span>CLAUDE CODE + CODEX</span><span>{t("观察。理解。创造。")}</span></div>
      </div>
    </section>

    <section className="privacy-editorial shell">
      <div className="privacy-title" data-reveal><p className="eyebrow">{t("03 / 默认本地处理")}</p><h2>{t("能力放开。")}<br /><span>{t("隐私守住。")}</span></h2><ShieldCheck size={58} strokeWidth={1.2} aria-hidden="true" /></div>
      <div className="privacy-explanation" data-reveal><p className="privacy-lead">{t("你的会话，")}<br />{t("留在本机。")}</p><p>{t("本地监控无需登录。TokenMini 在本机汇总用量，不上传提示词或对话正文。")}</p><p>{t("加入排行榜后，TokenMini 会同步每日用量和预估费用汇总。昵称和头像按你的隐私设置展示。")}</p><Link className="text-link" data-analytics-entry="privacy_details" href="/privacy">{t("阅读完整隐私说明")} <ArrowRight size={19} aria-hidden="true" /></Link></div>
    </section>

    <section className="release-notes shell" id="updates" aria-labelledby="updates-title">
      <p className="eyebrow">04 / TokenMini {publicVersion} · Build {publicBuild}</p>
      <div className="release-heading">
        <h2 id="updates-title">{t("本版更新")}</h2>
        <a href={`${sourceUrl}/releases/tag/v${publicVersion}`}>{t("在 GitHub 查看发布说明")} <span aria-hidden="true">↗</span></a>
      </div>
      <div className="release-platforms">
        <article>
          <h3>macOS</h3>
          <h4>{t("先扫描用量，再同步排行榜")}</h4>
          <p>{t("加入排行后，每次启动都会先扫描本机用量，再同步，避免空记录覆盖当天的用量。同步成功后，应用会刷新榜单和个人排名。")}</p>
          <h4>{t("更快切换时间范围和筛选条件")}</h4>
          <p>{t("重启后，应用会跳过 Claude Code 等工具中未变动的日志。近 30 天用量和最近的筛选结果会暂存，方便来回切换。已选标签也会跟随主题。")}</p>
        </article>
        <article>
          <h3>Windows</h3>
          <h4>{t("同步时跳过空记录")}</h4>
          <p>{t("如果某天的 Token 用量和预估费用都为零，TokenMini 会跳过这一天。即使从另一台电脑同步，榜上已有的当天用量也不会被零值覆盖。")}</p>
          <h4>{t("如何升级")}</h4>
          <p>{t("在 0.18.2 中，右键点击托盘图标，选择「检查更新」，再点「立即更新」下载安装包。0.18.1 用户请从本页下载。核对校验值后，运行安装包即可升级。")}</p>
        </article>
        <article>
          <h3>macOS + Windows</h3>
          <h4>{t("更多模型支持费用估算")}</h4>
          <p>{t("两端都能估算 Gemini Helium、DeepSeek V4.1 Flash 1214、MiniMax M3.1 Flash 和 Codex Auto Review 的费用。Antigravity 记录里的模型名缺失或只是占位符时，应用会尝试根据同一会话中的其他记录推断。")}</p>
        </article>
      </div>
    </section>

    <section className="install-section" id="download">
      <div className="shell">
        <div className="install-intro" data-reveal><p className="eyebrow">{t("小巧工具，清晰掌控。")}</p><h2>{t("现在，")}<br />{t("看个清楚。")}</h2><a className="install-arrow" data-analytics-entry="install_download" href={primary.url} aria-label={`${t("下载 TokenMini 安装包")} · ${primary.name} (${primary.format})`}><ArrowUpRight strokeWidth={1} aria-hidden="true" /></a></div>
        <div className="install-bottom" data-reveal>
          <DownloadLinks placement="footer" platform={platform} />
          <p>TokenMini {publicVersion} · Build {publicBuild}<br />macOS 14+ (Apple Silicon) · Windows x64</p>
        </div>
        <ol className="install-steps">
          <li><span>01</span><h3>{t("下载")}</h3><p>{t("macOS 请选择 DMG，Windows x64 请选择 EXE。")}</p></li>
          <li><span>02</span><h3>{t("安装")}</h3><p>{t("在 Mac 上打开 DMG，将 TokenMini 拖入“应用程序”。在 Windows 上运行 EXE，按向导完成安装。")}</p></li>
          <li><span>03</span><h3>{t("查看用量")}</h3><p>{t("打开 TokenMini，点击 macOS 菜单栏或 Windows 系统托盘中的图标。")}</p></li>
        </ol>
        <p className="windows-notice">
          {t("若 Windows SmartScreen 提示发布者未知，请先核对")} <a href={windowsChecksum}>SHA-256</a>{t("。仅在确认文件来自官网且校验值一致后，才可选择“更多信息”→“仍要运行”。")}
        </p>
        <p className="cost-note">{t("预估费用按模型价格计算，实际支出以服务商账单为准。")}</p>
      </div>
    </section>

    <footer className="kinetic-footer"><div className="shell"><div className="footer-meta"><Link href="/" className="brand" aria-label={t("TokenMini 首页")}><Image src="/brand/logo-horizontal-white.svg" alt="TokenMini" width={160} height={42} unoptimized /></Link><div><a data-analytics-entry="footer_source" href={sourceUrl}><GitBranch size={15} /> GitHub</a><Link data-analytics-entry="footer_rankings" href="/rankings">{t("社区排行")}</Link><Link data-analytics-entry="footer_privacy" href="/privacy">{t("隐私")}</Link><a data-analytics-entry="back_top" href="#top">{t("回到顶部 ↑")}</a></div></div><p className="footer-display" aria-hidden="true">TOKENMINI</p><div className="footer-colophon"><span>© {new Date().getFullYear()} TOKENMINI</span><span>EVERY TOKEN. IN VIEW.</span><span>BUILT FOR CLARITY.</span></div></div></footer>
  </KineticShell>;
}
