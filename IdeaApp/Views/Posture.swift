import OSLog
import SwiftUI
import UIKit

/// How an iPhone Duo is folded, and where its fold crosses the app's window.
/// Other iPhones, and iOS before 27.1, have no hinge to read, so `fold` stays nil.
struct Posture: Equatable {
    enum Fold: Equatable {
        case closed
        case partlyOpen
        case open
    }

    /// Where the fold crosses the window, in SwiftUI's global coordinates. The
    /// Duo's big screen folds in half across its long side, so the fold runs across
    /// a window that's taller than it is wide, and down one that's wider.
    enum Crease: Equatable {
        case across(y: CGFloat)
        case down(x: CGFloat)
    }

    var fold: Fold?
    var crease: Crease?
    /// The system bar, tab bar included, runs down one side of the screen rather
    /// than along the bottom, as it does on the Duo's outer screen and its big
    /// screen held sideways.
    var hasVerticalBar = false

    /// Half open with the fold running across, like a small laptop: the top half
    /// stands up facing you and the bottom half lies flat.
    var laptopCreaseY: CGFloat? {
        guard fold == .partlyOpen, case let .across(y)? = crease else { return nil }
        return y
    }

    /// Half open like a book, with the fold running down the middle. Opened flat,
    /// the fold doesn't divide anything, so this is nil.
    var bookCreaseX: CGFloat? {
        guard fold == .partlyOpen, case let .down(x)? = crease else { return nil }
        return x
    }
}

extension EnvironmentValues {
    @Entry var posture = Posture()
}

extension View {
    /// Watches the hinge and puts the posture in the environment of everything inside.
    func readsPosture() -> some View {
        modifier(PostureModifier())
    }
}

private struct PostureModifier: ViewModifier {
    @State private var posture = Posture()

    func body(content: Content) -> some View {
        content
            .environment(\.posture, posture)
            .background {
                PostureReader(posture: $posture)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }
    }
}

private struct PostureReader: UIViewRepresentable {
    @Binding var posture: Posture

    func makeUIView(context: Context) -> PostureProbe {
        let probe = PostureProbe()
        updateUIView(probe, context: context)
        return probe
    }

    func updateUIView(_ probe: PostureProbe, context: Context) {
        let binding = $posture
        probe.onChange = { binding.wrappedValue = $0 }
    }
}

/// A blank view behind the app that watches the hinge with UIKit's
/// `UIHingeInteraction` (SwiftUI has no equivalent) and works out where the fold
/// crosses its window.
private final class PostureProbe: UIView {
    var onChange: ((Posture) -> Void)?
    private var fold: Posture.Fold?
    private var published = Posture()
    private static let log = Logger(subsystem: "com.raouh.ideas", category: "Posture")

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        if #available(iOS 27.1, *) {
            addInteraction(UIHingeInteraction { [weak self] _, update in
                guard let self else { return }
                fold = switch update.hinge?.status {
                case .closed?: .closed
                case .partiallyOpen?: .partlyOpen
                case .fullyOpen?: .open
                default: nil
                }
                publish()
            })
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        publish()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        publish()
    }

    private func publish() {
        let posture = Posture(fold: fold, crease: crease, hasVerticalBar: hasVerticalBar)
        guard posture != published else { return }
        published = posture
        Self.log.debug("Posture \(String(describing: posture))")
        // This can run during a layout pass; let it finish before SwiftUI updates.
        Task { [weak self] in self?.onChange?(posture) }
    }

    /// UIKit's trait (iOS 27.1; SwiftUI has none). Reading it during layout makes
    /// UIKit lay this view out again, and publish again, when the bar moves.
    private var hasVerticalBar: Bool {
        guard #available(iOS 27.1, *) else { return false }
        return traitCollection.verticalBarEdge != .unspecified
    }

    /// The fold sits halfway along the long side of the screen the window is on.
    private var crease: Posture.Crease? {
        guard fold == .open || fold == .partlyOpen,
              let window, let screen = window.windowScene?.screen
        else { return nil }
        let bounds = screen.bounds
        let middle = window.convert(CGPoint(x: bounds.midX, y: bounds.midY), from: screen.coordinateSpace)
        return bounds.height >= bounds.width ? .across(y: middle.y) : .down(x: middle.x)
    }
}
