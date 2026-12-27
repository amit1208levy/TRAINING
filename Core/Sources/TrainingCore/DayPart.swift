/// The part of the day, which sets the light in the app's pictures.
public enum DayPart: String, CaseIterable, Sendable {
    case morning, noon, evening, night

    /// - Parameter hour: From 0 to 23.
    public init(hour: Int) {
        switch hour {
        case 5..<10: self = .morning
        case 10..<16: self = .noon
        case 16..<20: self = .evening
        default: self = .night
        }
    }
}
