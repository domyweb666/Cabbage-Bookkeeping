#if DEBUG
import FinanceCore
import SwiftUI

/// 樣張：C 館，示範的第 33 天（MuseumDemo.mid）。只給多米看畫風，上下兩張卡片的數字和字照草稿抄，沒有接存檔。
/// 帶 -museumSample 0（淺海館）或 1（珊瑚館）打開，Debug 版才有。多加 -museumStill 停住不動。
struct MuseumSampleView: View {
    /// 啟動參數有帶才是樣張。
    static var hall: Int? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let at = arguments.firstIndex(of: "-museumSample"), at + 1 < arguments.count else { return nil }
        return Int(arguments[at + 1]).map { min(1, max(0, $0)) }
    }

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hall = Self.hall ?? 0
    @State private var camera = MuseumCamera()
    @State private var hudBottom: CGFloat = 0
    @State private var dockHeight: CGFloat = 0
    private static let state: MuseumState = {
        let content = MuseumDemo.mid.content(today: MuseumDemo.today, days: Days.local)
        return content.state.museum ?? MuseumState()
    }()

    private let isStill = ProcessInfo.processInfo.arguments.contains("-museumStill")

    /// 卡片離畫面邊。
    private static let edge: CGFloat = 12
    private static let dockRadius: CGFloat = 32

    private struct Frame: Equatable {
        let size: CGSize
        let top: CGFloat
        let bottom: CGFloat
        let hall: Int
    }

    var body: some View {
        GeometryReader { outer in
            let top = outer.safeAreaInsets.top
            GeometryReader { screen in
                let frame = Frame(
                    size: screen.size, top: hudBottom, bottom: dockHeight + Self.edge, hall: hall
                )
                let home = MuseumCamera.home(
                    hall: hall, size: frame.size, top: frame.top, bottom: frame.bottom
                )
                ZStack(alignment: .top) {
                    if MuseumScene.isAvailable {
                        MuseumCanvas(
                            state: Self.state, camera: $camera, fit: home.zoom, isNight: scheme == .dark,
                            isMoving: !(isStill || reduceMotion), onTap: { _ in }
                        )
                        labels(size: screen.size)
                    } else {
                        Text("這台裝置開不了立體畫面").frame(maxHeight: .infinity)
                    }
                    hud
                        .padding(.top, top)
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { hudBottom = $0 })
                    dock
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { dockHeight = $0 })
                        .padding(Self.edge)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .onChange(of: frame, initial: true) { camera = home }
            }
            .ignoresSafeArea()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("museum-sample")
    }

    // MARK: 標籤

    private struct Tag {
        let text: String
        var popularity: Int?
        var isStar = false
    }

    private static let spots = MuseumScene.spots(state)

    /// 照缸位的編號排，跟 spots 一樣多。
    private static let tags: [Tag] = {
        let each = MuseumIncome.popularities(state)
        return state.sites.enumerated().map { site, tank in
            guard let tank else { return Tag(text: "蓋一缸") }
            return Tag(text: Words.Museum.tank(tank.kind), popularity: each[site], isStar: site == state.star)
        }
    }()

    private func labels(size: CGSize) -> some View {
        let sites = Self.spots
        let first = min(hall, Self.state.halls - 1) * 6
        return PinnedLayout {
            ForEach(0..<6, id: \.self) { index in
                let site = sites[first + index]
                let tag = Self.tags[first + index]
                pill(tag)
                    .layoutValue(key: PinnedPoint.self, value: camera.place(
                        site.hasTank
                            ? SIMD3(site.x + site.w * 0.22, 0, site.z + site.d / 2)
                            : SIMD3(site.x, 0.05, site.z),
                        in: size
                    ))
                if index < 5, site.hasTank, sites[first + index + 1].hasTank {
                    let next = sites[first + index + 1]
                    Text("+10%")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(domyLight: 0x24785C, domyDark: 0x4CC29B))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .modifier(Lifted(
                            fill: Color(domyLight: 0xE3F1EB, domyDark: 0x163228), shape: .rect(cornerRadius: 8)
                        ))
                        .layoutValue(key: PinnedPoint.self, value: camera.place(
                            index == 2
                                ? SIMD3(site.x + 1.9, 0.1, (site.z + next.z) / 2)
                                : SIMD3((site.x + next.x) / 2, 1.95, site.z),
                            in: size
                        ))
                        .layoutValue(key: PinnedInside.self, value: false)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func pill(_ tag: Tag) -> some View {
        let isEmpty = tag.popularity == nil
        let ink = tag.isStar ? Theme.onAccent : isEmpty ? Theme.onAccentSoft : Theme.primaryText
        return HStack(spacing: Gap.tight) {
            Text(tag.text).font(.subheadline.weight(.semibold))
            if let popularity = tag.popularity {
                Text("人氣").font(.footnote.weight(.medium))
                    .foregroundStyle(tag.isStar ? Theme.onAccent : Theme.secondaryText)
                Text("\(popularity)").font(.subheadline.weight(.semibold))
            }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .modifier(Lifted(
            fill: tag.isStar ? Theme.accentFill : isEmpty ? Theme.accentSoft : Theme.card, shape: .capsule
        ))
        .fixedSize()
    }

    // MARK: 上面

    private var hud: some View {
        VStack(spacing: Gap.item) {
            HStack(spacing: Gap.item) {
                Image(systemName: "chevron.left")
                    .font(.headline)
                    .foregroundStyle(Theme.primaryText)
                    .frame(width: Metric.touch, height: Metric.touch)
                    .modifier(Lifted(fill: Theme.card, shape: .circle))
                HStack(spacing: 0) {
                    tab("淺海館", index: 0)
                    tab("珊瑚館", index: 1)
                    Label("洄游館", systemImage: "lock.fill")
                        .labelStyle(Tight())
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, Gap.tight)
                .frame(height: Metric.touch)
                .modifier(Lifted(fill: Theme.card, shape: .capsule))
            }
            HStack(spacing: 0) {
                purse("Museum-ticket", 61, "門票")
                Spacer(minLength: Gap.tight)
                purse("Museum-food", 6, "海藻")
                Spacer(minLength: Gap.tight)
                purse("Museum-ride", 3, "礁石")
                Spacer(minLength: Gap.tight)
                purse("Museum-fun", 1, "珊瑚")
                Spacer(minLength: Gap.tight)
                purse("Museum-shop", 0, "貝殼")
                Spacer(minLength: Gap.tight)
                purse("Museum-any", 0, "自選材料")
            }
            .padding(.horizontal, 14)
            .frame(height: Metric.touch)
            .modifier(Lifted(fill: Theme.card, shape: .capsule))
        }
        .padding(.horizontal, Gap.cardPad)
    }

    private func tab(_ name: String, index: Int) -> some View {
        Button { hall = index } label: {
            Text(name)
                .font(.subheadline.weight(hall == index ? .semibold : .regular))
                .foregroundStyle(hall == index ? Theme.onAccent : Theme.primaryText)
                .frame(maxWidth: .infinity)
                .frame(height: Metric.buttonCompact)
                .background(hall == index ? Theme.accentFill : .clear, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("museum-hall-\(index)")
    }

    private func purse(_ icon: String, _ count: Int, _ name: String) -> some View {
        HStack(spacing: Gap.tight) {
            Image(icon).resizable().frame(width: 26, height: 26).opacity(count == 0 ? 0.4 : 1)
            Text("\(count)")
                .font(.headline.weight(count == 0 ? .medium : .semibold))
                .monospacedDigit()
                .foregroundStyle(count == 0 ? Theme.secondaryText : Theme.primaryText)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(count)")
    }

    // MARK: 下面的卡片

    private var dock: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            HStack(spacing: Gap.group) {
                VStack(alignment: .leading, spacing: Gap.tight) {
                    Text("今天校外教學要來").font(.headline).foregroundStyle(Theme.primaryText)
                    Text("想看一缸裡有 3 種魚。").font(.subheadline).foregroundStyle(Theme.secondaryText)
                }
                Spacer(minLength: 0)
                Text("換招牌")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.onAccentSoft)
                    .padding(.horizontal, 14)
                    .frame(height: Metric.touch)
                    .background(Theme.accentSoft, in: .capsule)
            }
            Text("招牌沒對上")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color(domyLight: 0x9C4A08, domyDark: 0xF2A65A))
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Color(domyLight: 0xFCEBDD, domyDark: 0x3D2A18), in: .rect(cornerRadius: 10))
            Theme.separator.frame(height: Metric.hairline)
            Text("收 51 張門票")
                .font(.headline)
                .foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity)
                .frame(height: Metric.button)
                .background(Theme.accentFill, in: .capsule)
        }
        .padding(Gap.cardPad)
        .modifier(Lifted(fill: Theme.card, shape: .rect(cornerRadius: Self.dockRadius)))
    }

    private struct Tight: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: Gap.tight) {
                configuration.icon.font(.caption2)
                configuration.title
            }
        }
    }

    /// 浮在館上面的一塊：底色、影子，晚上多一圈細框。
    /// 影子只給底色；掛在整塊外面，裡面的字和小按鈕也會各長一圈影子。
    private struct Lifted<S: InsettableShape>: ViewModifier {
        @Environment(\.colorScheme) private var scheme
        let fill: Color
        let shape: S

        func body(content: Content) -> some View {
            content.background {
                shape.fill(fill)
                    .shadow(
                        color: Color(domyLight: 0x0A2F3A, domyDark: 0x000000).opacity(scheme == .dark ? 0.4 : 0.25),
                        radius: 5, y: 2
                    )
                    .overlay {
                        if scheme == .dark {
                            shape.strokeBorder(Color.white.opacity(0.1), lineWidth: Metric.hairline)
                        }
                    }
            }
        }
    }
}

// MARK: - 照場景的位置擺標籤

private struct PinnedPoint: LayoutValueKey {
    static let defaultValue = CGPoint.zero
}

/// 靠近畫面邊時要不要推進來。
private struct PinnedInside: LayoutValueKey {
    static let defaultValue = true
}

private struct PinnedLayout: Layout {
    private static let margin: CGFloat = 8
    private static let reach: CGFloat = 40

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            var point = view[PinnedPoint.self]
            let half = view.sizeThatFits(.unspecified).width / 2 + Self.margin
            if view[PinnedInside.self], point.x > -Self.reach, point.x < bounds.width + Self.reach {
                point.x = max(half, min(bounds.width - half, point.x))
            }
            view.place(
                at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), anchor: .center,
                proposal: .unspecified
            )
        }
    }
}
#endif
