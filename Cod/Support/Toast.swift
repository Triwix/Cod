import SwiftUI
import UIKit

struct Toast: Equatable, Identifiable {
    enum Kind: Equatable {
        case success
        case failure
        case info

        var systemImage: String {
            switch self {
            case .success: return "checkmark.circle.fill"
            case .failure: return "exclamationmark.triangle.fill"
            case .info: return "info.circle.fill"
            }
        }

        var tint: Color {
            switch self {
            case .success: return .green
            case .failure: return .orange
            case .info: return .blue
            }
        }
    }

    let id = UUID()
    var kind: Kind = .success
    var title: String
    var detail: String?

    static func success(_ title: String, _ detail: String? = nil) -> Toast {
        Toast(kind: .success, title: title, detail: detail)
    }

    static func failure(_ title: String, _ detail: String? = nil) -> Toast {
        Toast(kind: .failure, title: title, detail: detail)
    }

    static func info(_ title: String, _ detail: String? = nil) -> Toast {
        Toast(kind: .info, title: title, detail: detail)
    }
}

struct ToastView: View {
    let toast: Toast

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: toast.kind.systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(toast.kind.tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(toast.title)
                    .font(.subheadline.weight(.semibold))
                if let detail = toast.detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.22), radius: 14, y: 5)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Presents a transient toast at the top of the screen, or at the bottom
    /// where the top holds a Close button it would cover.
    func toast(_ toast: Binding<Toast?>, edge: VerticalEdge = .top) -> some View {
        overlay(alignment: edge == .top ? .top : .bottom) {
            if let current = toast.wrappedValue {
                ToastView(toast: current)
                    .padding(edge == .top ? .top : .bottom, 8)
                    .padding(.horizontal, 12)
                    .transition(.move(edge: edge == .top ? .top : .bottom).combined(with: .opacity))
                    .id(current.id)
                    .task(id: current.id) {
                        UIAccessibility.post(notification: .announcement, argument: [current.title, current.detail].compactMap { $0 }.joined(separator: ". "))
                        try? await Task.sleep(nanoseconds: current.kind == .failure ? 6_000_000_000 : 3_000_000_000)
                        // A cancelled old toast must never dismiss a newer one.
                        guard !Task.isCancelled, toast.wrappedValue?.id == current.id else { return }
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            toast.wrappedValue = nil
                        }
                    }
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: toast.wrappedValue)
    }
}
