import Foundation
import Testing
@testable import DateParsing

struct FrenchDateParserTests {
    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Toronto")!
        return c
    }()
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 12))! }
    func check(_ text: String, title: String, month: Int = 12, day: Int = 1, hour: Int, minute: Int = 0) throws {
        let result = FrenchDateParser(calendar: calendar).parse(text, now: now)
        #expect(result.title == title)
        #expect(result.warning == nil)
        let date = try #require(result.dueDate)
        let parts = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
        #expect(parts.month == month); #expect(parts.day == day)
        #expect(parts.hour == hour); #expect(parts.minute == minute)
    }
    @Test func requestedPhrase() throws { try check("devoir philo demain 8 heures", title: "devoir philo", hour: 8) }
    @Test func referencePhrase() throws { try check("Appeler Marc demain à 15 h", title: "Appeler Marc", hour: 15) }
    @Test func halfHour() throws { try check("Dentiste vendredi à 15 h 30", title: "Dentiste", day: 4, hour: 15, minute: 30) }
    @Test func placesRemainText() throws { try check("Acheter du lait à l’épicerie demain 8h", title: "Acheter du lait à l’épicerie", hour: 8) }
    @Test func namedDate() throws { try check("Payer le loyer le 1er décembre à 9:45", title: "Payer le loyer", hour: 9, minute: 45) }
    @Test func numericDate() throws { try check("Philo le 02/12 à 8h30", title: "Philo", day: 2, hour: 8, minute: 30) }
    @Test func afterTomorrow() throws { try check("Lire après-demain à midi", title: "Lire", day: 2, hour: 12) }
    @Test func tomorrowEvening() throws { try check("Lire demain soir", title: "Lire", hour: 18) }
    @Test func nextTime() throws { try check("Lire à 8h", title: "Lire", hour: 8) }
    @Test func tonight() throws { try check("Appeler ce soir à 8 heures du soir", title: "Appeler", month: 11, day: 30, hour: 20) }
    @Test func relativeMinutes() throws { try check("Sortir dans 20 minutes", title: "Sortir", month: 11, day: 30, hour: 12, minute: 20) }
    @Test func relativeHours() throws { try check("Four dans 2 heures", title: "Four", month: 11, day: 30, hour: 14) }
    @Test func defaultTime() throws {
        let result = FrenchDateParser(calendar: calendar).parse("Lire demain", now: now, defaultHour: 10, defaultMinute: 15)
        #expect(result.usedDefaultTime)
        #expect(calendar.component(.hour, from: try #require(result.dueDate)) == 10)
        #expect(calendar.component(.minute, from: try #require(result.dueDate)) == 15)
    }
    @Test(arguments: ["Lire demain 25h", "Lire demain 8h75", "Lire le 31/02 à 8h", "Lire aujourd'hui à 8h", "Lire dans 0 minutes", "Lire lundi demain à 8h", "Lire demain à 8h à 10h", "Lire demain 8h300", "Lire demain à 8h à 10"])
    func invalidInput(_ text: String) { #expect(FrenchDateParser(calendar: calendar).parse(text, now: now).warning != nil) }
    @Test func noDate() {
        let result = FrenchDateParser(calendar: calendar).parse("Acheter 8 pommes à Québec", now: now)
        #expect(result.title == "Acheter 8 pommes à Québec")
        #expect(result.dueDate == nil); #expect(result.warning == nil)
        #expect(!result.isAllDay)
    }
    @Test func quickTodayWorksAfterDefaultHour() throws {
        let result = FrenchDateParser(calendar: calendar).parse("Acheter du lait", now: now, fallbackToToday: true)
        #expect(result.title == "Acheter du lait")
        #expect(result.warning == nil)
        #expect(result.isAllDay)
        #expect(try #require(result.dueDate) == calendar.startOfDay(for: now))
    }
    @Test func typedDateTakesPriorityOverQuickToday() throws {
        let result = FrenchDateParser(calendar: calendar).parse("Lire demain à 8h", now: now, fallbackToToday: true)
        #expect(!result.isAllDay)
        #expect(result.warning == nil)
        #expect(calendar.component(.day, from: try #require(result.dueDate)) == 1)
    }
    @Test func quickTodayDoesNotHideInvalidTime() {
        let result = FrenchDateParser(calendar: calendar).parse("Lire à 25h", now: now, fallbackToToday: true)
        #expect(result.warning != nil)
        #expect(!result.isAllDay)
    }
    @Test func quickTodayDoesNotHideUnrecognizedDate() {
        let result = FrenchDateParser(calendar: calendar).parse("Lire dans quelques minutes", now: now, fallbackToToday: true)
        #expect(result.warning != nil)
        #expect(result.dueDate == nil)
        #expect(!result.isAllDay)
    }
    @Test func dstGap() {
        let result = FrenchDateParser(calendar: calendar).parse("Lire le 14/03/2027 à 2h30", now: now)
        #expect(result.warning != nil)
    }
    @Test func yearBoundary() throws {
        let base = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 12))!
        let result = FrenchDateParser(calendar: calendar).parse("Lire demain à 8h", now: base)
        #expect(calendar.component(.year, from: try #require(result.dueDate)) == 2027)
    }
}
