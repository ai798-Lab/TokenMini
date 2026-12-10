import Combine
import Foundation

enum ProductRegion: CaseIterable {
    case domestic, international, other

    var label: String {
        switch self {
        case .domestic: return L10n.text("国内产品")
        case .international: return L10n.text("国际产品")
        case .other: return L10n.text("其他")
        }
    }
}

enum ProductCategory: CaseIterable {
    case coding, platform, conversation, office, agent, creative, other

    var label: String {
        switch self {
        case .coding: return L10n.text("编程工具")
        case .platform: return L10n.text("模型平台与 API")
        case .conversation: return L10n.text("对话助手")
        case .office: return L10n.text("办公与知识")
        case .agent: return L10n.text("智能体与工作流")
        case .creative: return L10n.text("图像、视频与音频")
        case .other: return L10n.text("其他")
        }
    }
}

/// How TokenMini obtains usage history. Account quota and pricing are separate capabilities.
enum ProductAccess {
    case local, usageLog, officialSync, fileImport, officialOnly

    var label: String {
        switch self {
        case .local: return L10n.text("本机自动读取")
        case .usageLog: return L10n.text("接入调用日志")
        case .officialSync: return L10n.text("手动同步或导入")
        case .fileImport: return L10n.text("需导入用量")
        case .officialOnly: return L10n.text("仅官网查看")
        }
    }

    var detail: String {
        switch self {
        case .local:
            return L10n.text("在本机使用产品后，TokenMini 自动读取记录中的 Token 计量。")
        case .usageLog:
            return L10n.text("项目或智能体将真实调用用量写入本机接入目录后，TokenMini 自动读取。也可手动导入用量文件。")
        case .officialSync:
            return L10n.text("授权后可手动查询 TRAE Work 中国版的官方用量并保存在本机，也可导入已有记录。")
        case .fileImport:
            return L10n.text("可导入能归属到此产品的真实调用或账单明细。保留来源给出的 Token 或美元费用，模型未披露时可留空。")
        case .officialOnly:
            return L10n.text("TokenMini 尚未接入此产品的 Token 计量。可前往官网查看账号提供的用量或订阅权益。")
        }
    }
}

struct DirectoryProduct: Identifiable {
    let tool: ToolKind
    let region: ProductRegion
    let category: ProductCategory
    let access: ProductAccess
    let officialURL: URL?
    let aliases: [String]
    let title: String
    fileprivate let searchText: String
    private let localizesTitle: Bool

    var id: ToolKind { tool }
    var name: String { localizesTitle ? L10n.lookup(title) : title }

    var canImport: Bool { access != .officialOnly }

    var meteringDetail: String {
        switch tool {
        case .cursor:
            return L10n.text("自动读取 Grok Build 终端的逐轮用量。原 Cursor 编辑器的用量可从官网导出 CSV 后导入。请避免重复导入同一批调用。")
        case .openCodeGo:
            return L10n.text("自动读取 OpenCode 本机记录中明确标记为 OpenCode Go 的调用。通过其他客户端使用 Go 时，可导入能确认来源的真实用量。")
        case .qoder:
            return L10n.text("旧版以 Qoder / QoderWork 导入的记录仍归在这里。新记录可单独选择 QoderWork。")
        case .trae:
            return L10n.text("旧版导入的 TRAE 记录未标记地区。新增记录可按来源选择中国版或国际版。")
        default:
            return access.detail
        }
    }

    fileprivate init(_ tool: ToolKind, _ title: String, _ region: ProductRegion, _ category: ProductCategory,
                     _ access: ProductAccess, _ website: String?, _ aliases: String...) {
        self.tool = tool
        self.title = title
        self.region = region
        self.category = category
        self.access = access
        self.officialURL = website.flatMap(URL.init(string:))
        self.aliases = aliases
        self.localizesTitle = title.unicodeScalars.contains { !$0.isASCII }
        self.searchText = ([title, tool.rawValue] + aliases).map(ProductDirectory.fold).joined(separator: " ")
    }
}

enum ProductDirectory {
    // Keep destinations on first-party domains. A website link alone does not grant access to an account.
    static let entries: [DirectoryProduct] = [
        .init(.kimi, "Kimi Code", .domestic, .coding, .local, "https://www.kimi.com/code/docs/", "Kimi CLI", "月之暗面", "Moonshot"),
        .init(.deepseekHarness, "DeepSeek Harness", .domestic, .coding, .local, "https://github.com/deepseek-ai/deepseek-harness", "深度求索", "DeepSeek CLI"),
        .init(.minimaxCode, "MiniMax Code", .domestic, .coding, .local, "https://github.com/MiniMax-AI/minimax-code", "稀宇科技", "MiniMax CLI"),
        .init(.traeCN, "TRAE 中国版", .domestic, .coding, .fileImport, "https://www.trae.cn/", "TRAE CN", "TRAE IDE 中国版", "字节跳动"),
        .init(.traeInternational, "TRAE 国际版", .domestic, .coding, .fileImport, "https://www.trae.ai/", "TRAE Global", "TRAE IDE International", "字节跳动"),
        .init(.traeWork, "TRAE Work / SOLO", .domestic, .agent, .officialSync, "https://www.trae.cn/", "TraeWork", "TRAE SOLO CN", "TRAE Work 中国版", "字节跳动"),
        .init(.traeWorkInternational, "TRAE Work / SOLO 国际版", .domestic, .agent, .fileImport, "https://www.trae.ai/", "TRAE SOLO Global", "TRAE Work International", "字节跳动"),
        .init(.qwenCode, "Qwen Code", .domestic, .coding, .fileImport, "https://github.com/QwenLM/qwen-code", "千问代码", "通义", "阿里巴巴"),
        .init(.qoder, "Qoder", .domestic, .coding, .fileImport, "https://qoder.com/", "阿里巴巴"),
        .init(.qoderWork, "QoderWork", .domestic, .office, .fileImport, "https://docs.qoder.com/qoderwork/introduction", "Qoder Work", "阿里巴巴"),
        .init(.codeBuddy, "CodeBuddy", .domestic, .coding, .fileImport, "https://www.codebuddy.cn/", "WorkBuddy Code", "腾讯云代码助手", "腾讯"),
        .init(.workbuddy, "WorkBuddy", .domestic, .office, .local, "https://www.codebuddy.cn/work/", "Workbody", "腾讯办公", "腾讯", "工作搭子"),
        .init(.mimoCode, "MiMo Code", .domestic, .coding, .fileImport, "https://mimo.mi.com/docs/zh-CN/integration/mimo-code", "小米", "Xiaomi"),
        .init(.baiduComate, "文心快码", .domestic, .coding, .fileImport, "https://comate.baidu.com/", "Baidu Comate", "百度"),
        .init(.huaweiCodeArts, "华为码道", .domestic, .coding, .fileImport, "https://codearts.huaweicloud.com/", "华为云码道", "Huawei CodeArts"),
        .init(.codeFlicker, "CodeFlicker", .domestic, .coding, .fileImport, "https://www.codeflicker.ai/", "快手", "Kuaishou"),

        .init(.kimiPlatform, "Kimi 开放平台", .domestic, .platform, .fileImport, "https://platform.moonshot.cn/", "Moonshot API", "月之暗面", "Kimi API"),
        .init(.deepseekAPI, "DeepSeek API / Agent", .domestic, .platform, .usageLog, "https://platform.deepseek.com/usage", "深度求索", "DeepSeek 开放平台"),
        .init(.minimaxPlatform, "MiniMax 开放平台", .domestic, .platform, .fileImport, "https://platform.minimaxi.com/", "MiniMax API", "稀宇科技"),
        .init(.mimo, "MiMo API", .domestic, .platform, .fileImport, "https://platform.xiaomimimo.com/", "小米开放平台", "Xiaomi MiMo", "Token Plan"),
        .init(.bailian, "阿里云百炼", .domestic, .platform, .fileImport, "https://bailian.console.aliyun.com/", "阿里百炼", "DashScope", "Alibaba Cloud Model Studio"),
        .init(.volcengine, "火山方舟", .domestic, .platform, .fileImport, "https://www.volcengine.com/product/ark", "火山引擎", "Volcengine Ark", "豆包 API"),
        .init(.zai, "智谱 GLM 开放平台", .domestic, .platform, .fileImport, "https://open.bigmodel.cn/", "BigModel", "Z.ai", "GLM Coding Plan", "智谱AI"),
        .init(.tencentTokenHub, "腾讯 TokenHub / 混元", .domestic, .platform, .fileImport, "https://cloud.tencent.com/product/tokenhub", "腾讯云", "Tencent Hunyuan", "混元大模型"),
        .init(.qianfan, "百度千帆", .domestic, .platform, .fileImport, "https://cloud.baidu.com/product/qianfan.html", "Baidu Qianfan", "文心 API"),
        .init(.stepFun, "阶跃星辰开放平台", .domestic, .platform, .fileImport, "https://platform.stepfun.com/", "StepFun", "阶跃 API"),
        .init(.siliconFlow, "硅基流动", .domestic, .platform, .fileImport, "https://cloud.siliconflow.cn/", "SiliconFlow", "SiliconCloud"),
        .init(.huaweiMaaS, "华为云 MaaS", .domestic, .platform, .fileImport, "https://www.huaweicloud.com/product/modelarts/studio.html", "华为MaaS", "ModelArts Studio", "Huawei"),
        .init(.iflytekMaaS, "讯飞星辰", .domestic, .platform, .fileImport, "https://maas.xfyun.cn/", "星辰 MaaS", "iFlytek", "科大讯飞"),
        .init(.modelScope, "魔搭社区", .domestic, .platform, .fileImport, "https://www.modelscope.cn/", "ModelScope", "模型推理"),
        .init(.longCat, "美团 LongCat", .domestic, .platform, .fileImport, "https://longcat.ai/platform/", "龙猫", "Meituan"),

        .init(.kimiChat, "Kimi 对话", .domestic, .conversation, .officialOnly, "https://www.kimi.com/", "Kimi Chat", "Kimi 智能助手", "月之暗面"),
        .init(.deepseekChat, "DeepSeek 对话", .domestic, .conversation, .officialOnly, "https://chat.deepseek.com/", "DeepSeek Chat", "深度求索"),
        .init(.doubao, "豆包", .domestic, .conversation, .officialOnly, "https://www.doubao.com/chat/", "Doubao Chat", "字节跳动"),
        .init(.doubaoWork, "豆包工作", .domestic, .office, .fileImport, "https://www.doubao.com/work", "豆包办公", "Doubao Work", "字节跳动"),
        .init(.qwenChat, "千问", .domestic, .conversation, .officialOnly, "https://www.qianwen.com/", "Qwen Chat", "通义千问", "阿里巴巴"),
        .init(.qwenWork, "千问办公", .domestic, .office, .fileImport, "https://qwenwork.cn/", "Qwen Work", "千文办公", "阿里办公", "阿里巴巴"),
        .init(.yuanbao, "腾讯元宝", .domestic, .conversation, .officialOnly, "https://yuanbao.tencent.com/", "Tencent Yuanbao"),
        .init(.ima, "腾讯 ima", .domestic, .office, .officialOnly, "https://ima.qq.com/", "ima.copilot", "Tencent"),
        .init(.baiduWenxin, "百度文心", .domestic, .conversation, .officialOnly, "https://wenxin.baidu.com/home", "文心一言", "文小言", "ERNIE Bot", "Baidu"),
        .init(.zhipuChat, "智谱清言", .domestic, .conversation, .officialOnly, "https://chatglm.cn/", "ChatGLM", "AgentMore", "智谱AI"),
        .init(.sparkDesk, "讯飞星火", .domestic, .conversation, .officialOnly, "https://xinghuo.xfyun.cn/", "SparkDesk", "iFlytek Spark", "科大讯飞"),
        .init(.lingguang, "蚂蚁灵光", .domestic, .conversation, .officialOnly, "https://www.lingguang.com/", "LingGuang", "Ant Group"),
        .init(.cherryStudio, "Cherry Studio", .domestic, .agent, .fileImport, "https://www.cherryai.com.cn/", "樱桃工作室"),
        .init(.chatbox, "Chatbox", .domestic, .agent, .fileImport, "https://chatboxai.app/", "Chatbox AI"),
        .init(.coze, "扣子", .domestic, .agent, .fileImport, "https://www.coze.cn/", "Coze", "字节跳动"),
        .init(.dify, "Dify", .domestic, .agent, .fileImport, "https://dify.ai/", "LangGenius"),
        .init(.jimeng, "即梦 AI", .domestic, .creative, .officialOnly, "https://jimeng.jianying.com/", "Dreamina", "剪映", "字节跳动"),
        .init(.kling, "可灵 AI", .domestic, .creative, .officialOnly, "https://klingai.kuaishou.com/", "Kling AI", "快手"),
        .init(.hailuo, "海螺 AI", .domestic, .creative, .officialOnly, "https://hailuoai.video/", "Hailuo", "MiniMax"),
        .init(.wan, "通义万相", .domestic, .creative, .officialOnly, "https://wanxiang.aliyun.com/", "Wan", "阿里巴巴"),

        .init(.codex, "Codex", .international, .coding, .local, "https://chatgpt.com/codex", "OpenAI", "Codex CLI"),
        .init(.claude, "Claude Code", .international, .coding, .local, "https://code.claude.com/", "Anthropic", "Claude CLI"),
        .init(.antigravity, "Antigravity", .international, .coding, .local, "https://antigravity.google/", "Google Antigravity"),
        .init(.gemini, "Gemini CLI", .international, .coding, .local, "https://github.com/google-gemini/gemini-cli", "Google"),
        .init(.opencode, "OpenCode", .international, .coding, .local, "https://opencode.ai/", "Open Code"),
        .init(.cursor, "Grok Build (Cursor)", .international, .coding, .local, "https://grok.com/product/build", "Cursor", "Grok CLI", "xAI", "Anysphere"),
        .init(.copilot, "GitHub Copilot", .international, .coding, .fileImport, "https://github.com/features/copilot", "微软", "Microsoft"),
        .init(.windsurf, "Devin Desktop", .international, .coding, .fileImport, "https://devin.ai/desktop", "Windsurf", "Codeium", "Cognition"),
        .init(.kiro, "Kiro", .international, .coding, .fileImport, "https://kiro.dev/", "Amazon", "AWS"),
        .init(.jetBrainsAI, "JetBrains AI Assistant", .international, .coding, .fileImport, "https://www.jetbrains.com/help/ai-assistant/about-ai-assistant.html", "JetBrains AI", "IntelliJ"),
        .init(.junie, "JetBrains Junie", .international, .coding, .fileImport, "https://www.jetbrains.com/junie/", "JetBrains AI Agent"),
        .init(.zed, "Zed", .international, .coding, .fileImport, "https://zed.dev/", "Zed AI"),
        .init(.cline, "Cline", .international, .coding, .fileImport, "https://cline.bot/", "Claude Dev"),
        .init(.kiloCode, "Kilo Code", .international, .coding, .fileImport, "https://kilo.ai/", "KiloCode"),
        .init(.aider, "Aider", .international, .coding, .fileImport, "https://aider.chat/"),
        .init(.continueDev, "Continue", .international, .coding, .fileImport, "https://www.continue.dev/", "Continue Dev"),
        .init(.amp, "Amp", .international, .coding, .fileImport, "https://ampcode.com/", "Amp Code", "Sourcegraph"),
        .init(.factoryDroid, "Factory Droid", .international, .coding, .fileImport, "https://factory.ai/", "Droid CLI"),
        .init(.augment, "Augment Code", .international, .coding, .fileImport, "https://www.augmentcode.com/", "Auggie"),
        .init(.warp, "Warp", .international, .coding, .fileImport, "https://www.warp.dev/", "Warp Terminal"),
        .init(.rooCode, "Roo Code", .international, .coding, .fileImport, "https://github.com/RooCodeInc/Roo-Code", "Roo Cline"),

        .init(.openCodeGo, "OpenCode Go", .international, .platform, .local, "https://opencode.ai/docs/console/go/", "Open Code Go", "OpenCode Console"),
        .init(.openAI, "OpenAI API", .international, .platform, .fileImport, "https://platform.openai.com/usage", "OpenAI Platform"),
        .init(.anthropic, "Anthropic API", .international, .platform, .fileImport, "https://platform.claude.com/", "Claude API", "Anthropic Console"),
        .init(.googleAIStudio, "Google AI Studio", .international, .platform, .fileImport, "https://aistudio.google.com/", "Gemini API"),
        .init(.vertexAI, "Google Vertex AI", .international, .platform, .fileImport, "https://cloud.google.com/vertex-ai", "VertexAI", "Google Cloud"),
        .init(.azureOpenAI, "Azure OpenAI", .international, .platform, .fileImport, "https://ai.azure.com/", "Microsoft Foundry", "Azure AI Foundry"),
        .init(.bedrock, "Amazon Bedrock", .international, .platform, .fileImport, "https://aws.amazon.com/bedrock/", "AWS Bedrock"),
        .init(.openRouter, "OpenRouter", .international, .platform, .fileImport, "https://openrouter.ai/activity", "Open Router"),
        .init(.xai, "xAI API", .international, .platform, .fileImport, "https://console.x.ai/", "Grok API", "x.AI", "SpaceXSI"),
        .init(.mistral, "Mistral API", .international, .platform, .fileImport, "https://mistral.ai/products/la-plateforme", "La Plateforme"),
        .init(.groq, "Groq", .international, .platform, .fileImport, "https://console.groq.com/", "GroqCloud"),
        .init(.cohere, "Cohere", .international, .platform, .fileImport, "https://dashboard.cohere.com/"),
        .init(.together, "Together AI", .international, .platform, .fileImport, "https://api.together.ai/", "Together Inference"),
        .init(.fireworks, "Fireworks AI", .international, .platform, .fileImport, "https://fireworks.ai/"),
        .init(.huggingFace, "Hugging Face", .international, .platform, .fileImport, "https://huggingface.co/", "HF Inference Providers"),
        .init(.vercelAIGateway, "Vercel AI Gateway", .international, .platform, .fileImport, "https://vercel.com/ai-gateway"),

        .init(.chatGPT, "ChatGPT", .international, .conversation, .officialOnly, "https://chatgpt.com/", "OpenAI Chat"),
        .init(.claudeChat, "Claude", .international, .conversation, .officialOnly, "https://claude.ai/", "Claude Chat", "Anthropic 对话"),
        .init(.geminiChat, "Gemini", .international, .conversation, .officialOnly, "https://gemini.google.com/", "Google Gemini Chat", "Bard"),
        .init(.grok, "Grok 对话", .international, .conversation, .fileImport, "https://grok.com/", "Grok Chat", "xAI 对话"),
        .init(.perplexity, "Perplexity", .international, .conversation, .officialOnly, "https://www.perplexity.ai/"),
        .init(.poe, "Poe", .international, .conversation, .officialOnly, "https://poe.com/", "Quora"),
        .init(.microsoft365Copilot, "Microsoft 365 Copilot", .international, .office, .officialOnly, "https://www.microsoft.com/en-us/microsoft-365-copilot", "M365 Copilot", "Office Copilot", "微软"),
        .init(.notebookLM, "NotebookLM", .international, .office, .officialOnly, "https://notebooklm.google.com/", "Google Notebook LM", "Gemini Notebook"),
        .init(.notionAI, "Notion AI", .international, .office, .officialOnly, "https://www.notion.com/product/ai"),
        .init(.manus, "Manus", .international, .agent, .officialOnly, "https://manus.im/"),
        .init(.openClaw, "OpenClaw", .international, .agent, .fileImport, "https://openclaw.ai/", "Clawdbot", "Moltbot"),
        .init(.hermes, "Hermes Agent", .international, .agent, .fileImport, "https://github.com/NousResearch/hermes-agent", "Nous Research"),
        .init(.openWebUI, "Open WebUI", .international, .agent, .fileImport, "https://openwebui.com/", "OpenWebUI"),
        .init(.lobeHub, "LobeHub", .international, .agent, .fileImport, "https://lobehub.com/", "LobeChat", "Lobe Chat"),
        .init(.ollama, "Ollama", .international, .agent, .fileImport, "https://ollama.com/", "本地模型"),
        .init(.lmStudio, "LM Studio", .international, .agent, .fileImport, "https://lmstudio.ai/", "本地模型"),
        .init(.replit, "Replit", .international, .coding, .fileImport, "https://replit.com/", "Replit Agent"),
        .init(.lovable, "Lovable", .international, .coding, .officialOnly, "https://lovable.dev/"),
        .init(.bolt, "Bolt", .international, .coding, .fileImport, "https://bolt.new/", "Bolt.new", "StackBlitz"),
        .init(.v0, "v0", .international, .coding, .fileImport, "https://v0.app/", "Vercel v0"),
        .init(.midjourney, "Midjourney", .international, .creative, .officialOnly, "https://www.midjourney.com/"),
        .init(.runway, "Runway", .international, .creative, .officialOnly, "https://runwayml.com/", "RunwayML"),
        .init(.firefly, "Adobe Firefly", .international, .creative, .officialOnly, "https://firefly.adobe.com/"),
        .init(.suno, "Suno", .international, .creative, .officialOnly, "https://suno.com/"),
        .init(.elevenLabs, "ElevenLabs", .international, .creative, .officialOnly, "https://elevenlabs.io/", "Eleven Labs"),

        .init(.trae, "TRAE（未区分版本）", .domestic, .coding, .fileImport, "https://www.trae.cn/", "Trae 旧导入", "TRAE Legacy"),
        .init(.other, "其他工具", .other, .other, .fileImport, nil, "Other", "自定义")
    ]

    static let byTool = Dictionary(uniqueKeysWithValues: entries.map { ($0.tool, $0) })
    static let importable = entries.filter(\.canImport)

    static func search(_ query: String, region: ProductRegion? = nil,
                       category: ProductCategory? = nil) -> [DirectoryProduct] {
        let words = query.split(whereSeparator: \.isWhitespace).map { fold(String($0)) }.filter { !$0.isEmpty }
        let language = AppLanguage.current
        return entries.filter { product in
            guard region == nil || product.region == region, category == nil || product.category == category else { return false }
            guard !words.isEmpty else { return true }
            let title = L10n.lookup(product.title, language: language)
            let searchText = product.searchText + " " + fold(title)
            return words.allSatisfy { searchText.contains($0) }
        }
    }

    fileprivate static func fold(_ value: String) -> String {
        let folded = value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                                   locale: Locale(identifier: "en_US_POSIX"))
        return folded.components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
    }
}

extension ToolKind {
    var product: DirectoryProduct { ProductDirectory.byTool[self]! }
}

@MainActor
final class ProductPins: ObservableObject {
    static let shared = ProductPins()
    private static let key = "tokenmini.pinnedProducts"
    private let defaults: UserDefaults
    @Published private(set) var tools: Set<ToolKind>

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.tools = Set((defaults.stringArray(forKey: Self.key) ?? []).compactMap(ToolKind.init(rawValue:)))
    }

    func toggle(_ tool: ToolKind) {
        var values = Set(defaults.stringArray(forKey: Self.key) ?? [])
        if values.contains(tool.rawValue) { values.remove(tool.rawValue) }
        else { values.insert(tool.rawValue) }
        defaults.set(values.sorted(), forKey: Self.key)
        tools = Set(values.compactMap(ToolKind.init(rawValue:)))
    }
}
