"use client";

import { useLanguage, LanguageSwitcher } from "../language";
import Image from "next/image";
import Link from "next/link";


const getLocalData = (t: ReturnType<typeof useLanguage>["t"]) => [
  t("macOS 版读取 CPU、内存、网络、磁盘、电池、温度、风扇与进程信息。"),
  t("两端都在本机读取支持的用量记录。Windows 版支持 Claude Code、Codex CLI、Gemini CLI、Antigravity 和 Kimi Code。macOS 版还可汇总你提供的用量导出和账单。"),
  t("macOS 版会在本机缓存 Claude Code、Codex、Kimi、Gemini CLI 和 Antigravity 的扫描结果。缓存可能包含时间、模型、Token 数、费用、项目名、会话标识、源文件路径及文件状态，不含会话正文。"),
  t("macOS 版仅在你主动管理 Skills 时读取或修改相应目录。"),
];

const getRankingData = (t: ReturnType<typeof useLanguage>["t"]) => [
  t("登录时使用的账号信息、昵称和你选择的头像。旧版 Google 登录使用 Google 账号标识、邮箱和昵称。"),
  t("你选择的个人资料显示方式，包括昵称打码设置。"),
  t("上海时区每日 Token 总量、API 等价费用汇总、价格表版本和 TokenMini 版本。"),
  t("从 0.18.4 起，日汇总还包含排行榜专用的随机安装标识、扫描时间和当天用量的摘要。摘要由每条用量的时间、工具类型和 Token 计数在本机生成。仅有费用、没有 Token 的日期不含摘要。安装标识与可选的产品统计相互独立，退出登录后保留在本机。"),
  t("服务端按账号和日期对标识与摘要分别做不可逆转换，用于更新同一设备的累计值、合并不同设备和识别整日相同的用量记录。榜单不展示安装标识和摘要。设备之间不会互传本地记录。"),
  t("加入时间、退出时间、最后同步时间和必要的安全审计记录。"),
];

export default function PrivacyPage() {
  const { t, locale } = useLanguage();
  return (
    <main className="policy-page">
      <nav className="nav shell" aria-label={t("隐私页导航")}>
        <Link className="brand" href="/" aria-label={t("TokenMini 首页")}>
          <Image className="brand-icon" src="/icon.png" width={26} height={26} alt="" unoptimized />
          <span>TokenMini</span>
        </Link>
        <div className="nav-links"><Link href="/rankings">{t("社区排行")}</Link><Link href="/">{t("返回首页")}</Link></div>
      <LanguageSwitcher /></nav>

      <article className="policy-shell shell">
        <header className="policy-heading">
          <p className="eyebrow">{t("隐私 · 2026-12-25")}</p>
          <h1>{t("隐私说明")}</h1>
          <p>{t("TokenMini 是支持 macOS 与 Windows 的开源应用。本地监控无需账号，默认不发送产品统计、广告追踪数据或自动崩溃报告。")}</p>
        </header>

        <section>
          <h2>{t("默认留在本机的数据")}</h2>
          <ul>{getLocalData(t).map((item) => <li key={item}>{item}</li>)}</ul>
          <p>{t("会话正文、提示词、回复内容、项目名、路径、模型明细、session ID、Claude/Codex 凭证、API Key、系统进程、文件名和设备序列号都不会上传到排行榜服务。")}</p>
        </section>

        <section>
          <h2>{t("登录与社区排行")}</h2>
          <p>{t("无需登录即可浏览公开榜单。桌面端支持通过 ZOPC 手机验证码登录。加入排行后，服务会处理以下数据。")}</p>
          <ul>{getRankingData(t).map((item) => <li key={item}>{item}</li>)}</ul>
          <p>{t("桌面端登录令牌保存在 macOS 钥匙串或 Windows 凭据管理器。退出排行会停止同步并清除本机排行登录凭据，不影响本地监控。")}</p>
        </section>

        <section>
          <h2>{locale === "zh" ? "可选的产品与网站统计（0.14 起）" : "Optional product and website analytics (from 0.14)"}</h2>
          <p>{locale === "zh" ? "产品统计默认关闭。只有你主动同意后，TokenMini 才会向自托管统计服务发送随机安装或浏览器标识、版本、公开页面或功能入口的查看与点击、运行和有效交互时长，用于分析活跃度与留存。未配置统计服务时不发送数据。" : "Analytics are off by default. Only after you opt in, TokenMini sends a random installation or browser ID, version, public page or feature views, named link clicks, runtime and active time to its self-hosted analytics service. Nothing is sent if the service is not configured."}</p>
          <p>{locale === "zh" ? "不采集提示词、对话正文、项目名、文件路径、API Key、设备序列号或个人 AI 用量明细，也不做会话录屏。网站和应用分别征求同意，不与排行榜账号关联。" : "No prompts, conversations, project names, file paths, API keys, serial numbers or personal AI usage details are collected. Session replay is not used. Website and app consent are separate and not linked to ranking accounts."}</p>
          <p>{locale === "zh" ? "可随时在应用的“产品统计与隐私”或网站的“网站统计”中关闭，并清除尚未发送的数据。关闭不会自动删除服务端已经收到的数据。旧版本的历史使用情况无法追溯。" : "Turn analytics off in the app’s Product analytics & privacy settings or this site’s Analytics control to clear unsent data. This does not automatically delete data already received by the server. Usage from earlier versions cannot be reconstructed."}</p>
        </section>

        <section>
          <h2>{t("其他网络请求")}</h2>
          <ul>
            <li>{t("在 macOS 上，通过官方接口接入的账户凭证保存在本机钥匙串，仅用于向所选服务查询额度。腾讯云凭证用于在本机签名。选择原厂命令行工具时，由已登录的工具查询；选择额度文件时，TokenMini 在本机读取。账户名称、额度快照和上次更新时间保存在本机。")}</li>
            <li>{t("在 macOS 上，主动开启 Claude 额度时，TokenMini 使用本机已有授权查询 Anthropic。主动开启 DeepSeek 官方余额和模型查询时，TokenMini 向 DeepSeek 查询。TRAE Work 用量需先授权再手动同步。")}</li>
            <li>{t("macOS 版从 tokenmini.cc 读取签名更新清单。两个平台的安装包都可从 download.tokenmini.cc 和 GitHub Releases 下载。")}</li>
            <li>{t("在 macOS 上主动安装 Skill 时，应用从你指定的 GitHub 仓库下载内容。")}</li>
            <li>{t("打开社区排行榜时读取公开榜单；只有登录加入后才上传上述每日汇总。")}</li>
          </ul>
        </section>

        <section>
          <h2>{t("你的控制权")}</h2>
          <p>{t("在 macOS 上，通知和在线额度查询默认关闭。你可以在「额度账户接入」移除连接，或关闭 Claude 或 DeepSeek 的单独查询开关。卸载 TokenMini 会保留原有工具的会话文件。")}</p>
          <p>{t("隐私与安全问题可通过")} <a href="https://github.com/ai798-Lab/TokenMini/issues">GitHub Issues</a> {t("反馈；包含凭证或漏洞的信息请按")} <a href="https://github.com/ai798-Lab/TokenMini/blob/main/SECURITY.md">{t("安全政策")}</a> {t("私密提交。")}</p>
        </section>
      </article>
    </main>
  );
}
