import SwiftUI

/// Horizontal single-select chips for «что будет на паре». Tapping the selected chip (or ×) clears it.
struct TagChips: View {
    @Binding var selection: EventTag?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if selection != nil {
                    Button {
                        withAnimation(.snappy) { selection = nil }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 36, height: 36)
                            .background(Theme.cardRaised, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Сбросить")
                    .transition(.scale.combined(with: .opacity))
                }
                ForEach(EventTag.allCases) { tag in
                    let on = selection == tag
                    Button {
                        withAnimation(.snappy) { selection = on ? nil : tag }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tag.icon)
                            Text(tag.title)
                        }
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background(on ? Theme.warn.opacity(Theme.softFill) : Theme.cardRaised, in: Capsule())
                            .overlay(Capsule().stroke(on ? Theme.warn : .clear, lineWidth: 1.5))
                            .foregroundStyle(on ? Theme.warn : Theme.text)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Large toggle-like button used for «Не пойду» / «Пара отменена».
struct StateButton: View {
    let title: String
    let icon: String
    let color: Color
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: isOn ? icon + ".fill" : icon)
                    .font(.title3)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(color.opacity(isOn ? 0.28 : 0.1), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(color, lineWidth: isOn ? 1.5 : 0))
            .foregroundStyle(color)
        }
        .buttonStyle(.borderless)
    }
}
