import Foundation
import TickoalaCore

func vatChecks() {
    suite("VAT return") {
        test("the quarter is found and shifted across years") {
            expectEqual(VATPeriod.containing(at("2026-02-15")).label, "Q1 2026")
            expectEqual(VATPeriod.containing(at("2026-12-31")).label, "Q4 2026")
            expectEqual(VATPeriod(year: 2026, quarter: 1).shifted(-1).label, "Q4 2025")
            expectEqual(VATPeriod(year: 2026, quarter: 4).shifted(1).label, "Q1 2027")
            expectEqual(VATPeriod(year: 2026, quarter: 1).shifted(4).label, "Q1 2027")
            expectEqual(VATPeriod(year: 2026, quarter: 2).shifted(-5).label, "Q1 2025")

            let q1 = VATPeriod(year: 2026, quarter: 1)
            expectEqual(q1.start, at("2026-01-01"))
            expectEqual(q1.end, at("2026-04-01"))
        }

        test("turnover and VAT are grouped per rate from the issued documents") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            try fixture.store.updateProfile(id: fixture.profileB.id, hourlyRateCents: 10000)
            try fixture.store.updateProfileInvoicing(
                id: fixture.profileB.id, billingAddress: "Client Street 2\n5678 CD City",
                vatNumber: "NL000000002B01", vatRatePercent: 9, poNumber: ""
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-02-10 09:00"), endedAt: at("2026-02-10 19:00"),
                status: .completed, source: .manual, note: nil
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileB.id, projectId: nil,
                startedAt: at("2026-02-11 09:00"), endedAt: at("2026-02-11 19:00"),
                status: .completed, source: .manual, note: nil
            )
            let february = Reporting.range(.month, containing: at("2026-02-10"))
            for profile in [fixture.profileA, fixture.profileB] {
                _ = try Invoicing.invoice(
                    store: fixture.store, profileId: profile.id, period: february,
                    issuedAt: at("2026-03-31 09:00")
                )
            }

            let report = try VAT.report(store: fixture.store, period: VATPeriod(year: 2026, quarter: 1))
            expectEqual(report.lines.count, 2, "one line per rate")
            let low = try expectNotNil(report.lines.first { $0.ratePercent == 9 })
            expectEqual(low.netCents, 100000, "10 hours at €100")
            expectEqual(low.vatCents, 9000, "9% of €1000")
            let high = try expectNotNil(report.lines.first { $0.ratePercent == 21 })
            expectEqual(high.netCents, 100000)
            expectEqual(high.vatCents, 21000)
            expectEqual(report.totalsByCurrency.first?.netCents, 200000)
            expectEqual(report.totalsByCurrency.first?.vatCents, 30000)
            expectEqual(report.documents.count, 2, "both documents are traceable")
        }

        test("billable expenses count towards the return") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-02-10 09:00"), endedAt: at("2026-02-10 19:00"),
                status: .completed, source: .manual, note: nil
            )
            _ = try fixture.store.createExpense(
                profileId: fixture.profileA.id, date: at("2026-02-10"), description: "Parking", amountCents: 1250
            )
            _ = try fixture.store.createExpense(
                profileId: fixture.profileA.id, date: at("2026-02-10"), description: "Private", amountCents: 5000,
                billable: false
            )
            let february = Reporting.range(.month, containing: at("2026-02-10"))
            _ = try Invoicing.invoice(
                store: fixture.store, profileId: fixture.profileA.id, period: february,
                issuedAt: at("2026-03-31 09:00")
            )

            let report = try VAT.report(store: fixture.store, period: VATPeriod(year: 2026, quarter: 1))
            let line = try expectNotNil(report.lines.first)
            expectEqual(line.netCents, 100000 + 1250, "only the billable expense counts")
            expectEqual(line.vatCents, Int((Double(101250) * 0.21).rounded()))
        }

        test("a quarter without issued documents declares nothing") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-02-10 09:00"), endedAt: at("2026-02-10 19:00"),
                status: .completed, source: .manual, note: nil
            )
            let report = try VAT.report(store: fixture.store, period: VATPeriod(year: 2026, quarter: 3))
            expect(report.lines.isEmpty, "nothing was issued in Q3")
            expect(report.totalsByCurrency.isEmpty)
        }

        test("only documents issued in the quarter count, not the hours behind them") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-02-10 09:00"), endedAt: at("2026-02-10 19:00"),
                status: .completed, source: .manual, note: nil
            )
            let february = Reporting.range(.month, containing: at("2026-02-10"))
            _ = try Invoicing.invoice(
                store: fixture.store, profileId: fixture.profileA.id, period: february,
                issuedAt: at("2026-04-02 09:00")
            )
            let q1 = try VAT.report(store: fixture.store, period: VATPeriod(year: 2026, quarter: 1))
            expect(q1.lines.isEmpty, "the invoice was issued in Q2")
            let q2 = try VAT.report(store: fixture.store, period: VATPeriod(year: 2026, quarter: 2))
            expectEqual(q2.totalsByCurrency.first?.vatCents, 21000)
        }

        test("a credit note cancels the original in the quarter it is issued") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-08-10 09:00"), endedAt: at("2026-08-10 17:00"),
                status: .completed, source: .manual, note: nil
            )
            let august = Invoicing.previousMonthRange(containing: at("2026-09-01"))
            let invoice = try Invoicing.invoice(
                store: fixture.store, profileId: fixture.profileA.id, period: august,
                issuedAt: at("2026-09-01 09:00")
            )
            _ = try Invoicing.credit(
                store: fixture.store, originalNumber: invoice.number, issuedAt: at("2026-09-20 09:00")
            )

            let q3 = try VAT.report(store: fixture.store, period: VATPeriod(year: 2026, quarter: 3))
            expect(q3.lines.isEmpty, "the original and its credit cancel out")
            expectEqual(q3.totalsByCurrency.first?.netCents ?? 0, 0)
            expectEqual(q3.totalsByCurrency.first?.vatCents ?? 0, 0)
            expectEqual(q3.documents.count, 2, "both documents stay traceable")
        }

        test("a credit issued later is booked in its own quarter") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-08-10 09:00"), endedAt: at("2026-08-10 17:00"),
                status: .completed, source: .manual, note: nil
            )
            let august = Invoicing.previousMonthRange(containing: at("2026-09-01"))
            let invoice = try Invoicing.invoice(
                store: fixture.store, profileId: fixture.profileA.id, period: august,
                issuedAt: at("2026-09-01 09:00")
            )
            _ = try Invoicing.credit(
                store: fixture.store, originalNumber: invoice.number, issuedAt: at("2026-10-05 09:00")
            )

            let q3 = try VAT.report(store: fixture.store, period: VATPeriod(year: 2026, quarter: 3))
            expectEqual(q3.totalsByCurrency.first?.vatCents, 16800, "Q3 keeps the original invoice")
            let q4 = try VAT.report(store: fixture.store, period: VATPeriod(year: 2026, quarter: 4))
            expectEqual(q4.totalsByCurrency.first?.netCents, -80000, "Q4 reverses it as negative turnover")
            expectEqual(q4.totalsByCurrency.first?.vatCents, -16800, "and negative VAT")
        }

        test("euro and dollar turnover stay in separate totals") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            try fixture.store.updateProfile(id: fixture.profileB.id, hourlyRateCents: 10000, currency: .usd)
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-02-10 09:00"), endedAt: at("2026-02-10 10:00"),
                status: .completed, source: .manual, note: nil
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileB.id, projectId: nil,
                startedAt: at("2026-02-11 09:00"), endedAt: at("2026-02-11 10:00"),
                status: .completed, source: .manual, note: nil
            )
            let february = Reporting.range(.month, containing: at("2026-02-10"))
            for profile in [fixture.profileA, fixture.profileB] {
                _ = try Invoicing.invoice(
                    store: fixture.store, profileId: profile.id, period: february,
                    issuedAt: at("2026-03-31 09:00")
                )
            }

            let report = try VAT.report(store: fixture.store, period: VATPeriod(year: 2026, quarter: 1))
            expectEqual(report.totalsByCurrency.count, 2, "one total per currency")
            expectEqual(report.totalsByCurrency.first { $0.currency == .eur }?.vatCents, 2100)
            expectEqual(report.totalsByCurrency.first { $0.currency == .usd }?.vatCents, 2100)
            expectEqual(
                report.lines.first { $0.currency == .usd }?.netCents, 10000,
                "the dollar hour never inflates the euro total"
            )
        }
    }
}
