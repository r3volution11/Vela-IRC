// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import UIKit
import WebKit

/// Whether a drag across the compact layout started on something that
/// keeps its drags (`CompactPanels.keepsDrag`): a row of tabs, the
/// suggestions over the message box once they don't fit, the message box's
/// text, a YouTube or Vimeo video playing in a message. Such a drag is
/// that's, not the panels' (`CompactPanels.swipe`).
///
/// Asked once, as a drag across gets going, of what UIKit finds under
/// where the finger went down and each view it's in. Nothing is noted as
/// things scroll or move, so the messages, the tabs and their rows pay
/// nothing for it, and it finds a keeper anywhere, in a message or not.
@MainActor
final class SidewaysDragFinder {
    /// The view the drags' points are in: the probe's, behind the view
    /// with the drag.
    fileprivate weak var view: UIView?

    /// `point` is in the coordinates of the view `SidewaysDragProbe` is
    /// behind.
    func startsOnDragKeeper(at point: CGPoint) -> Bool {
        guard let view, let window = view.window else { return false }
        var hit = window.hitTest(view.convert(point, to: window), with: nil)
        while let current = hit, current !== window {
            if CompactPanels.keepsDrag(current.dragSurface) { return true }
            hit = current.superview
        }
        return false
    }
}

/// Behind a view with a drag, so `finder` can look under its points. It
/// draws nothing and takes no touches.
struct SidewaysDragProbe: UIViewRepresentable {
    let finder: SidewaysDragFinder

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        finder.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        finder.view = view
    }
}

/// The scroll views whose sideways drags are their own even when all they
/// hold fits: the rows of tabs, where a swipe along the row is for the
/// tabs however many there are, never a panel's.
@MainActor
enum SidewaysDragKeepers {
    /// Held weakly: a row that goes takes its scroll view with it.
    fileprivate static let scrollViews = NSHashTable<UIScrollView>.weakObjects()
}

extension View {
    /// In a `ScrollView`'s content: drags along that scroll view are its
    /// own, never the compact layout's panels', even when its content fits
    /// (`SidewaysDragKeepers`). One mark per scroll view, not per item.
    func keepsSidewaysDrags() -> some View {
        background(SidewaysDragKeeperMark())
    }
}

/// Finds the scroll view it's in once it's in a window, and notes it.
private struct SidewaysDragKeeperMark: UIViewRepresentable {
    final class MarkView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            var view = superview
            while let current = view, !(current is UIScrollView) { view = current.superview }
            if let scrollView = view as? UIScrollView { SidewaysDragKeepers.scrollViews.add(scrollView) }
        }
    }

    func makeUIView(context: Context) -> MarkView {
        let view = MarkView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: MarkView, context: Context) {}
}

extension UIView {
    /// What this view is to the panels' drag. Text views come before scroll
    /// views: a text view is one.
    fileprivate var dragSurface: CompactPanels.DragSurface {
        switch self {
        case let text as UITextView:
            return .text(isLive: text.isEditable || text.isSelectable)
        // Only while it's being typed in: otherwise a field, such as the
        // members' Filter, is part of its panel, which a swipe puts away.
        case let field as UITextField:
            return .text(isLive: field.isFirstResponder)
        case is WKWebView:
            return .webView
        case is UISlider:
            return .slider
        case let scrollView as UIScrollView:
            return .scrollView(
                contentWidth: scrollView.contentSize.width + scrollView.adjustedContentInset.left + scrollView.adjustedContentInset.right,
                width: scrollView.bounds.width,
                isScrollEnabled: scrollView.isScrollEnabled,
                isTabRow: SidewaysDragKeepers.scrollViews.contains(scrollView)
            )
        default:
            // Any other text being typed or selected in.
            if self is UITextInput, isFirstResponder { return .text(isLive: true) }
            return .other
        }
    }
}
#endif
