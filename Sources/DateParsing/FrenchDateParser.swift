import Foundation

public struct ParsedReminder: Sendable {
    public var title: String
    public var dueDate: Date?
    public var warning: String?
    public var usedDefaultTime: Bool
    public var isAllDay: Bool = false
}

/// Deliberately bounded French grammar: an unsupported date stays visible in the title.
public struct FrenchDateParser: Sendable {
    public var calendar: Calendar
    public init(calendar: Calendar = .current) { self.calendar = calendar }

    public func parse(_ input: String, now: Date = Date(), defaultHour: Int = 9,
                      defaultMinute: Int = 0, fallbackToToday: Bool = false) -> ParsedReminder {
        var text = input
        var day: Date?
        var hour: Int?
        var minute = 0
        var warning: String?
        var usedDefault = false
        var explicitDay = false
        func matches(_ pattern: String) -> [NSTextCheckingResult] {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
            return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        }
        func group(_ match: NSTextCheckingResult, _ n: Int) -> String {
            guard let range = Range(match.range(at: n), in: text) else { return "" }
            return String(text[range])
        }
        func remove(_ match: NSTextCheckingResult) {
            if let range = Range(match.range, in: text) { text.removeSubrange(range) }
        }
        func result(_ date: Date?) -> ParsedReminder {
            let title = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return ParsedReminder(title: title, dueDate: date, warning: warning, usedDefaultTime: usedDefault)
        }
        let relative = #"\bdans\s+(\d+)\s*(minutes?|min|heures?|h|jours?|semaines?)\b"#
        if let m = matches(relative).first {
            let amount = Int(group(m, 1)) ?? 0
            let unit = group(m, 2).lowercased()
            let component: Calendar.Component = unit.hasPrefix("m") ? .minute : unit.hasPrefix("h") ? .hour : unit.hasPrefix("s") ? .weekOfYear : .day
            guard amount > 0, amount <= 100_000,
                  let date = calendar.date(byAdding: component, value: amount, to: now) else {
                warning = "Le délai doit être un nombre positif valide."
                return result(nil)
            }
            remove(m)
            if matches(#"\b(demain|aujourd['’]hui|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche)\b|\d\s*(?:h|heures?|:)"#).isEmpty == false {
                warning = "Plusieurs indications de date ou d’heure : simplifie la phrase."
            }
            return result(date)
        }
        if let m = matches(#"\b(apr[èe]s[- ]demain|demain|aujourd['’]hui|ce\s+soir|ce\s+matin|cet\s+apr[èe]s-midi)\b(?:\s+(matin|soir|apr[èe]s-midi)\b)?"#).first {
            let word = group(m, 1).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_CA"))
            let offset = word.hasPrefix("apres") ? 2 : word == "demain" ? 1 : 0
            day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))
            if word == "ce soir" { hour = 18 }
            if word == "ce matin" { hour = 9 }
            if word == "cet apres-midi" { hour = 14 }
            let period = group(m, 2).lowercased()
            if period == "matin" { hour = 9 }
            if period == "soir" { hour = 18 }
            if period.hasPrefix("apr") { hour = 14 }
            explicitDay = true
            remove(m)
        } else if let m = matches(#"\b(lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche)(?:\s+(prochain))?\b"#).first {
            let weekdays = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"]
            let target = (weekdays.firstIndex(of: group(m, 1).lowercased()) ?? 0) + 1
            var offset = (target - calendar.component(.weekday, from: now) + 7) % 7
            if offset == 0 { offset = 7 }
            day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))
            explicitDay = true
            remove(m)
        } else if let m = matches(#"\b(?:le\s+)?(\d{1,2})[/-](\d{1,2})(?:[/-](\d{4}))?\b"#).first {
            let d = Int(group(m, 1)) ?? 0
            let mo = Int(group(m, 2)) ?? 0
            let givenYear = Int(group(m, 3))
            var year = givenYear ?? calendar.component(.year, from: now)
            func makeDate(_ y: Int) -> Date? {
                guard let date = calendar.date(from: DateComponents(year: y, month: mo, day: d)),
                      calendar.component(.month, from: date) == mo,
                      calendar.component(.day, from: date) == d else { return nil }
                return date
            }
            day = makeDate(year)
            if givenYear == nil, let date = day, date < calendar.startOfDay(for: now) {
                year += 1; day = makeDate(year)
            }
            guard day != nil else { warning = "Cette date n’existe pas."; return result(nil) }
            explicitDay = true
            remove(m)
        } else if let m = matches(#"\b(?:le\s+)?(\d{1,2})(?:er)?\s+(janvier|f[ée]vrier|mars|avril|mai|juin|juillet|ao[uû]t|septembre|octobre|novembre|d[ée]cembre)(?:\s+(\d{4}))?\b"#).first {
            let months = ["janvier", "fevrier", "mars", "avril", "mai", "juin", "juillet", "aout", "septembre", "octobre", "novembre", "decembre"]
            let monthName = group(m, 2).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_CA"))
            let mo = (months.firstIndex(of: monthName) ?? 0) + 1
            let d = Int(group(m, 1)) ?? 0
            let givenYear = Int(group(m, 3))
            var year = givenYear ?? calendar.component(.year, from: now)
            func makeDate(_ y: Int) -> Date? {
                guard let date = calendar.date(from: DateComponents(year: y, month: mo, day: d)),
                      calendar.component(.month, from: date) == mo,
                      calendar.component(.day, from: date) == d else { return nil }
                return date
            }
            day = makeDate(year)
            if givenYear == nil, let date = day, date < calendar.startOfDay(for: now) { year += 1; day = makeDate(year) }
            guard day != nil else { warning = "Cette date n’existe pas."; return result(nil) }
            explicitDay = true
            remove(m)
        }
        if let m = matches(#"(?<!\w)(?:[àa]\s+)?(\d{1,2})\s*(?:heures?|h|:)\s*(\d{1,2})?(?!\d)(?:\s*(?:du\s+)?(matin|soir|apr[èe]s-midi))?\b"#).first {
            let h = Int(group(m, 1)) ?? -1
            minute = Int(group(m, 2)) ?? 0
            guard (0...23).contains(h), (0...59).contains(minute) else {
                warning = "L’heure doit être comprise entre 0:00 et 23:59."
                return result(nil)
            }
            hour = h
            let period = group(m, 3).lowercased()
            if !period.isEmpty {
                guard (1...12).contains(h) else { warning = "Avec matin ou soir, utilise une heure entre 1 et 12."; return result(nil) }
                if period != "matin", h < 12 { hour = h + 12 }
                if period == "matin", h == 12 { hour = 0 }
            }
            remove(m)
        } else if let m = matches(#"\b(?:[àa]\s+)?(midi|minuit)\b"#).first {
            hour = group(m, 1).lowercased() == "midi" ? 12 : 0
            remove(m)
        } else if let m = matches(#"\b[àa]\s+(\d{1,2})(?:\s+(?:du\s+)?(matin|soir|apr[èe]s-midi))?\b"#).first {
            let h = Int(group(m, 1)) ?? -1
            guard (0...23).contains(h) else { warning = "Cette heure n’est pas valide."; return result(nil) }
            hour = h
            let period = group(m, 2).lowercased()
            if !period.isEmpty {
                guard (1...12).contains(h) else { warning = "Avec matin ou soir, utilise une heure entre 1 et 12."; return result(nil) }
                if period != "matin", h < 12 { hour = h + 12 }
                if period == "matin", h == 12 { hour = 0 }
            }
            remove(m)
        }
        guard day != nil || hour != nil else {
            if !matches(#"\b(dans|demain|aujourd['’]hui|prochain|[àa]\s+\d)|\d\s*(?:h|:)"#).isEmpty {
                warning = "Date ou heure non reconnue. Essaie « demain à 8 h »."
            }
            var parsed = result(fallbackToToday && warning == nil ? calendar.startOfDay(for: now) : nil)
            parsed.isAllDay = parsed.dueDate != nil
            return parsed
        }
        if hour == nil { hour = defaultHour; minute = defaultMinute; usedDefault = true }
        guard let date = calendar.date(bySettingHour: hour ?? defaultHour, minute: minute, second: 0,
                                       of: day ?? calendar.startOfDay(for: now)),
              calendar.component(.hour, from: date) == hour,
              calendar.component(.minute, from: date) == minute else {
            warning = "Cette heure n’existe pas ce jour-là (changement d’heure)."
            return result(nil)
        }
        var due = date
        if due <= now, !explicitDay {
            due = calendar.date(byAdding: .day, value: 1, to: due) ?? due
        } else if due <= now {
            warning = "Cette date est déjà passée. Modifie-la avant de créer le rappel."
        }
        if !matches(#"\b(demain|aujourd['’]hui|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|dans)\b|[àa]\s+\d|\d\s*(?:h|heures?|:)"#).isEmpty {
            warning = "Plusieurs indications de date ou d’heure : simplifie la phrase."
        }
        return result(due)
    }
}
