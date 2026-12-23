import Foundation
import TickoalaCore

func featureChecks() {
    suite("Product advice fixes") {
        test("an expired retainer stays off the regular invoice") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            try fixture.store.setRetainer(
                profileId: fixture.profileA.id, description: "Support",
                amountCents: 25000, endsAt: at("2026-11-30")
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-12-10 09:00"), endedAt: at("2026-12-10 10:00"),
                status: .completed, source: .manual, note: nil
            )
            let december = Reporting.range(.month, containing: at("2026-12-15"))
            let invoice = try Invoicing.invoice(
                store: fixture.store, profileId: fixture.profileA.id, period: december
            )
            expect(invoice.lines.allSatisfy { $0.label != "Support" }, "no expired retainer line: \(invoice.lines)")
            expectEqual(invoice.subtotalCents, 10000, "only the hour")

            let november = Reporting.range(.month, containing: at("2026-11-15"))
            let previous = try Invoicing.draft(
                store: fixture.store, profileId: fixture.profileA.id, period: november
            )
            expect(previous.lines.contains { $0.label == "Support" && $0.amountCents == 25000 },
                   "the last covered month still has it")
        }

        test("a quarterly retainer only lands in its billing month on the regular invoice") {
            let fixture = try Fixture()
            try fixture.store.setRetainer(
                profileId: fixture.profileA.id, description: "Quarterly",
                amountCents: 90000, recurrence: .quarterly
            )
            let january = try Invoicing.draft(
                store: fixture.store, profileId: fixture.profileA.id,
                period: Reporting.range(.month, containing: at("2026-01-15"))
            )
            let february = try Invoicing.draft(
                store: fixture.store, profileId: fixture.profileA.id,
                period: Reporting.range(.month, containing: at("2026-02-15"))
            )
            expect(january.lines.contains { $0.label == "Quarterly" }, "January bills")
            expect(february.lines.allSatisfy { $0.label != "Quarterly" }, "February does not bill the retainer")
        }

        test("the concept breakdown explains recorded time, pause, rounding, price and blocks") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            try fixture.store.updateBreakRule(
                profileId: fixture.profileA.id, rule: BreakRule(enabled: true, minutes: 30, thresholdMinutes: 30)
            )
            try fixture.store.updateBillingRules(
                profileId: fixture.profileA.id,
                rules: BillingRules(roundingMinutes: 15, roundUp: true)
            )
            let entry = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-08-10 09:00"), endedAt: at("2026-08-10 10:10"),
                status: .completed, source: .manual, note: nil
            )
            let draft = try Invoicing.draft(
                store: fixture.store, profileId: fixture.profileA.id,
                period: Reporting.range(.month, containing: at("2026-08-15"))
            )
            let item = try expectNotNil(draft.breakdowns.first)
            expectEqual(item.recordedSeconds, 70 * 60)
            expectEqual(item.breakSeconds, 30 * 60)
            expectEqual(item.netSeconds, 40 * 60)
            expectEqual(item.roundedSeconds, 45 * 60)
            expectEqual(item.invoicedSeconds, 45 * 60)
            expectEqual(item.hourlyRateCents, 10000)
            expectEqual(item.amountCents, 7500)
            expectEqual(item.entryIds, [entry.id])
            expect(item.hasDeviation, "pause and rounding are highlighted")
            expectEqual(draft.subtotalCents, 7500)
        }

        test("fixed preview leaves the invoice number counter untouched") {
            let fixture = try Fixture()
            try fixture.store.setRetainer(
                profileId: fixture.profileA.id, description: "Support", amountCents: 100000
            )
            let period = Reporting.range(.month, containing: at("2026-01-15"))
            let before = try fixture.store.invoiceSettings().nextInvoiceNumber
            let preview = try expectNotNil(
                try Invoicing.fixedInvoicePreview(
                    store: fixture.store, profileId: fixture.profileA.id, period: period
                )
            )
            expectEqual(preview.number, "CONCEPT")
            expectEqual(try fixture.store.invoiceSettings().nextInvoiceNumber, before)
            expectEqual(try fixture.store.issuedInvoices().count, 0)
        }
    }

    suite("Non-billable work and effective rate") {
        test("not-billable work stays in the week but not on the invoice") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-08-10 09:00"), endedAt: at("2026-08-10 17:00"),
                status: .completed, source: .manual, note: nil
            )
            let internalWork = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-08-11 09:00"), endedAt: at("2026-08-11 11:00"),
                status: .completed, source: .manual, billable: false, note: "Internal"
            )
            expect(!internalWork.billable, "stored as not billable")

            let period = Reporting.range(.month, containing: at("2026-08-15"))
            let report = try Reporting.report(
                store: fixture.store, range: period, profileId: fixture.profileA.id
            )
            expectEqual(report.total, 10 * 3600, "the workweek still counts both blocks")
            expectEqual(report.nonBillableSeconds, 2 * 3600)
            expectEqual(report.amountCents(in: .eur), 80000, "only 8 billable hours")
            let total = try expectNotNil(report.byProfile.first)
            expectEqual(total.nonBillableSeconds, 2 * 3600)
            expectEqual(total.effectiveRateCents, 8000, "€800 over 10 actual hours = €80/h")

            let draft = try Invoicing.draft(
                store: fixture.store, profileId: fixture.profileA.id, period: period
            )
            expectEqual(draft.subtotalCents, 80000, "not-billable block is left off")
            expectEqual(draft.nonBillableSeconds, 2 * 3600)
            expect(draft.breakdowns.contains { $0.nonBillableSeconds == 2 * 3600 && !$0.nonBillableEntryIds.isEmpty },
                   "the preview names the excluded blocks")
        }

        test("a non-billable day still counts once for the break deduction") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            try fixture.store.updateBreakRule(
                profileId: fixture.profileA.id, rule: BreakRule(enabled: true, minutes: 30, thresholdMinutes: 360)
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-08-10 09:00"), endedAt: at("2026-08-10 13:00"),
                status: .completed, source: .manual, note: nil
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-08-10 13:00"), endedAt: at("2026-08-10 17:00"),
                status: .completed, source: .manual, billable: false, note: nil
            )
            let report = try Reporting.report(
                store: fixture.store, range: Reporting.range(.month, containing: at("2026-08-10")),
                profileId: fixture.profileA.id
            )
            expectEqual(report.total, 8 * 3600)
            expectEqual(report.breakDeduction, 30 * 60)
            expectEqual(report.amountCents(in: .eur), 37500, "half the day billable, break shared")
            expectEqual(report.nonBillableSeconds, 3.75 * 3600)
        }
    }

    suite("Dated rates and included hours") {
        test("a future rate only applies from its start day and keeps earlier work at the old rate") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            let juneProject = try fixture.project(fixture.profileA, number: "1", name: "June")
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: juneProject.id,
                startedAt: at("2026-06-15 09:00"), endedAt: at("2026-06-15 10:00"),
                status: .completed, source: .manual, note: nil
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: juneProject.id,
                startedAt: at("2026-07-15 09:00"), endedAt: at("2026-07-15 10:00"),
                status: .completed, source: .manual, note: nil
            )
            try fixture.store.setRateChange(
                profileId: fixture.profileA.id, hourlyRateCents: 11000,
                effectiveFrom: at("2026-07-01"), now: at("2026-06-25")
            )
            expectEqual(try fixture.store.profile(id: fixture.profileA.id)?.hourlyRateCents, 10000,
                        "today's rate is not changed by a future rate")

            let june = Reporting.range(.month, containing: at("2026-06-20"))
            let july = Reporting.range(.month, containing: at("2026-07-20"))
            let juneInvoice = try Invoicing.invoice(
                store: fixture.store, profileId: fixture.profileA.id, period: june
            )
            let julyInvoice = try Invoicing.invoice(
                store: fixture.store, profileId: fixture.profileA.id, period: july
            )
            expectEqual(juneInvoice.subtotalCents, 10000)
            expectEqual(julyInvoice.subtotalCents, 11000)
            let report = try Reporting.report(store: fixture.store, range: june, profileId: fixture.profileA.id)
            expectEqual(report.amountCents(in: .eur), 10000, "uninvoiced June is not rewritten by July's rate")
        }

        test("included hours split the invoice into bundle and extra hours") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            try fixture.store.updateAgreement(
                profileId: fixture.profileA.id, includedMinutesPerMonth: 240, startedAt: at("2026-08-01")
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-08-10 09:00"), endedAt: at("2026-08-10 14:15"),
                status: .completed, source: .manual, note: nil
            )
            let period = Reporting.range(.month, containing: at("2026-08-15"))
            let draft = try Invoicing.draft(
                store: fixture.store, profileId: fixture.profileA.id, period: period
            )
            expect(draft.lines.contains { $0.label == "Included hours" && abs($0.seconds - 4 * 3600) < 1 && $0.amountCents == 0 },
                   "4 hours included at zero: \(draft.lines)")
            expect(draft.lines.contains { $0.label.contains("additional hours") && abs($0.seconds - 1.25 * 3600) < 1 && $0.amountCents == 12500 },
                   "1h15 extra at €100 = €125: \(draft.lines)")
            expectEqual(draft.subtotalCents, 12500)
            expectEqual(draft.includedSeconds, 4 * 3600)
            expectEqual(draft.includedUsedSeconds, 4 * 3600)
            let breakdown = try expectNotNil(draft.breakdowns.first)
            expectEqual(breakdown.includedSeconds, 4 * 3600)
            expectEqual(breakdown.invoicedSeconds, 1.25 * 3600)
            expectEqual(breakdown.amountCents, 12500)
            expect(breakdown.hasDeviation, "bundle use is highlighted")
        }

        test("a bundle starts on its start date and leaves time before it out") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            try fixture.store.updateAgreement(
                profileId: fixture.profileA.id, includedMinutesPerMonth: 240, startedAt: at("2026-08-16")
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-08-10 09:00"), endedAt: at("2026-08-10 11:00"),
                status: .completed, source: .manual, note: nil
            )
            let period = Reporting.range(.month, containing: at("2026-08-15"))
            let draft = try Invoicing.draft(
                store: fixture.store, profileId: fixture.profileA.id, period: period
            )
            expectEqual(draft.includedSeconds, 0, "no bundle before the agreement starts")
            expectEqual(draft.subtotalCents, 20000)
        }
    }

    suite("Reassigning the last minutes") {
        test("preview does not write and confirmation splits while the original continues") {
            let fixture = try Fixture()
            let projectA = try fixture.project(fixture.profileA, number: "1", name: "Design")
            let projectB = try fixture.store.createProject(profileId: fixture.profileB.id, number: "2", name: "Call")
            let start = at("2026-09-10 09:00")
            let running = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: projectA.id,
                startedAt: start, endedAt: nil,
                status: .running, source: .manual, note: "Original"
            )
            let split = at("2026-09-10 09:48")
            let now = at("2026-09-10 10:00")
            let preview = try fixture.tracker.previewReassign(
                entryId: running.id, toProfileId: fixture.profileB.id,
                toProjectId: projectB.id, splitAt: split, now: now
            )
            expectEqual(preview.originalSeconds, 48 * 60)
            expectEqual(preview.movedSeconds, 12 * 60)
            expectEqual(preview.totalBefore, preview.totalAfter)
            expect(preview.keepsOriginalRunning)
            expectEqual(try fixture.store.entries(from: start, to: at("2026-09-11")).count, 1,
                        "preview leaves one block")

            let result = try fixture.tracker.reassignRunning(
                entryId: running.id, toProfileId: fixture.profileB.id,
                toProjectId: projectB.id, splitAt: split, now: now
            )
            expectEqual(result.original.profileId, fixture.profileA.id)
            expectEqual(result.original.endedAt, split)
            expectEqual(result.original.status, .completed)
            expectEqual(result.moved.profileId, fixture.profileB.id)
            expectEqual(result.moved.projectId, projectB.id)
            expectEqual(result.moved.startedAt, split)
            expectEqual(result.moved.endedAt, now)
            expectEqual(result.continuing.profileId, fixture.profileA.id)
            expectEqual(result.continuing.projectId, projectA.id)
            expectEqual(result.continuing.startedAt, now)
            expectEqual(result.continuing.status, .running)
            expectEqual(try fixture.store.runningEntries().count, 1, "the original keeps running")
            let all = try fixture.store.entries(from: start, to: at("2026-09-11"))
            expectEqual(all.reduce(0) { $0 + $1.duration(now: now) }, 3600, "total worked time is unchanged")
        }

        test("an overlap with the target client is named before confirming") {
            let fixture = try Fixture()
            let split = at("2026-09-10 09:48")
            let now = at("2026-09-10 10:00")
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-09-10 09:00"), endedAt: nil,
                status: .running, source: .manual, note: nil
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileB.id, projectId: nil,
                startedAt: at("2026-09-10 09:55"), endedAt: at("2026-09-10 10:05"),
                status: .completed, source: .manual, note: nil
            )
            let preview = try fixture.tracker.previewReassign(
                toProfileId: fixture.profileB.id, toProjectId: nil, splitAt: split, now: now
            )
            expect(preview.warnings.contains { $0.contains("overlap") || $0.contains("Overlap") },
                   "overlap warning: \(preview.warnings)")
        }
    }

    suite("Temporary switch") {
        test("stopping the other client offers to resume the interrupted project") {
            let fixture = try Fixture()
            let projectA = try fixture.project(fixture.profileA, number: "1", name: "Design")
            let projectB = try fixture.store.createProject(profileId: fixture.profileB.id, number: "2", name: "Call")
            _ = try fixture.tracker.start(profileId: fixture.profileA.id, now: at("2026-09-10 09:00"))
            _ = try fixture.tracker.startTemporary(
                profileId: fixture.profileB.id, projectId: projectB.id, now: at("2026-09-10 09:30")
            )
            let switched = try expectNotNil(try fixture.store.temporarySwitch())
            expectEqual(switched.fromProfileId, fixture.profileA.id)
            expectEqual(switched.fromProjectId, projectA.id)
            expectEqual(switched.toProfileId, fixture.profileB.id)

            _ = try fixture.tracker.stop(profileId: fixture.profileB.id, now: at("2026-09-10 09:45"))
            expect(try fixture.store.temporarySwitch() != nil, "suggestion waits after stopping")
            let resumed = try expectNotNil(try fixture.tracker.resumeTemporary(now: at("2026-09-10 09:50")))
            expectEqual(resumed.profileId, fixture.profileA.id)
            expectEqual(resumed.projectId, projectA.id)
            expectEqual(resumed.status, .running)
            expect(try fixture.store.temporarySwitch() == nil, "resuming consumes the suggestion")
        }
    }

    suite("Day check") {
        test("overlap, short blocks, missing end and the real gap are detected across clients") {
            let fixture = try Fixture()
            let day = at("2026-09-10")
            let now = at("2026-09-10 11:30")
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-09-10 09:00"), endedAt: at("2026-09-10 10:00"),
                status: .completed, source: .manual, note: nil
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileB.id, projectId: nil,
                startedAt: at("2026-09-10 09:30"), endedAt: at("2026-09-10 09:33"),
                status: .completed, source: .manual, note: nil
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-09-10 10:20"), endedAt: at("2026-09-10 11:00"),
                status: .completed, source: .manual, note: nil
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileB.id, projectId: nil,
                startedAt: at("2026-09-10 11:00"), endedAt: nil,
                status: .open, source: .manual, note: nil
            )
            let review = try DayReview.build(store: fixture.store, day: day, now: now)
            expect(review.issues.contains { $0.kind == .overlap }, "overlap found")
            expect(review.issues.contains { $0.kind == .shortBlock }, "short block found")
            expect(review.issues.contains { $0.kind == .missingEnd }, "missing end found")
            let gap = try expectNotNil(review.gaps.first)
            expectEqual(Formatting.clock(gap.start), "10:00")
            expectEqual(Formatting.clock(gap.end), "10:20")
            expectEqual(gap.seconds, 20 * 60)
        }

        test("a confirmed pause fills the gap without changing worked time or amounts") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-09-10 09:00"), endedAt: at("2026-09-10 10:00"),
                status: .completed, source: .manual, note: nil
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-09-10 10:20"), endedAt: at("2026-09-10 11:00"),
                status: .completed, source: .manual, note: nil
            )
            let before = try Reporting.report(
                store: fixture.store, period: .day, containing: at("2026-09-10"),
                profileId: fixture.profileA.id
            )
            let review = try DayReview.build(store: fixture.store, day: at("2026-09-10"))
            let gap = try expectNotNil(review.gaps.first)
            let pause = try DayReview.fill(gap, with: .pause, store: fixture.store)
            expectEqual(pause.kind, .pause)
            expect(!pause.billable, "a pause is never billable")
            let after = try Reporting.report(
                store: fixture.store, period: .day, containing: at("2026-09-10"),
                profileId: fixture.profileA.id
            )
            expectEqual(after.total, before.total, "a pause does not change worked time")
            expectEqual(after.amountCents(in: .eur), before.amountCents(in: .eur))
            let recheck = try DayReview.build(store: fixture.store, day: at("2026-09-10"))
            expect(recheck.gaps.isEmpty, "the filled pause closes the gap")
        }

        test("internal work fills a gap as non-billable time") {
            let fixture = try Fixture()
            try fixture.store.updateProfile(id: fixture.profileA.id, hourlyRateCents: 10000)
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-09-10 09:00"), endedAt: at("2026-09-10 10:00"),
                status: .completed, source: .manual, note: nil
            )
            _ = try fixture.store.createEntry(
                profileId: fixture.profileA.id, projectId: nil,
                startedAt: at("2026-09-10 10:20"), endedAt: at("2026-09-10 11:00"),
                status: .completed, source: .manual, note: nil
            )
            let gap = try expectNotNil(
                try DayReview.build(store: fixture.store, day: at("2026-09-10")).gaps.first
            )
            let entry = try DayReview.fill(
                gap, with: .internalWork(profileId: fixture.profileA.id, projectId: nil), store: fixture.store
            )
            expect(!entry.billable)
            let report = try Reporting.report(
                store: fixture.store, period: .day, containing: at("2026-09-10"),
                profileId: fixture.profileA.id
            )
            expectEqual(report.total, 1 * 3600 + 40 * 60 + 20 * 60, "gap counts as worked time")
            expectEqual(report.nonBillableSeconds, 20 * 60)
            expectEqual(report.amountCents(in: .eur), 16667, "1h40 billable, the 20m gap is not billed")
        }
    }
}
