import AppKit
import CryptoKit
import SwiftUI

/// ZOPC 官网同步的 16 款内置像素符号头像（与 ai798lab/public/avatars/builtin/sym-*.svg 逐像素一致）。
struct ZopcBuiltinAvatarSpec: Identifiable, Sendable {
    let id: String
    let label: String
    let group: String
    let bgHex: UInt32
    let fgHex: UInt32
    /// 16×16 整数像素点阵（'#' 表示前景像素，'.' 表示底色）。
    let grid: [String]
}

enum ZopcBuiltinAvatars {
    static let all: [ZopcBuiltinAvatarSpec] = [
        // 组 1 · 拓扑
        ZopcBuiltinAvatarSpec(
            id: "sym-mobius", label: "莫比乌斯", group: "拓扑", bgHex: 0x545F8C, fgHex: 0xF2EFEA,
            grid: [
                "................", "................", "................", ".......##.......",
                ".....#####......", "....######......", "....##....##....", "...###....###...",
                "...###....###...", "....##....##....", "....########....", ".....######.....",
                ".......##.......", "................", "................", "................",
            ]
        ),
        ZopcBuiltinAvatarSpec(
            id: "sym-infinity", label: "无穷", group: "拓扑", bgHex: 0x3E7159, fgHex: 0xF2EFEA,
            grid: [
                "................", "................", "................", "................",
                "................", "...###....###...", "..#####..#####..", "..##..####..##..",
                "..##..####..##..", "..#####..#####..", "...###....###...", "................",
                "................", "................", "................", "................",
            ]
        ),
        // 组 2 · 建造
        ZopcBuiltinAvatarSpec(
            id: "sym-pyramid", label: "金字塔", group: "建造", bgHex: 0xE6FD2D, fgHex: 0x1B1B1B,
            grid: [
                "................", "................", "................", "................",
                ".......##.......", ".......##.......", "......####......", ".....######.....",
                ".....######.....", "....###..###....", "...####..####...", "...##########...",
                "................", "................", "................", "................",
            ]
        ),
        ZopcBuiltinAvatarSpec(
            id: "sym-babel", label: "巴别塔", group: "建造", bgHex: 0x8A6634, fgHex: 0xF2EFEA,
            grid: [
                "................", "................", "................", ".......##.......",
                ".......##.......", "......###.......", "......####......", "......#####.....",
                ".....######.....", "....#######.....", "....########....", "....#########...",
                "...##########...", "................", "................", "................",
            ]
        ),
        // 组 3 · 路径
        ZopcBuiltinAvatarSpec(
            id: "sym-tree", label: "树", group: "路径", bgHex: 0x96574A, fgHex: 0xF2EFEA,
            grid: [
                "................", "................", "................", "......####......",
                ".....######.....", "....#######.....", "....########....", "...##########...",
                "....########....", ".....#.###.#....", ".......##.......", ".......##.......",
                "......####......", "......####......", "................", "................",
            ]
        ),
        ZopcBuiltinAvatarSpec(
            id: "sym-labyrinth", label: "迷宫", group: "路径", bgHex: 0x7E5480, fgHex: 0xF2EFEA,
            grid: [
                "................", "................", "................", "...##########...",
                "............#...", "....#######.#...", "....#.....#.#...", "....#.###.#.#...",
                "....#.#.#.#.#...", "....#.#...#.#...", "....#.#####.#...", "....#.......#...",
                "....#########...", "................", "................", "................",
            ]
        ),
        // 组 4 · 天与门
        ZopcBuiltinAvatarSpec(
            id: "sym-ring", label: "星环", group: "天与门", bgHex: 0x3D6E82, fgHex: 0xF2EFEA,
            grid: [
                "................", "................", "................", "................",
                "................", ".......##.......", "......####......", ".....######.....",
                "...##########...", "......####......", ".......##.......", "................",
                "................", "................", "................", "................",
            ]
        ),
        ZopcBuiltinAvatarSpec(
            id: "sym-arch", label: "拱门", group: "天与门", bgHex: 0x66713C, fgHex: 0xF2EFEA,
            grid: [
                "................", "................", "................", ".......##.......",
                ".....######.....", "....###..###....", "....##....##....", "....##....##....",
                "....##....##....", "....##....##....", "....##....##....", "....##....##....",
                "...##########...", "................", "................", "................",
            ]
        ),
        // 组 5 · 计时
        ZopcBuiltinAvatarSpec(
            id: "sym-hourglass", label: "沙漏", group: "计时", bgHex: 0x4A596E, fgHex: 0xF2EFEA,
            grid: [
                "................", "................", "...##########...", "....#......#....",
                "....########....", ".....######.....", "......####......", ".......##.......",
                "......#..#......", ".....#.##.#.....", "....#..##..#....", "....#.####.#....",
                "....########....", "...##########...", "................", "................",
            ]
        ),
        ZopcBuiltinAvatarSpec(
            id: "sym-eclipse", label: "日食", group: "计时", bgHex: 0x2D3532, fgHex: 0xE6FD2D,
            grid: [
                "................", "................", "......###.......", "....####........",
                "...####....#....", "...###..........", "..###...........", "..###...........",
                "..###...........", "..####.......#..", "...####....###..", "...##########...",
                "....########....", "......####......", "................", "................",
            ]
        ),
        // 组 6 · 航海
        ZopcBuiltinAvatarSpec(
            id: "sym-compass", label: "罗盘", group: "航海", bgHex: 0x356B6B, fgHex: 0xF2EFEA,
            grid: [
                "................", "................", ".......##.......", ".......##.......",
                "......####......", "......####......", "....########....", "..#####..#####..",
                "..#####..#####..", "....########....", "......####......", "......####......",
                ".......##.......", ".......##.......", "................", "................",
            ]
        ),
        ZopcBuiltinAvatarSpec(
            id: "sym-lighthouse", label: "灯塔", group: "航海", bgHex: 0x9B4A3C, fgHex: 0xF2EFEA,
            grid: [
                "................", "................", ".......##.......", "..##..####..##..",
                ".###..#..#..###.", "..##..####..##..", ".....######.....", "......####......",
                "......#..#......", ".....######.....", ".....######.....", "....###..###....",
                "....###..###....", "...##########...", "................", "................",
            ]
        ),
        // 组 7 · 器物
        ZopcBuiltinAvatarSpec(
            id: "sym-key", label: "钥匙", group: "器物", bgHex: 0x7B5E42, fgHex: 0xF2EFEA,
            grid: [
                "................", "................", "................", "................",
                "...###..........", "..##.##.........", "..#...#.........", "..#...########..",
                "..#...########..", "..##.##..#..##..", "...###...#..##..", ".............#..",
                "................", "................", "................", "................",
            ]
        ),
        ZopcBuiltinAvatarSpec(
            id: "sym-scale", label: "天平", group: "器物", bgHex: 0x5E548E, fgHex: 0xF2EFEA,
            grid: [
                "................", "................", "................", ".......##.......",
                "...######.......", "...#...######...", "..#.#..##...#...", ".#####.##..#.#..",
                "..###..##.#####.", ".......##..###..", ".......##.......", "......####......",
                "....########....", "................", "................", "................",
            ]
        ),
        // 组 8 · 信号
        ZopcBuiltinAvatarSpec(
            id: "sym-prism", label: "棱镜", group: "信号", bgHex: 0xF2EFEA, fgHex: 0x1B1B1B,
            grid: [
                "................", "................", "................", ".......##.......",
                "......####......", ".....##..##.....", "....##....##.##.", ".####......##...",
                "...##......####.", "...##......##...", "..##........###.", "..############..",
                "..############..", "................", "................", "................",
            ]
        ),
        ZopcBuiltinAvatarSpec(
            id: "sym-wave", label: "脉冲", group: "信号", bgHex: 0x3A4E3C, fgHex: 0xF2EFEA,
            grid: [
                "................", "................", "................", ".......##.......",
                ".......##.......", "....##.##.##....", "....##.##.##....", ".##.##.##.##.##.",
                ".##.##.##.##.##.", "....##.##.##....", "....##.##.##....", ".......##.......",
                ".......##.......", "................", "................", "................",
            ]
        ),
    ]

    static let byId: [String: ZopcBuiltinAvatarSpec] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func spec(for avatarRef: String?) -> ZopcBuiltinAvatarSpec? {
        guard let avatarRef else { return nil }
        return byId[avatarRef]
    }
}

private extension Color {
    init(hex24: UInt32) {
        self.init(
            red: Double((hex24 >> 16) & 0xFF) / 255.0,
            green: Double((hex24 >> 8) & 0xFF) / 255.0,
            blue: Double(hex24 & 0xFF) / 255.0
        )
    }
}

/// 像素符号头像原生 Canvas 渲染（零外网依赖、任意 DPI 锐利边缘）。
struct ZopcPixelAvatarCanvas: View {
    let spec: ZopcBuiltinAvatarSpec

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex24: spec.bgHex)))
            let cellW = size.width / 16.0
            let cellH = size.height / 16.0
            let fg = Color(hex24: spec.fgHex)
            var path = Path()
            for (r, row) in spec.grid.enumerated() {
                for (c, ch) in row.enumerated() where ch == "#" {
                    path.addRect(CGRect(
                        x: (CGFloat(c) * cellW).rounded(.down),
                        y: (CGFloat(r) * cellH).rounded(.down),
                        width: ceil(cellW),
                        height: ceil(cellH)
                    ))
                }
            }
            context.fill(path, with: .color(fg))
        }
    }
}

/// 统一头像展示：内置 16 款像素符号 → 自定义上传图 → 隐私打码占位 / 首字降级。
struct ZopcAvatarView: View {
    let avatarRef: String?
    let avatarUrl: String?
    var fallbackText: String = "Z"
    var isMember: Bool = false
    var masked: Bool = false
    var size: CGFloat = 32
    var accent: Color = Prism.mint
    var border: Color = Prism.line

    var body: some View {
        Group {
            if masked {
                ZStack {
                    Prism.panelHi
                    Text("＊")
                        .font(.system(size: max(11, size * 0.38), weight: .semibold))
                        .foregroundStyle(Prism.faint)
                }
            } else if let spec = ZopcBuiltinAvatars.spec(for: avatarRef) {
                ZopcPixelAvatarCanvas(spec: spec)
            } else if let raw = avatarUrl, let url = URL(string: raw) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        fallbackBadge
                    }
                }
            } else {
                fallbackBadge
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(
            Circle().strokeBorder(
                isMember && !masked ? accent : border,
                lineWidth: isMember && !masked ? 1.5 : 1
            )
        )
    }

    private var fallbackBadge: some View {
        ZStack {
            Prism.panelHi
            Text(String(fallbackText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased())
                .font(.system(size: max(11, size * 0.4), weight: .bold))
                .foregroundStyle(isMember ? accent : Prism.silver)
        }
    }
}

/// 自定义头像预处理：居中裁切为正方形、缩放到 ZOPC 后端契约要求的 512×512 PNG，并计算 SHA-256。
enum ZopcAvatarImageProcessor {
    struct ProcessedAvatar: Sendable {
        let pngData: Data
        let sha256Hex: String
        let width: Int
        let height: Int
        let mime: String
    }

    enum ProcessingError: LocalizedError {
        case unreadableImage
        case encodeFailed
        case tooLarge

        var errorDescription: String? {
            switch self {
            case .unreadableImage: return L10n.text("无法读取所选图片，请选择 PNG、JPG 或 WebP 文件")
            case .encodeFailed: return L10n.text("图片处理失败，请换一张图片重试")
            case .tooLarge: return L10n.text("处理后的图片超过 4 MB 上限")
            }
        }
    }

    static func processSquare512PNG(from data: Data) throws -> ProcessedAvatar {
        guard let source = NSImage(data: data),
              let cgImage = source.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw ProcessingError.unreadableImage
        }
        let side = min(cgImage.width, cgImage.height)
        guard side > 0 else { throw ProcessingError.unreadableImage }
        let cropRect = CGRect(
            x: (cgImage.width - side) / 2,
            y: (cgImage.height - side) / 2,
            width: side,
            height: side
        )
        guard let cropped = cgImage.cropping(to: cropRect) else {
            throw ProcessingError.encodeFailed
        }

        let targetSize = 512
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: targetSize,
            pixelsHigh: targetSize,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw ProcessingError.encodeFailed
        }
        rep.size = NSSize(width: targetSize, height: targetSize)

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            let dest = CGRect(x: 0, y: 0, width: targetSize, height: targetSize)
            ctx.cgContext.draw(cropped, in: dest)
        }
        NSGraphicsContext.restoreGraphicsState()

        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            throw ProcessingError.encodeFailed
        }
        guard pngData.count <= 4 * 1024 * 1024 else {
            throw ProcessingError.tooLarge
        }
        let digest = SHA256.hash(data: pngData)
        let sha256Hex = digest.map { String(format: "%02x", $0) }.joined()
        return ProcessedAvatar(
            pngData: pngData,
            sha256Hex: sha256Hex,
            width: targetSize,
            height: targetSize,
            mime: "image/png"
        )
    }
}
