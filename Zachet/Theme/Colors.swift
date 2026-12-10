import SwiftUI

/// Все цвета приложения. Меняй значения здесь — экраны берут цвета только отсюда.
/// Hex пишется как "#RRGGBB"; прозрачность — числом от 0 до 1.
enum Theme {

    // MARK: - Поверхности

    /// Фон всех экранов и листов (вместо системного чёрного).
    static let background = Color(hex: "#16171C")
    /// Строки списков и карточки на «Сегодня».
    static let card = Color(hex: "#212228")
    /// Кнопки и чипы, лежащие на карточке (выбор пары, модуля, тега).
    static let cardRaised = Color(hex: "#2C2E35")

    // MARK: - Текст

    /// Основной текст там, где он задан явно (обычный текст — системный белый).
    static let text = Color(hex: "#F2F2F7")
    /// Подписи, время, второстепенная информация.
    static let textSecondary = Color(hex: "#9A9BA6")
    /// Совсем бледные элементы: шевроны, прошедшие дни месяца.
    static let textTertiary = Color(hex: "#5C5E68")
    /// Текст и иконки на кнопке акцентного цвета.
    static let onAccent = Color.white

    // MARK: - Акцент

    /// Кнопки, переключатели, выбранные элементы, таб-бар, «сегодня» в календаре.
    static let accent = Color(hex: "#7C8CFF")

    // MARK: - Статусы

    /// Сдано, закрыто, гарантированная часть прогресса.
    static let good = Color(hex: "#69DB7C")
    /// Предупреждение: полублок, «не пойду», просит внимания, отметка цели.
    static let warn = Color(hex: "#FFA94D")
    /// Ошибка: блок, просрочено, пара отменена, линия «сейчас».
    static let bad = Color(hex: "#FF6B6B")
    /// Нейтральное действие («Как в расписании» в свайпе).
    static let neutral = Color(hex: "#8E8E93")
    /// Перенос пары (свайп «Перенесена»).
    static let moved = Color(hex: "#5E5CE6")

    // MARK: - Календарь

    /// Горизонтальные линии часов в дне/неделе.
    static let gridLine = Color.white.opacity(0.07)
    /// Вертикальные разделители дней.
    static let gridDivider = Color.white.opacity(0.05)
    /// Кружок выбранного дня в месяце.
    static let selectedDay = Color.white.opacity(0.15)
    /// Непрозрачность заливки пары цветом предмета.
    static let eventFill: Double = 0.28
    /// …и отменённой / пропускаемой пары.
    static let eventFillMuted: Double = 0.08

    // MARK: - Прогресс и выделение

    /// Пустая дорожка полосы «гарантированная → максимум».
    static let track = Color.white.opacity(0.08)
    /// Маркер текущей оценки на полосе и обводка выбранного цвета предмета.
    static let marker = Color.white
    /// Мягкая заливка под цветной текст (бейджи, плашки статусов).
    static let softFill: Double = 0.2
    /// Заливка выбранной кнопки (пара, модуль, тег).
    static let selectedFill: Double = 0.3
    /// Заливка и обводка карточек рисков на «Сегодня».
    static let riskFill: Double = 0.12
    static let riskStroke: Double = 0.35
    /// Тень плавающей кнопки.
    static let floatingShadow = Color.black.opacity(0.4)

    // MARK: - Цвета предметов

    static let palette = [
        "#FF6B6B", "#FFA94D", "#FFD43B", "#69DB7C", "#38D9A9",
        "#4DABF7", "#748FFC", "#B197FC", "#F783AC", "#63E6BE",
    ]

    /// Цвет оценки: ≥ цель+1 — good, ≥ цель−0.5 — warn, ниже — bad.
    static func gradeColor(_ grade: Double?, target: Double) -> Color {
        guard let grade else { return textSecondary }
        if grade >= target + 1 { return good }
        if grade >= target - 0.5 { return warn }
        return bad
    }

    /// Stable color for a name (String.hashValue is randomized per launch).
    static func colorHex(for name: String) -> String {
        var h: UInt64 = 5381
        for u in SubjectName.key(name).unicodeScalars { h = (h &* 33) &+ UInt64(u.value) }
        return palette[Int(h % UInt64(palette.count))]
    }
}

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(
            red: Double((v >> 16) & 0xFF) / 255,
            green: Double((v >> 8) & 0xFF) / 255,
            blue: Double(v & 0xFF) / 255
        )
    }
}

struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

extension View {
    func card() -> some View { modifier(CardBackground()) }

    /// Theme background behind a List / Form / ScrollView instead of the system black.
    func screenBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
    }
}
